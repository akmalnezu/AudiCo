"""
TiDB Cloud Serverless HTTPS DB-API 2.0 Driver (PEP 249) — AudiCo
Menggantikan koneksi TCP raw `pymysql` di Cloudflare Python Workers (Pyodide/WASM)
yang tidak mendukung POSIX TCP socket (`[Errno 50] Protocol not available`).

Berkomunikasi langsung dengan TiDB Cloud Serverless HTTP SQL Gateway:
  POST https://http-{DB_HOST}/v1beta/sql
menggunakan `httpx.Client` (didukung penuh secara native di Cloudflare Python Workers)
serta kompatibel langsung dengan SQLAlchemy `mysql+pymysql` melalui `creator=`.
"""

from __future__ import annotations

import base64
import datetime as dt
import decimal
import re
from typing import Any, Dict, List, Optional, Sequence, Tuple

import httpx
import pymysql
from pymysql import converters as pymysql_converters

# Re-export DB-API 2.0 exception hierarchy dari pymysql agar SQLAlchemy mengenali semua error
apilevel = "2.0"
threadsafety = 1
paramstyle = "pyformat"

Error = pymysql.Error
DatabaseError = pymysql.DatabaseError
OperationalError = pymysql.OperationalError
ProgrammingError = pymysql.ProgrammingError
IntegrityError = pymysql.IntegrityError
InterfaceError = pymysql.InterfaceError
DataError = pymysql.DataError
InternalError = pymysql.InternalError
NotSupportedError = pymysql.NotSupportedError
Warning = pymysql.Warning


def _escape_value(val: Any) -> str:
    """Escape nilai parameter Python menjadi literal SQL MySQL yang aman."""
    if val is None:
        return "NULL"
    if isinstance(val, bool):
        return "1" if val else "0"
    if isinstance(val, (int, float, decimal.Decimal)):
        return str(val)
    if isinstance(val, dt.datetime):
        return f"'{val.strftime('%Y-%m-%d %H:%M:%S')}'"
    if isinstance(val, dt.date):
        return f"'{val.strftime('%Y-%m-%d')}'"
    if isinstance(val, bytes):
        return "X'" + val.hex() + "'"
    return pymysql_converters.escape_item(val, "utf8mb4")


def _format_sql(query: str, args: Any) -> str:
    if args is None:
        return query
    if isinstance(args, dict):
        escaped = {k: _escape_value(v) for k, v in args.items()}
        return query % escaped
    if isinstance(args, (list, tuple)):
        escaped_seq = tuple(_escape_value(v) for v in args)
        return query % escaped_seq
    return query % (_escape_value(args),)


def _convert_cell(raw: Any, col_type: str) -> Any:
    """Konversi nilai string dari TiDB HTTP JSON ke tipe Python yang diharapkan SQLAlchemy."""
    if raw is None:
        return None
    t = (col_type or "").upper()
    if isinstance(raw, (int, float, bool)):
        return raw
    s = str(raw)
    if any(k in t for k in ("TINYINT", "SMALLINT", "MEDIUMINT", "INT", "BIGINT", "YEAR", "BIT")):
        try:
            return int(s)
        except ValueError:
            return s
    if any(k in t for k in ("FLOAT", "DOUBLE")):
        try:
            return float(s)
        except ValueError:
            return s
    if "DECIMAL" in t or "NUMERIC" in t:
        try:
            return decimal.Decimal(s)
        except Exception:
            return s
    if "DATETIME" in t or "TIMESTAMP" in t:
        try:
            return dt.datetime.fromisoformat(s.replace(" ", "T").rstrip("Z"))
        except ValueError:
            return s
    if t == "DATE":
        try:
            return dt.date.fromisoformat(s[:10])
        except ValueError:
            return s
    return s


class TiDBHttpCursor:
    def __init__(self, conn: "TiDBHttpConnection") -> None:
        self._conn = conn
        self.description: Optional[List[Tuple[Any, ...]]] = None
        self.rowcount: int = -1
        self.lastrowid: Optional[int] = None
        self.arraysize: int = 1
        self._rows: List[Tuple[Any, ...]] = []
        self._idx: int = 0

    def execute(self, query: str, args: Any = None) -> int:
        sql = _format_sql(query, args)
        data = self._conn._execute_http_sql(sql)

        # Format TiDB Serverless HTTP: {"types": [...], "rows": [[...]], "rowsAffected": N, "lastInsertId": N}
        types_meta = data.get("types") or data.get("columns") or []
        raw_rows = data.get("rows") or []

        if types_meta:
            self.description = [
                (col.get("name", f"col_{i}"), col.get("type", "VARCHAR"), None, None, None, None, col.get("nullable", True))
                for i, col in enumerate(types_meta)
            ]
            col_types = [str(col.get("type") or "") for col in types_meta]
            col_names = [str(col.get("name") or "") for col in types_meta]
            converted: List[Tuple[Any, ...]] = []
            for row in raw_rows:
                if isinstance(row, dict):
                    converted.append(
                        tuple(_convert_cell(row.get(col_names[i]), col_types[i]) for i in range(len(col_names)))
                    )
                else:
                    converted.append(
                        tuple(_convert_cell(row[i], col_types[i]) if i < len(row) else None for i in range(len(col_types)))
                    )
            self._rows = converted
            self._idx = 0
            self.rowcount = len(converted)
        else:
            self.description = None
            self._rows = []
            self._idx = 0
            affected = data.get("rowsAffected")
            if affected is None:
                affected = data.get("affectedRows", 0)
            self.rowcount = int(affected or 0)

        last_id = data.get("lastInsertId")
        self.lastrowid = int(last_id) if last_id not in (None, "", "0", 0) else None
        return self.rowcount

    def executemany(self, query: str, args_seq: Sequence[Any]) -> int:
        total = 0
        for args in args_seq:
            total += self.execute(query, args)
        self.rowcount = total
        return total

    def fetchone(self) -> Optional[Tuple[Any, ...]]:
        if self._idx >= len(self._rows):
            return None
        row = self._rows[self._idx]
        self._idx += 1
        return row

    def fetchmany(self, size: Optional[int] = None) -> List[Tuple[Any, ...]]:
        n = size or self.arraysize
        end = min(self._idx + n, len(self._rows))
        out = self._rows[self._idx : end]
        self._idx = end
        return out

    def fetchall(self) -> List[Tuple[Any, ...]]:
        out = self._rows[self._idx :]
        self._idx = len(self._rows)
        return out

    def close(self) -> None:
        self._rows = []

    def __enter__(self) -> "TiDBHttpCursor":
        return self

    def __exit__(self, *exc: Any) -> None:
        self.close()

    def __iter__(self):
        return iter(self.fetchall())


class TiDBHttpConnection:
    """Koneksi DB-API 2.0 ke TiDB Cloud Serverless melalui HTTPS (/v1beta/sql)."""

    def __init__(
        self,
        *,
        host: str,
        user: str,
        password: str,
        database: str,
        timeout: float = 20.0,
    ) -> None:
        clean_host = host.strip().removeprefix("https://").removeprefix("http://").rstrip("/")
        if not clean_host.startswith("http-"):
            clean_host = f"http-{clean_host}"
        self._endpoint = f"https://{clean_host}/v1beta/sql"
        self._database = database.strip()
        self._timeout = timeout

        raw_auth = f"{user}:{password}".encode("utf-8")
        self._auth_header = "Basic " + base64.b64encode(raw_auth).decode("ascii")
        self._client = httpx.Client(timeout=timeout)
        self._closed = False

        # Atribut kompatibilitas dialect SQLAlchemy PyMySQL
        self.encoding = "utf8mb4"
        self.charset = "utf8mb4"
        self.server_status = 2  # SERVER_STATUS_AUTOCOMMIT
        self.open = True

    def _execute_http_sql(self, sql: str) -> Dict[str, Any]:
        if self._closed:
            raise InterfaceError("Koneksi TiDB HTTP sudah ditutup.")
        headers = {
            "Authorization": self._auth_header,
            "Content-Type": "application/json",
            "User-Agent": "tidbcloud-serverless-python/1.0",
        }
        if self._database:
            headers["TiDB-Database"] = self._database

        try:
            resp = self._client.post(
                self._endpoint,
                headers=headers,
                json={"query": sql},
            )
        except Exception as exc:
            raise OperationalError(2003, f"Gagal menghubungi TiDB HTTP Gateway ({self._endpoint}): {exc}") from exc

        if resp.status_code >= 400:
            try:
                err_json = resp.json()
                msg = str(err_json.get("message") or resp.text[:400])
                code = int(err_json.get("code") or resp.status_code)
            except Exception:
                msg = resp.text[:400]
                code = resp.status_code
            # Ekstrak kode error MySQL asli (mis. "Error 1146 (42S02)" -> 1146)
            # agar SQLAlchemy mengenali NO_SUCH_TABLE (1146), DUPLICATE (1062), dll.
            m = re.search(r"Error (\d{4})\b", msg)
            if m:
                code = int(m.group(1))
            low = msg.lower()
            if "duplicate entry" in low or code == 1062:
                raise IntegrityError(code, msg)
            if resp.status_code in (401, 403):
                raise OperationalError(code, f"TiDB Auth gagal ({resp.status_code}): {msg}")
            raise ProgrammingError(code, msg)

        try:
            return resp.json()
        except Exception as exc:
            raise OperationalError(2000, f"Respons JSON TiDB tidak valid: {exc}") from exc

    def cursor(self) -> TiDBHttpCursor:
        return TiDBHttpCursor(self)

    def character_set_name(self) -> Optional[str]:
        # TiDB Cloud Serverless HTTP selalu memakai UTF-8 (utf8mb4) secara native;
        # mengembalikan None menghindari round-trip `SET NAMES` ekstra di setiap request.
        return None

    def get_server_info(self) -> str:
        return "8.0.11-TiDB-Serverless"

    def thread_id(self) -> int:
        return 0

    def commit(self) -> None:
        # TiDB HTTP /v1beta/sql menjalankan setiap statement dalam mode autocommit
        pass

    def rollback(self) -> None:
        pass

    def autocommit(self, value: bool) -> None:
        self.server_status = 2 if value else 0

    def ping(self, reconnect: bool = True) -> None:
        cur = self.cursor()
        cur.execute("SELECT 1")
        cur.close()

    def escape_string(self, s: str) -> str:
        return pymysql_converters.escape_string(s)

    def close(self) -> None:
        if not self._closed:
            self._closed = True
            self.open = False
            try:
                self._client.close()
            except Exception:
                pass


def connect(
    *,
    host: str,
    user: str,
    password: str,
    database: str,
    timeout: float = 20.0,
) -> TiDBHttpConnection:
    return TiDBHttpConnection(
        host=host,
        user=user,
        password=password,
        database=database,
        timeout=timeout,
    )

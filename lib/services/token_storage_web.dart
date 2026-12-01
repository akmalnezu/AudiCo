import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('window.localStorage')
external JSObject get _localStorage;

const _kTokenKey = 'audico_jwt_token';

Future<void> saveToken(String token) async {
  try {
    _localStorage.callMethod<JSAny?>('setItem'.toJS, _kTokenKey.toJS, token.toJS);
  } catch (_) {}
}

Future<String?> loadToken() async {
  try {
    final res = _localStorage.callMethod<JSString?>('getItem'.toJS, _kTokenKey.toJS);
    final v = res?.toDart;
    return (v != null && v.isNotEmpty) ? v : null;
  } catch (_) {
    return null;
  }
}

Future<void> clearToken() async {
  try {
    _localStorage.callMethod<JSAny?>('removeItem'.toJS, _kTokenKey.toJS);
  } catch (_) {}
}

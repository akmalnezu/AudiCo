import 'url_opener_stub.dart' if (dart.library.js_interop) 'url_opener_web.dart' as impl;

/// Membuka URL di tab baru pada Web. Mengembalikan `true` bila berhasil dibuka langsung.
Future<bool> openExternalUrl(String url) => impl.openExternalUrl(url);

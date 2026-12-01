import 'package:flutter/services.dart';

const _channel = MethodChannel('audico/storage');

Future<void> saveToken(String token) async {
  try {
    await _channel.invokeMethod<bool>('saveToken', {'token': token});
  } catch (_) {}
}

Future<String?> loadToken() async {
  try {
    return await _channel.invokeMethod<String>('loadToken');
  } catch (_) {
    return null;
  }
}

Future<void> clearToken() async {
  try {
    await _channel.invokeMethod<bool>('clearToken');
  } catch (_) {}
}

import 'dart:convert';
import 'package:web/web.dart' as web;

const _storageKey = 'trackly_local_store_v1';

Future<Map<String, dynamic>> readLocalStore() async {
  try {
    final raw = web.window.localStorage.getItem(_storageKey);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {}
  return {};
}

Future<void> writeLocalStore(Map<String, dynamic> data) async {
  web.window.localStorage.setItem(_storageKey, jsonEncode(data));
}

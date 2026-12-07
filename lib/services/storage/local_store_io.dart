import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<File> _getStoreFile() async {
  final dir = await getApplicationSupportDirectory();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return File('${dir.path}${Platform.pathSeparator}trackly_store.json');
}

Future<Map<String, dynamic>> readLocalStore() async {
  try {
    final file = await _getStoreFile();
    if (!await file.exists()) return {};
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {}
  return {};
}

Future<void> writeLocalStore(Map<String, dynamic> data) async {
  final file = await _getStoreFile();
  await file.writeAsString(jsonEncode(data), flush: true);
}

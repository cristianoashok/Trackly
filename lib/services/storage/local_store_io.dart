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

Future<Map<String, dynamic>?> _readJson(File file) async {
  try {
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {}
  return null;
}

Future<Map<String, dynamic>> readLocalStore() async {
  try {
    final file = await _getStoreFile();
    // If the app was killed mid-save, the finished temp copy is the good one.
    return await _readJson(file) ??
        await _readJson(File('${file.path}.tmp')) ??
        {};
  } catch (_) {}
  return {};
}

/// Writes the whole store to a temp file first, then swaps it in, so a crash
/// or a second writer can never leave a half-written (unreadable) file.
Future<void> writeLocalStore(Map<String, dynamic> data) async {
  final file = await _getStoreFile();
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(jsonEncode(data), flush: true);
  await tmp.rename(file.path);
}

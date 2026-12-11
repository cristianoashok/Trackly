import 'dart:io';

import 'package:path_provider/path_provider.dart';

// The diagnostics log lives in its own file, separate from Trackly's saved
// data, so in-app resets (sign out, reset fingerprints, remove Drive data)
// never erase it. Android "Clear storage" does remove it.

const _maxBytes = 2 * 1024 * 1024;
const _keepLines = 6000;

Future<File> _file() async {
  final dir = await getApplicationSupportDirectory();
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}${Platform.pathSeparator}trackly_diagnostics.log');
}

Future<List<String>> readLogLines() async {
  try {
    final f = await _file();
    if (!await f.exists()) return [];
    return await f.readAsLines();
  } catch (_) {
    return [];
  }
}

Future<void> appendLogLines(List<String> lines) async {
  if (lines.isEmpty) return;
  try {
    final f = await _file();
    await f.writeAsString('${lines.join('\n')}\n', mode: FileMode.append);
    if (await f.length() > _maxBytes) {
      final all = await f.readAsLines();
      final keep = all.length > _keepLines
          ? all.sublist(all.length - _keepLines)
          : all;
      await f.writeAsString('${keep.join('\n')}\n');
    }
  } catch (_) {}
}

Future<void> clearLogFile() async {
  try {
    final f = await _file();
    if (await f.exists()) await f.writeAsString('');
  } catch (_) {}
}

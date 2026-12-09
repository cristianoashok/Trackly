import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/app_data.dart';
import 'app_logger.dart';

/// Syncs `trackly_data.json` (jobs, lastScanDate, and email fingerprints)
/// with the user's Google Drive using the `drive.file` scope.
class DriveSyncService {
  static const String fileName = 'trackly_data.json';

  final http.Client _client;

  DriveSyncService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _authHeaders(String accessToken) => {
        'Authorization': 'Bearer $accessToken',
      };

  /// Finds the existing `trackly_data.json` file ID in Google Drive, if any.
  Future<String?> findDataFileId(String accessToken) async {
    final uri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': "name = '$fileName' and trashed = false",
      'spaces': 'drive',
      'fields': 'files(id, name, modifiedTime)',
      'pageSize': '5',
    });
    final response = await _client.get(uri, headers: _authHeaders(accessToken));
    if (response.statusCode != 200) {
      AppLogger.instance.error(
        LogCategory.drive,
        'Drive search failed (${response.statusCode}): ${response.body}',
      );
      throw Exception(
          'Google Drive search failed (${response.statusCode}): ${response.body}');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final files = decoded['files'] as List<dynamic>? ?? const [];
    if (files.isEmpty) return null;
    final first = files.first as Map<String, dynamic>;
    return first['id'] as String?;
  }

  /// Downloads [TracklyCloudData] from Google Drive. Returns null if no file exists yet.
  Future<({String? fileId, TracklyCloudData? data})> downloadData({
    required String accessToken,
    String? cachedFileId,
  }) async {
    final fileId = cachedFileId ?? await findDataFileId(accessToken);
    if (fileId == null) {
      return (fileId: null, data: null);
    }

    final uri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/$fileId',
      {'alt': 'media'},
    );
    final response = await _client.get(uri, headers: _authHeaders(accessToken));
    if (response.statusCode == 404) {
      // File may have been deleted in Drive; fall back to searching again.
      final refoundId = await findDataFileId(accessToken);
      if (refoundId == null) return (fileId: null, data: null);
      return downloadData(accessToken: accessToken, cachedFileId: refoundId);
    }
    if (response.statusCode != 200) {
      throw Exception(
          'Google Drive download failed (${response.statusCode}): ${response.body}');
    }

    if (response.body.trim().isEmpty) {
      return (fileId: fileId, data: TracklyCloudData.empty());
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    return (fileId: fileId, data: TracklyCloudData.fromJson(decoded));
  }

  /// Uploads [data] to Google Drive (creating `trackly_data.json` if missing,
  /// or updating the existing file in place). Returns the Drive file ID.
  Future<String> uploadData({
    required String accessToken,
    required TracklyCloudData data,
    String? existingFileId,
  }) async {
    final fileId = existingFileId ?? await findDataFileId(accessToken);
    final jsonBody = jsonEncode(data.toJson());

    if (fileId != null) {
      final uri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$fileId',
        {'uploadType': 'media'},
      );
      final response = await _client.patch(
        uri,
        headers: {
          ..._authHeaders(accessToken),
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonBody,
      );
      if (response.statusCode == 200) {
        return fileId;
      }
      if (response.statusCode != 404) {
        throw Exception(
            'Google Drive update failed (${response.statusCode}): ${response.body}');
      }
    }

    // Create a brand new file via multipart upload.
    const boundary = 'trackly_drive_boundary_7f9a2b';
    final metadata = jsonEncode({
      'name': fileName,
      'mimeType': 'application/json',
      'description': 'Trackly job applications and email scan fingerprints',
    });

    final multipartBody = [
      '--$boundary',
      'Content-Type: application/json; charset=UTF-8',
      '',
      metadata,
      '--$boundary',
      'Content-Type: application/json; charset=UTF-8',
      '',
      jsonBody,
      '--$boundary--',
      '',
    ].join('\r\n');

    final createUri = Uri.https(
      'www.googleapis.com',
      '/upload/drive/v3/files',
      {'uploadType': 'multipart', 'fields': 'id'},
    );
    final createResponse = await _client.post(
      createUri,
      headers: {
        ..._authHeaders(accessToken),
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: utf8.encode(multipartBody),
    );

    if (createResponse.statusCode != 200 && createResponse.statusCode != 201) {
      throw Exception(
          'Google Drive create failed (${createResponse.statusCode}): ${createResponse.body}');
    }
    final created = jsonDecode(createResponse.body) as Map<String, dynamic>;
    return created['id'] as String;
  }

  /// Pulls remote Drive data, merges it with [localData], and pushes the
  /// merged result back to Google Drive.
  Future<({String fileId, TracklyCloudData merged})> sync({
    required String accessToken,
    required TracklyCloudData localData,
    String? cachedFileId,
  }) async {
    AppLogger.instance.info(
      LogCategory.drive,
      'Starting Drive sync (localJobs=${localData.jobs.length}, localFingerprints=${localData.fingerprints.length})',
      verboseOnly: true,
    );
    final downloaded = await downloadData(
      accessToken: accessToken,
      cachedFileId: cachedFileId,
    );
    final merged = downloaded.data == null
        ? localData
        : localData.mergeWith(downloaded.data!);
    final fileId = await uploadData(
      accessToken: accessToken,
      data: merged,
      existingFileId: downloaded.fileId,
    );
    AppLogger.instance.info(
      LogCategory.drive,
      'Drive sync complete (fileId=$fileId, mergedJobs=${merged.jobs.length}, fingerprints=${merged.fingerprints.length})',
    );
    return (fileId: fileId, merged: merged);
  }

  /// Deletes Trackly's saved `trackly_data.json` file from Google Drive.
  /// Returns `true` if a file was deleted, `false` if none existed.
  Future<bool> deleteDriveDataFile({
    required String accessToken,
    String? cachedFileId,
  }) async {
    var fileId = cachedFileId ?? await findDataFileId(accessToken);
    if (fileId == null) return false;

    final uri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId');
    var response =
        await _client.delete(uri, headers: _authHeaders(accessToken));

    if (response.statusCode == 404 && cachedFileId != null) {
      fileId = await findDataFileId(accessToken);
      if (fileId == null) return false;
      final retryUri = Uri.https('www.googleapis.com', '/drive/v3/files/$fileId');
      response =
          await _client.delete(retryUri, headers: _authHeaders(accessToken));
    }

    if (response.statusCode == 404) {
      return false;
    }
    if (response.statusCode != 200 && response.statusCode != 204) {
      AppLogger.instance.error(
        LogCategory.drive,
        'Drive delete failed (${response.statusCode}): ${response.body}',
      );
      throw Exception(
        'Google Drive delete failed (${response.statusCode}): ${response.body}',
      );
    }

    AppLogger.instance.info(
      LogCategory.drive,
      'Deleted Trackly backup from Google Drive (fileId=$fileId).',
    );
    return true;
  }
}

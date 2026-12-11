import '../models/ai_provider.dart';
import '../models/app_data.dart';
import 'storage/local_store_stub.dart'
    if (dart.library.io) 'storage/local_store_io.dart';

/// Persists device-local settings, API keys, OAuth credentials, and the local
/// cached copy of [TracklyCloudData] across Windows, Android, and Web.
class SettingsService {
  static const _keyCloudData = 'cloudData';
  static const _keyAiProvider = 'aiProvider';
  static const _keyApiKeys = 'apiKeys';
  static const _keyAiNoticeAccepted = 'aiDataNoticeAccepted';
  static const _keyBoardView = 'uiBoardView';
  static const _keyCalmMode = 'uiCalmMode';
  static const _keyCopilotEndpoint = 'copilotEndpoint';
  static const _keyGoogleClientId = 'googleClientId';
  static const _keyGoogleClientSecret = 'googleClientSecret';
  static const _keyAccessToken = 'oauthAccessToken';
  static const _keyRefreshToken = 'oauthRefreshToken';
  static const _keyTokenExpiry = 'oauthTokenExpiry';
  static const _keyUserEmail = 'userEmail';
  static const _keyUserName = 'userName';
  static const _keyDriveFileId = 'driveFileId';
  static const _keyDeepLogging = 'deepLoggingEnabled';
  static const _keyAutoScanEnabled = 'autoScanEnabled';
  static const _keyAutoScanMinutes = 'autoScanIntervalMinutes';

  Map<String, dynamic>? _cache;

  Future<Map<String, dynamic>> _loadMap() async {
    return _cache ??= await readLocalStore();
  }

  Future<void> _saveMap(Map<String, dynamic> map) async {
    _cache = map;
    await writeLocalStore(map);
  }

  // Every change is read-modify-write on one shared map and one file. Running
  // two at once could drop one of them or interleave two file writes (which
  // corrupts the file and silently signs the user out), so changes run one
  // at a time, in order.
  Future<void> _queue = Future<void>.value();

  Future<void> _locked(Future<void> Function() change) {
    final run = _queue.then((_) => change());
    _queue = run.catchError((Object _) {});
    return run;
  }

  Future<TracklyCloudData> loadCloudData() async {
    final map = await _loadMap();
    final raw = map[_keyCloudData];
    if (raw is Map<String, dynamic>) {
      try {
        return TracklyCloudData.fromJson(raw);
      } catch (_) {}
    }
    return TracklyCloudData.empty();
  }

  Future<void> saveCloudData(TracklyCloudData data) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyCloudData] = data.toJson();
      await _saveMap(map);
    });
  }

  Future<AiProviderType> loadSelectedAiProvider() async {
    final map = await _loadMap();
    return AiProviderType.fromString(map[_keyAiProvider] as String?);
  }

  Future<void> saveSelectedAiProvider(AiProviderType provider) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyAiProvider] = provider.name;
      await _saveMap(map);
    });
  }

  Future<String> loadApiKey(AiProviderType provider) async {
    final map = await _loadMap();
    final keys = map[_keyApiKeys];
    if (keys is Map<String, dynamic>) {
      return keys[provider.name] as String? ?? '';
    }
    return '';
  }

  Future<void> saveApiKey(AiProviderType provider, String key) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      final existing = map[_keyApiKeys] is Map<String, dynamic>
          ? Map<String, dynamic>.from(map[_keyApiKeys] as Map<String, dynamic>)
          : <String, dynamic>{};
      existing[provider.name] = key.trim();
      map[_keyApiKeys] = existing;
      await _saveMap(map);
    });
  }

  static const defaultCopilotEndpoint =
      'https://models.github.ai/inference/chat/completions';

  Future<String> loadCopilotEndpoint() async {
    final map = await _loadMap();
    final saved = (map[_keyCopilotEndpoint] as String? ?? '').trim();
    if (saved.isEmpty ||
        saved == 'https://models.inference.ai.azure.com/chat/completions') {
      return defaultCopilotEndpoint;
    }
    return saved;
  }

  Future<void> saveCopilotEndpoint(String endpoint) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyCopilotEndpoint] = endpoint.trim();
      await _saveMap(map);
    });
  }

  Future<String> loadGoogleClientId() async {
    final map = await _loadMap();
    return map[_keyGoogleClientId] as String? ?? '';
  }

  Future<void> saveGoogleClientId(String clientId) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyGoogleClientId] = clientId.trim();
      await _saveMap(map);
    });
  }

  Future<String> loadGoogleClientSecret() async {
    final map = await _loadMap();
    return map[_keyGoogleClientSecret] as String? ?? '';
  }

  Future<void> saveGoogleClientSecret(String clientSecret) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyGoogleClientSecret] = clientSecret.trim();
      await _saveMap(map);
    });
  }

  Future<String?> loadDriveFileId() async {
    final map = await _loadMap();
    return map[_keyDriveFileId] as String?;
  }

  Future<void> saveDriveFileId(String? fileId) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      if (fileId == null || fileId.isEmpty) {
        map.remove(_keyDriveFileId);
      } else {
        map[_keyDriveFileId] = fileId;
      }
      await _saveMap(map);
    });
  }

  Future<({
    String? accessToken,
    String? refreshToken,
    DateTime? expiry,
    String? email,
    String? name,
  })> loadOAuthSession() async {
    final map = await _loadMap();
    final expiryStr = map[_keyTokenExpiry] as String?;
    return (
      accessToken: map[_keyAccessToken] as String?,
      refreshToken: map[_keyRefreshToken] as String?,
      expiry: expiryStr != null ? DateTime.tryParse(expiryStr) : null,
      email: map[_keyUserEmail] as String?,
      name: map[_keyUserName] as String?,
    );
  }

  Future<void> saveOAuthSession({
    required String accessToken,
    String? refreshToken,
    required DateTime expiry,
    String? email,
    String? name,
  }) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyAccessToken] = accessToken;
      if (refreshToken != null && refreshToken.isNotEmpty) {
        map[_keyRefreshToken] = refreshToken;
      }
      map[_keyTokenExpiry] = expiry.toUtc().toIso8601String();
      if (email != null) map[_keyUserEmail] = email;
      if (name != null) map[_keyUserName] = name;
      await _saveMap(map);
    });
  }

  Future<void> clearOAuthSession() async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map.remove(_keyAccessToken);
      map.remove(_keyRefreshToken);
      map.remove(_keyTokenExpiry);
      map.remove(_keyUserEmail);
      map.remove(_keyUserName);
      map.remove(_keyDriveFileId);
      await _saveMap(map);
    });
  }

  Future<bool> loadDeepLoggingEnabled() async {
    final map = await _loadMap();
    return map[_keyDeepLogging] as bool? ?? true;
  }

  Future<void> saveDeepLoggingEnabled(bool enabled) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyDeepLogging] = enabled;
      await _saveMap(map);
    });
  }

  /// AI providers the user has agreed to send candidate job emails to.
  Future<Set<AiProviderType>> loadAiNoticeAccepted() async {
    final map = await _loadMap();
    final raw = map[_keyAiNoticeAccepted];
    if (raw is! List) return {};
    return raw
        .whereType<String>()
        .map(AiProviderType.fromString)
        .where((p) => p.requiresApiKey)
        .toSet();
  }

  Future<void> saveAiNoticeAccepted(Set<AiProviderType> providers) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyAiNoticeAccepted] = providers.map((p) => p.name).toList();
      await _saveMap(map);
    });
  }

  Future<bool> loadBoardView() async {
    final map = await _loadMap();
    return map[_keyBoardView] as bool? ?? false;
  }

  Future<void> saveBoardView(bool enabled) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyBoardView] = enabled;
      await _saveMap(map);
    });
  }

  Future<bool> loadCalmMode() async {
    final map = await _loadMap();
    return map[_keyCalmMode] as bool? ?? false;
  }

  Future<void> saveCalmMode(bool enabled) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyCalmMode] = enabled;
      await _saveMap(map);
    });
  }

  Future<bool> loadAutoScanEnabled() async {
    final map = await _loadMap();
    return map[_keyAutoScanEnabled] as bool? ?? false;
  }

  Future<void> saveAutoScanEnabled(bool enabled) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyAutoScanEnabled] = enabled;
      await _saveMap(map);
    });
  }

  Future<int> loadAutoScanMinutes() async {
    final map = await _loadMap();
    final val = map[_keyAutoScanMinutes];
    if (val is int && val >= 5) return val;
    return 30;
  }

  Future<void> saveAutoScanMinutes(int minutes) async {
    return _locked(() async {
      final map = Map<String, dynamic>.from(await _loadMap());
      map[_keyAutoScanMinutes] = minutes.clamp(5, 1440);
      await _saveMap(map);
    });
  }
}

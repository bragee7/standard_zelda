class AppConfig {
  static const String _prodBase = 'https://zelda-api-kbtl.onrender.com';

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: _prodBase,
  );

  static const String mediaBaseUrl = String.fromEnvironment(
    'MEDIA_BASE_URL',
    defaultValue: _prodBase,
  );

  /// Temporary test switch. Build with
  /// `--dart-define=SOS_SEND_ENABLED=false` to exercise the local
  /// countdown/recording/cancel flow without creating a Neon case or a B2
  /// object. Normal builds leave this at the default (`true`).
  static const bool sosSendEnabled = bool.fromEnvironment(
    'SOS_SEND_ENABLED',
    defaultValue: true,
  );

  /// BLE multi-hop relay (additive, v7.1+). Kill switch:
  /// `--dart-define=BLE_RELAY_ENABLED=false` disables packet creation,
  /// advertising and upload without touching the direct SOS path.
  static const bool bleRelayEnabled = bool.fromEnvironment(
    'BLE_RELAY_ENABLED',
    defaultValue: true,
  );

  /// Backend X25519 relay public key for key_id `v1` (raw 32 bytes,
  /// base64). PUBLIC key only - the private half lives exclusively in the
  /// server env (`BLE_RELAY_X25519_PRIV_V1`). A rotated key is fetched at
  /// runtime from GET /api/sos/ble-relay/pubkey and cached; this embedded
  /// value is the offline bootstrap. Override per build with
  /// `--dart-define=BLE_RELAY_PUB_V1=<base64>`.
  static const String bleRelayPubV1 = String.fromEnvironment(
    'BLE_RELAY_PUB_V1',
    defaultValue: 'aPtnjf0ympJlzWYotYEZGk8SimX24IALPLgIF2mk+ng=',
  );

  static const String bleRelayKeyId = 'v1';

  /// Relay packet lifetime from origin capture. Expired packets are never
  /// forwarded or accepted by the server.
  static const int bleRelayTtlHours = 24;

  /// Origin-side hop budget. Every relay increments hop_count by 1 (outer
  /// field only - the encrypted payload is never re-encrypted).
  static const int bleRelayMaxHops = 10;

  static String mediaUrl(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http')) return path;
    return '$mediaBaseUrl$path';
  }
}

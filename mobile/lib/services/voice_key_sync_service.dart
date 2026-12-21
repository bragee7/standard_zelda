// Personal SOS Key sync: the voice phrase is authoritative on the device (the
// listener reads SharedPreferences), and the account copy is the backup that a
// reinstall or a second phone restores from.
import 'package:dio/dio.dart';

import '../core/api_client.dart';
import '../core/config.dart';

class VoiceKeySyncService {
  static final Dio _dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: const Duration(seconds: 20),
  ));

  static Options _opts(String token) =>
      Options(headers: {'Authorization': 'Bearer $token'});

  /// The phrase stored on the account, or null when there is none or the
  /// request failed. Never throws: a network fault must not block the card.
  static Future<List<String>?> fetch() async {
    final token = await ApiClient.getToken();
    if (token == null || token.isEmpty) return null;
    try {
      final res = await _dio.get('/api/preferences', options: _opts(token));
      final data = res.data;
      final raw = (data is Map) ? data['voicePhrases'] : null;
      if (raw is List) {
        final words = raw
            .whereType<String>()
            .map((w) => w.trim())
            .where((w) => w.isNotEmpty)
            .toList();
        if (words.isNotEmpty) return words;
      }
    } catch (_) {}
    return null;
  }

  /// true when the account accepted the phrase. A false simply means the local
  /// copy is ahead of the server; the next save retries.
  static Future<bool> push(List<String> words) async {
    final token = await ApiClient.getToken();
    if (token == null || token.isEmpty) return false;
    try {
      await _dio.put(
        '/api/preferences',
        data: {'voicePhrases': words},
        options: _opts(token),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

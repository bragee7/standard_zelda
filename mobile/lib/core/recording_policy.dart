// Evidence clip length — the single source of truth for Dart AND the native
// recorder. Nothing else in the tree may hardcode a recording duration.
//
// Default is 10 s. To change it later, no code edit is needed:
//   flutter build apk --dart-define=ZELDA_CLIP_SECONDS=30
// or at runtime:  await RecordingPolicy.set(20);
//
// Kotlin reads the resolved value from SharedPreferences key
// "flutter.evidence_clip_seconds" (Dart's prefs prefix is `flutter.`), and
// load() writes it back on every boot so the two sides cannot drift.

import 'package:shared_preferences/shared_preferences.dart';

class RecordingPolicy {
  /// Floor and ceiling of the field-switchable range.
  static const int minSeconds = 10;
  static const int maxSeconds = 30;

  /// Compile-time default. Override with --dart-define=ZELDA_CLIP_SECONDS=30.
  static const int _buildDefault =
      int.fromEnvironment('ZELDA_CLIP_SECONDS', defaultValue: 10);

  /// Persisted key. Native side reads it as "flutter.evidence_clip_seconds".
  static const String prefsKey = 'evidence_clip_seconds';

  static int _seconds = _clamp(_buildDefault);

  static int get seconds => _seconds;
  static int get milliseconds => _seconds * 1000;
  static Duration get duration => Duration(seconds: _seconds);

  /// Native watchdog for "the main isolate never reported back".
  /// Clip + 10 s startup slack: a 30 s clip must not be cut off at 20 s, and
  /// a 10 s clip must not stall 35 s past the point of knowing it failed.
  static Duration get fallbackTimeout => Duration(seconds: _seconds + 10);

  /// How long the background isolate waits for SosRecordingService to finish.
  /// Clip + 30 s margin, same reasoning.
  static Duration get nativeDeadline => Duration(seconds: _seconds + 30);

  static int _clamp(int v) => v.clamp(minSeconds, maxSeconds);

  /// Call once in main(), after WidgetsFlutterBinding.ensureInitialized().
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _seconds = _clamp(prefs.getInt(prefsKey) ?? _buildDefault);
    // Always write back so the Kotlin recorder reads the same number.
    await prefs.setInt(prefsKey, _seconds);
  }

  /// Runtime change (settings tile, remote config, field override).
  static Future<void> set(int value) async {
    _seconds = _clamp(value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(prefsKey, _seconds);
  }
}

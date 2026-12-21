import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';

/// Real internet reachability, not just "Wi-Fi is connected".
///
/// Android can report a connected interface while the network has no internet
/// (captive portal, dead mobile data, Render cold start). SOS sync must not
/// trust the interface state alone, so every transition is confirmed with a
/// cheap unauthenticated request to `/api/ping`.
class ConnectivityService extends ChangeNotifier {
  ConnectivityService({
    Dio? dio,
    Connectivity? connectivity,
    this.probeTimeout = const Duration(seconds: 6),
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: AppConfig.apiBaseUrl,
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 6),
                sendTimeout: const Duration(seconds: 6),
              ),
            ),
        _connectivity = connectivity ?? Connectivity();

  static final ConnectivityService instance = ConnectivityService();

  final Dio _dio;
  final Connectivity _connectivity;
  final Duration probeTimeout;

  final StreamController<bool> _changes =
      StreamController<bool>.broadcast(sync: true);

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _debounce;
  Timer? _periodicProbe;
  bool _started = false;
  bool _online = false;
  bool _probing = false;
  DateTime? _lastProbeAt;

  bool get isOnline => _online;
  bool get isStarted => _started;

  /// Emits only when the confirmed reachability state changes.
  Stream<bool> get changes => _changes.stream;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _subscription = _connectivity.onConnectivityChanged.listen(
      _handleInterfaces,
      onError: (_) {},
    );
    _periodicProbe = Timer.periodic(
      const Duration(seconds: 45),
      (_) => probe(force: true),
    );
    await probe(force: true);
  }

  Future<void> stop() async {
    _started = false;
    _debounce?.cancel();
    _periodicProbe?.cancel();
    await _subscription?.cancel();
    _subscription = null;
  }

  void _handleInterfaces(List<ConnectivityResult> results) {
    final hasInterface = results.any((r) => r != ConnectivityResult.none);
    if (!hasInterface) {
      _setOnline(false);
      return;
    }
    // Interface changes can arrive in bursts. Verify once after they settle.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1200), () {
      probe(force: true);
    });
  }

  /// Returns the confirmed online state. Concurrent callers share one probe.
  Future<bool> probe({bool force = false}) async {
    if (!_started && !force) return _online;
    if (_probing) return _online;

    final last = _lastProbeAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 5)) {
      return _online;
    }

    _probing = true;
    _lastProbeAt = DateTime.now();
    try {
      final response = await _dio
          .get<dynamic>(
            '/api/ping',
            options: Options(
              validateStatus: (status) => status != null && status < 500,
              receiveTimeout: probeTimeout,
              sendTimeout: probeTimeout,
            ),
          )
          .timeout(probeTimeout);
      final status = response.statusCode ?? 0;
      _setOnline(status >= 200 && status < 400);
      return _online;
    } catch (_) {
      _setOnline(false);
      return false;
    } finally {
      _probing = false;
    }
  }

  void _setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    if (!_changes.isClosed) _changes.add(value);
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _periodicProbe?.cancel();
    _subscription?.cancel();
    _changes.close();
    super.dispose();
  }
}

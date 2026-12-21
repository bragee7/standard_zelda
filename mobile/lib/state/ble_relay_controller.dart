// language: Dart, file: state/ble_relay_controller.dart, runtime: Flutter 3.41
// *UI-facing switch for the BLE relay. Thin by design: persistence and
// lifecycle live here, packet work lives in BleRelayService, origin
// sealing lives in BleSosListener. Nothing here touches the existing
// SOS controller or executor.*
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../services/ble/ble_packet_store.dart';
import '../services/ble/ble_relay_service.dart';
import '../services/ble/ble_sos_listener.dart';
import '../services/voice_guard_service.dart';

class BleRelayController extends ChangeNotifier {
  static final BleRelayController instance = BleRelayController._();

  static const _enabledPref = 'ble_relay_enabled';
  static const _log = 'ble-ui';

  BleRelayController._();

  bool _bootstrapped = false;
  bool _enabled = AppConfig.bleRelayEnabled;
  String _nativeState = 'unknown';
  int _pendingCount = 0;
  int _deliveredCount = 0;
  String? _lastError;
  StreamSubscription<BlePacketRow>? _packetSub;
  StreamSubscription<String>? _stateSub;

  bool get enabled => _enabled;
  bool get isBootstrapped => _bootstrapped;
  String get nativeState => _nativeState;
  int get pendingCount => _pendingCount;
  int get deliveredCount => _deliveredCount;
  String? get lastError => _lastError;

  Future<void> bootstrap() async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledPref) ?? AppConfig.bleRelayEnabled;
    } catch (e) {
      await VoiceGuardService.flog(_log, 'enabled-flag load failed: $e');
    }
    final relay = BleRelayService.instance;
    await relay.bootstrap(enabled: _enabled);
    _nativeState = relay.nativeState;
    _packetSub = relay.packetStored.listen((_) {
      unawaited(_refreshCounts());
    });
    _stateSub = relay.stateChanged.listen((state) {
      _nativeState = state;
      _lastError = relay.lastError;
      notifyListeners();
    });
    if (_enabled) BleSosListener.instance.start();
    await _refreshCounts();
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value && _bootstrapped) return;
    _enabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledPref, value);
    } catch (e) {
      await VoiceGuardService.flog(_log, 'enabled-flag save failed: $e');
    }
    if (value) {
      BleSosListener.instance.start();
    } else {
      BleSosListener.instance.stop();
    }
    await BleRelayService.instance.setEnabled(value);
    _nativeState = BleRelayService.instance.nativeState;
    _lastError = BleRelayService.instance.lastError;
    await _refreshCounts();
    notifyListeners();
  }

  Future<void> _refreshCounts() async {
    try {
      final counts = await BlePacketStore.instance.counts();
      _pendingCount = (counts[BlePacketStatus.queued] ?? 0) +
          (counts[BlePacketStatus.forwarded] ?? 0) +
          (counts[BlePacketStatus.received] ?? 0);
      _deliveredCount = counts[BlePacketStatus.delivered] ?? 0;
    } catch (e) {
      await VoiceGuardService.flog(_log, 'count refresh failed: $e');
    }
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_packetSub?.cancel());
    unawaited(_stateSub?.cancel());
    super.dispose();
  }
}

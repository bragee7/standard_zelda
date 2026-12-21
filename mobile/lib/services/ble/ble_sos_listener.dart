// language: Dart, file: services/ble/ble_sos_listener.dart, runtime: Flutter 3.41
// *Origin-side observer. Polls the executor's published state and, once a
// durable LocalSosRecord exists for the live session, seals one BLE
// packet per SOS (location refreshes re-seal with seq++ every ~60s).
// Read-only w.r.t. the executor: it never writes executor prefs, never
// touches the countdown/recording/upload state machine, and honours the
// cancel fence (a cancelled session's packet is deleted immediately).*
import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../sos_executor.dart';
import '../sos_local_store.dart';
import '../voice_guard_service.dart';
import 'ble_crypto_service.dart';
import 'ble_packet.dart';
import 'ble_packet_store.dart';
import 'ble_relay_service.dart';

class BleSosListener {
  static final BleSosListener instance = BleSosListener._();

  static const _log = 'ble-origin';
  static const _pollInterval = Duration(seconds: 2);
  static const _refreshInterval = Duration(seconds: 60);
  static const _uuid = Uuid();
  static const _activeStates = {'countdown', 'recording', 'sending'};

  Timer? _timer;
  bool _busy = false;
  final Map<String, int> _seqBySos = {};
  final Map<String, DateTime> _createdAtBySos = {};
  final Map<String, DateTime> _lastRefreshBySos = {};

  BleSosListener._();

  bool get isRunning => _timer != null;

  void start() {
    _timer ??= Timer.periodic(_pollInterval, (_) {
      unawaited(_tick());
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    if (_busy) return;
    _busy = true;
    try {
      await _pollOnce();
    } catch (e) {
      await VoiceGuardService.flog(_log, 'poll failed: $e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _pollOnce() async {
    final prefs = await SharedPreferences.getInstance();
    final state = prefs.getString(SosExecutor.stateKey) ?? '';
    final session = prefs.getString(SosExecutor.sessionIdKey) ?? '';
    if (session.isEmpty) return;

    final cancelled =
        prefs.getString(SosExecutor.cancelledSessionIdKey) ?? '';
    if (session == cancelled) {
      await _deletePacketForSession(session, reason: 'cancel fence');
      return;
    }
    if (!_activeStates.contains(state)) return;

    final record = await SosLocalStore.instance.getBySession(session);
    if (record == null || record.userId.isEmpty) return;

    // The direct path already landed this SOS: BLE has nothing to add.
    if (record.isSynced ||
        (record.serverCaseId != null && record.serverCaseId!.isNotEmpty)) {
      await _deletePacketForSession(session, reason: 'direct path synced');
      return;
    }

    final store = BlePacketStore.instance;
    final existing = await store.get(record.localId);
    final now = DateTime.now().toUtc();

    if (existing == null) {
      final createdAt = now;
      final packet = await _seal(record, seq: 0, createdAt: createdAt);
      await store.upsertOrigin(packet, seq: 0);
      _seqBySos[record.localId] = 0;
      _createdAtBySos[record.localId] = createdAt;
      _lastRefreshBySos[record.localId] = now;
      await VoiceGuardService.flog(
        _log,
        'origin packet sealed sos=${record.localId} session=$session',
      );
      await BleRelayService.instance.syncNative();
      unawaited(BleRelayService.instance.tryUploadAll());
      return;
    }

    final lastRefresh = _lastRefreshBySos[record.localId];
    if (lastRefresh == null || now.difference(lastRefresh) >= _refreshInterval) {
      final seq = (_seqBySos[record.localId] ?? existing.seq) + 1;
      final createdAt = _createdAtBySos[record.localId] ??
          DateTime.fromMillisecondsSinceEpoch(existing.createdAt, isUtc: true);
      final packet = await _seal(record, seq: seq, createdAt: createdAt);
      await store.upsertOrigin(packet, seq: seq);
      _seqBySos[record.localId] = seq;
      _lastRefreshBySos[record.localId] = now;
      await VoiceGuardService.flog(
        _log,
        'origin packet refreshed sos=${record.localId} seq=$seq',
      );
      await BleRelayService.instance.syncNative();
    }
  }

  Future<BlePacket> _seal(
    LocalSosRecord record, {
    required int seq,
    required DateTime createdAt,
  }) async {
    final crypto = BleCryptoService.instance;
    final deviceId = await crypto.deviceId();
    final expiresAt = createdAt
        .add(Duration(hours: AppConfig.bleRelayTtlHours))
        .toIso8601String();
    final locTs = record.capturedAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(record.capturedAt, isUtc: true)
            .toIso8601String()
        : createdAt.toIso8601String();
    final payload = BlePayload(
      sosId: record.localId,
      originUserId: record.userId,
      deviceId: deviceId,
      latitude: double.tryParse(record.latitude),
      longitude: double.tryParse(record.longitude),
      accuracyM: null,
      locTs: locTs,
      trigger: record.triggerType.isEmpty ? 'manual' : record.triggerType,
      seq: seq,
      createdAt: createdAt.toIso8601String(),
      expiresAt: expiresAt,
      appVersion: record.appVersion ?? '',
    );
    return crypto.encryptPacket(
      payload: payload,
      packetId: _uuid.v4(),
      hopCount: 0,
      maxHops: AppConfig.bleRelayMaxHops,
    );
  }

  Future<void> _deletePacketForSession(String session,
      {required String reason}) async {
    final record = await SosLocalStore.instance.getBySession(session);
    if (record == null) return;
    final store = BlePacketStore.instance;
    if (await store.exists(record.localId)) {
      await store.delete(record.localId);
      _seqBySos.remove(record.localId);
      _createdAtBySos.remove(record.localId);
      _lastRefreshBySos.remove(record.localId);
      await VoiceGuardService.flog(
        _log,
        'origin packet deleted ($reason) sos=${record.localId}',
      );
      await BleRelayService.instance.syncNative();
    }
  }
}

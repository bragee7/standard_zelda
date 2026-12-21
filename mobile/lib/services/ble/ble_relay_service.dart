// language: Dart, file: services/ble/ble_relay_service.dart, runtime: Flutter 3.41
// *The Dart brain of the BLE relay: packet validation, signature check,
// durable store, forwarding decisions, internet detection and the
// server upload with ACK-gated DELIVERED. All radio work (advertising,
// scanning, GATT) lives in Kotlin behind the `zelda/ble_relay` channel -
// this file never touches Bluetooth APIs directly.*
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as hash_pkg;
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../../core/api_client.dart';
import '../../core/connectivity_service.dart';
import '../voice_guard_service.dart';
import 'ble_crypto_service.dart';
import 'ble_forwarder.dart';
import 'ble_packet.dart';
import 'ble_packet_store.dart';

class BleRelayService {
  static final BleRelayService instance = BleRelayService._();

  static const MethodChannel _channel = MethodChannel('zelda/ble_relay');
  static const _uuid = Uuid();
  static const _log = 'ble-relay';

  /// How long DELIVERED rows stay advertised as gossip so neighbours can
  /// drop their copies before the server ACK would otherwise have to
  /// race them.
  static const deliveredGossipWindow = Duration(minutes: 10);

  final BlePacketStore _store = BlePacketStore.instance;
  final BleCryptoService _crypto = BleCryptoService.instance;

  bool _bootstrapped = false;
  bool _enabled = false;
  bool _uploading = false;
  String _nativeState = 'unknown';
  String? _lastError;
  Timer? _uploadTimer;
  StreamSubscription<bool>? _connSub;

  final StreamController<BlePacketRow> _packetStored =
      StreamController<BlePacketRow>.broadcast();
  final StreamController<String> _stateChanged =
      StreamController<String>.broadcast();

  BleRelayService._();

  bool get enabled => _enabled;
  bool get isBootstrapped => _bootstrapped;
  String get nativeState => _nativeState;
  String? get lastError => _lastError;
  BlePacketStore get store => _store;

  /// Fires after a relayed packet was validated, stored and prepared for
  /// forwarding.
  Stream<BlePacketRow> get packetStored => _packetStored.stream;

  /// Native transport state changes (running/scanning/bluetoothOff/...).
  Stream<String> get stateChanged => _stateChanged.stream;

  Future<void> bootstrap({required bool enabled}) async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    _enabled = enabled;
    _channel.setMethodCallHandler(_onNativeCall);
    try {
      await _store.initialize();
    } catch (e) {
      await VoiceGuardService.flog(_log, 'packet store init failed: $e');
    }
    // Best-effort server key refresh + device-key registration. Bounded so
    // a cold/offline boot can never stall app start (ApiClient allows 60s
    // connect timeouts).
    unawaited(_crypto
        .refreshServerPubkeys()
        .timeout(const Duration(seconds: 5), onTimeout: () {}));
    unawaited(_crypto
        .registerDeviceKey()
        .timeout(const Duration(seconds: 5), onTimeout: () => false));
    _uploadTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(tryUploadAll());
    });
    _connSub = ConnectivityService.instance.changes.listen((online) {
      if (online) unawaited(tryUploadAll());
    });
    if (_enabled) {
      unawaited(startNative());
      unawaited(tryUploadAll());
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    if (value) {
      await startNative();
      unawaited(tryUploadAll());
    } else {
      try {
        await _channel.invokeMethod('stop');
      } catch (e) {
        await VoiceGuardService.flog(_log, 'native stop failed: $e');
      }
      _setNativeState('stopped');
    }
  }

  Future<bool> requestPermissions() async {
    try {
      final statuses = await Future.wait([
        Permission.bluetoothScan.status,
        Permission.bluetoothAdvertise.status,
        Permission.bluetoothConnect.status,
      ]);
      if (statuses.every((s) => s.isGranted)) return true;
      final requested = await [
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
      ].request();
      final ok = requested.values.every((s) => s.isGranted || s.isLimited);
      if (!ok) {
        _lastError = 'Bluetooth permission denied';
        _setNativeState('permissionDenied');
      }
      return ok;
    } catch (e) {
      _lastError = 'Bluetooth permission check failed: $e';
      return false;
    }
  }

  Future<void> startNative() async {
    if (!await requestPermissions()) return;
    try {
      await _channel.invokeMethod('start');
      await syncNative();
    } catch (e) {
      _lastError = 'native BLE start failed: $e';
      _setNativeState('error');
      await VoiceGuardService.flog(_log, 'native start failed: $e');
    }
  }

  String _ownHashHex(String deviceId) {
    final digest = hash_pkg.sha256.convert(utf8.encode(deviceId)).bytes;
    return digest
        .take(6)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  /// Push the current store contents to Kotlin: active packets to
  /// advertise/serve, recently delivered ones as gossip, plus our own
  /// hash so the scanner can skip handing packets straight back.
  Future<void> syncNative() async {
    if (!_bootstrapped) return;
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await _store.purgeExpired(nowMs);
      final active = await _store.listActive(nowMs);
      final delivered = await _store.listDeliveredSince(
        nowMs - deliveredGossipWindow.inMilliseconds,
      );
      final deviceId = await _crypto.deviceId();
      await _channel.invokeMethod('setPackets', {
        'ownHashHex': _ownHashHex(deviceId),
        'packets': [
          for (final row in active) _nativePacketArg(row, delivered: false),
          for (final row in delivered) _nativePacketArg(row, delivered: true),
        ],
      });
    } catch (e) {
      await VoiceGuardService.flog(_log, 'syncNative failed: $e');
    }
  }

  Map<String, Object?> _nativePacketArg(BlePacketRow row,
      {required bool delivered}) {
    return {
      'sosId': row.sosId,
      'packetId': row.packet.packetId,
      'sosHashHex': row.packet.sosHashHex,
      'packetHashHex': row.packet.packetHashHex,
      'prevHopHashHex': row.packet.prevHopHashHex,
      'hopCount': row.packet.hopCount,
      'delivered': delivered,
      'packetJson': row.packetJson,
    };
  }

  /// Upload every due packet through the verified-internet path. A row
  /// becomes DELIVERED only when the server ACKs with a case_id; anything
  /// else keeps the row queued with exponential backoff.
  Future<void> tryUploadAll() async {
    if (_uploading || !_bootstrapped) return;
    if (!ConnectivityService.instance.isOnline) return;
    final token = await ApiClient.getToken();
    if (token == null || token.isEmpty) return;
    _uploading = true;
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final due = await _store.listForUpload(nowMs);
      for (final row in due) {
        await _uploadOne(row);
      }
    } catch (e) {
      await VoiceGuardService.flog(_log, 'upload sweep failed: $e');
    } finally {
      _uploading = false;
    }
  }

  Future<void> _uploadOne(BlePacketRow row) async {
    try {
      final resp = await ApiClient.instance.post('/sos/ble-relay', {
        'packet': row.packet.toJson(),
      });
      final data = resp.data;
      final caseId = data is Map ? data['case_id']?.toString() : null;
      if (caseId != null && caseId.isNotEmpty) {
        await _store.markDelivered(row.sosId, caseId);
        await VoiceGuardService.flog(
          _log,
          'DELIVERED sos=${row.sosId} case=$caseId hops=${row.packet.hopCount}',
        );
        await syncNative();
      } else {
        // 2xx without a case_id breaks the ACK contract - treat as
        // transient so we never mark delivered on an ambiguous reply.
        await _recordFailure(row, 'ack without case_id', permanent: false);
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      const permanent = {400, 403, 404, 410, 422};
      final isPermanent = status != null && permanent.contains(status);
      await _recordFailure(
        row,
        'HTTP ${status ?? 'network'}: ${e.message ?? e.type.name}',
        permanent: isPermanent,
      );
    } catch (e) {
      await _recordFailure(row, '$e', permanent: false);
    }
  }

  Future<void> _recordFailure(
    BlePacketRow row,
    String error, {
    required bool permanent,
  }) async {
    final shift = min(row.attempts, 4);
    final delaySec = min(300, 30 << shift);
    final nextRetry =
        DateTime.now().millisecondsSinceEpoch + delaySec * 1000;
    await _store.recordUploadFailure(
      row.sosId,
      error,
      permanent: permanent,
      nextRetryAtMs: permanent ? null : nextRetry,
    );
    await VoiceGuardService.flog(
      _log,
      'upload ${permanent ? 'FAILED(permanent)' : 'retry in ${delaySec}s'} '
      'sos=${row.sosId}: $error',
    );
    if (!permanent) await syncNative();
  }

  Future<dynamic> _onNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onPacketReceived':
        final json = (call.arguments as Map?)?['packetJson']?.toString();
        if (json != null && json.isNotEmpty) {
          await _handleIncomingPacketJson(json);
        }
        return true;
      case 'onTransportAck':
        final args = (call.arguments as Map?) ?? const {};
        await VoiceGuardService.flog(
          _log,
          'transport ACK sos=${args['sosId']} packet=${args['packetId']} '
          '(retained until server ACK or expiry)',
        );
        return true;
      case 'onStateChanged':
        final state =
            ((call.arguments as Map?)?['state']?.toString()) ?? 'unknown';
        _lastError =
            (call.arguments as Map?)?['message']?.toString() ?? _lastError;
        _setNativeState(state);
        return true;
      default:
        return null;
    }
  }

  void _setNativeState(String state) {
    if (_nativeState == state) return;
    _nativeState = state;
    if (!_stateChanged.isClosed) _stateChanged.add(state);
  }

  /// Validate, signature-check, dedupe, store and prepare a relayed
  /// packet for forwarding. Returns true when a new row was accepted.
  Future<bool> _handleIncomingPacketJson(String json) async {
    try {
      final packet = BlePacket.decode(json);
      final now = DateTime.now().toUtc();
      final structural = BlePacket.validateOuter(packet, now);
      if (structural != null) {
        await VoiceGuardService.flog(_log, 'rejected packet: $structural');
        return false;
      }
      if (!await BleCryptoService.verifyPacketSignature(packet)) {
        await VoiceGuardService.flog(_log, 'rejected packet: bad signature');
        return false;
      }
      final deviceId = await _crypto.deviceId();
      if (packet.prevHopRef == deviceId) {
        await VoiceGuardService.flog(
          _log,
          'skip packet we forwarded ourselves sos=${packet.sosId}',
        );
        return false;
      }
      final inserted = await _store.insertRelay(packet);
      if (!inserted) return false;
      final existing = await _store.get(packet.sosId);
      final decision = BleForwarder.decide(
        packet,
        now: now,
        alreadyDelivered:
            existing?.status == BlePacketStatus.delivered,
      );
      BlePacketRow? storedRow = existing;
      if (decision.allowed) {
        final forwarded = BleForwarder.prepareForward(
          packet,
          ownRef: deviceId,
          newPacketId: _uuid.v4(),
        );
        await _store.markForwarded(forwarded);
        storedRow = await _store.get(packet.sosId);
      } else {
        await VoiceGuardService.flog(
          _log,
          'stored without forwarding (${decision.reason}) sos=${packet.sosId}',
        );
      }
      await syncNative();
      final row = storedRow ?? await _store.get(packet.sosId);
      if (row != null && !_packetStored.isClosed) {
        _packetStored.add(row);
      }
      unawaited(tryUploadAll());
      return true;
    } catch (e) {
      await VoiceGuardService.flog(_log, 'incoming packet handling failed: $e');
      return false;
    }
  }

  Future<void> dispose() async {
    _uploadTimer?.cancel();
    await _connSub?.cancel();
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
    await _packetStored.close();
    await _stateChanged.close();
  }
}

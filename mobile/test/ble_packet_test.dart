// Pure BLE relay packet + forwarding policy tests (no platform deps).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zelda_guardian/services/ble/ble_forwarder.dart';
import 'package:zelda_guardian/services/ble/ble_packet.dart';

String b64OfLen(int n) => base64Encode(List<int>.filled(n, 7));

BlePacket packet({
  int hopCount = 0,
  int maxHops = 10,
  String? expiresAt,
  String? deviceSigB64,
  String sosId = '11111111-2222-4333-8444-555555555555',
}) {
  return BlePacket(
    v: 1,
    sosId: sosId,
    packetId: 'pkt-1',
    keyId: 'v1',
    hopCount: hopCount,
    maxHops: maxHops,
    expiresAt: expiresAt ?? '2027-01-01T00:00:00.000Z',
    prevHopRef: '',
    ephPubB64: b64OfLen(32),
    wrappedB64: b64OfLen(60),
    payloadB64: b64OfLen(320),
    devicePubB64: b64OfLen(32),
    deviceSigB64: deviceSigB64 ?? b64OfLen(64),
  );
}

void main() {
  final now = DateTime.utc(2026, 12, 19, 12);

  group('BlePacket.validateOuter', () {
    test('accepts a well-formed packet', () {
      expect(BlePacket.validateOuter(packet(), now), isNull);
    });

    test('rejects an expired packet', () {
      final p = packet(expiresAt: '2026-12-19T11:00:00.000Z');
      expect(BlePacket.validateOuter(p, now), 'packet expired');
    });

    test('rejects a bad signature length', () {
      final p = packet(deviceSigB64: b64OfLen(10));
      expect(BlePacket.validateOuter(p, now), 'bad device signature');
    });

    test('rejects a malformed sos_id', () {
      final p = packet(sosId: 'no spaces allowed!');
      expect(BlePacket.validateOuter(p, now), 'bad sos_id');
    });
  });

  group('BlePacket.forwarded', () {
    test('increments hop, swaps packet id, keeps ciphertext identical', () {
      final original = packet(hopCount: 2);
      final fwd = original.forwarded(newPacketId: 'pkt-2', ownRef: 'dev-relay-9');

      expect(fwd.hopCount, 3);
      expect(fwd.packetId, 'pkt-2');
      expect(fwd.prevHopRef, 'dev-relay-9');
      expect(fwd.sosId, original.sosId);
      expect(fwd.ephPubB64, original.ephPubB64);
      expect(fwd.wrappedB64, original.wrappedB64);
      expect(fwd.payloadB64, original.payloadB64);
      expect(fwd.devicePubB64, original.devicePubB64);
      expect(fwd.deviceSigB64, original.deviceSigB64);
      expect(BlePacket.validateOuter(fwd, now), isNull);
    });

    test('json round-trips through encode/decode', () {
      final p = packet(hopCount: 4);
      final back = BlePacket.decode(p.encode());
      expect(back.toJson(), p.toJson());
    });
  });

  group('BleForwarder.decide', () {
    test('allows a healthy relayed packet', () {
      final d = BleForwarder.decide(packet(hopCount: 1), now: now);
      expect(d.allowed, isTrue);
      expect(d.reject, isNull);
    });

    test('rejects the origin packet (advertised as-is, never forwarded)',
        () {
      final d =
          BleForwarder.decide(packet(), now: now, isOwnOrigin: true);
      expect(d.allowed, isFalse);
      expect(d.reject, BleForwardReject.ownPacket);
    });

    test('rejects when the hop budget is exhausted', () {
      final d =
          BleForwarder.decide(packet(hopCount: 10, maxHops: 10), now: now);
      expect(d.allowed, isFalse);
      expect(d.reject, BleForwardReject.hopsExhausted);
    });

    test('rejects an expired packet distinctly', () {
      final d = BleForwarder.decide(
        packet(expiresAt: '2026-12-19T11:00:00.000Z'),
        now: now,
      );
      expect(d.allowed, isFalse);
      expect(d.reject, BleForwardReject.expired);
    });

    test('rejects an already-delivered sos_id', () {
      final d = BleForwarder.decide(
        packet(hopCount: 1),
        now: now,
        alreadyDelivered: true,
      );
      expect(d.allowed, isFalse);
      expect(d.reject, BleForwardReject.alreadyDelivered);
    });

    test('prepareForward produces the onward envelope', () {
      final fwd = BleForwarder.prepareForward(
        packet(hopCount: 0),
        ownRef: 'dev-this-phone',
        newPacketId: 'pkt-next',
      );
      expect(fwd.hopCount, 1);
      expect(fwd.packetId, 'pkt-next');
      expect(fwd.prevHopRef, 'dev-this-phone');
    });
  });
}

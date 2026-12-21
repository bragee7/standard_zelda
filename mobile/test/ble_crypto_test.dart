// Cross-language BLE relay crypto test.
//
// Reproduces the committed spike vector (test/ble_spike_vector.json) which
// was produced by the Dart `cryptography` package and independently
// decrypted by Node node:crypto (see server/tools/verify_ble_vector.js).
// If this test and the Node verifier both pass, Flutter <-> Node interop
// for the relay envelope is proven for the frozen v1 scheme.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zelda_guardian/services/ble/ble_crypto_service.dart';
import 'package:zelda_guardian/services/ble/ble_packet.dart';

Uint8List hexDecode(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String hexEncode(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, dynamic> v;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    final file = File('test/ble_spike_vector.json');
    v = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  });

  Future<BlePacket> encryptVector() {
    final payload = BlePayload(
      sosId: v['sos_id'] as String,
      originUserId: '42',
      deviceId: 'dev-test-1',
      latitude: 13.0827,
      longitude: 80.2707,
      accuracyM: 12.5,
      locTs: '2026-12-19T10:00:00.000Z',
      trigger: 'voice',
      seq: 0,
      createdAt: '2026-12-19T10:00:00.000Z',
      expiresAt: '2026-12-20T10:00:00.000Z',
      appVersion: '',
    );
    return BleCryptoService.instance.encryptPacket(
      payload: payload,
      packetId: 'pkt-vector-1',
      hopCount: 0,
      maxHops: 10,
      payloadJsonOverride: v['expected_payload'] as String,
      keyIdOverride: 'v1',
      serverPubB64Override: base64Encode(hexDecode(v['server_pub_hex'] as String)),
      // TEST-ONLY fixed seeds from the spike (never used in production).
      deviceSeedOverride:
          hexDecode('505152535455565758595a5b5c5d5e5f606162636465666768696a6b6c6d6e6f'),
      ephSeedOverride:
          hexDecode('a0a1a2a3a4a5a6a7a8a9aaabacadaeafb0b1b2b3b4b5b6b7b8b9babbbcbdbebf'),
      sosKeyOverride:
          hexDecode('202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f'),
      wrapNonceOverride: hexDecode(v['wrap_nonce_hex'] as String),
      payloadNonceOverride: hexDecode(v['payload_nonce_hex'] as String),
    );
  }

  test('encryptPacket reproduces the spike vector byte-for-byte', () async {
    final pkt = await encryptVector();

    expect(hexEncode(base64Decode(pkt.ephPubB64)), v['eph_pub_hex'],
        reason: 'ephemeral X25519 public key');
    expect(hexEncode(base64Decode(pkt.wrappedB64)), v['wrapped_hex'],
        reason: 'wrapped SOS key box (nonce||ct||mac)');
    expect(
      hexEncode(base64Decode(pkt.payloadB64)),
      '${v['payload_nonce_hex']}${v['payload_ct_hex']}${v['payload_mac_hex']}',
      reason: 'payload box (nonce||ct||mac)',
    );
    expect(hexEncode(base64Decode(pkt.devicePubB64)), v['device_pub_hex'],
        reason: 'device Ed25519 public key');
    expect(hexEncode(base64Decode(pkt.deviceSigB64)), v['device_sig_hex'],
        reason: 'device signature over container hash');
    expect(
      hexEncode(BleCryptoService.containerHashFor(pkt)),
      v['container_hash_hex'],
      reason: 'signed container hash',
    );
  });

  test('signature verifies, and a tampered payload fails verification',
      () async {
    final pkt = await encryptVector();
    expect(await BleCryptoService.verifyPacketSignature(pkt), isTrue);

    final raw = base64Decode(pkt.payloadB64);
    raw[20] = raw[20] ^ 0xFF;
    final tampered = BlePacket(
      v: pkt.v,
      sosId: pkt.sosId,
      packetId: pkt.packetId,
      keyId: pkt.keyId,
      hopCount: pkt.hopCount,
      maxHops: pkt.maxHops,
      expiresAt: pkt.expiresAt,
      prevHopRef: pkt.prevHopRef,
      ephPubB64: pkt.ephPubB64,
      wrappedB64: pkt.wrappedB64,
      payloadB64: base64Encode(raw),
      devicePubB64: pkt.devicePubB64,
      deviceSigB64: pkt.deviceSigB64,
    );
    expect(await BleCryptoService.verifyPacketSignature(tampered), isFalse);
  });
}

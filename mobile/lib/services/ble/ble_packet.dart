// language: Dart, file: services/ble/ble_packet.dart, runtime: Flutter 3.41
// *The outer packet is the ONLY thing a relay can read. Everything
// sensitive (origin user, GPS, trigger) lives inside the AES-256-GCM
// payload sealed by BleCryptoService. Relays may change hop_count,
// packet_id and prev_hop_ref (transport metadata) and MUST forward the
// ciphertext fields byte-for-byte - the device signature covers them.*
import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto_pkg;

/// Relay-visible packet envelope. `sosId` is the origin's
/// LocalSosRecord.localId (UUID v4) - the same value the direct path
/// sends as `clientReference`, so the server dedupes BLE and direct
/// arrivals into ONE case.
class BlePacket {
  final int v;
  final String sosId;
  final String packetId;
  final String keyId;
  final int hopCount;
  final int maxHops;

  /// ISO-8601 UTC. Relay-visible so hops can drop dead packets without
  /// decrypting. The signed payload carries the same instant.
  final String expiresAt;
  final String prevHopRef;

  /// base64 raw 32-byte ephemeral X25519 public key.
  final String ephPubB64;

  /// base64 SecretBox concatenation (nonce||ciphertext||mac) of the
  /// wrapped per-SOS key.
  final String wrappedB64;

  /// base64 SecretBox concatenation of the encrypted payload JSON.
  final String payloadB64;

  /// base64 raw 32-byte Ed25519 public key of the origin device.
  final String devicePubB64;

  /// base64 Ed25519 signature over SHA256(payloadBox||wrappedBox||
  /// ephPub||AAD). Verified by relays (internal consistency) and by the
  /// server against the registered device key (origin authentication).
  final String deviceSigB64;

  const BlePacket({
    required this.v,
    required this.sosId,
    required this.packetId,
    required this.keyId,
    required this.hopCount,
    required this.maxHops,
    required this.expiresAt,
    required this.prevHopRef,
    required this.ephPubB64,
    required this.wrappedB64,
    required this.payloadB64,
    required this.devicePubB64,
    required this.deviceSigB64,
  });

  DateTime get expiresAtDate => DateTime.parse(expiresAt);
  bool isExpiredAt(DateTime now) => !expiresAtDate.isAfter(now);
  bool get hopsExhausted => hopCount >= maxHops;

  /// 6-byte advertisement identity for sos_id (first 6 bytes of
  /// SHA-256(sos_id)). Advertisements carry hashes only - never the id,
  /// never GPS, never user data.
  String get sosHashHex => _hash6(sosId);

  /// 6-byte advertisement identity for this hop's packet_id.
  String get packetHashHex => _hash6(packetId);

  /// 6-byte advertisement identity for the previous hop's device ref
  /// ('' when this device is the origin). Lets a scanner skip handing
  /// the packet straight back to the phone it came from.
  String get prevHopHashHex =>
      prevHopRef.isEmpty ? '' : _hash6(prevHopRef);

  static String _hash6(String s) {
    final digest = crypto_pkg.sha256.convert(utf8.encode(s)).bytes;
    return digest.take(6).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Relay forwarding copy: hop_count +1, fresh per-hop packet_id,
  /// prev_hop_ref = the forwarding device. Ciphertext untouched.
  BlePacket forwarded({
    required String newPacketId,
    required String ownRef,
  }) {
    return BlePacket(
      v: v,
      sosId: sosId,
      packetId: newPacketId,
      keyId: keyId,
      hopCount: hopCount + 1,
      maxHops: maxHops,
      expiresAt: expiresAt,
      prevHopRef: ownRef,
      ephPubB64: ephPubB64,
      wrappedB64: wrappedB64,
      payloadB64: payloadB64,
      devicePubB64: devicePubB64,
      deviceSigB64: deviceSigB64,
    );
  }

  Map<String, dynamic> toJson() => {
        'v': v,
        'sos_id': sosId,
        'packet_id': packetId,
        'key_id': keyId,
        'hop_count': hopCount,
        'max_hops': maxHops,
        'expires_at': expiresAt,
        'prev_hop_ref': prevHopRef,
        'eph_pub_b64': ephPubB64,
        'wrapped_b64': wrappedB64,
        'payload_b64': payloadB64,
        'device_pub_b64': devicePubB64,
        'device_sig_b64': deviceSigB64,
      };

  String encode() => jsonEncode(toJson());

  static BlePacket decode(String encoded) =>
      BlePacket.fromJson(jsonDecode(encoded) as Map<String, dynamic>);

  factory BlePacket.fromJson(Map<String, dynamic> j) {
    String s(String k) => (j[k] as String?) ?? '';
    int i(String k) => (j[k] as num?)?.toInt() ?? 0;
    return BlePacket(
      v: i('v'),
      sosId: s('sos_id'),
      packetId: s('packet_id'),
      keyId: s('key_id'),
      hopCount: i('hop_count'),
      maxHops: i('max_hops'),
      expiresAt: s('expires_at'),
      prevHopRef: s('prev_hop_ref'),
      ephPubB64: s('eph_pub_b64'),
      wrappedB64: s('wrapped_b64'),
      payloadB64: s('payload_b64'),
      devicePubB64: s('device_pub_b64'),
      deviceSigB64: s('device_sig_b64'),
    );
  }

  /// Structural validation for untrusted (relay-received) packets.
  /// Returns a rejection reason, or null when the shape is acceptable.
  /// Size caps keep a hostile peer from making the store hold unbounded
  /// blobs: a real packet is ~1.5 KB encoded.
  static String? validateOuter(BlePacket p, DateTime now) {
    if (p.v != 1) return 'unsupported packet version ${p.v}';
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:-]{7,119}$').hasMatch(p.sosId)) {
      return 'bad sos_id';
    }
    if (p.packetId.isEmpty || p.packetId.length > 64) return 'bad packet_id';
    if (p.keyId.isEmpty || p.keyId.length > 16) return 'bad key_id';
    if (p.hopCount < 0 || p.hopCount > 50) return 'bad hop_count';
    if (p.maxHops < 1 || p.maxHops > 50) return 'bad max_hops';
    if (p.hopCount > p.maxHops) return 'hop_count exceeds max_hops';
    try {
      if (p.isExpiredAt(now)) return 'packet expired';
    } catch (_) {
      return 'bad expires_at';
    }
    if (!_decodesTo(p.ephPubB64, 32)) return 'bad ephemeral pubkey';
    if (!_decodesTo(p.devicePubB64, 32)) return 'bad device pubkey';
    if (!_decodesTo(p.deviceSigB64, 64)) return 'bad device signature';
    if (!_decodesMin(p.wrappedB64, 32 + 12 + 16)) return 'bad wrapped key';
    if (!_decodesMin(p.payloadB64, 12 + 16 + 1)) return 'bad payload';
    if (p.payloadB64.length > 16384) return 'payload too large';
    return null;
  }

  static bool _decodesTo(String b64, int bytes) {
    try {
      return base64Decode(b64).length == bytes;
    } catch (_) {
      return false;
    }
  }

  static bool _decodesMin(String b64, int bytes) {
    try {
      return base64Decode(b64).length >= bytes;
    } catch (_) {
      return false;
    }
  }
}

/// The sensitive origin document, sealed inside payloadB64. Built only
/// by the origin device; read only by the server.
class BlePayload {
  final String sosId;
  final String originUserId;
  final String deviceId;
  final double? latitude;
  final double? longitude;
  final double? accuracyM;

  /// ISO-8601 UTC fix time. Monotonicity anchor: the server never lets
  /// an older loc_ts overwrite a newer stored fix for the same case.
  final String? locTs;
  final String trigger;
  final int seq;
  final String createdAt;
  final String expiresAt;
  final String appVersion;

  const BlePayload({
    required this.sosId,
    required this.originUserId,
    required this.deviceId,
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.locTs,
    required this.trigger,
    required this.seq,
    required this.createdAt,
    required this.expiresAt,
    required this.appVersion,
  });

  Map<String, dynamic> toJson() => {
        'v': 1,
        'sos_id': sosId,
        'origin_user_id': originUserId,
        'device_id': deviceId,
        'latitude': latitude,
        'longitude': longitude,
        'accuracy_m': accuracyM,
        'loc_ts': locTs,
        'trigger': trigger,
        'seq': seq,
        'created_at': createdAt,
        'expires_at': expiresAt,
        'packet_version': 1,
        'status': 'ACTIVE',
        'app_version': appVersion,
      };

  String encode() => jsonEncode(toJson());
}

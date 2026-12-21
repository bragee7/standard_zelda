// language: Dart, file: services/ble/ble_crypto_service.dart, runtime: Flutter 3.41
// *Frozen v1 scheme (cross-validated Dart cryptography 2.9.0 <-> Node
// node:crypto, vector in test/ble_spike_vector.json):
//   AAD       = utf8('zelda-ble-v1|<keyId>|<sosId>')
//   wrapSalt  = utf8(sosId), wrapInfo = utf8('zelda-ble-wrap-v1|<keyId>')
//   ephemeral X25519 -> ECDH -> HKDF-SHA256 -> wrapKey
//   random per-SOS AES-256 key wrapped with AES-256-GCM(wrapKey)
//   payload JSON encrypted with AES-256-GCM(sosKey), same AAD
//   device Ed25519 signs SHA256(payloadBox||wrappedBox||ephPub||AAD)
// Relays never see keys or plaintext. The server is the only decryptor.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as hash_pkg;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import 'ble_packet.dart';

class BleCryptoService {
  static final BleCryptoService instance = BleCryptoService._();

  static const _seedKey = 'ble_device_seed_b64';
  static const _deviceIdKey = 'ble_device_id';
  static const _pubCachePrefix = 'ble_server_pub_';
  static const _currentKeyIdPref = 'ble_server_pub_current';

  final FlutterSecureStorage _secure;
  final Uuid _uuid;
  final Random _rng = Random.secure();
  KeyPair? _cachedDevicePair;

  BleCryptoService._()
      : _secure = const FlutterSecureStorage(),
        _uuid = const Uuid();

  /// Test seam: injectable storage/uuid so unit tests never touch the
  /// platform keychain.
  @visibleForTesting
  BleCryptoService.forTest({FlutterSecureStorage? secure, Uuid? uuid})
      : _secure = secure ?? const FlutterSecureStorage(),
        _uuid = uuid ?? const Uuid();

  Uint8List _randomBytes(int n) =>
      Uint8List.fromList(List<int>.generate(n, (_) => _rng.nextInt(256)));

  /// Stable per-install device identifier. This is a random UUID, not a
  /// hardware id - it only binds the Ed25519 keypair to a server-side
  /// registration row.
  Future<String> deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_deviceIdKey);
    if (id == null || id.isEmpty) {
      id = _uuid.v4();
      await prefs.setString(_deviceIdKey, id);
    }
    return id;
  }

  Future<Uint8List> _deviceSeed({Uint8List? override}) async {
    if (override != null) return override;
    var stored = await _secure.read(key: _seedKey);
    if (stored == null || stored.isEmpty) {
      stored = base64Encode(_randomBytes(32));
      await _secure.write(key: _seedKey, value: stored);
    }
    return Uint8List.fromList(base64Decode(stored));
  }

  Future<KeyPair> _deviceKeyPair({Uint8List? seedOverride}) async {
    if (seedOverride != null) {
      return Ed25519().newKeyPairFromSeed(seedOverride);
    }
    final cached = _cachedDevicePair;
    if (cached != null) return cached;
    final seed = await _deviceSeed();
    final pair = await Ed25519().newKeyPairFromSeed(seed);
    _cachedDevicePair = pair;
    return pair;
  }

  Future<String> devicePubB64({Uint8List? seedOverride}) async {
    final pair = await _deviceKeyPair(seedOverride: seedOverride);
    final pub = await pair.extractPublicKey() as SimplePublicKey;
    return base64Encode(pub.bytes);
  }

  /// Current server X25519 key for NEW packets: cached fetched key when
  /// available, else the embedded v1 bootstrap from AppConfig. Never throws.
  Future<({String keyId, String pubB64})> currentServerKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keyId = prefs.getString(_currentKeyIdPref);
      if (keyId != null && keyId.isNotEmpty) {
        final pub = prefs.getString('$_pubCachePrefix$keyId');
        if (pub != null && pub.isNotEmpty) {
          return (keyId: keyId, pubB64: pub);
        }
      }
    } catch (_) {
      // Fall through to embedded bootstrap.
    }
    return (keyId: AppConfig.bleRelayKeyId, pubB64: AppConfig.bleRelayPubV1);
  }

  /// Refresh server public keys (rotation support). Best-effort: any
  /// failure keeps the cache/bootstrap untouched.
  Future<void> refreshServerPubkeys() async {
    try {
      final resp = await ApiClient.instance.get('/sos/ble-relay/pubkey');
      final data = resp.data;
      if (data is! Map) return;
      final keys = data['keys'];
      if (keys is! List) return;
      final prefs = await SharedPreferences.getInstance();
      for (final entry in keys) {
        if (entry is! Map) continue;
        final keyId = '${entry['key_id'] ?? ''}';
        final pub = '${entry['pubkey_b64'] ?? ''}';
        if (keyId.isEmpty || pub.isEmpty) continue;
        await prefs.setString('$_pubCachePrefix$keyId', pub);
        if (entry['current'] == true) {
          await prefs.setString(_currentKeyIdPref, keyId);
        }
      }
    } catch (_) {
      // Offline or unauthenticated: bootstrap key remains valid.
    }
  }

  /// Register this device's Ed25519 public key with the server under the
  /// currently signed-in user. Required before the server will accept a
  /// BLE packet from this device as origin. Returns false when logged out.
  Future<bool> registerDeviceKey() async {
    try {
      final token = await ApiClient.getToken();
      if (token == null || token.isEmpty) return false;
      final resp = await ApiClient.instance.post('/sos/ble-relay/device-key', {
        'device_id': await deviceId(),
        'pubkey_b64': await devicePubB64(),
      });
      return resp.statusCode != null &&
          resp.statusCode! >= 200 &&
          resp.statusCode! < 300;
    } catch (_) {
      return false;
    }
  }

  static List<int> aadFor(String keyId, String sosId) =>
      utf8.encode('zelda-ble-v1|$keyId|$sosId');

  /// SHA256 over the exact concatenation the device signs. Pure function of
  /// the outer fields so relays and the server recompute it identically.
  static Uint8List containerHashFor(BlePacket p) {
    final aad = aadFor(p.keyId, p.sosId);
    final digest = hash_pkg.sha256.convert([
      ...base64Decode(p.payloadB64),
      ...base64Decode(p.wrappedB64),
      ...base64Decode(p.ephPubB64),
      ...aad,
    ]).bytes;
    return Uint8List.fromList(digest);
  }

  /// Relay-side internal consistency check: does the signature match the
  /// ciphertext and the claimed device public key? (Origin authentication
  /// against the REGISTERED key happens server-side.)
  static Future<bool> verifyPacketSignature(BlePacket p) async {
    try {
      final pubBytes = base64Decode(p.devicePubB64);
      final sigBytes = base64Decode(p.deviceSigB64);
      if (pubBytes.length != 32 || sigBytes.length != 64) return false;
      return await Ed25519().verify(
        containerHashFor(p),
        signature: Signature(
          sigBytes,
          publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// Encrypt [payload] into a relay packet. All randomness comes from
  /// Random.secure() except the @visibleForTesting overrides, which exist
  /// solely to reproduce the committed cross-language test vector.
  Future<BlePacket> encryptPacket({
    required BlePayload payload,
    required String packetId,
    required int hopCount,
    required int maxHops,
    String prevHopRef = '',
    String? payloadJsonOverride,
    @visibleForTesting String? keyIdOverride,
    @visibleForTesting String? serverPubB64Override,
    @visibleForTesting Uint8List? deviceSeedOverride,
    @visibleForTesting Uint8List? ephSeedOverride,
    @visibleForTesting Uint8List? sosKeyOverride,
    @visibleForTesting Uint8List? wrapNonceOverride,
    @visibleForTesting Uint8List? payloadNonceOverride,
  }) async {
    final current = await currentServerKey();
    final keyId = keyIdOverride ?? current.keyId;
    final serverPub = base64Decode(serverPubB64Override ?? current.pubB64);
    if (serverPub.length != 32) {
      throw StateError('server relay public key must be 32 raw bytes');
    }

    final aad = aadFor(keyId, payload.sosId);
    final x25519 = X25519();
    final ephSeed = ephSeedOverride ?? _randomBytes(32);
    final ephPair = await x25519.newKeyPairFromSeed(ephSeed);
    final ephPub = (await ephPair.extractPublicKey()).bytes;

    final shared = await x25519.sharedSecretKey(
      keyPair: ephPair,
      remotePublicKey:
          SimplePublicKey(serverPub, type: KeyPairType.x25519),
    );
    final sharedBytes = await shared.extractBytes();

    final wrapKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32)
        .deriveKey(
      secretKey: SecretKey(sharedBytes),
      nonce: utf8.encode(payload.sosId),
      info: utf8.encode('zelda-ble-wrap-v1|$keyId'),
    );

    final aes = AesGcm.with256bits();
    final sosKeyBytes = sosKeyOverride ?? _randomBytes(32);

    final wrappedBox = await aes.encrypt(
      sosKeyBytes,
      secretKey: wrapKey,
      nonce: wrapNonceOverride ?? _randomBytes(12),
      aad: aad,
    );

    final payloadBox = await aes.encrypt(
      utf8.encode(payloadJsonOverride ?? payload.encode()),
      secretKey: SecretKey(sosKeyBytes),
      nonce: payloadNonceOverride ?? _randomBytes(12),
      aad: aad,
    );

    final devPair = await _deviceKeyPair(seedOverride: deviceSeedOverride);
    final devPub =
        ((await devPair.extractPublicKey()) as SimplePublicKey).bytes;

    final sha = Sha256();
    final sink = sha.newHashSink();
    sink.add(payloadBox.concatenation());
    sink.add(wrappedBox.concatenation());
    sink.add(ephPub);
    sink.add(aad);
    sink.close();
    final containerHash = (await sink.hash()).bytes;

    final sig = await Ed25519().sign(containerHash, keyPair: devPair);

    return BlePacket(
      v: 1,
      sosId: payload.sosId,
      packetId: packetId,
      keyId: keyId,
      hopCount: hopCount,
      maxHops: maxHops,
      expiresAt: payload.expiresAt,
      prevHopRef: prevHopRef,
      ephPubB64: base64Encode(ephPub),
      wrappedB64: base64Encode(wrappedBox.concatenation()),
      payloadB64: base64Encode(payloadBox.concatenation()),
      devicePubB64: base64Encode(devPub),
      deviceSigB64: base64Encode(sig.bytes),
    );
  }
}

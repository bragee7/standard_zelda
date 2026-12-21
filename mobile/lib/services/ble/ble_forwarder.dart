// language: Dart, file: services/ble/ble_forwarder.dart, runtime: Flutter 3.41
// *Pure forwarding decisions - no I/O, no platform channels. Keeping the
// policy here means it is exhaustively unit-testable and the relay
// service stays a thin wiring layer.*
import 'ble_packet.dart';

enum BleForwardReject {
  expired,
  hopsExhausted,
  alreadyDelivered,
  badPacket,
  ownPacket,
}

class BleForwardDecision {
  final bool allowed;
  final BleForwardReject? reject;
  final String? reason;

  const BleForwardDecision._(this.allowed, this.reject, this.reason);

  const BleForwardDecision.ok() : this._(true, null, null);

  const BleForwardDecision.reject(BleForwardReject reject, String reason)
      : this._(false, reject, reason);
}

abstract final class BleForwarder {
  /// Decide whether [packet] may be forwarded by this device right now.
  ///
  /// [isOwnOrigin] packets are advertised as-is by their origin and never
  /// take a forwarding hop *from* the origin device itself.
  static BleForwardDecision decide(
    BlePacket packet, {
    required DateTime now,
    bool alreadyDelivered = false,
    bool isOwnOrigin = false,
  }) {
    if (isOwnOrigin) {
      return const BleForwardDecision.reject(
        BleForwardReject.ownPacket,
        'origin packet is advertised as-is, not forwarded',
      );
    }
    final structural = BlePacket.validateOuter(packet, now);
    if (structural != null) {
      // Expiry is structural-validated too; surface it distinctly so the
      // caller can purge instead of retrying.
      if (structural == 'packet expired') {
        return const BleForwardDecision.reject(
          BleForwardReject.expired,
          'packet expired',
        );
      }
      return BleForwardDecision.reject(
        BleForwardReject.badPacket,
        structural,
      );
    }
    if (packet.hopsExhausted) {
      return const BleForwardDecision.reject(
        BleForwardReject.hopsExhausted,
        'hop budget exhausted',
      );
    }
    if (alreadyDelivered) {
      return const BleForwardDecision.reject(
        BleForwardReject.alreadyDelivered,
        'server already acknowledged this sos_id',
      );
    }
    return const BleForwardDecision.ok();
  }

  /// The envelope this device advertises after accepting a relayed packet:
  /// hop+1, fresh packet_id, prev_hop_ref = this device. Ciphertext and
  /// signature are forwarded byte-for-byte.
  static BlePacket prepareForward(
    BlePacket packet, {
    required String ownRef,
    required String newPacketId,
  }) {
    return packet.forwarded(newPacketId: newPacketId, ownRef: ownRef);
  }
}

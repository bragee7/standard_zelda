// language: Dart, file: services/ble/ble_packet_store.dart, runtime: Flutter 3.41
// *Durable BLE packet queue (own database, own table). One row per sos_id:
// the sos_id never changes across hops, so dedupe is structural, not a
// scan. Rows survive app restart/kill; a row is removed only after the
// server ACKs it (DELIVERED, then purged) or after it expires.*
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'ble_packet.dart';

abstract final class BlePacketStatus {
  static const queued = 'QUEUED';
  static const forwarded = 'FORWARDED';
  static const received = 'RECEIVED';
  static const delivered = 'DELIVERED';
  static const expired = 'EXPIRED';
  static const failed = 'FAILED';

  static const active = [queued, forwarded, received];
}

class BlePacketRow {
  final String sosId;
  final BlePacket packet;
  final bool isOrigin;
  final String status;
  final int seq;
  final int attempts;
  final int? nextRetryAt;
  final String? lastError;
  final String? serverCaseId;
  final int? deliveredAt;
  final int createdAt;
  final int updatedAt;

  const BlePacketRow({
    required this.sosId,
    required this.packet,
    required this.isOrigin,
    required this.status,
    required this.seq,
    required this.attempts,
    required this.nextRetryAt,
    required this.lastError,
    required this.serverCaseId,
    required this.deliveredAt,
    required this.createdAt,
    required this.updatedAt,
  });

  String get packetJson => packet.encode();
  bool get isActive => BlePacketStatus.active.contains(status);
}

class BlePacketStore {
  static final BlePacketStore instance = BlePacketStore._();

  /// Test seam: when set, the database lives under this directory instead
  /// of applicationSupport.
  static String? databaseDirectoryOverride;

  BlePacketStore._();

  Database? _db;

  Future<Database> get db async {
    final existing = _db;
    if (existing != null) return existing;
    final dir = databaseDirectoryOverride != null
        ? Directory(databaseDirectoryOverride!)
        : await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    final path = p.join(dir.path, 'zelda_ble.db');
    final opened = await openDatabase(
      path,
      version: 1,
      onCreate: (database, _) async {
        await database.execute('''
          CREATE TABLE ble_packets (
            sos_id TEXT PRIMARY KEY,
            packet_id TEXT NOT NULL,
            key_id TEXT NOT NULL,
            hop_count INTEGER NOT NULL,
            max_hops INTEGER NOT NULL,
            expires_at TEXT NOT NULL,
            prev_hop_ref TEXT NOT NULL,
            is_origin INTEGER NOT NULL DEFAULT 0,
            status TEXT NOT NULL,
            packet_json TEXT NOT NULL,
            seq INTEGER NOT NULL DEFAULT 0,
            attempts INTEGER NOT NULL DEFAULT 0,
            next_retry_at INTEGER,
            last_error TEXT,
            server_case_id TEXT,
            delivered_at INTEGER,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
        await database.execute(
          'CREATE INDEX idx_ble_packets_status ON ble_packets(status, next_retry_at)',
        );
      },
    );
    _db = opened;
    return opened;
  }

  Future<void> initialize() async {
    await db;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  BlePacketRow _fromMap(Map<String, Object?> map) {
    return BlePacketRow(
      sosId: (map['sos_id'] as String?) ?? '',
      packet: BlePacket.decode((map['packet_json'] as String?) ?? '{}'),
      isOrigin: ((map['is_origin'] as num?)?.toInt() ?? 0) == 1,
      status: (map['status'] as String?) ?? '',
      seq: (map['seq'] as num?)?.toInt() ?? 0,
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      nextRetryAt: (map['next_retry_at'] as num?)?.toInt(),
      lastError: map['last_error'] as String?,
      serverCaseId: map['server_case_id'] as String?,
      deliveredAt: (map['delivered_at'] as num?)?.toInt(),
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> _baseValues(BlePacket packet, int now) => {
        'packet_id': packet.packetId,
        'key_id': packet.keyId,
        'hop_count': packet.hopCount,
        'max_hops': packet.maxHops,
        'expires_at': packet.expiresAt,
        'prev_hop_ref': packet.prevHopRef,
        'packet_json': packet.encode(),
        'updated_at': now,
      };

  Future<BlePacketRow?> get(String sosId) async {
    if (sosId.isEmpty) return null;
    final rows = await (await db).query(
      'ble_packets',
      where: 'sos_id = ?',
      whereArgs: [sosId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _fromMap(rows.first);
  }

  Future<bool> exists(String sosId) async => await get(sosId) != null;

  /// Origin insert/refresh. A local location refresh (seq++) replaces the
  /// queued packet; a DELIVERED row is never resurrected.
  Future<BlePacketRow> upsertOrigin(BlePacket packet, {int seq = 0}) async {
    final now = _nowMs();
    final existing = await get(packet.sosId);
    if (existing != null && existing.status == BlePacketStatus.delivered) {
      return existing;
    }
    final values = {
      'sos_id': packet.sosId,
      ..._baseValues(packet, now),
      'is_origin': 1,
      'status': BlePacketStatus.queued,
      'seq': seq,
      'created_at': existing?.createdAt ?? now,
      if (existing == null) 'attempts': 0,
    };
    await (await db).insert(
      'ble_packets',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return (await get(packet.sosId))!;
  }

  /// Relay insert. First writer wins: a sos_id already held (in any active
  /// state) is a duplicate sighting, not a new packet. Returns true only
  /// when a new row was stored.
  Future<bool> insertRelay(BlePacket packet) async {
    if (await exists(packet.sosId)) return false;
    final now = _nowMs();
    await (await db).insert('ble_packets', {
      'sos_id': packet.sosId,
      ..._baseValues(packet, now),
      'is_origin': 0,
      'status': BlePacketStatus.received,
      'seq': 0,
      'attempts': 0,
      'created_at': now,
    });
    return true;
  }

  Future<List<BlePacketRow>> _rowsWhere(
    String clause,
    List<Object?> args,
  ) async {
    final rows = await (await db).query(
      'ble_packets',
      where: clause,
      whereArgs: args,
      orderBy: 'created_at ASC',
    );
    return rows.map(_fromMap).toList();
  }

  static String _inList(List<String> values) =>
      values.map((_) => '?').join(',');

  /// Active (uploadable/advertisable) rows whose packet has not expired.
  Future<List<BlePacketRow>> listActive(int nowMs) async {
    final now = DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);
    final rows = await _rowsWhere(
      'status IN (${_inList(BlePacketStatus.active)})',
      BlePacketStatus.active,
    );
    return rows.where((r) => !r.packet.isExpiredAt(now)).toList();
  }

  /// Active rows due for a server upload attempt right now.
  Future<List<BlePacketRow>> listForUpload(int nowMs) async {
    final rows = await listActive(nowMs);
    return rows
        .where((r) => r.nextRetryAt == null || r.nextRetryAt! <= nowMs)
        .toList();
  }

  /// Recently delivered rows, advertised as gossip so neighbours stop
  /// carrying the same sos_id.
  Future<List<BlePacketRow>> listDeliveredSince(int ms) async {
    return _rowsWhere(
      'status = ? AND delivered_at >= ?',
      [BlePacketStatus.delivered, ms],
    );
  }

  /// Swap the stored envelope for the forwarded copy (hop+1). Ciphertext
  /// fields are identical; only transport metadata changes.
  Future<void> markForwarded(BlePacket packet) async {
    final existing = await get(packet.sosId);
    if (existing == null || existing.status == BlePacketStatus.delivered) {
      return;
    }
    await (await db).update(
      'ble_packets',
      {
        ..._baseValues(packet, _nowMs()),
        'is_origin': 0,
        'status': BlePacketStatus.forwarded,
      },
      where: 'sos_id = ?',
      whereArgs: [packet.sosId],
    );
  }

  /// Server ACK received: the ONLY transition to DELIVERED.
  Future<void> markDelivered(String sosId, String serverCaseId) async {
    final now = _nowMs();
    await (await db).update(
      'ble_packets',
      {
        'status': BlePacketStatus.delivered,
        'server_case_id': serverCaseId,
        'delivered_at': now,
        'next_retry_at': null,
        'last_error': null,
        'updated_at': now,
      },
      where: 'sos_id = ?',
      whereArgs: [sosId],
    );
  }

  /// Upload failed. Permanent failures (bad packet, auth) stop retrying;
  /// transient ones carry the caller's backoff instant.
  Future<void> recordUploadFailure(
    String sosId,
    String error, {
    required bool permanent,
    int? nextRetryAtMs,
  }) async {
    final existing = await get(sosId);
    if (existing == null) return;
    final now = _nowMs();
    await (await db).update(
      'ble_packets',
      {
        'status': permanent ? BlePacketStatus.failed : existing.status,
        'attempts': existing.attempts + 1,
        'next_retry_at': nextRetryAtMs,
        'last_error': error,
        'updated_at': now,
      },
      where: 'sos_id = ?',
      whereArgs: [sosId],
    );
  }

  Future<void> delete(String sosId) async {
    await (await db).delete(
      'ble_packets',
      where: 'sos_id = ?',
      whereArgs: [sosId],
    );
  }

  /// Drop active rows whose packet has expired. Delivered rows are kept
  /// for gossip until [purgeDeliveredOlderThan].
  Future<int> purgeExpired(int nowMs) async {
    final now = DateTime.fromMillisecondsSinceEpoch(nowMs, isUtc: true);
    final rows = await _rowsWhere(
      'status IN (${_inList(BlePacketStatus.active)})',
      BlePacketStatus.active,
    );
    var removed = 0;
    for (final row in rows) {
      if (row.packet.isExpiredAt(now)) {
        await delete(row.sosId);
        removed++;
      }
    }
    return removed;
  }

  Future<int> purgeDeliveredOlderThan(int cutoffMs) async {
    return (await db).delete(
      'ble_packets',
      where: 'status = ? AND delivered_at < ?',
      whereArgs: [BlePacketStatus.delivered, cutoffMs],
    );
  }

  Future<Map<String, int>> counts() async {
    final rows = await (await db).rawQuery(
      'SELECT status, COUNT(*) AS n FROM ble_packets GROUP BY status',
    );
    return {
      for (final row in rows)
        ((row['status'] as String?) ?? ''): ((row['n'] as num?)?.toInt() ?? 0),
    };
  }
}

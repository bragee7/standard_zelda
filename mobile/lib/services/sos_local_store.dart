import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

/// Persistent sync states for an SOS saved on the device.
///
/// These are deliberately separate from the police case status. A case can be
/// `Pending` in the dashboard while the device record is still `RETRY_PENDING`.
abstract class SosSyncStatus {
  static const pendingSync = 'PENDING_SYNC';
  static const uploading = 'UPLOADING';
  static const synced = 'SYNCED';
  static const uploadFailed = 'UPLOAD_FAILED';
  static const retryPending = 'RETRY_PENDING';
}

class LocalSosRecord {
  final String localId;
  final String sessionId;
  final String? serverCaseId;
  final String userId;
  final String status;
  final int capturedAt;
  final int createdAt;
  final int updatedAt;
  final String latitude;
  final String longitude;
  final String locationLink;
  final String notes;
  final String triggerType;
  final String videoPath;
  final String audioPath;
  final String? videoSha256;
  final String? audioSha256;
  final bool evidenceExpected;
  final String? evidenceStatus;
  final bool syncReady;
  final int attempts;
  final int? lastAttemptAt;
  final int? nextRetryAt;
  final int? leaseUntil;
  final String? lastError;
  final int? serverReceivedAt;
  final int? syncedAt;
  final String syncSource;
  final String? deviceId;
  final String? appVersion;

  const LocalSosRecord({
    required this.localId,
    required this.sessionId,
    required this.serverCaseId,
    required this.userId,
    required this.status,
    required this.capturedAt,
    required this.createdAt,
    required this.updatedAt,
    required this.latitude,
    required this.longitude,
    required this.locationLink,
    required this.notes,
    required this.triggerType,
    required this.videoPath,
    required this.audioPath,
    required this.videoSha256,
    required this.audioSha256,
    required this.evidenceExpected,
    required this.evidenceStatus,
    required this.syncReady,
    required this.attempts,
    required this.lastAttemptAt,
    required this.nextRetryAt,
    required this.leaseUntil,
    required this.lastError,
    required this.serverReceivedAt,
    required this.syncedAt,
    required this.syncSource,
    required this.deviceId,
    required this.appVersion,
  });

  bool get isSynced => status == SosSyncStatus.synced;
  bool get hasVideo => videoPath.isNotEmpty;
  bool get hasAudio => audioPath.isNotEmpty;
  bool get hasEvidence => hasVideo || hasAudio;
  bool get isFinalEvidence =>
      evidenceStatus == 'complete' || evidenceStatus == 'none';

  DateTime get capturedDateTime =>
      DateTime.fromMillisecondsSinceEpoch(capturedAt, isUtc: true);

  factory LocalSosRecord.fromMap(Map<String, Object?> map) {
    String str(String key) => (map[key] as String?) ?? '';
    int integer(String key, [int fallback = 0]) =>
        (map[key] as num?)?.toInt() ?? fallback;

    return LocalSosRecord(
      localId: str('local_id'),
      sessionId: str('session_id'),
      serverCaseId: (map['server_case_id'] as String?)?.trim().isEmpty == true
          ? null
          : map['server_case_id'] as String?,
      userId: str('user_id'),
      status: str('status'),
      capturedAt: integer('captured_at'),
      createdAt: integer('created_at'),
      updatedAt: integer('updated_at'),
      latitude: str('latitude'),
      longitude: str('longitude'),
      locationLink: str('location_link'),
      notes: str('notes'),
      triggerType: str('trigger_type'),
      videoPath: str('video_path'),
      audioPath: str('audio_path'),
      videoSha256: map['video_sha256'] as String?,
      audioSha256: map['audio_sha256'] as String?,
      evidenceExpected: integer('evidence_expected', 1) == 1,
      evidenceStatus: map['evidence_status'] as String?,
      syncReady: integer('sync_ready', 0) == 1,
      attempts: integer('attempts'),
      lastAttemptAt: (map['last_attempt_at'] as num?)?.toInt(),
      nextRetryAt: (map['next_retry_at'] as num?)?.toInt(),
      leaseUntil: (map['lease_until'] as num?)?.toInt(),
      lastError: map['last_error'] as String?,
      serverReceivedAt: (map['server_received_at'] as num?)?.toInt(),
      syncedAt: (map['synced_at'] as num?)?.toInt(),
      syncSource: str('sync_source').isEmpty ? 'offline_sync' : str('sync_source'),
      deviceId: map['device_id'] as String?,
      appVersion: map['app_version'] as String?,
    );
  }
}

/// Durable, app-private SOS queue backed by SQLite.
///
/// Evidence is copied out of the camera/temporary cache into
/// `applicationSupport/sos_evidence/<local_id>/` before any network attempt.
/// Records are never deleted because of age or queue length. Only a confirmed
/// `SYNCED` record is eligible for the retention cleanup.
class SosLocalStore {
  SosLocalStore._();

  static final SosLocalStore instance = SosLocalStore._();
  static const _uuid = Uuid();
  static const _dbName = 'zelda_sos.db';
  static const _legacyPrefix = 'zelda_sos_outbox_v1_';

  /// Test seams.
  static String? databaseDirectoryOverride;
  static String? evidenceDirectoryOverride;

  Database? _db;
  Future<Database>? _opening;

  Future<Database> get db async {
    final current = _db;
    if (current != null) return current;
    final opening = _opening ??= _open();
    final opened = await opening;
    _db = opened;
    return opened;
  }

  Future<void> initialize() async {
    await db;
    await recoverStaleUploading();
  }

  Future<String> _baseDirectory() async {
    final override = databaseDirectoryOverride;
    if (override != null && override.isNotEmpty) return override;
    return (await getApplicationSupportDirectory()).path;
  }

  Future<Database> _open() async {
    final base = await _baseDirectory();
    final path = p.join(base, _dbName);
    Future<void> createSchema(Database db) async {
              await db.execute('''
                CREATE TABLE IF NOT EXISTS local_sos (
                  local_id TEXT PRIMARY KEY,
                  session_id TEXT NOT NULL UNIQUE,
                  server_case_id TEXT,
                  user_id TEXT NOT NULL DEFAULT '',
                  status TEXT NOT NULL,
                  captured_at INTEGER NOT NULL,
                  created_at INTEGER NOT NULL,
                  updated_at INTEGER NOT NULL,
                  latitude TEXT NOT NULL DEFAULT '',
                  longitude TEXT NOT NULL DEFAULT '',
                  location_link TEXT NOT NULL DEFAULT '',
                  notes TEXT NOT NULL DEFAULT '',
                  trigger_type TEXT NOT NULL DEFAULT 'manual',
                  video_path TEXT NOT NULL DEFAULT '',
                  audio_path TEXT NOT NULL DEFAULT '',
                  video_sha256 TEXT,
                  audio_sha256 TEXT,
                  evidence_expected INTEGER NOT NULL DEFAULT 1,
                  evidence_status TEXT,
                  sync_ready INTEGER NOT NULL DEFAULT 0,
                  attempts INTEGER NOT NULL DEFAULT 0,
                  last_attempt_at INTEGER,
                  next_retry_at INTEGER,
                  lease_until INTEGER,
                  last_error TEXT,
                  server_received_at INTEGER,
                  synced_at INTEGER,
                  sync_source TEXT NOT NULL DEFAULT 'offline_sync',
                  device_id TEXT,
                  app_version TEXT
                )
              ''');
              await db.execute(
                'CREATE INDEX IF NOT EXISTS idx_local_sos_sync '
                'ON local_sos(status, next_retry_at, captured_at)',
              );
              await db.execute(
                'CREATE INDEX IF NOT EXISTS idx_local_sos_user '
                'ON local_sos(user_id, status)',
              );
    }

    return openDatabase(
      path,
      version: 2,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.rawQuery('PRAGMA busy_timeout = 5000');
      },
      onCreate: (db, version) => createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) => createSchema(db),

    );
  }

  Future<String> _evidenceRoot() async {
    final override = evidenceDirectoryOverride;
    if (override != null && override.isNotEmpty) return override;
    final base = await _baseDirectory();
    return p.join(base, 'sos_evidence');
  }

  static String userIdFromPrefs(SharedPreferences prefs) {
    try {
      final raw = prefs.getString('auth_user');
      if (raw == null || raw.isEmpty) return '';
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return '';
      return decoded['id']?.toString() ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<LocalSosRecord?> get(String localId) async {
    if (localId.isEmpty) return null;
    final rows = await (await db).query(
      'local_sos',
      where: 'local_id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalSosRecord.fromMap(rows.first);
  }

  Future<LocalSosRecord?> getBySession(String sessionId) async {
    if (sessionId.isEmpty) return null;
    final rows = await (await db).query(
      'local_sos',
      where: 'session_id = ?',
      whereArgs: [sessionId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalSosRecord.fromMap(rows.first);
  }

  /// Create the durable record for a session, or return the existing one.
  Future<LocalSosRecord> createOrGet({
    required String sessionId,
    required String userId,
    required int capturedAt,
    String notes = '',
    String latitude = '',
    String longitude = '',
    String locationLink = '',
    String triggerType = 'manual',
    String syncSource = 'offline_sync',
    String? deviceId,
    String? appVersion,
  }) async {
    final existing = await getBySession(sessionId);
    if (existing != null) {
      if (existing.userId.isEmpty && userId.isNotEmpty) {
        await (await db).update(
          'local_sos',
          {'user_id': userId, 'updated_at': DateTime.now().millisecondsSinceEpoch},
          where: 'local_id = ?',
          whereArgs: [existing.localId],
        );
        return (await get(existing.localId))!;
      }
      return existing;
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final localId = _uuid.v4();
    await (await db).insert(
      'local_sos',
      {
        'local_id': localId,
        'session_id': sessionId,
        'user_id': userId,
        'status': SosSyncStatus.pendingSync,
        'captured_at': capturedAt > 0 ? capturedAt : now,
        'created_at': now,
        'updated_at': now,
        'latitude': latitude,
        'longitude': longitude,
        'location_link': locationLink,
        'notes': notes,
        'trigger_type': triggerType,
        'sync_source': syncSource,
        'device_id': deviceId,
        'app_version': appVersion,
        'evidence_expected': 1,
        'sync_ready': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    final record = await getBySession(sessionId);
    if (record == null) {
      throw StateError('Could not persist local SOS record');
    }
    return record;
  }

  /// Copy recorded media into app-private evidence storage and hash it.
  /// Existing evidence is never overwritten.
  Future<LocalSosRecord?> attachEvidence(
    String localId, {
    String videoPath = '',
    String audioPath = '',
  }) async {
    final record = await get(localId);
    if (record == null) return null;

    final root = await _evidenceRoot();
    final dir = Directory(p.join(root, localId));
    await dir.create(recursive: true);

    Future<({String path, String? hash})> store(
      String source,
      String name,
      String existingPath,
      String? existingHash,
    ) async {
      if (existingPath.isNotEmpty) {
        try {
          if (await File(existingPath).exists()) {
            final hash = existingHash ?? await _sha256(existingPath);
            return (path: existingPath, hash: hash);
          }
        } catch (_) {}
      }
      if (source.isEmpty) return (path: '', hash: null);
      try {
        final input = File(source);
        if (!await input.exists()) return (path: '', hash: null);
        final ext = _safeExtension(source);
        final target = p.join(dir.path, '$name$ext');
        final targetFile = File(target);
        if (!await targetFile.exists()) {
          await input.copy(target);
        }
        if (!await targetFile.exists()) {
          return (path: source, hash: await _sha256(source));
        }
        return (path: target, hash: await _sha256(target));
      } catch (_) {
        // A missing private copy must not discard usable evidence. Keep the
        // original path and still hash what we can.
        String? hash;
        try {
          hash = await _sha256(source);
        } catch (_) {}
        return (path: source, hash: hash);
      }
    }

    final video = await store(
      videoPath,
      'video',
      record.videoPath,
      record.videoSha256,
    );
    final audio = audioPath == videoPath
        ? video
        : await store(audioPath, 'audio', record.audioPath, record.audioSha256);

    final expected = video.path.isNotEmpty || audio.path.isNotEmpty;
    final evidenceChanged =
        video.path != record.videoPath || audio.path != record.audioPath;
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = <String, Object?>{
      'video_path': video.path,
      'audio_path': audio.path,
      'video_sha256': video.hash,
      'audio_sha256': audio.hash,
      'evidence_expected': expected ? 1 : 0,
      'evidence_status': expected ? 'pending' : 'none',
      'updated_at': now,
    };
    // Evidence can finish AFTER the metadata was already accepted (e.g. the
    // background recorder reports the file a few seconds late). Requeue so a
    // repeat POST with the same clientReference fills the missing track
    // instead of leaving the server permanently marked "complete" without it.
    if (record.status == SosSyncStatus.synced && evidenceChanged) {
      values['status'] = SosSyncStatus.pendingSync;
      values['next_retry_at'] = now;
      values['lease_until'] = 0;
      values['last_error'] = null;
    }
    await (await db).update(
      'local_sos',
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
    return get(localId);
  }

  Future<bool> acquireLease(
    String localId, {
    Duration lease = const Duration(minutes: 4),
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final until = now + lease.inMilliseconds;
    final changed = await (await db).rawUpdate(
      '''
      UPDATE local_sos
         SET status = ?, lease_until = ?, updated_at = ?
       WHERE local_id = ?
         AND status <> ?
         AND (status <> ? OR lease_until IS NULL OR lease_until < ?)
      ''',
      [
        SosSyncStatus.uploading,
        until,
        now,
        localId,
        SosSyncStatus.synced,
        SosSyncStatus.uploading,
        now,
      ],
    );
    return changed > 0;
  }

  Future<void> releaseLease(String localId) async {
    await (await db).update(
      'local_sos',
      {'lease_until': 0},
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> markRetry(
    String localId, {
    required String error,
    required int attempts,
    required int nextRetryAt,
    String? serverCaseId,
    int? serverReceivedAt,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = <String, Object?>{
      'status': SosSyncStatus.retryPending,
      'attempts': attempts,
      'last_attempt_at': now,
      'next_retry_at': nextRetryAt,
      'last_error': _truncate(error, 1000),
      'lease_until': 0,
      'updated_at': now,
    };
    if (serverCaseId != null && serverCaseId.isNotEmpty) {
      values['server_case_id'] = serverCaseId;
    }
    if (serverReceivedAt != null) {
      values['server_received_at'] = serverReceivedAt;
    }
    await (await db).update(
      'local_sos',
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  /// The alert is on the server — the evidence is still outstanding.
  ///
  /// Deliberately distinct from [markRetry]: a delivered alert must never be
  /// reported to the user as a failed send, and distinct from [markSynced] so
  /// Phase B keeps draining the recording in the background.
  Future<void> markDelivered(
    String localId, {
    required String serverCaseId,
    required int? serverReceivedAt,
    required String evidenceStatus,
    required int nextRetryAt,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = <String, Object?>{
      'status': SosSyncStatus.retryPending,
      'server_case_id': serverCaseId,
      'evidence_status': evidenceStatus,
      'next_retry_at': nextRetryAt,
      'last_error': null,
      'lease_until': 0,
      'updated_at': now,
    };
    if (serverReceivedAt != null) {
      values['server_received_at'] = serverReceivedAt;
    }
    await (await db).update(
      'local_sos',
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> markOffline(String localId, {required int nextRetryAt}) async {
    await (await db).update(
      'local_sos',
      {
        'status': SosSyncStatus.pendingSync,
        'next_retry_at': nextRetryAt,
        'lease_until': 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> markFailed(
    String localId, {
    required String error,
    required int attempts,
    String? evidenceStatus,
    String? serverCaseId,
    int? serverReceivedAt,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = <String, Object?>{
      'status': SosSyncStatus.uploadFailed,
      'attempts': attempts,
      'last_attempt_at': now,
      'last_error': _truncate(error, 1000),
      'evidence_status': evidenceStatus,
      'lease_until': 0,
      'updated_at': now,
    };
    if (serverCaseId != null && serverCaseId.isNotEmpty) {
      values['server_case_id'] = serverCaseId;
    }
    if (serverReceivedAt != null) {
      values['server_received_at'] = serverReceivedAt;
    }
    await (await db).update(
      'local_sos',
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> markSynced(
    String localId, {
    required String serverCaseId,
    required int? serverReceivedAt,
    required String? evidenceStatus,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await db).update(
      'local_sos',
      {
        'status': SosSyncStatus.synced,
        'server_case_id': serverCaseId,
        'server_received_at': serverReceivedAt,
        'synced_at': now,
        'evidence_status': evidenceStatus,
        'lease_until': 0,
        'last_error': null,
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  /// Recording is finished and the durable evidence paths/hashes are stored.
  /// Until this is set, sync workers must not upload a half-recorded alert.
  Future<void> markReady(String localId) async {
    await (await db).update(
      'local_sos',
      {'sync_ready': 1, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> updateDetails(
    String localId, {
    required String latitude,
    required String longitude,
    required String locationLink,
    String? notes,
  }) async {
    final values = <String, Object?>{
      'latitude': latitude,
      'longitude': longitude,
      'location_link': locationLink,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    };
    if (notes != null && notes.isNotEmpty) values['notes'] = notes;
    await (await db).update(
      'local_sos',
      values,
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<void> setSyncSource(String localId, String source) async {
    await (await db).update(
      'local_sos',
      {'sync_source': source, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  Future<List<LocalSosRecord>> pending({String? userId}) async {
    final where = StringBuffer(
      'status IN (?, ?, ?) AND sync_ready = 1',
    );
    final args = <Object?>[
      SosSyncStatus.pendingSync,
      SosSyncStatus.retryPending,
      SosSyncStatus.uploadFailed,
    ];
    if (userId != null && userId.isNotEmpty) {
      where.write(' AND user_id = ?');
      args.add(userId);
    }
    final rows = await (await db).query(
      'local_sos',
      where: where.toString(),
      whereArgs: args,
      // Newest first. A fresh press must never queue behind a backlog of old
      // recordings — with ASC, a 29 MB record ahead of it meant minutes of
      // waiting before the alert was even attempted.
      orderBy: 'captured_at DESC',
    );
    return rows.map(LocalSosRecord.fromMap).toList();
  }

  /// Records whose alert already reached the server but whose recording is
  /// still outstanding. Phase B drains these, newest first.
  Future<List<LocalSosRecord>> pendingEvidence({String? userId}) async {
    final where = StringBuffer(
      "server_case_id IS NOT NULL AND server_case_id <> '' "
      'AND status IN (?, ?) '
      'AND (evidence_status IS NULL OR evidence_status IN (?, ?, ?, ?))',
    );
    final args = <Object?>[
      SosSyncStatus.pendingSync,
      SosSyncStatus.retryPending,
      'pending',
      'partial',
      // Older servers answered 'missing' for a metadata-only create and
      // 'failed' for a partial upload. Both are retryable while the file is
      // still on disk, so historical rows must not be stranded.
      'missing',
      'failed',
    ];
    if (userId != null && userId.isNotEmpty) {
      where.write(' AND user_id = ?');
      args.add(userId);
    }
    final rows = await (await db).query(
      'local_sos',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'captured_at DESC',
    );
    return rows.map(LocalSosRecord.fromMap).toList();
  }

  Future<int> pendingCount({String? userId}) async {
    final rows = await pending(userId: userId);
    return rows.length;
  }

  Future<void> deleteBySession(
    String sessionId, {
    bool deleteEvidence = true,
  }) async {
    final record = await getBySession(sessionId);
    if (record == null) return;
    await (await db).delete(
      'local_sos',
      where: 'local_id = ?',
      whereArgs: [record.localId],
    );
    if (deleteEvidence) await _deleteEvidence(record.localId);
  }

  Future<void> delete(String localId, {bool deleteEvidence = true}) async {
    await (await db).delete(
      'local_sos',
      where: 'local_id = ?',
      whereArgs: [localId],
    );
    if (deleteEvidence) await _deleteEvidence(localId);
  }

  Future<void> recoverStaleUploading() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await (await db).rawUpdate(
      '''
      UPDATE local_sos
         SET status = ?, lease_until = 0, updated_at = ?
       WHERE status = ?
         AND (lease_until IS NULL OR lease_until < ?)
      ''',
      [SosSyncStatus.retryPending, now, SosSyncStatus.uploading, now],
    );
  }

  /// Remove evidence for old synced records after the retention window.
  /// Never touches an unsynced record.
  Future<void> purgeSynced({Duration retention = const Duration(days: 7)}) async {
    final cutoff = DateTime.now()
        .subtract(retention)
        .millisecondsSinceEpoch;
    final rows = await (await db).query(
      'local_sos',
      where: 'status = ? AND synced_at IS NOT NULL AND synced_at < ?',
      whereArgs: [SosSyncStatus.synced, cutoff],
    );
    for (final row in rows) {
      final record = LocalSosRecord.fromMap(row);
      await _deleteEvidence(record.localId);
      await (await db).update(
        'local_sos',
        {'video_path': '', 'audio_path': '', 'updated_at': cutoff},
        where: 'local_id = ?',
        whereArgs: [record.localId],
      );
    }
  }

  Future<List<LocalSosRecord>> recentSynced({
    String? userId,
    int limit = 20,
  }) async {
    final rows = await (await db).query(
      'local_sos',
      where: userId == null || userId.isEmpty
          ? 'status = ?'
          : 'status = ? AND user_id = ?',
      whereArgs: userId == null || userId.isEmpty
          ? [SosSyncStatus.synced]
          : [SosSyncStatus.synced, userId],
      orderBy: 'captured_at DESC',
      limit: limit,
    );
    return rows.map(LocalSosRecord.fromMap).toList();
  }

  /// Records whose metadata definitely reached the server, even if evidence
  /// is still pending or permanently missing. Used to resume live tracking.
  Future<List<LocalSosRecord>> recentDelivered({
    String? userId,
    int limit = 20,
  }) async {
    final where = StringBuffer(
      'status IN (?, ?) AND server_case_id IS NOT NULL AND server_case_id <> \'\'',
    );
    final args = <Object?>[
      SosSyncStatus.synced,
      SosSyncStatus.uploadFailed,
    ];
    if (userId != null && userId.isNotEmpty) {
      where.write(' AND user_id = ?');
      args.add(userId);
    }
    final rows = await (await db).query(
      'local_sos',
      where: where.toString(),
      whereArgs: args,
      orderBy: 'COALESCE(synced_at, updated_at) DESC',
      limit: limit,
    );
    return rows.map(LocalSosRecord.fromMap).toList();
  }

  Future<void> _deleteEvidence(String localId) async {
    try {
      final root = await _evidenceRoot();
      final dir = Directory(p.join(root, localId));
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Migrate alerts queued by the pre-SQLite `SosOutbox` (build 4016).
  /// Old keys are removed only after the new record and evidence exist.
  Future<int> migrateLegacyOutbox() async {
    var migrated = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      try {
        await prefs.reload();
      } catch (_) {}
      for (final key in prefs.getKeys().toList()) {
        if (!key.startsWith(_legacyPrefix)) continue;
        final raw = prefs.getString(key);
        if (raw == null || raw.isEmpty) continue;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is! Map) continue;
          final map = Map<String, dynamic>.from(decoded);
          final id = '${map['id'] ?? ''}';
          final sessionId = '${map['sessionId'] ?? ''}';
          if (id.isEmpty || sessionId.isEmpty) continue;
          final video = '${map['videoPath'] ?? ''}';
          final audio = '${map['audioPath'] ?? ''}';
          final created = _asInt(map['createdAtMs']);
          final record = await createOrGet(
            sessionId: sessionId,
            userId: '${map['userId'] ?? ''}',
            capturedAt: created,
            notes: '${map['notes'] ?? ''}',
            latitude: '${map['latitude'] ?? ''}',
            longitude: '${map['longitude'] ?? ''}',
            locationLink: '${map['locationLink'] ?? ''}',
            triggerType: 'manual',
            syncSource: 'offline_sync',
          );
          await attachEvidence(
            record.localId,
            videoPath: video,
            audioPath: audio,
          );
          final attempts = _asInt(map['attempts']);
          final next = _asInt(map['nextAttemptAtMs']);
          await (await db).update(
            'local_sos',
            {
              'status': attempts > 0
                  ? SosSyncStatus.retryPending
                  : SosSyncStatus.pendingSync,
              'attempts': attempts,
              'next_retry_at': next,
              'sync_ready': 1,
              'updated_at': DateTime.now().millisecondsSinceEpoch,
            },
            where: 'local_id = ?',
            whereArgs: [record.localId],
          );
          // Only now is the old entry safe to remove.
          await prefs.remove(key);
          try {
            final base = await _baseDirectory();
            final old = Directory(p.join(base, 'sos_outbox', id));
            if (await old.exists()) await old.delete(recursive: true);
          } catch (_) {}
          migrated++;
        } catch (_) {
          // Leave the key in place; a later boot can retry it.
        }
      }
    } catch (_) {}
    return migrated;
  }

  static int _asInt(dynamic value, [int fallback = 0]) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? fallback;
  }

  static String _safeExtension(String path) {
    final ext = p.extension(path);
    if (ext.length <= 6 && RegExp(r'^\.[A-Za-z0-9]+$').hasMatch(ext)) {
      return ext;
    }
    return '';
  }

  static Future<String> _sha256(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }

  static String _truncate(String value, int max) =>
      value.length <= max ? value : value.substring(0, max);
}

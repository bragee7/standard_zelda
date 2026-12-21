import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/connectivity_service.dart';
import '../models/sos_case.dart';
import 'sos_local_store.dart';
import 'sos_service.dart';

/// Release-safe diagnostics.
///
/// `print` reaches logcat as `I/flutter` in a release build; `debugPrint` is
/// throttled and `developer.log` does not always survive the trip. A real SOS
/// failure must leave a trace, otherwise the only signal is a generic banner.
void _sosLog(String message) {
  // ignore: avoid_print
  print('[sossync] $message');
}

/// Coordinates durable SOS uploads.
///
/// A DB lease prevents the foreground service, background isolate and
/// WorkManager from uploading the same record at the same time. The server's
/// unique `(user_id, client_reference)` index is the final duplicate guard.
class SosSyncCoordinator {
  SosSyncCoordinator({
    SosLocalStore? store,
    SosService? service,
    ConnectivityService? connectivity,
  })  : _store = store ?? SosLocalStore.instance,
        _service = service ?? SosService(),
        _connectivity = connectivity ?? ConnectivityService.instance;

  static final SosSyncCoordinator instance = SosSyncCoordinator();

  final SosLocalStore _store;
  final SosService _service;
  final ConnectivityService _connectivity;

  bool _running = false;
  Future<void>? _currentRun;
  bool _rerunRequested = false;

  static const _deviceIdKey = 'zelda_device_id';
  static const _appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '0.1.0+4016',
  );

  /// Sync all eligible records for the signed-in user.
  ///
  /// [force] bypasses the backoff window (used when connectivity returns or
  /// the user taps "Retry now"). It still requires a confirmed internet probe.
  Future<void> syncPending({
    bool force = true,
    bool includeFailed = false,
  }) {
    // A caller arriving mid-run must not be told "done" against a row that has
    // not changed yet. That silent early return is what made a press during an
    // upload render "Could not reach ZELDA servers" on a phone with working
    // data: the caller read the old row and believed the send had failed.
    // Now it waits on the in-flight pass and requests one more, so the caller
    // always reads an outcome that reflects this record.
    if (_running) {
      _rerunRequested = true;
      return _currentRun ?? Future<void>.value();
    }
    final run = _runSync(force: force, includeFailed: includeFailed);
    _currentRun = run;
    return run;
  }

  Future<void> _runSync({
    required bool force,
    required bool includeFailed,
  }) async {
    _running = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      try {
        await prefs.reload();
      } catch (_) {}
      final userId = SosLocalStore.userIdFromPrefs(prefs);
      if (userId.isEmpty) {
        _sosLog('no userId — sync skipped');
        return;
      }

      await _store.recoverStaleUploading();
      final allRecords = await _store.pending(userId: userId);
      // UPLOAD_FAILED means the server either already has the case or the
      // failure is terminal (e.g. local evidence permanently missing). Only
      // an explicit user "retry now" may retry those.
      final records = includeFailed
          ? allRecords
          : allRecords
              .where((r) => r.status != SosSyncStatus.uploadFailed)
              .toList();
      if (records.isEmpty) return;

      final online = await _connectivity.probe(force: true);
      _sosLog('probe=$online force=$force records=${records.length}');
      // The probe is ADVISORY, never a veto for a forced sync. `/api/ping`
      // uses a 6 s timeout against a Render instance that can cold-start
      // slower than that, while the upload itself has 60 s connect / 180 s
      // receive. Vetoing here meant the emergency POST was never attempted and
      // the user saw "could not reach ZELDA servers" on a phone with working
      // mobile data. Only an unforced background tick may skip.
      if (!online && !force) {
        for (final record in records) {
          if (record.status == SosSyncStatus.pendingSync) {
            await _store.markOffline(
              record.localId,
              nextRetryAt: DateTime.now()
                  .add(const Duration(seconds: 30))
                  .millisecondsSinceEpoch,
            );
          }
        }
        return;
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      // PHASE A — metadata. A fresh alert always leaves before any recording
      // moves: the dashboard gets the case in about a second, and a video
      // still sitting in the queue can never delay it.
      for (final record in records) {
        if (!force &&
            record.nextRetryAt != null &&
            record.nextRetryAt! > now) {
          continue;
        }
        final leased = await _store.acquireLease(record.localId);
        if (!leased) continue;
        final current = await _store.get(record.localId);
        if (current == null || current.userId != userId) {
          await _store.releaseLease(record.localId);
          continue;
        }
        final result = await _syncOne(current, userId);
        _sosLog('sync ${current.localId} -> $result');
        if (result == _SyncOutcome.authFailure) break;
      }

      // PHASE B — evidence. Only after every queued alert has had its turn.
      final evidenceRecords = await _store.pendingEvidence(userId: userId);
      for (final record in evidenceRecords) {
        if (!force &&
            record.nextRetryAt != null &&
            record.nextRetryAt! > now) {
          continue;
        }
        final leased = await _store.acquireLease(record.localId);
        if (!leased) continue;
        final current = await _store.get(record.localId);
        if (current == null || current.userId != userId) {
          await _store.releaseLease(record.localId);
          continue;
        }
        final result = await _syncEvidence(current);
        _sosLog('evidence ${current.localId} -> $result');
        if (result == _SyncOutcome.authFailure) break;
      }
    } catch (_) {
      // The queue is durable; a later timer/worker will try again.
    } finally {
      _running = false;
    }
    if (_rerunRequested) {
      _rerunRequested = false;
      // One extra pass picks up a record that was created after this run
      // snapshotted the queue.
      await syncPending(force: force, includeFailed: includeFailed);
    }
  }

  Future<_SyncOutcome> _syncOne(LocalSosRecord record, String userId) async {
    final attempts = record.attempts + 1;
    final nextRetry = DateTime.now()
        .add(_backoff(attempts))
        .millisecondsSinceEpoch;

    try {
      final token = await _service.token;
      if (token == null || token.isEmpty) {
        _sosLog('no auth token — cannot POST ${record.localId}');
        await _store.markRetry(
          record.localId,
          error: 'Sign in again to send the saved SOS',
          attempts: record.attempts,
          nextRetryAt: DateTime.now()
              .add(const Duration(minutes: 5))
              .millisecondsSinceEpoch,
        );
        return _SyncOutcome.authFailure;
      }

      // A record that already holds a server case id has been DELIVERED. The
      // alert is on the dashboard; only the recording is outstanding, and
      // Phase B owns that. Re-posting metadata here is what turned every
      // evidence retry into a second full upload of the same video.
      if ((record.serverCaseId ?? '').trim().isNotEmpty) {
        return _SyncOutcome.delivered;
      }

      final videoPath = await _existingFile(record.videoPath);
      final audioPath = await _existingFile(record.audioPath);
      if (record.evidenceExpected &&
          videoPath.isEmpty &&
          audioPath.isEmpty) {
        // The alert metadata must still reach the dashboard. The server will
        // mark evidence as missing and we keep the record in UPLOAD_FAILED.
        final missingResult = await _sendMetadata(record, userId);
        final missingCase = missingResult.caseItem;
        await _store.markFailed(
          record.localId,
          error: 'Recorded evidence file is missing; alert metadata was sent',
          attempts: attempts,
          evidenceStatus: 'missing',
          serverCaseId: missingCase.id,
          serverReceivedAt: missingCase.receivedAt?.millisecondsSinceEpoch,
        );
        return _SyncOutcome.failed;
      }

      final result = await _sendMetadata(record, userId);

      final caseItem = result.caseItem;
      final serverCaseId = caseItem.id;
      // The server's verdict describes what IT holds, not what this phone still
      // owes it. A metadata-only create reported 'missing' on every build that
      // could not upload in the same request, and 'failed' on a partial upload.
      // Both are retryable while the recording is still on disk, so they are
      // normalised to 'pending' — otherwise Phase B never picks the row up and
      // the video is stranded forever.
      var evidenceStatus = caseItem.evidenceStatus ?? 'pending';
      final hasLocalEvidence = videoPath.isNotEmpty || audioPath.isNotEmpty;
      if (hasLocalEvidence &&
          (evidenceStatus == 'missing' || evidenceStatus == 'failed')) {
        evidenceStatus = 'pending';
      }

      if (serverCaseId.isEmpty) {
        await _store.markRetry(
          record.localId,
          error: 'Server returned a case without an id',
          attempts: attempts,
          nextRetryAt: nextRetry,
        );
        return _SyncOutcome.retry;
      }

      // The alert is DELIVERED the instant the case id exists. Evidence is a
      // separate concern handled by Phase B — it is never a precondition for
      // reporting success, which is why the old flow could not say "sent"
      // until the whole recording had finished uploading.
      await _store.markDelivered(
        record.localId,
        serverCaseId: serverCaseId,
        serverReceivedAt: caseItem.receivedAt?.millisecondsSinceEpoch,
        evidenceStatus: evidenceStatus,
        nextRetryAt: nextRetry,
      );

      if (evidenceStatus == 'complete' || evidenceStatus == 'none') {
        await _store.markSynced(
          record.localId,
          serverCaseId: serverCaseId,
          serverReceivedAt: caseItem.receivedAt?.millisecondsSinceEpoch,
          evidenceStatus: evidenceStatus,
        );
        return _SyncOutcome.synced;
      }
      return _SyncOutcome.delivered;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final message = _serverMessage(error) ?? error.message ?? 'Network error';
      _sosLog('DioException status=$status type=${error.type} msg=$message');
      if (status == 401 || status == 403) {
        await _store.markRetry(
          record.localId,
          error: 'Session expired; sign in to resume the saved SOS',
          attempts: record.attempts,
          nextRetryAt: DateTime.now()
              .add(const Duration(minutes: 10))
              .millisecondsSinceEpoch,
        );
        return _SyncOutcome.authFailure;
      }
      if (status != null && status >= 400 && status < 500 && status != 408 && status != 429) {
        await _store.markFailed(
          record.localId,
          error: message,
          attempts: attempts,
        );
        return _SyncOutcome.failed;
      }
      await _store.markRetry(
        record.localId,
        error: message,
        attempts: attempts,
        nextRetryAt: nextRetry,
      );
      return _SyncOutcome.retry;
    } catch (error) {
      _sosLog('sync error: $error');
      await _store.markRetry(
        record.localId,
        error: '$error',
        attempts: attempts,
        nextRetryAt: nextRetry,
      );
      return _SyncOutcome.retry;
    }
  }

  /// Phase A call: metadata only, no files. 90 s ceiling — if a 400-byte POST
  /// has not landed in that long the link is genuinely dead, and holding it
  /// for the old 10 minutes is what made the UI look "offline".
  Future<SosCreateResult> _sendMetadata(
    LocalSosRecord record,
    String userId,
  ) async {
    final deviceId = await _deviceId();
    return _service
        .createMetadata(
          clientReference: record.localId,
          capturedAt: record.capturedDateTime.toIso8601String(),
          syncSource: record.syncSource,
          deviceId: deviceId,
          appVersion: _appVersion,
          evidenceExpected: record.evidenceExpected,
          videoExpected: record.videoPath.isNotEmpty,
          audioExpected: record.audioPath.isNotEmpty &&
              record.audioPath != record.videoPath,
          triggerType: record.triggerType,
          locationLink: record.locationLink,
          latitude: record.latitude,
          longitude: record.longitude,
          notes: record.notes,
        )
        .timeout(const Duration(seconds: 90));
  }

  /// Phase B — attach the recording to a case that is already on the
  /// dashboard. Runs only after every queued alert has had its turn, so a
  /// backlog of videos can never delay a fresh press.
  Future<_SyncOutcome> _syncEvidence(LocalSosRecord record) async {
    final caseId = (record.serverCaseId ?? '').trim();
    if (caseId.isEmpty) return _SyncOutcome.delivered;
    if (record.status == SosSyncStatus.synced) return _SyncOutcome.synced;
    if (record.status == SosSyncStatus.uploadFailed) return _SyncOutcome.failed;

    final attempts = record.attempts + 1;
    final nextRetry = DateTime.now()
        .add(_backoff(attempts))
        .millisecondsSinceEpoch;
    final videoPath = await _existingFile(record.videoPath);
    final audioPath = await _existingFile(record.audioPath);

    if (videoPath.isEmpty && audioPath.isEmpty) {
      await _store.markFailed(
        record.localId,
        error: 'Evidence is no longer on this phone; the alert was delivered',
        attempts: attempts,
        evidenceStatus: 'missing',
        serverCaseId: caseId,
        serverReceivedAt: record.serverReceivedAt,
      );
      return _SyncOutcome.failed;
    }

    try {
      final token = await _service.token;
      if (token == null || token.isEmpty) {
        await _store.markRetry(
          record.localId,
          error: 'Sign in again to send the saved evidence',
          attempts: record.attempts,
          nextRetryAt: DateTime.now()
              .add(const Duration(minutes: 5))
              .millisecondsSinceEpoch,
          serverCaseId: caseId,
          serverReceivedAt: record.serverReceivedAt,
        );
        return _SyncOutcome.authFailure;
      }

      final result = await _service
          .uploadEvidence(
            caseId: caseId,
            videoPath: videoPath,
            audioPath: audioPath,
            videoExpected: record.videoPath.isNotEmpty,
            audioExpected: record.audioPath.isNotEmpty &&
                record.audioPath != record.videoPath,
          )
          .timeout(const Duration(minutes: 6));

      final status = result.caseItem.evidenceStatus ?? 'complete';
      if (status == 'complete' || status == 'none') {
        if (!await _hashesMatch(record, result.caseItem)) {
          // The bytes that landed are not the bytes this phone recorded.
          // Keep the alert marked delivered and retry once the file settles.
          await _store.markDelivered(
            record.localId,
            serverCaseId: caseId,
            serverReceivedAt:
                result.caseItem.receivedAt?.millisecondsSinceEpoch,
            evidenceStatus: status,
            nextRetryAt: nextRetry,
          );
          return _SyncOutcome.delivered;
        }
        await _store.markSynced(
          record.localId,
          serverCaseId: caseId,
          serverReceivedAt: result.caseItem.receivedAt?.millisecondsSinceEpoch,
          evidenceStatus: status,
        );
        return _SyncOutcome.synced;
      }

      await _store.markDelivered(
        record.localId,
        serverCaseId: caseId,
        serverReceivedAt: record.serverReceivedAt,
        evidenceStatus: status,
        nextRetryAt: nextRetry,
      );
      return _SyncOutcome.delivered;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      final message = _serverMessage(error) ?? error.message ?? 'Network error';
      _sosLog(
        'evidence DioException status=$status type=${error.type} msg=$message',
      );
      if (status == 401 || status == 403) {
        await _store.markRetry(
          record.localId,
          error: 'Session expired; sign in to resume the saved evidence',
          attempts: record.attempts,
          nextRetryAt: DateTime.now()
              .add(const Duration(minutes: 10))
              .millisecondsSinceEpoch,
          serverCaseId: caseId,
          serverReceivedAt: record.serverReceivedAt,
        );
        return _SyncOutcome.authFailure;
      }
      if (status == 404) {
        // The case may have been pruned, or this build reached a server that
        // does not expose the evidence endpoint yet. Retrying is cheap and
        // backoff caps at 30 min; dropping the recording is not recoverable.
        await _store.markDelivered(
          record.localId,
          serverCaseId: caseId,
          serverReceivedAt: record.serverReceivedAt,
          evidenceStatus: record.evidenceStatus ?? 'pending',
          nextRetryAt: nextRetry,
        );
        return _SyncOutcome.delivered;
      }
      // The alert is still delivered — only the recording is behind.
      await _store.markDelivered(
        record.localId,
        serverCaseId: caseId,
        serverReceivedAt: record.serverReceivedAt,
        evidenceStatus: record.evidenceStatus ?? 'pending',
        nextRetryAt: nextRetry,
      );
      return _SyncOutcome.delivered;
    } catch (error) {
      _sosLog('evidence sync error: $error');
      await _store.markDelivered(
        record.localId,
        serverCaseId: caseId,
        serverReceivedAt: record.serverReceivedAt,
        evidenceStatus: record.evidenceStatus ?? 'pending',
        nextRetryAt: nextRetry,
      );
      return _SyncOutcome.delivered;
    }
  }

  Future<bool> _hashesMatch(LocalSosRecord record, SosCase caseItem) async {
    if (record.videoPath.isNotEmpty && record.videoSha256 != null) {
      if (caseItem.videoSha256 == null) return false;
      if (record.videoSha256 != caseItem.videoSha256) return false;
    } else if (record.videoPath.isNotEmpty && caseItem.videoSha256 == null) {
      return false;
    }
    if (record.audioPath.isNotEmpty &&
        record.audioPath != record.videoPath &&
        record.audioSha256 != null) {
      if (caseItem.audioSha256 == null) return false;
      if (record.audioSha256 != caseItem.audioSha256) return false;
    } else if (record.audioPath.isNotEmpty &&
        record.audioPath != record.videoPath &&
        caseItem.audioSha256 == null) {
      return false;
    }
    return true;
  }

  Future<String> _existingFile(String path) async {
    if (path.isEmpty) return '';
    try {
      return await File(path).exists() ? path : '';
    } catch (_) {
      return '';
    }
  }

  Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final id = const Uuid().v4();
    await prefs.setString(_deviceIdKey, id);
    return id;
  }

  static Duration _backoff(int attempts) {
    const schedule = [
      Duration(seconds: 30),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(minutes: 30),
    ];
    final index = (attempts - 1).clamp(0, schedule.length - 1);
    return schedule[index];
  }

  static String? _serverMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final value = data['error'] ?? data['message'];
      if (value != null) return value.toString();
    }
    if (data is String && data.trim().isNotEmpty) return data.trim();
    return null;
  }

  /// Used by tests/tools that need to verify a local file hash.
  static Future<String> sha256OfFile(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }
}

enum _SyncOutcome { synced, delivered, retry, failed, authFailure }

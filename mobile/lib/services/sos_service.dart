import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../core/api_client.dart';
import '../models/sos_case.dart';

class SosCreateResult {
  final SosCase caseItem;
  final bool duplicate;
  final String? serverReceivedAt;

  const SosCreateResult({
    required this.caseItem,
    required this.duplicate,
    this.serverReceivedAt,
  });
}

class SosService {
  final _api = ApiClient.instance;

  /// Keep the real container extension so the server stores (and reviewers
  /// open) an MP4 as MP4 instead of relabelling it as WebM.
  static String _safeExtension(String filePath, String fallback) {
    final extension = p.extension(filePath).toLowerCase();
    if (extension.isEmpty || extension.length > 8) return fallback;
    return extension;
  }

  Future<String?> get token => ApiClient.getToken();

  Future<SosCase> createCase({
    required String videoPath,
    required String audioPath,
    required String locationLink,
    required String latitude,
    required String longitude,
    required String notes,
  }) async {
    final result = await createCaseWithResult(
      videoPath: videoPath,
      audioPath: audioPath,
      locationLink: locationLink,
      latitude: latitude,
      longitude: longitude,
      notes: notes,
    );
    return result.caseItem;
  }

  /// Creates an SOS case idempotently and returns the server's evidence
  /// receipt. The durable queue uses this variant.
  Future<SosCreateResult> createCaseWithResult({
    required String videoPath,
    required String audioPath,
    required String locationLink,
    required String latitude,
    required String longitude,
    required String notes,
    String? clientReference,
    String? capturedAt,
    String? syncSource,
    String? deviceId,
    String? appVersion,
    bool evidenceExpected = true,
    bool videoExpected = false,
    bool audioExpected = false,
    String? triggerType,
    bool isTest = false,
  }) async {
    final formData = FormData();
    // Text fields go FIRST. Dio writes a multipart body in insertion order, and
    // the server creates the case and alerts the dashboards the moment the text
    // fields arrive — while the recording is still uploading. With the files
    // first, the alert could not fire until the whole video was on the wire,
    // which is what made a 12 MB clip take minutes to reach the police dash.
    formData.fields.addAll([
      MapEntry('locationLink', locationLink),
      MapEntry('latitude', latitude),
      MapEntry('longitude', longitude),
      MapEntry('notes', notes),
      MapEntry('evidenceExpected', evidenceExpected ? 'true' : 'false'),
      MapEntry('videoExpected', videoExpected ? 'true' : 'false'),
      MapEntry('audioExpected', audioExpected ? 'true' : 'false'),
      if (clientReference != null && clientReference.isNotEmpty)
        MapEntry('clientReference', clientReference),
      if (capturedAt != null && capturedAt.isNotEmpty)
        MapEntry('capturedAt', capturedAt),
      if (syncSource != null && syncSource.isNotEmpty)
        MapEntry('syncSource', syncSource),
      if (deviceId != null && deviceId.isNotEmpty)
        MapEntry('deviceId', deviceId),
      if (appVersion != null && appVersion.isNotEmpty)
        MapEntry('appVersion', appVersion),
      if (triggerType != null && triggerType.isNotEmpty)
        MapEntry('triggerType', triggerType),
    ]);
    if (videoPath.isNotEmpty) {
      formData.files.add(MapEntry(
        'video',
        await MultipartFile.fromFile(
          videoPath,
          filename: 'emergency-video${_safeExtension(videoPath, '.mp4')}',
        ),
      ));
    }
    // Audio rides along when present — including the audio-only fallback
    // (background recording without camera): the server accepts audio
    // without video (both URLs nullable).
    if (audioPath.isNotEmpty && audioPath != videoPath) {
      formData.files.add(MapEntry(
        'audio',
        await MultipartFile.fromFile(
          audioPath,
          filename: 'emergency-audio${_safeExtension(audioPath, '.m4a')}',
        ),
      ));
    }

    final response = await _api.dio.post(
      '/api/sos',
      data: formData,
      options: Options(
        contentType: 'multipart/form-data',
        headers: isTest ? {'X-Zelda-Test': '1'} : null,
      ),
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    return SosCreateResult(
      caseItem: SosCase.fromJson(
        Map<String, dynamic>.from(data['case'] as Map),
      ),
      duplicate: data['duplicate'] == true,
      serverReceivedAt: data['serverReceivedAt']?.toString(),
    );
  }

  /// Phase A: send ONLY the alert metadata as JSON.
  ///
  /// This is the call that decides how fast a woman in danger reaches the
  /// police dashboard. It carries ~400 bytes, so it completes in a second on
  /// any usable network instead of waiting behind a multi-megabyte recording.
  /// The server creates the case, assigns the nearest station and emits the
  /// dashboard event before this returns.
  Future<SosCreateResult> createMetadata({
    required String locationLink,
    required String latitude,
    required String longitude,
    required String notes,
    String? clientReference,
    String? capturedAt,
    String? syncSource,
    String? deviceId,
    String? appVersion,
    bool evidenceExpected = true,
    bool videoExpected = false,
    bool audioExpected = false,
    String? triggerType,
    bool isTest = false,
  }) async {
    final body = <String, dynamic>{
      'locationLink': locationLink,
      'latitude': latitude,
      'longitude': longitude,
      'notes': notes,
      'evidenceExpected': evidenceExpected,
      'videoExpected': videoExpected,
      'audioExpected': audioExpected,
      if (clientReference != null && clientReference.isNotEmpty)
        'clientReference': clientReference,
      if (capturedAt != null && capturedAt.isNotEmpty) 'capturedAt': capturedAt,
      if (syncSource != null && syncSource.isNotEmpty) 'syncSource': syncSource,
      if (deviceId != null && deviceId.isNotEmpty) 'deviceId': deviceId,
      if (appVersion != null && appVersion.isNotEmpty) 'appVersion': appVersion,
      if (triggerType != null && triggerType.isNotEmpty)
        'triggerType': triggerType,
    };

    final response = await _api.dio.post(
      '/api/sos',
      data: body,
      options: Options(
        contentType: 'application/json',
        // A 400-byte POST. If this has not landed in 30 s the link is dead;
        // holding it longer is what made the old flow look "offline".
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 60),
        headers: isTest ? {'X-Zelda-Test': '1'} : null,
      ),
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    return SosCreateResult(
      caseItem: SosCase.fromJson(
        Map<String, dynamic>.from(data['case'] as Map),
      ),
      duplicate: data['duplicate'] == true,
      serverReceivedAt: data['serverReceivedAt']?.toString(),
    );
  }

  /// Phase B: attach the recording to a case that already exists.
  ///
  /// Runs on its own lane and its own timeout — the alert is already on the
  /// dashboard by the time this starts, so a slow upload can never delay it.
  /// The server hashes the uploaded bytes itself, so no checksum is sent.
  Future<SosCreateResult> uploadEvidence({
    required String caseId,
    required String videoPath,
    required String audioPath,
    bool videoExpected = false,
    bool audioExpected = false,
  }) async {
    final formData = FormData();
    formData.fields.addAll([
      const MapEntry('evidenceExpected', 'true'),
      MapEntry('videoExpected', videoExpected ? 'true' : 'false'),
      MapEntry('audioExpected', audioExpected ? 'true' : 'false'),
    ]);
    if (videoPath.isNotEmpty) {
      formData.files.add(MapEntry(
        'video',
        await MultipartFile.fromFile(
          videoPath,
          filename: 'emergency-video${_safeExtension(videoPath, '.mp4')}',
        ),
      ));
    }
    if (audioPath.isNotEmpty && audioPath != videoPath) {
      formData.files.add(MapEntry(
        'audio',
        await MultipartFile.fromFile(
          audioPath,
          filename: 'emergency-audio${_safeExtension(audioPath, '.m4a')}',
        ),
      ));
    }

    final response = await _api.dio.post(
      '/api/sos/$caseId/evidence',
      data: formData,
      options: Options(
        contentType: 'multipart/form-data',
        sendTimeout: const Duration(minutes: 5),
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
    final data = Map<String, dynamic>.from(response.data as Map);
    return SosCreateResult(
      caseItem: SosCase.fromJson(
        Map<String, dynamic>.from(data['case'] as Map),
      ),
      duplicate: false,
      serverReceivedAt: data['serverReceivedAt']?.toString(),
    );
  }

  Future<List<SosCase>> getCases() async {
    final response = await _api.get('/sos');
    final data = Map<String, dynamic>.from(response.data as Map);
    final list = (data['cases'] as List? ?? []);
    return list
        .map((e) => SosCase.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<SosCase> getCase(String id) async {
    final response = await _api.get('/sos/$id');
    final data = Map<String, dynamic>.from(response.data as Map);
    return SosCase.fromJson(Map<String, dynamic>.from(data['case'] as Map));
  }

  Future<SosCase> updateCase(
    String id, {
    String? status,
    String? notes,
  }) async {
    final body = <String, dynamic>{
      'status': ?status,
      'notes': ?notes,
    };
    final response = await _api.put('/sos/$id', body);
    final data = Map<String, dynamic>.from(response.data as Map);
    return SosCase.fromJson(Map<String, dynamic>.from(data['case'] as Map));
  }

  Future<void> updateLocation(
    String id, {
    required String latitude,
    required String longitude,
    required String locationLink,
  }) async {
    await _api.put('/sos/$id/location', {
      'latitude': latitude,
      'longitude': longitude,
      'locationLink': locationLink,
    });
  }
}

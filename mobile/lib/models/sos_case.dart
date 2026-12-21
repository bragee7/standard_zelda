class SosCase {
  final String id;
  final String userId;
  final String? userEmail;
  final String? locationLink;
  final String? latitude;
  final String? longitude;
  final String status;
  final String notes;
  final String? videoUrl;
  final String? audioUrl;
  final String? triggerType;
  final DateTime? timestamp;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  // Offline-sync metadata (nullable for older server responses).
  final DateTime? capturedAt;
  final DateTime? receivedAt;
  final DateTime? syncedAt;
  final String? syncSource;
  final String? evidenceStatus;
  final String? videoSha256;
  final String? audioSha256;
  final String? deviceId;
  final String? appVersion;
  final bool isTest;
  final int? clockSkewSeconds;
  // Tamil Nadu: nearest police station snapshot (nullable, backward-compat)
  final String? nearestPoliceStationName;
  final String? nearestPoliceStationAddress;
  final double? nearestPoliceStationLat;
  final double? nearestPoliceStationLng;
  final int? nearestPoliceStationDistanceM;
  final int? nearestPoliceStationOsmId;
  final String? nearestPoliceStationOsmType;
  final DateTime? nearestPoliceStationFetchedAt;

  const SosCase({
    required this.id,
    required this.userId,
    this.userEmail,
    this.locationLink,
    this.latitude,
    this.longitude,
    required this.status,
    this.notes = '',
    this.videoUrl,
    this.audioUrl,
    this.triggerType,
    this.timestamp,
    this.createdAt,
    this.updatedAt,
    this.capturedAt,
    this.receivedAt,
    this.syncedAt,
    this.syncSource,
    this.evidenceStatus,
    this.videoSha256,
    this.audioSha256,
    this.deviceId,
    this.appVersion,
    this.isTest = false,
    this.clockSkewSeconds,
    this.nearestPoliceStationName,
    this.nearestPoliceStationAddress,
    this.nearestPoliceStationLat,
    this.nearestPoliceStationLng,
    this.nearestPoliceStationDistanceM,
    this.nearestPoliceStationOsmId,
    this.nearestPoliceStationOsmType,
    this.nearestPoliceStationFetchedAt,
  });

  factory SosCase.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic v) {
      if (v == null) return null;
      return DateTime.tryParse(v.toString());
    }

    bool parseBool(dynamic v) {
      if (v is bool) return v;
      if (v is num) return v != 0;
      final text = v?.toString().toLowerCase();
      return text == 'true' || text == '1';
    }

    int? parseInt(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    final created = json['createdAt'] ?? json['created_at'];
    final captured = json['capturedAt'] ?? json['captured_at'];
    final received = json['receivedAt'] ?? json['received_at'];

    return SosCase(
      id: json['id']?.toString() ?? '',
      userId: (json['userId'] ?? json['user_id'])?.toString() ?? '',
      userEmail: json['userEmail'] ?? json['user_email'],
      locationLink: json['locationLink'] ?? json['location_link'],
      latitude: json['latitude']?.toString(),
      longitude: json['longitude']?.toString(),
      status: json['status'] ?? 'Pending',
      notes: json['notes'] ?? '',
      videoUrl: json['videoUrl'] ?? json['video_url'],
      audioUrl: json['audioUrl'] ?? json['audio_url'],
      triggerType: json['triggerType'] ?? json['trigger_type'],
      timestamp: parseDate(json['timestamp'] ?? captured ?? created),
      createdAt: parseDate(created),
      updatedAt: parseDate(json['updatedAt'] ?? json['updated_at']),
      capturedAt: parseDate(captured ?? json['timestamp'] ?? created),
      receivedAt: parseDate(received ?? created ?? json['timestamp']),
      syncedAt: parseDate(json['syncedAt'] ?? json['synced_at']),
      syncSource: json['syncSource'] ?? json['sync_source'],
      evidenceStatus: json['evidenceStatus'] ?? json['evidence_status'],
      videoSha256: json['videoSha256'] ?? json['video_sha256'],
      audioSha256: json['audioSha256'] ?? json['audio_sha256'],
      deviceId: json['deviceId'] ?? json['device_id'],
      appVersion: json['appVersion'] ?? json['app_version'],
      isTest: parseBool(json['isTest'] ?? json['is_test']),
      clockSkewSeconds: parseInt(
        json['clockSkewSeconds'] ?? json['clock_skew_seconds'],
      ),
      nearestPoliceStationName: json['nearestPoliceStationName'] ??
          json['nearest_police_station_name'],
      nearestPoliceStationAddress: json['nearestPoliceStationAddress'] ??
          json['nearest_police_station_address'],
      nearestPoliceStationLat:
          (json['nearestPoliceStationLat'] ??
                  json['nearest_police_station_lat']) !=
              null
          ? double.tryParse(
              '${json['nearestPoliceStationLat'] ?? json['nearest_police_station_lat']}',
            )
          : null,
      nearestPoliceStationLng:
          (json['nearestPoliceStationLng'] ??
                  json['nearest_police_station_lng']) !=
              null
          ? double.tryParse(
              '${json['nearestPoliceStationLng'] ?? json['nearest_police_station_lng']}',
            )
          : null,
      nearestPoliceStationDistanceM:
          (json['nearestPoliceStationDistanceM'] ??
                  json['nearest_police_station_distance_m']) !=
              null
          ? int.tryParse(
              '${json['nearestPoliceStationDistanceM'] ?? json['nearest_police_station_distance_m']}',
            )
          : null,
      nearestPoliceStationOsmId:
          (json['nearestPoliceStationOsmId'] ??
                  json['nearest_police_station_osm_id']) !=
              null
          ? int.tryParse(
              '${json['nearestPoliceStationOsmId'] ?? json['nearest_police_station_osm_id']}',
            )
          : null,
      nearestPoliceStationOsmType: json['nearestPoliceStationOsmType'] ??
          json['nearest_police_station_osm_type'],
      nearestPoliceStationFetchedAt: parseDate(
        json['nearestPoliceStationFetchedAt'] ??
            json['nearest_police_station_fetched_at'],
      ),
    );
  }

  bool get isPending => status == 'Pending';

  bool get isOfflineSynced => syncSource == 'offline_sync';

  bool get hasLiveLocation =>
      isPending &&
      updatedAt != null &&
      createdAt != null &&
      updatedAt!.isAfter(createdAt!);

  bool get hasNearestStation =>
      nearestPoliceStationLat != null && nearestPoliceStationLng != null;

  String? get nearestStationDistanceLabel {
    final m = nearestPoliceStationDistanceM;
    if (m == null) return null;
    if (m < 1000) return '$m m away';
    return '${(m / 1000).toStringAsFixed(1)} km away';
  }

  Duration? get syncDelay {
    final captured = capturedAt ?? timestamp ?? createdAt;
    final received = receivedAt ?? createdAt;
    if (captured == null || received == null) return null;
    final delay = received.difference(captured);
    return delay.isNegative ? Duration.zero : delay;
  }

  SosCase copyWith({
    String? status,
    String? notes,
    DateTime? updatedAt,
  }) {
    return SosCase(
      id: id,
      userId: userId,
      userEmail: userEmail,
      locationLink: locationLink,
      latitude: latitude,
      longitude: longitude,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      videoUrl: videoUrl,
      audioUrl: audioUrl,
      triggerType: triggerType,
      timestamp: timestamp,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      capturedAt: capturedAt,
      receivedAt: receivedAt,
      syncedAt: syncedAt,
      syncSource: syncSource,
      evidenceStatus: evidenceStatus,
      videoSha256: videoSha256,
      audioSha256: audioSha256,
      deviceId: deviceId,
      appVersion: appVersion,
      isTest: isTest,
      clockSkewSeconds: clockSkewSeconds,
      nearestPoliceStationName: nearestPoliceStationName,
      nearestPoliceStationAddress: nearestPoliceStationAddress,
      nearestPoliceStationLat: nearestPoliceStationLat,
      nearestPoliceStationLng: nearestPoliceStationLng,
      nearestPoliceStationDistanceM: nearestPoliceStationDistanceM,
      nearestPoliceStationOsmId: nearestPoliceStationOsmId,
      nearestPoliceStationOsmType: nearestPoliceStationOsmType,
      nearestPoliceStationFetchedAt: nearestPoliceStationFetchedAt,
    );
  }
}

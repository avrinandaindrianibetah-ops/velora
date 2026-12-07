import 'package:cloud_firestore/cloud_firestore.dart';

class SecuritySettings {
  static const double defaultSchoolLat = 1.3094;
  static const double defaultSchoolLng = 124.9069;
  static const String defaultLocationLabel = 'SMA Negeri 2 Tondano';

  final bool deviceBindingEnabled;
  final int maxStudentDevices;
  final double schoolRadiusMeters;
  final double maxGpsAccuracyMeters;
  final bool blockMockLocation;
  final double schoolLat;
  final double schoolLng;
  final String schoolLocationLabel;
  final bool enableLateTracking;
  final int lateToleranceMinutes;
  final bool requireLivenessCheck;
  final Timestamp? updatedAt;
  final String updatedBy;

  const SecuritySettings({
    this.deviceBindingEnabled = true,
    this.maxStudentDevices = 2,
    this.schoolRadiusMeters = 150.0,
    this.maxGpsAccuracyMeters = 25.0,
    this.blockMockLocation = true,
    this.schoolLat = defaultSchoolLat,
    this.schoolLng = defaultSchoolLng,
    this.schoolLocationLabel = defaultLocationLabel,
    this.enableLateTracking = true,
    this.lateToleranceMinutes = 15,
    this.requireLivenessCheck = true,
    this.updatedAt,
    this.updatedBy = '',
  });

  static const SecuritySettings defaults = SecuritySettings();

  SecuritySettings copyWith({
    bool? deviceBindingEnabled,
    int? maxStudentDevices,
    double? schoolRadiusMeters,
    double? maxGpsAccuracyMeters,
    bool? blockMockLocation,
    double? schoolLat,
    double? schoolLng,
    String? schoolLocationLabel,
    bool? enableLateTracking,
    int? lateToleranceMinutes,
    bool? requireLivenessCheck,
    Timestamp? updatedAt,
    String? updatedBy,
  }) {
    return SecuritySettings(
      deviceBindingEnabled: deviceBindingEnabled ?? this.deviceBindingEnabled,
      maxStudentDevices: maxStudentDevices ?? this.maxStudentDevices,
      schoolRadiusMeters: schoolRadiusMeters ?? this.schoolRadiusMeters,
      maxGpsAccuracyMeters: maxGpsAccuracyMeters ?? this.maxGpsAccuracyMeters,
      blockMockLocation: blockMockLocation ?? this.blockMockLocation,
      schoolLat: schoolLat ?? this.schoolLat,
      schoolLng: schoolLng ?? this.schoolLng,
      schoolLocationLabel: schoolLocationLabel ?? this.schoolLocationLabel,
      enableLateTracking: enableLateTracking ?? this.enableLateTracking,
      lateToleranceMinutes: lateToleranceMinutes ?? this.lateToleranceMinutes,
      requireLivenessCheck: requireLivenessCheck ?? this.requireLivenessCheck,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
  }

  /// Mengevaluasi apakah waktu presensi melewati batas toleransi keterlambatan.
  static ({bool isLate, int lateMinutes}) evaluateLateness({
    required DateTime checkInTime,
    required DateTime? sessionStartedAt,
    required int toleranceMinutes,
    required bool enabled,
  }) {
    if (!enabled || sessionStartedAt == null) {
      return (isLate: false, lateMinutes: 0);
    }
    final int elapsedMinutes =
        checkInTime.toUtc().difference(sessionStartedAt.toUtc()).inMinutes;
    final int safeTolerance = toleranceMinutes.clamp(0, 180);
    if (elapsedMinutes > safeTolerance) {
      return (isLate: true, lateMinutes: elapsedMinutes - safeTolerance);
    }
    return (isLate: false, lateMinutes: 0);
  }

  /// Menentukan waktu mulai referensi sesi (dari `openedAt`/`createdAt` Firestore
  /// atau jam awal jadwal WITA seperti `"07:30 - 09:00 WITA"`).
  static DateTime? resolveSessionStartTime({
    Map<String, dynamic>? sessionData,
    String? scheduleTimeRange,
    DateTime? referenceNow,
  }) {
    if (sessionData != null) {
      final dynamic rawStart = sessionData['openedAt'] ??
          sessionData['waktu_dibuka'] ??
          sessionData['createdAt'] ??
          sessionData['created_at'];
      if (rawStart is Timestamp) return rawStart.toDate();
      if (rawStart is DateTime) return rawStart;
      if (rawStart is String) {
        final DateTime? parsed = DateTime.tryParse(rawStart.trim());
        if (parsed != null) return parsed;
      }
    }

    final String cleanRange = (scheduleTimeRange ?? '').trim();
    final RegExpMatch? match =
        RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(cleanRange);
    if (match != null) {
      final int? h = int.tryParse(match.group(1) ?? '');
      final int? m = int.tryParse(match.group(2) ?? '');
      if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        final DateTime nowWita =
            (referenceNow ?? DateTime.now()).toUtc().add(const Duration(hours: 8));
        // Konversi jam mulai WITA (UTC+8) kembali ke UTC secara deterministik
        return DateTime.utc(nowWita.year, nowWita.month, nowWita.day, h, m)
            .subtract(const Duration(hours: 8));
      }
    }
    return null;
  }

  static bool _parseBool(dynamic raw, bool fallback) {
    if (raw is bool) return raw;
    if (raw is String) {
      final String lower = raw.toLowerCase().trim();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return fallback;
  }

  static int _parseInt(dynamic raw, int fallback) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw.trim()) ?? fallback;
    return fallback;
  }

  static double _parseDouble(dynamic raw, double fallback) {
    if (raw is double) return raw;
    if (raw is num) return raw.toDouble();
    if (raw is String) {
      return double.tryParse(raw.trim().replaceAll(',', '.')) ?? fallback;
    }
    return fallback;
  }

  factory SecuritySettings.fromMap(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) {
      return defaults;
    }

    final bool deviceBindingEnabled = _parseBool(
      data['deviceBindingEnabled'],
      defaults.deviceBindingEnabled,
    );
    final int maxDevices = _parseInt(
      data['maxStudentDevices'],
      defaults.maxStudentDevices,
    ).clamp(1, 2);
    final double radius = _parseDouble(
      data['schoolRadiusMeters'],
      defaults.schoolRadiusMeters,
    ).clamp(50.0, 500.0);
    final double accuracy = _parseDouble(
      data['maxGpsAccuracyMeters'],
      defaults.maxGpsAccuracyMeters,
    ).clamp(10.0, 100.0);
    final bool blockMock = _parseBool(
      data['blockMockLocation'],
      defaults.blockMockLocation,
    );

    final double parsedLat = _parseDouble(
      data['schoolLat'],
      defaults.schoolLat,
    );
    final double parsedLng = _parseDouble(
      data['schoolLng'],
      defaults.schoolLng,
    );
    final double validLat =
        (parsedLat >= -90.0 && parsedLat <= 90.0 && parsedLat != 0.0)
            ? parsedLat
            : defaults.schoolLat;
    final double validLng =
        (parsedLng >= -180.0 && parsedLng <= 180.0 && parsedLng != 0.0)
            ? parsedLng
            : defaults.schoolLng;

    final String locationLabel =
        (data['schoolLocationLabel'] ?? '').toString().trim().isNotEmpty
            ? (data['schoolLocationLabel'] ?? '').toString().trim()
            : defaults.schoolLocationLabel;

    final bool enableLate = _parseBool(
      data['enableLateTracking'],
      defaults.enableLateTracking,
    );
    final int lateTol = _parseInt(
      data['lateToleranceMinutes'],
      defaults.lateToleranceMinutes,
    ).clamp(5, 60);
    final bool liveness = _parseBool(
      data['requireLivenessCheck'],
      defaults.requireLivenessCheck,
    );

    Timestamp? updatedAt;
    final dynamic rawUpdatedAt = data['updatedAt'];
    if (rawUpdatedAt is Timestamp) {
      updatedAt = rawUpdatedAt;
    } else if (rawUpdatedAt is DateTime) {
      updatedAt = Timestamp.fromDate(rawUpdatedAt);
    }

    final String updatedBy = (data['updatedBy'] ?? '').toString().trim();

    return SecuritySettings(
      deviceBindingEnabled: deviceBindingEnabled,
      maxStudentDevices: maxDevices,
      schoolRadiusMeters: radius,
      maxGpsAccuracyMeters: accuracy,
      blockMockLocation: blockMock,
      schoolLat: validLat,
      schoolLng: validLng,
      schoolLocationLabel: locationLabel,
      enableLateTracking: enableLate,
      lateToleranceMinutes: lateTol,
      requireLivenessCheck: liveness,
      updatedAt: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Map<String, dynamic> toFirestoreMap({required String actorLabel}) {
    return <String, dynamic>{
      'deviceBindingEnabled': deviceBindingEnabled,
      'maxStudentDevices': maxStudentDevices.clamp(1, 2),
      'schoolRadiusMeters': schoolRadiusMeters.clamp(50.0, 500.0),
      'maxGpsAccuracyMeters': maxGpsAccuracyMeters.clamp(10.0, 100.0),
      'blockMockLocation': blockMockLocation,
      'schoolLat': schoolLat,
      'schoolLng': schoolLng,
      'schoolLocationLabel': schoolLocationLabel.trim().isNotEmpty
          ? schoolLocationLabel.trim()
          : defaultLocationLabel,
      'enableLateTracking': enableLateTracking,
      'lateToleranceMinutes': lateToleranceMinutes.clamp(5, 60),
      'requireLivenessCheck': requireLivenessCheck,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': actorLabel,
    };
  }
}

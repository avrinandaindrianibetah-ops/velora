import 'package:cloud_firestore/cloud_firestore.dart';

class SecuritySettings {
  final bool deviceBindingEnabled;
  final int maxStudentDevices;
  final double schoolRadiusMeters;
  final double maxGpsAccuracyMeters;
  final bool blockMockLocation;
  final Timestamp? updatedAt;
  final String updatedBy;

  const SecuritySettings({
    this.deviceBindingEnabled = true,
    this.maxStudentDevices = 2,
    this.schoolRadiusMeters = 150.0,
    this.maxGpsAccuracyMeters = 25.0,
    this.blockMockLocation = true,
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
    Timestamp? updatedAt,
    String? updatedBy,
  }) {
    return SecuritySettings(
      deviceBindingEnabled: deviceBindingEnabled ?? this.deviceBindingEnabled,
      maxStudentDevices: maxStudentDevices ?? this.maxStudentDevices,
      schoolRadiusMeters: schoolRadiusMeters ?? this.schoolRadiusMeters,
      maxGpsAccuracyMeters: maxGpsAccuracyMeters ?? this.maxGpsAccuracyMeters,
      blockMockLocation: blockMockLocation ?? this.blockMockLocation,
      updatedAt: updatedAt ?? this.updatedAt,
      updatedBy: updatedBy ?? this.updatedBy,
    );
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
    if (raw is String) return double.tryParse(raw.trim()) ?? fallback;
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
    ).clamp(50.0, 300.0);
    final double accuracy = _parseDouble(
      data['maxGpsAccuracyMeters'],
      defaults.maxGpsAccuracyMeters,
    ).clamp(10.0, 50.0);
    final bool blockMock = _parseBool(
      data['blockMockLocation'],
      defaults.blockMockLocation,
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
      updatedAt: updatedAt,
      updatedBy: updatedBy,
    );
  }

  Map<String, dynamic> toFirestoreMap({required String actorLabel}) {
    return <String, dynamic>{
      'deviceBindingEnabled': deviceBindingEnabled,
      'maxStudentDevices': maxStudentDevices.clamp(1, 2),
      'schoolRadiusMeters': schoolRadiusMeters.clamp(50.0, 300.0),
      'maxGpsAccuracyMeters': maxGpsAccuracyMeters.clamp(10.0, 50.0),
      'blockMockLocation': blockMockLocation,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': actorLabel,
    };
  }
}

class SecuritySettingsService {
  SecuritySettingsService._();

  static SecuritySettings _cached = SecuritySettings.defaults;

  static SecuritySettings get cached => _cached;

  static DocumentReference<Map<String, dynamic>> get _docRef =>
      FirebaseFirestore.instance.collection('settings').doc('security');

  static Future<SecuritySettings> fetchSettings({
    Duration timeout = const Duration(seconds: 4),
  }) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> snapshot =
          await _docRef.get().timeout(timeout);
      if (snapshot.exists && snapshot.data() != null) {
        _cached = SecuritySettings.fromMap(snapshot.data());
      }
      return _cached;
    } catch (_) {
      return _cached;
    }
  }

  static Stream<SecuritySettings> watchSettings() {
    return _docRef.snapshots().map((snapshot) {
      if (snapshot.exists && snapshot.data() != null) {
        _cached = SecuritySettings.fromMap(snapshot.data());
      }
      return _cached;
    }).handleError((_) {
      // Pertahankan konfigurasi cache/bawaan saat jaringan bermasalah
    });
  }

  static Future<void> saveSettings({
    required SecuritySettings settings,
    required String updatedBy,
    required String actorName,
  }) async {
    await _docRef.set(
      settings.toFirestoreMap(actorLabel: updatedBy),
      SetOptions(merge: true),
    );
    _cached = settings.copyWith(
      updatedAt: Timestamp.now(),
      updatedBy: updatedBy,
    );

    try {
      await FirebaseFirestore.instance.collection('audit_logs').add({
        'action': 'Memperbarui pengaturan sistem',
        'actor_name': actorName,
        'category': 'Keamanan',
        'badge': 'Sistem',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Jangan gagalkan penyimpanan utama apabila pencatatan log tertunda
    }
  }

  static String formatUpdatedAt(Timestamp? timestamp) {
    if (timestamp == null) return '-';
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final DateTime dt = timestamp.toDate();
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[dt.month - 1];
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month ${dt.year} • $hour:$minute WITA';
  }
}

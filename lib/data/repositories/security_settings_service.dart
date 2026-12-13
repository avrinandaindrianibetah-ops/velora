import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/security_settings.dart';

export '../models/security_settings.dart';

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
    final DateTime dt =
        timestamp.toDate().toUtc().add(const Duration(hours: 8));
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[dt.month - 1];
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month ${dt.year} • $hour:$minute WITA';
  }
}

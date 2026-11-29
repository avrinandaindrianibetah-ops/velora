import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'class_service.dart';
import 'schedule_import_service.dart';
import 'subject_service.dart';

/// Layanan pembersihan akun uji coba dan orkestrasi migrasi data resmi berversi
/// untuk 9 rombel simetris (`Kelas X-A..C`, `Kelas XI-A..C`, `Kelas XII-A..C`) tanpa jadwal simulasi.
class DataMigrationService {
  DataMigrationService._();

  static String? _lastRunUid;

  static const List<String> schoolDays = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  static bool isLegacyClassName(String raw) {
    final String lower = raw.trim().toLowerCase();
    if (lower.isEmpty || lower == '-') return true;
    if (lower.contains('ipa') || lower.contains('ips')) return true;
    if (lower == 'kelas m' || lower == 'm') return true;
    return false;
  }

  static bool isWeekendDay(String rawHari) {
    final String lower = rawHari.trim().toLowerCase();
    return lower == 'sabtu' || lower == 'minggu';
  }

  static List<String> sanitizeClassList(Iterable<dynamic> rawList) {
    final List<String> cleaned = <String>[];
    final Set<String> seen = <String>{};
    for (final dynamic item in rawList) {
      final String s = item.toString().trim();
      if (isLegacyClassName(s)) continue;
      final String formatted =
          ClassService.normalizeToStandardClassName(s) ??
              (s.toLowerCase().startsWith('kelas ') ? s : 'Kelas $s');
      final String key = formatted.toLowerCase();
      if (seen.add(key)) {
        cleaned.add(formatted);
      }
    }
    return cleaned;
  }

  /// Menghapus akun uji coba ("5555555555555555", nisn "kkkkkkkkkk", atau kelas "Kelas M")
  /// beserta data perangkat tertautnya secara aman.
  static Future<void> cleanupTestAccounts() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final QuerySnapshot<Map<String, dynamic>> allUsersSnap = await db
          .collection('users')
          .get()
          .timeout(const Duration(seconds: 6));

      for (final doc in allUsersSnap.docs) {
        if (doc.id == currentUid) continue;
        final Map<String, dynamic> data = doc.data();
        final String role =
            (data['role'] ?? '').toString().toLowerCase().trim();
        if (role == 'admin' || role == 'operator') continue;

        final String nama =
            (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
        final String nisn =
            (data['nisn'] ?? data['nisn_nip'] ?? data['nis_nip'] ?? '')
                .toString()
                .trim()
                .toLowerCase();
        final String kelas =
            (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                .toString()
                .trim()
                .toLowerCase();

        final bool isTestAccount = nama == '5555555555555555' ||
            nisn == 'kkkkkkkkkk' ||
            kelas == 'kelas m' ||
            kelas == 'm';

        if (!isTestAccount) continue;

        try {
          await ScheduleImportService.unlinkTeacherFromSchedules(doc.id);
        } catch (_) {}
        await _cleanupLinkedDevicesForUser(db, doc.id);
        await doc.reference.delete();

        try {
          await db.collection('audit_logs').add({
            'action':
                'Membersihkan akun uji coba (${nama.isNotEmpty ? nama : doc.id})',
            'actor_name': 'Sistem',
            'actor_role': 'Sistem',
            'category': 'Hapus',
            'badge': 'Hapus',
            'timestamp': FieldValue.serverTimestamp(),
          });
        } catch (_) {}
      }
    } catch (_) {
      // Abaikan jika offline atau izin terbatas
    }
  }

  static Future<void> _cleanupLinkedDevicesForUser(
    FirebaseFirestore db,
    String uid,
  ) async {
    try {
      final QuerySnapshot<Map<String, dynamic>> subDevices = await db
          .collection('users')
          .doc(uid)
          .collection('registeredDevices')
          .get()
          .timeout(const Duration(seconds: 4));
      for (final d in subDevices.docs) {
        await d.reference.delete();
      }
    } catch (_) {}

    for (final String field in const <String>['userId', 'uid', 'siswa_id']) {
      try {
        final QuerySnapshot<Map<String, dynamic>> devDocs = await db
            .collection('devices')
            .where(field, isEqualTo: uid)
            .get()
            .timeout(const Duration(seconds: 4));
        for (final d in devDocs.docs) {
          await d.reference.delete();
        }
      } catch (_) {}
    }
  }

  /// Menjalankan migrasi otomatis berversi (`semester_ganjil_2026_rombel9_v4`)
  /// beserta pembersihan akun uji coba secara idempoten dan aman untuk semua role.
  static Future<void> runOnceIfNeeded() async {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (currentUid.isEmpty) return;
    if (_lastRunUid == currentUid) return;
    _lastRunUid = currentUid;

    try {
      await cleanupTestAccounts();
    } catch (e, st) {
      debugPrint('CLEANUP TEST ACCOUNTS WARNING: $e\n$st');
    }

    try {
      await SubjectService.ensureDefaultSubjectsExist();
    } catch (e, st) {
      debugPrint('SUBJECT SYNC WARNING: $e\n$st');
    }

    try {
      await ScheduleImportService.runOfficialScheduleMigrationV4();
    } catch (e, st) {
      debugPrint('OFFICIAL MIGRATION V4 WARNING: $e\n$st');
    }
  }
}

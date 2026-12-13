import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'class_service.dart';
import 'schedule_import_service.dart';
import 'subject_service.dart';

/// Layanan normalisasi nama kelas & orkestrasi migrasi data master resmi berversi
/// untuk 7 kelas resmi (`Kelas X`, `Kelas XI-A..C`, `Kelas XII-A..C`).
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
      final String formatted = ClassService.normalizeToStandardClassName(s) ??
          (s.toLowerCase().startsWith('kelas ') ? s : 'Kelas $s');
      final String key = formatted.toLowerCase();
      if (seen.add(key)) {
        cleaned.add(formatted);
      }
    }
    return cleaned;
  }

  /// Menjalankan migrasi otomatis berversi (7 Kelas Resmi & 20 Mapel Standar)
  /// secara idempoten (1x per sesi login admin).
  static Future<void> runOnceIfNeeded() async {
    final String currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (currentUid.isEmpty) return;
    if (_lastRunUid == currentUid) return;
    _lastRunUid = currentUid;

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

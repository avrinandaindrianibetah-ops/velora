import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

/// Ringkasan jadwal yang akan segera dimulai (untuk banner pengingat cerdas Web & APK).
class UpcomingScheduleReminder {
  final String scheduleId;
  final String subject;
  final String className;
  final String startTime;
  final String room;
  final int minutesUntilStart;

  const UpcomingScheduleReminder({
    required this.scheduleId,
    required this.subject,
    required this.className,
    required this.startTime,
    required this.room,
    required this.minutesUntilStart,
  });
}

/// Layanan Pengingat Jadwal Cerdas (10 menit sebelum sesi KBM dimulai).
/// Aman dijalankan di Chrome Web (banner in-app) maupun Android APK (notifikasi lokal).
class ScheduleReminderService {
  ScheduleReminderService._();

  static const String _enabledPrefKey = 'velora_smart_schedule_reminder_enabled';
  static const String _leadMinutesPrefKey = 'velora_smart_schedule_lead_minutes';
  static final Set<String> _notifiedTodayKeys = <String>{};

  static Future<bool> isReminderEnabled() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledPrefKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setReminderEnabled(bool enabled) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledPrefKey, enabled);
    } catch (_) {}
  }

  static Future<int> getLeadMinutes() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return (prefs.getInt(_leadMinutesPrefKey) ?? 10).clamp(5, 30);
    } catch (_) {
      return 10;
    }
  }

  static Future<void> setLeadMinutes(int minutes) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_leadMinutesPrefKey, minutes.clamp(5, 30));
    } catch (_) {}
  }

  /// Mem-parsing string jam mulai dari berbagai format jadwal (`"07:30 - 09:00"`, `"07.30"`, dll.).
  static ({int hour, int minute})? parseStartHourMinute(String rawTime) {
    final RegExpMatch? m =
        RegExp(r'(\d{1,2})\s*[:.]\s*(\d{2})').firstMatch(rawTime.trim());
    if (m == null) return null;
    final int? h = int.tryParse(m.group(1)!);
    final int? min = int.tryParse(m.group(2)!);
    if (h == null || min == null || h < 0 || h > 23 || min < 0 || min > 59) {
      return null;
    }
    return (hour: h, minute: min);
  }

  /// Menemukan sesi hari ini yang akan dimulai dalam `0..leadMinutes` menit dari `nowWita`.
  static List<UpcomingScheduleReminder> findUpcomingSessionsWithinWindow({
    required List<Map<String, dynamic>> todaySchedules,
    required DateTime nowWita,
    int leadMinutes = 10,
  }) {
    final int nowTotalMinutes = nowWita.hour * 60 + nowWita.minute;
    final List<UpcomingScheduleReminder> results = <UpcomingScheduleReminder>[];

    for (final Map<String, dynamic> item in todaySchedules) {
      final String rawJam = (item['jam'] ??
              item['jam_mulai'] ??
              item['jamMulai'] ??
              item['waktu'] ??
              '')
          .toString()
          .trim();
      final ({int hour, int minute})? parsed = parseStartHourMinute(rawJam);
      if (parsed == null) continue;

      final int startTotal = parsed.hour * 60 + parsed.minute;
      final int diff = startTotal - nowTotalMinutes;
      if (diff >= 0 && diff <= leadMinutes) {
        final String subject = (item['mataPelajaran'] ??
                item['mata_pelajaran'] ??
                item['mapel'] ??
                'Mata Pelajaran')
            .toString()
            .trim();
        final String kelas = (item['kelas'] ?? '-').toString().trim();
        final String room =
            (item['ruangan'] ?? item['ruang'] ?? '-').toString().trim();
        final String id = (item['id'] ?? '${subject}_${kelas}_$rawJam')
            .toString()
            .trim();
        final String startFmt =
            '${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';

        results.add(
          UpcomingScheduleReminder(
            scheduleId: id,
            subject: subject,
            className: kelas,
            startTime: startFmt,
            room: room,
            minutesUntilStart: diff,
          ),
        );
      }
    }

    results.sort((a, b) => a.minutesUntilStart.compareTo(b.minutesUntilStart));
    return results;
  }

  /// Menjalankan evaluasi pengingat cerdas dan memicu notifikasi lokal pada Android APK
  /// (serta mengembalikan daftar pengingat untuk banner in-app pada Web & Mobile).
  static Future<List<UpcomingScheduleReminder>> evaluateAndNotify({
    required List<Map<String, dynamic>> todaySchedules,
    required bool isTeacher,
  }) async {
    final bool enabled = await isReminderEnabled();
    if (!enabled) return const <UpcomingScheduleReminder>[];

    final int lead = await getLeadMinutes();
    final DateTime nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));
    final List<UpcomingScheduleReminder> upcoming =
        findUpcomingSessionsWithinWindow(
      todaySchedules: todaySchedules,
      nowWita: nowWita,
      leadMinutes: lead,
    );

    if (!kIsWeb && upcoming.isNotEmpty) {
      final String dayStamp =
          '${nowWita.year}-${nowWita.month}-${nowWita.day}';
      for (final UpcomingScheduleReminder item in upcoming) {
        final String dedupKey = '$dayStamp|${item.scheduleId}';
        if (_notifiedTodayKeys.contains(dedupKey)) continue;
        _notifiedTodayKeys.add(dedupKey);
        final String whenText = item.minutesUntilStart == 0
            ? 'dimulai sekarang'
            : 'dimulai ${item.minutesUntilStart} menit lagi (${item.startTime} WITA)';
        final String body = isTeacher
            ? '${item.subject} (${item.className}) $whenText. Siapkan pembukaan sesi presensi.'
            : '${item.subject} (${item.className}) $whenText. Bersiap melakukan presensi di kelas.';
        await NotificationService.showLocalNotification(
          title: 'Pengingat Jadwal VELORA',
          body: body,
        );
      }
    }

    return upcoming;
  }
}

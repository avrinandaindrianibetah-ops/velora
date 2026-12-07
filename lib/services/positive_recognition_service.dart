/// Lencana apresiasi positif kedisiplinan siswa VELORA.
class RecognitionBadge {
  final String id;
  final String title;
  final String subtitle;
  final bool earned;

  const RecognitionBadge({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.earned,
  });
}

class StudentRecognitionProfile {
  final int currentOnTimeStreakDays;
  final double attendancePercent;
  final int zeroAlpaBonusScore;
  final List<RecognitionBadge> badges;

  const StudentRecognitionProfile({
    required this.currentOnTimeStreakDays,
    required this.attendancePercent,
    required this.zeroAlpaBonusScore,
    required this.badges,
  });

  int get earnedCount => badges.where((b) => b.earned).length;
}

/// Layanan evaluasi Lencana Apresiasi & Kedisiplinan Positif Siswa (tanpa kesan gimik).
class PositiveRecognitionService {
  PositiveRecognitionService._();

  /// Menghitung streak hadir berturut-turut dan daftar lencana positif dari statistik kehadiran.
  static StudentRecognitionProfile evaluateStudentRecognition({
    required int totalSessions,
    required int hadirCount,
    required int alpaCount,
    required List<({String tanggalKey, String status, bool isLate})>
        recentEntries,
  }) {
    final double pct =
        totalSessions > 0 ? ((hadirCount / totalSessions) * 100.0) : 0.0;

    // Hitung streak hari hadir tepat waktu beruntun terbaru (per tanggalKey unik)
    final Map<String, bool> dayOnTime = <String, bool>{};
    for (final e in recentEntries) {
      final String k = e.tanggalKey.trim();
      if (k.isEmpty) continue;
      final bool isGood = e.status.toLowerCase() == 'hadir' && !e.isLate;
      dayOnTime[k] = (dayOnTime[k] ?? true) && isGood;
    }
    final List<String> sortedDates = dayOnTime.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    int streak = 0;
    for (final String d in sortedDates) {
      if (dayOnTime[d] == true) {
        streak++;
      } else {
        break;
      }
    }

    final bool earnedPerfect = totalSessions >= 5 && pct >= 99.5 && alpaCount == 0;
    final bool earnedZeroAlpa = totalSessions >= 3 && alpaCount == 0;
    final bool earnedStreak = streak >= 5;
    final bool earnedConsistent = totalSessions >= 5 && pct >= 90.0;

    final List<RecognitionBadge> badges = <RecognitionBadge>[
      RecognitionBadge(
        id: 'perfect_attendance',
        title: 'Kehadiran 100%',
        subtitle: 'Hadir penuh pada seluruh sesi tercatat',
        earned: earnedPerfect,
      ),
      RecognitionBadge(
        id: 'zero_alpa',
        title: 'Bebas Alpa',
        subtitle: '0 catatan tanpa keterangan semester ini',
        earned: earnedZeroAlpa,
      ),
      RecognitionBadge(
        id: 'ontime_streak',
        title: 'Tepat Waktu $streak Hari',
        subtitle: 'Minimal 5 hari hadir tepat waktu beruntun',
        earned: earnedStreak,
      ),
      RecognitionBadge(
        id: 'disciplined_student',
        title: 'Disiplin Teladan',
        subtitle: 'Persentase kehadiran stabil >= 90%',
        earned: earnedConsistent,
      ),
    ];

    return StudentRecognitionProfile(
      currentOnTimeStreakDays: streak,
      attendancePercent: pct,
      zeroAlpaBonusScore: earnedZeroAlpa ? 15 : 0,
      badges: badges,
    );
  }
}

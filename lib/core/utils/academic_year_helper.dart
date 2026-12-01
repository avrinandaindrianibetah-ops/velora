/// Helper terpusat untuk menentukan dan membentuk daftar opsi **Tahun Ajaran**
/// secara dinamis mengikuti kalender pendidikan Indonesia (dimulai bulan Juli).
class AcademicYearHelper {
  AcademicYearHelper._();

  static final RegExp _academicYearPattern = RegExp(r'^(\d{4})/(\d{4})$');

  /// Mengembalikan Tahun Ajaran aktif berdasarkan tanggal saat ini (atau [now]).
  ///
  /// Mengikuti kalender pendidikan Indonesia yang dimulai pada bulan Juli:
  /// - Bulan Juli–Desember (`month >= 7`): `'${year}/${year + 1}'`
  /// - Bulan Januari–Juni (`month < 7`): `'${year - 1}/${year}'`
  static String getCurrentAcademicYear([DateTime? now]) {
    final DateTime date = now ?? DateTime.now();
    final int startYear = date.month >= 7 ? date.year : date.year - 1;
    return '$startYear/${startYear + 1}';
  }

  /// Menormalisasi nilai tahun ajaran dari dokumen Firestore/input pengguna.
  /// Nilai kosong atau placeholder (`'-'`) dipetakan ke [getCurrentAcademicYear].
  static String normalizeAcademicYear(String? value, {DateTime? now}) {
    final String clean = (value ?? '').trim();
    if (clean.isEmpty || clean == '-') {
      return getCurrentAcademicYear(now);
    }
    return clean;
  }

  /// Menghasilkan daftar opsi Tahun Ajaran mulai dari tahun ajaran aktif sekarang
  /// hingga [futureYears] tahun ke depan tanpa menyertakan tahun ajaran lampau.
  ///
  /// Jika [includeIfPresent] terisi nilai lawas dari dokumen Firestore lama yang
  /// belum ada di daftar (mis. saat mengedit akun lama), nilai tersebut disisipkan
  /// secara aman agar `DropdownButtonFormField` tidak mengalami assertion error.
  static List<String> getAcademicYearOptions({
    int futureYears = 2,
    String? includeIfPresent,
    DateTime? now,
  }) {
    final DateTime date = now ?? DateTime.now();
    final int startYear = date.month >= 7 ? date.year : date.year - 1;
    final int safeFuture = futureYears < 0 ? 0 : futureYears;

    final List<String> options = <String>[
      for (int offset = 0; offset <= safeFuture; offset++)
        '${startYear + offset}/${startYear + offset + 1}',
    ];

    final String cleanExtra = (includeIfPresent ?? '').trim();
    if (cleanExtra.isNotEmpty &&
        cleanExtra != '-' &&
        !options.contains(cleanExtra)) {
      final int? extraStartYear = _extractStartYear(cleanExtra);
      if (extraStartYear != null && extraStartYear < startYear) {
        options.insert(0, cleanExtra);
      } else {
        options.add(cleanExtra);
      }
    }

    return options;
  }

  static int? _extractStartYear(String academicYear) {
    final RegExpMatch? match = _academicYearPattern.firstMatch(academicYear);
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }
}

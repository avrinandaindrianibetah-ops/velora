/// Hasil normalisasi informasi pengampu jadwal agar seluruh kartu jadwal
/// (Admin, Guru, dan Siswa) menampilkan nama guru secara bersih dan seragam.
class ScheduleTeacherDisplay {
  final String label;
  final bool isLinked;
  final String cleanName;

  const ScheduleTeacherDisplay({
    required this.label,
    required this.isLinked,
    required this.cleanName,
  });
}

/// Helper tunggal untuk pemformatan label pengampu, pengurutan ruangan moving class,
/// dan badge metrik sesi/ruang pada seluruh tampilan jadwal VELORA.
class ScheduleFormatHelper {
  ScheduleFormatHelper._();

  static const String unassignedTeacherLabel = 'Guru belum ditetapkan';

  static final RegExp _leadingRolePrefixRegex = RegExp(
    r'^(?:pengampu|kode\s+[a-z]+|guru)\s*:\s*',
    caseSensitive: false,
  );
  static final RegExp _wrappedGuruCodeRegex = RegExp(
    r'^guru\s*\(\s*([a-z0-9]+)\s*\)$',
    caseSensitive: false,
  );
  static final RegExp _legacyUnassignedCodeRegex = RegExp(
    r'^kode\s+(?:[a-z]+\s*:\s*)?[a-z0-9-]+(?:\s*(?:•|-|\|).*)?$',
    caseSensitive: false,
  );
  static final RegExp _trailingCodeRegex = RegExp(
    r'^(.*?)\s*\(\s*([A-Z0-9]{2,4})\s*\)$',
  );

  /// Menormalisasi `guruNama` secara defensif agar selalu bersih dari label lama:
  /// - Jika `guruNama` valid: langsung nama guru (contoh: `Christian Nawipa, S.Kom.`).
  /// - Jika `guruNama` kosong atau placeholder lama: `Guru belum ditetapkan`.
  static ScheduleTeacherDisplay formatTeacherInfo(String? guruNama) {
    String cleanName = (guruNama ?? '').trim();

    // 1. Tangkap pola placeholder lama seperti `Kode ... • ...` sebelum awalan dipotong
    if (_legacyUnassignedCodeRegex.hasMatch(cleanName)) {
      cleanName = '';
    }

    // 2. Hapus awalan berulang `Pengampu:` atau `Guru:`
    while (_leadingRolePrefixRegex.hasMatch(cleanName)) {
      cleanName = cleanName.replaceFirst(_leadingRolePrefixRegex, '').trim();
    }

    // 3. Tangkap pola placeholder lama `Guru (XX)`
    if (_wrappedGuruCodeRegex.hasMatch(cleanName)) {
      cleanName = '';
    }

    // 4. Hilangkan awalan redundan `Guru ` sebelum nama
    cleanName = cleanName
        .replaceFirst(RegExp(r'^guru\s+', caseSensitive: false), '')
        .trim();

    // 5. Bersihkan akhiran inisial lama `(XX)` jika masih tersisa di data lama
    final RegExpMatch? trailingMatch = _trailingCodeRegex.firstMatch(cleanName);
    if (trailingMatch != null) {
      final String baseName = (trailingMatch.group(1) ?? '').trim();
      if (baseName.isNotEmpty) {
        cleanName = baseName;
      }
    }

    final String lowerName = cleanName.toLowerCase();
    if (lowerName.isEmpty ||
        lowerName == '-' ||
        lowerName == 'guru' ||
        lowerName == 'pengampu' ||
        lowerName == 'guru pengampu' ||
        lowerName == 'guru belum ditetapkan' ||
        lowerName == 'belum ditetapkan' ||
        lowerName.startsWith('belum ditaut') ||
        RegExp(r'^[A-Z]{2,4}$').hasMatch(cleanName)) {
      cleanName = '';
    }

    if (cleanName.isNotEmpty) {
      return ScheduleTeacherDisplay(
        label: cleanName,
        isLinked: true,
        cleanName: cleanName,
      );
    }

    return const ScheduleTeacherDisplay(
      label: unassignedTeacherLabel,
      isLinked: false,
      cleanName: '',
    );
  }

  /// Versi string ringkas dari `formatTeacherInfo`.
  static String formatTeacherLabel(String? guruNama) {
    return formatTeacherInfo(guruNama).label;
  }

  /// Urutan baku ruangan moving class:
  /// `Ruang Kelas`, `Ruang R1 (Mapil)`, `Ruang R2 (Mapil)`, `Ruang R3 (Mapil)`, lalu kustom A–Z.
  static int roomSortOrder(String rawRuang) {
    final String lower = rawRuang.trim().toLowerCase();
    if (lower == 'ruang kelas' || lower == 'kelas') return 0;
    if (lower.contains('r1')) return 1;
    if (lower.contains('r2')) return 2;
    if (lower.contains('r3')) return 3;
    return 4;
  }

  /// Mengurutkan daftar ruangan unik sesuai urutan baku moving class.
  static List<String> sortRoomNames(Iterable<String> rawRooms) {
    final Map<String, String> uniqueByLower = <String, String>{};
    for (final String r in rawRooms) {
      final String clean = r.trim();
      if (clean.isEmpty || clean == '-') continue;
      uniqueByLower.putIfAbsent(clean.toLowerCase(), () => clean);
    }
    final List<String> list = uniqueByLower.values.toList()
      ..sort((a, b) {
        final int orderCmp = roomSortOrder(a).compareTo(roomSortOrder(b));
        if (orderCmp != 0) return orderCmp;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return list;
  }

  /// Label ringkas chip filter ruangan (`Ruang Kelas`, `R1 (Mapil)`, `R2 (Mapil)`, `R3 (Mapil)`).
  static String shortRoomChipLabel(String rawRuang) {
    final String clean = rawRuang.trim();
    if (clean.isEmpty) return '-';
    if (clean.toLowerCase() == 'ruang kelas') return 'Ruang Kelas';
    if (clean.toLowerCase().startsWith('ruang ')) {
      return clean.substring(6).trim();
    }
    return clean;
  }

  /// Label metrik penghitung sesi yang akurat secara domain:
  /// - Mode `Semua` dengan > 1 ruangan: `<totalSesi> Sesi • <jumlahRuang> Ruang`
  /// - Mode 1 ruangan / terfilter 1 ruang: `<totalSesi> Sesi`
  static String formatSessionCountBadge({
    required int sessionCount,
    required int roomCount,
    required bool isAllRoomsMode,
  }) {
    if (isAllRoomsMode && roomCount > 1) {
      return '$sessionCount Sesi • $roomCount Ruang';
    }
    return '$sessionCount Sesi';
  }

  /// Menentukan label kategori jadwal (`Reguler` atau `Mapel Pilihan`)
  /// berdasarkan field `kategori_jadwal` maupun nama ruangan (`R1`/`R2`/`R3`/`Mapil`).
  static String resolveCategoryLabel({
    String? kategoriJadwal,
    String? ruangan,
  }) {
    final String kLower = (kategoriJadwal ?? '').trim().toLowerCase();
    if (kLower.contains('pilihan') || kLower.contains('mapil')) {
      return 'Mapel Pilihan';
    }
    if (kLower.contains('reguler') || kLower.contains('wajib')) {
      return 'Reguler';
    }
    final String rLower = (ruangan ?? '').trim().toLowerCase();
    if (rLower.contains('r1') ||
        rLower.contains('r2') ||
        rLower.contains('r3') ||
        rLower.contains('mapil')) {
      return 'Mapel Pilihan';
    }
    return 'Reguler';
  }

  /// Mengembalikan `true` jika jadwal termasuk kategori `Mapel Pilihan`.
  static bool isMapelPilihan({
    String? kategoriJadwal,
    String? ruangan,
  }) {
    return resolveCategoryLabel(
          kategoriJadwal: kategoriJadwal,
          ruangan: ruangan,
        ) ==
        'Mapel Pilihan';
  }

  /// Memformat nama ruangan secara bersih tanpa duplikasi kata `"Ruang"`.
  /// Contoh: `Ruang XI-A`, `Ruang R1 (XI-A)`, `Ruang X`.
  static String formatCleanRoomName(
    String? rawRuang, {
    String fallbackKelas = '',
  }) {
    String clean = (rawRuang ?? '').trim();
    if (clean.isEmpty || clean == '-') {
      clean = fallbackKelas.trim();
    }
    if (clean.isEmpty || clean == '-') return '-';

    // Hilangkan awalan berulang `Ruang ` agar tidak terjadi "Ruang Ruang ..."
    final String withoutRuang = clean
        .replaceFirst(RegExp(r'^(ruang\s+)+', caseSensitive: false), '')
        .trim();
    if (withoutRuang.isEmpty) return '-';

    // Jika berasal dari fallback kelas seperti "Kelas XI-A", jadikan "Ruang XI-A"
    final String withoutKelas = withoutRuang
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim();
    if (withoutKelas.isEmpty) return 'Ruang $withoutRuang';
    return 'Ruang $withoutKelas';
  }

  /// Label badge gabungan kategori & ruang untuk kartu jadwal 7 Rombel Mandiri:
  /// - `Reguler • Ruang XI-A`
  /// - `Mapel Pilihan • Ruang R1 (XI-A)`
  static String formatCategoryRoomBadge({
    String? kategoriJadwal,
    String? ruangan,
    String fallbackKelas = '',
  }) {
    final String category = resolveCategoryLabel(
      kategoriJadwal: kategoriJadwal,
      ruangan: ruangan,
    );
    final String cleanRoom = formatCleanRoomName(
      ruangan,
      fallbackKelas: fallbackKelas,
    );
    if (cleanRoom == '-') return category;
    return '$category • $cleanRoom';
  }
}

/// Top-level helper kompatibel untuk pemformatan label pengampu jadwal.
String formatScheduleTeacherLabel(String? guruNama) {
  return ScheduleFormatHelper.formatTeacherLabel(guruNama);
}

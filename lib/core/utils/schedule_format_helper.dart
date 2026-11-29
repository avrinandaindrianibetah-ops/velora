/// Hasil normalisasi informasi pengampu jadwal agar seluruh kartu jadwal
/// (Admin, Guru, dan Siswa) menampilkan label yang bersih, seragam, dan tanpa kata "Guru" ganda.
class ScheduleTeacherDisplay {
  final String label;
  final bool isLinked;
  final String cleanName;
  final String cleanCode;

  const ScheduleTeacherDisplay({
    required this.label,
    required this.isLinked,
    required this.cleanName,
    required this.cleanCode,
  });
}

/// Helper tunggal untuk pemformatan label pengampu, pengurutan ruangan moving class,
/// dan badge metrik sesi/ruang pada seluruh tampilan jadwal VELORA.
class ScheduleFormatHelper {
  ScheduleFormatHelper._();

  static final RegExp _leadingRolePrefixRegex = RegExp(
    r'^(pengampu|kode\s+guru|guru)\s*:\s*',
    caseSensitive: false,
  );
  static final RegExp _wrappedGuruCodeRegex = RegExp(
    r'^guru\s*\(\s*([a-z0-9]+)\s*\)$',
    caseSensitive: false,
  );
  static final RegExp _kodeUnlinkedRegex = RegExp(
    r'^(?:kode\s+guru\s*:\s*|kode\s+)([a-z0-9]+)(?:\s*(?:•|-|\|)?\s*\(?belum\s+ditautkan\)?)?$',
    caseSensitive: false,
  );
  static final RegExp _trailingCodeRegex = RegExp(
    r'^(.*?)\s*\(\s*([A-Z0-9]{2,4})\s*\)$',
  );

  /// Menormalisasi `guruNama` dan `kodeGuru` secara defensif:
  /// - Jika `guruNama` valid: `Pengampu: <guru_nama> (<kode_guru>)` (atau `Pengampu: <guru_nama>` bila tanpa kode).
  /// - Jika `guruNama` kosong / placeholder lama (`Guru (SM)`): `Kode Guru: <kode_guru> • Belum ditautkan`.
  static ScheduleTeacherDisplay formatTeacherInfo(
    String? guruNama,
    String? kodeGuru,
  ) {
    String cleanName = (guruNama ?? '').trim();
    String cleanCode = (kodeGuru ?? '').trim().toUpperCase();

    // 1. Hapus awalan berulang `Pengampu:`, `Kode Guru:`, `Guru:`
    while (_leadingRolePrefixRegex.hasMatch(cleanName)) {
      cleanName = cleanName.replaceFirst(_leadingRolePrefixRegex, '').trim();
    }

    // 2. Tangkap pola placeholder lama `Guru (SM)` atau `Guru (OCW)`
    final RegExpMatch? wrappedMatch =
        _wrappedGuruCodeRegex.firstMatch(cleanName);
    if (wrappedMatch != null) {
      if (cleanCode.isEmpty) {
        cleanCode = (wrappedMatch.group(1) ?? '').trim().toUpperCase();
      }
      cleanName = '';
    }

    // 3. Tangkap pola `Kode SM • Belum ditautkan` atau `Kode SM (Belum ditautkan)`
    final RegExpMatch? kodeMatch = _kodeUnlinkedRegex.firstMatch(cleanName);
    if (kodeMatch != null) {
      if (cleanCode.isEmpty) {
        cleanCode = (kodeMatch.group(1) ?? '').trim().toUpperCase();
      }
      cleanName = '';
    }

    // 4. Hilangkan awalan redundan `Guru ` sebelum nama/kode
    cleanName = cleanName
        .replaceFirst(RegExp(r'^guru\s+', caseSensitive: false), '')
        .trim();

    // 5. Jika nama sudah mengandung akhiran `(KODE)` dan sama dengan kode, ekstrak rapi
    final RegExpMatch? trailingMatch = _trailingCodeRegex.firstMatch(cleanName);
    if (trailingMatch != null) {
      final String baseName = (trailingMatch.group(1) ?? '').trim();
      final String embeddedCode =
          (trailingMatch.group(2) ?? '').trim().toUpperCase();
      if (baseName.isNotEmpty) {
        cleanName = baseName;
        if (cleanCode.isEmpty) {
          cleanCode = embeddedCode;
        }
      }
    }

    final String lowerName = cleanName.toLowerCase();
    if (lowerName.isEmpty ||
        lowerName == '-' ||
        lowerName == 'guru' ||
        lowerName == 'pengampu' ||
        lowerName == 'guru pengampu' ||
        lowerName == 'belum ditautkan') {
      cleanName = '';
    } else if (cleanCode.isNotEmpty && cleanName.toUpperCase() == cleanCode) {
      cleanName = '';
    } else if (cleanCode.isEmpty && RegExp(r'^[A-Z]{2,4}$').hasMatch(cleanName)) {
      cleanCode = cleanName.toUpperCase();
      cleanName = '';
    }

    if (cleanName.isNotEmpty) {
      final String label = cleanCode.isNotEmpty
          ? 'Pengampu: $cleanName ($cleanCode)'
          : 'Pengampu: $cleanName';
      return ScheduleTeacherDisplay(
        label: label,
        isLinked: true,
        cleanName: cleanName,
        cleanCode: cleanCode,
      );
    }

    if (cleanCode.isNotEmpty) {
      return ScheduleTeacherDisplay(
        label: 'Kode Guru: $cleanCode • Belum ditautkan',
        isLinked: false,
        cleanName: '',
        cleanCode: cleanCode,
      );
    }

    return const ScheduleTeacherDisplay(
      label: 'Kode Guru: - • Belum ditautkan',
      isLinked: false,
      cleanName: '',
      cleanCode: '',
    );
  }

  /// Versi string ringkas dari `formatTeacherInfo`.
  static String formatTeacherLabel(String? guruNama, String? kodeGuru) {
    return formatTeacherInfo(guruNama, kodeGuru).label;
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
String formatScheduleTeacherLabel(String? guruNama, String? kodeGuru) {
  return ScheduleFormatHelper.formatTeacherLabel(guruNama, kodeGuru);
}

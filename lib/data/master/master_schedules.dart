import 'master_teachers.dart';

/// Template satu slot jadwal pada dataset Excel resmi SMA Negeri 2 Tondano.
class MasterScheduleSlotTemplate {
  final String hari;
  final String jamMulai;
  final String jamSelesai;
  final String mapel;

  const MasterScheduleSlotTemplate({
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.mapel,
  });
}

/// Representasi 1 sesi jadwal resmi hasil ekspansi untuk 7 Rombel Resmi
/// (1 Kelas X + 3 Kelas XI + 3 Kelas XII = 131 sesi).
class MasterOfficialScheduleSession {
  final String kelas;
  final String tingkat;
  final String kategoriJadwal;
  final String ruangan;
  final String hari;
  final String jamMulai;
  final String jamSelesai;
  final String mapel;
  final String guruNama;

  const MasterOfficialScheduleSession({
    required this.kelas,
    required this.tingkat,
    required this.kategoriJadwal,
    required this.ruangan,
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.mapel,
    required this.guruNama,
  });
}

/// Data master murni jadwal resmi Excel Semester Ganjil 2026/2027
/// (7 Rombel Resmi: `Kelas X`, `XI-A..C`, `XII-A..C` = 131 sesi jadwal resmi:
/// 68 Reguler + 63 Mapel Pilihan).
///
/// Terpisah sepenuhnya dari layanan Firestore maupun data uji coba agar
/// pembaruan jadwal semester berikutnya cukup dilakukan di folder `lib/data/master/`.
class MasterSchedules {
  MasterSchedules._();

  static const String semesterLabel = 'Ganjil 2026/2027';

  static const String kategoriReguler = 'Reguler';
  static const String kategoriMapil = 'Mapel Pilihan';

  // ==================== BLOK DATASET RESMI (45 MENIT/JP, ISTIRAHAT 11:00–11:30) ====================

  /// 17 sesi Reguler Tingkat X
  static const List<MasterScheduleSlotTemplate> regulerX =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '10:15', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Pendidikan Pancasila'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Koding'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Geografi'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Informatika'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Sosiologi'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'PJOK'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '08:45', jamSelesai: '11:00', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Biologi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Seni Budaya'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Fisika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Pendidikan Agama'),
  ];

  /// 8 sesi Reguler Tingkat XI (berlaku untuk XI-A, XI-B, XI-C)
  static const List<MasterScheduleSlotTemplate> regulerXI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '09:30', mapel: 'Pendidikan Pancasila'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'PJOK'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Pendidikan Agama'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Seni Budaya'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Bahasa Inggris'),
  ];

  /// 10 sesi Mapel Pilihan R1 Tingkat XI -> Kelas XI-A
  static const List<MasterScheduleSlotTemplate> mapilR1XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Biologi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Fisika'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Antropologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Fisika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Biologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Antropologi'),
  ];

  /// 10 sesi Mapel Pilihan R2 Tingkat XI -> Kelas XI-B
  static const List<MasterScheduleSlotTemplate> mapilR2XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sosiologi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Prakarya'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Geografi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Sosiologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Geografi'),
  ];

  /// 11 sesi Mapel Pilihan R3 Tingkat XI -> Kelas XI-C
  static const List<MasterScheduleSlotTemplate> mapilR3XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Jepang'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '12:15', jamSelesai: '14:30', mapel: 'Bahasa Jerman'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Informatika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '11:00', mapel: 'Informatika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Bahasa Jerman'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Bahasa Jepang'),
  ];

  /// 9 sesi Reguler Tingkat XII (berlaku untuk XII-A, XII-B, XII-C)
  static const List<MasterScheduleSlotTemplate> regulerXII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '09:30', mapel: 'PJOK'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Pendidikan Agama'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Seni Budaya'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Pendidikan Pancasila'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika'),
  ];

  /// 10 sesi Mapel Pilihan R1 Tingkat XII -> Kelas XII-A
  static const List<MasterScheduleSlotTemplate> mapilR1XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Biologi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Fisika'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Antropologi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Indonesia'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Antropologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Matematika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Fisika'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Biologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Bahasa Indonesia'),
  ];

  /// 11 sesi Mapel Pilihan R2 Tingkat XII -> Kelas XII-B
  static const List<MasterScheduleSlotTemplate> mapilR2XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Ekonomi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Geografi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Geografi'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Prakarya'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sosiologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Sosiologi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Geografi'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Kimia'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Ekonomi'),
  ];

  /// 11 sesi Mapel Pilihan R3 Tingkat XII -> Kelas XII-C
  static const List<MasterScheduleSlotTemplate> mapilR3XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Informatika'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Jerman'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Bahasa Jepang'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Sejarah'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Bahasa Inggris'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Bahasa Jepang'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Bahasa Jepang'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Bahasa Jerman'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Informatika'),
  ];

  /// Membentuk tepat **131 sesi jadwal resmi** (68 Reguler + 63 Mapel Pilihan) untuk 7 Kelas Resmi:
  /// - Kelas X: 17 sesi (Reguler • Ruang X)
  /// - Kelas XI-A: 18 sesi (8 Reguler + 10 Mapil R1)
  /// - Kelas XI-B: 18 sesi (8 Reguler + 10 Mapil R2)
  /// - Kelas XI-C: 19 sesi (8 Reguler + 11 Mapil R3)
  /// - Kelas XII-A: 19 sesi (9 Reguler + 10 Mapil R1)
  /// - Kelas XII-B: 20 sesi (9 Reguler + 11 Mapil R2)
  /// - Kelas XII-C: 20 sesi (9 Reguler + 11 Mapil R3)
  static List<MasterOfficialScheduleSession> buildOfficial131Sessions() {
    final List<MasterOfficialScheduleSession> sessions =
        <MasterOfficialScheduleSession>[];

    void addSlots({
      required String kelas,
      required String tingkat,
      required String kategoriJadwal,
      required String ruangan,
      required List<MasterScheduleSlotTemplate> slots,
    }) {
      for (final MasterScheduleSlotTemplate slot in slots) {
        final String resolvedGuruNama = resolveOfficialTeacherName(
              kategori: kategoriJadwal,
              mapel: slot.mapel,
            ) ??
            '';
        sessions.add(
          MasterOfficialScheduleSession(
            kelas: kelas,
            tingkat: tingkat,
            kategoriJadwal: kategoriJadwal,
            ruangan: ruangan,
            hari: slot.hari,
            jamMulai: slot.jamMulai,
            jamSelesai: slot.jamSelesai,
            mapel: slot.mapel,
            guruNama: resolvedGuruNama,
          ),
        );
      }
    }

    // Kelas X (1 Rombel: 17 sesi Reguler • Ruang X)
    addSlots(
      kelas: 'Kelas X',
      tingkat: 'X',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang X',
      slots: regulerX,
    );

    // Kelas XI-A (8 Reguler + 10 Mapil R1 = 18 sesi)
    addSlots(
      kelas: 'Kelas XI-A',
      tingkat: 'XI',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XI-A',
      slots: regulerXI,
    );
    addSlots(
      kelas: 'Kelas XI-A',
      tingkat: 'XI',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R1 (XI-A)',
      slots: mapilR1XI,
    );

    // Kelas XI-B (8 Reguler + 10 Mapil R2 = 18 sesi)
    addSlots(
      kelas: 'Kelas XI-B',
      tingkat: 'XI',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XI-B',
      slots: regulerXI,
    );
    addSlots(
      kelas: 'Kelas XI-B',
      tingkat: 'XI',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R2 (XI-B)',
      slots: mapilR2XI,
    );

    // Kelas XI-C (8 Reguler + 11 Mapil R3 = 19 sesi)
    addSlots(
      kelas: 'Kelas XI-C',
      tingkat: 'XI',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XI-C',
      slots: regulerXI,
    );
    addSlots(
      kelas: 'Kelas XI-C',
      tingkat: 'XI',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R3 (XI-C)',
      slots: mapilR3XI,
    );

    // Kelas XII-A (9 Reguler + 10 Mapil R1 = 19 sesi)
    addSlots(
      kelas: 'Kelas XII-A',
      tingkat: 'XII',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XII-A',
      slots: regulerXII,
    );
    addSlots(
      kelas: 'Kelas XII-A',
      tingkat: 'XII',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R1 (XII-A)',
      slots: mapilR1XII,
    );

    // Kelas XII-B (9 Reguler + 11 Mapil R2 = 20 sesi)
    addSlots(
      kelas: 'Kelas XII-B',
      tingkat: 'XII',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XII-B',
      slots: regulerXII,
    );
    addSlots(
      kelas: 'Kelas XII-B',
      tingkat: 'XII',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R2 (XII-B)',
      slots: mapilR2XII,
    );

    // Kelas XII-C (9 Reguler + 11 Mapil R3 = 20 sesi)
    addSlots(
      kelas: 'Kelas XII-C',
      tingkat: 'XII',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang XII-C',
      slots: regulerXII,
    );
    addSlots(
      kelas: 'Kelas XII-C',
      tingkat: 'XII',
      kategoriJadwal: kategoriMapil,
      ruangan: 'Ruang R3 (XII-C)',
      slots: mapilR3XII,
    );

    return sessions;
  }
}

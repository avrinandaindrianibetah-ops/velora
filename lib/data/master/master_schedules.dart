/// Template satu slot jadwal pada dataset Excel resmi SMA Negeri 2 Tondano.
class MasterScheduleSlotTemplate {
  final String hari;
  final String jamMulai;
  final String jamSelesai;
  final String mapel;
  final String kodeGuru;

  const MasterScheduleSlotTemplate({
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.mapel,
    required this.kodeGuru,
  });
}

/// Representasi 1 sesi jadwal resmi hasil ekspansi untuk 9 Rombel Simetris.
class MasterOfficialScheduleSession {
  final String kelas;
  final String tingkat;
  final String kategoriJadwal;
  final String ruangan;
  final String hari;
  final String jamMulai;
  final String jamSelesai;
  final String mapel;
  final String kodeGuru;

  const MasterOfficialScheduleSession({
    required this.kelas,
    required this.tingkat,
    required this.kategoriJadwal,
    required this.ruangan,
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.mapel,
    required this.kodeGuru,
  });
}

/// Data master murni jadwal resmi Excel Semester Ganjil 2026/2027
/// (9 Rombel Simetris, 165 sesi jadwal, 20 `kode_guru` resmi).
///
/// Terpisah sepenuhnya dari layanan Firestore maupun data uji coba agar
/// pembaruan jadwal semester berikutnya cukup dilakukan di folder `lib/data/master/`.
class MasterSchedules {
  MasterSchedules._();

  static const String semesterLabel = 'Ganjil 2026/2027';

  static const String kategoriReguler = 'Reguler';
  static const String kategoriMapil = 'Mapel Pilihan';

  /// Daftar konstanta 20 kode guru resmi dari jadwal Semester Ganjil 2026/2027.
  static const List<String> officialTeacherCodes = <String>[
    'DHK',
    'FE',
    'FFK',
    'GR',
    'HS',
    'JW',
    'JWK',
    'MLP',
    'MS',
    'OCW',
    'OM',
    'OR',
    'QR',
    'RT',
    'SAM',
    'SL',
    'SM',
    'SP',
    'SS',
    'WE',
  ];

  // ==================== BLOK DATASET RESMI (45 MENIT/JP, ISTIRAHAT 11:00–11:30) ====================

  /// 17 sesi Reguler Tingkat X
  static const List<MasterScheduleSlotTemplate> regulerX =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '10:15', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Ekonomi', kodeGuru: 'QR'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Ekonomi', kodeGuru: 'QR'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Pendidikan Pancasila', kodeGuru: 'JW'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Koding', kodeGuru: 'DHK'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Geografi', kodeGuru: 'HS'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Informatika', kodeGuru: 'DHK'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Sosiologi', kodeGuru: 'GR'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'PJOK', kodeGuru: 'RT'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '08:45', jamSelesai: '11:00', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Biologi', kodeGuru: 'WE'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Seni Budaya', kodeGuru: 'FFK'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Fisika', kodeGuru: 'MLP'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Pendidikan Agama', kodeGuru: 'SAM'),
  ];

  /// 8 sesi Reguler Tingkat XI (berlaku untuk XI-A, XI-B, XI-C)
  static const List<MasterScheduleSlotTemplate> regulerXI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '09:30', mapel: 'Pendidikan Pancasila', kodeGuru: 'JW'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'PJOK', kodeGuru: 'RT'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Pendidikan Agama', kodeGuru: 'SAM'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Seni Budaya', kodeGuru: 'FFK'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
  ];

  /// 10 sesi Mapel Pilihan R1 Tingkat XI -> Kelas XI-A
  static const List<MasterScheduleSlotTemplate> mapilR1XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Biologi', kodeGuru: 'WE'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Fisika', kodeGuru: 'MLP'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Antropologi', kodeGuru: 'OR'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Fisika', kodeGuru: 'MLP'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Biologi', kodeGuru: 'WE'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Antropologi', kodeGuru: 'OR'),
  ];

  /// 10 sesi Mapel Pilihan R2 Tingkat XI -> Kelas XI-B
  static const List<MasterScheduleSlotTemplate> mapilR2XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sosiologi', kodeGuru: 'SM'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Ekonomi', kodeGuru: 'GR'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Prakarya', kodeGuru: 'SL'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Geografi', kodeGuru: 'HS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Sosiologi', kodeGuru: 'SM'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Ekonomi', kodeGuru: 'GR'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Ekonomi', kodeGuru: 'GR'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Geografi', kodeGuru: 'HS'),
  ];

  /// 11 sesi Mapel Pilihan R3 Tingkat XI -> Kelas XI-C
  static const List<MasterScheduleSlotTemplate> mapilR3XI =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Jepang', kodeGuru: 'JWK'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '12:15', jamSelesai: '14:30', mapel: 'Bahasa Jerman', kodeGuru: 'OM'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Informatika', kodeGuru: 'DHK'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '11:00', mapel: 'Informatika', kodeGuru: 'DHK'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Bahasa Jerman', kodeGuru: 'OM'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Bahasa Jepang', kodeGuru: 'JWK'),
  ];

  /// 9 sesi Reguler Tingkat XII (berlaku untuk XII-A, XII-B, XII-C)
  static const List<MasterScheduleSlotTemplate> regulerXII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '08:00', jamSelesai: '09:30', mapel: 'PJOK', kodeGuru: 'RT'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Pendidikan Agama', kodeGuru: 'SAM'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '13:45', jamSelesai: '15:15', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Senin', jamMulai: '15:15', jamSelesai: '16:45', mapel: 'Seni Budaya', kodeGuru: 'FFK'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Pendidikan Pancasila', kodeGuru: 'JW'),
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika', kodeGuru: 'OCW'),
  ];

  /// 10 sesi Mapel Pilihan R1 Tingkat XII -> Kelas XII-A
  static const List<MasterScheduleSlotTemplate> mapilR1XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Biologi', kodeGuru: 'WE'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Fisika', kodeGuru: 'MLP'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Antropologi', kodeGuru: 'OR'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Antropologi', kodeGuru: 'OR'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Matematika', kodeGuru: 'OCW'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Fisika', kodeGuru: 'MLP'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Biologi', kodeGuru: 'WE'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Bahasa Indonesia', kodeGuru: 'FE'),
  ];

  /// 11 sesi Mapel Pilihan R2 Tingkat XII -> Kelas XII-B
  static const List<MasterScheduleSlotTemplate> mapilR2XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Ekonomi', kodeGuru: 'GR'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Geografi', kodeGuru: 'HS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Geografi', kodeGuru: 'HS'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Prakarya', kodeGuru: 'SL'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sosiologi', kodeGuru: 'SM'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Sosiologi', kodeGuru: 'SM'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Geografi', kodeGuru: 'HS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '12:15', mapel: 'Kimia', kodeGuru: 'SS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '12:15', jamSelesai: '13:45', mapel: 'Ekonomi', kodeGuru: 'GR'),
  ];

  /// 11 sesi Mapel Pilihan R3 Tingkat XII -> Kelas XII-C
  static const List<MasterScheduleSlotTemplate> mapilR3XII =
      <MasterScheduleSlotTemplate>[
    MasterScheduleSlotTemplate(hari: 'Selasa', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Informatika', kodeGuru: 'DHK'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '07:15', jamSelesai: '09:30', mapel: 'Bahasa Jerman', kodeGuru: 'OM'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '09:30', jamSelesai: '11:00', mapel: 'Bahasa Jepang', kodeGuru: 'JWK'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '11:30', jamSelesai: '13:45', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Rabu', jamMulai: '13:45', jamSelesai: '16:00', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '07:15', jamSelesai: '08:45', mapel: 'Sejarah', kodeGuru: 'MS'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '08:45', jamSelesai: '10:15', mapel: 'Bahasa Inggris', kodeGuru: 'SP'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '10:15', jamSelesai: '11:00', mapel: 'Bahasa Jepang', kodeGuru: 'JWK'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '11:30', jamSelesai: '13:00', mapel: 'Bahasa Jepang', kodeGuru: 'JWK'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '13:00', jamSelesai: '14:30', mapel: 'Bahasa Jerman', kodeGuru: 'OM'),
    MasterScheduleSlotTemplate(hari: 'Kamis', jamMulai: '14:30', jamSelesai: '16:00', mapel: 'Informatika', kodeGuru: 'DHK'),
  ];

  /// Membentuk tepat 165 sesi jadwal resmi untuk 9 Rombel Simetris:
  /// - Kelas X-A: 17 sesi (Reguler)
  /// - Kelas X-B: 17 sesi (Reguler)
  /// - Kelas X-C: 17 sesi (Reguler)
  /// - Kelas XI-A: 18 sesi (8 Reguler + 10 Mapil R1)
  /// - Kelas XI-B: 18 sesi (8 Reguler + 10 Mapil R2)
  /// - Kelas XI-C: 19 sesi (8 Reguler + 11 Mapil R3)
  /// - Kelas XII-A: 19 sesi (9 Reguler + 10 Mapil R1)
  /// - Kelas XII-B: 20 sesi (9 Reguler + 11 Mapil R2)
  /// - Kelas XII-C: 20 sesi (9 Reguler + 11 Mapil R3)
  static List<MasterOfficialScheduleSession> buildOfficial165Sessions() {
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
            kodeGuru: slot.kodeGuru,
          ),
        );
      }
    }

    // Kelas X-A, X-B, X-C (masing-masing 17 sesi Reguler = 51 sesi)
    addSlots(
      kelas: 'Kelas X-A',
      tingkat: 'X',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang X-A',
      slots: regulerX,
    );
    addSlots(
      kelas: 'Kelas X-B',
      tingkat: 'X',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang X-B',
      slots: regulerX,
    );
    addSlots(
      kelas: 'Kelas X-C',
      tingkat: 'X',
      kategoriJadwal: kategoriReguler,
      ruangan: 'Ruang X-C',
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

/// Representasi satu guru resmi pada master database SMA Negeri 2 Tondano.
///
/// Hanya menyimpan **Nama Lengkap Resmi**, email default, dan daftar bidang
/// mata pelajaran — tidak menyimpan inisial atau kode guru.
class MasterTeacherData {
  final String namaLengkap;
  final String email;
  final List<String> bidang;

  const MasterTeacherData({
    required this.namaLengkap,
    required this.email,
    required this.bidang,
  });
}

/// Master database tepat **19 guru unik resmi SMA Negeri 2 Tondano**
/// (Semester Ganjil 2026/2027).
const List<MasterTeacherData> masterTeachers = <MasterTeacherData>[
  MasterTeacherData(
    namaLengkap: 'Donny H. Kolibu, S.Pd.',
    email: 'donny.kolibu@sman2tondano.sch.id',
    bidang: <String>['Informatika', 'Koding'],
  ),
  MasterTeacherData(
    namaLengkap: 'Femmie Ering, S.Pd.',
    email: 'femmie.ering@sman2tondano.sch.id',
    bidang: <String>['Bahasa Indonesia'],
  ),
  MasterTeacherData(
    namaLengkap: 'Ferry F. Karundeng, S.Pd., M.Pd.',
    email: 'ferry.karundeng@sman2tondano.sch.id',
    bidang: <String>['Seni Budaya'],
  ),
  MasterTeacherData(
    namaLengkap: 'Geymi Rumondor, S.Pd.',
    email: 'geymi.rumondor@sman2tondano.sch.id',
    bidang: <String>['Sosiologi', 'Ekonomi'],
  ),
  MasterTeacherData(
    namaLengkap: 'Hastri Sondakh, S.Pd.',
    email: 'hastri.sondakh@sman2tondano.sch.id',
    bidang: <String>['Geografi'],
  ),
  MasterTeacherData(
    namaLengkap: 'Janny W. Koloy, S.Pd.',
    email: 'janny.koloy@sman2tondano.sch.id',
    bidang: <String>['Bahasa Jepang'],
  ),
  MasterTeacherData(
    namaLengkap: 'Juanda Walangare, S.Pd.',
    email: 'juanda.walangare@sman2tondano.sch.id',
    bidang: <String>['PPKn'],
  ),
  MasterTeacherData(
    namaLengkap: 'Margaretha L. Pagalo, S.Pd.',
    email: 'margaretha.pagalo@sman2tondano.sch.id',
    bidang: <String>['Fisika'],
  ),
  MasterTeacherData(
    namaLengkap: 'Mario Soputan, S.Pd.',
    email: 'mario.soputan@sman2tondano.sch.id',
    bidang: <String>['Sejarah'],
  ),
  MasterTeacherData(
    namaLengkap: 'Octaviany C. Walean, S.Pd., M.Pd.',
    email: 'octaviany.walean@sman2tondano.sch.id',
    bidang: <String>['Matematika'],
  ),
  MasterTeacherData(
    namaLengkap: 'Olivia Rumagit, S.Pd.',
    email: 'olivia.rumagit@sman2tondano.sch.id',
    bidang: <String>['Ekonomi', 'Antropologi'],
  ),
  MasterTeacherData(
    namaLengkap: 'Ousye Manengkey, S.Pd.',
    email: 'ousye.manengkey@sman2tondano.sch.id',
    bidang: <String>['Bahasa Jerman'],
  ),
  MasterTeacherData(
    namaLengkap: 'Raymon Tangkere, S.Pd.',
    email: 'raymon.tangkere@sman2tondano.sch.id',
    bidang: <String>['PJOK'],
  ),
  MasterTeacherData(
    namaLengkap: 'Santi Saputra, S.Pd.',
    email: 'santi.saputra@sman2tondano.sch.id',
    bidang: <String>['Kimia'],
  ),
  MasterTeacherData(
    namaLengkap: 'Semuel A. Marentek, S.Pd.K.',
    email: 'semuel.marentek@sman2tondano.sch.id',
    bidang: <String>['Pendidikan Agama'],
  ),
  MasterTeacherData(
    namaLengkap: 'Sherly Pangemanan, S.Pd.',
    email: 'sherly.pangemanan@sman2tondano.sch.id',
    bidang: <String>['Bahasa Inggris'],
  ),
  MasterTeacherData(
    namaLengkap: 'Susan Lumowa, S.Pd.',
    email: 'susan.lumowa@sman2tondano.sch.id',
    bidang: <String>['Prakarya'],
  ),
  MasterTeacherData(
    namaLengkap: 'Syane Makaenas, S.Pd.',
    email: 'syane.makaenas@sman2tondano.sch.id',
    bidang: <String>['Sosiologi'],
  ),
  MasterTeacherData(
    namaLengkap: 'Wulan Engka, S.Pd.',
    email: 'wulan.engka@sman2tondano.sch.id',
    bidang: <String>['Biologi'],
  ),
];

/// Menormalisasi nama mata pelajaran secara deterministik sebelum dicocokkan
/// ke pemetaan guru resmi:
/// - huruf kecil, `trim()`, rapikan spasi ganda
/// - hilangkan awalan `(ipa) `
/// - petakan hanya alias eksak 1-ke-1
String normalizeOfficialScheduleSubject(String raw) {
  String clean = raw.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.isEmpty || clean == '-') return '';

  // Hilangkan awalan "(ipa) " jika berasal dari format Excel lama
  clean = clean.replaceFirst(RegExp(r'^\(ipa\)\s*'), '').trim();
  if (clean.isEmpty || clean == '-') return '';

  const Map<String, String> exactAliases = <String, String>{
    'b. indo': 'bahasa indonesia',
    'b.indo': 'bahasa indonesia',
    'b indo': 'bahasa indonesia',
    'b. indonesia': 'bahasa indonesia',
    'b.indonesia': 'bahasa indonesia',
    'bah. indonesia': 'bahasa indonesia',
    'bahasa indo': 'bahasa indonesia',
    'bindo': 'bahasa indonesia',
    'b. ing': 'bahasa inggris',
    'b.ing': 'bahasa inggris',
    'b ing': 'bahasa inggris',
    'b. inggris': 'bahasa inggris',
    'b.inggris': 'bahasa inggris',
    'bah. inggris': 'bahasa inggris',
    'bahasa ing': 'bahasa inggris',
    'bing': 'bahasa inggris',
    'eko': 'ekonomi',
    'agama': 'pendidikan agama',
    'pai': 'pendidikan agama',
    'pak': 'pendidikan agama',
    'pabp': 'pendidikan agama',
    'pendidikan agama dan budi pekerti': 'pendidikan agama',
    'b. jepang': 'bahasa jepang',
    'b.jepang': 'bahasa jepang',
    'bah. jepang': 'bahasa jepang',
    'b. jerman': 'bahasa jerman',
    'b.jerman': 'bahasa jerman',
    'bah. jerman': 'bahasa jerman',
    'pkn': 'ppkn',
    'pendidikan pancasila dan kewarganegaraan': 'pendidikan pancasila',
    'mtk': 'matematika',
    'matematika wajib': 'matematika',
    'matematika peminatan': 'matematika tingkat lanjut',
    'mtk tingkat lanjut': 'matematika tingkat lanjut',
    'matematika tl': 'matematika tingkat lanjut',
    'penjas': 'pjok',
    'penjasorkes': 'pjok',
    'pendidikan jasmani olahraga dan kesehatan': 'pjok',
    'pendidikan jasmani, olahraga, dan kesehatan': 'pjok',
    'pkwu': 'prakarya',
    'prakarya dan kewirausahaan': 'prakarya',
    'sbd': 'seni budaya',
    'sbk': 'seni budaya',
    'tik': 'informatika',
    'teknologi informasi dan komunikasi': 'informatika',
  };

  return exactAliases[clean] ?? clean;
}

/// Fungsi pemetaan deterministik **0% salah sasaran** berdasarkan aturan eksak
/// gabungan dua file jadwal resmi SMA Negeri 2 Tondano (Reguler & Mapel Pilihan).
///
/// Mengembalikan **Nama Lengkap Resmi** guru jika cocok 100%, atau `null` bila
/// mata pelajaran tidak termasuk dalam daftar resmi.
String? resolveOfficialTeacherName({
  required String kategori,
  required String mapel,
}) {
  final String normalizedMapel = normalizeOfficialScheduleSubject(mapel);
  if (normalizedMapel.isEmpty) return null;

  final String kategoriLower = kategori.trim().toLowerCase();
  final bool isMapelPilihan =
      kategoriLower.contains('pilihan') || kategoriLower.contains('mapil');

  // Aturan khusus pembeda Reguler vs Mapel Pilihan (WAJIB)
  if (normalizedMapel == 'ekonomi') {
    return isMapelPilihan
        ? 'Geymi Rumondor, S.Pd.'
        : 'Olivia Rumagit, S.Pd.';
  }
  if (normalizedMapel == 'sosiologi') {
    return isMapelPilihan
        ? 'Syane Makaenas, S.Pd.'
        : 'Geymi Rumondor, S.Pd.';
  }

  // Aturan 1-ke-1 eksak lainnya (berlaku untuk Reguler maupun Mapel Pilihan)
  switch (normalizedMapel) {
    case 'informatika':
    case 'koding':
      return 'Donny H. Kolibu, S.Pd.';
    case 'bahasa indonesia':
      return 'Femmie Ering, S.Pd.';
    case 'seni budaya':
      return 'Ferry F. Karundeng, S.Pd., M.Pd.';
    case 'geografi':
      return 'Hastri Sondakh, S.Pd.';
    case 'bahasa jepang':
      return 'Janny W. Koloy, S.Pd.';
    case 'ppkn':
    case 'pendidikan pancasila':
      return 'Juanda Walangare, S.Pd.';
    case 'fisika':
      return 'Margaretha L. Pagalo, S.Pd.';
    case 'sejarah':
      return 'Mario Soputan, S.Pd.';
    case 'matematika':
    case 'matematika tingkat lanjut':
      return 'Octaviany C. Walean, S.Pd., M.Pd.';
    case 'antropologi':
      return 'Olivia Rumagit, S.Pd.';
    case 'bahasa jerman':
      return 'Ousye Manengkey, S.Pd.';
    case 'pjok':
      return 'Raymon Tangkere, S.Pd.';
    case 'kimia':
      return 'Santi Saputra, S.Pd.';
    case 'pendidikan agama':
      return 'Semuel A. Marentek, S.Pd.K.';
    case 'bahasa inggris':
      return 'Sherly Pangemanan, S.Pd.';
    case 'prakarya':
      return 'Susan Lumowa, S.Pd.';
    case 'biologi':
      return 'Wulan Engka, S.Pd.';
    default:
      return null;
  }
}

/// Akses terstruktur untuk master database 19 guru resmi SMA Negeri 2 Tondano.
class MasterTeachers {
  MasterTeachers._();

  static const List<MasterTeacherData> officialTeachers = masterTeachers;

  static String? resolveTeacherName({
    required String kategori,
    required String mapel,
  }) {
    return resolveOfficialTeacherName(kategori: kategori, mapel: mapel);
  }

  static MasterTeacherData? findByOfficialName(String namaLengkap) {
    final String target = namaLengkap.trim().toLowerCase();
    for (final MasterTeacherData teacher in officialTeachers) {
      if (teacher.namaLengkap.toLowerCase() == target) {
        return teacher;
      }
    }
    return null;
  }
}

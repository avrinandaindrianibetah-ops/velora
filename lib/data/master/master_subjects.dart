import '../models/subject_item.dart';

/// Data master resmi 20 mata pelajaran standar SMA (9 Wajib + 11 Pilihan)
/// SMA Negeri 2 Tondano (VELORA).
class MasterSubjects {
  MasterSubjects._();

  /// Daftar 20 mata pelajaran standar SMA (9 Wajib + 11 Pilihan)
  /// untuk pengisian awal otomatis di koleksi `subjects`.
  static const List<SubjectItem> defaultSubjects = <SubjectItem>[
    // Wajib (9)
    SubjectItem(id: '', nama: 'Bahasa Indonesia', kode: 'BIN', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Bahasa Inggris', kode: 'BING', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Informatika', kode: 'INF', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Matematika', kode: 'MTK', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Pendidikan Agama', kode: 'PAI', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Pendidikan Pancasila', kode: 'PPKN', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'PJOK', kode: 'PJOK', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Sejarah', kode: 'SEJ', kategori: 'Wajib'),
    SubjectItem(id: '', nama: 'Seni Budaya', kode: 'SBD', kategori: 'Wajib'),
    // Pilihan (11)
    SubjectItem(id: '', nama: 'Antropologi', kode: 'ANT', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Bahasa Jepang', kode: 'BJP', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Bahasa Jerman', kode: 'BJR', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Biologi', kode: 'BIO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Ekonomi', kode: 'EKO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Fisika', kode: 'FIS', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Geografi', kode: 'GEO', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Kimia', kode: 'KIM', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Koding', kode: 'KDG', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Prakarya', kode: 'PKW', kategori: 'Pilihan'),
    SubjectItem(id: '', nama: 'Sosiologi', kode: 'SOS', kategori: 'Pilihan'),
  ];
}

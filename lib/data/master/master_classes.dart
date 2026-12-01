/// Data master resmi 7 kelas SMA Negeri 2 Tondano (VELORA):
/// - Tingkat X (1 Rombel): `Kelas X`
/// - Tingkat XI (3 Rombel): `Kelas XI-A`, `Kelas XI-B`, `Kelas XI-C`
/// - Tingkat XII (3 Rombel): `Kelas XII-A`, `Kelas XII-B`, `Kelas XII-C`
///
/// Terpisah murni dari layanan Firestore maupun data uji coba agar mudah
/// diperbarui setiap pergantian semester/tahun ajaran.
class MasterClasses {
  MasterClasses._();

  static const List<String> tingkatOptions = <String>['X', 'XI', 'XII'];

  /// Daftar tepat 7 kelas resmi VELORA (`X`, `XI-A..C`, `XII-A..C`).
  static const List<({String id, String nama, String tingkat})> standardClasses =
      <({String id, String nama, String tingkat})>[
    (id: 'kelas_x', nama: 'Kelas X', tingkat: 'X'),
    (id: 'kelas_xi_a', nama: 'Kelas XI-A', tingkat: 'XI'),
    (id: 'kelas_xi_b', nama: 'Kelas XI-B', tingkat: 'XI'),
    (id: 'kelas_xi_c', nama: 'Kelas XI-C', tingkat: 'XI'),
    (id: 'kelas_xii_a', nama: 'Kelas XII-A', tingkat: 'XII'),
    (id: 'kelas_xii_b', nama: 'Kelas XII-B', tingkat: 'XII'),
    (id: 'kelas_xii_c', nama: 'Kelas XII-C', tingkat: 'XII'),
  ];

  static const List<String> standardClassNames = <String>[
    'Kelas X',
    'Kelas XI-A',
    'Kelas XI-B',
    'Kelas XI-C',
    'Kelas XII-A',
    'Kelas XII-B',
    'Kelas XII-C',
  ];
}

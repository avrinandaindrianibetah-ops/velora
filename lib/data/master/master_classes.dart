/// Data master resmi 9 rombel simetris SMA Negeri 2 Tondano (VELORA).
/// Terpisah murni dari layanan Firestore maupun data uji coba agar mudah
/// diperbarui setiap pergantian semester/tahun ajaran.
class MasterClasses {
  MasterClasses._();

  static const List<String> tingkatOptions = <String>['X', 'XI', 'XII'];

  /// Daftar tepat 9 rombel simetris resmi VELORA (`X-A..C`, `XI-A..C`, `XII-A..C`).
  static const List<({String id, String nama, String tingkat})> standardClasses =
      <({String id, String nama, String tingkat})>[
    (id: 'kelas_x_a', nama: 'Kelas X-A', tingkat: 'X'),
    (id: 'kelas_x_b', nama: 'Kelas X-B', tingkat: 'X'),
    (id: 'kelas_x_c', nama: 'Kelas X-C', tingkat: 'X'),
    (id: 'kelas_xi_a', nama: 'Kelas XI-A', tingkat: 'XI'),
    (id: 'kelas_xi_b', nama: 'Kelas XI-B', tingkat: 'XI'),
    (id: 'kelas_xi_c', nama: 'Kelas XI-C', tingkat: 'XI'),
    (id: 'kelas_xii_a', nama: 'Kelas XII-A', tingkat: 'XII'),
    (id: 'kelas_xii_b', nama: 'Kelas XII-B', tingkat: 'XII'),
    (id: 'kelas_xii_c', nama: 'Kelas XII-C', tingkat: 'XII'),
  ];

  static const List<String> standardClassNames = <String>[
    'Kelas X-A',
    'Kelas X-B',
    'Kelas X-C',
    'Kelas XI-A',
    'Kelas XI-B',
    'Kelas XI-C',
    'Kelas XII-A',
    'Kelas XII-B',
    'Kelas XII-C',
  ];
}

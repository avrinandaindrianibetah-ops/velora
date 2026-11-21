import 'package:cloud_firestore/cloud_firestore.dart';

/// Model data dokumen pada koleksi Firestore `classes`.
class SchoolClass {
  final String id;
  final String nama;
  final String tingkat;
  final String waliKelasId;
  final String waliKelasNama;
  final Timestamp? createdAt;

  const SchoolClass({
    required this.id,
    required this.nama,
    required this.tingkat,
    this.waliKelasId = '',
    this.waliKelasNama = '',
    this.createdAt,
  });

  factory SchoolClass.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? const <String, dynamic>{};
    final String rawNama = (data['nama'] ?? '').toString().trim();
    final String rawTingkat = (data['tingkat'] ?? '').toString().trim();
    final String resolvedTingkat = rawTingkat.isNotEmpty
        ? rawTingkat.toUpperCase()
        : ClassService.extractTingkatFromName(rawNama);
    return SchoolClass(
      id: doc.id,
      nama: rawNama,
      tingkat: resolvedTingkat,
      waliKelasId: (data['waliKelasId'] ?? '').toString().trim(),
      waliKelasNama: (data['waliKelasNama'] ?? '').toString().trim(),
      createdAt: data['createdAt'] as Timestamp?,
    );
  }
}

/// Layanan terpusat untuk mengelola koleksi Firestore `classes`,
/// validasi keterkaitan data, serta sinkronisasi `kelasMengajar` guru.
class ClassService {
  ClassService._();

  static const List<String> tingkatOptions = <String>['X', 'XI', 'XII'];

  static String normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
  }

  static String extractTingkatFromName(String rawNama) {
    final String clean = normalizeClassName(rawNama).toUpperCase();
    if (clean.startsWith('XII')) return 'XII';
    if (clean.startsWith('XI')) return 'XI';
    if (clean.startsWith('X')) return 'X';
    return 'X';
  }

  static int tingkatSortOrder(String tingkat) {
    switch (tingkat.trim().toUpperCase()) {
      case 'X':
        return 1;
      case 'XI':
        return 2;
      case 'XII':
        return 3;
      default:
        return 99;
    }
  }

  static bool isValidRealClassName(String raw) {
    final String lower = raw.trim().toLowerCase();
    if (lower.isEmpty || lower == '-') return false;
    if (lower.contains('ipa') || lower.contains('ips')) return false;
    if (lower == 'kelas m' || lower == 'm') return false;
    return RegExp(
      r'^(kelas\s+)?(x|xi|xii)([\-\s][a-z0-9]+)+$',
      caseSensitive: false,
    ).hasMatch(raw.trim());
  }

  /// Memformat input tingkat (`X`/`XI`/`XII`) dan kode rombel (`A`, `B`, `1`, dll.)
  /// menjadi seragam `Kelas X-A`.
  static String formatClassName(String tingkat, String rawRombel) {
    final String cleanTingkat = tingkat.trim().toUpperCase();
    String rombel = rawRombel.trim();
    rombel = rombel.replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '');
    rombel = rombel.replaceFirst(
      RegExp('^$cleanTingkat[\\-\\s]*', caseSensitive: false),
      '',
    );
    rombel = rombel.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (rombel.isEmpty) return '';
    return 'Kelas $cleanTingkat-$rombel';
  }

  static String extractRombelCode(String fullClassName, String tingkat) {
    final String cleanTingkat = tingkat.trim().toUpperCase();
    String rombel = fullClassName.trim();
    rombel = rombel.replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '');
    rombel = rombel.replaceFirst(
      RegExp('^$cleanTingkat[\\-\\s]*', caseSensitive: false),
      '',
    );
    return rombel.trim().toUpperCase();
  }

  static int compareSchoolClasses(SchoolClass a, SchoolClass b) {
    final int tCmp =
        tingkatSortOrder(a.tingkat).compareTo(tingkatSortOrder(b.tingkat));
    if (tCmp != 0) return tCmp;
    return a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
  }

  static int compareClassNames(String a, String b) {
    final int tA = tingkatSortOrder(extractTingkatFromName(a));
    final int tB = tingkatSortOrder(extractTingkatFromName(b));
    if (tA != tB) return tA.compareTo(tB);
    return a.toLowerCase().compareTo(b.toLowerCase());
  }

  /// Stream real-time daftar kelas dari koleksi `classes`,
  /// diurutkan berdasarkan tingkat (`X` -> `XI` -> `XII`) lalu abjad nama kelas.
  static Stream<List<SchoolClass>> streamClasses() {
    return FirebaseFirestore.instance
        .collection('classes')
        .snapshots()
        .map((snapshot) {
      final List<SchoolClass> list = snapshot.docs
          .map(SchoolClass.fromDoc)
          .where((c) => c.nama.isNotEmpty)
          .toList();
      list.sort(compareSchoolClasses);
      return list;
    });
  }

  /// Membaca seluruh kelas sekali dari Firestore.
  static Future<List<SchoolClass>> fetchClassesOnce() async {
    final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
        .instance
        .collection('classes')
        .get()
        .timeout(const Duration(seconds: 6));
    final List<SchoolClass> list = snap.docs
        .map(SchoolClass.fromDoc)
        .where((c) => c.nama.isNotEmpty)
        .toList();
    list.sort(compareSchoolClasses);
    return list;
  }

  /// Inisialisasi satu kali tanpa data dummy:
  /// Jika dan hanya jika koleksi `classes` benar-benar masih kosong,
  /// daftarkan otomatis kelas asli yang saat ini sudah terpakai oleh pengguna aktif di `users`.
  static Future<void> bootstrapFromActiveUsersIfEmpty() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> existingClasses = await db
          .collection('classes')
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 5));
      if (existingClasses.docs.isNotEmpty) return;

      final QuerySnapshot<Map<String, dynamic>> usersSnap = await db
          .collection('users')
          .get()
          .timeout(const Duration(seconds: 6));

      final Map<String, String> discoveredClasses = <String, String>{};

      void registerIfValid(String raw) {
        final String clean = raw.trim();
        if (!isValidRealClassName(clean)) return;
        final String formatted = clean.toLowerCase().startsWith('kelas ')
            ? 'Kelas ${clean.substring(6).trim().toUpperCase()}'
            : 'Kelas ${clean.toUpperCase()}';
        final String normKey = normalizeClassName(formatted);
        discoveredClasses.putIfAbsent(normKey, () => formatted);
      }

      for (final doc in usersSnap.docs) {
        final Map<String, dynamic> data = doc.data();
        final String status =
            (data['status_akun'] ?? data['status'] ?? 'Aktif')
                .toString()
                .trim()
                .toLowerCase();
        if (status == 'nonaktif' || status == 'lulus') continue;

        final String singleKelas =
            (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                .toString();
        registerIfValid(singleKelas);

        final dynamic rawAmpu = data['kelas_ampu'] ?? data['kelasMengajar'];
        if (rawAmpu is Iterable) {
          for (final dynamic item in rawAmpu) {
            registerIfValid(item.toString());
          }
        }
      }

      if (discoveredClasses.isEmpty) return;

      final WriteBatch batch = db.batch();
      for (final MapEntry<String, String> entry in discoveredClasses.entries) {
        final String docId =
            'kelas_${entry.key.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
        final String tingkat = extractTingkatFromName(entry.value);
        batch.set(
          db.collection('classes').doc(docId),
          <String, dynamic>{
            'nama': entry.value,
            'tingkat': tingkat,
            'waliKelasId': '',
            'waliKelasNama': '',
            'createdAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    } catch (_) {
      // Abaikan jika offline atau izin terbatas
    }
  }

  /// Menghitung siswa aktif dan jadwal yang masih tertaut dengan nama kelas tertentu.
  static Future<({int activeStudentCount, int scheduleCount})>
      countLinkedReferences(String className) async {
    final String targetNorm = normalizeClassName(className);
    if (targetNorm.isEmpty) {
      return (activeStudentCount: 0, scheduleCount: 0);
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    int activeStudentCount = 0;
    int scheduleCount = 0;

    final QuerySnapshot<Map<String, dynamic>> studentsSnap = await db
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .get()
        .timeout(const Duration(seconds: 6));

    for (final doc in studentsSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String status = (data['status_akun'] ?? data['status'] ?? 'Aktif')
          .toString()
          .trim()
          .toLowerCase();
      if (status == 'nonaktif' || status == 'lulus') continue;
      final String sClass = normalizeClassName(
        (data['kelas'] ?? data['className'] ?? data['class'] ?? '').toString(),
      );
      if (sClass == targetNorm) {
        activeStudentCount++;
      }
    }

    final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
        .collection('schedules')
        .get()
        .timeout(const Duration(seconds: 6));

    for (final doc in schedSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass =
          normalizeClassName((data['kelas'] ?? '').toString());
      if (docClass == targetNorm) {
        scheduleCount++;
      }
    }

    return (
      activeStudentCount: activeStudentCount,
      scheduleCount: scheduleCount,
    );
  }

  /// Menyinkronkan daftar `kelas_ampu` & `kelasMengajar` pada dokumen guru di `users`
  /// berdasarkan jadwal aktif miliknya di koleksi `schedules`.
  static Future<void> syncTeacherClassesFromSchedules({
    required String teacherUid,
    required String teacherName,
  }) async {
    if (teacherUid.trim().isEmpty) return;
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
          .collection('schedules')
          .get()
          .timeout(const Duration(seconds: 6));

      final String cleanUid = teacherUid.trim();
      final String normTeacherName =
          teacherName.trim().toLowerCase().replaceAll(RegExp(r'\.+$'), '');
      final Map<String, String> uniqueClasses = <String, String>{};

      for (final doc in schedSnap.docs) {
        final Map<String, dynamic> data = doc.data();
        final String docGuruId =
            (data['guruId'] ?? data['guru_id'] ?? '').toString().trim();
        final String docGuruName =
            (data['guruName'] ?? data['nama_guru'] ?? data['guru'] ?? '')
                .toString()
                .trim()
                .toLowerCase()
                .replaceAll(RegExp(r'\.+$'), '');

        final bool matches = docGuruId == cleanUid ||
            (normTeacherName.isNotEmpty && docGuruName == normTeacherName);
        if (!matches) continue;

        final String rawKelas = (data['kelas'] ?? '').toString().trim();
        if (!isValidRealClassName(rawKelas)) continue;
        final String formatted = rawKelas.toLowerCase().startsWith('kelas ')
            ? rawKelas
            : 'Kelas $rawKelas';
        uniqueClasses[normalizeClassName(formatted)] = formatted;
      }

      final List<String> sortedClasses = uniqueClasses.values.toList()
        ..sort(compareClassNames);

      await db.collection('users').doc(cleanUid).set(<String, dynamic>{
        'kelas_ampu': sortedClasses,
        'kelasMengajar': sortedClasses,
      }, SetOptions(merge: true));
    } catch (_) {
      // Abaikan jika offline agar tidak menghambat proses utama
    }
  }
}

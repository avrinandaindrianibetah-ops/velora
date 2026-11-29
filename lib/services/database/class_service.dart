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

/// Hasil sinkronisasi referential integrity saat nama kelas diubah.
class ClassCascadeUpdateResult {
  final bool nameChanged;
  final int updatedSchedules;
  final int updatedStudents;
  final int updatedTeachers;

  const ClassCascadeUpdateResult({
    required this.nameChanged,
    required this.updatedSchedules,
    required this.updatedStudents,
    required this.updatedTeachers,
  });
}

/// Hasil guard penghapusan kelas yang aman dari orphan data.
class ClassSafeDeleteResult {
  final bool deleted;
  final int studentCount;
  final int scheduleCount;

  const ClassSafeDeleteResult({
    required this.deleted,
    required this.studentCount,
    required this.scheduleCount,
  });
}

/// Layanan terpusat untuk mengelola koleksi Firestore `classes`,
/// referential integrity (cascading update & safe delete guard),
/// validasi keterkaitan data, serta sinkronisasi `kelasMengajar` guru.
class ClassService {
  ClassService._();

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

  static String normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
  }

  static bool isStandardClassName(String raw) {
    final String norm = normalizeClassName(raw);
    return standardClasses.any((c) => normalizeClassName(c.nama) == norm);
  }

  static int _standardOrderIndex(String rawNama) {
    final String norm = normalizeClassName(rawNama);
    for (int i = 0; i < standardClasses.length; i++) {
      if (normalizeClassName(standardClasses[i].nama) == norm) {
        return i;
      }
    }
    return 999;
  }

  /// Memetakan nama kelas generik/lama ke 9 rombel simetris resmi:
  /// - `Kelas X`, `X`, `X-A` -> `Kelas X-A` (tetap pertahankan `X-B`, `X-C`)
  /// - `Kelas XI`, `XI`, `XI-A` -> `Kelas XI-A` (tetap pertahankan `XI-B`, `XI-C`)
  /// - `Kelas XII`, `XII`, `XII-A` -> `Kelas XII-A` (tetap pertahankan `XII-B`, `XII-C`)
  /// Mengembalikan `null` untuk rombel kustom lain (mis. `Kelas X-1`) agar tidak tertimpa.
  static String? normalizeToStandardClassName(String raw) {
    final String clean = normalizeClassName(raw).toUpperCase();
    if (clean.isEmpty || clean == '-') return null;

    if (clean == 'XII-A' || clean == 'XII A' || clean == 'XII') {
      return 'Kelas XII-A';
    }
    if (clean == 'XII-B' || clean == 'XII B') return 'Kelas XII-B';
    if (clean == 'XII-C' || clean == 'XII C') return 'Kelas XII-C';

    if (clean == 'XI-A' || clean == 'XI A' || clean == 'XI') {
      return 'Kelas XI-A';
    }
    if (clean == 'XI-B' || clean == 'XI B') return 'Kelas XI-B';
    if (clean == 'XI-C' || clean == 'XI C') return 'Kelas XI-C';

    if (clean == 'X-A' || clean == 'X A' || clean == 'X') {
      return 'Kelas X-A';
    }
    if (clean == 'X-B' || clean == 'X B') return 'Kelas X-B';
    if (clean == 'X-C' || clean == 'X C') return 'Kelas X-C';

    return null;
  }

  /// Membersihkan input kode rombel tanpa prefiks `Kelas` maupun tingkat (`X`/`XI`/`XII`).
  static String normalizeRombelInput(String tingkat, String rawRombel) {
    final String cleanTingkat = tingkat.trim().toUpperCase();
    String rombel = rawRombel.trim();
    rombel = rombel.replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '');
    rombel = rombel.replaceFirst(
      RegExp('^$cleanTingkat[\\-\\s]*', caseSensitive: false),
      '',
    );
    rombel = rombel.replaceAll(RegExp(r'^[\-\s]+|[\-\s]+$'), '');
    rombel = rombel.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    return rombel;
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
      r'^(kelas\s+)?(x|xi|xii)([\-\s][a-z0-9]+)*$',
      caseSensitive: false,
    ).hasMatch(raw.trim());
  }

  /// Memformat input tingkat (`X`/`XI`/`XII`) dan kode rombel wajib
  /// menjadi format nama kelas seragam (`Kelas X-A`, `Kelas XI-B`, `Kelas XII-C`, dst.).
  /// Mengembalikan string kosong bila kode rombel belum diisi.
  static String formatClassName(String tingkat, String rawRombel) {
    final String cleanTingkat = tingkat.trim().toUpperCase();
    final String rombel = normalizeRombelInput(cleanTingkat, rawRombel);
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
    final int stdA = _standardOrderIndex(a.nama);
    final int stdB = _standardOrderIndex(b.nama);
    if (stdA != stdB) return stdA.compareTo(stdB);
    final int tCmp =
        tingkatSortOrder(a.tingkat).compareTo(tingkatSortOrder(b.tingkat));
    if (tCmp != 0) return tCmp;
    return a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
  }

  static int compareClassNames(String a, String b) {
    final int stdA = _standardOrderIndex(a);
    final int stdB = _standardOrderIndex(b);
    if (stdA != stdB) return stdA.compareTo(stdB);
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

  /// Inisialisasi satu kali: jika koleksi `classes` benar-benar masih kosong,
  /// isi tepat 9 rombel simetris resmi (`Kelas X-A`..`C`, `Kelas XI-A`..`C`, `Kelas XII-A`..`C`)
  /// menggunakan ID deterministik.
  static Future<void> bootstrapFromActiveUsersIfEmpty() async {
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final QuerySnapshot<Map<String, dynamic>> existingClasses = await db
          .collection('classes')
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 5));
      if (existingClasses.docs.isNotEmpty) return;

      final WriteBatch batch = db.batch();
      for (final cls in standardClasses) {
        batch.set(
          db.collection('classes').doc(cls.id),
          <String, dynamic>{
            'nama': cls.nama,
            'tingkat': cls.tingkat,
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

  /// Memeriksa apakah nama kelas sudah terdaftar di koleksi `classes` (case-insensitive).
  static Future<bool> isClassNameDuplicate(
    String candidateName, {
    String? excludeDocId,
  }) async {
    final String normCandidate = normalizeClassName(candidateName);
    if (normCandidate.isEmpty) return false;

    final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
        .instance
        .collection('classes')
        .get()
        .timeout(const Duration(seconds: 6));

    for (final doc in snap.docs) {
      if (excludeDocId != null && doc.id == excludeDocId) continue;
      final String existingName = (doc.data()['nama'] ?? '').toString().trim();
      if (normalizeClassName(existingName) == normCandidate) {
        return true;
      }
    }
    return false;
  }

  /// Menyesuaikan nama ruangan default jika masih merujuk pada `oldClassName`
  /// (mis. `Ruang X-A` -> `Ruang X-1`, `Ruang R1 (XI-A)` -> `Ruang R1 (XI-1)`).
  static String _replaceClassTokenInRoom({
    required String rawRoom,
    required String oldClassName,
    required String newClassName,
  }) {
    final String trimmedRoom = rawRoom.trim();
    if (trimmedRoom.isEmpty) return trimmedRoom;

    final String oldShort = oldClassName
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim();
    final String newShort = newClassName
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim();
    if (oldShort.isEmpty || newShort.isEmpty) return trimmedRoom;

    final String lowerRoom = trimmedRoom.toLowerCase();
    if (lowerRoom == oldClassName.trim().toLowerCase() ||
        lowerRoom == oldShort.toLowerCase() ||
        lowerRoom == 'ruang ${oldShort.toLowerCase()}') {
      return 'Ruang $newShort';
    }

    final RegExp parenPattern = RegExp(
      '\\(\\s*${RegExp.escape(oldShort)}\\s*\\)',
      caseSensitive: false,
    );
    if (parenPattern.hasMatch(trimmedRoom)) {
      return trimmedRoom.replaceAll(parenPattern, '($newShort)');
    }

    final RegExp fullClassPattern = RegExp(
      RegExp.escape(oldClassName.trim()),
      caseSensitive: false,
    );
    if (fullClassPattern.hasMatch(trimmedRoom)) {
      return trimmedRoom.replaceAll(fullClassPattern, newClassName.trim());
    }

    return trimmedRoom;
  }

  /// Memperbarui data kelas sekaligus menjaga **Referential Integrity** via `WriteBatch`
  /// (dipecah per maks 400 operasi):
  /// - Memperbarui dokumen di koleksi `classes`.
  /// - Jika nama kelas berubah, menyinkronkan seluruh dokumen `schedules` (termasuk nama ruang default),
  ///   seluruh dokumen `users` role `siswa` (`kelas`), serta daftar `kelasMengajar`/`kelas_ampu` guru.
  /// - Mencatat entri perubahan ke `audit_logs`.
  static Future<ClassCascadeUpdateResult> updateClassWithCascade({
    required String docId,
    required String oldName,
    required String newName,
    required String newTingkat,
    required String waliKelasId,
    required String waliKelasNama,
    String actorName = 'Admin',
  }) async {
    final String cleanOldName = oldName.trim();
    final String cleanNewName = newName.trim();
    final String cleanTingkat = newTingkat.trim().toUpperCase();

    final bool duplicate = await isClassNameDuplicate(
      cleanNewName,
      excludeDocId: docId,
    );
    if (duplicate) {
      throw StateError('$cleanNewName sudah terdaftar di sistem.');
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final bool nameChanged =
        cleanOldName.toLowerCase() != cleanNewName.toLowerCase();
    final String oldNorm = normalizeClassName(cleanOldName);

    WriteBatch batch = db.batch();
    int batchOps = 0;

    Future<void> flushBatch() async {
      if (batchOps == 0) return;
      await batch.commit();
      batch = db.batch();
      batchOps = 0;
    }

    // 1. Perbarui dokumen master di koleksi `classes`
    batch.set(
      db.collection('classes').doc(docId),
      <String, dynamic>{
        'nama': cleanNewName,
        'tingkat': cleanTingkat,
        'waliKelasId': waliKelasId.trim(),
        'waliKelasNama': waliKelasNama.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batchOps++;

    int updatedSchedules = 0;
    int updatedStudents = 0;
    int updatedTeachers = 0;

    if (nameChanged && oldNorm.isNotEmpty) {
      // 2. Sinkronkan seluruh dokumen jadwal di `schedules` (dan `jadwal` jika ada)
      for (final String schedCollection in const <String>[
        'schedules',
        'jadwal',
      ]) {
        try {
          final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
              .collection(schedCollection)
              .get()
              .timeout(const Duration(seconds: 10));

          for (final doc in schedSnap.docs) {
            final Map<String, dynamic> data = doc.data();
            final String docClass = (data['kelas'] ?? '').toString().trim();
            if (normalizeClassName(docClass) != oldNorm) continue;

            final Map<String, dynamic> schedUpdates = <String, dynamic>{
              'kelas': cleanNewName,
              'tingkat': cleanTingkat,
              'updated_at': FieldValue.serverTimestamp(),
            };

            final String rawRuangan =
                (data['ruangan'] ?? data['ruang'] ?? '').toString().trim();
            if (rawRuangan.isNotEmpty) {
              final String nextRoom = _replaceClassTokenInRoom(
                rawRoom: rawRuangan,
                oldClassName: cleanOldName,
                newClassName: cleanNewName,
              );
              if (nextRoom != rawRuangan) {
                schedUpdates['ruangan'] = nextRoom;
                schedUpdates['ruang'] = nextRoom;
              }
            }

            batch.set(doc.reference, schedUpdates, SetOptions(merge: true));
            updatedSchedules++;
            batchOps++;
            if (batchOps >= 400) await flushBatch();
          }
        } catch (_) {
          // Abaikan koleksi opsional `jadwal` bila tidak ada/dibatasi rules
          if (schedCollection == 'schedules') rethrow;
        }
      }

      // 3. Sinkronkan seluruh akun siswa (`kelas`) & daftar kelas mengajar guru
      final QuerySnapshot<Map<String, dynamic>> usersSnap = await db
          .collection('users')
          .get()
          .timeout(const Duration(seconds: 10));

      for (final doc in usersSnap.docs) {
        final Map<String, dynamic> data = doc.data();
        final String role =
            (data['role'] ?? '').toString().trim().toLowerCase();

        if (role == 'siswa') {
          final String studentClass =
              (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
                  .toString()
                  .trim();
          if (normalizeClassName(studentClass) != oldNorm) continue;

          final Map<String, dynamic> studentUpdates = <String, dynamic>{
            'kelas': cleanNewName,
            if (data.containsKey('className')) 'className': cleanNewName,
            if (data.containsKey('class')) 'class': cleanNewName,
            'updated_at': FieldValue.serverTimestamp(),
          };
          batch.set(doc.reference, studentUpdates, SetOptions(merge: true));
          updatedStudents++;
          batchOps++;
          if (batchOps >= 400) await flushBatch();
        } else if (role == 'guru') {
          final dynamic rawKelasMengajar =
              data['kelasMengajar'] ?? data['kelas_ampu'];
          if (rawKelasMengajar is Iterable) {
            bool changedTeacher = false;
            final List<String> nextList = <String>[];
            final Set<String> seenNorm = <String>{};
            for (final dynamic item in rawKelasMengajar) {
              final String itemStr = item.toString().trim();
              if (itemStr.isEmpty) continue;
              final String mapped =
                  normalizeClassName(itemStr) == oldNorm
                      ? cleanNewName
                      : itemStr;
              if (mapped != itemStr) changedTeacher = true;
              if (seenNorm.add(normalizeClassName(mapped))) {
                nextList.add(mapped);
              }
            }
            if (changedTeacher) {
              nextList.sort(compareClassNames);
              batch.set(
                doc.reference,
                <String, dynamic>{
                  'kelas_ampu': nextList,
                  'kelasMengajar': nextList,
                  'updated_at': FieldValue.serverTimestamp(),
                },
                SetOptions(merge: true),
              );
              updatedTeachers++;
              batchOps++;
              if (batchOps >= 400) await flushBatch();
            }
          }
        }
      }
    }

    await flushBatch();

    // 4. Catat audit log perubahan kelas
    try {
      await db.collection('audit_logs').add(<String, dynamic>{
        'action': nameChanged
            ? 'Mengubah nama kelas $cleanOldName menjadi $cleanNewName beserta sinkronisasi jadwal dan siswa'
            : 'Memperbarui data kelas $cleanNewName',
        'actor_name': actorName,
        'actor_role': 'Administrator',
        'kelas': cleanNewName,
        'category': 'Kelola Data',
        'badge': 'Kelas',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    return ClassCascadeUpdateResult(
      nameChanged: nameChanged,
      updatedSchedules: updatedSchedules,
      updatedStudents: updatedStudents,
      updatedTeachers: updatedTeachers,
    );
  }

  /// Menghitung seluruh dokumen siswa (`role == 'siswa'`) dan dokumen jadwal
  /// yang masih merujuk pada `className` (Safe Delete Guard).
  static Future<({int activeStudentCount, int scheduleCount})>
      countLinkedReferences(String className) async {
    final String targetNorm = normalizeClassName(className);
    if (targetNorm.isEmpty) {
      return (activeStudentCount: 0, scheduleCount: 0);
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    int linkedStudentCount = 0;
    int scheduleCount = 0;

    final QuerySnapshot<Map<String, dynamic>> studentsSnap = await db
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .get()
        .timeout(const Duration(seconds: 6));

    for (final doc in studentsSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String sClass = normalizeClassName(
        (data['kelas'] ?? data['className'] ?? data['class'] ?? '').toString(),
      );
      if (sClass == targetNorm) {
        linkedStudentCount++;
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
      activeStudentCount: linkedStudentCount,
      scheduleCount: scheduleCount,
    );
  }

  /// Safe Delete Guard: menolak penghapusan jika masih ada siswa atau jadwal
  /// yang merujuk pada kelas tersebut, dan hanya menghapus dokumen bila 100% aman.
  static Future<ClassSafeDeleteResult> deleteClassSafely({
    required SchoolClass schoolClass,
    String actorName = 'Admin',
  }) async {
    final ({int activeStudentCount, int scheduleCount}) linked =
        await countLinkedReferences(schoolClass.nama);
    if (linked.activeStudentCount > 0 || linked.scheduleCount > 0) {
      return ClassSafeDeleteResult(
        deleted: false,
        studentCount: linked.activeStudentCount,
        scheduleCount: linked.scheduleCount,
      );
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    await db.collection('classes').doc(schoolClass.id).delete();

    try {
      await db.collection('audit_logs').add(<String, dynamic>{
        'action': 'Menghapus kelas ${schoolClass.nama}',
        'actor_name': actorName,
        'actor_role': 'Administrator',
        'kelas': schoolClass.nama,
        'category': 'Hapus',
        'badge': 'Hapus',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    return const ClassSafeDeleteResult(
      deleted: true,
      studentCount: 0,
      scheduleCount: 0,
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
            (data['guruId'] ?? data['guru_id'] ?? data['guru_uid'] ?? '')
                .toString()
                .trim();
        final String docGuruName = (data['guruName'] ??
                data['nama_guru'] ??
                data['guru'] ??
                data['guru_nama'] ??
                '')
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

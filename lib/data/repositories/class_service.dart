import 'package:cloud_firestore/cloud_firestore.dart';
import '../master/master_classes.dart';
import '../models/school_class.dart';

export '../models/school_class.dart';

/// Layanan terpusat untuk mengelola koleksi Firestore `classes`,
/// referential integrity (cascading update & safe delete guard),
/// aturan unik Wali Kelas (`1 Kelas = 1 Wali Kelas`), serta pembacaan
/// daftar kelas mengajar guru secara dinamis dari `schedules` (Single Source of Truth).
class ClassService {
  ClassService._();

  static const List<String> tingkatOptions = MasterClasses.tingkatOptions;

  /// Daftar tepat 7 kelas resmi VELORA (`X`, `XI-A..C`, `XII-A..C`).
  static const List<({String id, String nama, String tingkat})> standardClasses =
      MasterClasses.standardClasses;

  static const List<String> standardClassNames =
      MasterClasses.standardClassNames;

  static String normalizeClassName(String raw) {
    return raw
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
  }

  /// Mengembalikan `true` bila nama kelas adalah rombel lama Tingkat X yang
  /// sudah disatukan (`Kelas X-A`, `Kelas X-B`, `Kelas X-C`, atau varian `X-A`/`X A`, dst.).
  static bool isLegacySplitClassX(String raw) {
    final String clean = normalizeClassName(raw).toUpperCase();
    return clean == 'X-A' ||
        clean == 'X A' ||
        clean == 'X-B' ||
        clean == 'X B' ||
        clean == 'X-C' ||
        clean == 'X C';
  }

  static bool isStandardClassName(String raw) {
    final String norm = normalizeClassName(raw);
    return standardClasses.any((c) => normalizeClassName(c.nama) == norm);
  }

  /// Menstandarkan nilai field `wali_kelas` pada dokumen guru (`users`):
  /// mengembalikan `""` jika kosong / `Bukan Wali Kelas`, atau nama kelas resmi (`"Kelas X"`, `"Kelas XI-A"`, dst.).
  static String normalizeWaliKelasValue(dynamic raw) {
    final String clean = (raw ?? '').toString().trim();
    final String lower = clean.toLowerCase();
    if (clean.isEmpty ||
        clean == '-' ||
        lower == 'null' ||
        lower == 'bukan wali kelas' ||
        lower == 'tidak ada') {
      return '';
    }
    final String? std = normalizeToStandardClassName(clean);
    if (std != null) return std;
    return lower.startsWith('kelas ') ? clean : 'Kelas $clean';
  }

  /// Menurunkan ringkasan beban mengajar guru (`sessionCount`, daftar `classes` unik,
  /// dan daftar `subjects` unik) langsung dari koleksi `schedules` (Single Source of Truth).
  static ({int sessionCount, List<String> classes, List<String> subjects})
      extractTeacherTeachingSummaryFromDocs({
    required Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String teacherUid,
    String teacherName = '',
  }) {
    final String cleanUid = teacherUid.trim();
    final String normTeacherName = teacherName
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\.+$'), '')
        .toLowerCase();

    int sessionCount = 0;
    final Map<String, String> uniqueClasses = <String, String>{};
    final Map<String, String> uniqueSubjects = <String, String>{};

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in scheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docGuruId =
          (data['guru_uid'] ?? data['guruId'] ?? data['guru_id'] ?? '')
              .toString()
              .trim();
      final String docGuruName = (data['guru_nama'] ??
              data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              '')
          .toString()
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(RegExp(r'\.+$'), '')
          .toLowerCase();

      final bool matchesByUid = cleanUid.isNotEmpty && docGuruId == cleanUid;
      final bool matchesByLegacyName = docGuruId.isEmpty &&
          normTeacherName.isNotEmpty &&
          docGuruName.isNotEmpty &&
          docGuruName == normTeacherName;
      if (!matchesByUid && !matchesByLegacyName) continue;

      sessionCount++;

      final String rawKelas = (data['kelas'] ?? '').toString().trim();
      if (isValidRealClassName(rawKelas)) {
        final String formatted = normalizeToStandardClassName(rawKelas) ??
            (rawKelas.toLowerCase().startsWith('kelas ')
                ? rawKelas
                : 'Kelas $rawKelas');
        uniqueClasses[normalizeClassName(formatted)] = formatted;
      }

      final String rawMapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              data['nama_mapel'] ??
              '')
          .toString()
          .trim();
      if (rawMapel.isNotEmpty && rawMapel != '-') {
        uniqueSubjects.putIfAbsent(rawMapel.toLowerCase(), () => rawMapel);
      }
    }

    final List<String> sortedClasses = uniqueClasses.values.toList()
      ..sort(compareClassNames);
    final List<String> sortedSubjects = uniqueSubjects.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return (
      sessionCount: sessionCount,
      classes: sortedClasses,
      subjects: sortedSubjects,
    );
  }

  /// Membaca ringkasan sesi & kelas unik yang diampu seorang guru langsung dari `schedules`.
  static Future<({int sessionCount, List<String> classes, List<String> subjects})>
      getTeacherTeachingSummaryFromSchedules({
    required String teacherUid,
    String teacherName = '',
  }) async {
    if (teacherUid.trim().isEmpty && teacherName.trim().isEmpty) {
      return (
        sessionCount: 0,
        classes: const <String>[],
        subjects: const <String>[],
      );
    }
    final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
        .instance
        .collection('schedules')
        .get()
        .timeout(const Duration(seconds: 6));
    return extractTeacherTeachingSummaryFromDocs(
      scheduleDocs: snap.docs,
      teacherUid: teacherUid,
      teacherName: teacherName,
    );
  }

  /// Menetapkan `wali_kelas` pada dokumen guru (`users`) sekaligus menjaga aturan unik
  /// **1 Kelas = 1 Wali Kelas** dalam satu `WriteBatch` bersih:
  /// - Mengosongkan `wali_kelas` milik guru lain yang sebelumnya memegang kelas yang sama.
  /// - Menyimpan `wali_kelas` (`""` jika `Bukan Wali Kelas`, atau `"Kelas X-A"`) pada guru target.
  /// - Menjaga keselarasan `waliKelasId` / `waliKelasNama` pada koleksi `classes`.
  static Future<({String normalizedWaliKelas, String? previousWaliUid, String? previousWaliName})>
      assignTeacherWaliKelas({
    required String targetUid,
    required String targetTeacherName,
    required String rawWaliKelas,
    bool updateTargetUserDoc = true,
  }) async {
    final String cleanTargetUid = targetUid.trim();
    if (cleanTargetUid.isEmpty) {
      return (
        normalizedWaliKelas: '',
        previousWaliUid: null,
        previousWaliName: null,
      );
    }

    final String cleanWaliKelas = normalizeWaliKelasValue(rawWaliKelas);
    final String normNewClass = normalizeClassName(cleanWaliKelas);
    final String cleanTeacherName = targetTeacherName.trim();
    final FirebaseFirestore db = FirebaseFirestore.instance;

    final List<QuerySnapshot<Map<String, dynamic>>> snaps =
        await Future.wait<QuerySnapshot<Map<String, dynamic>>>(<Future<
            QuerySnapshot<Map<String, dynamic>>>>[
      db
          .collection('users')
          .where('role', isEqualTo: 'guru')
          .get()
          .timeout(const Duration(seconds: 6)),
      db.collection('classes').get().timeout(const Duration(seconds: 6)),
    ]);

    final QuerySnapshot<Map<String, dynamic>> guruSnap = snaps[0];
    final QuerySnapshot<Map<String, dynamic>> classSnap = snaps[1];

    String? previousWaliUid;
    String? previousWaliName;

    final WriteBatch batch = db.batch();
    int ops = 0;

    // 1. Jika memilih kelas perwalian, kosongkan `wali_kelas` milik guru lain yang memegang kelas sama
    if (normNewClass.isNotEmpty) {
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in guruSnap.docs) {
        if (doc.id == cleanTargetUid) continue;
        final Map<String, dynamic> data = doc.data();
        final String existingWali =
            normalizeWaliKelasValue(data['wali_kelas'] ?? data['waliKelas']);
        if (normalizeClassName(existingWali) == normNewClass) {
          previousWaliUid ??= doc.id;
          previousWaliName ??=
              (data['nama_lengkap'] ?? data['nama'] ?? 'Guru Lain')
                  .toString()
                  .trim();
          batch.set(
            doc.reference,
            <String, dynamic>{
              'wali_kelas': '',
              if (data.containsKey('waliKelas'))
                'waliKelas': FieldValue.delete(),
              'updated_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          ops++;
        }
      }
    }

    // 2. Simpan field standar `wali_kelas` pada guru target
    if (updateTargetUserDoc) {
      batch.set(
        db.collection('users').doc(cleanTargetUid),
        <String, dynamic>{
          'wali_kelas': cleanWaliKelas,
          'waliKelas': FieldValue.delete(),
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      ops++;
    }

    // 3. Sinkronkan referensi `waliKelasId` / `waliKelasNama` pada koleksi `classes`
    for (final QueryDocumentSnapshot<Map<String, dynamic>> cDoc
        in classSnap.docs) {
      final Map<String, dynamic> cData = cDoc.data();
      final String cNorm = normalizeClassName((cData['nama'] ?? '').toString());
      final String cWaliId = (cData['waliKelasId'] ?? '').toString().trim();
      final String cWaliNama = (cData['waliKelasNama'] ?? '').toString().trim();

      if (normNewClass.isNotEmpty && cNorm == normNewClass) {
        if (cWaliId.isNotEmpty && cWaliId != cleanTargetUid) {
          previousWaliUid ??= cWaliId;
          previousWaliName ??= cWaliNama.isNotEmpty ? cWaliNama : 'Guru Lain';
        }
        batch.set(
          cDoc.reference,
          <String, dynamic>{
            'waliKelasId': cleanTargetUid,
            'waliKelasNama': cleanTeacherName,
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        ops++;
      } else if (cWaliId == cleanTargetUid) {
        batch.set(
          cDoc.reference,
          <String, dynamic>{
            'waliKelasId': '',
            'waliKelasNama': '',
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        ops++;
      }
    }

    if (ops > 0) {
      await batch.commit();
    }

    return (
      normalizedWaliKelas: cleanWaliKelas,
      previousWaliUid: previousWaliUid,
      previousWaliName: previousWaliName,
    );
  }

  /// Melepaskan jabatan wali kelas dari guru (dipakai saat hapus akun guru / ubah peran).
  static Future<void> clearTeacherWaliKelas(
    String teacherUid, {
    bool updateTargetUserDoc = true,
  }) async {
    await assignTeacherWaliKelas(
      targetUid: teacherUid,
      targetTeacherName: '',
      rawWaliKelas: '',
      updateTargetUserDoc: updateTargetUserDoc,
    );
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

  /// Memetakan nama kelas generik/lama ke 7 kelas resmi SMA Negeri 2 Tondano:
  /// - `Kelas X`, `X`, `X-A`, `X-B`, `X-C` -> `Kelas X` (1 Rombel Tingkat X)
  /// - `Kelas XI`, `XI`, `XI-A` -> `Kelas XI-A` (tetap pertahankan `XI-B`, `XI-C`)
  /// - `Kelas XII`, `XII`, `XII-A` -> `Kelas XII-A` (tetap pertahankan `XII-B`, `XII-C`)
  /// Mengembalikan `null` untuk rombel kustom lain (mis. `Kelas XI-D`) agar tidak tertimpa.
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

    if (clean == 'X' ||
        clean == 'X-' ||
        clean == 'X-A' ||
        clean == 'X A' ||
        clean == 'X-B' ||
        clean == 'X B' ||
        clean == 'X-C' ||
        clean == 'X C') {
      return 'Kelas X';
    }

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

  /// Memformat input tingkat (`X`/`XI`/`XII`) dan kode rombel menjadi
  /// format nama kelas seragam (`Kelas X`, `Kelas XI-B`, `Kelas XII-C`, dst.).
  /// Khusus Tingkat `X`, kode rombel kosong menghasilkan **`Kelas X`** (1 rombel).
  static String formatClassName(String tingkat, String rawRombel) {
    final String cleanTingkat = tingkat.trim().toUpperCase();
    final String rombel = normalizeRombelInput(cleanTingkat, rawRombel);
    if (rombel.isEmpty) {
      return cleanTingkat == 'X' ? 'Kelas X' : '';
    }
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

  /// Menyatukan dokumen kelas lama Tingkat X (`Kelas X-A`, `Kelas X-B`, `Kelas X-C`)
  /// secara bersih ke 1 entri `Kelas X` (1 Rombel) tanpa menghilangkan data wali kelas
  /// yang sudah ada, agar seluruh dropdown & picker selalu konsisten dengan 7 kelas resmi.
  static List<SchoolClass> _consolidateLegacyClassXList(
    Iterable<SchoolClass> rawList,
  ) {
    final List<SchoolClass> result = <SchoolClass>[];
    SchoolClass? unifiedClassX;
    String classXWaliId = '';
    String classXWaliNama = '';
    Timestamp? classXCreatedAt;

    for (final SchoolClass item in rawList) {
      final String cleanName = item.nama.trim();
      if (cleanName.isEmpty) continue;

      final String norm = normalizeClassName(cleanName);
      final bool isClassXFamily = norm == 'x' || isLegacySplitClassX(cleanName);
      if (isClassXFamily) {
        if (norm == 'x') {
          unifiedClassX = item;
          if (item.waliKelasId.isNotEmpty) {
            classXWaliId = item.waliKelasId;
            classXWaliNama = item.waliKelasNama;
          }
          classXCreatedAt ??= item.createdAt;
        } else {
          if (classXWaliId.isEmpty && item.waliKelasId.isNotEmpty) {
            classXWaliId = item.waliKelasId;
            classXWaliNama = item.waliKelasNama;
          }
          classXCreatedAt ??= item.createdAt;
          unifiedClassX ??= SchoolClass(
            id: 'kelas_x',
            nama: 'Kelas X',
            tingkat: 'X',
            waliKelasId: classXWaliId,
            waliKelasNama: classXWaliNama,
            createdAt: classXCreatedAt,
          );
        }
        continue;
      }

      result.add(item);
    }

    if (unifiedClassX != null) {
      result.add(
        SchoolClass(
          id: unifiedClassX.id.isNotEmpty ? unifiedClassX.id : 'kelas_x',
          nama: 'Kelas X',
          tingkat: 'X',
          waliKelasId: classXWaliId,
          waliKelasNama: classXWaliNama,
          createdAt: classXCreatedAt ?? unifiedClassX.createdAt,
        ),
      );
    }

    result.sort(compareSchoolClasses);
    return result;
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
      return _consolidateLegacyClassXList(list);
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
    return _consolidateLegacyClassXList(list);
  }

  /// Inisialisasi satu kali: jika koleksi `classes` benar-benar masih kosong,
  /// isi tepat 7 kelas resmi (`Kelas X`, `Kelas XI-A..C`, `Kelas XII-A..C`)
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
  /// - Memperbarui dokumen di koleksi `classes` & menyinkronkan `wali_kelas` pada dokumen guru (`users`)
  ///   sesuai aturan unik 1 Kelas = 1 Wali Kelas.
  /// - Jika nama kelas berubah, menyinkronkan seluruh dokumen `schedules` (termasuk nama ruang default),
  ///   seluruh dokumen `users` role `siswa` (`kelas`), serta `wali_kelas` guru terkait.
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
    final String cleanWaliId = waliKelasId.trim();
    final String cleanWaliNama = waliKelasNama.trim();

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
    final String newNorm = normalizeClassName(cleanNewName);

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
        'waliKelasId': cleanWaliId,
        'waliKelasNama': cleanWaliNama,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    batchOps++;

    // Pastikan guru yang ditetapkan tidak masih tercatat sebagai wali di dokumen `classes` lain
    if (cleanWaliId.isNotEmpty) {
      final QuerySnapshot<Map<String, dynamic>> otherClassesSnap = await db
          .collection('classes')
          .get()
          .timeout(const Duration(seconds: 6));
      for (final otherDoc in otherClassesSnap.docs) {
        if (otherDoc.id == docId) continue;
        final String otherWaliId =
            (otherDoc.data()['waliKelasId'] ?? '').toString().trim();
        if (otherWaliId == cleanWaliId) {
          batch.set(
            otherDoc.reference,
            <String, dynamic>{
              'waliKelasId': '',
              'waliKelasNama': '',
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          batchOps++;
          if (batchOps >= 400) await flushBatch();
        }
      }
    }

    int updatedSchedules = 0;
    int updatedStudents = 0;
    int updatedTeachers = 0;

    if (nameChanged && oldNorm.isNotEmpty) {
      // 2. Sinkronkan seluruh dokumen jadwal di `schedules`
      for (final String schedCollection in const <String>['schedules']) {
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
    }

    // 3. Sinkronkan seluruh akun siswa (`kelas`, bila nama berubah) & `wali_kelas` guru
    final QuerySnapshot<Map<String, dynamic>> usersSnap = await db
        .collection('users')
        .get()
        .timeout(const Duration(seconds: 10));

    for (final doc in usersSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String role = (data['role'] ?? '').toString().trim().toLowerCase();

      if (role == 'siswa' && nameChanged && oldNorm.isNotEmpty) {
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
        final String currentWali =
            normalizeWaliKelasValue(data['wali_kelas'] ?? data['waliKelas']);
        final String currentWaliNorm = normalizeClassName(currentWali);
        final bool isAssignedTarget =
            cleanWaliId.isNotEmpty && doc.id == cleanWaliId;
        final bool heldThisClass = currentWaliNorm.isNotEmpty &&
            (currentWaliNorm == oldNorm || currentWaliNorm == newNorm);

        if (isAssignedTarget) {
          if (currentWali != cleanNewName) {
            batch.set(
              doc.reference,
              <String, dynamic>{
                'wali_kelas': cleanNewName,
                if (data.containsKey('waliKelas'))
                  'waliKelas': FieldValue.delete(),
                'updated_at': FieldValue.serverTimestamp(),
              },
              SetOptions(merge: true),
            );
            updatedTeachers++;
            batchOps++;
            if (batchOps >= 400) await flushBatch();
          }
        } else if (heldThisClass) {
          batch.set(
            doc.reference,
            <String, dynamic>{
              'wali_kelas': '',
              if (data.containsKey('waliKelas'))
                'waliKelas': FieldValue.delete(),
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
    // Bersihkan referensi wali_kelas pada dokumen guru agar tidak yatim
    final String waliId = schoolClass.waliKelasId.trim();
    if (waliId.isNotEmpty) {
      try {
        await db.collection('users').doc(waliId).set(<String, dynamic>{
          'wali_kelas': '',
          'waliKelas': '',
        }, SetOptions(merge: true));
      } catch (_) {}
    }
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
}

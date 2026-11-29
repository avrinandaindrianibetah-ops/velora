import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../master/master_schedules.dart';
import '../models/teacher_code_summary.dart';
import 'class_service.dart';
import 'subject_service.dart';

export '../models/teacher_code_summary.dart';

/// Layanan migrasi otomatis berversi (v4) dan penautan guru berbasis `kode_guru`
/// untuk 9 Rombel Simetris (`X-A..C`, `XI-A..C`, `XII-A..C` = 165 sesi resmi Semester Ganjil 2026/2027).
class ScheduleImportService {
  ScheduleImportService._();

  static const String semesterLabel = MasterSchedules.semesterLabel;

  /// Daftar konstanta 20 kode guru resmi dari jadwal Semester Ganjil 2026/2027.
  static const List<String> officialTeacherCodes =
      MasterSchedules.officialTeacherCodes;

  static const String _migrationCollection = 'system_metadata';
  static const String _fallbackMigrationCollection = 'settings';
  static const String _migrationDocId = 'migrations';
  static const String _migrationFlagKey = 'semester_ganjil_2026_rombel9_v4';

  static bool _v4VerifiedThisSession = false;
  static Future<void>? _inFlightMigration;

  /// Migrasi otomatis berversi v4 (9 Rombel Simetris, idempoten 1x):
  /// - Cek `system_metadata/migrations` (`semester_ganjil_2026_rombel9_v4 == true`); jika sudah `true`, langsung return.
  /// - Hanya dieksekusi penuh saat role `admin`/`operator` aktif agar user non-admin tidak mengalami error Firestore Rules.
  /// - Sinkronkan 20 mapel master, reset & tulis 9 kelas deterministik (`kelas_x_a..c`, `kelas_xi_a..c`, `kelas_xii_a..c`),
  ///   reset & tulis 165 sesi resmi dengan Deterministic Document ID (`ganjil2627_<kelasSlug>_<hari>_<jamMulai>_<mapelSlug>`),
  ///   simpan pengampu murni (tanpa placeholder "Guru (KODE)"), normalisasi kelas akun siswa,
  ///   kunci flag v4, dan catat 1 log ke `audit_logs`.
  static Future<void> runOfficialScheduleMigrationV4() {
    if (_v4VerifiedThisSession) return Future<void>.value();
    if (_inFlightMigration != null) return _inFlightMigration!;

    final Future<void> task = _executeOfficialScheduleMigrationV4();
    _inFlightMigration = task;
    return task.whenComplete(() {
      _inFlightMigration = null;
    });
  }

  /// Alias kompatibel ke migrasi versi terbaru (`runOfficialScheduleMigrationV4`).
  static Future<void> runOfficialScheduleMigrationV3() =>
      runOfficialScheduleMigrationV4();

  static Future<void> runOfficialScheduleMigrationV2() =>
      runOfficialScheduleMigrationV4();

  static Future<void> runOfficialScheduleMigrationV1() =>
      runOfficialScheduleMigrationV4();

  static Future<void> _executeOfficialScheduleMigrationV4() async {
    try {
      final User? currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;

      final FirebaseFirestore db = FirebaseFirestore.instance;

      // 1. Cek apakah migrasi v4 sudah selesai
      final bool alreadyMigrated = await _isMigrationV4Completed(db);
      if (alreadyMigrated) {
        _v4VerifiedThisSession = true;
        return;
      }

      // 2. Pastikan hanya role `admin` / `operator` yang mengeksekusi penulisan master
      final bool isAdminUser = await _isCurrentUserAdmin(db, currentUser);
      if (!isAdminUser) {
        return;
      }

      // 3. Sinkronkan 20 mata pelajaran standar di koleksi `subjects`
      await SubjectService.ensureDefaultSubjectsExist();

      // 4. Reset & tulis tepat 9 kelas simetris resmi dengan Deterministic Document ID
      await _resetToNineStandardClasses(db);

      // 5. Reset jadwal lama & tulis tepat 165 sesi resmi dengan Deterministic Document ID
      //    Isolasi data master Excel: biarkan `guru_uid` dan `guru_nama` murni kosong ('')
      //    hingga Admin secara eksplisit menautkannya ke akun guru asli.
      final List<MasterOfficialScheduleSession> officialSessions =
          MasterSchedules.buildOfficial165Sessions();

      final QuerySnapshot<Map<String, dynamic>> oldSchedulesSnap = await db
          .collection('schedules')
          .get()
          .timeout(const Duration(seconds: 10));

      final Set<String> targetDocIds = <String>{
        for (final s in officialSessions) _buildDeterministicDocId(s),
      };

      WriteBatch batch = db.batch();
      int batchOps = 0;

      Future<void> flushBatch() async {
        if (batchOps == 0) return;
        await batch.commit();
        batch = db.batch();
        batchOps = 0;
      }

      // Hapus seluruh jadwal lama yang bukan bagian dari 165 ID deterministik v4
      for (final doc in oldSchedulesSnap.docs) {
        if (!targetDocIds.contains(doc.id)) {
          batch.delete(doc.reference);
          batchOps++;
          if (batchOps >= 400) {
            await flushBatch();
          }
        }
      }
      await flushBatch();

      // Tulis 165 sesi resmi via batch.set (pengampu murni tanpa auto-match akun lama)
      for (final MasterOfficialScheduleSession s in officialSessions) {
        final String docId = _buildDeterministicDocId(s);

        batch.set(
          db.collection('schedules').doc(docId),
          <String, dynamic>{
            'kelas': s.kelas,
            'tingkat': s.tingkat,
            'hari': s.hari,
            'mataPelajaran': s.mapel,
            'mapel': s.mapel,
            'mata_pelajaran': s.mapel,
            'guruId': '',
            'guru_id': '',
            'guru_uid': '',
            'guruName': '',
            'nama_guru': '',
            'guru': '',
            'guru_nama': '',
            'kode_guru': s.kodeGuru,
            'jamMulai': s.jamMulai,
            'jamSelesai': s.jamSelesai,
            'jam_mulai': s.jamMulai,
            'jam_selesai': s.jamSelesai,
            'waktu_mulai': s.jamMulai,
            'waktu_tutup': s.jamSelesai,
            'waktu': '${s.jamMulai} - ${s.jamSelesai} WITA',
            'ruangan': s.ruangan,
            'ruang': s.ruangan,
            'kategori_jadwal': s.kategoriJadwal,
            'semester': semesterLabel,
            'created_at': FieldValue.serverTimestamp(),
            'updated_at': FieldValue.serverTimestamp(),
          },
        );
        batchOps++;
        if (batchOps >= 400) {
          await flushBatch();
        }
      }
      await flushBatch();

      // 6. Normalisasi integritas field `kelas` akun siswa lama ke 9 rombel simetris resmi
      await _normalizeStudentClasses(db);

      // 8. Kunci flag migrasi v4 di Firestore
      await _markMigrationV4Completed(db);
      _v4VerifiedThisSession = true;

      // 9. Catat 1 log audit saat migrasi resmi v4 selesai
      final String actorName = currentUser.email?.split('@').first ?? 'Admin';
      try {
        await db.collection('audit_logs').add(<String, dynamic>{
          'action':
              'Migrasi otomatis v4 (9 Rombel Simetris) selesai: 9 kelas resmi, 20 mapel, dan ${officialSessions.length} jadwal Semester $semesterLabel',
          'actor_name': actorName,
          'actor_role': 'Administrator',
          'category': 'Migrasi Sistem',
          'badge': 'Migrasi',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (e, st) {
        debugPrint('MIGRATION V4 AUDIT LOG WARNING: $e\n$st');
      }
    } catch (e, st) {
      debugPrint('MIGRATION V4 ERROR: $e\n$st');
    }
  }

  static String _extractScheduleGuruUid(Map<String, dynamic> data) {
    return (data['guru_uid'] ?? data['guruId'] ?? data['guru_id'] ?? '')
        .toString()
        .trim();
  }

  static String _extractScheduleGuruName(Map<String, dynamic> data) {
    return (data['guru_nama'] ??
            data['guruName'] ??
            data['nama_guru'] ??
            data['guru'] ??
            '')
        .toString()
        .trim();
  }

  static String _extractTeacherDisplayName(Map<String, dynamic> data) {
    final String rawName =
        (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
    if (rawName.isNotEmpty) return rawName;
    final String emailPrefix =
        (data['email'] ?? '').toString().split('@').first.trim();
    if (emailPrefix.isNotEmpty) {
      return emailPrefix[0].toUpperCase() + emailPrefix.substring(1);
    }
    return 'Guru';
  }

  /// Memvalidasi integritas relasi 1-to-1 pada `kode_guru` di koleksi `users`.
  /// Mengembalikan `(uid, nama)` akun guru lain apabila `kode_guru` sudah dipakai,
  /// atau `null` bila aman digunakan.
  static Future<({String uid, String nama})?> findTeacherCodeConflict({
    required String kodeGuru,
    String? excludeUid,
  }) async {
    final String cleanCode = kodeGuru.trim().toUpperCase();
    if (cleanCode.isEmpty) return null;

    final String cleanExclude = (excludeUid ?? '').trim();
    final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
        .instance
        .collection('users')
        .where('role', isEqualTo: 'guru')
        .get()
        .timeout(const Duration(seconds: 8));

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      if (cleanExclude.isNotEmpty && doc.id == cleanExclude) continue;
      final Map<String, dynamic> data = doc.data();
      final String existingCode =
          (data['kode_guru'] ?? data['kodeGuru'] ?? data['inisial'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
      if (existingCode == cleanCode) {
        return (uid: doc.id, nama: _extractTeacherDisplayName(data));
      }
    }
    return null;
  }

  /// Membaca ringkasan dinamis 20 inisial resmi Excel (plus kode kustom di `schedules`)
  /// mencakup mata pelajaran unik, kelas unik, jumlah sesi, dan status pemakaian akun guru.
  static Future<List<TeacherCodeSummary>> fetchTeacherCodeSummaries() async {
    final FirebaseFirestore db = FirebaseFirestore.instance;
    final List<QuerySnapshot<Map<String, dynamic>>> snaps = await Future.wait(
      <Future<QuerySnapshot<Map<String, dynamic>>>>[
        db.collection('schedules').get().timeout(const Duration(seconds: 8)),
        db
            .collection('users')
            .where('role', isEqualTo: 'guru')
            .get()
            .timeout(const Duration(seconds: 8)),
      ],
    );

    final QuerySnapshot<Map<String, dynamic>> schedSnap = snaps[0];
    final QuerySnapshot<Map<String, dynamic>> teachersSnap = snaps[1];

    final Map<String, ({String uid, String nama})> assignedByCode =
        <String, ({String uid, String nama})>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in teachersSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String code =
          (data['kode_guru'] ?? data['kodeGuru'] ?? data['inisial'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
      if (code.isEmpty) continue;
      assignedByCode.putIfAbsent(
        code,
        () => (uid: doc.id, nama: _extractTeacherDisplayName(data)),
      );
    }

    final Map<String, Set<String>> subjectsByCode = <String, Set<String>>{};
    final Map<String, Map<String, String>> classesByCode =
        <String, Map<String, String>>{};
    final Map<String, int> sessionCountByCode = <String, int>{};

    for (final String code in officialTeacherCodes) {
      subjectsByCode[code] = <String>{};
      classesByCode[code] = <String, String>{};
      sessionCountByCode[code] = 0;
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in schedSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String code = (data['kode_guru'] ?? data['kodeGuru'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (code.isEmpty) continue;

      subjectsByCode.putIfAbsent(code, () => <String>{});
      classesByCode.putIfAbsent(code, () => <String, String>{});
      sessionCountByCode[code] = (sessionCountByCode[code] ?? 0) + 1;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              '')
          .toString()
          .trim();
      if (mapel.isNotEmpty && mapel != '-') {
        subjectsByCode[code]!.add(mapel);
      }

      final String rawKelas = (data['kelas'] ?? '').toString().trim();
      if (rawKelas.isNotEmpty && rawKelas != '-') {
        final String resolvedKelas =
            ClassService.normalizeToStandardClassName(rawKelas) ?? rawKelas;
        classesByCode[code]![ClassService.normalizeClassName(resolvedKelas)] =
            resolvedKelas;
      }
    }

    final List<String> orderedCodes = <String>[
      ...officialTeacherCodes,
      ...subjectsByCode.keys
          .where((c) => !officialTeacherCodes.contains(c))
          .toList()
        ..sort(),
    ];

    return orderedCodes.map((String code) {
      final List<String> subjects = (subjectsByCode[code] ?? const <String>{})
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      final List<String> classes =
          (classesByCode[code]?.values ?? const <String>[]).toList()
            ..sort(ClassService.compareClassNames);
      final ({String uid, String nama})? owner = assignedByCode[code];

      return TeacherCodeSummary(
        code: code,
        subjects: subjects,
        classes: classes,
        sessionCount: sessionCountByCode[code] ?? 0,
        assignedUid: owner?.uid ?? '',
        assignedTeacherName: owner?.nama ?? '',
      );
    }).toList();
  }

  /// **Safe Unlink:** Melepas tautan seorang guru dari seluruh dokumen `schedules`
  /// yang memiliki `guru_uid == guruUid` (termasuk alias `guruId` / `guru_id`)
  /// dengan mengosongkan HANYA `guru_uid: ''` dan `guru_nama: ''` beserta aliasnya.
  ///
  /// - **TIDAK PERNAH menghapus dokumen jadwal.**
  /// - **TIDAK PERNAH menghapus atau mengubah `kode_guru` asli Excel.**
  static Future<int> unlinkTeacherFromSchedules(String guruUid) async {
    final String cleanUid = guruUid.trim();
    if (cleanUid.isEmpty) return 0;

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
        .collection('schedules')
        .get()
        .timeout(const Duration(seconds: 10));

    WriteBatch batch = db.batch();
    int batchOps = 0;
    int unlinkedCount = 0;

    Future<void> flushBatch() async {
      if (batchOps == 0) return;
      await batch.commit();
      batch = db.batch();
      batchOps = 0;
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in schedSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      if (_extractScheduleGuruUid(data) != cleanUid) continue;

      batch.set(
        doc.reference,
        <String, dynamic>{
          'guruId': '',
          'guru_id': '',
          'guru_uid': '',
          'guruName': '',
          'nama_guru': '',
          'guru': '',
          'guru_nama': '',
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      unlinkedCount++;
      batchOps++;
      if (batchOps >= 400) await flushBatch();
    }

    await flushBatch();
    return unlinkedCount;
  }

  /// Sinkronisasi terkendali saat Admin menyimpan akun guru:
  /// - Validasi relasi 1-to-1 pada `kode_guru` (menolak bentrok dengan akun lain).
  /// - Jika `kode_guru` dikosongkan (`''`) dari sebelumnya terisi -> Safe Unlink kode lama.
  /// - Jika `kode_guru` diubah -> Safe Unlink kode lama lalu tautkan `guru_uid` & `guru_nama` ke kode baru (`WriteBatch` maks 400).
  /// - Jika `kode_guru` tetap sama (atau kosong) namun nama guru berubah -> perbarui `guru_nama` pada seluruh jadwal yang tertaut ke `guru_uid`.
  /// - Tidak pernah menimpa `kelas_ampu`/`kelasMengajar` pilihan Admin atau menghapus jadwal.
  static Future<int> syncTeacherToSchedules({
    required String guruUid,
    required String guruNama,
    required String kodeGuru,
    String? previousKodeGuru,
  }) async {
    final String cleanUid = guruUid.trim();
    final String cleanName = guruNama.trim();
    final String newCode = kodeGuru.trim().toUpperCase();
    final String oldCode = (previousKodeGuru ?? '').trim().toUpperCase();

    if (cleanUid.isEmpty) return 0;

    if (newCode.isNotEmpty) {
      final ({String uid, String nama})? conflict =
          await findTeacherCodeConflict(
        kodeGuru: newCode,
        excludeUid: cleanUid,
      );
      if (conflict != null) {
        throw StateError('Inisial $newCode sudah digunakan oleh ${conflict.nama}');
      }
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
        .collection('schedules')
        .get()
        .timeout(const Duration(seconds: 10));

    WriteBatch batch = db.batch();
    int batchOps = 0;
    int linkedCount = 0;

    Future<void> flushBatch() async {
      if (batchOps == 0) return;
      await batch.commit();
      batch = db.batch();
      batchOps = 0;
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in schedSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String docCode = (data['kode_guru'] ?? data['kodeGuru'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      final String existingUid = _extractScheduleGuruUid(data);
      final String existingName = _extractScheduleGuruName(data);

      // 1. Safe Unlink pada jadwal berkode lama jika kode dikosongkan/diganti
      if (oldCode.isNotEmpty && oldCode != newCode && docCode == oldCode) {
        if (existingUid.isEmpty || existingUid == cleanUid) {
          batch.set(
            doc.reference,
            <String, dynamic>{
              'guruId': '',
              'guru_id': '',
              'guru_uid': '',
              'guruName': '',
              'nama_guru': '',
              'guru': '',
              'guru_nama': '',
              'updated_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          batchOps++;
          if (batchOps >= 400) await flushBatch();
        }
        continue;
      }

      // 2. Tautkan seluruh sesi jadwal berkode baru (atau segarkan nama jika kode tetap sama)
      if (newCode.isNotEmpty && docCode == newCode) {
        batch.set(
          doc.reference,
          <String, dynamic>{
            'guruId': cleanUid,
            'guru_id': cleanUid,
            'guru_uid': cleanUid,
            'guruName': cleanName,
            'nama_guru': cleanName,
            'guru': cleanName,
            'guru_nama': cleanName,
            'kode_guru': newCode,
            'updated_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        linkedCount++;
        batchOps++;
        if (batchOps >= 400) await flushBatch();
        continue;
      }

      // 3. Jika guru tetap tertaut di jadwal lain & namanya diperbarui -> sinkronkan `guru_nama`
      if (existingUid == cleanUid &&
          cleanName.isNotEmpty &&
          existingName != cleanName) {
        batch.set(
          doc.reference,
          <String, dynamic>{
            'guruName': cleanName,
            'nama_guru': cleanName,
            'guru': cleanName,
            'guru_nama': cleanName,
            'updated_at': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        batchOps++;
        if (batchOps >= 400) await flushBatch();
      }
    }

    await flushBatch();
    return linkedCount;
  }

  /// Menghasilkan Deterministic Document ID dengan pola:
  /// `ganjil2627_<kelasSlug>_<hari>_<jamMulai>_<mapelSlug>` (lowercase slug).
  static String _buildDeterministicDocId(MasterOfficialScheduleSession s) {
    return 'ganjil2627_'
        '${_toSlug(s.kelas)}_'
        '${_toSlug(s.hari)}_'
        '${_toSlug(_normalizeTimeHHmm(s.jamMulai))}_'
        '${_toSlug(s.mapel)}';
  }

  static String _toSlug(String input) {
    return input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  static Future<bool> _isMigrationV4Completed(FirebaseFirestore db) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> primaryDoc = await db
          .collection(_migrationCollection)
          .doc(_migrationDocId)
          .get()
          .timeout(const Duration(seconds: 5));
      if (primaryDoc.data()?[_migrationFlagKey] == true) {
        return true;
      }
    } catch (e) {
      debugPrint('MIGRATION V4 READ PRIMARY WARNING: $e');
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> fallbackDoc = await db
          .collection(_fallbackMigrationCollection)
          .doc(_migrationDocId)
          .get()
          .timeout(const Duration(seconds: 5));
      if (fallbackDoc.data()?[_migrationFlagKey] == true) {
        return true;
      }
    } catch (_) {}

    return false;
  }

  static Future<void> _markMigrationV4Completed(FirebaseFirestore db) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      _migrationFlagKey: true,
      'updated_at': FieldValue.serverTimestamp(),
    };
    try {
      await db
          .collection(_migrationCollection)
          .doc(_migrationDocId)
          .set(payload, SetOptions(merge: true))
          .timeout(const Duration(seconds: 5));
      return;
    } catch (e) {
      debugPrint('MIGRATION V4 WRITE PRIMARY WARNING: $e');
    }

    // Fallback aman jika Firestore Rules hanya mengizinkan koleksi `settings`
    await db
        .collection(_fallbackMigrationCollection)
        .doc(_migrationDocId)
        .set(payload, SetOptions(merge: true))
        .timeout(const Duration(seconds: 5));
  }

  static Future<bool> _isCurrentUserAdmin(
    FirebaseFirestore db,
    User currentUser,
  ) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> userDoc = await db
          .collection('users')
          .doc(currentUser.uid)
          .get()
          .timeout(const Duration(seconds: 5));
      final String role =
          (userDoc.data()?['role'] ?? '').toString().trim().toLowerCase();
      if (role == 'admin' || role == 'operator') {
        return true;
      }
      if (role.isNotEmpty) {
        return false;
      }
    } catch (e) {
      debugPrint('MIGRATION V4 ROLE CHECK WARNING: $e');
      return false;
    }
    final String emailLower = (currentUser.email ?? '').toLowerCase();
    return emailLower.contains('admin') || emailLower.contains('operator');
  }

  static Future<void> _resetToNineStandardClasses(FirebaseFirestore db) async {
    final QuerySnapshot<Map<String, dynamic>> snap = await db
        .collection('classes')
        .get()
        .timeout(const Duration(seconds: 8));

    final Set<String> allowedIds =
        ClassService.standardClasses.map((c) => c.id).toSet();
    final Map<String, String> idByNormName = <String, String>{
      for (final c in ClassService.standardClasses)
        ClassService.normalizeClassName(c.nama): c.id,
    };
    final Map<String, ({String waliId, String waliNama})> preservedWali =
        <String, ({String waliId, String waliNama})>{};

    WriteBatch batch = db.batch();
    int ops = 0;

    Future<void> flush() async {
      if (ops == 0) return;
      await batch.commit();
      batch = db.batch();
      ops = 0;
    }

    for (final doc in snap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String nama = (data['nama'] ?? '').toString().trim();
      final String norm = ClassService.normalizeClassName(nama);
      final String? matchedId = idByNormName[norm];
      if (matchedId != null) {
        final String wId = (data['waliKelasId'] ?? '').toString().trim();
        final String wNama = (data['waliKelasNama'] ?? '').toString().trim();
        if (wId.isNotEmpty || wNama.isNotEmpty) {
          preservedWali.putIfAbsent(
            matchedId,
            () => (waliId: wId, waliNama: wNama),
          );
        }
      }

      if (!allowedIds.contains(doc.id)) {
        batch.delete(doc.reference);
        ops++;
        if (ops >= 400) await flush();
      }
    }

    for (final cls in ClassService.standardClasses) {
      final ({String waliId, String waliNama})? wali = preservedWali[cls.id];
      batch.set(
        db.collection('classes').doc(cls.id),
        <String, dynamic>{
          'nama': cls.nama,
          'tingkat': cls.tingkat,
          'waliKelasId': wali?.waliId ?? '',
          'waliKelasNama': wali?.waliNama ?? '',
          'createdAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      ops++;
      if (ops >= 400) await flush();
    }

    await flush();
  }

  static Future<void> _normalizeStudentClasses(FirebaseFirestore db) async {
    final QuerySnapshot<Map<String, dynamic>> studentsSnap = await db
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .get()
        .timeout(const Duration(seconds: 8));

    WriteBatch batch = db.batch();
    int ops = 0;

    Future<void> flush() async {
      if (ops == 0) return;
      await batch.commit();
      batch = db.batch();
      ops = 0;
    }

    for (final doc in studentsSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String rawKelas =
          (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
              .toString()
              .trim();
      if (rawKelas.isEmpty || rawKelas == '-') continue;

      final String? standardKelas =
          ClassService.normalizeToStandardClassName(rawKelas);
      if (standardKelas == null) continue;

      final String storedKelas = (data['kelas'] ?? '').toString().trim();
      final bool hasClassNameField = data.containsKey('className') &&
          (data['className'] ?? '').toString().trim() != standardKelas;
      final bool hasClassField = data.containsKey('class') &&
          (data['class'] ?? '').toString().trim() != standardKelas;

      if (storedKelas == standardKelas &&
          !hasClassNameField &&
          !hasClassField) {
        continue;
      }

      final Map<String, dynamic> updates = <String, dynamic>{
        'kelas': standardKelas,
        if (data.containsKey('className')) 'className': standardKelas,
        if (data.containsKey('class')) 'class': standardKelas,
        'updated_at': FieldValue.serverTimestamp(),
      };
      batch.set(doc.reference, updates, SetOptions(merge: true));
      ops++;
      if (ops >= 400) await flush();
    }

    await flush();
  }

  static String _normalizeTimeHHmm(String raw) {
    final RegExpMatch? match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (match == null) return raw.trim().toLowerCase();
    final String hh = (match.group(1) ?? '00').padLeft(2, '0');
    final String mm = (match.group(2) ?? '00').padLeft(2, '0');
    return '$hh:$mm';
  }
}

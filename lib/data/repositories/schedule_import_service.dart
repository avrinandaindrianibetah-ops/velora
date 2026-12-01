import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../../services/teacher_schedule_sync_service.dart';
import '../master/master_schedules.dart';
import 'class_service.dart';
import 'subject_service.dart';

/// Layanan migrasi otomatis berversi (v4/v5) dan sinkronisasi pengampu jadwal
/// untuk 7 Kelas Resmi (`Kelas X`, `XI-A..C`, `XII-A..C` = 131 sesi resmi Semester Ganjil 2026/2027).
class ScheduleImportService {
  ScheduleImportService._();

  static const String semesterLabel = MasterSchedules.semesterLabel;

  static const String _migrationCollection = 'system_metadata';
  static const String _fallbackMigrationCollection = 'settings';
  static const String _migrationDocId = 'migrations';
  static const String _migrationFlagKey = 'semester_ganjil_2026_rombel9_v4';
  static const String _migrationV5ClassXFlagKey =
      'semester_ganjil_2026_rombel7_kelas_x_v5';

  static bool _v4VerifiedThisSession = false;
  static bool _v5VerifiedThisSession = false;
  static Future<void>? _inFlightMigration;

  /// Migrasi otomatis berversi (7 Kelas Resmi / 131 sesi, idempoten 1x):
  /// - Jika database baru (`v4 == false`): sinkronkan 20 mapel master, tulis 7 kelas
  ///   resmi (`kelas_x`, `kelas_xi_a..c`, `kelas_xii_a..c`), dan tulis 131 sesi resmi.
  /// - Jika database lama sudah menjalankan `v4` (`v5 == false`): jalankan migrasi aman
  ///   in-place untuk menyatukan `Kelas X-A/B/C` -> `Kelas X` (`Ruang X`, 131 sesi)
  ///   pada `classes`, `users`, dan `schedules` tanpa kehilangan tautan guru maupun data XI/XII.
  static Future<void> runOfficialScheduleMigrationV4() {
    if (_v4VerifiedThisSession && _v5VerifiedThisSession) {
      return Future<void>.value();
    }
    if (_inFlightMigration != null) return _inFlightMigration!;

    final Future<void> task = _executeOfficialScheduleMigrationV4AndV5();
    _inFlightMigration = task;
    return task.whenComplete(() {
      _inFlightMigration = null;
    });
  }

  /// Alias eksplisit ke migrasi terbaru (7 Kelas Resmi / 131 sesi).
  static Future<void> runOfficialScheduleMigrationV5() =>
      runOfficialScheduleMigrationV4();

  /// Alias kompatibel ke migrasi versi terbaru (`runOfficialScheduleMigrationV4`).
  static Future<void> runOfficialScheduleMigrationV3() =>
      runOfficialScheduleMigrationV4();

  static Future<void> runOfficialScheduleMigrationV2() =>
      runOfficialScheduleMigrationV4();

  static Future<void> runOfficialScheduleMigrationV1() =>
      runOfficialScheduleMigrationV4();

  static Future<void> _executeOfficialScheduleMigrationV4AndV5() async {
    try {
      final User? currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;

      final FirebaseFirestore db = FirebaseFirestore.instance;

      // 1. Cek status migrasi v4 dan v5
      final bool v4Done = await _isMigrationFlagCompleted(db, _migrationFlagKey);
      final bool v5Done =
          await _isMigrationFlagCompleted(db, _migrationV5ClassXFlagKey);
      if (v4Done && v5Done) {
        _v4VerifiedThisSession = true;
        _v5VerifiedThisSession = true;
        return;
      }

      // 2. Pastikan hanya role `admin` / `operator` yang mengeksekusi penulisan master
      final bool isAdminUser = await _isCurrentUserAdmin(db, currentUser);
      if (!isAdminUser) {
        return;
      }

      final String actorName = currentUser.email?.split('@').first ?? 'Admin';

      // Jalur A: Database lama sudah v4 -> jalankan migrasi in-place v5 (satukan Kelas X-A/B/C -> Kelas X)
      if (v4Done && !v5Done) {
        _v4VerifiedThisSession = true;
        await TeacherScheduleSyncService.consolidateLegacyClassXInFirestore(
          firestore: db,
          actorName: actorName,
          recordAuditLog: true,
        );
        await _markMigrationFlagCompleted(db, _migrationV5ClassXFlagKey);
        _v5VerifiedThisSession = true;
        return;
      }

      // Jalur B: Database baru -> seed langsung 7 kelas resmi + 131 sesi resmi
      // 3. Sinkronkan 20 mata pelajaran standar di koleksi `subjects`
      await SubjectService.ensureDefaultSubjectsExist();

      // 4. Reset & tulis tepat 7 kelas resmi dengan Deterministic Document ID
      await _resetToStandardClasses(db);

      // 5. Reset jadwal lama & tulis tepat 131 sesi resmi dengan Deterministic Document ID.
      //    Setiap sesi membawa `guruNama` resmi dari `MasterSchedules` dan langsung
      //    ditautkan ke `guru_uid` apabila akun guru yang bersangkutan sudah tersedia di `users`.
      final List<MasterOfficialScheduleSession> officialSessions =
          MasterSchedules.buildOfficial131Sessions();

      final Map<String, String> existingTeacherUidByCoreName =
          <String, String>{};
      try {
        final QuerySnapshot<Map<String, dynamic>> usersSnap = await db
            .collection('users')
            .where('role', isEqualTo: 'guru')
            .get()
            .timeout(const Duration(seconds: 10));
        for (final QueryDocumentSnapshot<Map<String, dynamic>> uDoc
            in usersSnap.docs) {
          final Map<String, dynamic> uData = uDoc.data();
          final String rawName =
              (uData['nama_lengkap'] ?? uData['nama'] ?? uData['name'] ?? '')
                  .toString()
                  .trim();
          final String core = normalizePersonCoreName(rawName);
          if (core.isNotEmpty) {
            existingTeacherUidByCoreName.putIfAbsent(core, () => uDoc.id);
          }
        }
      } catch (_) {}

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

      // Tulis 165 sesi resmi via batch.set dengan `guruNama` resmi (& `guru_uid` jika tersedia)
      for (final MasterOfficialScheduleSession s in officialSessions) {
        final String docId = _buildDeterministicDocId(s);
        final String officialGuruNama = s.guruNama.trim();
        final String matchedGuruUid = officialGuruNama.isNotEmpty
            ? (existingTeacherUidByCoreName[
                    normalizePersonCoreName(officialGuruNama)] ??
                '')
            : '';

        batch.set(
          db.collection('schedules').doc(docId),
          <String, dynamic>{
            'kelas': s.kelas,
            'tingkat': s.tingkat,
            'hari': s.hari,
            'mataPelajaran': s.mapel,
            'mapel': s.mapel,
            'mata_pelajaran': s.mapel,
            'guruId': matchedGuruUid,
            'guru_id': matchedGuruUid,
            'guru_uid': matchedGuruUid,
            'guruName': officialGuruNama,
            'nama_guru': officialGuruNama,
            'guru': officialGuruNama,
            'guru_nama': officialGuruNama,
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

      // 6. Normalisasi integritas field `kelas` akun siswa & wali kelas ke 7 kelas resmi
      await _normalizeStudentClasses(db);

      // 7. Kunci flag migrasi v4 & v5 di Firestore
      await _markMigrationFlagCompleted(db, _migrationFlagKey);
      await _markMigrationFlagCompleted(db, _migrationV5ClassXFlagKey);
      _v4VerifiedThisSession = true;
      _v5VerifiedThisSession = true;

      // 8. Catat 1 log audit saat migrasi resmi selesai
      try {
        await db.collection('audit_logs').add(<String, dynamic>{
          'action':
              'Migrasi otomatis (7 Kelas Resmi) selesai: 7 kelas resmi, 20 mapel, dan ${officialSessions.length} jadwal Semester $semesterLabel',
          'actor_name': actorName,
          'actor_role': 'Administrator',
          'category': 'Migrasi Sistem',
          'badge': 'Migrasi',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (e, st) {
        debugPrint('MIGRATION AUDIT LOG WARNING: $e\n$st');
      }
    } catch (e, st) {
      debugPrint('MIGRATION ERROR: $e\n$st');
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

  /// **Safe Unlink:** Melepas tautan seorang guru dari seluruh dokumen `schedules`
  /// yang memiliki `guru_uid == guruUid` (termasuk alias `guruId` / `guru_id`)
  /// dengan mengosongkan HANYA `guru_uid: ''` dan `guru_nama: ''` beserta aliasnya.
  ///
  /// - **TIDAK PERNAH menghapus dokumen jadwal.**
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

  /// Memperbarui `guru_nama` (beserta aliasnya) pada dokumen `schedules`
  /// yang memang sudah tertaut ke akun guru melalui `guru_uid == guruUid`.
  ///
  /// - Hanya menyinkronkan jadwal yang sudah ditetapkan ke akun guru terkait.
  /// - Tidak pernah menghapus dokumen jadwal.
  static Future<int> syncLinkedTeacherNameInSchedules({
    required String guruUid,
    required String guruNama,
  }) async {
    final String cleanUid = guruUid.trim();
    final String cleanName = guruNama.trim();
    if (cleanUid.isEmpty || cleanName.isEmpty) return 0;

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final QuerySnapshot<Map<String, dynamic>> schedSnap = await db
        .collection('schedules')
        .get()
        .timeout(const Duration(seconds: 10));

    WriteBatch batch = db.batch();
    int batchOps = 0;
    int updatedCount = 0;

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
      if (_extractScheduleGuruName(data) == cleanName) continue;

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
      updatedCount++;
      batchOps++;
      if (batchOps >= 400) await flushBatch();
    }

    await flushBatch();
    return updatedCount;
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

  static Future<bool> _isMigrationFlagCompleted(
    FirebaseFirestore db,
    String flagKey,
  ) async {
    try {
      final DocumentSnapshot<Map<String, dynamic>> primaryDoc = await db
          .collection(_migrationCollection)
          .doc(_migrationDocId)
          .get()
          .timeout(const Duration(seconds: 5));
      if (primaryDoc.data()?[flagKey] == true) {
        return true;
      }
    } catch (e) {
      debugPrint('MIGRATION READ PRIMARY WARNING ($flagKey): $e');
    }

    try {
      final DocumentSnapshot<Map<String, dynamic>> fallbackDoc = await db
          .collection(_fallbackMigrationCollection)
          .doc(_migrationDocId)
          .get()
          .timeout(const Duration(seconds: 5));
      if (fallbackDoc.data()?[flagKey] == true) {
        return true;
      }
    } catch (_) {}

    return false;
  }

  static Future<void> _markMigrationFlagCompleted(
    FirebaseFirestore db,
    String flagKey,
  ) async {
    final Map<String, dynamic> payload = <String, dynamic>{
      flagKey: true,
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
      debugPrint('MIGRATION WRITE PRIMARY WARNING ($flagKey): $e');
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

  static Future<void> _resetToStandardClasses(FirebaseFirestore db) async {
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
      final String normalizedNama =
          ClassService.normalizeToStandardClassName(nama) ?? nama;
      final String norm = ClassService.normalizeClassName(normalizedNama);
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

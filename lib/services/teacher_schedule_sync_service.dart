import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show ValueChanged, debugPrint;
import '../core/utils/schedule_format_helper.dart';
import '../data/master/master_teachers.dart';
import '../data/repositories/class_service.dart';
import 'schedule_auto_link_service.dart';

/// Menormalisasi nama inti seseorang untuk pencocokan **anti-double**:
/// - huruf kecil
/// - hapus gelar depan & belakang (`s.pd`, `m.pd`, `s.pd.k`, `s.th`, `s.kom`, dll.)
/// - hapus tanda baca (`.`, `,`)
/// - rapikan spasi ganda
///
/// Contoh:
/// - `"mario soputan s.pd"` -> `"mario soputan"`
/// - `"Mario Soputan, S.Pd."` -> `"mario soputan"`
/// - `"Semuel A. Marentek, S.Pd.K."` -> `"semuel a marentek"`
String normalizePersonCoreName(String raw) {
  return TeacherScheduleSyncService.normalizePersonCoreName(raw);
}

/// Hasil normalisasi aman struktur Tingkat X (3 rombel `X-A/B/C` -> 1 rombel `Kelas X`).
class ClassXConsolidationResult {
  final int migratedUserClassCount;
  final int migratedWaliKelasCount;
  final int clearedExtraWaliKelasCount;
  final int renamedScheduleXACount;
  final int deletedScheduleXBCCount;
  final int cleanedClassesDocCount;

  const ClassXConsolidationResult({
    this.migratedUserClassCount = 0,
    this.migratedWaliKelasCount = 0,
    this.clearedExtraWaliKelasCount = 0,
    this.renamedScheduleXACount = 0,
    this.deletedScheduleXBCCount = 0,
    this.cleanedClassesDocCount = 0,
  });

  bool get hadAnyChanges =>
      migratedUserClassCount > 0 ||
      migratedWaliKelasCount > 0 ||
      clearedExtraWaliKelasCount > 0 ||
      renamedScheduleXACount > 0 ||
      deletedScheduleXBCCount > 0 ||
      cleanedClassesDocCount > 0;
}

/// Representasi guru resmi yang sudah ditemukan di koleksi `users` (dipertahankan tanpa duplikasi).
class MatchedExistingTeacher {
  final MasterTeacherData master;
  final String uid;
  final String currentName;
  final String currentEmail;
  final bool needsProfileStandardization;

  const MatchedExistingTeacher({
    required this.master,
    required this.uid,
    required this.currentName,
    required this.currentEmail,
    required this.needsProfileStandardization,
  });
}

/// Hasil simulasi *dry-run* sebelum tombol **Jalankan Sinkronisasi** ditekan.
class OfficialSyncPreview {
  final List<MatchedExistingTeacher> existingTeachers;
  final List<MasterTeacherData> newTeachers;
  final int totalSchedulesInDb;
  final int regulerToLinkCount;
  final int mapelPilihanToLinkCount;
  final int regulerAlreadyExactCount;
  final int mapelPilihanAlreadyExactCount;
  final int willFixReassignedCount;
  final int skippedExistingCount;
  final int unmappedScheduleCount;
  final List<String> unmappedSubjects;
  final int legacyClassXUserCount;
  final int legacyClassXWaliCount;
  final int legacyClassXAScheduleCount;
  final int legacyClassXBCScheduleCount;

  const OfficialSyncPreview({
    required this.existingTeachers,
    required this.newTeachers,
    required this.totalSchedulesInDb,
    required this.regulerToLinkCount,
    required this.mapelPilihanToLinkCount,
    required this.regulerAlreadyExactCount,
    required this.mapelPilihanAlreadyExactCount,
    required this.willFixReassignedCount,
    required this.skippedExistingCount,
    required this.unmappedScheduleCount,
    required this.unmappedSubjects,
    this.legacyClassXUserCount = 0,
    this.legacyClassXWaliCount = 0,
    this.legacyClassXAScheduleCount = 0,
    this.legacyClassXBCScheduleCount = 0,
  });

  /// Jumlah sesi yang akan diperbarui (ditulis) ke Firestore pada eksekusi ini.
  int get totalSchedulesToWrite => regulerToLinkCount + mapelPilihanToLinkCount;

  /// Jumlah sesi yang sudah tepat sesuai guru resmi sebelumnya.
  int get totalAlreadyExact =>
      regulerAlreadyExactCount + mapelPilihanAlreadyExactCount;

  /// Total sesi Reguler resmi yang tercakup (akan ditautkan + sudah tepat).
  int get totalRegulerCovered => regulerToLinkCount + regulerAlreadyExactCount;

  /// Total sesi Mapel Pilihan resmi yang tercakup (akan ditautkan + sudah tepat).
  int get totalMapelPilihanCovered =>
      mapelPilihanToLinkCount + mapelPilihanAlreadyExactCount;

  /// Total seluruh sesi resmi yang terpetakan akurat 100% (target bersih 131 sesi).
  int get totalOfficialCovered =>
      totalRegulerCovered + totalMapelPilihanCovered;

  /// Benar bila tidak ada satupun sesi jadwal yang gagal dipetakan.
  bool get isZeroMismatch => unmappedScheduleCount == 0;

  /// Benar bila masih ada dokumen lama `Kelas X-A` / `X-B` / `X-C` yang akan disatukan ke `Kelas X`.
  bool get hasPendingClassXConsolidation =>
      legacyClassXUserCount > 0 ||
      legacyClassXWaliCount > 0 ||
      legacyClassXAScheduleCount > 0 ||
      legacyClassXBCScheduleCount > 0;
}

/// Progres eksekusi sinkronisasi secara real-time untuk ditampilkan di UI Admin.
class OfficialSyncProgress {
  final double fraction;
  final String message;

  const OfficialSyncProgress({
    required this.fraction,
    required this.message,
  });
}

/// Ringkasan hasil akhir eksekusi **Sinkronisasi Guru & Penautan Jadwal Otomatis**.
class OfficialSyncResult {
  final int createdTeacherCount;
  final int existingTeacherCount;
  final int standardizedTeacherCount;
  final int linkedScheduleCount;
  final int alreadyExactScheduleCount;
  final int regulerLinkedTotal;
  final int mapelPilihanLinkedTotal;
  final int skippedScheduleCount;
  final List<String> createdTeacherNames;
  final List<String> warnings;
  final ClassXConsolidationResult classXConsolidation;

  const OfficialSyncResult({
    required this.createdTeacherCount,
    required this.existingTeacherCount,
    required this.standardizedTeacherCount,
    required this.linkedScheduleCount,
    required this.alreadyExactScheduleCount,
    required this.regulerLinkedTotal,
    required this.mapelPilihanLinkedTotal,
    required this.skippedScheduleCount,
    required this.createdTeacherNames,
    required this.warnings,
    this.classXConsolidation = const ClassXConsolidationResult(),
  });

  int get totalLinkedAndVerifiedSchedules =>
      regulerLinkedTotal + mapelPilihanLinkedTotal;
}

class _ExistingTeacherRecord {
  final String uid;
  final DocumentReference<Map<String, dynamic>> reference;
  final Map<String, dynamic> data;
  final String rawName;
  final String emailLower;
  final String coreName;
  final String coreNameNoInitials;
  final bool isActive;

  const _ExistingTeacherRecord({
    required this.uid,
    required this.reference,
    required this.data,
    required this.rawName,
    required this.emailLower,
    required this.coreName,
    required this.coreNameNoInitials,
    required this.isActive,
  });
}

class _ResolvedTeacherTarget {
  final String uid;
  final String namaLengkap;

  const _ResolvedTeacherTarget({
    required this.uid,
    required this.namaLengkap,
  });
}

class _LegacyClassXWaliCandidate {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String rawWali;
  final int priority;
  final bool isActive;
  final String displayName;

  const _LegacyClassXWaliCandidate({
    required this.doc,
    required this.rawWali,
    required this.priority,
    required this.isActive,
    required this.displayName,
  });
}

/// Layanan **Sinkronisasi 19 Guru Resmi, Normalisasi Kelas X (1 Rombel), & Penautan Jadwal Otomatis**
/// untuk SMA Negeri 2 Tondano (Idempotent, Anti-Double, 0% Salah Sasaran).
///
/// Aman dijalankan berulang kali:
/// - **Tahap A:** Menyelaraskan tepat 19 guru resmi ke Firebase Auth + `users`
///   tanpa pernah menggandakan akun eksisting dan tanpa memutus sesi login Admin.
/// - **Normalisasi Kelas X:** Menyatukan `Kelas X-A`/`X-B`/`X-C` menjadi 1 kelas `Kelas X`
///   pada koleksi `classes`, `users` (`kelas` & `wali_kelas` maksimal 1 guru), serta
///   mengubah jadwal `Kelas X-A` -> `Kelas X` (`Ruang X`) dan menghapus jadwal ganda `X-B`/`X-C`
///   agar bersih menjadi tepat **131 sesi**.
/// - **Tahap B:** Memperbarui tautan `guru_uid` & `guru_nama` pada seluruh dokumen
///   `schedules` yang ada (tanpa menambah/menggandakan dokumen jadwal) menggunakan
///   pemetaan deterministik [resolveOfficialTeacherName].
class TeacherScheduleSyncService {
  TeacherScheduleSyncService._();

  static const String defaultInitialPassword = 'Velora2026!';
  static const int _maxBatchOperations = 400;

  static final RegExp _leadingHonorificRegex = RegExp(
    r'^(?:prof\.?|dr\.?|drs\.?|dra\.?|ir\.?|hj\.?|bpk\.?|bapak|ibu)\s+',
  );

  /// Pola gelar akademik (urutan terpanjang lebih dulu agar `s.pd.k` tidak tersisa `k`).
  static final RegExp _academicDegreeRegex = RegExp(
    r'(?:^|[\s,])(?:'
    r's\.?\s*pd\.?\s*k|'
    r's\.?\s*pd\.?\s*i|'
    r'm\.?\s*pd\.?\s*k|'
    r'm\.?\s*pd\.?\s*i|'
    r's\.?\s*pd|'
    r'm\.?\s*pd|'
    r's\.?\s*kom|'
    r'm\.?\s*kom|'
    r's\.?\s*th|'
    r'm\.?\s*th|'
    r's\.?\s*ag|'
    r'm\.?\s*ag|'
    r's\.?\s*or|'
    r'm\.?\s*or|'
    r's\.?\s*si|'
    r'm\.?\s*si|'
    r's\.?\s*sos|'
    r's\.?\s*sn|'
    r'm\.?\s*sn|'
    r's\.?\s*hum|'
    r'm\.?\s*hum|'
    r's\.?\s*psi|'
    r's\.?\s*ip|'
    r's\.?\s*pt|'
    r'm\.?\s*sc|'
    r'a\.?\s*md|'
    r's\.?\s*e|'
    r's\.?\s*h|'
    r's\.?\s*t|'
    r's\.?\s*p|'
    r'm\.?\s*m|'
    r'm\.?\s*h|'
    r'm\.?\s*t|'
    r'gr'
    r')\.?(?=$|[\s,])',
  );

  /// Menormalisasi nama inti seseorang untuk pencocokan **anti-double**.
  static String normalizePersonCoreName(String raw) {
    String clean = raw.toLowerCase().trim();
    if (clean.isEmpty || clean == '-') return '';

    // Hapus gelar awalan (Dr., Drs., Dra., Bpk., Ibu, dll.) jika ada di awal string
    while (_leadingHonorificRegex.hasMatch(clean)) {
      clean = clean.replaceFirst(_leadingHonorificRegex, '').trim();
    }

    // Hapus seluruh gelar akademik di tengah/akhir secara iteratif
    String previous;
    do {
      previous = clean;
      clean = clean.replaceAll(_academicDegreeRegex, ' ').trim();
    } while (clean != previous);

    // Hapus tanda baca titik & koma, lalu rapikan spasi ganda
    clean = clean
        .replaceAll(RegExp(r'[.,]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return clean;
  }

  static String _stripSingleLetterMiddleInitials(String coreName) {
    final List<String> tokens =
        coreName.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.length < 3) return coreName;
    final List<String> kept = <String>[tokens.first];
    for (int i = 1; i < tokens.length - 1; i++) {
      if (tokens[i].length > 1) {
        kept.add(tokens[i]);
      }
    }
    kept.add(tokens.last);
    return kept.join(' ');
  }

  static String _extractUserDisplayName(Map<String, dynamic> data) {
    for (final String key in const <String>['nama_lengkap', 'nama', 'name']) {
      final String val = (data[key] ?? '').toString().trim();
      if (val.isNotEmpty && val != '-') return val;
    }
    return '';
  }

  static bool _isAccountActive(Map<String, dynamic> data) {
    final String status = (data['status_akun'] ?? data['status'] ?? 'Aktif')
        .toString()
        .trim()
        .toLowerCase();
    return status != 'nonaktif' &&
        status != 'non-aktif' &&
        status != 'tidak aktif' &&
        status != 'lulus';
  }

  static List<String> _extractTeacherSubjects(Map<String, dynamic> data) {
    final List<String> subjects = <String>[];
    final Set<String> seenLower = <String>{};

    void addRaw(dynamic value) {
      if (value == null) return;
      if (value is Iterable) {
        for (final dynamic item in value) {
          addRaw(item);
        }
        return;
      }
      final String text = value.toString().trim();
      if (text.isEmpty || text == '-') return;
      for (final String part in text.split(',')) {
        final String clean = part.trim();
        if (clean.isEmpty || clean == '-') continue;
        if (seenLower.add(clean.toLowerCase())) {
          subjects.add(clean);
        }
      }
    }

    addRaw(data['mapel_ampu']);
    addRaw(data['mata_pelajaran']);
    addRaw(data['mapel']);
    return subjects;
  }

  static List<String> _mergeOfficialSubjects(
    List<String> existingSubjects,
    List<String> officialBidang,
  ) {
    final List<String> merged = <String>[];
    final Set<String> seenLower = <String>{};

    for (final String subject in officialBidang) {
      final String clean = subject.trim();
      if (clean.isEmpty) continue;
      if (seenLower.add(clean.toLowerCase())) {
        merged.add(clean);
      }
    }
    for (final String subject in existingSubjects) {
      final String clean = subject.trim();
      if (clean.isEmpty || clean == '-') continue;
      if (seenLower.add(clean.toLowerCase())) {
        merged.add(clean);
      }
    }
    return merged;
  }

  static bool _needsExistingTeacherProfileUpdate(
    Map<String, dynamic> data,
    MasterTeacherData master,
  ) {
    final String namaLengkap = (data['nama_lengkap'] ?? '').toString().trim();
    final String nama = (data['nama'] ?? '').toString().trim();
    if (namaLengkap != master.namaLengkap || nama != master.namaLengkap) {
      return true;
    }

    final List<String> existingSubjects = _extractTeacherSubjects(data);
    final Set<String> existingLower =
        existingSubjects.map((s) => s.toLowerCase()).toSet();
    for (final String officialSub in master.bidang) {
      if (!existingLower.contains(officialSub.toLowerCase())) {
        return true;
      }
    }

    final String storedMapelStr =
        (data['mata_pelajaran'] ?? '').toString().trim();
    if (storedMapelStr.isEmpty) {
      return true;
    }
    return false;
  }

  static String _extractScheduleSubject(Map<String, dynamic> data) {
    for (final String key in const <String>[
      'mataPelajaran',
      'mapel',
      'mata_pelajaran',
      'nama_mapel',
    ]) {
      final String val = (data[key] ?? '').toString().trim();
      if (val.isNotEmpty && val != '-') return val;
    }
    return '';
  }

  static String _extractScheduleCategory(Map<String, dynamic> data) {
    final String rawKategori =
        (data['kategori_jadwal'] ?? data['kategori'] ?? '').toString().trim();
    final String rawRuangan =
        (data['ruangan'] ?? data['ruang'] ?? '').toString().trim();
    return ScheduleFormatHelper.resolveCategoryLabel(
      kategoriJadwal: rawKategori,
      ruangan: rawRuangan,
    );
  }

  static String _scheduleSlotSignature(Map<String, dynamic> data) {
    final String hari = (data['hari'] ?? '').toString().trim().toLowerCase();
    final String rawStart = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            data['waktu'] ??
            '')
        .toString()
        .trim();
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(rawStart);
    final String startClock = m != null
        ? '${(m.group(1) ?? '00').padLeft(2, '0')}:${(m.group(2) ?? '00').padLeft(2, '0')}'
        : rawStart.toLowerCase();
    final String mapelNorm =
        normalizeOfficialScheduleSubject(_extractScheduleSubject(data));
    return '$hari|$startClock|$mapelNorm';
  }

  static bool _isClassXSplitA(String rawKelas) {
    final String norm = ClassService.normalizeClassName(rawKelas);
    return norm == 'x-a' || norm == 'x a';
  }

  static bool _isClassXSplitBOrC(String rawKelas) {
    final String norm = ClassService.normalizeClassName(rawKelas);
    return norm == 'x-b' || norm == 'x b' || norm == 'x-c' || norm == 'x c';
  }

  static bool _isLegacyClassXRoom(String rawRoom) {
    final String lower = rawRoom.trim().toLowerCase();
    return lower == 'ruang x-a' ||
        lower == 'ruang x-b' ||
        lower == 'ruang x-c' ||
        lower == 'ruang x a' ||
        lower == 'ruang x b' ||
        lower == 'ruang x c' ||
        lower == 'kelas x-a' ||
        lower == 'kelas x-b' ||
        lower == 'kelas x-c';
  }

  static int _classXWaliPriority(String rawWali) {
    final String norm = ClassService.normalizeClassName(rawWali);
    if (norm == 'x') return 0;
    if (norm == 'x-a' || norm == 'x a') return 1;
    if (norm == 'x-b' || norm == 'x b') return 2;
    if (norm == 'x-c' || norm == 'x c') return 3;
    return 99;
  }

  static bool _isScheduleAlreadyExact(
    Map<String, dynamic> data, {
    required String targetUid,
    required String targetNamaLengkap,
  }) {
    if (data.containsKey('kode_guru')) return false;
    final String uid1 = (data['guru_uid'] ?? '').toString().trim();
    final String uid2 = (data['guruId'] ?? '').toString().trim();
    final String uid3 = (data['guru_id'] ?? '').toString().trim();
    final String name1 = (data['guru_nama'] ?? '').toString().trim();
    final String name2 = (data['guruName'] ?? '').toString().trim();
    final String name3 = (data['nama_guru'] ?? '').toString().trim();
    final String name4 = (data['guru'] ?? '').toString().trim();

    return uid1 == targetUid &&
        uid2 == targetUid &&
        uid3 == targetUid &&
        name1 == targetNamaLengkap &&
        name2 == targetNamaLengkap &&
        name3 == targetNamaLengkap &&
        name4 == targetNamaLengkap;
  }

  static List<_ExistingTeacherRecord> _extractExistingGuruRecords(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> userDocs,
  ) {
    final List<_ExistingTeacherRecord> records = <_ExistingTeacherRecord>[];
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in userDocs) {
      final Map<String, dynamic> data = doc.data();
      final String role = (data['role'] ?? '').toString().trim().toLowerCase();
      if (role != 'guru') continue;

      final String rawName = _extractUserDisplayName(data);
      final String emailLower =
          (data['email'] ?? '').toString().trim().toLowerCase();
      final String coreName = normalizePersonCoreName(rawName);
      records.add(
        _ExistingTeacherRecord(
          uid: doc.id,
          reference: doc.reference,
          data: data,
          rawName: rawName,
          emailLower: emailLower,
          coreName: coreName,
          coreNameNoInitials: _stripSingleLetterMiddleInitials(coreName),
          isActive: _isAccountActive(data),
        ),
      );
    }

    records.sort((a, b) {
      if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
      return a.uid.compareTo(b.uid);
    });
    return records;
  }

  static _ExistingTeacherRecord? _matchMasterToExisting(
    MasterTeacherData master,
    List<_ExistingTeacherRecord> existingGurus,
    Set<String> alreadyMatchedUids,
  ) {
    final String masterCore = normalizePersonCoreName(master.namaLengkap);
    final String masterEmail = master.email.trim().toLowerCase();
    final String masterCoreNoInitials =
        _stripSingleLetterMiddleInitials(masterCore);

    for (final _ExistingTeacherRecord rec in existingGurus) {
      if (alreadyMatchedUids.contains(rec.uid)) continue;
      if (rec.coreName.isNotEmpty && rec.coreName == masterCore) {
        return rec;
      }
    }

    for (final _ExistingTeacherRecord rec in existingGurus) {
      if (alreadyMatchedUids.contains(rec.uid)) continue;
      if (rec.emailLower.isNotEmpty && rec.emailLower == masterEmail) {
        return rec;
      }
    }

    if (masterCoreNoInitials.isNotEmpty) {
      final List<_ExistingTeacherRecord> candidates = existingGurus
          .where(
            (rec) =>
                !alreadyMatchedUids.contains(rec.uid) &&
                rec.coreNameNoInitials == masterCoreNoInitials,
          )
          .toList();
      if (candidates.length == 1) {
        return candidates.first;
      }
    }

    return null;
  }

  /// **Migrasi Aman Tingkat X (Anti Data Nyangkut & Anti Double):**
  /// 1. `users`:
  ///    - Pengguna dengan `kelas` bernilai `Kelas X-A`/`X-B`/`X-C` -> **`Kelas X`**.
  ///    - Guru dengan `wali_kelas` bernilai `Kelas X-A`/`X-B`/`X-C` -> **`Kelas X`**
  ///      dengan aturan ketat maksimal 1 wali kelas untuk `Kelas X`.
  /// 2. `classes`:
  ///    - Memastikan dokumen `classes/kelas_x` (`Kelas X`, tingkat `X`) ada dan menyinkronkan wali kelasnya,
  ///      serta menghapus dokumen lama `kelas_x_a`, `kelas_x_b`, `kelas_x_c`.
  /// 3. `schedules`:
  ///    - Mengubah dokumen `Kelas X-A` in-place menjadi `kelas: 'Kelas X'`, `ruang: 'Ruang X'`, `ruangan: 'Ruang X'`
  ///      (mempertahankan tautan guru yang sudah ada; bila slot `Kelas X` identik sudah ada, hapus duplikatnya).
  ///    - Menghapus dokumen jadwal sisa milik `Kelas X-B` dan `Kelas X-C` sehingga total jadwal bersih menjadi **131 sesi**.
  static Future<ClassXConsolidationResult> consolidateLegacyClassXInFirestore({
    FirebaseFirestore? firestore,
    String actorName = 'Admin',
    bool recordAuditLog = false,
  }) async {
    final FirebaseFirestore db = firestore ?? FirebaseFirestore.instance;

    final List<QuerySnapshot<Map<String, dynamic>>> snaps =
        await Future.wait<QuerySnapshot<Map<String, dynamic>>>(
      <Future<QuerySnapshot<Map<String, dynamic>>>>[
        db.collection('users').get().timeout(const Duration(seconds: 10)),
        db.collection('classes').get().timeout(const Duration(seconds: 10)),
        db.collection('schedules').get().timeout(const Duration(seconds: 10)),
      ],
    );

    final QuerySnapshot<Map<String, dynamic>> usersSnap = snaps[0];
    final QuerySnapshot<Map<String, dynamic>> classesSnap = snaps[1];
    final QuerySnapshot<Map<String, dynamic>> schedulesSnap = snaps[2];

    WriteBatch batch = db.batch();
    int batchOps = 0;

    Future<void> flushBatch() async {
      if (batchOps == 0) return;
      await batch.commit();
      batch = db.batch();
      batchOps = 0;
    }

    int migratedUserClassCount = 0;
    int migratedWaliKelasCount = 0;
    int clearedExtraWaliKelasCount = 0;
    int renamedScheduleXACount = 0;
    int deletedScheduleXBCCount = 0;
    int cleanedClassesDocCount = 0;

    // 1. KOLEKSI `users`: Normalisasi `kelas` siswa & `wali_kelas` guru (maks 1 wali Kelas X)
    final List<_LegacyClassXWaliCandidate> classXWaliCandidates =
        <_LegacyClassXWaliCandidate>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in usersSnap.docs) {
      final Map<String, dynamic> data = doc.data();

      // 1A. Normalisasi field `kelas` (`Kelas X-A` / `X-B` / `X-C` -> `Kelas X`)
      final String rawKelas =
          (data['kelas'] ?? data['className'] ?? data['class'] ?? '')
              .toString()
              .trim();
      if (ClassService.isLegacySplitClassX(rawKelas)) {
        final Map<String, dynamic> updateMap = <String, dynamic>{
          'kelas': 'Kelas X',
          'updated_at': FieldValue.serverTimestamp(),
        };
        if (data.containsKey('className')) {
          updateMap['className'] = 'Kelas X';
        }
        if (data.containsKey('class')) {
          updateMap['class'] = 'Kelas X';
        }
        batch.update(doc.reference, updateMap);
        batchOps++;
        migratedUserClassCount++;
        if (batchOps >= _maxBatchOperations) await flushBatch();
      }

      // 1B. Kumpulkan guru yang memegang wali kelas Tingkat X (X / X-A / X-B / X-C)
      final String role = (data['role'] ?? '').toString().trim().toLowerCase();
      if (role == 'guru') {
        final String rawWali =
            (data['wali_kelas'] ?? data['waliKelas'] ?? '').toString().trim();
        final int prio = _classXWaliPriority(rawWali);
        if (prio < 99) {
          classXWaliCandidates.add(
            _LegacyClassXWaliCandidate(
              doc: doc,
              rawWali: rawWali,
              priority: prio,
              isActive: _isAccountActive(data),
              displayName: _extractUserDisplayName(data),
            ),
          );
        }
      }
    }

    // Pastikan maksimal 1 guru menjadi wali `Kelas X`
    String chosenWaliUid = '';
    String chosenWaliName = '';
    if (classXWaliCandidates.isNotEmpty) {
      classXWaliCandidates.sort((a, b) {
        if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
        final int prioCmp = a.priority.compareTo(b.priority);
        if (prioCmp != 0) return prioCmp;
        return a.doc.id.compareTo(b.doc.id);
      });

      final _LegacyClassXWaliCandidate winner = classXWaliCandidates.first;
      chosenWaliUid = winner.doc.id;
      chosenWaliName = winner.displayName;

      final Map<String, dynamic> winnerData = winner.doc.data();
      final bool winnerNeedsUpdate =
          (winnerData['wali_kelas'] ?? '').toString().trim() != 'Kelas X' ||
              winnerData.containsKey('waliKelas');
      if (winnerNeedsUpdate) {
        batch.update(winner.doc.reference, <String, dynamic>{
          'wali_kelas': 'Kelas X',
          if (winnerData.containsKey('waliKelas'))
            'waliKelas': FieldValue.delete(),
          'updated_at': FieldValue.serverTimestamp(),
        });
        batchOps++;
        migratedWaliKelasCount++;
        if (batchOps >= _maxBatchOperations) await flushBatch();
      }

      // Kosongkan wali_kelas guru lain yang dulu memegang X-A/X-B/X-C agar tetap 1 Kelas = 1 Wali Kelas
      for (int i = 1; i < classXWaliCandidates.length; i++) {
        final _LegacyClassXWaliCandidate extra = classXWaliCandidates[i];
        final Map<String, dynamic> extraData = extra.doc.data();
        batch.update(extra.doc.reference, <String, dynamic>{
          'wali_kelas': '',
          if (extraData.containsKey('waliKelas'))
            'waliKelas': FieldValue.delete(),
          'updated_at': FieldValue.serverTimestamp(),
        });
        batchOps++;
        clearedExtraWaliKelasCount++;
        if (batchOps >= _maxBatchOperations) await flushBatch();
      }
    }

    // 2. KOLEKSI `classes`: Pastikan `classes/kelas_x` ada & hapus `kelas_x_a`, `kelas_x_b`, `kelas_x_c`
    bool hasCanonicalClassXDoc = false;
    String preservedClassDocWaliId = '';
    String preservedClassDocWaliNama = '';
    int bestClassDocPrio = 99;
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> legacyClassDocs =
        <QueryDocumentSnapshot<Map<String, dynamic>>>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> cDoc
        in classesSnap.docs) {
      final Map<String, dynamic> cData = cDoc.data();
      final String nama = (cData['nama'] ?? '').toString().trim();
      final String norm = ClassService.normalizeClassName(nama);
      final int prio = _classXWaliPriority(nama);

      if (cDoc.id == 'kelas_x' || norm == 'x') {
        if (cDoc.id == 'kelas_x') {
          hasCanonicalClassXDoc = true;
        } else {
          legacyClassDocs.add(cDoc);
        }
        final String wId = (cData['waliKelasId'] ?? '').toString().trim();
        final String wNama = (cData['waliKelasNama'] ?? '').toString().trim();
        if (wId.isNotEmpty && prio < bestClassDocPrio) {
          bestClassDocPrio = prio;
          preservedClassDocWaliId = wId;
          preservedClassDocWaliNama = wNama;
        }
      } else if (ClassService.isLegacySplitClassX(nama) ||
          cDoc.id == 'kelas_x_a' ||
          cDoc.id == 'kelas_x_b' ||
          cDoc.id == 'kelas_x_c') {
        legacyClassDocs.add(cDoc);
        final String wId = (cData['waliKelasId'] ?? '').toString().trim();
        final String wNama = (cData['waliKelasNama'] ?? '').toString().trim();
        if (wId.isNotEmpty && prio < bestClassDocPrio) {
          bestClassDocPrio = prio;
          preservedClassDocWaliId = wId;
          preservedClassDocWaliNama = wNama;
        }
      }
    }

    final String finalClassXWaliId =
        chosenWaliUid.isNotEmpty ? chosenWaliUid : preservedClassDocWaliId;
    final String finalClassXWaliNama =
        chosenWaliUid.isNotEmpty ? chosenWaliName : preservedClassDocWaliNama;

    if (!hasCanonicalClassXDoc ||
        legacyClassDocs.isNotEmpty ||
        migratedWaliKelasCount > 0 ||
        clearedExtraWaliKelasCount > 0) {
      batch.set(
        db.collection('classes').doc('kelas_x'),
        <String, dynamic>{
          'nama': 'Kelas X',
          'tingkat': 'X',
          'waliKelasId': finalClassXWaliId,
          'waliKelasNama': finalClassXWaliNama,
          if (!hasCanonicalClassXDoc) 'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      batchOps++;
      if (!hasCanonicalClassXDoc) cleanedClassesDocCount++;
      if (batchOps >= _maxBatchOperations) await flushBatch();

      for (final QueryDocumentSnapshot<Map<String, dynamic>> oldDoc
          in legacyClassDocs) {
        batch.delete(oldDoc.reference);
        batchOps++;
        cleanedClassesDocCount++;
        if (batchOps >= _maxBatchOperations) await flushBatch();
      }
    }

    // 3. KOLEKSI `schedules`:
    //    - Catat slot yang sudah ada di `Kelas X`
    //    - Ubah `Kelas X-A` -> `Kelas X` (`Ruang X`), hapus jika slot sudah ada di `Kelas X`
    //    - Hapus seluruh jadwal sisa milik `Kelas X-B` dan `Kelas X-C`
    final Set<String> existingClassXSlots = <String>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> sDoc
        in schedulesSnap.docs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String rawKelas = (sData['kelas'] ?? '').toString().trim();
      if (ClassService.normalizeClassName(rawKelas) == 'x') {
        existingClassXSlots.add(_scheduleSlotSignature(sData));
        final String rawRuangan = (sData['ruangan'] ?? '').toString().trim();
        final String rawRuang = (sData['ruang'] ?? '').toString().trim();
        final bool needsRoomFix = rawKelas != 'Kelas X' ||
            _isLegacyClassXRoom(rawRuangan) ||
            _isLegacyClassXRoom(rawRuang);
        if (needsRoomFix) {
          batch.update(sDoc.reference, <String, dynamic>{
            'kelas': 'Kelas X',
            'tingkat': 'X',
            'ruangan': 'Ruang X',
            'ruang': 'Ruang X',
            'updated_at': FieldValue.serverTimestamp(),
          });
          batchOps++;
          renamedScheduleXACount++;
          if (batchOps >= _maxBatchOperations) await flushBatch();
        }
      }
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> sDoc
        in schedulesSnap.docs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String rawKelas = (sData['kelas'] ?? '').toString().trim();

      if (_isClassXSplitA(rawKelas)) {
        final String sig = _scheduleSlotSignature(sData);
        if (existingClassXSlots.contains(sig)) {
          batch.delete(sDoc.reference);
          batchOps++;
          deletedScheduleXBCCount++;
        } else {
          existingClassXSlots.add(sig);
          batch.update(sDoc.reference, <String, dynamic>{
            'kelas': 'Kelas X',
            'tingkat': 'X',
            'ruangan': 'Ruang X',
            'ruang': 'Ruang X',
            'updated_at': FieldValue.serverTimestamp(),
          });
          batchOps++;
          renamedScheduleXACount++;
        }
        if (batchOps >= _maxBatchOperations) await flushBatch();
      } else if (_isClassXSplitBOrC(rawKelas)) {
        batch.delete(sDoc.reference);
        batchOps++;
        deletedScheduleXBCCount++;
        if (batchOps >= _maxBatchOperations) await flushBatch();
      }
    }

    await flushBatch();

    final ClassXConsolidationResult result = ClassXConsolidationResult(
      migratedUserClassCount: migratedUserClassCount,
      migratedWaliKelasCount: migratedWaliKelasCount,
      clearedExtraWaliKelasCount: clearedExtraWaliKelasCount,
      renamedScheduleXACount: renamedScheduleXACount,
      deletedScheduleXBCCount: deletedScheduleXBCCount,
      cleanedClassesDocCount: cleanedClassesDocCount,
    );

    if (recordAuditLog && result.hadAnyChanges) {
      try {
        await db.collection('audit_logs').add(<String, dynamic>{
          'action':
              'Normalisasi Tingkat X (1 Rombel Kelas X): '
              '$migratedUserClassCount akun pengguna, '
              '$migratedWaliKelasCount wali kelas, '
              '$renamedScheduleXACount jadwal X-A -> Kelas X, '
              '$deletedScheduleXBCCount jadwal X-B/X-C dihapus',
          'actor_name': actorName.trim().isNotEmpty ? actorName.trim() : 'Admin',
          'actor_role': 'Administrator',
          'category': 'Migrasi Sistem',
          'badge': 'Kelas X',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (_) {}
    }

    return result;
  }

  /// Mensimulasikan hasil sinkronisasi 19 guru, normalisasi Kelas X, & penautan jadwal di memori (dry-run)
  /// tanpa menulis apapun ke Firestore atau Firebase Auth.
  static OfficialSyncPreview evaluateSyncPreview({
    required Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs,
    required Iterable<QueryDocumentSnapshot<Map<String, dynamic>>>
        allScheduleDocs,
    required bool overwriteExisting,
  }) {
    final List<_ExistingTeacherRecord> existingGurus =
        _extractExistingGuruRecords(allUserDocs);

    int legacyClassXUserCount = 0;
    int legacyClassXWaliCount = 0;
    for (final QueryDocumentSnapshot<Map<String, dynamic>> uDoc in allUserDocs) {
      final Map<String, dynamic> uData = uDoc.data();
      final String rawKelas =
          (uData['kelas'] ?? uData['className'] ?? uData['class'] ?? '')
              .toString()
              .trim();
      if (ClassService.isLegacySplitClassX(rawKelas)) {
        legacyClassXUserCount++;
      }
      final String role = (uData['role'] ?? '').toString().trim().toLowerCase();
      if (role == 'guru') {
        final String rawWali =
            (uData['wali_kelas'] ?? uData['waliKelas'] ?? '').toString().trim();
        if (ClassService.isLegacySplitClassX(rawWali)) {
          legacyClassXWaliCount++;
        }
      }
    }

    final List<MatchedExistingTeacher> existingTeachers =
        <MatchedExistingTeacher>[];
    final List<MasterTeacherData> newTeachers = <MasterTeacherData>[];
    final Set<String> matchedUids = <String>{};
    final Map<String, String> existingUidByOfficialName = <String, String>{};

    for (final MasterTeacherData master in masterTeachers) {
      final _ExistingTeacherRecord? matched =
          _matchMasterToExisting(master, existingGurus, matchedUids);
      if (matched != null) {
        matchedUids.add(matched.uid);
        existingUidByOfficialName[master.namaLengkap] = matched.uid;
        existingTeachers.add(
          MatchedExistingTeacher(
            master: master,
            uid: matched.uid,
            currentName:
                matched.rawName.isNotEmpty ? matched.rawName : master.namaLengkap,
            currentEmail: matched.emailLower,
            needsProfileStandardization:
                _needsExistingTeacherProfileUpdate(matched.data, master),
          ),
        );
      } else {
        newTeachers.add(master);
      }
    }

    // Identifikasi slot `Kelas X` eksisting agar simulasi jadwal pasca-normalisasi tepat 131 sesi
    final Set<String> existingClassXSlots = <String>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in allScheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String rawKelas = (data['kelas'] ?? '').toString().trim();
      if (ClassService.normalizeClassName(rawKelas) == 'x') {
        existingClassXSlots.add(_scheduleSlotSignature(data));
      }
    }
    final Set<String> claimedXASlots = <String>{...existingClassXSlots};

    int totalSchedulesInDb = 0;
    int regulerToLinkCount = 0;
    int mapelPilihanToLinkCount = 0;
    int regulerAlreadyExactCount = 0;
    int mapelPilihanAlreadyExactCount = 0;
    int willFixReassignedCount = 0;
    int skippedExistingCount = 0;
    int unmappedScheduleCount = 0;
    int legacyClassXAScheduleCount = 0;
    int legacyClassXBCScheduleCount = 0;
    final Set<String> unmappedSubjects = <String>{};

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in allScheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String rawKelas = (data['kelas'] ?? '').toString().trim();

      if (_isClassXSplitBOrC(rawKelas)) {
        legacyClassXBCScheduleCount++;
        continue;
      }
      if (_isClassXSplitA(rawKelas)) {
        final String sig = _scheduleSlotSignature(data);
        if (claimedXASlots.contains(sig)) {
          legacyClassXBCScheduleCount++;
          continue;
        }
        claimedXASlots.add(sig);
        legacyClassXAScheduleCount++;
      }

      totalSchedulesInDb++;
      final String kategori = _extractScheduleCategory(data);
      final bool isMapil = kategori == 'Mapel Pilihan';
      final String rawMapel = _extractScheduleSubject(data);
      final String? officialTeacherName = resolveOfficialTeacherName(
        kategori: kategori,
        mapel: rawMapel,
      );

      if (officialTeacherName == null) {
        unmappedScheduleCount++;
        if (rawMapel.isNotEmpty) {
          unmappedSubjects.add(rawMapel);
        }
        continue;
      }

      final String existingUid =
          ScheduleAutoLinkService.extractScheduleGuruUid(data);
      final String? matchedExistingUid =
          existingUidByOfficialName[officialTeacherName];

      final bool alreadyExact = matchedExistingUid != null &&
          _isScheduleAlreadyExact(
            data,
            targetUid: matchedExistingUid,
            targetNamaLengkap: officialTeacherName,
          );

      if (alreadyExact) {
        if (isMapil) {
          mapelPilihanAlreadyExactCount++;
        } else {
          regulerAlreadyExactCount++;
        }
        continue;
      }

      if (existingUid.isNotEmpty && !overwriteExisting) {
        skippedExistingCount++;
        continue;
      }

      if (existingUid.isNotEmpty) {
        willFixReassignedCount++;
      }

      if (isMapil) {
        mapelPilihanToLinkCount++;
      } else {
        regulerToLinkCount++;
      }
    }

    final List<String> sortedUnmapped = unmappedSubjects.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return OfficialSyncPreview(
      existingTeachers: existingTeachers,
      newTeachers: newTeachers,
      totalSchedulesInDb: totalSchedulesInDb,
      regulerToLinkCount: regulerToLinkCount,
      mapelPilihanToLinkCount: mapelPilihanToLinkCount,
      regulerAlreadyExactCount: regulerAlreadyExactCount,
      mapelPilihanAlreadyExactCount: mapelPilihanAlreadyExactCount,
      willFixReassignedCount: willFixReassignedCount,
      skippedExistingCount: skippedExistingCount,
      unmappedScheduleCount: unmappedScheduleCount,
      unmappedSubjects: sortedUnmapped,
      legacyClassXUserCount: legacyClassXUserCount,
      legacyClassXWaliCount: legacyClassXWaliCount,
      legacyClassXAScheduleCount: legacyClassXAScheduleCount,
      legacyClassXBCScheduleCount: legacyClassXBCScheduleCount,
    );
  }

  /// Menjalankan sinkronisasi secara idempoten:
  /// - **Tahap A:** Sinkronisasi tepat 19 guru resmi (`users` + Firebase Auth tanpa double).
  /// - **Normalisasi Kelas X:** Menyatukan `Kelas X-A`/`X-B`/`X-C` menjadi `Kelas X` (`Ruang X`, 131 sesi).
  /// - **Tahap B:** Penautan otomatis seluruh dokumen `schedules` eksisting (chunk 400).
  static Future<OfficialSyncResult> executeOfficialSync({
    required bool overwriteExisting,
    required String actorName,
    ValueChanged<OfficialSyncProgress>? onProgress,
  }) async {
    final FirebaseFirestore db = FirebaseFirestore.instance;
    void emit(double fraction, String message) {
      onProgress?.call(
        OfficialSyncProgress(
          fraction: fraction.clamp(0.0, 1.0),
          message: message,
        ),
      );
    }

    emit(0.05, 'Membaca daftar akun guru yang sudah terdaftar...');
    final QuerySnapshot<Map<String, dynamic>> usersSnap =
        await db.collection('users').get();
    final List<_ExistingTeacherRecord> existingGurus =
        _extractExistingGuruRecords(usersSnap.docs);

    final Map<String, _ResolvedTeacherTarget> resolvedByOfficialName =
        <String, _ResolvedTeacherTarget>{};
    final Set<String> matchedUids = <String>{};
    final List<MasterTeacherData> missingTeachers = <MasterTeacherData>[];
    final List<String> createdTeacherNames = <String>[];
    final List<String> warnings = <String>[];

    int existingTeacherCount = 0;
    int standardizedTeacherCount = 0;

    WriteBatch teacherUpdateBatch = db.batch();
    int teacherBatchOps = 0;

    Future<void> flushTeacherBatch() async {
      if (teacherBatchOps == 0) return;
      await teacherUpdateBatch.commit();
      teacherUpdateBatch = db.batch();
      teacherBatchOps = 0;
    }

    // ==================== TAHAP A: SINKRONISASI 19 GURU ====================
    for (final MasterTeacherData master in masterTeachers) {
      final _ExistingTeacherRecord? matched =
          _matchMasterToExisting(master, existingGurus, matchedUids);
      if (matched != null) {
        matchedUids.add(matched.uid);
        existingTeacherCount++;
        resolvedByOfficialName[master.namaLengkap] = _ResolvedTeacherTarget(
          uid: matched.uid,
          namaLengkap: master.namaLengkap,
        );

        if (_needsExistingTeacherProfileUpdate(matched.data, master)) {
          final List<String> existingSubjects =
              _extractTeacherSubjects(matched.data);
          final List<String> mergedSubjects =
              _mergeOfficialSubjects(existingSubjects, master.bidang);
          final String subjectsJoined = mergedSubjects.join(', ');

          // Pertahankan uid, email, wali_kelas, dan NIP asli guru eksisting
          teacherUpdateBatch.update(matched.reference, <String, dynamic>{
            'nama': master.namaLengkap,
            'nama_lengkap': master.namaLengkap,
            'mata_pelajaran': subjectsJoined,
            'mapel': subjectsJoined,
            'mapel_ampu': mergedSubjects,
            'updated_at': FieldValue.serverTimestamp(),
          });
          teacherBatchOps++;
          standardizedTeacherCount++;
          if (teacherBatchOps >= _maxBatchOperations) {
            await flushTeacherBatch();
          }
        }
      } else {
        missingTeachers.add(master);
      }
    }

    await flushTeacherBatch();

    int createdTeacherCount = 0;
    if (missingTeachers.isNotEmpty) {
      emit(0.14, 'Menyiapkan layanan pembuatan akun guru baru...');
      final FirebaseApp secondaryApp = await Firebase.initializeApp(
        name: 'VeloraTeacherSync_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final FirebaseAuth secondaryAuth =
          FirebaseAuth.instanceFor(app: secondaryApp);

      try {
        for (int i = 0; i < missingTeachers.length; i++) {
          final MasterTeacherData master = missingTeachers[i];
          final double stepFraction =
              0.16 + ((i + 1) / missingTeachers.length) * 0.44;
          emit(
            stepFraction,
            'Menambahkan guru ${i + 1}/${missingTeachers.length}: ${master.namaLengkap}',
          );

          String? newUid;
          try {
            final UserCredential cred =
                await secondaryAuth.createUserWithEmailAndPassword(
              email: master.email,
              password: defaultInitialPassword,
            );
            newUid = cred.user?.uid;
          } on FirebaseAuthException catch (e) {
            if (e.code == 'email-already-in-use') {
              try {
                final UserCredential recovered =
                    await secondaryAuth.signInWithEmailAndPassword(
                  email: master.email,
                  password: defaultInitialPassword,
                );
                newUid = recovered.user?.uid;
              } on FirebaseAuthException {
                warnings.add(
                  '${master.namaLengkap} (${master.email}): email sudah terdaftar di Firebase Auth dengan sandi berbeda.',
                );
                continue;
              }
            } else {
              warnings.add(
                '${master.namaLengkap}: gagal membuat akun Auth (${e.code}).',
              );
              continue;
            }
          } catch (e) {
            warnings.add(
              '${master.namaLengkap}: gagal membuat akun Auth ($e).',
            );
            continue;
          }

          if (newUid == null || newUid.trim().isEmpty) {
            warnings.add(
              '${master.namaLengkap}: UID akun Firebase Auth tidak ditemukan.',
            );
            continue;
          }

          final String subjectsJoined = master.bidang.join(', ');
          await db.collection('users').doc(newUid).set(<String, dynamic>{
            'uid': newUid,
            'nama': master.namaLengkap,
            'nama_lengkap': master.namaLengkap,
            'email': master.email,
            'role': 'guru',
            'status': 'aktif',
            'status_akun': 'Aktif',
            'mata_pelajaran': subjectsJoined,
            'mapel': subjectsJoined,
            'mapel_ampu': List<String>.from(master.bidang),
            'wali_kelas': '',
            'nip': '',
            'nisn_nip': '',
            'nis_nip': '',
            'created_at': FieldValue.serverTimestamp(),
            'updated_at': FieldValue.serverTimestamp(),
          });

          resolvedByOfficialName[master.namaLengkap] = _ResolvedTeacherTarget(
            uid: newUid,
            namaLengkap: master.namaLengkap,
          );
          createdTeacherCount++;
          createdTeacherNames.add(master.namaLengkap);
        }
      } finally {
        try {
          await secondaryAuth.signOut();
        } catch (_) {}
        try {
          await secondaryApp.delete();
        } catch (e) {
          debugPrint('SECONDARY APP CLEANUP WARNING: $e');
        }
      }
    }

    // ==================== NORMALISASI KELAS X (1 ROMBEL) ====================
    emit(0.64, 'Menyelaraskan struktur Kelas X (1 Rombel) di database...');
    final ClassXConsolidationResult classXResult =
        await consolidateLegacyClassXInFirestore(
      firestore: db,
      actorName: actorName,
      recordAuditLog: false,
    );

    // ==================== TAHAP B: TAUTKAN SELURUH JADWAL EKSISTING ====================
    emit(0.72, 'Membaca seluruh sesi jadwal eksisting...');
    final QuerySnapshot<Map<String, dynamic>> schedulesSnap =
        await db.collection('schedules').get();

    WriteBatch scheduleBatch = db.batch();
    int scheduleBatchOps = 0;

    Future<void> flushScheduleBatch() async {
      if (scheduleBatchOps == 0) return;
      await scheduleBatch.commit();
      scheduleBatch = db.batch();
      scheduleBatchOps = 0;
    }

    int linkedScheduleCount = 0;
    int alreadyExactScheduleCount = 0;
    int regulerLinkedTotal = 0;
    int mapelPilihanLinkedTotal = 0;
    int skippedScheduleCount = 0;

    emit(
      0.80,
      'Menautkan ${schedulesSnap.docs.length} sesi jadwal ke 19 guru resmi...',
    );

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in schedulesSnap.docs) {
      final Map<String, dynamic> data = doc.data();
      final String kategori = _extractScheduleCategory(data);
      final bool isMapil = kategori == 'Mapel Pilihan';
      final String rawMapel = _extractScheduleSubject(data);

      final String? officialTeacherName = resolveOfficialTeacherName(
        kategori: kategori,
        mapel: rawMapel,
      );
      if (officialTeacherName == null) {
        skippedScheduleCount++;
        continue;
      }

      final _ResolvedTeacherTarget? target =
          resolvedByOfficialName[officialTeacherName];
      if (target == null) {
        skippedScheduleCount++;
        continue;
      }

      final bool alreadyExact = _isScheduleAlreadyExact(
        data,
        targetUid: target.uid,
        targetNamaLengkap: target.namaLengkap,
      );
      if (alreadyExact) {
        alreadyExactScheduleCount++;
        if (isMapil) {
          mapelPilihanLinkedTotal++;
        } else {
          regulerLinkedTotal++;
        }
        continue;
      }

      final String existingUid =
          ScheduleAutoLinkService.extractScheduleGuruUid(data);
      if (existingUid.isNotEmpty && !overwriteExisting) {
        skippedScheduleCount++;
        continue;
      }

      scheduleBatch.update(doc.reference, <String, dynamic>{
        'guru_uid': target.uid,
        'guruId': target.uid,
        'guru_id': target.uid,
        'guru_nama': target.namaLengkap,
        'guruName': target.namaLengkap,
        'nama_guru': target.namaLengkap,
        'guru': target.namaLengkap,
        'kode_guru': FieldValue.delete(),
        'updated_at': FieldValue.serverTimestamp(),
      });
      scheduleBatchOps++;
      linkedScheduleCount++;
      if (isMapil) {
        mapelPilihanLinkedTotal++;
      } else {
        regulerLinkedTotal++;
      }

      if (scheduleBatchOps >= _maxBatchOperations) {
        await flushScheduleBatch();
      }
    }

    emit(0.90, 'Menyimpan hasil penautan jadwal ke database...');
    await flushScheduleBatch();

    emit(0.96, 'Mencatat log audit sinkronisasi...');
    try {
      final String classXNote = classXResult.hadAnyChanges
          ? ' • Normalisasi Kelas X: ${classXResult.migratedUserClassCount} pengguna, '
              '${classXResult.renamedScheduleXACount} jadwal X-A -> Kelas X, '
              '${classXResult.deletedScheduleXBCCount} jadwal ganda dihapus'
          : '';
      await db.collection('audit_logs').add(<String, dynamic>{
        'action':
            'Sinkronisasi 19 guru resmi: $createdTeacherCount guru baru, $existingTeacherCount eksisting, '
            '$linkedScheduleCount sesi ditautkan ($alreadyExactScheduleCount sudah sesuai)$classXNote',
        'actor_name': actorName.trim().isNotEmpty ? actorName.trim() : 'Admin',
        'actor_role': 'Administrator',
        'category': 'Kelola Jadwal',
        'badge': 'Sinkron Guru',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    emit(1.0, 'Sinkronisasi selesai.');
    return OfficialSyncResult(
      createdTeacherCount: createdTeacherCount,
      existingTeacherCount: existingTeacherCount,
      standardizedTeacherCount: standardizedTeacherCount,
      linkedScheduleCount: linkedScheduleCount,
      alreadyExactScheduleCount: alreadyExactScheduleCount,
      regulerLinkedTotal: regulerLinkedTotal,
      mapelPilihanLinkedTotal: mapelPilihanLinkedTotal,
      skippedScheduleCount: skippedScheduleCount,
      createdTeacherNames: createdTeacherNames,
      warnings: warnings,
      classXConsolidation: classXResult,
    );
  }
}

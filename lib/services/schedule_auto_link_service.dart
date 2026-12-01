import 'package:cloud_firestore/cloud_firestore.dart';
import '../data/repositories/class_service.dart';

/// Status hasil klasifikasi *dry-run* Tautkan Guru Otomatis (Safe Auto-Assign).
enum AutoLinkStatus {
  /// Tepat 1 guru aktif cocok dan bebas bentrok jam.
  ready,

  /// Tepat 1 guru aktif cocok, tetapi bentrok jam dengan jadwal lain di hari sama.
  conflict,

  /// Terdapat >= 2 guru aktif dengan bidang utama cocok (perlu dipilih manual).
  ambiguous,

  /// Tidak ada guru aktif dengan bidang utama yang cocok.
  unmatched,
}

/// Representasi ringkas guru aktif yang diekstrak aman dari koleksi `users`.
class AutoLinkTeacherCandidate {
  final String uid;
  final String name;
  final List<String> rawSubjects;
  final Set<String> normalizedSubjects;

  const AutoLinkTeacherCandidate({
    required this.uid,
    required this.name,
    required this.rawSubjects,
    required this.normalizedSubjects,
  });
}

/// Representasi 1 baris hasil evaluasi *dry-run* untuk 1 sesi jadwal kosong.
class AutoLinkItem {
  final String docId;
  final String kelas;
  final String hari;
  final String jamMulai;
  final String jamSelesai;
  final String timeRangeWita;
  final String mapel;
  final String ruangan;
  final AutoLinkStatus status;
  final AutoLinkTeacherCandidate? matchedTeacher;
  final List<AutoLinkTeacherCandidate> candidateTeachers;
  final String reason;

  const AutoLinkItem({
    required this.docId,
    required this.kelas,
    required this.hari,
    required this.jamMulai,
    required this.jamSelesai,
    required this.timeRangeWita,
    required this.mapel,
    required this.ruangan,
    required this.status,
    this.matchedTeacher,
    this.candidateTeachers = const <AutoLinkTeacherCandidate>[],
    this.reason = '',
  });
}

/// Hasil lengkap simulasi *dry-run* (di memori, belum menulis ke Firestore).
class AutoLinkDryRunResult {
  final String? scopeClassName;
  final int totalSchedulesInScope;
  final int alreadyAssignedCount;
  final List<AutoLinkItem> readyItems;
  final List<AutoLinkItem> ambiguousItems;
  final List<AutoLinkItem> conflictItems;
  final List<AutoLinkItem> unmatchedItems;

  const AutoLinkDryRunResult({
    required this.scopeClassName,
    required this.totalSchedulesInScope,
    required this.alreadyAssignedCount,
    required this.readyItems,
    required this.ambiguousItems,
    required this.conflictItems,
    required this.unmatchedItems,
  });

  int get totalUnassignedInScope =>
      readyItems.length +
      ambiguousItems.length +
      conflictItems.length +
      unmatchedItems.length;

  int get totalSkipped =>
      ambiguousItems.length + conflictItems.length + unmatchedItems.length;
}

class _OccupiedTimeSlot {
  final String dayLower;
  final int startMin;
  final int endMin;
  final String kelas;
  final String mapel;
  final String timeRangeWita;

  const _OccupiedTimeSlot({
    required this.dayLower,
    required this.startMin,
    required this.endMin,
    required this.kelas,
    required this.mapel,
    required this.timeRangeWita,
  });
}

/// Mesin pencocokan deterministik **Tautkan Guru Otomatis (Safe Auto-Assign)**
/// untuk jadwal pelajaran VELORA (SMA Negeri 2 Tondano).
///
/// Prinsip keamanan:
/// - **Zero partial matching (`contains`):** hanya memakai `==` pada hasil
///   [normalizeSubject] dengan peta alias resmi 1-ke-1.
/// - **Zero overwrite:** jadwal yang sudah memiliki `guru_uid` tidak pernah disentuh.
/// - **Anti-bentrok lintas kelas:** memeriksa jadwal guru di seluruh kelas (baik
///   yang sudah tersimpan di Firestore maupun yang baru diantrekan `ready`).
/// - **Zero tebakan acak:** bila >= 2 guru cocok, ditandai `ambiguous` untuk dipilih manual.
class ScheduleAutoLinkService {
  ScheduleAutoLinkService._();

  static const int _maxBatchOperations = 400;

  /// Peta alias resmi 1-ke-1 yang pasti merujuk pada mata pelajaran yang sama.
  ///
  /// Catatan keamanan:
  /// - `"seni"` TIDAK dipetakan longgar.
  /// - `"bahasa indonesia"`, `"bahasa inggris"`, `"bahasa jepang"`, `"bahasa jerman"`
  ///   tetap terpisah ketat.
  /// - `"matematika"` dan `"matematika tingkat lanjut"` tetap terpisah ketat.
  /// - `"informatika"` dan `"koding"` tetap terpisah ketat.
  static const Map<String, String> _officialSubjectAliases = <String, String>{
    'tik': 'informatika',
    'teknologi informasi dan komunikasi': 'informatika',
    'pkn': 'pendidikan pancasila',
    'ppkn': 'pendidikan pancasila',
    'pendidikan pancasila dan kewarganegaraan': 'pendidikan pancasila',
    'pjok': 'pendidikan jasmani, olahraga, dan kesehatan',
    'penjas': 'pendidikan jasmani, olahraga, dan kesehatan',
    'penjasorkes': 'pendidikan jasmani, olahraga, dan kesehatan',
    'pendidikan jasmani olahraga dan kesehatan':
        'pendidikan jasmani, olahraga, dan kesehatan',
    'pendidikan jasmani, olahraga, dan kesehatan':
        'pendidikan jasmani, olahraga, dan kesehatan',
    'b. indonesia': 'bahasa indonesia',
    'b.indonesia': 'bahasa indonesia',
    'bahasa indo': 'bahasa indonesia',
    'b indo': 'bahasa indonesia',
    'bindo': 'bahasa indonesia',
    'b. inggris': 'bahasa inggris',
    'b.inggris': 'bahasa inggris',
    'bahasa ing': 'bahasa inggris',
    'bing': 'bahasa inggris',
    'b. jepang': 'bahasa jepang',
    'b.jepang': 'bahasa jepang',
    'b. jerman': 'bahasa jerman',
    'b.jerman': 'bahasa jerman',
    'mtk': 'matematika',
    'matematika wajib': 'matematika',
    'matematika peminatan': 'matematika tingkat lanjut',
    'mtk tingkat lanjut': 'matematika tingkat lanjut',
    'matematika tl': 'matematika tingkat lanjut',
    'pai': 'pendidikan agama',
    'pak': 'pendidikan agama',
    'pabp': 'pendidikan agama',
    'pendidikan agama dan budi pekerti': 'pendidikan agama',
    'pkwu': 'prakarya',
    'prakarya dan kewirausahaan': 'prakarya',
    'sbd': 'seni budaya',
    'sbk': 'seni budaya',
  };

  /// Menormalisasi nama mata pelajaran secara ketat tanpa pencocokan parsial:
  /// huruf kecil -> `trim()` -> rapikan spasi berlebih -> hapus awalan `"guru "`
  /// -> petakan hanya alias resmi 1-ke-1.
  static String normalizeSubject(String raw) {
    String clean = raw.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty || clean == '-') return '';
    clean = clean.replaceFirst(RegExp(r'^guru\s+'), '').trim();
    if (clean.isEmpty || clean == '-') return '';
    return _officialSubjectAliases[clean] ?? clean;
  }

  /// Mengekstrak `guru_uid` jadwal secara aman (mengabaikan string kosong `""`).
  static String extractScheduleGuruUid(Map<String, dynamic> data) {
    for (final String key in const <String>['guru_uid', 'guruId', 'guru_id']) {
      final String val = (data[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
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

  static int? _parseHHmmToMinutes(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return null;
    final int? h = int.tryParse(m.group(1) ?? '');
    final int? min = int.tryParse(m.group(2) ?? '');
    if (h == null || min == null) return null;
    return (h * 60) + min;
  }

  static String _cleanClock(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) {
      return raw
          .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
          .trim();
    }
    final String h = (m.group(1) ?? '00').padLeft(2, '0');
    final String min = (m.group(2) ?? '00').padLeft(2, '0');
    return '$h:$min';
  }

  static ({String startStr, String endStr, int? startMin, int? endMin, String rangeWita})
      _extractTimeInfo(Map<String, dynamic> data) {
    String startRaw = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            '')
        .toString()
        .trim();
    String endRaw = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .trim();
    final String combinedWaktu = (data['waktu'] ?? '').toString().trim();

    if ((startRaw.isEmpty || endRaw.isEmpty) && combinedWaktu.isNotEmpty) {
      final List<RegExpMatch> matches =
          RegExp(r'(\d{1,2}[:.]\d{2})').allMatches(combinedWaktu).toList();
      if (startRaw.isEmpty && matches.isNotEmpty) {
        startRaw = matches.first.group(1) ?? '';
      }
      if (endRaw.isEmpty && matches.length >= 2) {
        endRaw = matches[1].group(1) ?? '';
      }
    }

    final String cleanStart = _cleanClock(startRaw);
    final String cleanEnd = _cleanClock(endRaw);
    final int? startMin = _parseHHmmToMinutes(cleanStart);
    final int? endMin = _parseHHmmToMinutes(cleanEnd);
    final String rangeWita = (cleanStart.isNotEmpty && cleanEnd.isNotEmpty)
        ? '$cleanStart - $cleanEnd WITA'
        : (combinedWaktu.isNotEmpty ? combinedWaktu : '-');

    return (
      startStr: cleanStart,
      endStr: cleanEnd,
      startMin: startMin,
      endMin: endMin,
      rangeWita: rangeWita,
    );
  }

  static int _daySortOrder(String rawDay) {
    switch (rawDay.trim().toLowerCase()) {
      case 'senin':
        return 1;
      case 'selasa':
        return 2;
      case 'rabu':
        return 3;
      case 'kamis':
        return 4;
      case 'jumat':
      case "jum'at":
        return 5;
      case 'sabtu':
        return 6;
      case 'minggu':
        return 7;
      default:
        return 99;
    }
  }

  /// Mengekstrak daftar seluruh akun guru berstatus **Aktif** beserta bidang mapelnya
  /// dari dokumen koleksi `users` (mendukung `String` maupun `List` secara aman).
  static List<AutoLinkTeacherCandidate> extractActiveTeachers(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> userDocs,
  ) {
    final List<AutoLinkTeacherCandidate> activeTeachers =
        <AutoLinkTeacherCandidate>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in userDocs) {
      final Map<String, dynamic> data = doc.data();
      final String role = (data['role'] ?? '').toString().trim().toLowerCase();
      if (role != 'guru') continue;

      final String status = (data['status_akun'] ?? data['status'] ?? 'Aktif')
          .toString()
          .trim()
          .toLowerCase();
      if (status == 'nonaktif' ||
          status == 'non-aktif' ||
          status == 'tidak aktif' ||
          status == 'lulus') {
        continue;
      }

      final String rawName =
          (data['nama_lengkap'] ?? data['nama'] ?? data['name'] ?? '')
              .toString()
              .trim();
      final String emailFallback =
          (data['email'] ?? '').toString().split('@').first.trim();
      final String displayName = rawName.isNotEmpty
          ? rawName
          : (emailFallback.isNotEmpty
              ? emailFallback[0].toUpperCase() + emailFallback.substring(1)
              : 'Guru');

      final List<String> rawSubjects = <String>[];
      final Set<String> normalizedSubjects = <String>{};

      void addSubjectValue(dynamic rawVal) {
        if (rawVal == null) return;
        if (rawVal is Iterable) {
          for (final dynamic item in rawVal) {
            addSubjectValue(item);
          }
          return;
        }
        final String text = rawVal.toString().trim();
        if (text.isEmpty || text == '-') return;
        for (final String part in text.split(',')) {
          final String trimmed = part.trim();
          if (trimmed.isEmpty || trimmed == '-') continue;
          final String norm = normalizeSubject(trimmed);
          if (norm.isNotEmpty && normalizedSubjects.add(norm)) {
            rawSubjects.add(trimmed);
          }
        }
      }

      addSubjectValue(data['mapel_ampu']);
      addSubjectValue(data['mata_pelajaran']);
      addSubjectValue(data['mapel']);

      activeTeachers.add(
        AutoLinkTeacherCandidate(
          uid: doc.id,
          name: displayName,
          rawSubjects: rawSubjects,
          normalizedSubjects: normalizedSubjects,
        ),
      );
    }

    activeTeachers.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return activeTeachers;
  }

  /// Menjalankan simulasi *dry-run* di memori tanpa menyentuh Firestore.
  ///
  /// - [allScheduleDocs]: seluruh dokumen dari koleksi `schedules` (wajib utuh lintas kelas
  ///   agar deteksi bentrok jam guru di kelas lain 100% akurat).
  /// - [activeTeachers]: daftar guru aktif hasil [extractActiveTeachers].
  /// - [scopeClassName]: isi nama kelas (mis. `"Kelas X-A"`) untuk cakupan kelas aktif,
  ///   atau `null` / `""` untuk cakupan **Semua Kelas**.
  static AutoLinkDryRunResult evaluateDryRun({
    required Iterable<QueryDocumentSnapshot<Map<String, dynamic>>>
        allScheduleDocs,
    required List<AutoLinkTeacherCandidate> activeTeachers,
    String? scopeClassName,
  }) {
    final String cleanScopeClass = (scopeClassName ?? '').trim();
    final String normScopeClass = cleanScopeClass.isNotEmpty
        ? ClassService.normalizeClassName(cleanScopeClass)
        : '';

    // 1. Petakan seluruh slot jam yang SUDAH TERISI oleh setiap guru di seluruh kelas
    final Map<String, List<_OccupiedTimeSlot>> occupiedByTeacher =
        <String, List<_OccupiedTimeSlot>>{};

    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
        unassignedTargets = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    int totalSchedulesInScope = 0;
    int alreadyAssignedCount = 0;

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in allScheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      final String normDocClass = ClassService.normalizeClassName(docClass);
      final bool inScope =
          normScopeClass.isEmpty || normDocClass == normScopeClass;
      if (inScope) {
        totalSchedulesInScope++;
      }

      final String existingUid = extractScheduleGuruUid(data);
      if (existingUid.isNotEmpty) {
        if (inScope) {
          alreadyAssignedCount++;
        }
        final String dayLower =
            (data['hari'] ?? '').toString().trim().toLowerCase();
        final timeInfo = _extractTimeInfo(data);
        if (dayLower.isNotEmpty &&
            timeInfo.startMin != null &&
            timeInfo.endMin != null &&
            timeInfo.startMin! < timeInfo.endMin!) {
          occupiedByTeacher
              .putIfAbsent(existingUid, () => <_OccupiedTimeSlot>[])
              .add(
                _OccupiedTimeSlot(
                  dayLower: dayLower,
                  startMin: timeInfo.startMin!,
                  endMin: timeInfo.endMin!,
                  kelas: docClass.isNotEmpty ? docClass : '-',
                  mapel: _extractScheduleSubject(data),
                  timeRangeWita: timeInfo.rangeWita,
                ),
              );
        }
        continue;
      }

      if (inScope) {
        unassignedTargets.add(doc);
      }
    }

    // 2. Urutkan target secara deterministik (Kelas -> Hari -> Jam Mulai -> Mapel -> DocID)
    unassignedTargets.sort((a, b) {
      final Map<String, dynamic> da = a.data();
      final Map<String, dynamic> db = b.data();
      final int classCmp = ClassService.compareClassNames(
        (da['kelas'] ?? '').toString(),
        (db['kelas'] ?? '').toString(),
      );
      if (classCmp != 0) return classCmp;

      final int dayCmp = _daySortOrder((da['hari'] ?? '').toString())
          .compareTo(_daySortOrder((db['hari'] ?? '').toString()));
      if (dayCmp != 0) return dayCmp;

      final int startA = _extractTimeInfo(da).startMin ?? 9999;
      final int startB = _extractTimeInfo(db).startMin ?? 9999;
      final int timeCmp = startA.compareTo(startB);
      if (timeCmp != 0) return timeCmp;

      final int mapelCmp = _extractScheduleSubject(da)
          .toLowerCase()
          .compareTo(_extractScheduleSubject(db).toLowerCase());
      if (mapelCmp != 0) return mapelCmp;

      return a.id.compareTo(b.id);
    });

    final List<AutoLinkItem> readyItems = <AutoLinkItem>[];
    final List<AutoLinkItem> ambiguousItems = <AutoLinkItem>[];
    final List<AutoLinkItem> conflictItems = <AutoLinkItem>[];
    final List<AutoLinkItem> unmatchedItems = <AutoLinkItem>[];

    // 3. Evaluasi tiap jadwal kosong berdasarkan aturan ketat 4 status
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in unassignedTargets) {
      final Map<String, dynamic> data = doc.data();
      final String kelas = (data['kelas'] ?? '-').toString().trim();
      final String hari = (data['hari'] ?? '-').toString().trim();
      final String dayLower = hari.toLowerCase();
      final String mapel = _extractScheduleSubject(data);
      final String ruangan =
          (data['ruangan'] ?? data['ruang'] ?? '').toString().trim();
      final timeInfo = _extractTimeInfo(data);
      final String normMapel = normalizeSubject(mapel);

      // Pencocokan tepat (`==`) via Set.contains pada string ternormalisasi (ZERO partial contains)
      final List<AutoLinkTeacherCandidate> matches = normMapel.isEmpty
          ? const <AutoLinkTeacherCandidate>[]
          : activeTeachers
              .where((t) => t.normalizedSubjects.contains(normMapel))
              .toList();

      if (matches.isEmpty) {
        unmatchedItems.add(
          AutoLinkItem(
            docId: doc.id,
            kelas: kelas,
            hari: hari,
            jamMulai: timeInfo.startStr,
            jamSelesai: timeInfo.endStr,
            timeRangeWita: timeInfo.rangeWita,
            mapel: mapel.isNotEmpty ? mapel : 'Mata Pelajaran',
            ruangan: ruangan,
            status: AutoLinkStatus.unmatched,
            reason:
                'Belum ada guru aktif dengan bidang utama "${mapel.isNotEmpty ? mapel : '-'}".',
          ),
        );
        continue;
      }

      if (matches.length >= 2) {
        final String candidateNames = matches.map((t) => t.name).join(', ');
        ambiguousItems.add(
          AutoLinkItem(
            docId: doc.id,
            kelas: kelas,
            hari: hari,
            jamMulai: timeInfo.startStr,
            jamSelesai: timeInfo.endStr,
            timeRangeWita: timeInfo.rangeWita,
            mapel: mapel,
            ruangan: ruangan,
            status: AutoLinkStatus.ambiguous,
            candidateTeachers: matches,
            reason: 'Terdapat ${matches.length} kandidat: $candidateNames.',
          ),
        );
        continue;
      }

      // Tepat 1 guru cocok -> cek bentrok jam terhadap seluruh slot guru tersebut
      final AutoLinkTeacherCandidate teacher = matches.first;
      final List<_OccupiedTimeSlot> teacherSlots =
          occupiedByTeacher[teacher.uid] ?? const <_OccupiedTimeSlot>[];

      _OccupiedTimeSlot? collidingSlot;
      if (dayLower.isNotEmpty &&
          timeInfo.startMin != null &&
          timeInfo.endMin != null &&
          timeInfo.startMin! < timeInfo.endMin!) {
        for (final _OccupiedTimeSlot existing in teacherSlots) {
          if (existing.dayLower != dayLower) continue;
          final bool overlaps = timeInfo.startMin! < existing.endMin &&
              existing.startMin < timeInfo.endMin!;
          if (overlaps) {
            collidingSlot = existing;
            break;
          }
        }
      }

      if (collidingSlot != null) {
        conflictItems.add(
          AutoLinkItem(
            docId: doc.id,
            kelas: kelas,
            hari: hari,
            jamMulai: timeInfo.startStr,
            jamSelesai: timeInfo.endStr,
            timeRangeWita: timeInfo.rangeWita,
            mapel: mapel,
            ruangan: ruangan,
            status: AutoLinkStatus.conflict,
            matchedTeacher: teacher,
            reason:
                '${teacher.name} bentrok jadwal di ${collidingSlot.kelas} (${collidingSlot.timeRangeWita}).',
          ),
        );
        continue;
      }

      // Lolos semua penjagaan -> tandai `ready` dan langsung kunci slotnya di memori
      readyItems.add(
        AutoLinkItem(
          docId: doc.id,
          kelas: kelas,
          hari: hari,
          jamMulai: timeInfo.startStr,
          jamSelesai: timeInfo.endStr,
          timeRangeWita: timeInfo.rangeWita,
          mapel: mapel,
          ruangan: ruangan,
          status: AutoLinkStatus.ready,
          matchedTeacher: teacher,
          reason: 'Sesuai bidang utama & bebas bentrok jam.',
        ),
      );

      if (dayLower.isNotEmpty &&
          timeInfo.startMin != null &&
          timeInfo.endMin != null &&
          timeInfo.startMin! < timeInfo.endMin!) {
        occupiedByTeacher
            .putIfAbsent(teacher.uid, () => <_OccupiedTimeSlot>[])
            .add(
              _OccupiedTimeSlot(
                dayLower: dayLower,
                startMin: timeInfo.startMin!,
                endMin: timeInfo.endMin!,
                kelas: kelas,
                mapel: mapel,
                timeRangeWita: timeInfo.rangeWita,
              ),
            );
      }
    }

    return AutoLinkDryRunResult(
      scopeClassName: cleanScopeClass.isNotEmpty ? cleanScopeClass : null,
      totalSchedulesInScope: totalSchedulesInScope,
      alreadyAssignedCount: alreadyAssignedCount,
      readyItems: readyItems,
      ambiguousItems: ambiguousItems,
      conflictItems: conflictItems,
      unmatchedItems: unmatchedItems,
    );
  }

  /// Menerapkan penautan guru ke Firestore menggunakan `WriteBatch` (dipecah per 400 operasi).
  ///
  /// Hanya memperbarui field identitas guru (`guru_uid`, `guru_nama`, serta alias baca
  /// standar VELORA tanpa `kode_guru`) tanpa mengubah hari, jam, ruang, kelas, maupun mapel.
  static Future<int> applyAssignments({
    required List<AutoLinkItem> selectedItems,
    String actorName = 'Admin',
    String? scopeLabel,
  }) async {
    final List<AutoLinkItem> validItems = selectedItems
        .where(
          (item) =>
              item.status == AutoLinkStatus.ready &&
              item.docId.trim().isNotEmpty &&
              item.matchedTeacher != null &&
              item.matchedTeacher!.uid.trim().isNotEmpty,
        )
        .toList();

    if (validItems.isEmpty) return 0;

    final FirebaseFirestore db = FirebaseFirestore.instance;
    WriteBatch batch = db.batch();
    int batchOps = 0;
    int appliedCount = 0;

    Future<void> flushBatch() async {
      if (batchOps == 0) return;
      await batch.commit();
      batch = db.batch();
      batchOps = 0;
    }

    for (final AutoLinkItem item in validItems) {
      final AutoLinkTeacherCandidate teacher = item.matchedTeacher!;
      final String uid = teacher.uid.trim();
      final String name = teacher.name.trim();

      batch.set(
        db.collection('schedules').doc(item.docId),
        <String, dynamic>{
          'guru_uid': uid,
          'guruId': uid,
          'guru_id': uid,
          'guru_nama': name,
          'guruName': name,
          'nama_guru': name,
          'guru': name,
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      batchOps++;
      appliedCount++;

      if (batchOps >= _maxBatchOperations) {
        await flushBatch();
      }
    }

    await flushBatch();

    try {
      final String scopeSuffix =
          (scopeLabel != null && scopeLabel.trim().isNotEmpty)
              ? ' ($scopeLabel)'
              : '';
      await db.collection('audit_logs').add(<String, dynamic>{
        'action':
            'Menautkan guru secara otomatis pada $appliedCount sesi jadwal$scopeSuffix',
        'actor_name': actorName,
        'actor_role': 'Administrator',
        'category': 'Kelola Data',
        'badge': 'Jadwal',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}

    return appliedCount;
  }
}

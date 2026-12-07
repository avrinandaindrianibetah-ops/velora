import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';

/// Model Jurnal Mengajar & Berita Acara Sesi KBM Guru.
class TeachingJournalEntry {
  final String id;
  final String sessionId;
  final String scheduleId;
  final String teacherUid;
  final String teacherName;
  final String className;
  final String subject;
  final String tanggalKey; // YYYY-MM-DD (WITA)
  final int pertemuanKe;
  final String materiPokok;
  final String ringkasanKegiatan;
  final String catatanKelas;
  final int hadirCount;
  final int izinCount;
  final int sakitCount;
  final int alpaCount;
  final DateTime? createdAt;

  const TeachingJournalEntry({
    required this.id,
    required this.sessionId,
    required this.scheduleId,
    required this.teacherUid,
    required this.teacherName,
    required this.className,
    required this.subject,
    required this.tanggalKey,
    required this.pertemuanKe,
    required this.materiPokok,
    required this.ringkasanKegiatan,
    required this.catatanKelas,
    required this.hadirCount,
    required this.izinCount,
    required this.sakitCount,
    required this.alpaCount,
    this.createdAt,
  });

  int get totalRecorded => hadirCount + izinCount + sakitCount + alpaCount;

  factory TeachingJournalEntry.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    DateTime? created;
    final dynamic rawTs = d['created_at'] ?? d['updated_at'];
    if (rawTs is Timestamp) created = rawTs.toDate();

    int asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse((v ?? '').toString()) ?? 0;
    }

    return TeachingJournalEntry(
      id: doc.id,
      sessionId: (d['session_id'] ?? '').toString().trim(),
      scheduleId: (d['schedule_id'] ?? '').toString().trim(),
      teacherUid: (d['teacher_uid'] ?? '').toString().trim(),
      teacherName: (d['teacher_name'] ?? 'Guru').toString().trim(),
      className: (d['kelas'] ?? '-').toString().trim(),
      subject: (d['mata_pelajaran'] ?? '-').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? AcademicCalendarService.todayWitaDateKey())
          .toString()
          .trim(),
      pertemuanKe: asInt(d['pertemuan_ke']).clamp(1, 999),
      materiPokok: (d['materi_pokok'] ?? '').toString().trim(),
      ringkasanKegiatan: (d['ringkasan_kegiatan'] ?? '').toString().trim(),
      catatanKelas: (d['catatan_kelas'] ?? '').toString().trim(),
      hadirCount: asInt(d['hadir_count']),
      izinCount: asInt(d['izin_count']),
      sakitCount: asInt(d['sakit_count']),
      alpaCount: asInt(d['alpa_count']),
      createdAt: created,
    );
  }

  Map<String, dynamic> toFirestore({bool isNew = false}) {
    return <String, dynamic>{
      'session_id': sessionId.trim(),
      'schedule_id': scheduleId.trim(),
      'teacher_uid': teacherUid.trim(),
      'teacher_name': teacherName.trim(),
      'kelas': className.trim(),
      'mata_pelajaran': subject.trim(),
      'tanggal_key': tanggalKey.trim(),
      'pertemuan_ke': pertemuanKe,
      'materi_pokok': materiPokok.trim(),
      'ringkasan_kegiatan': ringkasanKegiatan.trim(),
      'catatan_kelas': catatanKelas.trim(),
      'hadir_count': hadirCount,
      'izin_count': izinCount,
      'sakit_count': sakitCount,
      'alpa_count': alpaCount,
      if (isNew) 'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    };
  }
}

/// Layanan penyimpanan dan pembacaan Jurnal Mengajar Guru (`teaching_journals`).
class TeachingJournalService {
  TeachingJournalService._();

  static const String collectionName = 'teaching_journals';

  static Future<String> saveJournal(TeachingJournalEntry entry) async {
    final CollectionReference<Map<String, dynamic>> col =
        FirebaseFirestore.instance.collection(collectionName);
    if (entry.id.trim().isNotEmpty) {
      await col.doc(entry.id.trim()).set(
            entry.toFirestore(isNew: false),
            SetOptions(merge: true),
          );
      return entry.id.trim();
    }
    final DocumentReference<Map<String, dynamic>> ref =
        await col.add(entry.toFirestore(isNew: true));
    return ref.id;
  }

  static Future<void> deleteJournal(String id) async {
    if (id.trim().isEmpty) return;
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(id.trim())
        .delete();
  }

  static Stream<List<TeachingJournalEntry>> streamTeacherJournals(
    String teacherUid,
  ) {
    final String cleanUid = teacherUid.trim();
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('teacher_uid', isEqualTo: cleanUid)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final List<TeachingJournalEntry> list = snap.docs
          .map(TeachingJournalEntry.fromDoc)
          .toList()
        ..sort((a, b) {
          final int cmp = b.tanggalKey.compareTo(a.tanggalKey);
          if (cmp != 0) return cmp;
          return (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000));
        });
      return list;
    });
  }

  static Stream<List<TeachingJournalEntry>> streamAllJournals() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final List<TeachingJournalEntry> list = snap.docs
          .map(TeachingJournalEntry.fromDoc)
          .toList()
        ..sort((a, b) {
          final int cmp = b.tanggalKey.compareTo(a.tanggalKey);
          if (cmp != 0) return cmp;
          return (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000));
        });
      return list;
    });
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';
import 'gate_attendance_service.dart';
import 'student_id_card_service.dart';

/// Satu peserta yang hadir pada kegiatan Non-KBM / Ekstrakurikuler / Upacara.
class EventAttendeeEntry {
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String checkedInWita;

  const EventAttendeeEntry({
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.checkedInWita,
  });

  factory EventAttendeeEntry.fromMap(Map<String, dynamic> map) {
    return EventAttendeeEntry(
      studentUid: (map['student_uid'] ?? '').toString().trim(),
      studentName: (map['student_name'] ?? 'Siswa').toString().trim(),
      studentNisn: (map['student_nisn'] ?? '-').toString().trim(),
      studentClass: (map['kelas'] ?? '-').toString().trim(),
      checkedInWita: (map['checked_in_wita'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'student_uid': studentUid,
        'student_name': studentName,
        'student_nisn': studentNisn,
        'kelas': studentClass,
        'checked_in_wita': checkedInWita,
      };
}

/// Model Kegiatan Non-KBM / Upacara Bendera / Ekstrakurikuler (`school_events`).
class SchoolEventSession {
  final String id;
  final String title;
  final String category; // 'Upacara Bendera' | 'Ekstrakurikuler' | 'OSIS' | 'Rohani' | 'Lainnya'
  final String tanggalKey;
  final String location;
  final String organizerName;
  final bool isOpen;
  final List<EventAttendeeEntry> attendees;

  const SchoolEventSession({
    required this.id,
    required this.title,
    required this.category,
    required this.tanggalKey,
    required this.location,
    required this.organizerName,
    required this.isOpen,
    required this.attendees,
  });

  factory SchoolEventSession.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final List<EventAttendeeEntry> list = <EventAttendeeEntry>[];
    final dynamic rawAtt = d['attendees'];
    if (rawAtt is List) {
      for (final dynamic item in rawAtt) {
        if (item is Map) {
          list.add(EventAttendeeEntry.fromMap(Map<String, dynamic>.from(item)));
        }
      }
    }
    return SchoolEventSession(
      id: doc.id,
      title: (d['title'] ?? 'Kegiatan Sekolah').toString().trim(),
      category: (d['category'] ?? 'Ekstrakurikuler').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      location: (d['location'] ?? 'Lapangan SMA Negeri 2 Tondano')
          .toString()
          .trim(),
      organizerName: (d['organizer_name'] ?? 'Pembina').toString().trim(),
      isOpen: d['is_open'] != false,
      attendees: list,
    );
  }
}

/// Layanan Presensi Kegiatan Non-KBM, Upacara Bendera & Ekstrakurikuler berbasis QR Kartu Pelajar.
class SchoolEventAttendanceService {
  SchoolEventAttendanceService._();

  static const String collectionName = 'school_events';

  static const List<String> categories = <String>[
    'Upacara Bendera',
    'Ekstrakurikuler',
    'Pramuka Wajib',
    'Kegiatan OSIS / MPK',
    'Ibadah & Kerohanian',
    'Rapat / Kegiatan Khusus',
  ];

  static Future<String> createEvent({
    required String title,
    required String category,
    required String location,
    required String organizerName,
  }) async {
    final DocumentReference<Map<String, dynamic>> ref =
        await FirebaseFirestore.instance.collection(collectionName).add({
      'title': title.trim(),
      'category': category.trim(),
      'tanggal_key': AcademicCalendarService.todayWitaDateKey(),
      'location': location.trim(),
      'organizer_name': organizerName.trim(),
      'is_open': true,
      'attendees': <Map<String, dynamic>>[],
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// Mencatat kehadiran siswa ke sesi kegiatan dari hasil scan QR Kartu Pelajar Digital
  /// secara transaksional (aman dari race condition multi-petugas & menolak jika sesi sudah ditutup).
  static Future<({bool added, String message})> checkInViaStudentIdQr({
    required String eventId,
    required String rawQrPayload,
  }) async {
    final StudentIdQrVerificationResult ver =
        StudentIdCardService.verifyIdQrPayload(rawQrPayload);
    if (!ver.isValid || ver.data == null) {
      return (
        added: false,
        message: ver.errorMessage ?? 'QR Kartu Pelajar tidak valid.',
      );
    }

    final StudentIdCardPayload student = ver.data!;
    final FirebaseFirestore db = FirebaseFirestore.instance;
    final DocumentReference<Map<String, dynamic>> docRef =
        db.collection(collectionName).doc(eventId);

    return db.runTransaction<({bool added, String message})>((
      Transaction tx,
    ) async {
      final DocumentSnapshot<Map<String, dynamic>> snap = await tx.get(docRef);
      if (!snap.exists) {
        return (added: false, message: 'Sesi kegiatan tidak ditemukan.');
      }

      final SchoolEventSession session = SchoolEventSession.fromDoc(snap);
      if (!session.isOpen) {
        return (
          added: false,
          message:
              'Sesi "${session.title}" sudah ditutup. Buka kembali sesi untuk mencatat peserta.',
        );
      }

      final bool duplicate =
          session.attendees.any((a) => a.studentUid == student.uid);
      if (duplicate) {
        return (
          added: false,
          message: '${student.nama} (${student.kelas}) sudah tercatat hadir.',
        );
      }

      final String timeNow = GateAttendanceService.formatWitaTime(
        AcademicCalendarService.nowWita(),
        alreadyWita: true,
      );
      final EventAttendeeEntry newEntry = EventAttendeeEntry(
        studentUid: student.uid,
        studentName: student.nama,
        studentNisn: student.nisn,
        studentClass: student.kelas,
        checkedInWita: timeNow,
      );

      final List<Map<String, dynamic>> updated = <Map<String, dynamic>>[
        newEntry.toMap(),
        ...session.attendees.map((a) => a.toMap()),
      ];

      tx.set(
        docRef,
        <String, dynamic>{
          'attendees': updated,
          'updated_at': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      return (
        added: true,
        message:
            'Hadir dicatat: ${student.nama} (${student.kelas}) • $timeNow WITA',
      );
    });
  }

  static Future<void> toggleEventOpen(String eventId, bool nextOpen) async {
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(eventId)
        .set(<String, dynamic>{
      'is_open': nextOpen,
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  static Stream<List<SchoolEventSession>> streamAllEvents() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<SchoolEventSession> list =
          snap.docs.map(SchoolEventSession.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }
}

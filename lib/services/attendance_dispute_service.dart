import 'package:cloud_firestore/cloud_firestore.dart';
import 'academic_calendar_service.dart';
import 'notification_service.dart';

class DisputeStatus {
  DisputeStatus._();

  static const String pending = 'Menunggu';
  static const String approved = 'Disetujui';
  static const String rejected = 'Ditolak';
}

/// Model Pengajuan Koreksi / Sanggahan Kehadiran Siswa (`attendance_disputes`).
class AttendanceDisputeRecord {
  final String id;
  final String attendanceDocId;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String subject;
  final String tanggalKey;
  final String currentStatus; // 'Alpa' | 'Terlambat'
  final String requestedStatus; // 'Hadir' | 'Izin' | 'Sakit'
  final String reason;
  final String status;
  final String reviewerName;
  final String reviewerNote;

  const AttendanceDisputeRecord({
    required this.id,
    required this.attendanceDocId,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.subject,
    required this.tanggalKey,
    required this.currentStatus,
    required this.requestedStatus,
    required this.reason,
    required this.status,
    this.reviewerName = '',
    this.reviewerNote = '',
  });

  factory AttendanceDisputeRecord.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    return AttendanceDisputeRecord(
      id: doc.id,
      attendanceDocId: (d['attendance_doc_id'] ?? '').toString().trim(),
      studentUid: (d['student_uid'] ?? '').toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentNisn: (d['student_nisn'] ?? '-').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      subject: (d['mata_pelajaran'] ?? '-').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      currentStatus: (d['current_status'] ?? 'Alpa').toString().trim(),
      requestedStatus: (d['requested_status'] ?? 'Hadir').toString().trim(),
      reason: (d['reason'] ?? '').toString().trim(),
      status: (d['status'] ?? DisputeStatus.pending).toString().trim(),
      reviewerName: (d['reviewer_name'] ?? '').toString().trim(),
      reviewerNote: (d['reviewer_note'] ?? '').toString().trim(),
    );
  }
}

/// Layanan Pengajuan & Verifikasi Koreksi Kehadiran Siswa (Transparan & Teraudit).
class AttendanceDisputeService {
  AttendanceDisputeService._();

  static const String collectionName = 'attendance_disputes';

  static const List<String> allowedRequestedStatuses = <String>[
    'Hadir',
    'Izin',
    'Sakit',
  ];

  /// Validasi input sanggahan sebelum dikirim ke Firestore.
  static String? validateDisputeInput({
    required String subject,
    required String requestedStatus,
    required String reason,
  }) {
    if (subject.trim().length < 2) {
      return 'Mata pelajaran / sesi yang disanggah wajib diisi.';
    }
    if (!allowedRequestedStatuses.contains(requestedStatus.trim())) {
      return 'Status koreksi harus Hadir, Izin, atau Sakit.';
    }
    if (reason.trim().length < 8) {
      return 'Jelaskan kronologi / alasan koreksi minimal 8 karakter.';
    }
    return null;
  }

  static Future<String> submitDispute({
    String attendanceDocId = '',
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
    required String subject,
    required String tanggalKey,
    required String currentStatus,
    required String requestedStatus,
    required String reason,
  }) async {
    final DocumentReference<Map<String, dynamic>> ref =
        await FirebaseFirestore.instance.collection(collectionName).add({
      'attendance_doc_id': attendanceDocId.trim(),
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'student_nisn': studentNisn.trim(),
      'kelas': studentClass.trim(),
      'mata_pelajaran': subject.trim(),
      'tanggal_key': tanggalKey.trim().isEmpty
          ? AcademicCalendarService.todayWitaDateKey()
          : tanggalKey.trim(),
      'current_status': currentStatus.trim(),
      'requested_status': requestedStatus.trim(),
      'reason': reason.trim(),
      'status': DisputeStatus.pending,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  /// Menyetujui atau menolak sanggahan kehadiran. Bila disetujui, otomatis memperbarui
  /// dokumen `attendance_records` & `sessions/{id}/presensi/{uid}` terkait, mengirim notifikasi,
  /// dan mencatat `audit_logs`.
  static Future<void> resolveDispute({
    required AttendanceDisputeRecord dispute,
    required bool approve,
    required String reviewerName,
    String reviewerNote = '',
  }) async {
    final FirebaseFirestore db = FirebaseFirestore.instance;
    final WriteBatch batch = db.batch();

    final DocumentReference<Map<String, dynamic>> disputeRef =
        db.collection(collectionName).doc(dispute.id);
    batch.set(
      disputeRef,
      <String, dynamic>{
        'status': approve ? DisputeStatus.approved : DisputeStatus.rejected,
        'reviewer_name': reviewerName.trim(),
        'reviewer_note': reviewerNote.trim(),
        'resolved_at': FieldValue.serverTimestamp(),
        'updated_at': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    String resolvedAttDocId = dispute.attendanceDocId.trim();
    String linkedSessionId = '';

    if (approve) {
      if (resolvedAttDocId.isNotEmpty) {
        final DocumentSnapshot<Map<String, dynamic>> existing = await db
            .collection('attendance_records')
            .doc(resolvedAttDocId)
            .get();
        linkedSessionId =
            (existing.data()?['session_id'] ?? existing.data()?['sessionId'] ?? '')
                .toString()
                .trim();
      } else if (dispute.studentUid.trim().isNotEmpty) {
        // Fallback: cari dokumen attendance_records milik siswa berdasarkan tanggal & mata pelajaran
        final String targetUid = dispute.studentUid.trim();
        final QuerySnapshot<Map<String, dynamic>> candidateSnap = await db
            .collection('attendance_records')
            .where(
              Filter.or(
                Filter('uid', isEqualTo: targetUid),
                Filter('siswa_id', isEqualTo: targetUid),
                Filter('userId', isEqualTo: targetUid),
              ),
            )
            .get();
        final String targetSubject = dispute.subject.trim().toLowerCase();
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
            in candidateSnap.docs) {
          final Map<String, dynamic> d = doc.data();
          final String docDate =
              (d['tanggalKey'] ?? d['tanggal_key'] ?? '').toString().trim();
          final String docSubj =
              (d['mataPelajaran'] ?? d['mata_pelajaran'] ?? '')
                  .toString()
                  .trim()
                  .toLowerCase();
          if (docDate == dispute.tanggalKey.trim() &&
              (docSubj == targetSubject ||
                  docSubj.contains(targetSubject) ||
                  targetSubject.contains(docSubj))) {
            resolvedAttDocId = doc.id;
            linkedSessionId =
                (d['session_id'] ?? d['sessionId'] ?? '').toString().trim();
            break;
          }
        }
      }

      if (resolvedAttDocId.isNotEmpty) {
        final DocumentReference<Map<String, dynamic>> attRef =
            db.collection('attendance_records').doc(resolvedAttDocId);
        batch.set(
          attRef,
          <String, dynamic>{
            'status': dispute.requestedStatus,
            'isLate': false,
            'is_late': false,
            'terlambat': false,
            'terlambat_menit': 0,
            'corrected_from_dispute': dispute.id,
            'corrected_by': reviewerName.trim(),
            'catatan_guru': reviewerNote.trim().isNotEmpty
                ? reviewerNote.trim()
                : 'Koreksi disetujui dari sanggahan siswa',
            'waktu_koreksi': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      } else if (dispute.studentUid.trim().isNotEmpty) {
        // Jika belum ada dokumen absensi untuk sesi tersebut, buat rekaman koreksi resmi
        final DocumentReference<Map<String, dynamic>> newAttRef = db
            .collection('attendance_records')
            .doc('koreksi_${dispute.id}');
        batch.set(
          newAttRef,
          <String, dynamic>{
            'uid': dispute.studentUid.trim(),
            'userId': dispute.studentUid.trim(),
            'siswa_id': dispute.studentUid.trim(),
            'nama': dispute.studentName,
            'nama_lengkap': dispute.studentName,
            'nisn': dispute.studentNisn,
            'kelas': dispute.studentClass,
            'mataPelajaran': dispute.subject,
            'tanggalKey': dispute.tanggalKey,
            'status': dispute.requestedStatus,
            'isLate': false,
            'is_late': false,
            'terlambat': false,
            'terlambat_menit': 0,
            'corrected_from_dispute': dispute.id,
            'corrected_by': reviewerName.trim(),
            'catatan_guru': 'Koreksi kehadiran disetujui oleh $reviewerName',
            'createdAt': FieldValue.serverTimestamp(),
            'waktu_absen': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }

      if (linkedSessionId.isNotEmpty && dispute.studentUid.trim().isNotEmpty) {
        final DocumentReference<Map<String, dynamic>> sessionPresRef = db
            .collection('sessions')
            .doc(linkedSessionId)
            .collection('presensi')
            .doc(dispute.studentUid.trim());
        batch.set(
          sessionPresRef,
          <String, dynamic>{
            'status': dispute.requestedStatus,
            'isLate': false,
            'is_late': false,
            'terlambat': false,
            'terlambat_menit': 0,
            'corrected_by': reviewerName.trim(),
          },
          SetOptions(merge: true),
        );
      }
    }

    await batch.commit();

    if (dispute.studentUid.trim().isNotEmpty) {
      await NotificationService.sendDirectUserNotification(
        targetUserId: dispute.studentUid.trim(),
        targetRole: 'siswa',
        type: 'koreksi_kehadiran',
        title: approve
            ? 'Koreksi Kehadiran Disetujui'
            : 'Koreksi Kehadiran Ditolak',
        body: approve
            ? 'Status ${dispute.subject} (${dispute.tanggalKey}) diperbarui menjadi ${dispute.requestedStatus} oleh $reviewerName.'
            : 'Pengajuan koreksi ${dispute.subject} (${dispute.tanggalKey}) ditolak oleh $reviewerName.',
        extraData: <String, String>{
          'disputeId': dispute.id,
          'status': dispute.requestedStatus,
        },
      );
    }

    await db.collection('audit_logs').add(<String, dynamic>{
      'action': approve
          ? 'Menyetujui koreksi kehadiran ${dispute.studentName} (${dispute.currentStatus} → ${dispute.requestedStatus})'
          : 'Menolak koreksi kehadiran ${dispute.studentName}',
      'actor_name': reviewerName.trim(),
      'category': 'Koreksi',
      'badge': approve ? 'Disetujui' : 'Ditolak',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  static Stream<List<AttendanceDisputeRecord>> streamForStudent(
    String studentUid,
  ) {
    final String clean = studentUid.trim();
    if (clean.isEmpty) {
      return Stream<List<AttendanceDisputeRecord>>.value(const []);
    }
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('student_uid', isEqualTo: clean)
        .snapshots()
        .map((snap) {
      final List<AttendanceDisputeRecord> list =
          snap.docs.map(AttendanceDisputeRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }

  static Stream<List<AttendanceDisputeRecord>> streamAllDisputes() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<AttendanceDisputeRecord> list =
          snap.docs.map(AttendanceDisputeRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }
}

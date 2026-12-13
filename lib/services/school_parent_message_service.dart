import 'package:cloud_firestore/cloud_firestore.dart';
import 'ews_counseling_service.dart';
import 'notification_service.dart';

/// Model satu pesan resmi terarsip antara Wali Kelas/Sekolah dan Orang Tua (`school_parent_messages`).
class SchoolParentMessage {
  final String id;
  final String studentUid;
  final String studentName;
  final String studentClass;
  final String parentUid;
  final String senderUid;
  final String senderName;
  final String senderRole; // 'guru' | 'admin' | 'ortu'
  final String body;
  final String timestampLabel;
  final DateTime? createdAt;

  const SchoolParentMessage({
    required this.id,
    required this.studentUid,
    required this.studentName,
    required this.studentClass,
    this.parentUid = '',
    required this.senderUid,
    required this.senderName,
    required this.senderRole,
    required this.body,
    required this.timestampLabel,
    this.createdAt,
  });

  bool get isFromParent => senderRole.toLowerCase() == 'ortu';

  factory SchoolParentMessage.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    DateTime? created;
    if (d['created_at'] is Timestamp) {
      created = (d['created_at'] as Timestamp).toDate();
    }
    return SchoolParentMessage(
      id: doc.id,
      studentUid: (d['student_uid'] ?? '').toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      parentUid: (d['parent_uid'] ?? '').toString().trim(),
      senderUid: (d['sender_uid'] ?? '').toString().trim(),
      senderName: (d['sender_name'] ?? 'Pengguna').toString().trim(),
      senderRole: (d['sender_role'] ?? 'guru').toString().trim(),
      body: (d['body'] ?? '').toString().trim(),
      timestampLabel: (d['timestamp_label'] ?? '').toString().trim(),
      createdAt: created,
    );
  }
}

/// Layanan Pusat Komunikasi Resmi Terarsip Wali Kelas <-> Orang Tua (tanpa ekspos nomor pribadi).
class SchoolParentMessageService {
  SchoolParentMessageService._();

  static const String collectionName = 'school_parent_messages';

  static Future<void> sendMessage({
    required String studentUid,
    required String studentName,
    required String studentClass,
    String parentUid = '',
    required String senderUid,
    required String senderName,
    required String senderRole,
    required String body,
  }) async {
    final String cleanBody = body.trim();
    if (cleanBody.isEmpty || studentUid.trim().isEmpty) return;

    await FirebaseFirestore.instance.collection(collectionName).add({
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'kelas': studentClass.trim(),
      'parent_uid': parentUid.trim(),
      'sender_uid': senderUid.trim(),
      'sender_name': senderName.trim(),
      'sender_role': senderRole.trim().toLowerCase(),
      'body': cleanBody,
      'timestamp_label': EwsCounselingService.formatNowWitaLabel(),
      'created_at': FieldValue.serverTimestamp(),
    });

    // Dorong notifikasi kanonik sesuai arah percakapan (Sekolah -> Ortu atau Ortu -> Staf)
    final String preview = cleanBody.length > 90
        ? '${cleanBody.substring(0, 87)}...'
        : cleanBody;
    if (senderRole.toLowerCase() != 'ortu') {
      await NotificationService.sendDirectUserNotification(
        targetUserId: parentUid.trim(),
        targetRole: 'ortu',
        targetStudentId: studentUid.trim(),
        type: 'school_message',
        title: 'Pesan Baru dari $senderName',
        body: preview,
        extraData: <String, String>{
          'studentUid': studentUid.trim(),
          'studentName': studentName.trim(),
          'kelas': studentClass.trim(),
        },
      );
    } else {
      await NotificationService.sendDirectUserNotification(
        targetUserId: '',
        targetRole: 'admin',
        targetStudentId: studentUid.trim(),
        type: 'parent_message',
        title: 'Pesan Baru dari Orang Tua $studentName',
        body: preview,
        extraData: <String, String>{
          'studentUid': studentUid.trim(),
          'studentName': studentName.trim(),
          'kelas': studentClass.trim(),
        },
      );
    }
  }

  /// Mengalirkan ringkasan thread percakapan aktif (diurutkan pesan terbaru di atas)
  /// agar Guru/Admin langsung melihat orang tua mana yang baru mengirim pesan.
  static Stream<
      List<({String studentUid, String studentName, String kelas, String lastSenderRole, String preview})>>
      streamActiveThreads() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<SchoolParentMessage> all =
          snap.docs.map(SchoolParentMessage.fromDoc).toList()
            ..sort(
              (a, b) => (b.createdAt ?? DateTime(2000))
                  .compareTo(a.createdAt ?? DateTime(2000)),
            );
      final Map<
          String,
          ({
            String studentUid,
            String studentName,
            String kelas,
            String lastSenderRole,
            String preview
          })> seen =
          <String,
              ({
                String studentUid,
                String studentName,
                String kelas,
                String lastSenderRole,
                String preview
              })>{};
      for (final SchoolParentMessage m in all) {
        if (m.studentUid.isEmpty || seen.containsKey(m.studentUid)) continue;
        seen[m.studentUid] = (
          studentUid: m.studentUid,
          studentName: m.studentName,
          kelas: m.studentClass,
          lastSenderRole: m.senderRole,
          preview: m.body,
        );
      }
      return seen.values.toList();
    });
  }

  static Stream<List<SchoolParentMessage>> streamConversation(String studentUid) {
    final String clean = studentUid.trim();
    if (clean.isEmpty) {
      return Stream<List<SchoolParentMessage>>.value(const []);
    }
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('student_uid', isEqualTo: clean)
        .snapshots()
        .map((snap) {
      final List<SchoolParentMessage> list =
          snap.docs.map(SchoolParentMessage.fromDoc).toList()
            ..sort(
              (a, b) => (a.createdAt ?? DateTime(2000))
                  .compareTo(b.createdAt ?? DateTime(2000)),
            );
      return list;
    });
  }
}

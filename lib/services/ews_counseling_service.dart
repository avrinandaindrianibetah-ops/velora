import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/utils/user_field_helper.dart';
import 'notification_service.dart';

/// Status alur tindak lanjut pembinaan siswa berisiko (EWS).
class EwsFollowUpStatus {
  EwsFollowUpStatus._();

  static const String monitored = 'Dipantau';
  static const String parentContacted = 'Orang Tua Dihubungi';
  static const String summonsIssued = 'Pemanggilan';
  static const String resolved = 'Selesai';

  static const List<String> all = <String>[
    monitored,
    parentContacted,
    summonsIssued,
    resolved,
  ];
}

/// Satu entri log kronologis pembinaan siswa EWS.
class EwsCounselingLogItem {
  final String status;
  final String actionType;
  final String note;
  final String actorName;
  final String timestampLabel;

  const EwsCounselingLogItem({
    required this.status,
    required this.actionType,
    required this.note,
    required this.actorName,
    required this.timestampLabel,
  });

  factory EwsCounselingLogItem.fromMap(Map<String, dynamic> map) {
    return EwsCounselingLogItem(
      status: (map['status'] ?? EwsFollowUpStatus.monitored).toString().trim(),
      actionType: (map['action_type'] ?? 'Catatan Pembinaan').toString().trim(),
      note: (map['note'] ?? '').toString().trim(),
      actorName: (map['actor_name'] ?? 'Wali Kelas').toString().trim(),
      timestampLabel: (map['timestamp_label'] ?? '').toString().trim(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'status': status,
      'action_type': actionType,
      'note': note,
      'actor_name': actorName,
      'timestamp_label': timestampLabel,
    };
  }
}

/// Dokumen kasus pembinaan siswa EWS pada koleksi `ews_cases`.
class EwsCaseRecord {
  final String studentUid;
  final String studentName;
  final String nisn;
  final String kelas;
  final String status;
  final String warningLevel;
  final String parentName;
  final String parentPhone;
  final String latestNote;
  final String handledBy;
  final List<EwsCounselingLogItem> logs;
  final DateTime? updatedAt;

  const EwsCaseRecord({
    required this.studentUid,
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.status,
    required this.warningLevel,
    required this.parentName,
    required this.parentPhone,
    required this.latestNote,
    required this.handledBy,
    required this.logs,
    this.updatedAt,
  });

  factory EwsCaseRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    final List<EwsCounselingLogItem> parsedLogs = <EwsCounselingLogItem>[];
    final dynamic rawLogs = d['logs'];
    if (rawLogs is List) {
      for (final dynamic item in rawLogs) {
        if (item is Map) {
          parsedLogs.add(
            EwsCounselingLogItem.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    DateTime? updated;
    if (d['updated_at'] is Timestamp) {
      updated = (d['updated_at'] as Timestamp).toDate();
    }
    return EwsCaseRecord(
      studentUid: (d['student_uid'] ?? doc.id).toString().trim(),
      studentName: UserFieldHelper.extractDisplayName(
        d,
        fallback: (d['student_name'] ?? 'Siswa').toString().trim(),
      ),
      nisn: UserFieldHelper.extractIdentifier(d, fallback: '-'),
      kelas: (d['kelas'] ?? '-').toString().trim(),
      status: (d['status'] ?? EwsFollowUpStatus.monitored).toString().trim(),
      warningLevel: (d['warning_level'] ?? 'Pemantauan').toString().trim(),
      parentName: (d['parent_name'] ?? '').toString().trim(),
      parentPhone: (d['parent_phone'] ?? '').toString().trim(),
      latestNote: (d['latest_note'] ?? '').toString().trim(),
      handledBy: (d['handled_by'] ?? '').toString().trim(),
      logs: parsedLogs,
      updatedAt: updated,
    );
  }
}

/// Layanan Tindak Lanjut EWS, Pembinaan Wali Kelas/BK, dan Komunikasi Orang Tua.
class EwsCounselingService {
  EwsCounselingService._();

  static const String collectionName = 'ews_cases';

  /// Menentukan tingkat peringatan resmi berdasarkan persentase kehadiran dan jumlah Alpa.
  static String recommendedWarningLevel({
    required double attendancePercent,
    required int alpaCount,
  }) {
    if (attendancePercent < 75.0 || alpaCount >= 4) {
      return 'SP 2 / Surat Panggilan Orang Tua';
    }
    if (attendancePercent < 85.0 || alpaCount >= 2) {
      return 'SP 1 / Pembinaan Wali Kelas';
    }
    return 'Pemantauan Rutin';
  }

  /// Menormalkan nomor telepon Indonesia menjadi format internasional `628...` untuk tautan `wa.me`.
  static String normalizeIndonesiaWhatsAppPhone(String raw) {
    final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('62')) return digits;
    if (digits.startsWith('0')) return '62${digits.substring(1)}';
    if (digits.startsWith('8')) return '62$digits';
    return digits;
  }

  /// Menyusun pesan formal Bahasa Indonesia untuk dikirim kepada Orang Tua / Wali melalui WhatsApp.
  static String buildWhatsAppParentMessage({
    required String studentName,
    required String kelas,
    required double attendancePercent,
    required int alpaCount,
    required String warningLevel,
    required String counselingNote,
    required String senderName,
    String parentName = '',
  }) {
    final String greeting = parentName.trim().isNotEmpty
        ? 'Yth. Bapak/Ibu ${parentName.trim()} (Orang Tua/Wali dari $studentName),'
        : 'Yth. Bapak/Ibu Orang Tua/Wali dari $studentName,';
    final String noteBlock = counselingNote.trim().isNotEmpty
        ? '\nCatatan Pembinaan: ${counselingNote.trim()}'
        : '';
    return '$greeting\n\n'
        'Salam sejahtera dari SMA Negeri 2 Tondano. Melalui Sistem Monitoring Kehadiran VELORA, '
        'kami menginformasikan bahwa ananda $studentName ($kelas) saat ini memiliki tingkat kehadiran '
        '${attendancePercent.toStringAsFixed(1)}% dengan catatan tanpa keterangan (Alpa) sebanyak $alpaCount kali.\n'
        'Status Tindak Lanjut: $warningLevel.$noteBlock\n\n'
        'Mohon kerja sama Bapak/Ibu untuk melakukan pendampingan atau berkoordinasi dengan Wali Kelas/BK '
        'demi kelancaran proses belajar ananda. Terima kasih.\n\n'
        'Hormat kami,\n$senderName\nSMA Negeri 2 Tondano';
  }

  /// Menghasilkan URL deep-link resmi WhatsApp (`https://wa.me/...`).
  static String buildWhatsAppDeepLink({
    required String rawPhone,
    required String message,
  }) {
    final String normalized = normalizeIndonesiaWhatsAppPhone(rawPhone);
    final String encoded = Uri.encodeComponent(message);
    if (normalized.isEmpty) {
      return 'https://wa.me/?text=$encoded';
    }
    return 'https://wa.me/$normalized?text=$encoded';
  }

  static Stream<EwsCaseRecord?> streamCase(String studentUid) {
    final String cleanUid = studentUid.trim();
    if (cleanUid.isEmpty) return Stream<EwsCaseRecord?>.value(null);
    return FirebaseFirestore.instance
        .collection(collectionName)
        .doc(cleanUid)
        .snapshots()
        .map((DocumentSnapshot<Map<String, dynamic>> doc) {
      if (!doc.exists) return null;
      return EwsCaseRecord.fromDoc(doc);
    });
  }

  static Stream<Map<String, EwsCaseRecord>> streamAllCasesMap() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((QuerySnapshot<Map<String, dynamic>> snap) {
      final Map<String, EwsCaseRecord> out = <String, EwsCaseRecord>{};
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final EwsCaseRecord rec = EwsCaseRecord.fromDoc(doc);
        out[rec.studentUid] = rec;
      }
      return out;
    });
  }

  static String formatNowWitaLabel() {
    final DateTime wita = DateTime.now().toUtc().add(const Duration(hours: 8));
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final String hh = wita.hour.toString().padLeft(2, '0');
    final String mm = wita.minute.toString().padLeft(2, '0');
    return '${wita.day} ${months[wita.month - 1]} ${wita.year} • $hh:$mm WITA';
  }

  static Future<void> saveCaseUpdate({
    required String studentUid,
    required String studentName,
    required String nisn,
    required String kelas,
    required String status,
    required String warningLevel,
    required String parentName,
    required String parentPhone,
    required String actionType,
    required String note,
    required String actorName,
  }) async {
    final String cleanUid = studentUid.trim();
    if (cleanUid.isEmpty) return;

    final DocumentReference<Map<String, dynamic>> docRef =
        FirebaseFirestore.instance.collection(collectionName).doc(cleanUid);
    final EwsCounselingLogItem newLog = EwsCounselingLogItem(
      status: status,
      actionType: actionType,
      note: note.trim(),
      actorName: actorName.trim(),
      timestampLabel: formatNowWitaLabel(),
    );

    final DocumentSnapshot<Map<String, dynamic>> existing = await docRef.get();
    final List<Map<String, dynamic>> logs = <Map<String, dynamic>>[];
    if (existing.exists) {
      final dynamic rawLogs = existing.data()?['logs'];
      if (rawLogs is List) {
        for (final dynamic item in rawLogs) {
          if (item is Map) logs.add(Map<String, dynamic>.from(item));
        }
      }
    }
    logs.insert(0, newLog.toMap());

    await docRef.set(<String, dynamic>{
      'student_uid': cleanUid,
      'student_name': studentName.trim(),
      'nisn': nisn.trim(),
      'kelas': kelas.trim(),
      'status': status,
      'warning_level': warningLevel.trim(),
      'parent_name': parentName.trim(),
      'parent_phone': parentPhone.trim(),
      'latest_note': note.trim(),
      'handled_by': actorName.trim(),
      'logs': logs,
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Dorong notifikasi pembinaan ke akun Siswa agar sinkron in-app
    NotificationService.sendDirectUserNotification(
      targetUserId: cleanUid,
      targetRole: 'siswa',
      type: 'ews_counseling',
      title: 'Pembinaan Kehadiran ($actionType)',
      body: note.trim().isNotEmpty
          ? '${warningLevel.trim()}: ${note.trim()}'
          : '${warningLevel.trim()} (${status.trim()}).',
    ).catchError((_) {});
  }
}

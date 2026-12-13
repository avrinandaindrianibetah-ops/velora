import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'academic_calendar_service.dart';
import 'gate_attendance_service.dart';
import 'notification_service.dart';

/// Status persetujuan Surat Izin Keluar Sementara (Digital Gate Pass).
class GatePassStatus {
  GatePassStatus._();

  static const String pending = 'Menunggu';
  static const String approved = 'Disetujui';
  static const String exited = 'Sudah Keluar';
  static const String returned = 'Sudah Kembali';
  static const String rejected = 'Ditolak';
}

/// Model satu permohonan / kartu Digital Gate Pass siswa (`gate_passes`).
class GatePassRecord {
  final String id;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String tanggalKey;
  final String category; // 'UKS / Sakit' | 'Dispensasi Lomba' | 'Urusan Keluarga' | 'Lainnya'
  final String reason;
  final String exitTimeTarget;
  final String returnTimeTarget; // atau 'Pulang Awal'
  final bool isEarlyDismissal;
  final String status;
  final String approvedBy;
  final String qrPayload;
  final String verifiedExitWita;
  final String verifiedReturnWita;

  const GatePassRecord({
    required this.id,
    required this.studentUid,
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.tanggalKey,
    required this.category,
    required this.reason,
    required this.exitTimeTarget,
    required this.returnTimeTarget,
    required this.isEarlyDismissal,
    required this.status,
    this.approvedBy = '',
    this.qrPayload = '',
    this.verifiedExitWita = '',
    this.verifiedReturnWita = '',
  });

  bool get canShowQr =>
      status == GatePassStatus.approved || status == GatePassStatus.exited;

  factory GatePassRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> d = doc.data() ?? const <String, dynamic>{};
    return GatePassRecord(
      id: doc.id,
      studentUid: (d['student_uid'] ?? '').toString().trim(),
      studentName: (d['student_name'] ?? 'Siswa').toString().trim(),
      studentNisn: (d['student_nisn'] ?? '-').toString().trim(),
      studentClass: (d['kelas'] ?? '-').toString().trim(),
      tanggalKey: (d['tanggal_key'] ?? '').toString().trim(),
      category: (d['category'] ?? 'Urusan Keluarga').toString().trim(),
      reason: (d['reason'] ?? '').toString().trim(),
      exitTimeTarget: (d['exit_time_target'] ?? '-').toString().trim(),
      returnTimeTarget: (d['return_time_target'] ?? 'Pulang Awal').toString().trim(),
      isEarlyDismissal: d['is_early_dismissal'] == true,
      status: (d['status'] ?? GatePassStatus.pending).toString().trim(),
      approvedBy: (d['approved_by'] ?? '').toString().trim(),
      qrPayload: (d['qr_payload'] ?? '').toString().trim(),
      verifiedExitWita: (d['verified_exit_wita'] ?? '').toString().trim(),
      verifiedReturnWita: (d['verified_return_wita'] ?? '').toString().trim(),
    );
  }
}

class GatePassQrVerificationResult {
  final bool isValid;
  final String? errorMessage;
  final String? passId;
  final String? studentUid;
  final String? tanggalKey;

  const GatePassQrVerificationResult._({
    required this.isValid,
    this.errorMessage,
    this.passId,
    this.studentUid,
    this.tanggalKey,
  });

  factory GatePassQrVerificationResult.valid({
    required String passId,
    required String studentUid,
    required String tanggalKey,
  }) =>
      GatePassQrVerificationResult._(
        isValid: true,
        passId: passId,
        studentUid: studentUid,
        tanggalKey: tanggalKey,
      );

  factory GatePassQrVerificationResult.invalid(String message) =>
      GatePassQrVerificationResult._(isValid: false, errorMessage: message);
}

/// Layanan Digital Gate Pass / Izin Keluar Sementara Saat Jam KBM (Bertanda Tangan HMAC).
class GatePassService {
  GatePassService._();

  static const String collectionName = 'gate_passes';
  static const String _prefix = 'VLRGP1';
  static const String _hmacSecret = 'VELORA_SMAN2_TONDANO_GATE_PASS_V1_2026';

  static const List<String> categories = <String>[
    'UKS / Sakit (Pulang Awal)',
    'Dispensasi Lomba / OSN / O2SN',
    'Kegiatan OSIS / Sekolah',
    'Urusan Keluarga Darurat',
  ];

  static String _sign(String core) {
    final Hmac hmac = Hmac(sha256, utf8.encode(_hmacSecret));
    return hmac.convert(utf8.encode(core)).toString().substring(0, 12).toUpperCase();
  }

  /// Menghasilkan token QR Digital Gate Pass bertanda tangan HMAC-SHA256:
  /// `VLRGP1|<passId>|<studentUid>|<tanggalKey>|<hmac12>`
  static String generateGatePassQr({
    required String passId,
    required String studentUid,
    required String tanggalKey,
  }) {
    final String core =
        '$_prefix|${passId.trim()}|${studentUid.trim()}|${tanggalKey.trim()}';
    return '$core|${_sign(core)}';
  }

  /// Memverifikasi keaslian dan masa berlaku (tanggal hari ini) token QR Digital Gate Pass.
  static GatePassQrVerificationResult verifyGatePassQr(
    String raw, {
    String? expectedTodayKey,
  }) {
    final List<String> parts = raw.trim().split('|');
    if (parts.length != 5 || parts[0] != _prefix) {
      return GatePassQrVerificationResult.invalid(
        'Format QR bukan Digital Gate Pass VELORA yang sah.',
      );
    }
    final String passId = parts[1].trim();
    final String uid = parts[2].trim();
    final String dateKey = parts[3].trim();
    final String sig = parts[4].trim().toUpperCase();

    final String core = '$_prefix|$passId|$uid|$dateKey';
    if (_sign(core) != sig) {
      return GatePassQrVerificationResult.invalid(
        'Tanda tangan keamanan Gate Pass tidak valid.',
      );
    }
    if (expectedTodayKey != null &&
        expectedTodayKey.trim().isNotEmpty &&
        dateKey != expectedTodayKey.trim()) {
      return GatePassQrVerificationResult.invalid(
        'Gate Pass sudah kedaluwarsa (berlaku untuk $dateKey, bukan hari ini).',
      );
    }
    return GatePassQrVerificationResult.valid(
      passId: passId,
      studentUid: uid,
      tanggalKey: dateKey,
    );
  }

  static Future<String> requestGatePass({
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
    required String category,
    required String reason,
    required String exitTimeTarget,
    required String returnTimeTarget,
    required bool isEarlyDismissal,
  }) async {
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    final DocumentReference<Map<String, dynamic>> ref =
        await FirebaseFirestore.instance.collection(collectionName).add({
      'student_uid': studentUid.trim(),
      'student_name': studentName.trim(),
      'student_nisn': studentNisn.trim(),
      'kelas': studentClass.trim(),
      'tanggal_key': todayKey,
      'category': category.trim(),
      'reason': reason.trim(),
      'exit_time_target': exitTimeTarget.trim(),
      'return_time_target':
          isEarlyDismissal ? 'Pulang Awal' : returnTimeTarget.trim(),
      'is_early_dismissal': isEarlyDismissal,
      'status': GatePassStatus.pending,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  static Future<void> approveGatePass({
    required GatePassRecord pass,
    required String approverName,
  }) async {
    final String qr = generateGatePassQr(
      passId: pass.id,
      studentUid: pass.studentUid,
      tanggalKey: pass.tanggalKey,
    );
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(pass.id)
        .set(<String, dynamic>{
      'status': GatePassStatus.approved,
      'approved_by': approverName.trim(),
      'qr_payload': qr,
      'approved_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    // Jika siswa pulang awal karena Sakit/UKS, catat juga status Sakit pada attendance_records agar tidak terhitung Alpa di jam berikutnya
    if (pass.isEarlyDismissal &&
        pass.category.toLowerCase().contains('sakit') &&
        pass.studentUid.trim().isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('attendance_records')
          .doc('gatepass_${pass.id}')
          .set(<String, dynamic>{
        'uid': pass.studentUid.trim(),
        'userId': pass.studentUid.trim(),
        'siswa_id': pass.studentUid.trim(),
        'nama': pass.studentName,
        'nama_lengkap': pass.studentName,
        'nisn': pass.studentNisn,
        'kelas': pass.studentClass,
        'status': 'Sakit',
        'mataPelajaran': 'Pulang Awal UKS / Sakit',
        'alasan': pass.reason,
        'status_pengajuan': 'Disetujui',
        'statusVerifikasi': 'Disetujui',
        'status_verifikasi': 'Disetujui',
        'tanggalKey': pass.tanggalKey,
        'gate_pass_id': pass.id,
        'approved_by': approverName.trim(),
        'createdAt': FieldValue.serverTimestamp(),
        'waktu_absen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    // Notifikasi real-time kepada Siswa & Orang Tua bahwa izin keluar/dispensasi disetujui
    if (pass.studentUid.trim().isNotEmpty) {
      await NotificationService.sendDirectUserNotification(
        targetUserId: pass.studentUid.trim(),
        targetRole: 'siswa',
        type: 'gate_pass',
        title: 'Digital Gate Pass Disetujui',
        body:
            'Permohonan ${pass.category} disetujui oleh $approverName. Tunjukkan QR Gate Pass di pos gerbang.',
        extraData: <String, String>{'passId': pass.id},
      );
    }
    await NotificationService.sendParentAttendanceNotification(
      studentUid: pass.studentUid,
      studentName: pass.studentName,
      kelas: pass.studentClass,
      mataPelajaran: 'Dispensasi / Izin Keluar (${pass.category})',
      status: pass.isEarlyDismissal
          ? 'Disetujui Pulang Awal oleh $approverName'
          : 'Disetujui Keluar Sementara oleh $approverName',
      waktuLabel: '${pass.exitTimeTarget} WITA',
    );
  }

  static Future<void> rejectGatePass({
    required String passId,
    required String actorName,
    String studentUid = '',
    String category = '',
  }) async {
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(passId)
        .set(<String, dynamic>{
      'status': GatePassStatus.rejected,
      'approved_by': actorName.trim(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (studentUid.trim().isNotEmpty) {
      await NotificationService.sendDirectUserNotification(
        targetUserId: studentUid.trim(),
        targetRole: 'siswa',
        type: 'gate_pass',
        title: 'Permohonan Izin Keluar Ditolak',
        body:
            'Permohonan ${category.isEmpty ? 'Izin Keluar' : category} tidak disetujui oleh $actorName.',
        extraData: <String, String>{'passId': passId},
      );
    }
  }

  static Future<void> markGatePassScanned({
    required GatePassRecord pass,
    required bool markReturned,
    required String officerName,
  }) async {
    final String timeNow = GateAttendanceService.formatWitaTime(
      AcademicCalendarService.nowWita(),
      alreadyWita: true,
    );
    await FirebaseFirestore.instance
        .collection(collectionName)
        .doc(pass.id)
        .set(<String, dynamic>{
      'status': markReturned ? GatePassStatus.returned : GatePassStatus.exited,
      if (!markReturned) 'verified_exit_wita': timeNow,
      if (markReturned) 'verified_return_wita': timeNow,
      'gate_officer': officerName.trim(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await NotificationService.sendParentAttendanceNotification(
      studentUid: pass.studentUid,
      studentName: pass.studentName,
      kelas: pass.studentClass,
      mataPelajaran: 'Pos Gerbang (${pass.category})',
      status: markReturned
          ? 'Kembali Memasuki Lingkungan Sekolah'
          : 'Keluar Gerbang Sekolah (Gate Pass Sah)',
      metode: 'Verifikasi QR Gate Pass',
      waktuLabel: '$timeNow WITA',
    );
  }

  static Stream<List<GatePassRecord>> streamForStudent(String studentUid) {
    final String clean = studentUid.trim();
    if (clean.isEmpty) return Stream<List<GatePassRecord>>.value(const []);
    return FirebaseFirestore.instance
        .collection(collectionName)
        .where('student_uid', isEqualTo: clean)
        .snapshots()
        .map((snap) {
      final List<GatePassRecord> list =
          snap.docs.map(GatePassRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }

  static Stream<List<GatePassRecord>> streamAllGatePasses() {
    return FirebaseFirestore.instance
        .collection(collectionName)
        .snapshots()
        .map((snap) {
      final List<GatePassRecord> list =
          snap.docs.map(GatePassRecord.fromDoc).toList()
            ..sort((a, b) => b.tanggalKey.compareTo(a.tanggalKey));
      return list;
    });
  }
}

import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import '../core/utils/platform_io_helper.dart';
import '../data/repositories/class_service.dart';
import '../data/repositories/security_settings_service.dart';
import 'local_queue_service.dart';
import 'notification_service.dart';

/// Token QR dinamis berumur pendek (30 detik) hasil pembuatan di layar Guru.
class EmergencyQrToken {
  final String payload;
  final String sessionId;
  final String kelas;
  final String mataPelajaran;
  final String guruUid;
  final String guruNama;
  final String dateKey;
  final int slot;
  final String signature;
  final int secondsRemaining;

  const EmergencyQrToken({
    required this.payload,
    required this.sessionId,
    required this.kelas,
    required this.mataPelajaran,
    required this.guruUid,
    required this.guruNama,
    required this.dateKey,
    required this.slot,
    required this.signature,
    required this.secondsRemaining,
  });
}

/// Data terverifikasi dari hasil pemindaian QR Darurat.
class EmergencyQrPayloadData {
  final String sessionId;
  final String kelas;
  final String mataPelajaran;
  final String guruUid;
  final String guruNama;
  final String dateKey;
  final int slot;
  final String signature;

  const EmergencyQrPayloadData({
    required this.sessionId,
    required this.kelas,
    required this.mataPelajaran,
    required this.guruUid,
    required this.guruNama,
    required this.dateKey,
    required this.slot,
    required this.signature,
  });

  bool get isOfflineGeneratedSession => sessionId.startsWith('offline_qr_');
}

/// Hasil verifikasi kriptografi & validasi kelas/waktu pada QR Darurat.
class EmergencyQrVerificationResult {
  final bool isValid;
  final String? errorMessage;
  final EmergencyQrPayloadData? data;

  const EmergencyQrVerificationResult._({
    required this.isValid,
    this.errorMessage,
    this.data,
  });

  factory EmergencyQrVerificationResult.valid(EmergencyQrPayloadData data) =>
      EmergencyQrVerificationResult._(isValid: true, data: data);

  factory EmergencyQrVerificationResult.invalid(String errorMessage) =>
      EmergencyQrVerificationResult._(
        isValid: false,
        errorMessage: errorMessage,
      );
}

/// Hasil pencatatan presensi QR Darurat (online Firestore atau antrean offline SQLite).
class EmergencyQrSubmitResult {
  final bool success;
  final bool syncedOnline;
  final bool alreadyRecorded;
  final String message;
  final String recordedTimeWita;

  const EmergencyQrSubmitResult({
    required this.success,
    required this.syncedOnline,
    required this.alreadyRecorded,
    required this.message,
    required this.recordedTimeWita,
  });
}

/// Protokol Mode Presensi Darurat berbasis QR Code Dinamis (HMAC-SHA256) yang
/// bekerja 100% secara online maupun offline saat jaringan atau GPS bermasalah.
///
/// Format payload:
/// `VLRQ1|<sessionId>|<kelas>|<mapel>|<guruUid>|<guruNama>|<dateKeyWita>|<slot30s>|<hmac16>`
class EmergencyQrService {
  EmergencyQrService._();

  static const String protocolVersion = 'VLRQ1';
  static const int rotationSeconds = 30;
  static const int allowedSlotSkew = 1;
  static const String _hmacSecret = 'VELORA_SMAN2_TONDANO_EMERGENCY_QR_V1_2026';

  static DateTime toWita(DateTime dt) =>
      dt.toUtc().add(const Duration(hours: 8));

  static String formatWitaDateKey(DateTime dt) {
    final DateTime wita = toWita(dt);
    final String y = wita.year.toString().padLeft(4, '0');
    final String m = wita.month.toString().padLeft(2, '0');
    final String d = wita.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String formatWitaClock(DateTime dt) {
    final DateTime wita = toWita(dt);
    final String h = wita.hour.toString().padLeft(2, '0');
    final String m = wita.minute.toString().padLeft(2, '0');
    return '$h:$m WITA';
  }

  static int computeSlot(DateTime now) {
    return now.toUtc().millisecondsSinceEpoch ~/ (rotationSeconds * 1000);
  }

  static int secondsRemainingInSlot(DateTime now) {
    final int utcSeconds = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    final int elapsed = utcSeconds % rotationSeconds;
    return rotationSeconds - elapsed;
  }

  static String _slug(String raw) {
    final String cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'umum' : cleaned;
  }

  /// Membuat ID sesi darurat deterministik ketika Guru menampilkan QR saat
  /// perangkat tidak terhubung ke internet (mencegah duplikasi presensi).
  static String buildOfflineSessionId({
    required String kelas,
    required String mataPelajaran,
    DateTime? now,
  }) {
    final DateTime effectiveNow = now ?? DateTime.now();
    final String dateKey = formatWitaDateKey(effectiveNow);
    final String classSlug = _slug(ClassService.normalizeClassName(kelas));
    final String mapelSlug = _slug(mataPelajaran);
    return 'offline_qr_${dateKey}_${classSlug}_$mapelSlug';
  }

  static String _computeSignature(String canonicalBody) {
    final Hmac hmac = Hmac(sha256, utf8.encode(_hmacSecret));
    final Digest digest = hmac.convert(utf8.encode(canonicalBody));
    return digest.toString().substring(0, 16);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// Menghasilkan token QR dinamis bertanda tangan HMAC-SHA256 untuk jendela 30 detik aktif.
  static EmergencyQrToken generateToken({
    required String sessionId,
    required String kelas,
    required String mataPelajaran,
    required String guruUid,
    required String guruNama,
    DateTime? now,
  }) {
    final DateTime effectiveNow = now ?? DateTime.now();
    final String standardClass =
        ClassService.normalizeToStandardClassName(kelas.trim()) ?? kelas.trim();
    final String cleanMapel = mataPelajaran.trim().isNotEmpty
        ? mataPelajaran.trim()
        : 'Sesi Pembelajaran';
    final String cleanSessionId = sessionId.trim().isNotEmpty
        ? sessionId.trim()
        : buildOfflineSessionId(
            kelas: standardClass,
            mataPelajaran: cleanMapel,
            now: effectiveNow,
          );
    final String cleanGuruUid = guruUid.trim();
    final String cleanGuruNama =
        guruNama.trim().isNotEmpty ? guruNama.trim() : 'Guru Pengampu';
    final String dateKey = formatWitaDateKey(effectiveNow);
    final int slot = computeSlot(effectiveNow);
    final int remaining = secondsRemainingInSlot(effectiveNow);

    final String canonicalBody = <String>[
      protocolVersion,
      Uri.encodeComponent(cleanSessionId),
      Uri.encodeComponent(standardClass),
      Uri.encodeComponent(cleanMapel),
      Uri.encodeComponent(cleanGuruUid),
      Uri.encodeComponent(cleanGuruNama),
      dateKey,
      slot.toString(),
    ].join('|');

    final String signature = _computeSignature(canonicalBody);
    final String fullPayload = '$canonicalBody|$signature';

    return EmergencyQrToken(
      payload: fullPayload,
      sessionId: cleanSessionId,
      kelas: standardClass,
      mataPelajaran: cleanMapel,
      guruUid: cleanGuruUid,
      guruNama: cleanGuruNama,
      dateKey: dateKey,
      slot: slot,
      signature: signature,
      secondsRemaining: remaining,
    );
  }

  /// Memverifikasi keaslian HMAC, jendela waktu 30 detik (±1 slot toleransi),
  /// tanggal WITA hari ini, dan kesesuaian kelas siswa secara 100% lokal (offline-ready).
  static EmergencyQrVerificationResult verifyToken(
    String rawPayload, {
    required String studentClass,
    DateTime? now,
  }) {
    final String trimmed = rawPayload.trim();
    if (trimmed.isEmpty) {
      return EmergencyQrVerificationResult.invalid('QR Code kosong.');
    }

    final List<String> parts = trimmed.split('|');
    if (parts.length != 9 || parts[0] != protocolVersion) {
      return EmergencyQrVerificationResult.invalid(
        'QR Code bukan QR Presensi Darurat resmi VELORA.',
      );
    }

    final String canonicalBody = parts.sublist(0, 8).join('|');
    final String providedSig = parts[8].trim();
    final String expectedSig = _computeSignature(canonicalBody);
    if (!_constantTimeEquals(providedSig, expectedSig)) {
      return EmergencyQrVerificationResult.invalid(
        'Tanda tangan QR tidak valid atau telah dimodifikasi.',
      );
    }

    late final String sessionId;
    late final String qrClass;
    late final String mapel;
    late final String guruUid;
    late final String guruNama;
    try {
      sessionId = Uri.decodeComponent(parts[1]).trim();
      final String decodedClass = Uri.decodeComponent(parts[2]).trim();
      qrClass =
          ClassService.normalizeToStandardClassName(decodedClass) ?? decodedClass;
      mapel = Uri.decodeComponent(parts[3]).trim();
      guruUid = Uri.decodeComponent(parts[4]).trim();
      guruNama = Uri.decodeComponent(parts[5]).trim();
    } catch (_) {
      return EmergencyQrVerificationResult.invalid(
        'Format data QR Code rusak dan tidak dapat dibaca.',
      );
    }

    final String dateKey = parts[6].trim();
    final int? parsedSlot = int.tryParse(parts[7].trim());
    if (sessionId.isEmpty || qrClass.isEmpty || parsedSlot == null) {
      return EmergencyQrVerificationResult.invalid(
        'Data sesi di dalam QR Code tidak lengkap.',
      );
    }

    final DateTime effectiveNow = now ?? DateTime.now();
    final String todayWita = formatWitaDateKey(effectiveNow);
    if (dateKey != todayWita) {
      return EmergencyQrVerificationResult.invalid(
        'QR Code berasal dari tanggal berbeda ($dateKey) dan tidak lagi berlaku.',
      );
    }

    final int currentSlot = computeSlot(effectiveNow);
    final int slotDelta = currentSlot - parsedSlot;
    if (slotDelta > allowedSlotSkew) {
      return EmergencyQrVerificationResult.invalid(
        'QR Code sudah kedaluwarsa. Pindai QR terbaru yang sedang tampil di layar Guru.',
      );
    }
    if (slotDelta < -allowedSlotSkew) {
      return EmergencyQrVerificationResult.invalid(
        'Jam perangkat tidak selaras dengan QR Guru. Aktifkan waktu otomatis pada pengaturan perangkat.',
      );
    }

    final String cleanStudentClass = studentClass.trim();
    if (cleanStudentClass.isNotEmpty && cleanStudentClass != '-') {
      final String standardStudentClass =
          ClassService.normalizeToStandardClassName(cleanStudentClass) ??
              cleanStudentClass;
      final String normQrClass = ClassService.normalizeClassName(qrClass);
      final String normStudentClass =
          ClassService.normalizeClassName(standardStudentClass);
      if (normQrClass != normStudentClass) {
        return EmergencyQrVerificationResult.invalid(
          'QR ini khusus untuk $qrClass, sedangkan kelas Anda $standardStudentClass.',
        );
      }
    }

    return EmergencyQrVerificationResult.valid(
      EmergencyQrPayloadData(
        sessionId: sessionId,
        kelas: qrClass,
        mataPelajaran: mapel.isNotEmpty ? mapel : 'Sesi Pembelajaran',
        guruUid: guruUid,
        guruNama: guruNama.isNotEmpty ? guruNama : 'Guru Pengampu',
        dateKey: dateKey,
        slot: parsedSlot,
        signature: providedSig,
      ),
    );
  }

  /// Mencatat presensi hasil verifikasi QR Darurat ke Firestore (jika online)
  /// atau ke antrean lokal SQLite (`LocalQueueService`) agar otomatis
  /// disinkronkan saat koneksi internet kembali normal.
  static Future<EmergencyQrSubmitResult> recordQrAttendance({
    required EmergencyQrPayloadData qrData,
    required String studentUid,
    required String studentName,
    required String studentNisn,
    required String studentClass,
  }) async {
    final DateTime now = DateTime.now();
    final String recordedTimeWita = formatWitaClock(now);
    final String docId = 'hadir_${qrData.sessionId}_$studentUid';
    final String rawClass =
        studentClass.trim().isNotEmpty ? studentClass.trim() : qrData.kelas;
    final String resolvedClass =
        ClassService.normalizeToStandardClassName(rawClass) ?? rawClass;

    // 1. Cek duplikasi di antrean offline lokal terlebih dahulu
    final bool existsLocally =
        await LocalQueueService.hasOfflineQrAttendance(docId);
    if (existsLocally) {
      return EmergencyQrSubmitResult(
        success: true,
        syncedOnline: false,
        alreadyRecorded: true,
        message:
            'Presensi QR untuk ${qrData.mataPelajaran} sudah tersimpan di antrean offline dan menunggu sinkronisasi.',
        recordedTimeWita: recordedTimeWita,
      );
    }

    final bool hasInternet = await checkInternetReachable();
    if (hasInternet) {
      try {
        final FirebaseFirestore firestore = FirebaseFirestore.instance;
        final DocumentReference<Map<String, dynamic>> attRef =
            firestore.collection('attendance_records').doc(docId);
        final DocumentSnapshot<Map<String, dynamic>> existing =
            await attRef.get().timeout(const Duration(seconds: 6));

        if (existing.exists) {
          return EmergencyQrSubmitResult(
            success: true,
            syncedOnline: true,
            alreadyRecorded: true,
            message:
                'Anda sudah tercatat hadir pada ${qrData.mataPelajaran} (${qrData.kelas}) hari ini.',
            recordedTimeWita: recordedTimeWita,
          );
        }

        // Evaluasi keterlambatan otomatis bila sesi online memiliki timestamp buka
        Map<String, dynamic>? liveSessionData;
        if (!qrData.isOfflineGeneratedSession) {
          try {
            final DocumentSnapshot<Map<String, dynamic>> sDoc = await firestore
                .collection('sessions')
                .doc(qrData.sessionId)
                .get()
                .timeout(const Duration(seconds: 4));
            liveSessionData = sDoc.data();
          } catch (_) {}
        }
        final SecuritySettings sec = SecuritySettingsService.cached;
        final DateTime? sessionStart = SecuritySettings.resolveSessionStartTime(
          sessionData: liveSessionData,
          referenceNow: now,
        );
        final ({bool isLate, int lateMinutes}) lateEval =
            SecuritySettings.evaluateLateness(
          checkInTime: now,
          sessionStartedAt: sessionStart,
          toleranceMinutes: sec.lateToleranceMinutes,
          enabled: sec.enableLateTracking,
        );

        final Map<String, dynamic> payload = <String, dynamic>{
          'sessionId': qrData.sessionId,
          'session_id': qrData.sessionId,
          'userId': studentUid,
          'uid': studentUid,
          'siswa_id': studentUid,
          'userName': studentName,
          'nama_lengkap': studentName,
          'nama': studentName,
          'nisn': studentNisn,
          'nis_nip': studentNisn,
          'nisn_nip': studentNisn,
          'kelas': resolvedClass,
          'tanggalKey': qrData.dateKey,
          'mataPelajaran': qrData.mataPelajaran,
          'mapel': qrData.mataPelajaran,
          'mata_pelajaran': qrData.mataPelajaran,
          if (qrData.guruUid.isNotEmpty) 'guru_uid': qrData.guruUid,
          if (qrData.guruNama.isNotEmpty) 'guru_nama': qrData.guruNama,
          'status': 'Hadir',
          'is_late': lateEval.isLate,
          'terlambat': lateEval.isLate,
          'terlambat_menit': lateEval.lateMinutes,
          'keterangan_waktu': lateEval.isLate
              ? 'Terlambat ${lateEval.lateMinutes} menit'
              : 'Tepat Waktu',
          'waktuPresensi': FieldValue.serverTimestamp(),
          'waktu_absen': FieldValue.serverTimestamp(),
          'metode_presensi': 'qr_darurat',
          'qr_verified': true,
          'qr_slot': qrData.slot,
          'status_sinkronisasi': true,
          'uuid_valid': true,
          'persentase': 100,
        };

        await attRef
            .set(payload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 8));

        if (!qrData.isOfflineGeneratedSession) {
          await firestore
              .collection('sessions')
              .doc(qrData.sessionId)
              .collection('presensi')
              .doc(studentUid)
              .set(payload, SetOptions(merge: true))
              .timeout(const Duration(seconds: 8));
        }

        NotificationService.sendParentAttendanceNotification(
          studentUid: studentUid,
          studentName: studentName,
          kelas: resolvedClass,
          mataPelajaran: qrData.mataPelajaran,
          status: 'Hadir',
          metode: 'QR Darurat',
          waktuLabel: recordedTimeWita,
        );

        // Sinkronkan antrean offline QR lain yang mungkin masih tertunda
        LocalQueueService.syncPendingQrAttendances().catchError((_) => 0);

        return EmergencyQrSubmitResult(
          success: true,
          syncedOnline: true,
          alreadyRecorded: false,
          message:
              'Kehadiran berhasil diverifikasi melalui QR Darurat dan langsung tersinkron ke server.',
          recordedTimeWita: recordedTimeWita,
        );
      } catch (_) {
        // Fallback otomatis ke penyimpanan offline jika write Firestore timeout/gagal
      }
    }

    // 2. Jalur Offline-First: simpan ke SQLite lokal untuk auto-sync
    await LocalQueueService.saveOfflineQrAttendance(<String, dynamic>{
      'doc_id': docId,
      'session_id': qrData.sessionId,
      'student_uid': studentUid,
      'student_name': studentName,
      'student_nisn': studentNisn,
      'kelas': resolvedClass,
      'mata_pelajaran': qrData.mataPelajaran,
      'guru_uid': qrData.guruUid,
      'guru_nama': qrData.guruNama,
      'tanggal_key': qrData.dateKey,
      'qr_slot': qrData.slot,
      'qr_signature': qrData.signature,
      'recorded_at': now.toIso8601String(),
    });

    return EmergencyQrSubmitResult(
      success: true,
      syncedOnline: false,
      alreadyRecorded: false,
      message:
          'QR terverifikasi secara offline. Data tersimpan di perangkat dan akan tersinkron otomatis saat koneksi internet kembali.',
      recordedTimeWita: recordedTimeWita,
    );
  }
}

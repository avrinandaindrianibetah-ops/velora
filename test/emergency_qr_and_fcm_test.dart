import 'package:flutter_test/flutter_test.dart';
import 'package:velora/services/emergency_qr_service.dart';
import 'package:velora/services/notification_service.dart';

void main() {
  group('EmergencyQrService (Mode Presensi Darurat QR Dinamis)', () {
    final DateTime fixedUtc = DateTime.utc(2026, 8, 17, 2, 0, 10); // 10:00:10 WITA

    test('token valid lulus verifikasi untuk kelas yang sesuai', () {
      final EmergencyQrToken token = EmergencyQrService.generateToken(
        sessionId: 'sesi_20260817_xi_a_matematika',
        kelas: 'Kelas XI-A',
        mataPelajaran: 'Matematika',
        guruUid: 'guru_01',
        guruNama: 'Drs. Sample Guru',
        now: fixedUtc,
      );

      final EmergencyQrVerificationResult res = EmergencyQrService.verifyToken(
        token.payload,
        studentClass: 'Kelas XI-A',
        now: fixedUtc.add(const Duration(seconds: 12)),
      );

      expect(res.isValid, isTrue);
      expect(res.data, isNotNull);
      expect(res.data!.sessionId, 'sesi_20260817_xi_a_matematika');
      expect(res.data!.kelas, 'Kelas XI-A');
      expect(res.data!.mataPelajaran, 'Matematika');
      expect(res.data!.dateKey, '2026-08-17');
    });

    test('toleransi transisi slot 30 detik (+1 slot) masih diterima', () {
      final EmergencyQrToken token = EmergencyQrService.generateToken(
        sessionId: 'sesi_grace',
        kelas: 'Kelas XII-B',
        mataPelajaran: 'Fisika',
        guruUid: 'guru_02',
        guruNama: 'Ibu Fisika',
        now: fixedUtc,
      );

      final EmergencyQrVerificationResult res = EmergencyQrService.verifyToken(
        token.payload,
        studentClass: 'Kelas XII-B',
        now: fixedUtc.add(const Duration(seconds: 30)),
      );

      expect(res.isValid, isTrue);
    });

    test('QR kedaluwarsa (> 60 detik / screenshot lama) ditolak', () {
      final EmergencyQrToken token = EmergencyQrService.generateToken(
        sessionId: 'sesi_expired',
        kelas: 'Kelas XI-A',
        mataPelajaran: 'Biologi',
        guruUid: 'guru_03',
        guruNama: 'Guru Biologi',
        now: fixedUtc,
      );

      final EmergencyQrVerificationResult res = EmergencyQrService.verifyToken(
        token.payload,
        studentClass: 'Kelas XI-A',
        now: fixedUtc.add(const Duration(seconds: 65)),
      );

      expect(res.isValid, isFalse);
      expect(res.errorMessage, contains('kedaluwarsa'));
    });

    test('payload yang dimodifikasi atau bukan QR VELORA ditolak', () {
      final EmergencyQrToken token = EmergencyQrService.generateToken(
        sessionId: 'sesi_tamper',
        kelas: 'Kelas XI-A',
        mataPelajaran: 'Kimia',
        guruUid: 'guru_04',
        guruNama: 'Guru Kimia',
        now: fixedUtc,
      );

      final String tampered = token.payload.replaceFirst('Kimia', 'Sejarah');
      final EmergencyQrVerificationResult resTampered =
          EmergencyQrService.verifyToken(
        tampered,
        studentClass: 'Kelas XI-A',
        now: fixedUtc,
      );
      expect(resTampered.isValid, isFalse);

      final EmergencyQrVerificationResult resForeign =
          EmergencyQrService.verifyToken(
        'https://sman2tondano.sch.id/random-qr',
        studentClass: 'Kelas XI-A',
        now: fixedUtc,
      );
      expect(resForeign.isValid, isFalse);
    });

    test('kelas berbeda ditolak dan normalisasi Tingkat X tunggal diterima', () {
      final EmergencyQrToken tokenXiA = EmergencyQrService.generateToken(
        sessionId: 'sesi_xi_a',
        kelas: 'Kelas XI-A',
        mataPelajaran: 'Bahasa Inggris',
        guruUid: 'guru_05',
        guruNama: 'Guru Inggris',
        now: fixedUtc,
      );
      final EmergencyQrVerificationResult wrongClass =
          EmergencyQrService.verifyToken(
        tokenXiA.payload,
        studentClass: 'Kelas XI-B',
        now: fixedUtc,
      );
      expect(wrongClass.isValid, isFalse);
      expect(wrongClass.errorMessage, contains('khusus untuk'));

      final EmergencyQrToken tokenKelasX = EmergencyQrService.generateToken(
        sessionId: 'sesi_x',
        kelas: 'Kelas X',
        mataPelajaran: 'Informatika',
        guruUid: 'guru_06',
        guruNama: 'Guru Informatika',
        now: fixedUtc,
      );
      final EmergencyQrVerificationResult legacyKelasX =
          EmergencyQrService.verifyToken(
        tokenKelasX.payload,
        studentClass: 'Kelas X-A',
        now: fixedUtc,
      );
      expect(legacyKelasX.isValid, isTrue);
      expect(legacyKelasX.data!.kelas, 'Kelas X');
    });

    test('ID sesi darurat offline deterministik dan diawali offline_qr_', () {
      final String id1 = EmergencyQrService.buildOfflineSessionId(
        kelas: 'Kelas XI-C',
        mataPelajaran: 'Matematika Tingkat Lanjut',
        now: fixedUtc,
      );
      final String id2 = EmergencyQrService.buildOfflineSessionId(
        kelas: 'XI-C',
        mataPelajaran: 'Matematika Tingkat Lanjut',
        now: fixedUtc.add(const Duration(minutes: 20)),
      );

      expect(id1, startsWith('offline_qr_2026-08-17_'));
      expect(id1, equals(id2));
    });
  });

  group('NotificationService (FCM Topics & Matching)', () {
    test('penamaan topik FCM selalu valid sesuai karakter yang diizinkan', () {
      final RegExp validTopic = RegExp(r'^[a-zA-Z0-9\-_.~%]+$');
      expect(validTopic.hasMatch(NotificationService.topicAll), isTrue);
      expect(validTopic.hasMatch(NotificationService.roleTopic('admin')), isTrue);
      expect(validTopic.hasMatch(NotificationService.roleTopic('guru')), isTrue);
      expect(validTopic.hasMatch(NotificationService.roleTopic('siswa')), isTrue);
      expect(
        validTopic.hasMatch(NotificationService.classTopic('Kelas XI-A')),
        isTrue,
      );
      expect(
        NotificationService.classTopic('Kelas XI-A'),
        equals('velora_class_xi_a'),
      );
      expect(
        NotificationService.studentTopic('UID_Siswa-123'),
        equals('velora_student_uid_siswa_123'),
      );
    });

    test('pencocokan notifikasi Siswa akurat dan terisolasi per peran', () {
      final Map<String, dynamic> guruOnlyNotif = <String, dynamic>{
        'type': 'pengumuman',
        'targetRole': 'guru',
      };
      expect(
        NotificationService.matchesStudent(
          data: guruOnlyNotif,
          uid: 'siswa_001',
          studentKelas: 'Kelas X',
        ),
        isFalse,
      );

      final Map<String, dynamic> allAnnouncement = <String, dynamic>{
        'type': 'pengumuman',
        'targetRole': 'semua',
      };
      expect(
        NotificationService.matchesStudent(
          data: allAnnouncement,
          uid: 'siswa_001',
          studentKelas: 'Kelas X',
        ),
        isTrue,
      );

      final Map<String, dynamic> classSessionNotif = <String, dynamic>{
        'type': 'sesi_dibuka',
        'targetRole': 'siswa',
        'targetKelas': 'Kelas XI-A',
      };
      expect(
        NotificationService.matchesStudent(
          data: classSessionNotif,
          uid: 'siswa_001',
          studentKelas: 'Kelas XI-A',
        ),
        isTrue,
      );
      expect(
        NotificationService.matchesStudent(
          data: classSessionNotif,
          uid: 'siswa_001',
          studentKelas: 'Kelas XII-B',
        ),
        isFalse,
      );
    });
  });
}

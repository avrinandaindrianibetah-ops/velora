import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/email_validation_helper.dart';
import 'package:velora/core/utils/user_field_helper.dart';
import 'package:velora/screens/student/presence_screen.dart';
import 'package:velora/screens/teacher/teacher_dashboard_screen.dart';
import 'package:velora/services/attendance_analytics_service.dart';
import 'package:velora/services/erapor_recap_service.dart';
import 'package:velora/services/notification_service.dart';
import 'package:velora/services/school_backup_service.dart';
import 'package:velora/widgets/common/class_level_filter.dart';
import 'package:velora/widgets/common/student_attendance_history_widgets.dart';
import 'package:velora/widgets/common/velora_command_palette.dart';
import 'package:velora/widgets/common/velora_desktop_components.dart';

void main() {
  group('Gelombang 1 — UserFieldHelper, EmailValidation & NotificationSchema',
      () {
    test(
      'isActiveAccount memeriksa status_akun, status_akademik, dan status secara independen',
      () {
        expect(
          UserFieldHelper.isActiveAccount(const <String, dynamic>{
            'status_akun': 'Aktif',
            'status_akademik': 'Lulus',
            'status': 'Aktif',
          }),
          isFalse,
        );
        expect(
          UserFieldHelper.isActiveAccount(const <String, dynamic>{
            'status_akun': 'Nonaktif',
            'status_akademik': 'Aktif',
          }),
          isFalse,
        );
        expect(
          UserFieldHelper.isActiveAccount(const <String, dynamic>{
            'status_akun': 'Aktif',
            'status_akademik': 'Aktif',
            'status': 'Aktif',
          }),
          isTrue,
        );
      },
    );

    test(
      'EmailValidationHelper menerima domain valid baru dan tetap menolak typo domain',
      () {
        expect(
          EmailValidationHelper.validateFormat(
            'siswa@email.com',
            rejectDomainTypo: true,
          ),
          isNull,
        );
        expect(
          EmailValidationHelper.validateFormat(
            'guru@gmx.com',
            rejectDomainTypo: true,
          ),
          isNull,
        );
        expect(
          EmailValidationHelper.validateFormat(
            'nanda@hmail.com',
            rejectDomainTypo: true,
          ),
          isNotNull,
        );
      },
    );

    test(
      'NotificationService.matchesStudent mendukung skema kanonik, legacy, dan isolasi antar peran',
      () {
        // Kanonik siswa
        expect(
          NotificationService.matchesStudent(
            data: const <String, dynamic>{
              'targetUserId': 'stu_1',
              'targetRole': 'siswa',
              'type': 'koreksi_kehadiran',
            },
            uid: 'stu_1',
            studentKelas: 'Kelas X',
          ),
          isTrue,
        );
        // Legacy snake_case siswa
        expect(
          NotificationService.matchesStudent(
            data: const <String, dynamic>{
              'target_uid': 'stu_1',
              'target_role': 'siswa',
              'type': 'gate_pass',
            },
            uid: 'stu_1',
            studentKelas: 'Kelas X',
          ),
          isTrue,
        );
        // Tidak bocor antar peran (guru/admin tidak masuk ke siswa)
        expect(
          NotificationService.matchesStudent(
            data: const <String, dynamic>{
              'targetUserId': 'stu_1',
              'targetRole': 'guru',
            },
            uid: 'stu_1',
            studentKelas: 'Kelas X',
          ),
          isFalse,
        );
        expect(
          NotificationService.matchesStudent(
            data: const <String, dynamic>{
              'targetUserId': 'stu_1',
              'targetRole': 'admin',
            },
            uid: 'stu_1',
            studentKelas: 'Kelas X',
          ),
          isFalse,
        );
      },
    );
  });

  group('Gelombang 2 — Analitik, e-Rapor & Filter Widget', () {
    test(
      'AttendanceAnalyticsService mengecualikan siswa lulus/nonaktif, izin ditolak/menunggu, dan mengunci allowedClasses kosong',
      () {
        final DateTime refNow = DateTime.utc(2026, 8, 20, 4, 0);
        final List<({String id, Map<String, dynamic> data})> students = [
          (
            id: 's_aktif',
            data: const <String, dynamic>{
              'role': 'siswa',
              'nama_lengkap': 'Siswa Aktif',
              'nisn_nip': '001',
              'kelas': 'Kelas XI-A',
              'status_akun': 'Aktif',
              'status_akademik': 'Aktif',
            },
          ),
          (
            id: 's_lulus',
            data: const <String, dynamic>{
              'role': 'siswa',
              'nama_lengkap': 'Alumni Lulus',
              'nisn_nip': '002',
              'kelas': 'Kelas XI-A',
              'status_akun': 'Aktif',
              'status_akademik': 'Lulus',
            },
          ),
        ];

        final List<({String id, Map<String, dynamic> data})> records = [
          // Alumni punya record -> TIDAK boleh dimasukkan ulang
          (
            id: 'a1',
            data: const <String, dynamic>{
              'siswa_id': 's_lulus',
              'kelas': 'Kelas XI-A',
              'tanggalKey': '2026-08-19',
              'status': 'Alpa',
            },
          ),
          // Izin ditolak & menunggu -> harus diabaikan
          (
            id: 'a2',
            data: const <String, dynamic>{
              'siswa_id': 's_aktif',
              'kelas': 'Kelas XI-A',
              'tanggalKey': '2026-08-18',
              'status': 'Izin',
              'status_verifikasi': 'Ditolak',
            },
          ),
          (
            id: 'a3',
            data: const <String, dynamic>{
              'siswa_id': 's_aktif',
              'kelas': 'Kelas XI-A',
              'tanggalKey': '2026-08-19',
              'status': 'Sakit',
              'status_verifikasi': 'Menunggu',
            },
          ),
          // Hadir dengan isLate (camelCase) -> harus terhitung hadir + terlambat
          (
            id: 'a4',
            data: const <String, dynamic>{
              'siswa_id': 's_aktif',
              'kelas': 'Kelas XI-A',
              'tanggalKey': '2026-08-20',
              'status': 'Hadir',
              'isLate': true,
            },
          ),
        ];

        final AttendanceAnalyticsSnapshot snap =
            AttendanceAnalyticsService.compute(
          studentDocs: students,
          attendanceDocs: records,
          referenceNow: refNow,
        );
        expect(snap.allStudentRecaps.length, 1);
        expect(snap.allStudentRecaps.first.studentUid, 's_aktif');
        expect(snap.totalHadir, 1);
        expect(snap.totalTerlambat, 1);
        expect(snap.totalIzin, 0);
        expect(snap.totalSakit, 0);
        expect(snap.totalAlpa, 0);

        // allowedClasses non-null kosong -> TIDAK boleh membocorkan kelas sekolah
        final AttendanceAnalyticsSnapshot restricted =
            AttendanceAnalyticsService.compute(
          studentDocs: students,
          attendanceDocs: records,
          allowedClasses: const <String>{},
          referenceNow: refNow,
        );
        expect(restricted.allStudentRecaps, isEmpty);
        expect(restricted.totalRecords, 0);
      },
    );

    test(
      'EraporRecapService mengecualikan izin Menunggu dan mendukung fallback timestamp',
      () {
        final List<EraporStudentRow> rows =
            EraporRecapService.computeClassEraporRecap(
          targetClass: 'Kelas X',
          students: const [
            (uid: 's1', nama: 'Budi', nisn: '0091112223', kelas: 'Kelas X'),
          ],
          attendanceDocs: <Map<String, dynamic>>[
            // Izin Menunggu -> harus diabaikan
            {
              'uid': 's1',
              'tanggalKey': '2026-08-18',
              'status': 'Izin',
              'status_pengajuan': 'Menunggu',
            },
            // Tanpa tanggalKey tapi ada Timestamp UTC -> dikonversi ke WITA
            {
              'uid': 's1',
              'waktu_absen': Timestamp.fromDate(DateTime.utc(2026, 8, 19, 1, 0)),
              'status': 'Sakit',
              'status_pengajuan': 'Disetujui',
            },
          ],
          academicYear: '2026/2027',
          semester: 'Ganjil',
        );
        expect(rows.length, 1);
        expect(rows.first.izinDays, 0);
        expect(rows.first.sakitDays, 1);
      },
    );

    test('SchoolBackupService menyertakan koleksi subjects pada data master', () {
      expect(SchoolBackupService.masterCollections, contains('subjects'));
    });

    test('VeloraDirectoryUserResult.meta tidak menggandakan prefiks Kelas', () {
      const VeloraDirectoryUserResult u = VeloraDirectoryUserResult(
        uid: 'u1',
        nama: 'Budi',
        role: 'siswa',
        kelas: 'Kelas XII-A',
        identifier: '0091234567',
        email: 'budi@sman2tondano.sch.id',
        status: 'Aktif',
      );
      expect(u.meta, 'Kelas XII-A • NISN 0091234567');
      expect(u.meta, isNot(contains('Kelas Kelas')));
    });

    testWidgets(
      'ClassLevelSegmentedFilter tetap memicu onChanged(all) saat selectedLevel tidak tersedia',
      (WidgetTester tester) async {
        ClassLevelFilter? tapped;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ClassLevelSegmentedFilter(
                classes: const <String>['Kelas XI-A'],
                selectedLevel: ClassLevelFilter.xii,
                onChanged: (ClassLevelFilter next) => tapped = next,
              ),
            ),
          ),
        );

        await tester.tap(find.text('Semua'));
        await tester.pump();
        expect(tapped, ClassLevelFilter.all);
      },
    );

    testWidgets(
      'DesktopStatusDot.attendance memetakan warna Izin / Sakit dan Dinas Luar secara akurat',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DesktopStatusDot.attendance('Izin / Sakit'),
                  DesktopStatusDot.attendance('Dinas Luar'),
                ],
              ),
            ),
          ),
        );

        final List<DesktopStatusDot> dots = tester
            .widgetList<DesktopStatusDot>(find.byType(DesktopStatusDot))
            .toList();
        expect(dots[0].color, const Color(0xFF2563EB));
        expect(dots[1].color, const Color(0xFF0284C7));
      },
    );

    test(
      'PresenceScreen.resolveCameraFraming mencegah overzoom kamera pada HP Web, Laptop Web, dan APK',
      () {
        // 1. HP Chrome Portrait dengan stream portrait 480x640 (0.75) -> tidak dibalik, cover alami
        final webMobilePortrait = PresenceScreen.resolveCameraFraming(
          rawAspectRatio: 0.75,
          containerWidth: 390,
          containerHeight: 470,
          isWeb: true,
          isLandscapeOrientation: false,
        );
        expect(webMobilePortrait.naturalAspectRatio, closeTo(0.75, 0.001));
        expect(webMobilePortrait.fit, BoxFit.cover);

        // 2. HP Chrome Portrait dengan stream landscape 640x480 (1.333) -> BoxFit.contain agar tidak zoom 2x+
        final webMobileLandscape = PresenceScreen.resolveCameraFraming(
          rawAspectRatio: 4 / 3,
          containerWidth: 390,
          containerHeight: 470,
          isWeb: true,
          isLandscapeOrientation: false,
        );
        expect(webMobileLandscape.naturalAspectRatio, closeTo(4 / 3, 0.001));
        expect(webMobileLandscape.fit, BoxFit.contain);

        // 3. Laptop Chrome dengan webcam 16:9 (1.778) di panel 620x520 -> tidak dibalik & BoxFit.contain
        final webLaptopWide = PresenceScreen.resolveCameraFraming(
          rawAspectRatio: 16 / 9,
          containerWidth: 620,
          containerHeight: 520,
          isWeb: true,
          isLandscapeOrientation: false,
        );
        expect(webLaptopWide.naturalAspectRatio, closeTo(16 / 9, 0.001));
        expect(webLaptopWide.fit, BoxFit.contain);

        // 4. Native Android Portrait dengan sensor landscape 1280x720 -> dibalik ke 0.5625 & contain agar utuh
        final nativePortrait = PresenceScreen.resolveCameraFraming(
          rawAspectRatio: 16 / 9,
          containerWidth: 390,
          containerHeight: 470,
          isWeb: false,
          isLandscapeOrientation: false,
        );
        expect(nativePortrait.naturalAspectRatio, closeTo(9 / 16, 0.001));
        expect(nativePortrait.fit, BoxFit.contain);
      },
    );

    test(
      'StudentAttendanceHistoryHelper mengekstrak bukti foto & format metode presensi secara akurat',
      () {
        expect(
          StudentAttendanceHistoryHelper.extractImageBase64(
            const <String, dynamic>{'selfie_base64': 'data:image/jpeg;base64,SGVsbG8='},
          ),
          'data:image/jpeg;base64,SGVsbG8=',
        );
        expect(
          StudentAttendanceHistoryHelper.tryDecodeBase64(
            'data:image/jpeg;base64,SGVsbG8=',
          ),
          isNotNull,
        );
        expect(
          StudentAttendanceHistoryHelper.extractPhotoUrl(
            const <String, dynamic>{'foto_url': 'https://example.com/selfie.jpg'},
          ),
          'https://example.com/selfie.jpg',
        );
        expect(
          StudentAttendanceHistoryHelper.formatMethodLabel(
            'selfie_liveness_ai',
            isDailyLeave: false,
            status: 'Hadir',
          ),
          'Selfie + Liveness AI & GPS',
        );
      },
    );

    test(
      'TeacherDashboardScreen.resolveDailySessionMeeting mempertahankan pertemuan yang sama di hari yang sama dan baru naik saat ganti hari',
      () {
        // 1. Hari pertama (belum ada sesi) -> Pertemuan 1
        final day1Fresh = TeacherDashboardScreen.resolveDailySessionMeeting(
          matchingSessions: const [],
          todayKey: '2026-12-16',
        );
        expect(day1Fresh.pertemuanKe, 1);
        expect(day1Fresh.activeTodaySessionId, isNull);
        expect(day1Fresh.reusableTodaySessionId, isNull);

        // 2. Hari pertama ditutup lalu ingin dibuka kembali -> TETAP Pertemuan 1 & reuse ID sesi hari ini
        final day1AfterClose = TeacherDashboardScreen.resolveDailySessionMeeting(
          matchingSessions: [
            (
              id: 'sesi_kelas_xi_a_matematika_2026-12-16_p1',
              data: <String, dynamic>{
                'tanggalKey': '2026-12-16',
                'pertemuanKe': 1,
                'status': 'selesai',
                'isActive': false,
              },
            ),
          ],
          todayKey: '2026-12-16',
        );
        expect(day1AfterClose.pertemuanKe, 1);
        expect(day1AfterClose.activeTodaySessionId, isNull);
        expect(
          day1AfterClose.reusableTodaySessionId,
          'sesi_kelas_xi_a_matematika_2026-12-16_p1',
        );

        // 3. Hari berganti ke 2026-12-17 -> baru naik ke Pertemuan 2
        final day2Fresh = TeacherDashboardScreen.resolveDailySessionMeeting(
          matchingSessions: [
            (
              id: 'sesi_kelas_xi_a_matematika_2026-12-16_p1',
              data: <String, dynamic>{
                'tanggalKey': '2026-12-16',
                'pertemuanKe': 1,
                'status': 'selesai',
                'isActive': false,
              },
            ),
          ],
          todayKey: '2026-12-17',
        );
        expect(day2Fresh.pertemuanKe, 2);
        expect(day2Fresh.reusableTodaySessionId, isNull);

        // 4. Hari ke-2 ditutup & dibuka ulang berkali-kali -> TETAP Pertemuan 2
        final day2Reopen = TeacherDashboardScreen.resolveDailySessionMeeting(
          matchingSessions: [
            (
              id: 'sesi_kelas_xi_a_matematika_2026-12-16_p1',
              data: <String, dynamic>{
                'tanggalKey': '2026-12-16',
                'pertemuanKe': 1,
                'status': 'selesai',
                'isActive': false,
              },
            ),
            (
              id: 'sesi_kelas_xi_a_matematika_2026-12-17_p2',
              data: <String, dynamic>{
                'tanggalKey': '2026-12-17',
                'pertemuanKe': 2,
                'status': 'selesai',
                'isActive': false,
              },
            ),
          ],
          todayKey: '2026-12-17',
        );
        expect(day2Reopen.pertemuanKe, 2);
        expect(
          day2Reopen.reusableTodaySessionId,
          'sesi_kelas_xi_a_matematika_2026-12-17_p2',
        );
      },
    );
  });
}

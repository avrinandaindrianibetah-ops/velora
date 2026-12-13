import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/email_validation_helper.dart';
import 'package:velora/core/utils/user_field_helper.dart';
import 'package:velora/services/attendance_analytics_service.dart';
import 'package:velora/services/erapor_recap_service.dart';
import 'package:velora/services/notification_service.dart';
import 'package:velora/services/school_backup_service.dart';
import 'package:velora/widgets/common/class_level_filter.dart';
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
      'NotificationService.matchesStudent & matchesParent mendukung skema kanonik dan legacy',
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
        // Tidak bocor antar peran (ortu tidak masuk ke siswa)
        expect(
          NotificationService.matchesStudent(
            data: const <String, dynamic>{
              'targetUserId': 'stu_1',
              'targetRole': 'ortu',
            },
            uid: 'stu_1',
            studentKelas: 'Kelas X',
          ),
          isFalse,
        );
        // Kanonik & legacy ortu via targetStudentId / student_uid
        expect(
          NotificationService.matchesParent(
            data: const <String, dynamic>{
              'targetRole': 'ortu',
              'targetStudentId': 'stu_1',
              'type': 'school_message',
            },
            parentUid: 'ortu_1',
            childUid: 'stu_1',
          ),
          isTrue,
        );
        expect(
          NotificationService.matchesParent(
            data: const <String, dynamic>{
              'target_role': 'ortu',
              'student_uid': 'stu_1',
            },
            parentUid: 'ortu_1',
            childUid: 'stu_1',
          ),
          isTrue,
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
  });
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/data/models/security_settings.dart';
import 'package:velora/services/attendance_analytics_service.dart';
import 'package:velora/services/report_export_service.dart';

void main() {
  group('Fitur #1 — Dynamic Geofence & Status Terlambat', () {
    test('SecuritySettings.fromMap memvalidasi koordinat dan field lanjutan', () {
      final SecuritySettings valid = SecuritySettings.fromMap(<String, dynamic>{
        'schoolLat': 1.3102,
        'schoolLng': 124.9081,
        'schoolLocationLabel': 'Kampus Utama SMAN 2 Tondano',
        'schoolRadiusMeters': 200,
        'enableLateTracking': true,
        'lateToleranceMinutes': 20,
        'requireLivenessCheck': true,
      });

      expect(valid.schoolLat, closeTo(1.3102, 0.0001));
      expect(valid.schoolLng, closeTo(124.9081, 0.0001));
      expect(valid.schoolLocationLabel, 'Kampus Utama SMAN 2 Tondano');
      expect(valid.schoolRadiusMeters, 200.0);
      expect(valid.enableLateTracking, isTrue);
      expect(valid.lateToleranceMinutes, 20);
      expect(valid.requireLivenessCheck, isTrue);

      final SecuritySettings invalidCoords =
          SecuritySettings.fromMap(<String, dynamic>{
        'schoolLat': 999.0,
        'schoolLng': 0.0,
        'lateToleranceMinutes': 2,
      });
      expect(invalidCoords.schoolLat, SecuritySettings.defaultSchoolLat);
      expect(invalidCoords.schoolLng, SecuritySettings.defaultSchoolLng);
      expect(invalidCoords.lateToleranceMinutes, 5);
    });

    test('evaluateLateness menghitung tepat waktu vs terlambat secara akurat', () {
      final DateTime sessionStart = DateTime.utc(2026, 8, 17, 0, 0); // 08:00 WITA

      final onTime = SecuritySettings.evaluateLateness(
        checkInTime: sessionStart.add(const Duration(minutes: 12)),
        sessionStartedAt: sessionStart,
        toleranceMinutes: 15,
        enabled: true,
      );
      expect(onTime.isLate, isFalse);
      expect(onTime.lateMinutes, 0);

      final late = SecuritySettings.evaluateLateness(
        checkInTime: sessionStart.add(const Duration(minutes: 24)),
        sessionStartedAt: sessionStart,
        toleranceMinutes: 15,
        enabled: true,
      );
      expect(late.isLate, isTrue);
      expect(late.lateMinutes, 9);

      final disabled = SecuritySettings.evaluateLateness(
        checkInTime: sessionStart.add(const Duration(minutes: 45)),
        sessionStartedAt: sessionStart,
        toleranceMinutes: 15,
        enabled: false,
      );
      expect(disabled.isLate, isFalse);
    });

    test('resolveSessionStartTime memparsing jam awal jadwal WITA ke UTC', () {
      final DateTime ref = DateTime.utc(2026, 8, 17, 1, 0); // 09:00 WITA
      final DateTime? parsed = SecuritySettings.resolveSessionStartTime(
        scheduleTimeRange: '07:30 - 09:00 WITA',
        referenceNow: ref,
      );
      expect(parsed, isNotNull);
      // 07:30 WITA (UTC+8) == 23:30 UTC tanggal sebelumnya
      expect(parsed!.toUtc(), DateTime.utc(2026, 8, 16, 23, 30));
    });
  });

  group('Fitur #4 — Export PDF Resmi & Excel Multi-Sheet', () {
    test('generateOfficialAttendancePdfBytes menghasilkan dokumen PDF valid',
        () async {
      final Uint8List pdfBytes =
          await ReportExportService.generateOfficialAttendancePdfBytes(
        reportTitle: 'Laporan Rekapitulasi Kehadiran Siswa',
        scopeLabel: 'Kelas XI-A',
        periodLabel: 'Agustus 2026',
        teacherOrActorName: 'Ibu Guru Matematika',
        subjectLabel: 'Matematika',
        includeLogo: false,
        recapRows: const <StudentRecapReportRow>[
          StudentRecapReportRow(
            studentName: 'Andi Saputra',
            nisn: '0091234567',
            kelas: 'Kelas XI-A',
            total: 10,
            hadir: 9,
            terlambat: 1,
            izin: 1,
            sakit: 0,
            alpa: 0,
            attendancePercent: 90.0,
            ewsStatus: 'Aman',
          ),
        ],
        detailRows: const <AttendanceDetailReportRow>[
          AttendanceDetailReportRow(
            studentName: 'Andi Saputra',
            nisn: '0091234567',
            kelas: 'Kelas XI-A',
            mapel: 'Matematika',
            status: 'Hadir',
            isLate: true,
            lateMinutes: 6,
            timeDisplay: '07:51 WITA',
            dateDisplay: '17 Agu 2026',
          ),
        ],
      );

      expect(pdfBytes.length, greaterThan(1000));
      expect(ascii.decode(pdfBytes.sublist(0, 5)), '%PDF-');
    });

    test('generateAttendanceExcelBytes menghasilkan workbook .xlsx dengan 2 sheet',
        () {
      final Uint8List xlsxBytes =
          ReportExportService.generateAttendanceExcelBytes(
        reportTitle: 'Rekap Kehadiran Semester',
        scopeLabel: 'Seluruh Kelas',
        periodLabel: 'Agustus 2026',
        recapRows: const <StudentRecapReportRow>[
          StudentRecapReportRow(
            studentName: 'Budi Santoso',
            nisn: '0098887776',
            kelas: 'Kelas X',
            total: 8,
            hadir: 5,
            terlambat: 2,
            izin: 0,
            sakit: 0,
            alpa: 3,
            attendancePercent: 62.5,
            ewsStatus: 'Kritis',
          ),
        ],
        detailRows: const <AttendanceDetailReportRow>[
          AttendanceDetailReportRow(
            studentName: 'Budi Santoso',
            nisn: '0098887776',
            kelas: 'Kelas X',
            mapel: 'Informatika',
            status: 'Hadir',
            isLate: true,
            lateMinutes: 10,
            timeDisplay: '08:10 WITA',
            dateDisplay: '17 Agu 2026',
          ),
        ],
      );

      expect(xlsxBytes.length, greaterThan(500));
      // File .xlsx merupakan kontainer ZIP berawalan 'PK'
      expect(xlsxBytes[0], 0x50);
      expect(xlsxBytes[1], 0x4B);

      final xl.Excel decoded = xl.Excel.decodeBytes(xlsxBytes);
      expect(decoded.tables.keys, contains('Rekap Per Siswa'));
      expect(decoded.tables.keys, contains('Log Kehadiran'));
    });
  });

  group('Fitur #5 — AttendanceAnalyticsService & Early Warning System (EWS)', () {
    test('mendeteksi siswa Kritis, Perhatian, tren 7 hari & normalisasi Kelas X',
        () {
      final DateTime refNow = DateTime.utc(2026, 8, 17, 4, 0); // 12:00 WITA

      final List<({String id, Map<String, dynamic> data})> students = [
        (
          id: 's_kritis',
          data: <String, dynamic>{
            'role': 'siswa',
            'nama_lengkap': 'Rina Kritis',
            'nisn_nip': '001',
            'kelas': 'Kelas X-A', // Legacy Tingkat X -> normalisasi ke Kelas X
          },
        ),
        (
          id: 's_late',
          data: <String, dynamic>{
            'role': 'siswa',
            'nama_lengkap': 'Doni Sering Telat',
            'nisn_nip': '002',
            'kelas': 'Kelas XI-A',
          },
        ),
        (
          id: 's_aman',
          data: <String, dynamic>{
            'role': 'siswa',
            'nama_lengkap': 'Sari Rajin',
            'nisn_nip': '003',
            'kelas': 'Kelas XI-A',
          },
        ),
      ];

      final List<({String id, Map<String, dynamic> data})> records = [
        // Rina: 3 Alpa, 1 Hadir -> Kritis (25%)
        (
          id: 'r1',
          data: <String, dynamic>{
            'siswa_id': 's_kritis',
            'kelas': 'Kelas X',
            'tanggalKey': '2026-08-17',
            'status': 'Hadir',
          },
        ),
        (
          id: 'r2',
          data: <String, dynamic>{
            'siswa_id': 's_kritis',
            'kelas': 'Kelas X',
            'tanggalKey': '2026-08-16',
            'status': 'Alpa',
          },
        ),
        (
          id: 'r3',
          data: <String, dynamic>{
            'siswa_id': 's_kritis',
            'kelas': 'Kelas X',
            'tanggalKey': '2026-08-15',
            'status': 'Alpa',
          },
        ),
        (
          id: 'r4',
          data: <String, dynamic>{
            'siswa_id': 's_kritis',
            'kelas': 'Kelas X',
            'tanggalKey': '2026-08-14',
            'status': 'Alpa',
          },
        ),
        // Doni: 3 Hadir tapi 3x Terlambat -> Perhatian
        (
          id: 'r5',
          data: <String, dynamic>{
            'siswa_id': 's_late',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-17',
            'status': 'Hadir',
            'is_late': true,
          },
        ),
        (
          id: 'r6',
          data: <String, dynamic>{
            'siswa_id': 's_late',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-16',
            'status': 'Hadir',
            'is_late': true,
          },
        ),
        (
          id: 'r7',
          data: <String, dynamic>{
            'siswa_id': 's_late',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-15',
            'status': 'Hadir',
            'is_late': true,
          },
        ),
        // Sari: 3 Hadir tepat waktu -> Aman
        (
          id: 'r8',
          data: <String, dynamic>{
            'siswa_id': 's_aman',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-17',
            'status': 'Hadir',
          },
        ),
        (
          id: 'r9',
          data: <String, dynamic>{
            'siswa_id': 's_aman',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-16',
            'status': 'Hadir',
          },
        ),
        (
          id: 'r10',
          data: <String, dynamic>{
            'siswa_id': 's_aman',
            'kelas': 'Kelas XI-A',
            'tanggalKey': '2026-08-15',
            'status': 'Hadir',
          },
        ),
      ];

      final AttendanceAnalyticsSnapshot snap =
          AttendanceAnalyticsService.compute(
        studentDocs: students,
        attendanceDocs: records,
        trendDays: 7,
        referenceNow: refNow,
      );

      expect(snap.dailyTrend.length, 7);
      expect(snap.dailyTrend.last.dateKey, '2026-08-17');
      expect(snap.dailyTrend.last.hadir, 3);
      expect(snap.totalTerlambat, 3);
      expect(snap.totalAlpa, 3);

      // EWS harus berisi 2 siswa (Rina Kritis di urutan pertama, Doni Perhatian di urutan kedua)
      expect(snap.ewsAlerts.length, 2);
      expect(snap.ewsAlerts[0].studentUid, 's_kritis');
      expect(snap.ewsAlerts[0].severity, EwsSeverity.critical);
      expect(snap.ewsAlerts[0].kelas, 'Kelas X');
      expect(snap.ewsAlerts[1].studentUid, 's_late');
      expect(snap.ewsAlerts[1].severity, EwsSeverity.warning);
      expect(snap.ewsAlerts[1].reasonSummary, contains('Terlambat 3x'));
    });
  });
}

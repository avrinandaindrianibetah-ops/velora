import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/core/utils/user_field_helper.dart';
import 'package:velora/services/academic_calendar_service.dart';
import 'package:velora/services/attendance_dispute_service.dart';
import 'package:velora/services/discipline_points_service.dart';
import 'package:velora/services/document_authenticity_service.dart';
import 'package:velora/services/erapor_recap_service.dart';
import 'package:velora/services/gate_pass_service.dart';
import 'package:velora/services/positive_recognition_service.dart';
import 'package:velora/services/report_export_service.dart';
import 'package:velora/services/school_backup_service.dart';
import 'package:velora/services/teacher_daily_attendance_service.dart';

void main() {
  group('Wave 3 #2 — TeacherDailyAttendanceService', () {
    test('summarizes daily teacher records accurately per teacher', () {
      final List<TeacherDailyAttendanceRecord> records =
          <TeacherDailyAttendanceRecord>[
        const TeacherDailyAttendanceRecord(
          docId: 't1_2026-08-18',
          teacherUid: 't1',
          teacherName: 'Ibu Melly',
          nip: '19800101',
          tanggalKey: '2026-08-18',
          status: TeacherDutyStatus.present,
          checkInWita: '07:05',
        ),
        const TeacherDailyAttendanceRecord(
          docId: 't1_2026-08-19',
          teacherUid: 't1',
          teacherName: 'Ibu Melly',
          nip: '19800101',
          tanggalKey: '2026-08-19',
          status: TeacherDutyStatus.late,
          checkInWita: '07:25',
          lateMinutes: 10,
        ),
        const TeacherDailyAttendanceRecord(
          docId: 't1_2026-08-20',
          teacherUid: 't1',
          teacherName: 'Ibu Melly',
          nip: '19800101',
          tanggalKey: '2026-08-20',
          status: TeacherDutyStatus.officialDuty,
          checkInWita: '-',
        ),
        const TeacherDailyAttendanceRecord(
          docId: 't1_2026-08-21',
          teacherUid: 't1',
          teacherName: 'Ibu Melly',
          nip: '19800101',
          tanggalKey: '2026-08-21',
          status: TeacherDutyStatus.leave,
          checkInWita: '-',
        ),
      ];

      final List<TeacherMonthlySummary> summaries =
          TeacherDailyAttendanceService.summarizeByTeacher(records);
      expect(summaries.length, 1);
      expect(summaries.first.hadirCount, 2);
      expect(summaries.first.lateCount, 1);
      expect(summaries.first.dinasLuarCount, 1);
      expect(summaries.first.izinCount, 1);
      expect(summaries.first.attendanceScorePct, closeTo(75.0, 0.1));
    });
  });

  group('Wave 3 #3 — GatePassService (Digital Gate Pass HMAC QR)', () {
    test('verifies valid Gate Pass QR and rejects expired or tampered QR', () {
      final String qr = GatePassService.generateGatePassQr(
        passId: 'pass_01',
        studentUid: 'siswa_01',
        tanggalKey: '2026-08-18',
      );
      expect(qr, startsWith('VLRGP1|pass_01|'));

      final GatePassQrVerificationResult ok = GatePassService.verifyGatePassQr(
        qr,
        expectedTodayKey: '2026-08-18',
      );
      expect(ok.isValid, isTrue);
      expect(ok.passId, 'pass_01');

      final GatePassQrVerificationResult expired =
          GatePassService.verifyGatePassQr(
        qr,
        expectedTodayKey: '2026-08-19',
      );
      expect(expired.isValid, isFalse);

      final GatePassQrVerificationResult tampered =
          GatePassService.verifyGatePassQr(
        qr.replaceFirst('siswa_01', 'siswa_99'),
      );
      expect(tampered.isValid, isFalse);
    });
  });

  group('Wave 3 #4 — AttendanceDisputeService', () {
    test('validates dispute subject, allowed status, and chronological reason', () {
      expect(
        AttendanceDisputeService.validateDisputeInput(
          subject: 'Matematika',
          requestedStatus: 'Hadir',
          reason: 'Baterai HP habis saat guru membuka sesi.',
        ),
        isNull,
      );
      expect(
        AttendanceDisputeService.validateDisputeInput(
          subject: '',
          requestedStatus: 'Hadir',
          reason: 'Alasan cukup panjang.',
        ),
        isNotNull,
      );
      expect(
        AttendanceDisputeService.validateDisputeInput(
          subject: 'Fisika',
          requestedStatus: 'Alpa',
          reason: 'Alasan cukup panjang.',
        ),
        isNotNull,
      );
    });
  });

  group('Wave 3 #5 — DisciplinePointsService', () {
    test('computes net conduct score and triggers BK intervention at >= 40 violations', () {
      final DisciplineSummary summary = DisciplinePointsService.computeSummary(
        const <DisciplinePointRecord>[
          DisciplinePointRecord(
            id: 'r1',
            studentUid: 's1',
            studentName: 'Andi',
            studentClass: 'Kelas X',
            type: DisciplineRecordType.violation,
            title: 'Bolos jam tengah',
            points: 20,
            tanggalKey: '2026-08-18',
          ),
          DisciplinePointRecord(
            id: 'r2',
            studentUid: 's1',
            studentName: 'Andi',
            studentClass: 'Kelas X',
            type: DisciplineRecordType.violation,
            title: 'Bolos berulang',
            points: 25,
            tanggalKey: '2026-08-19',
          ),
          DisciplinePointRecord(
            id: 'r3',
            studentUid: 's1',
            studentName: 'Andi',
            studentClass: 'Kelas X',
            type: DisciplineRecordType.achievement,
            title: 'Petugas upacara',
            points: 5,
            tanggalKey: '2026-08-20',
          ),
        ],
      );
      expect(summary.totalViolationPoints, 45);
      expect(summary.totalAchievementPoints, 5);
      expect(summary.netScore, 60);
      expect(summary.needsBkIntervention, isTrue);
    });
  });

  group('Wave 3 #9 — EraporRecapService (S/I/A Semester)', () {
    test('deduplicates daily status by priority and excludes calendar holidays', () {
      final List<EraporStudentRow> rows =
          EraporRecapService.computeClassEraporRecap(
        targetClass: 'Kelas X',
        students: const <({String uid, String nama, String nisn, String kelas})>[
          (uid: 's1', nama: 'Budi', nisn: '0091112223', kelas: 'Kelas X'),
        ],
        calendarEvents: const <AcademicCalendarEvent>[
          AcademicCalendarEvent(
            id: 'h1',
            title: 'HUT RI',
            category: AcademicEventCategory.holiday,
            isHoliday: true,
            startDateKey: '2026-08-17',
            endDateKey: '2026-08-17',
          ),
        ],
        attendanceDocs: const <Map<String, dynamic>>[
          // Holiday -> must be excluded
          {'uid': 's1', 'tanggalKey': '2026-08-17', 'status': 'Alpa'},
          // Same day: Alpa + Hadir -> priority Hadir wins!
          {'uid': 's1', 'tanggalKey': '2026-08-18', 'status': 'Alpa'},
          {'uid': 's1', 'tanggalKey': '2026-08-18', 'status': 'Hadir'},
          // Pure Sakit day
          {'uid': 's1', 'tanggalKey': '2026-08-19', 'status': 'Sakit'},
          // Pure Alpa day
          {'uid': 's1', 'tanggalKey': '2026-08-20', 'status': 'Alpa'},
        ],
      );

      expect(rows.length, 1);
      expect(rows.first.hadirDays, 1);
      expect(rows.first.sakitDays, 1);
      expect(rows.first.izinDays, 0);
      expect(rows.first.alpaDays, 1);

      final Uint8List xlsx = EraporRecapService.generateEraporExcelBytes(
        kelas: 'Kelas X',
        academicYear: '2026/2027',
        semester: 'Ganjil',
        rows: rows,
      );
      expect(xlsx.length, greaterThan(100));
    });
  });

  group('Wave 3 #10 — DocumentAuthenticityService (PDF QR Stamp)', () {
    test('creates verifiable HMAC document stamp and rejects tampering', () {
      final IssuedDocumentStamp stamp = DocumentAuthenticityService.createStamp(
        documentType: 'Rekap e-Rapor S/I/A',
        title: 'Rekap Kelas X',
        issuedBy: 'Admin',
        issuedAt: DateTime(2026, 8, 18, 9, 0),
      );
      expect(stamp.docCode, startsWith('VLRDOC-20260818-'));

      final DocumentVerificationResult ok =
          DocumentAuthenticityService.verifyQrPayloadOffline(stamp.qrPayload);
      expect(ok.isValid, isTrue);
      expect(ok.document?.docCode, stamp.docCode);

      final DocumentVerificationResult bad =
          DocumentAuthenticityService.verifyQrPayloadOffline(
        stamp.qrPayload.replaceFirst('2026-08-18', '2026-08-19'),
      );
      expect(bad.isValid, isFalse);
    });
  });

  group('Wave 3 #11 — PositiveRecognitionService', () {
    test('awards 100%, zero Alpa, and 5-day on-time streak badges', () {
      final StudentRecognitionProfile profile =
          PositiveRecognitionService.evaluateStudentRecognition(
        totalSessions: 6,
        hadirCount: 6,
        alpaCount: 0,
        recentEntries: const <({String tanggalKey, String status, bool isLate})>[
          (tanggalKey: '2026-08-18', status: 'Hadir', isLate: false),
          (tanggalKey: '2026-08-19', status: 'Hadir', isLate: false),
          (tanggalKey: '2026-08-20', status: 'Hadir', isLate: false),
          (tanggalKey: '2026-08-21', status: 'Hadir', isLate: false),
          (tanggalKey: '2026-08-22', status: 'Hadir', isLate: false),
        ],
      );
      expect(profile.currentOnTimeStreakDays, 5);
      expect(profile.earnedCount, 4);
    });
  });

  group('Wave 3 #12 — SchoolBackupService & Wave-3 Official PDFs', () {
    test('builds valid JSON master backup snapshot with SHA-256 checksum', () {
      final SchoolBackupSnapshotResult res =
          SchoolBackupService.buildSnapshotFromMaps(
        collectionsData: const <String, List<Map<String, dynamic>>>{
          'users': <Map<String, dynamic>>[
            {'_id': 'u1', 'nama': 'Admin'},
          ],
          'classes': <Map<String, dynamic>>[
            {'_id': 'c1', 'nama': 'Kelas X'},
          ],
        },
        exportedBy: 'Admin',
        generatedAt: DateTime(2026, 8, 18, 10, 0),
      );
      expect(res.totalDocuments, 2);
      expect(res.sha256Checksum.length, 64);
      final Map<String, dynamic> decoded =
          jsonDecode(utf8.decode(res.jsonBytes)) as Map<String, dynamic>;
      expect(decoded['school'], 'SMA Negeri 2 Tondano');
    });

    test('generates valid %PDF- bytes for Teacher Recap PDF and e-Rapor PDF with QR stamp', () async {
      final Uint8List teacherPdf =
          await ReportExportService.generateTeacherAttendancePdfBytes(
        includeLogo: false,
        periodLabel: 'Agustus 2026',
        summaries: const <TeacherMonthlySummary>[
          TeacherMonthlySummary(
            teacherUid: 't1',
            teacherName: 'Ibu Melly',
            nip: '19800101',
            hadirCount: 18,
            lateCount: 1,
            dinasLuarCount: 2,
            izinCount: 0,
          ),
        ],
      );
      expect(utf8.decode(teacherPdf.sublist(0, 5)), '%PDF-');

      final Uint8List eraporPdf =
          await ReportExportService.generateEraporPdfBytes(
        includeLogo: false,
        kelas: 'Kelas X',
        academicYear: '2026/2027',
        semester: 'Ganjil',
        rows: const <EraporStudentRow>[
          EraporStudentRow(
            studentUid: 's1',
            studentName: 'Budi',
            nisn: '0091112223',
            kelas: 'Kelas X',
            hadirDays: 40,
            sakitDays: 1,
            izinDays: 0,
            alpaDays: 0,
          ),
        ],
      );
      expect(utf8.decode(eraporPdf.sublist(0, 5)), '%PDF-');
    });
  });

  group('UserFieldHelper — Firestore nama_lengkap & nisn_nip compatibility', () {
    test('extracts nama_lengkap and nisn_nip ahead of fallback values', () {
      expect(
        UserFieldHelper.extractDisplayName(
          const <String, dynamic>{
            'nama_lengkap': 'Andika Pratama Sondakh',
            'email': 'andika@sman2tondano.sch.id',
          },
          fallback: 'Siswa',
        ),
        'Andika Pratama Sondakh',
      );
      expect(
        UserFieldHelper.extractIdentifier(
          const <String, dynamic>{'nisn_nip': '0091234567'},
        ),
        '0091234567',
      );
    });
  });
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:velora/services/academic_calendar_service.dart';
import 'package:velora/services/bulk_user_import_service.dart';
import 'package:velora/services/class_promotion_service.dart';
import 'package:velora/services/ews_counseling_service.dart';
import 'package:velora/services/face_profile_service.dart';
import 'package:velora/services/gate_attendance_service.dart';
import 'package:velora/services/report_export_service.dart';
import 'package:velora/services/schedule_reminder_service.dart';
import 'package:velora/services/student_id_card_service.dart';
import 'package:velora/services/teaching_journal_service.dart';

void main() {
  group('1. AcademicCalendarService', () {
    final List<AcademicCalendarEvent> sampleEvents = <AcademicCalendarEvent>[
      const AcademicCalendarEvent(
        id: 'h1',
        title: 'Hari Kemerdekaan RI',
        category: AcademicEventCategory.holiday,
        isHoliday: true,
        startDateKey: '2026-08-17',
        endDateKey: '2026-08-17',
      ),
      const AcademicCalendarEvent(
        id: 'e1',
        title: 'PTS Ganjil',
        category: AcademicEventCategory.exam,
        isHoliday: false,
        startDateKey: '2026-09-21',
        endDateKey: '2026-09-25',
      ),
    ];

    test('detects holiday dates and non-holiday school events accurately', () {
      expect(
        AcademicCalendarService.isHolidayDate(
          DateTime(2026, 8, 17),
          sampleEvents,
          alreadyWita: true,
        ),
        isTrue,
      );
      expect(
        AcademicCalendarService.isHolidayDate(
          DateTime(2026, 9, 22),
          sampleEvents,
          alreadyWita: true,
        ),
        isFalse,
      );
      final AcademicCalendarEvent? exam =
          AcademicCalendarService.findEventForDate(
        DateTime(2026, 9, 23),
        sampleEvents,
        alreadyWita: true,
      );
      expect(exam?.title, 'PTS Ganjil');
    });

    test('counts working days excluding weekends and calendar holidays', () {
      // 17 Aug 2026 (Mon, Holiday) .. 21 Aug 2026 (Fri) => 4 working days
      final int workingDays =
          AcademicCalendarService.countWorkingDaysExcludingHolidays(
        start: DateTime(2026, 8, 17),
        end: DateTime(2026, 8, 21),
        events: sampleEvents,
      );
      expect(workingDays, 4);
    });
  });

  group('2. EwsCounselingService', () {
    test('normalizes Indonesian phone numbers to international 62 format', () {
      expect(
        EwsCounselingService.normalizeIndonesiaWhatsAppPhone('0812-3456-7890'),
        '6281234567890',
      );
      expect(
        EwsCounselingService.normalizeIndonesiaWhatsAppPhone('+62 821 9999 0000'),
        '6282199990000',
      );
      expect(
        EwsCounselingService.normalizeIndonesiaWhatsAppPhone('85211112222'),
        '6285211112222',
      );
    });

    test('assigns correct warning level & constructs WhatsApp deep link', () {
      expect(
        EwsCounselingService.recommendedWarningLevel(
          attendancePercent: 70.0,
          alpaCount: 4,
        ),
        contains('SP 2'),
      );
      expect(
        EwsCounselingService.recommendedWarningLevel(
          attendancePercent: 82.0,
          alpaCount: 2,
        ),
        contains('SP 1'),
      );

      final String msg = EwsCounselingService.buildWhatsAppParentMessage(
        studentName: 'Budi Santoso',
        kelas: 'Kelas XI-A',
        attendancePercent: 72.5,
        alpaCount: 4,
        warningLevel: 'SP 2 / Surat Panggilan Orang Tua',
        counselingNote: 'Mohon hadir ke ruang BK.',
        senderName: 'Ibu Melly',
      );
      final String link = EwsCounselingService.buildWhatsAppDeepLink(
        rawPhone: '08123456789',
        message: msg,
      );
      expect(link, startsWith('https://wa.me/628123456789?text='));
      expect(msg, contains('SMA Negeri 2 Tondano'));
    });
  });

  group('3. ClassPromotionService', () {
    test('suggests next rombel across 7 official classes and graduates XII', () {
      expect(ClassPromotionService.suggestNextClass('Kelas X'), 'Kelas XI-A');
      expect(ClassPromotionService.suggestNextClass('Kelas XI-A'), 'Kelas XII-A');
      expect(ClassPromotionService.suggestNextClass('Kelas XI-B'), 'Kelas XII-B');
      expect(ClassPromotionService.suggestNextClass('Kelas XI-C'), 'Kelas XII-C');
      expect(ClassPromotionService.suggestNextClass('Kelas XII-A'), isNull);
      expect(ClassPromotionService.suggestNextClass('Kelas XII-C'), isNull);
      expect(
        ClassPromotionService.suggestNextAcademicYear('2026/2027'),
        '2027/2028',
      );
    });
  });

  group('4. GateAttendanceService', () {
    test('evaluates 07:15 WITA cutoff for Tepat Waktu vs Terlambat', () {
      final GateLatenessResult onTime =
          GateAttendanceService.evaluateGateLateness(
        DateTime(2026, 8, 18, 7, 15),
      );
      expect(onTime.isLate, isFalse);
      expect(onTime.lateMinutes, 0);
      expect(onTime.statusLabel, 'Tepat Waktu');

      final GateLatenessResult late =
          GateAttendanceService.evaluateGateLateness(
        DateTime(2026, 8, 18, 7, 27),
      );
      expect(late.isLate, isTrue);
      expect(late.lateMinutes, 12);
      expect(late.statusLabel, 'Terlambat');
    });
  });

  group('5. FaceProfileService (1-to-1 Verification)', () {
    test('produces high similarity for identical bytes and flags low match', () {
      final Uint8List photoA = Uint8List.fromList(
        List<int>.generate(2048, (i) => (i * 13 + 37) % 256),
      );
      final Uint8List photoB = Uint8List.fromList(
        List<int>.generate(2048, (i) => i < 1024 ? 10 : 245),
      );

      final List<double> sigA =
          FaceProfileService.extractLightweightSignature(photoA);
      final List<double> sigB =
          FaceProfileService.extractLightweightSignature(photoB);

      expect(sigA.length, 24);
      final double selfScore =
          FaceProfileService.computeCosineSimilarityPercent(sigA, sigA);
      expect(selfScore, greaterThanOrEqualTo(99.5));

      final FaceMatchEvaluation passed =
          FaceProfileService.evaluateFaceMatch(selfScore);
      expect(passed.passed, isTrue);
      expect(passed.needsTeacherReview, isFalse);

      final double diffScore =
          FaceProfileService.computeCosineSimilarityPercent(sigA, sigB);
      expect(diffScore, lessThan(selfScore));

      final FaceMatchEvaluation flagged =
          FaceProfileService.evaluateFaceMatch(58.0);
      expect(flagged.passed, isFalse);
      expect(flagged.needsTeacherReview, isTrue);
      expect(flagged.label, contains('Perlu Review Guru'));
    });
  });

  group('6. StudentIdCardService (HMAC QR)', () {
    test('generates verifiable HMAC QR and rejects tampered payloads', () {
      final String qr = StudentIdCardService.generateIdQrPayload(
        uid: 'uid_siswa_01',
        nisn: '0091234567',
        kelas: 'Kelas XI-A',
        nama: 'Andika Sondakh',
      );
      expect(qr, startsWith('VLRID1|uid_siswa_01|'));

      final StudentIdQrVerificationResult ok =
          StudentIdCardService.verifyIdQrPayload(qr);
      expect(ok.isValid, isTrue);
      expect(ok.data?.nama, 'Andika Sondakh');
      expect(ok.data?.kelas, 'Kelas XI-A');

      final String tampered = qr.replaceFirst('Kelas XI-A', 'Kelas XII-C');
      final StudentIdQrVerificationResult bad =
          StudentIdCardService.verifyIdQrPayload(tampered);
      expect(bad.isValid, isFalse);
    });
  });

  group('7. ScheduleReminderService', () {
    test('detects upcoming sessions within 10-minute reminder window', () {
      final List<Map<String, dynamic>> schedules = <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 's1',
          'mataPelajaran': 'Matematika',
          'kelas': 'Kelas X',
          'jam': '07:30 - 09:00',
          'ruangan': 'R-101',
        },
        <String, dynamic>{
          'id': 's2',
          'mataPelajaran': 'Biologi',
          'kelas': 'Kelas X',
          'jam': '10:00 - 11:30',
          'ruangan': 'Lab IPA',
        },
      ];

      final List<UpcomingScheduleReminder> found =
          ScheduleReminderService.findUpcomingSessionsWithinWindow(
        todaySchedules: schedules,
        nowWita: DateTime(2026, 8, 18, 7, 22),
        leadMinutes: 10,
      );
      expect(found.length, 1);
      expect(found.first.subject, 'Matematika');
      expect(found.first.minutesUntilStart, 8);
    });
  });

  group('8. BulkUserImportService (PPDB Excel & CSV)', () {
    test('generates Excel/CSV templates and validates rows & duplicates', () {
      final Uint8List xlsxBytes =
          BulkUserImportService.generateExcelTemplateBytes();
      expect(xlsxBytes.length, greaterThan(100));

      final BulkImportParseResult fromXlsx =
          BulkUserImportService.parseAndValidateExcel(bytes: xlsxBytes);
      expect(fromXlsx.validCount, 2);
      expect(fromXlsx.errorCount, 0);

      const String mixedCsv =
          'Nama Lengkap,NISN,Email,Kelas,Tahun Ajaran,Semester\n'
          'Siti Rahmawati,0098887771,siti@sman2tondano.sch.id,Kelas X,2026/2027,Ganjil\n'
          'Duplicate User,0098887771,invalid-email,Kelas Z-99,2026/2027,Ganjil\n';
      final BulkImportParseResult fromCsv =
          BulkUserImportService.parseAndValidateCsv(csvContent: mixedCsv);
      expect(fromCsv.validCount, 1);
      expect(fromCsv.errorCount, 1);
      expect(fromCsv.rows[1].errors.length, greaterThanOrEqualTo(3));
    });
  });

  group('9. Official PDF Generators (Journal, Summons, Executive)', () {
    test('generates valid %PDF- bytes for all 3 new official documents', () async {
      final Uint8List journalPdf =
          await ReportExportService.generateTeachingJournalPdfBytes(
        includeLogo: false,
        teacherName: 'Ibu Melly',
        periodLabel: 'Semester Ganjil 2026/2027',
        journals: const <TeachingJournalEntry>[
          TeachingJournalEntry(
            id: 'j1',
            sessionId: 's1',
            scheduleId: 'sch1',
            teacherUid: 't1',
            teacherName: 'Ibu Melly',
            className: 'Kelas XI-A',
            subject: 'Matematika',
            tanggalKey: '2026-08-18',
            pertemuanKe: 1,
            materiPokok: 'Trigonometri Dasar',
            ringkasanKegiatan: 'Diskusi & latihan soal',
            catatanKelas: 'Kondusif',
            hadirCount: 28,
            izinCount: 1,
            sakitCount: 1,
            alpaCount: 0,
          ),
        ],
      );
      expect(utf8.decode(journalPdf.sublist(0, 5)), '%PDF-');

      final Uint8List summonsPdf =
          await ReportExportService.generateParentSummonsPdfBytes(
        includeLogo: false,
        studentName: 'Budi Santoso',
        nisn: '0091234567',
        kelas: 'Kelas XI-A',
        attendancePercent: 71.0,
        alpaCount: 4,
        warningLevel: 'SP 2 / Surat Panggilan Orang Tua',
        counselingNote: 'Orang tua dimohon hadir konsultasi BK.',
        waliKelasName: 'Ibu Melly',
      );
      expect(utf8.decode(summonsPdf.sublist(0, 5)), '%PDF-');

      final Uint8List execPdf =
          await ReportExportService.generateExecutiveMonthlyPdfBytes(
        includeLogo: false,
        periodLabel: 'Agustus 2026',
        totalStudents: 210,
        totalTeachers: 19,
        schoolAttendancePct: 93.4,
        gateCheckInToday: 198,
        activeSessionsToday: 7,
        ewsStudentCount: 4,
        classStats: const <({String kelas, int siswa, double pct, int alpa})>[
          (kelas: 'Kelas X', siswa: 30, pct: 95.0, alpa: 1),
          (kelas: 'Kelas XI-A', siswa: 30, pct: 91.5, alpa: 3),
        ],
      );
      expect(utf8.decode(execPdf.sublist(0, 5)), '%PDF-');
    });
  });
}

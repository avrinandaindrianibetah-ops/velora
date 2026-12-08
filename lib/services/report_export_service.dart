import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show ByteData, Uint8List, rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../core/theme/app_typography.dart';
import '../core/utils/platform_io_helper.dart';
import '../widgets/common/velora_responsive_containers.dart';
import 'document_authenticity_service.dart';
import 'erapor_recap_service.dart';
import 'teacher_daily_attendance_service.dart';
import 'teaching_journal_service.dart';

enum ReportExportFormat { pdf, excel, csv }

class AttendanceDetailReportRow {
  final String studentName;
  final String nisn;
  final String kelas;
  final String mapel;
  final String status;
  final bool isLate;
  final int lateMinutes;
  final String timeDisplay;
  final String dateDisplay;
  final String verificationStatus;
  final String note;

  const AttendanceDetailReportRow({
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.mapel,
    required this.status,
    this.isLate = false,
    this.lateMinutes = 0,
    required this.timeDisplay,
    this.dateDisplay = '',
    this.verificationStatus = '',
    this.note = '',
  });

  String get statusWithLateness =>
      (status == 'Hadir' && isLate) ? 'Hadir (Terlambat +$lateMinutes mnt)' : status;
}

class StudentRecapReportRow {
  final String studentName;
  final String nisn;
  final String kelas;
  final int total;
  final int hadir;
  final int terlambat;
  final int izin;
  final int sakit;
  final int alpa;
  final double attendancePercent;
  final String ewsStatus;

  const StudentRecapReportRow({
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.total,
    required this.hadir,
    this.terlambat = 0,
    required this.izin,
    required this.sakit,
    required this.alpa,
    required this.attendancePercent,
    required this.ewsStatus,
  });
}

/// Layanan generator & berbagi laporan resmi SMA Negeri 2 Tondano
/// dalam format PDF Resmi (berkop surat + blok tanda tangan) dan Excel (`.xlsx`).
class ReportExportService {
  ReportExportService._();

  static const PdfColor _pdfNavy = PdfColor.fromInt(0xFF0B1F4B);
  static const PdfColor _pdfBlueSoft = PdfColor.fromInt(0xFFEAF2FF);
  static const PdfColor _pdfBorder = PdfColor.fromInt(0xFFCBD5E1);
  static const PdfColor _pdfStripe = PdfColor.fromInt(0xFFF8FAFC);
  static const PdfColor _pdfMuted = PdfColor.fromInt(0xFF475569);

  static String formatWitaDateLong(DateTime dt) {
    const List<String> months = <String>[
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    return '${wita.day} ${months[(wita.month - 1).clamp(0, 11)]} ${wita.year}';
  }

  static String formatWitaDateTimeStamp(DateTime dt) {
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
    final String hh = wita.hour.toString().padLeft(2, '0');
    final String mm = wita.minute.toString().padLeft(2, '0');
    return '${formatWitaDateLong(dt)}, $hh:$mm WITA';
  }

  static String sanitizeFileSegment(String raw) {
    final String cleaned = raw
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'VELORA' : cleaned;
  }

  static Future<pw.MemoryImage?> _tryLoadSchoolLogo() async {
    try {
      final ByteData data = await rootBundle.load('assets/app_logo.png');
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static String _pdfSafeText(String raw) {
    return raw
        .replaceAll('\u2022', ' - ')
        .replaceAll('\u2014', '-')
        .replaceAll('\u2013', '-')
        .replaceAll('\u2265', '>=')
        .replaceAll('\u2264', '<=');
  }

  /// Menghasilkan berkas PDF resmi A4 berkop surat SMA Negeri 2 Tondano
  /// lengkap dengan tabel rekap, ringkasan KPI, dan blok tanda tangan.
  static Future<Uint8List> generateOfficialAttendancePdfBytes({
    required String reportTitle,
    required String scopeLabel,
    required String periodLabel,
    String? teacherOrActorName,
    String? subjectLabel,
    String? signerRoleLabel,
    List<StudentRecapReportRow> recapRows = const <StudentRecapReportRow>[],
    List<AttendanceDetailReportRow> detailRows =
        const <AttendanceDetailReportRow>[],
    DateTime? generatedAt,
    bool includeLogo = true,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;

    // Hitung KPI gabungan dari recapRows atau detailRows
    int totalHadir = 0;
    int totalTerlambat = 0;
    int totalIzin = 0;
    int totalSakit = 0;
    int totalAlpa = 0;
    if (recapRows.isNotEmpty) {
      for (final StudentRecapReportRow r in recapRows) {
        totalHadir += r.hadir;
        totalTerlambat += r.terlambat;
        totalIzin += r.izin;
        totalSakit += r.sakit;
        totalAlpa += r.alpa;
      }
    } else {
      for (final AttendanceDetailReportRow d in detailRows) {
        switch (d.status) {
          case 'Hadir':
            totalHadir++;
            if (d.isLate) totalTerlambat++;
            break;
          case 'Izin':
            totalIzin++;
            break;
          case 'Sakit':
            totalSakit++;
            break;
          case 'Alpa':
            totalAlpa++;
            break;
        }
      }
    }
    final int grandTotal = totalHadir + totalIzin + totalSakit + totalAlpa;
    final double avgPercent =
        grandTotal > 0 ? (totalHadir / grandTotal) * 100.0 : 0.0;

    final pw.Document doc = pw.Document(
      title: reportTitle,
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        footer: (pw.Context ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 10),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _pdfBorder, width: 0.6),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                _pdfSafeText(
                  'Dicetak melalui VELORA SMA Negeri 2 Tondano | ${formatWitaDateTimeStamp(now)}',
                ),
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
              ),
              pw.Text(
                'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
              ),
            ],
          ),
        ),
        build: (pw.Context ctx) => <pw.Widget>[
          // KOP SURAT RESMI SEKOLAH
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              if (logoImage != null)
                pw.Container(
                  width: 50,
                  height: 50,
                  margin: const pw.EdgeInsets.only(right: 12),
                  child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'PEMERINTAH PROVINSI SULAWESI UTARA',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                    pw.Text(
                      'DINAS PENDIDIKAN DAERAH',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'SMA NEGERI 2 TONDANO',
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Sistem Monitoring Kehadiran Digital VELORA | Tondano, Kabupaten Minahasa',
                      style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                    ),
                  ],
                ),
              ),
              if (logoImage != null) pw.SizedBox(width: 50),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(height: 2, color: _pdfNavy),
          pw.SizedBox(height: 2),
          pw.Container(height: 0.7, color: _pdfMuted),
          pw.SizedBox(height: 14),

          // JUDUL LAPORAN
          pw.Center(
            child: pw.Text(
              reportTitle.toUpperCase(),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                fontSize: 12.5,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
          pw.SizedBox(height: 10),

          // METADATA RINGKAS
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _pdfStripe,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBorder, width: 0.7),
            ),
            child: pw.Column(
              children: [
                _pdfMetaRow('Cakupan / Kelas', scopeLabel),
                _pdfMetaRow('Periode / Tanggal', periodLabel),
                if (subjectLabel != null && subjectLabel.trim().isNotEmpty)
                  _pdfMetaRow('Mata Pelajaran', subjectLabel.trim()),
                if (teacherOrActorName != null &&
                    teacherOrActorName.trim().isNotEmpty)
                  _pdfMetaRow('Pengampu / Pencetak', teacherOrActorName.trim()),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // BAR RINGKASAN KPI
          pw.Row(
            children: [
              _pdfKpiBox('Hadir', '$totalHadir'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Terlambat', '$totalTerlambat'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Izin', '$totalIzin'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Sakit', '$totalSakit'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Alpa', '$totalAlpa'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Kehadiran', '${avgPercent.toStringAsFixed(1)}%'),
            ],
          ),
          pw.SizedBox(height: 14),

          // TABEL 1: REKAP PER SISWA (bila tersedia)
          if (recapRows.isNotEmpty) ...[
            pw.Text(
              'A. Rekapitulasi Kehadiran Per Siswa',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
              headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.2),
              oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
              cellAlignment: pw.Alignment.centerLeft,
              columnWidths: <int, pw.TableColumnWidth>{
                0: const pw.FixedColumnWidth(24),
                1: const pw.FlexColumnWidth(2.6),
                2: const pw.FlexColumnWidth(1.5),
                3: const pw.FlexColumnWidth(1.1),
                4: const pw.FixedColumnWidth(28),
                5: const pw.FixedColumnWidth(28),
                6: const pw.FixedColumnWidth(26),
                7: const pw.FixedColumnWidth(28),
                8: const pw.FixedColumnWidth(28),
                9: const pw.FixedColumnWidth(40),
                10: const pw.FlexColumnWidth(1.1),
              },
              headers: const <String>[
                'No',
                'Nama Siswa',
                'NISN',
                'Kelas',
                'H',
                'T',
                'I',
                'S',
                'A',
                '%',
                'Status',
              ],
              data: List<List<String>>.generate(recapRows.length, (int i) {
                final StudentRecapReportRow r = recapRows[i];
                return <String>[
                  '${i + 1}',
                  r.studentName,
                  r.nisn.isNotEmpty ? r.nisn : '-',
                  r.kelas.isNotEmpty ? r.kelas : '-',
                  '${r.hadir}',
                  '${r.terlambat}',
                  '${r.izin}',
                  '${r.sakit}',
                  '${r.alpa}',
                  '${r.attendancePercent.toStringAsFixed(0)}%',
                  r.ewsStatus,
                ];
              }),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Keterangan: H = Hadir, T = Terlambat (bagian dari Hadir), I = Izin, S = Sakit, A = Alpa.',
              style: const pw.TextStyle(fontSize: 7.5, color: _pdfMuted),
            ),
            pw.SizedBox(height: 14),
          ],

          // TABEL 2: RINCIAN HARIAN / SESI (bila tersedia)
          if (detailRows.isNotEmpty) ...[
            pw.Text(
              recapRows.isNotEmpty
                  ? 'B. Rincian Log Kehadiran'
                  : 'Rincian Kehadiran Siswa',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
              headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.2),
              oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
              cellAlignment: pw.Alignment.centerLeft,
              columnWidths: <int, pw.TableColumnWidth>{
                0: const pw.FixedColumnWidth(24),
                1: const pw.FlexColumnWidth(2.4),
                2: const pw.FlexColumnWidth(1.4),
                3: const pw.FlexColumnWidth(1.1),
                4: const pw.FlexColumnWidth(1.8),
                5: const pw.FlexColumnWidth(1.6),
                6: const pw.FlexColumnWidth(1.1),
              },
              headers: const <String>[
                'No',
                'Nama Siswa',
                'NISN',
                'Kelas',
                'Mata Pelajaran',
                'Status',
                'Waktu',
              ],
              data: List<List<String>>.generate(detailRows.length, (int i) {
                final AttendanceDetailReportRow d = detailRows[i];
                return <String>[
                  '${i + 1}',
                  d.studentName,
                  d.nisn.isNotEmpty ? d.nisn : '-',
                  d.kelas.isNotEmpty ? d.kelas : '-',
                  d.mapel.isNotEmpty ? d.mapel : '-',
                  d.statusWithLateness,
                  d.timeDisplay.isNotEmpty ? d.timeDisplay : '-',
                ];
              }),
            ),
            pw.SizedBox(height: 16),
          ],

          // BLOK TANDA TANGAN RESMI
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 210,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'Mengetahui,',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    pw.Text(
                      'Kepala SMA Negeri 2 Tondano',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 46),
                    pw.Container(width: 150, height: 0.7, color: _pdfNavy),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'NIP. ________________________',
                      style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(
                width: 210,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'Tondano, ${formatWitaDateLong(now)}',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    pw.Text(
                      signerRoleLabel ?? 'Guru Pengampu / Wali Kelas',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 46),
                    pw.Text(
                      (teacherOrActorName != null &&
                              teacherOrActorName.trim().isNotEmpty)
                          ? teacherOrActorName.trim()
                          : '________________________',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Container(width: 150, height: 0.7, color: _pdfNavy),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'NIP. ________________________',
                      style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfMetaRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 115,
            child: pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8.8, color: _pdfMuted),
            ),
          ),
          pw.Text(': ', style: const pw.TextStyle(fontSize: 8.8)),
          pw.Expanded(
            child: pw.Text(
              _pdfSafeText(value),
              style: pw.TextStyle(
                fontSize: 8.8,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pdfKpiBox(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: pw.BoxDecoration(
          color: _pdfBlueSoft,
          borderRadius: pw.BorderRadius.circular(5),
        ),
        child: pw.Column(
          children: [
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 7.5, color: _pdfMuted),
            ),
          ],
        ),
      ),
    );
  }

  /// Menghasilkan berkas Microsoft Excel (`.xlsx`) multi-sheet:
  /// - Sheet `Rekap Per Siswa`
  /// - Sheet `Log Kehadiran`
  static Uint8List generateAttendanceExcelBytes({
    required String reportTitle,
    required String scopeLabel,
    required String periodLabel,
    String? teacherOrActorName,
    List<StudentRecapReportRow> recapRows = const <StudentRecapReportRow>[],
    List<AttendanceDetailReportRow> detailRows =
        const <AttendanceDetailReportRow>[],
  }) {
    final xl.Excel workbook = xl.Excel.createExcel();
    final String defaultSheet = workbook.getDefaultSheet() ?? 'Sheet1';

    final xl.CellStyle headerStyle = xl.CellStyle(
      bold: true,
      backgroundColorHex: xl.ExcelColor.fromHexString('#0B1F4B'),
      fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    );

    if (recapRows.isNotEmpty) {
      workbook.rename(defaultSheet, 'Rekap Per Siswa');
      final xl.Sheet sheet = workbook['Rekap Per Siswa'];
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('SMA NEGERI 2 TONDANO — $reportTitle'),
      ]);
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('Cakupan: $scopeLabel'),
        xl.TextCellValue('Periode: $periodLabel'),
        if (teacherOrActorName != null && teacherOrActorName.trim().isNotEmpty)
          xl.TextCellValue('Pengampu: ${teacherOrActorName.trim()}'),
      ]);
      sheet.appendRow(const <xl.CellValue?>[]);
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('No'),
        xl.TextCellValue('Nama Siswa'),
        xl.TextCellValue('NISN'),
        xl.TextCellValue('Kelas'),
        xl.TextCellValue('Total'),
        xl.TextCellValue('Hadir'),
        xl.TextCellValue('Terlambat'),
        xl.TextCellValue('Izin'),
        xl.TextCellValue('Sakit'),
        xl.TextCellValue('Alpa'),
        xl.TextCellValue('Persentase (%)'),
        xl.TextCellValue('Status EWS'),
      ]);
      for (int col = 0; col < 12; col++) {
        sheet
            .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3))
            .cellStyle = headerStyle;
      }

      for (int i = 0; i < recapRows.length; i++) {
        final StudentRecapReportRow r = recapRows[i];
        sheet.appendRow(<xl.CellValue?>[
          xl.IntCellValue(i + 1),
          xl.TextCellValue(r.studentName),
          xl.TextCellValue(r.nisn),
          xl.TextCellValue(r.kelas),
          xl.IntCellValue(r.total),
          xl.IntCellValue(r.hadir),
          xl.IntCellValue(r.terlambat),
          xl.IntCellValue(r.izin),
          xl.IntCellValue(r.sakit),
          xl.IntCellValue(r.alpa),
          xl.DoubleCellValue(double.parse(r.attendancePercent.toStringAsFixed(1))),
          xl.TextCellValue(r.ewsStatus),
        ]);
      }
    }

    if (detailRows.isNotEmpty) {
      const String targetName = 'Log Kehadiran';
      if (recapRows.isEmpty) {
        workbook.rename(defaultSheet, targetName);
      }
      final xl.Sheet sheet = workbook[targetName];
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('SMA NEGERI 2 TONDANO — $reportTitle'),
      ]);
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('Cakupan: $scopeLabel'),
        xl.TextCellValue('Periode: $periodLabel'),
      ]);
      sheet.appendRow(const <xl.CellValue?>[]);
      sheet.appendRow(<xl.CellValue?>[
        xl.TextCellValue('No'),
        xl.TextCellValue('Nama Siswa'),
        xl.TextCellValue('NISN'),
        xl.TextCellValue('Kelas'),
        xl.TextCellValue('Mata Pelajaran'),
        xl.TextCellValue('Status'),
        xl.TextCellValue('Terlambat (Menit)'),
        xl.TextCellValue('Tanggal'),
        xl.TextCellValue('Waktu WITA'),
        xl.TextCellValue('Verifikasi'),
        xl.TextCellValue('Catatan'),
      ]);
      for (int col = 0; col < 11; col++) {
        sheet
            .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 3))
            .cellStyle = headerStyle;
      }

      for (int i = 0; i < detailRows.length; i++) {
        final AttendanceDetailReportRow d = detailRows[i];
        sheet.appendRow(<xl.CellValue?>[
          xl.IntCellValue(i + 1),
          xl.TextCellValue(d.studentName),
          xl.TextCellValue(d.nisn),
          xl.TextCellValue(d.kelas),
          xl.TextCellValue(d.mapel),
          xl.TextCellValue(d.status),
          xl.IntCellValue(d.isLate ? d.lateMinutes : 0),
          xl.TextCellValue(d.dateDisplay),
          xl.TextCellValue(d.timeDisplay),
          xl.TextCellValue(d.verificationStatus),
          xl.TextCellValue(d.note),
        ]);
      }
    }

    final List<int>? encoded = workbook.encode();
    return Uint8List.fromList(encoded ?? <int>[]);
  }

  /// Menampilkan modal adaptif pemilihan format ekspor (PDF Resmi / Excel / CSV):
  /// Dialog terpusat pada Desktop/Tablet, dan Bottom Sheet pada Mobile.
  static Future<ReportExportFormat?> showExportFormatSheet(
    BuildContext context, {
    String title = 'Pilih Format Ekspor Laporan',
  }) {
    const Color navyDark = Color(0xFF0B1F4B);
    return showVeloraAdaptiveModal<ReportExportFormat>(
      context: context,
      maxWidth: 500,
      builder: (BuildContext ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const VeloraModalDragHandle(
                  mobileMargin: EdgeInsets.only(bottom: 10),
                  desktopTopSpacing: 6,
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppTypography.sectionTitle(color: navyDark),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Laporan langsung siap dibagikan melalui WhatsApp, email, atau dicetak.',
                            style: AppTypography.supporting(
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFF4F7FB),
                        foregroundColor: navyDark,
                        minimumSize: const Size(34, 34),
                        padding: const EdgeInsets.all(6),
                      ),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _exportOptionTile(
                  context: ctx,
                  icon: Icons.picture_as_pdf_rounded,
                  iconColor: const Color(0xFFDC2626),
                  iconBg: const Color(0xFFFEF2F2),
                  title: 'PDF Resmi Berkop Sekolah (.pdf)',
                  subtitle:
                      'Siap cetak A4 lengkap dengan kop SMA Negeri 2 Tondano & blok tanda tangan',
                  format: ReportExportFormat.pdf,
                ),
                const SizedBox(height: 8),
                _exportOptionTile(
                  context: ctx,
                  icon: Icons.table_view_rounded,
                  iconColor: const Color(0xFF15803D),
                  iconBg: const Color(0xFFE1F7EE),
                  title: 'Excel Multi-Sheet (.xlsx)',
                  subtitle:
                      'Rekap per siswa & log harian siap olah di Microsoft Excel / Google Sheets',
                  format: ReportExportFormat.excel,
                ),
                const SizedBox(height: 8),
                _exportOptionTile(
                  context: ctx,
                  icon: Icons.description_outlined,
                  iconColor: const Color(0xFF1E5AA8),
                  iconBg: const Color(0xFFEAF2FF),
                  title: 'CSV Standar (.csv)',
                  subtitle: 'Format tabel teks ringan untuk impor sistem lain',
                  format: ReportExportFormat.csv,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Widget _exportOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required ReportExportFormat format,
  }) {
    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(format),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: iconColor, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.cardTitle(
                        fontSize: 13.5,
                        color: const Color(0xFF0B1F4B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTypography.supporting(
                        fontSize: 11.5,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppTypography.inkHint,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> shareBinaryReport({
    required BuildContext context,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    required String subject,
    required String text,
  }) async {
    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    final Rect? shareOrigin = renderBox != null
        ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
        : null;

    final XFile xFile = await buildBinaryExportXFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
    );

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[xFile],
        subject: subject,
        text: text,
        sharePositionOrigin: shareOrigin,
      ),
    );
  }

  static List<pw.Widget> _buildStandardLetterhead(pw.MemoryImage? logoImage) {
    return <pw.Widget>[
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (logoImage != null)
            pw.Container(
              width: 50,
              height: 50,
              margin: const pw.EdgeInsets.only(right: 12),
              child: pw.Image(logoImage, fit: pw.BoxFit.contain),
            ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  'PEMERINTAH PROVINSI SULAWESI UTARA',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.Text(
                  'DINAS PENDIDIKAN DAERAH',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'SMA NEGERI 2 TONDANO',
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Sistem Monitoring Kehadiran Digital VELORA | Tondano, Kabupaten Minahasa',
                  style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                ),
              ],
            ),
          ),
          if (logoImage != null) pw.SizedBox(width: 50),
        ],
      ),
      pw.SizedBox(height: 8),
      pw.Container(height: 2, color: _pdfNavy),
      pw.SizedBox(height: 2),
      pw.Container(height: 0.7, color: _pdfMuted),
      pw.SizedBox(height: 14),
    ];
  }

  /// Menghasilkan PDF Resmi Berita Acara & Jurnal Mengajar Guru SMA Negeri 2 Tondano.
  static Future<Uint8List> generateTeachingJournalPdfBytes({
    required List<TeachingJournalEntry> journals,
    required String teacherName,
    required String periodLabel,
    DateTime? generatedAt,
    bool includeLogo = true,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;

    int sumHadir = 0;
    int sumIzin = 0;
    int sumSakit = 0;
    int sumAlpa = 0;
    for (final TeachingJournalEntry j in journals) {
      sumHadir += j.hadirCount;
      sumIzin += j.izinCount;
      sumSakit += j.sakitCount;
      sumAlpa += j.alpaCount;
    }

    final pw.Document doc = pw.Document(
      title: 'Jurnal Mengajar Guru - $teacherName',
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        footer: (pw.Context ctx) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 8),
          padding: const pw.EdgeInsets.only(top: 5),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _pdfBorder, width: 0.6),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                _pdfSafeText(
                  'Jurnal Mengajar VELORA | ${formatWitaDateTimeStamp(now)}',
                ),
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
              ),
              pw.Text(
                'Halaman ${ctx.pageNumber} dari ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
              ),
            ],
          ),
        ),
        build: (pw.Context ctx) => <pw.Widget>[
          ..._buildStandardLetterhead(logoImage),
          pw.Center(
            child: pw.Text(
              'BERITA ACARA & JURNAL MENGAJAR GURU',
              style: pw.TextStyle(
                fontSize: 12.5,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _pdfStripe,
              border: pw.Border.all(color: _pdfBorder, width: 0.7),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  _pdfSafeText('Nama Pendidik : $teacherName'),
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  _pdfSafeText(
                    'Periode Laporan : $periodLabel | Total Pertemuan Tercatat: ${journals.length} sesi',
                  ),
                  style: const pw.TextStyle(fontSize: 9, color: _pdfMuted),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            children: [
              _pdfKpiBox('Total Sesi', '${journals.length}'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Total Hadir', '$sumHadir'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Izin / Sakit', '${sumIzin + sumSakit}'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Alpa', '$sumAlpa'),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
            headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8, color: PdfColors.black),
            oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
            columnWidths: const <int, pw.TableColumnWidth>{
              0: pw.FixedColumnWidth(62),
              1: pw.FixedColumnWidth(54),
              2: pw.FlexColumnWidth(1.2),
              3: pw.FlexColumnWidth(2.0),
              4: pw.FixedColumnWidth(72),
            },
            headers: const <String>[
              'Tanggal',
              'Kelas',
              'Mata Pelajaran',
              'Materi Pokok & Catatan',
              'H / I / S / A',
            ],
            data: journals.map((j) {
              final String materiBlock = _pdfSafeText(
                'P-${j.pertemuanKe}: ${j.materiPokok}'
                '${j.ringkasanKegiatan.isNotEmpty ? '\n${j.ringkasanKegiatan}' : ''}'
                '${j.catatanKelas.isNotEmpty ? '\nCatatan: ${j.catatanKelas}' : ''}',
              );
              return <String>[
                _pdfSafeText(j.tanggalKey),
                _pdfSafeText(j.className),
                _pdfSafeText(j.subject),
                materiBlock,
                '${j.hadirCount} / ${j.izinCount} / ${j.sakitCount} / ${j.alpaCount}',
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 24),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Mengetahui,',
                    style: const pw.TextStyle(fontSize: 9, color: _pdfMuted),
                  ),
                  pw.Text(
                    'Wakil Kepala Sekolah Bidang Kurikulum',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfNavy,
                    ),
                  ),
                  pw.SizedBox(height: 44),
                  pw.Container(width: 155, height: 0.7, color: _pdfNavy),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'SMA Negeri 2 Tondano',
                    style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafeText('Tondano, ${formatWitaDateLong(now)}'),
                    style: const pw.TextStyle(fontSize: 9, color: _pdfMuted),
                  ),
                  pw.Text(
                    'Guru Mata Pelajaran,',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfNavy,
                    ),
                  ),
                  pw.SizedBox(height: 44),
                  pw.Container(width: 155, height: 0.7, color: _pdfNavy),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    _pdfSafeText(teacherName),
                    style: pw.TextStyle(
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfNavy,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Menghasilkan Surat Panggilan Orang Tua / Pemberitahuan Pembinaan EWS Resmi (PDF A4).
  static Future<Uint8List> generateParentSummonsPdfBytes({
    required String studentName,
    required String nisn,
    required String kelas,
    required double attendancePercent,
    required int alpaCount,
    required String warningLevel,
    required String counselingNote,
    required String waliKelasName,
    String parentName = '',
    DateTime? summonsDate,
    DateTime? generatedAt,
    bool includeLogo = true,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final DateTime meeting = summonsDate ?? now.add(const Duration(days: 2));
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;

    final pw.Document doc = pw.Document(
      title: 'Surat Panggilan Orang Tua - $studentName',
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 32, 40, 36),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            ..._buildStandardLetterhead(logoImage),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _pdfSafeText(
                        'Nomor   : 421.3/EWS-${now.year}/${nisn.isNotEmpty ? nisn.substring(0, nisn.length.clamp(0, 4)) : '001'}',
                      ),
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                    pw.Text(
                      _pdfSafeText('Hal     : $warningLevel'),
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  _pdfSafeText('Tondano, ${formatWitaDateLong(now)}'),
                  style: const pw.TextStyle(fontSize: 9.5),
                ),
              ],
            ),
            pw.SizedBox(height: 16),
            pw.Text(
              'Kepada Yth.',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.Text(
              _pdfSafeText(
                parentName.trim().isNotEmpty
                    ? 'Bapak/Ibu ${parentName.trim()} (Orang Tua/Wali dari $studentName)'
                    : 'Bapak/Ibu Orang Tua / Wali dari $studentName',
              ),
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
            pw.Text(
              'di Tempat',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 14),
            pw.Text(
              'Dengan hormat,',
              style: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              _pdfSafeText(
                'Berdasarkan hasil pemantauan Sistem Early Warning System (EWS) Kehadiran VELORA SMA Negeri 2 Tondano, bersama ini kami menyampaikan laporan kedisiplinan peserta didik atas nama:',
              ),
              style: const pw.TextStyle(fontSize: 10, lineSpacing: 3),
            ),
            pw.SizedBox(height: 10),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _pdfStripe,
                border: pw.Border.all(color: _pdfBorder, width: 0.8),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafeText('Nama Peserta Didik : $studentName'),
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: _pdfNavy,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _pdfSafeText('NISN / Kelas       : $nisn / $kelas'),
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _pdfSafeText(
                      'Persentase Hadir   : ${attendancePercent.toStringAsFixed(1)}% (Tanpa Keterangan / Alpa: $alpaCount kali)',
                    ),
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _pdfSafeText('Status Pembinaan   : $warningLevel'),
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text(
              _pdfSafeText(
                'Sehubungan dengan hal tersebut, kami mengharapkan kehadiran Bapak/Ibu Orang Tua/Wali peserta didik untuk melakukan konsultasi dan pembinaan bersama Wali Kelas / Guru BK pada:',
              ),
              style: const pw.TextStyle(fontSize: 10, lineSpacing: 3),
            ),
            pw.SizedBox(height: 8),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 16),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _pdfSafeText('Hari / Tanggal : ${formatWitaDateLong(meeting)}'),
                    style: const pw.TextStyle(fontSize: 9.8),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Waktu          : 09:00 WITA - Selesai',
                    style: const pw.TextStyle(fontSize: 9.8),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Tempat         : Ruang BK / Ruang Guru SMA Negeri 2 Tondano',
                    style: const pw.TextStyle(fontSize: 9.8),
                  ),
                ],
              ),
            ),
            if (counselingNote.trim().isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Text(
                'Catatan Khusus Wali Kelas / BK:',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _pdfNavy,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _pdfSafeText(counselingNote.trim()),
                style: const pw.TextStyle(fontSize: 9.5, lineSpacing: 3),
              ),
            ],
            pw.SizedBox(height: 14),
            pw.Text(
              'Demikian surat pemberitahuan dan panggilan ini kami sampaikan. Atas perhatian dan kerja sama Bapak/Ibu demi keberhasilan pendidikan ananda, kami ucapkan terima kasih.',
              style: const pw.TextStyle(fontSize: 10, lineSpacing: 3),
            ),
            pw.Spacer(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Mengetahui,',
                      style: const pw.TextStyle(fontSize: 9.5),
                    ),
                    pw.Text(
                      'Kepala SMA Negeri 2 Tondano',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                    pw.SizedBox(height: 48),
                    pw.Container(width: 165, height: 0.7, color: _pdfNavy),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'NIP. .................................',
                      style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Wali Kelas / Guru Pembimbing,',
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                    pw.SizedBox(height: 58),
                    pw.Container(width: 165, height: 0.7, color: _pdfNavy),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _pdfSafeText(waliKelasName),
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfNavy,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Menghasilkan Laporan Eksekutif Bulanan Sekolah (PDF A4) untuk Kepala Sekolah & Wakasek.
  static Future<Uint8List> generateExecutiveMonthlyPdfBytes({
    required String periodLabel,
    required int totalStudents,
    required int totalTeachers,
    required double schoolAttendancePct,
    required int gateCheckInToday,
    required int activeSessionsToday,
    required int ewsStudentCount,
    required List<({String kelas, int siswa, double pct, int alpa})> classStats,
    DateTime? generatedAt,
    bool includeLogo = true,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;

    final pw.Document doc = pw.Document(
      title: 'Laporan Eksekutif SMA Negeri 2 Tondano',
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        build: (pw.Context ctx) => <pw.Widget>[
          ..._buildStandardLetterhead(logoImage),
          pw.Center(
            child: pw.Text(
              'RINGKASAN EKSEKUTIF KEDISIPLINAN & KEHADIRAN SEKOLAH',
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              _pdfSafeText(
                'Periode: $periodLabel | Dicetak: ${formatWitaDateTimeStamp(now)}',
              ),
              style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            children: [
              _pdfKpiBox('Rata-rata Hadir', '${schoolAttendancePct.toStringAsFixed(1)}%'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Total Siswa', '$totalStudents'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Total Guru', '$totalTeachers'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Siswa EWS', '$ewsStudentCount'),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _pdfKpiBox('Check-In Gerbang Hari Ini', '$gateCheckInToday'),
              pw.SizedBox(width: 6),
              _pdfKpiBox('Sesi KBM Aktif Hari Ini', '$activeSessionsToday'),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'PERINGKAT KEDISIPLINAN PER ROMBONGAN BELAJAR (7 ROMBEL RESMI)',
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: _pdfNavy,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
            headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
            headers: const <String>[
              'Rombongan Belajar',
              'Jumlah Siswa',
              'Tingkat Kehadiran',
              'Total Alpa',
              'Kategori',
            ],
            data: classStats.map((c) {
              final String grade = c.pct >= 90
                  ? 'Sangat Baik'
                  : (c.pct >= 80 ? 'Baik' : 'Perlu Evaluasi');
              return <String>[
                _pdfSafeText(c.kelas),
                '${c.siswa} siswa',
                '${c.pct.toStringAsFixed(1)}%',
                '${c.alpa}',
                grade,
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 26),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  _pdfSafeText('Tondano, ${formatWitaDateLong(now)}'),
                  style: const pw.TextStyle(fontSize: 9, color: _pdfMuted),
                ),
                pw.Text(
                  'Kepala SMA Negeri 2 Tondano,',
                  style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.SizedBox(height: 48),
                pw.Container(width: 175, height: 0.7, color: _pdfNavy),
                pw.SizedBox(height: 2),
                pw.Text(
                  'SMA Negeri 2 Tondano',
                  style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Blok stempel QR Verifikasi Keaslian Dokumen Resmi VELORA untuk dicetak pada PDF.
  static pw.Widget _buildPdfAuthenticityFooter(IssuedDocumentStamp stamp) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 16),
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: _pdfStripe,
        border: pw.Border.all(color: _pdfBorder, width: 0.6),
        borderRadius: pw.BorderRadius.circular(5),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: stamp.qrPayload,
            width: 42,
            height: 42,
            color: _pdfNavy,
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'VERIFIKASI KEASLIAN DOKUMEN DIGITAL VELORA',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfNavy,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  _pdfSafeText(
                    'Kode Dokumen: ${stamp.docCode} | Tanggal Terbit: ${stamp.issuedDateKey} | Tanda Tangan HMAC: ${stamp.signature}',
                  ),
                  style: const pw.TextStyle(fontSize: 7, color: _pdfMuted),
                ),
                pw.Text(
                  'Pindai QR ini melalui menu Verifikasi Dokumen di aplikasi VELORA SMA Negeri 2 Tondano.',
                  style: const pw.TextStyle(fontSize: 7, color: _pdfMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Menghasilkan PDF Resmi Rekap Kehadiran & Kedisiplinan Guru/Tendik + QR Verifikasi Dokumen.
  static Future<Uint8List> generateTeacherAttendancePdfBytes({
    required List<TeacherMonthlySummary> summaries,
    required String periodLabel,
    String issuedBy = 'Administrator SMA Negeri 2 Tondano',
    DateTime? generatedAt,
    bool includeLogo = true,
    bool registerStamp = false,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;
    final IssuedDocumentStamp stamp = DocumentAuthenticityService.createStamp(
      documentType: 'Rekap Kehadiran Guru',
      title: 'Rekap Kedisiplinan Guru ($periodLabel)',
      issuedBy: issuedBy,
      issuedAt: now,
    );
    if (registerStamp) {
      await DocumentAuthenticityService.registerStampInFirestore(stamp);
    }

    final pw.Document doc = pw.Document(
      title: 'Rekap Kehadiran Guru - $periodLabel',
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        build: (pw.Context ctx) => <pw.Widget>[
          ..._buildStandardLetterhead(logoImage),
          pw.Center(
            child: pw.Text(
              'REKAPITULASI KEHADIRAN HARIAN GURU & TENAGA KEPENDIDIKAN',
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              _pdfSafeText('Periode: $periodLabel | Total Pendidik: ${summaries.length}'),
              style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
            ),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
            headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
            headers: const <String>[
              'Nama Guru / Tendik',
              'NIP',
              'Hadir',
              'Terlambat',
              'Dinas Luar',
              'Izin/Sakit',
              'Skor',
            ],
            data: summaries.map((s) {
              return <String>[
                _pdfSafeText(s.teacherName),
                _pdfSafeText(s.nip),
                '${s.hadirCount}',
                '${s.lateCount}',
                '${s.dinasLuarCount}',
                '${s.izinCount}',
                '${s.attendanceScorePct.toStringAsFixed(1)}%',
              ];
            }).toList(),
          ),
          _buildPdfAuthenticityFooter(stamp),
        ],
      ),
    );

    return Uint8List.fromList(await doc.save());
  }

  /// Menghasilkan PDF Resmi Rekap Kehadiran Format e-Rapor / Dapodik Semester (S / I / A)
  /// lengkap dengan QR Verifikasi Keaslian Dokumen.
  static Future<Uint8List> generateEraporPdfBytes({
    required String kelas,
    required String academicYear,
    required String semester,
    required List<EraporStudentRow> rows,
    String issuedBy = 'Wali Kelas / Administrator',
    DateTime? generatedAt,
    bool includeLogo = true,
    bool registerStamp = false,
  }) async {
    final DateTime now = generatedAt ?? DateTime.now();
    final pw.MemoryImage? logoImage =
        includeLogo ? await _tryLoadSchoolLogo() : null;
    final IssuedDocumentStamp stamp = DocumentAuthenticityService.createStamp(
      documentType: 'Rekap e-Rapor S/I/A',
      title: 'Rekap e-Rapor $kelas ($academicYear $semester)',
      issuedBy: issuedBy,
      issuedAt: now,
    );
    if (registerStamp) {
      await DocumentAuthenticityService.registerStampInFirestore(stamp);
    }

    final pw.Document doc = pw.Document(
      title: 'Rekap Kehadiran e-Rapor $kelas',
      author: 'VELORA - SMA Negeri 2 Tondano',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 32),
        build: (pw.Context ctx) => <pw.Widget>[
          ..._buildStandardLetterhead(logoImage),
          pw.Center(
            child: pw.Text(
              'REKAPITULASI KEHADIRAN SEMESTER FORMAT E-RAPOR / DAPODIK',
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: _pdfNavy,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              _pdfSafeText(
                'Rombel: $kelas | Tahun Ajaran: $academicYear | Semester: $semester',
              ),
              style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
            ),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: _pdfBorder, width: 0.6),
            headerDecoration: const pw.BoxDecoration(color: _pdfNavy),
            headerStyle: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            oddRowDecoration: const pw.BoxDecoration(color: _pdfStripe),
            headers: const <String>[
              'No',
              'NISN',
              'Nama Peserta Didik',
              'Hadir',
              'Sakit (S)',
              'Izin (I)',
              'Alpa (A)',
              'Persen',
            ],
            data: List<List<String>>.generate(rows.length, (int i) {
              final EraporStudentRow r = rows[i];
              return <String>[
                '${i + 1}',
                _pdfSafeText(r.nisn),
                _pdfSafeText(r.studentName),
                '${r.hadirDays}',
                '${r.sakitDays}',
                '${r.izinDays}',
                '${r.alpaDays}',
                '${r.attendancePercent.toStringAsFixed(1)}%',
              ];
            }),
          ),
          _buildPdfAuthenticityFooter(stamp),
        ],
      ),
    );

    return Uint8List.fromList(await doc.save());
  }
}

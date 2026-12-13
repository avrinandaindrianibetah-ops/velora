import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart' as xl;
import '../data/repositories/class_service.dart';
import 'academic_calendar_service.dart';

/// Satu baris rekap kehadiran semester format resmi e-Rapor / Dapodik SMA.
class EraporStudentRow {
  final String studentUid;
  final String studentName;
  final String nisn;
  final String kelas;
  final int hadirDays;
  final int sakitDays;
  final int izinDays;
  final int alpaDays;

  const EraporStudentRow({
    required this.studentUid,
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.hadirDays,
    required this.sakitDays,
    required this.izinDays,
    required this.alpaDays,
  });

  int get totalRecordedDays => hadirDays + sakitDays + izinDays + alpaDays;

  double get attendancePercent => totalRecordedDays > 0
      ? ((hadirDays / totalRecordedDays) * 100.0).clamp(0.0, 100.0)
      : 0.0;
}

/// Layanan perhitungan & ekspor Rekap Kehadiran Format e-Rapor / Dapodik Semester
/// (Sakit / Izin / Tanpa Keterangan per siswa, otomatis mengecualikan Hari Libur).
class EraporRecapService {
  EraporRecapService._();

  /// Mengembalikan rentang tanggal `(startKey, endKey)` berdasarkan Tahun Ajaran & Semester.
  /// Ganjil: Juli–Desember tahun pertama; Genap: Januari–Juni tahun kedua.
  static ({String startKey, String endKey})? resolveSemesterDateRange({
    String? academicYear,
    String? semester,
  }) {
    final String yr = (academicYear ?? '').trim();
    final String sem = (semester ?? '').trim().toLowerCase();
    if (yr.isEmpty || sem.isEmpty) return null;
    final RegExpMatch? match = RegExp(r'^(\d{4})\s*/\s*(\d{4})$').firstMatch(yr);
    if (match == null) return null;
    final String startYear = match.group(1)!;
    final String endYear = match.group(2)!;
    if (sem == 'ganjil') {
      return (startKey: '$startYear-07-01', endKey: '$startYear-12-31');
    }
    if (sem == 'genap') {
      return (startKey: '$endYear-01-01', endKey: '$endYear-06-30');
    }
    return null;
  }

  /// Menghitung ringkasan S / I / A unik per hari belajar (bukan per jam mapel)
  /// untuk setiap siswa pada suatu rombel, mengecualikan tanggal libur kalender akademik.
  ///
  /// Prioritas status per tanggal jika dalam 1 hari ada beberapa sesi:
  /// `Hadir > Sakit > Izin > Alpa` (agar siswa yang hadir di sesi lain tidak dihitung Alpa harian).
  static List<EraporStudentRow> computeClassEraporRecap({
    required String targetClass,
    required List<({String uid, String nama, String nisn, String kelas})>
        students,
    required List<Map<String, dynamic>> attendanceDocs,
    List<AcademicCalendarEvent> calendarEvents = const <AcademicCalendarEvent>[],
    String? academicYear,
    String? semester,
  }) {
    final ({String startKey, String endKey})? semesterRange =
        resolveSemesterDateRange(
      academicYear: academicYear,
      semester: semester,
    );
    final String normTarget = ClassService.normalizeClassName(targetClass);
    final List<({String uid, String nama, String nisn, String kelas})>
        classStudents = students
            .where((s) => ClassService.normalizeClassName(s.kelas) == normTarget)
            .toList()
          ..sort(
            (a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
          );

    // Peta status per siswa per tanggalKey -> prioritas numerik (4=Hadir, 3=Sakit, 2=Izin, 1=Alpa)
    final Map<String, Map<String, int>> dayStatusByUid =
        <String, Map<String, int>>{};

    int rankOf(String rawStatus) {
      final String s = rawStatus.trim().toLowerCase();
      if (s.contains('hadir') || s.contains('terlambat')) return 4;
      if (s.contains('sakit')) return 3;
      if (s.contains('izin')) return 2;
      if (s.contains('alpa') || s.contains('alpha')) return 1;
      return 0;
    }

    String extractDateKey(Map<String, dynamic> doc) {
      final String direct =
          (doc['tanggalKey'] ?? doc['tanggal_key'] ?? '').toString().trim();
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(direct)) return direct;
      final dynamic ts = doc['waktuPresensi'] ??
          doc['waktu_absen'] ??
          doc['tanggal'] ??
          doc['createdAt'] ??
          doc['created_at'];
      if (ts is Timestamp) {
        return AcademicCalendarService.formatWitaDateKey(ts.toDate());
      }
      if (ts is DateTime) {
        return AcademicCalendarService.formatWitaDateKey(ts);
      }
      if (ts is String) {
        final DateTime? parsed = DateTime.tryParse(ts.trim());
        if (parsed != null) {
          return AcademicCalendarService.formatWitaDateKey(parsed);
        }
      }
      return '';
    }

    for (final Map<String, dynamic> doc in attendanceDocs) {
      final String uid =
          (doc['uid'] ?? doc['userId'] ?? doc['siswa_id'] ?? '').toString().trim();
      if (uid.isEmpty) continue;
      final String dateKey = extractDateKey(doc);
      if (dateKey.isEmpty) continue;

      if (semesterRange != null) {
        if (dateKey.compareTo(semesterRange.startKey) < 0 ||
            dateKey.compareTo(semesterRange.endKey) > 0) {
          continue;
        }
      }

      // Kecualikan pengajuan izin yang ditolak atau masih menunggu verifikasi
      final String verif = (doc['status_pengajuan'] ??
              doc['statusVerifikasi'] ??
              doc['status_verifikasi'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (verif == 'ditolak' || verif == 'menunggu') continue;

      // Kecualikan hari libur resmi dari perhitungan S/I/A e-Rapor
      final bool isHoliday = calendarEvents
          .any((e) => e.isHoliday && e.coversDateKey(dateKey));
      if (isHoliday) continue;

      final String rawStatus = (doc['status'] ?? '').toString().trim();
      final int rank = rankOf(
        rawStatus.isNotEmpty ? rawStatus : (doc['jenis'] ?? '').toString(),
      );
      if (rank == 0) continue;

      final Map<String, int> byDate =
          dayStatusByUid.putIfAbsent(uid, () => <String, int>{});
      final int existing = byDate[dateKey] ?? 0;
      if (rank > existing) {
        byDate[dateKey] = rank;
      }
    }

    return classStudents.map((s) {
      final Map<String, int> byDate =
          dayStatusByUid[s.uid] ?? const <String, int>{};
      int hadir = 0;
      int sakit = 0;
      int izin = 0;
      int alpa = 0;
      for (final int r in byDate.values) {
        switch (r) {
          case 4:
            hadir++;
            break;
          case 3:
            sakit++;
            break;
          case 2:
            izin++;
            break;
          case 1:
            alpa++;
            break;
        }
      }
      return EraporStudentRow(
        studentUid: s.uid,
        studentName: s.nama,
        nisn: s.nisn,
        kelas: ClassService.normalizeToStandardClassName(s.kelas) ?? s.kelas,
        hadirDays: hadir,
        sakitDays: sakit,
        izinDays: izin,
        alpaDays: alpa,
      );
    }).toList();
  }

  /// Menghasilkan file Excel `.xlsx` siap salin/impor ke e-Rapor SMA / Dapodik.
  static Uint8List generateEraporExcelBytes({
    required String kelas,
    required String academicYear,
    required String semester,
    required List<EraporStudentRow> rows,
  }) {
    final xl.Excel wb = xl.Excel.createExcel();
    final String def = wb.getDefaultSheet() ?? 'Sheet1';
    const String sheetName = 'Rekap_eRapor_SIA';
    final xl.Sheet sheet = wb[sheetName];
    if (def != sheetName) wb.delete(def);

    final xl.CellStyle titleStyle = xl.CellStyle(
      bold: true,
      fontSize: 12,
    );
    final xl.CellStyle headerStyle = xl.CellStyle(
      bold: true,
      backgroundColorHex: xl.ExcelColor.fromHexString('#0B1F4B'),
      fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    );

    final xl.Data titleCell = sheet.cell(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
    );
    titleCell.value = xl.TextCellValue(
      'REKAP KEHADIRAN FORMAT E-RAPOR / DAPODIK — SMA NEGERI 2 TONDANO',
    );
    titleCell.cellStyle = titleStyle;

    sheet
        .cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1))
        .value = xl.TextCellValue(
      'Kelas: $kelas | Tahun Ajaran: $academicYear | Semester: $semester',
    );

    const List<String> headers = <String>[
      'No',
      'NISN',
      'Nama Peserta Didik',
      'Kelas',
      'Hadir (Hari)',
      'Sakit (S)',
      'Izin (I)',
      'Tanpa Keterangan (A)',
      'Persentase Hadir (%)',
    ];

    for (int c = 0; c < headers.length; c++) {
      final xl.Data cell = sheet.cell(
        xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3),
      );
      cell.value = xl.TextCellValue(headers[c]);
      cell.cellStyle = headerStyle;
    }

    for (int i = 0; i < rows.length; i++) {
      final EraporStudentRow r = rows[i];
      final int rowIdx = i + 4;
      final List<xl.CellValue> vals = <xl.CellValue>[
        xl.IntCellValue(i + 1),
        xl.TextCellValue(r.nisn),
        xl.TextCellValue(r.studentName),
        xl.TextCellValue(r.kelas),
        xl.IntCellValue(r.hadirDays),
        xl.IntCellValue(r.sakitDays),
        xl.IntCellValue(r.izinDays),
        xl.IntCellValue(r.alpaDays),
        xl.TextCellValue('${r.attendancePercent.toStringAsFixed(1)}%'),
      ];
      for (int c = 0; c < vals.length; c++) {
        sheet
            .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIdx))
            .value = vals[c];
      }
    }

    return Uint8List.fromList(wb.encode() ?? const <int>[]);
  }
}

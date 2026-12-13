import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:excel/excel.dart' as xl;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../core/utils/academic_year_helper.dart';
import '../core/utils/email_validation_helper.dart';
import '../core/utils/user_field_helper.dart';
import '../data/repositories/class_service.dart';

/// Satu baris calon pengguna siswa hasil parsing berkas Excel / CSV PPDB.
class BulkImportRow {
  final int rowNumber;
  final String nama;
  final String nisn;
  final String email;
  final String kelas;
  final String tahunAjaran;
  final String semester;
  final String role;
  final List<String> errors;

  const BulkImportRow({
    required this.rowNumber,
    required this.nama,
    required this.nisn,
    required this.email,
    required this.kelas,
    required this.tahunAjaran,
    required this.semester,
    this.role = 'siswa',
    this.errors = const <String>[],
  });

  bool get isValid => errors.isEmpty;
}

class BulkImportParseResult {
  final List<BulkImportRow> rows;
  final int validCount;
  final int errorCount;

  const BulkImportParseResult({
    required this.rows,
    required this.validCount,
    required this.errorCount,
  });
}

class BulkImportExecutionResult {
  final int importedCount;
  final int skippedCount;

  const BulkImportExecutionResult({
    required this.importedCount,
    required this.skippedCount,
  });
}

/// Layanan Impor Massal Siswa Baru (PPDB) berbasis Excel (`.xlsx`) dan CSV (`.csv`)
/// lengkap dengan generator template resmi dan validasi baris sebelum masuk ke Firestore.
class BulkUserImportService {
  BulkUserImportService._();

  static const List<String> templateHeaders = <String>[
    'Nama Lengkap',
    'NISN',
    'Email',
    'Kelas',
    'Tahun Ajaran',
    'Semester',
  ];

  /// Menghasilkan template Excel `.xlsx` resmi SMA Negeri 2 Tondano siap diisi panitia PPDB.
  static Uint8List generateExcelTemplateBytes() {
    final xl.Excel workbook = xl.Excel.createExcel();
    final String defaultSheet = workbook.getDefaultSheet() ?? 'Sheet1';
    final xl.Sheet sheet = workbook['Template_PPDB_Siswa'];
    if (defaultSheet != 'Template_PPDB_Siswa') {
      workbook.delete(defaultSheet);
    }

    final xl.CellStyle headerStyle = xl.CellStyle(
      bold: true,
      backgroundColorHex: xl.ExcelColor.fromHexString('#0B1F4B'),
      fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    );

    for (int col = 0; col < templateHeaders.length; col++) {
      final xl.Data cell = sheet.cell(
        xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
      );
      cell.value = xl.TextCellValue(templateHeaders[col]);
      cell.cellStyle = headerStyle;
    }

    final String activeYear = AcademicYearHelper.getCurrentAcademicYear();
    final List<List<String>> sampleRows = <List<String>>[
      <String>[
        'Andika Pratama Sondakh',
        '0091234567',
        'andika.sondakh@sman2tondano.sch.id',
        'Kelas X',
        activeYear,
        'Ganjil',
      ],
      <String>[
        'Gracia Evelyn Runtuwene',
        '0097654321',
        'gracia.runtuwene@sman2tondano.sch.id',
        'Kelas XI-A',
        activeYear,
        'Ganjil',
      ],
    ];

    for (int r = 0; r < sampleRows.length; r++) {
      for (int c = 0; c < sampleRows[r].length; c++) {
        sheet
            .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1))
            .value = xl.TextCellValue(sampleRows[r][c]);
      }
    }

    final List<int>? encoded = workbook.encode();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }

  /// Menghasilkan template CSV standar siap unduh.
  static String generateCsvTemplateString() {
    final String activeYear = AcademicYearHelper.getCurrentAcademicYear();
    final StringBuffer sb = StringBuffer();
    sb.writeln(templateHeaders.join(','));
    sb.writeln(
      'Andika Pratama Sondakh,0091234567,andika.sondakh@sman2tondano.sch.id,Kelas X,$activeYear,Ganjil',
    );
    sb.writeln(
      'Gracia Evelyn Runtuwene,0097654321,gracia.runtuwene@sman2tondano.sch.id,Kelas XI-A,$activeYear,Ganjil',
    );
    return sb.toString();
  }

  /// Mem-parsing konten CSV (mendukung koma `,` maupun titik-koma `;` dari Excel Indonesia)
  /// dan memvalidasi setiap baris terhadap aturan 7 rombel resmi & duplikasi.
  static BulkImportParseResult parseAndValidateCsv({
    required String csvContent,
    Set<String> existingEmails = const <String>{},
    Set<String> existingNisns = const <String>{},
  }) {
    final List<String> lines = csvContent
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();

    if (lines.isEmpty) {
      return const BulkImportParseResult(
        rows: <BulkImportRow>[],
        validCount: 0,
        errorCount: 0,
      );
    }

    // Deteksi delimiter otomatis (koma vs titik-koma)
    final String firstLine = lines.first;
    final String delimiter =
        ';'.allMatches(firstLine).length > ','.allMatches(firstLine).length
            ? ';'
            : ',';

    final List<List<String>> rawRows = lines
        .map((line) => _splitCsvLine(line, delimiter))
        .toList();

    return _validateMatrix(
      rawRows: rawRows,
      existingEmails: existingEmails,
      existingNisns: existingNisns,
    );
  }

  /// Mem-parsing berkas Excel `.xlsx` dan memvalidasi seluruh baris siswa.
  static BulkImportParseResult parseAndValidateExcel({
    required Uint8List bytes,
    Set<String> existingEmails = const <String>{},
    Set<String> existingNisns = const <String>{},
  }) {
    final xl.Excel workbook = xl.Excel.decodeBytes(bytes);
    if (workbook.tables.isEmpty) {
      return const BulkImportParseResult(
        rows: <BulkImportRow>[],
        validCount: 0,
        errorCount: 0,
      );
    }
    final xl.Sheet sheet = workbook.tables.values.first;
    final List<List<String>> rawRows = <List<String>>[];
    for (final List<xl.Data?> row in sheet.rows) {
      final List<String> cells = row
          .map((xl.Data? cell) => (cell?.value?.toString() ?? '').trim())
          .toList();
      if (cells.every((c) => c.isEmpty)) continue;
      rawRows.add(cells);
    }

    return _validateMatrix(
      rawRows: rawRows,
      existingEmails: existingEmails,
      existingNisns: existingNisns,
    );
  }

  static List<String> _splitCsvLine(String line, String delimiter) {
    final List<String> out = <String>[];
    final StringBuffer current = StringBuffer();
    bool inQuotes = false;
    for (int i = 0; i < line.length; i++) {
      final String ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          current.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == delimiter && !inQuotes) {
        out.add(current.toString().trim());
        current.clear();
      } else {
        current.write(ch);
      }
    }
    out.add(current.toString().trim());
    return out;
  }

  static BulkImportParseResult _validateMatrix({
    required List<List<String>> rawRows,
    required Set<String> existingEmails,
    required Set<String> existingNisns,
  }) {
    if (rawRows.isEmpty) {
      return const BulkImportParseResult(
        rows: <BulkImportRow>[],
        validCount: 0,
        errorCount: 0,
      );
    }

    // Lewati baris header jika terdeteksi kata kunci header pada baris pertama.
    int startIdx = 0;
    final String firstJoined = rawRows.first.join(' ').toLowerCase();
    if (firstJoined.contains('nama') &&
        (firstJoined.contains('nisn') || firstJoined.contains('email'))) {
      startIdx = 1;
    }

    final Set<String> normExistingEmails =
        existingEmails.map((e) => e.trim().toLowerCase()).toSet();
    final Set<String> normExistingNisns =
        existingNisns.map((n) => n.trim()).toSet();
    final Set<String> seenFileEmails = <String>{};
    final Set<String> seenFileNisns = <String>{};

    final List<BulkImportRow> validated = <BulkImportRow>[];
    int validCount = 0;
    int errorCount = 0;

    for (int i = startIdx; i < rawRows.length; i++) {
      final List<String> cells = rawRows[i];
      String cellAt(int idx) => idx < cells.length ? cells[idx].trim() : '';

      final String nama = cellAt(0);
      final String nisn = cellAt(1).replaceAll(RegExp(r'[^0-9]'), '');
      final String email = cellAt(2).toLowerCase();
      final String rawKelas = cellAt(3);
      final String tahunAjaran = cellAt(4).isNotEmpty
          ? cellAt(4)
          : AcademicYearHelper.getCurrentAcademicYear();
      final String semester = cellAt(5).isNotEmpty ? cellAt(5) : 'Ganjil';

      final List<String> errors = <String>[];

      if (nama.length < 3) {
        errors.add('Nama lengkap minimal 3 karakter');
      }

      if (nisn.length != 10) {
        errors.add('NISN wajib tepat 10 digit angka');
      } else if (normExistingNisns.contains(nisn)) {
        errors.add('NISN sudah terdaftar di sistem');
      } else if (seenFileNisns.contains(nisn)) {
        errors.add('NISN duplikat di dalam berkas');
      }

      final String? emailError = EmailValidationHelper.validateFormat(
        email,
        rejectDomainTypo: true,
      );
      if (emailError != null) {
        errors.add(emailError);
      } else if (normExistingEmails.contains(email)) {
        errors.add('Email sudah terdaftar di sistem');
      } else if (seenFileEmails.contains(email)) {
        errors.add('Email duplikat di dalam berkas');
      }

      final String? stdKelas = ClassService.normalizeToStandardClassName(rawKelas);
      if (stdKelas == null) {
        errors.add(
          'Kelas "$rawKelas" bukan 7 rombel resmi (${ClassService.standardClassNames.join(', ')})',
        );
      }

      if (nisn.isNotEmpty) seenFileNisns.add(nisn);
      if (email.isNotEmpty) seenFileEmails.add(email);

      if (errors.isEmpty) {
        validCount++;
      } else {
        errorCount++;
      }

      validated.add(
        BulkImportRow(
          rowNumber: i + 1,
          nama: nama,
          nisn: nisn,
          email: email,
          kelas: stdKelas ?? rawKelas,
          tahunAjaran: tahunAjaran,
          semester: semester,
          errors: errors,
        ),
      );
    }

    return BulkImportParseResult(
      rows: validated,
      validCount: validCount,
      errorCount: errorCount,
    );
  }

  /// Mengambil daftar email & NISN yang sudah ada di Firestore untuk pengecekan duplikasi real-time.
  static Future<({Set<String> emails, Set<String> nisns})>
      fetchExistingIdentifiers() async {
    final QuerySnapshot<Map<String, dynamic>> snap =
        await FirebaseFirestore.instance.collection('users').get();
    final Set<String> emails = <String>{};
    final Set<String> nisns = <String>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
      final Map<String, dynamic> d = doc.data();
      final String email = (d['email'] ?? '').toString().trim().toLowerCase();
      if (email.isNotEmpty) emails.add(email);
      final String nisn = UserFieldHelper.extractIdentifier(d, fallback: '');
      if (nisn.isNotEmpty) nisns.add(nisn);
    }
    return (emails: emails, nisns: nisns);
  }

  /// Membuat akun Firebase Auth & dokumen profil `users/{authUid}` tanpa melogoutkan sesi Admin aktif.
  static Future<BulkImportExecutionResult> importValidRows({
    required List<BulkImportRow> rows,
    required String actorName,
  }) async {
    final List<BulkImportRow> validRows =
        rows.where((r) => r.isValid).toList();
    int skipped = rows.length - validRows.length;
    if (validRows.isEmpty) {
      return BulkImportExecutionResult(
        importedCount: 0,
        skippedCount: skipped,
      );
    }

    final FirebaseFirestore db = FirebaseFirestore.instance;
    final FirebaseApp secondaryApp = await Firebase.initializeApp(
      name: 'BulkImportAuth_${DateTime.now().millisecondsSinceEpoch}',
      options: Firebase.app().options,
    );
    int importedCount = 0;
    try {
      final FirebaseAuth secondaryAuth =
          FirebaseAuth.instanceFor(app: secondaryApp);
      for (final BulkImportRow row in validRows) {
        final String cleanNisn = row.nisn.trim();
        final String defaultPass = cleanNisn.length >= 6
            ? 'Velora${cleanNisn.substring(cleanNisn.length - 6)}'
            : 'Velora123!';
        try {
          final UserCredential cred =
              await secondaryAuth.createUserWithEmailAndPassword(
            email: row.email.trim(),
            password: defaultPass,
          );
          final String uid = cred.user!.uid;
          await db.collection('users').doc(uid).set(
            <String, dynamic>{
              'uid': uid,
              'nama_lengkap': row.nama,
              'nama': row.nama,
              'name': row.nama,
              'nisn_nip': cleanNisn,
              'nis_nip': cleanNisn,
              'nisn': cleanNisn,
              'email': row.email.trim(),
              'kelas': row.kelas,
              'tahun_ajaran': row.tahunAjaran,
              'semester': row.semester,
              'role': 'siswa',
              'status_akun': 'Aktif',
              'status': 'Aktif',
              'status_akademik': 'Aktif',
              'registeredDevices': <Map<String, dynamic>>[],
              'deviceIds': <String>[],
              'import_source': 'ppdb_bulk_import',
              'created_by': actorName.trim(),
              'created_at': FieldValue.serverTimestamp(),
              'updated_at': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          importedCount++;
        } on FirebaseAuthException {
          // Email sudah terdaftar atau ditolak Auth -> lewati baris ini agar baris lain tetap lanjut
          skipped++;
        }
      }
    } finally {
      await secondaryApp.delete();
    }

    if (importedCount > 0) {
      await db.collection('audit_logs').add(<String, dynamic>{
        'action': 'Impor Massal Siswa Baru (PPDB)',
        'category': 'Pengguna',
        'badge': 'Pengguna',
        'actor_name': actorName.trim(),
        'detail':
            'Berhasil mengimpor $importedCount akun siswa aktif (dilewati $skipped baris tidak valid/duplikat).',
        'timestamp': FieldValue.serverTimestamp(),
      });
    }

    return BulkImportExecutionResult(
      importedCount: importedCount,
      skippedCount: skipped,
    );
  }
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/bulk_user_import_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Impor Massal Siswa Baru (PPDB) Excel/CSV dengan Pratinjau Validasi Per Baris.
class AdminBulkImportScreen extends StatefulWidget {
  const AdminBulkImportScreen({super.key});

  @override
  State<AdminBulkImportScreen> createState() => _AdminBulkImportScreenState();
}

class _AdminBulkImportScreenState extends State<AdminBulkImportScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  String? _selectedFileName;
  BulkImportParseResult? _parseResult;
  bool _isParsing = false;
  bool _isImporting = false;
  String _rowFilter = 'semua';
  String _actorName = 'Administrator';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  Future<void> _downloadExcelTemplate() async {
    final Uint8List bytes = BulkUserImportService.generateExcelTemplateBytes();
    await ReportExportService.shareBinaryReport(
      context: context,
      fileName: 'Template_Impor_PPDB_SMAN2_Tondano.xlsx',
      bytes: bytes,
      mimeType:
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      subject: 'Template Impor Massal Siswa Baru VELORA',
      text: 'Gunakan template ini untuk mengimpor data siswa baru PPDB.',
    );
  }

  Future<void> _downloadCsvTemplate() async {
    final String csv = BulkUserImportService.generateCsvTemplateString();
    final Uint8List bytes = Uint8List.fromList(utf8.encode(csv));
    await ReportExportService.shareBinaryReport(
      context: context,
      fileName: 'Template_Impor_PPDB_SMAN2_Tondano.csv',
      bytes: bytes,
      mimeType: 'text/csv',
      subject: 'Template CSV Siswa Baru VELORA',
      text: 'Template CSV standar PPDB SMA Negeri 2 Tondano.',
    );
  }

  Future<void> _pickAndValidateFile() async {
    setState(() => _isParsing = true);
    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const <String>['xlsx', 'csv'],
      );
      if (file == null) {
        if (mounted) setState(() => _isParsing = false);
        return;
      }

      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw Exception(
          'Konten berkas tidak terbaca. Pastikan file tidak terkunci atau kosong.',
        );
      }

      final existing = await BulkUserImportService.fetchExistingIdentifiers();
      final String ext = (file.extension ?? '').toLowerCase();
      final BulkImportParseResult result = ext == 'xlsx'
          ? BulkUserImportService.parseAndValidateExcel(
              bytes: bytes,
              existingEmails: existing.emails,
              existingNisns: existing.nisns,
            )
          : BulkUserImportService.parseAndValidateCsv(
              csvContent: utf8.decode(bytes, allowMalformed: true),
              existingEmails: existing.emails,
              existingNisns: existing.nisns,
            );

      if (!mounted) return;
      setState(() {
        _selectedFileName = file.name;
        _parseResult = result;
        _rowFilter = 'semua';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membaca berkas: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isParsing = false);
    }
  }

  Future<void> _executeImport() async {
    final BulkImportParseResult? result = _parseResult;
    if (result == null || result.validCount == 0) return;

    setState(() => _isImporting = true);
    try {
      final BulkImportExecutionResult exec =
          await BulkUserImportService.importValidRows(
        rows: result.rows,
        actorName: _actorName,
      );
      if (!mounted) return;
      setState(() {
        _parseResult = null;
        _selectedFileName = null;
      });
      await showDialog<void>(
        context: context,
        builder: (BuildContext dialogCtx) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Impor Siswa Baru Selesai'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${exec.importedCount} akun siswa berhasil dibuat '
                '(${exec.skippedCount} baris dilewati).',
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Text(
                  'Kata sandi awal otomatis setiap siswa:\n'
                  'Velora + 6 digit terakhir NISN\n'
                  '(misalnya NISN 0091234567 → Velora234567).\n'
                  'Anjurkan siswa mengganti kata sandi pada menu Profil setelah login pertama.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF1E3A8A),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              style: FilledButton.styleFrom(backgroundColor: _navy),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengimpor data ke Firestore: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isImporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final BulkImportParseResult? res = _parseResult;
    final List<BulkImportRow> filteredRows = res == null
        ? const <BulkImportRow>[]
        : res.rows.where((r) {
            if (_rowFilter == 'valid') return r.isValid;
            if (_rowFilter == 'error') return !r.isValid;
            return true;
          }).toList();

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Impor Massal Siswa Baru (PPDB)',
        subtitle: 'Unggah berkas Excel atau CSV dengan validasi otomatis',
        desktopActions: [
          OutlinedButton.icon(
            onPressed: _downloadCsvTemplate,
            icon: const Icon(Icons.description_outlined, size: 17),
            label: const Text('Template CSV'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _downloadExcelTemplate,
            icon: const Icon(Icons.table_view_rounded, size: 17),
            label: const Text('Template Excel (.xlsx)'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 20,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Langkah 1 & 2: Unduh Template & Unggah Berkas
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFDBEAFE)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.upload_file_outlined,
                            color: _navy,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Langkah Impor Siswa Baru',
                                style: AppTypography.cardTitle(
                                  fontSize: 15.5,
                                  color: AppTypography.inkHeading,
                                ),
                              ),
                              Text(
                                '1) Unduh template resmi & hapus 2 baris sampel bawaan sebelum diisi → 2) Pilih berkas .xlsx/.csv untuk validasi → 3) Buat akun untuk seluruh baris valid.',
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Kata sandi awal otomatis: Velora + 6 digit terakhir NISN siswa.',
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1E40AF),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        FilledButton.icon(
                          onPressed: _isParsing ? null : _pickAndValidateFile,
                          style: FilledButton.styleFrom(
                            backgroundColor: _navy,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 13,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          icon: _isParsing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.folder_open_rounded, size: 18),
                          label: Text(
                            _selectedFileName == null
                                ? 'Pilih Berkas Excel / CSV'
                                : 'Ganti Berkas ($_selectedFileName)',
                          ),
                        ),
                        if (!isDesktop) ...[
                          OutlinedButton.icon(
                            onPressed: _downloadExcelTemplate,
                            icon: const Icon(Icons.table_view_rounded, size: 17),
                            label: const Text('Template .xlsx'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _downloadCsvTemplate,
                            icon: const Icon(Icons.description_outlined,
                                size: 17),
                            label: const Text('Template .csv'),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (res != null) ...[
                Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: [
                    SizedBox(
                      width: isDesktop ? 250 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Total Baris Dibaca',
                        value: '${res.rows.length}',
                        icon: Icons.list_alt_rounded,
                        iconTone: Velora3DIconTone.primary,
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 250 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Siap Impor (Valid)',
                        value: '${res.validCount}',
                        icon: Icons.check_circle_rounded,
                        iconTone: Velora3DIconTone.success,
                      ),
                    ),
                    SizedBox(
                      width: isDesktop ? 250 : double.infinity,
                      child: DesktopKpiCard(
                        label: 'Perlu Perbaikan (Error)',
                        value: '${res.errorCount}',
                        icon: Icons.error_outline_rounded,
                        iconTone: res.errorCount > 0
                            ? Velora3DIconTone.danger
                            : Velora3DIconTone.neutral,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                DesktopFilterToolbar(
                  options: [
                    DesktopFilterOption(
                      value: 'semua',
                      label: 'Semua Baris',
                      count: res.rows.length,
                    ),
                    DesktopFilterOption(
                      value: 'valid',
                      label: 'Siap Impor',
                      count: res.validCount,
                    ),
                    DesktopFilterOption(
                      value: 'error',
                      label: 'Error',
                      count: res.errorCount,
                    ),
                  ],
                  selectedValue: _rowFilter,
                  onSelected: (v) => setState(() => _rowFilter = v),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (BuildContext ctx, BoxConstraints constraints) {
                    final Widget tableCard = DesktopDataTableCard(
                      emptyTitle: 'Tidak ada baris pada filter ini',
                      columns: const [
                        DesktopTableColumn(label: 'Baris', fixedWidth: 68),
                        DesktopTableColumn(label: 'Nama & Email', flex: 3),
                        DesktopTableColumn(label: 'NISN & Kelas', flex: 2),
                        DesktopTableColumn(label: 'Hasil Validasi', flex: 3),
                      ],
                      rows: filteredRows.map((row) {
                        return DesktopTableRowData(
                          cells: [
                            Text(
                              '#${row.rowNumber}',
                              style: AppTypography.heroMetric(
                                fontSize: 13,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  row.nama.isEmpty ? '(Kosong)' : row.nama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.cardTitle(
                                    fontSize: 13.5,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                Text(
                                  row.email.isEmpty ? '-' : row.email,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  row.nisn.isEmpty ? '-' : row.nisn,
                                  style: AppTypography.heroMetric(
                                    fontSize: 13,
                                    color: _navy,
                                  ),
                                ),
                                Text(
                                  '${row.kelas} • ${row.tahunAjaran}',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            if (row.isValid)
                              DesktopStatusDot.active(label: 'Siap Impor')
                            else
                              DesktopStatusDot(
                                label: row.errors.join(' • '),
                                color: const Color(0xFFDC2626),
                                textColor: const Color(0xFF991B1B),
                              ),
                          ],
                        );
                      }).toList(),
                    );
                    if (constraints.maxWidth < 720) {
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(width: 720, child: tableCard),
                      );
                    }
                    return tableCard;
                  },
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: VeloraFormActionFooter(
                    helperNote:
                        'Hanya baris berstatus Siap Impor (${res.validCount} baris) yang akan masuk ke koleksi Pengguna.',
                    primaryAction: FilledButton.icon(
                      onPressed: (res.validCount == 0 || _isImporting)
                          ? null
                          : _executeImport,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: _isImporting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_rounded, size: 18),
                      label: Text('Impor ${res.validCount} Siswa Valid Sekarang'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

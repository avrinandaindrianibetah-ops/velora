import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/report_export_service.dart';
import '../../services/school_backup_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Pencadangan & Snapshot Data Master Sekolah (Admin SMA Negeri 2 Tondano).
class AdminBackupScreen extends StatefulWidget {
  const AdminBackupScreen({super.key});

  @override
  State<AdminBackupScreen> createState() => _AdminBackupScreenState();
}

class _AdminBackupScreenState extends State<AdminBackupScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  static const Map<String, String> _collectionLabels = <String, String>{
    'users': 'Data Pengguna',
    'classes': 'Daftar Kelas',
    'subjects': 'Mata Pelajaran',
    'schedules': 'Jadwal Pelajaran',
    'academic_calendar': 'Kalender Akademik',
    'settings': 'Pengaturan Sekolah',
    'schedule_substitutions': 'Guru Pengganti',
  };

  String _labelForCollection(String key) => _collectionLabels[key] ?? key;

  bool _isBackingUp = false;
  SchoolBackupSnapshotResult? _lastBackup;
  String _actorName = 'Administrator';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  Future<void> _runBackup() async {
    setState(() => _isBackingUp = true);
    try {
      final SchoolBackupSnapshotResult res =
          await SchoolBackupService.exportMasterSnapshot(actorName: _actorName);
      if (!mounted) return;
      setState(() => _lastBackup = res);
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName: res.fileName,
        bytes: res.jsonBytes,
        mimeType: 'application/json',
        subject: 'Backup Data Master VELORA SMA Negeri 2 Tondano',
        text:
            'Snapshot cadangan (${res.totalDocuments} dokumen) | SHA-256: ${res.sha256Checksum.substring(0, 16)}...',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cadangan data master (${res.totalDocuments} dokumen) berhasil dibuat dan siap disimpan.',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuat cadangan data master: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final SchoolBackupSnapshotResult? last = _lastBackup;

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Cadangan Data Master Sekolah',
        subtitle: 'Unduh arsip cadangan sebelum Kenaikan Kelas atau Impor PPDB',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 22,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFDBEAFE)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.cloud_download_outlined,
                            color: _navy,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Arsip Data Master SMA Negeri 2 Tondano',
                                style: AppTypography.cardTitle(
                                  fontSize: 16,
                                  color: AppTypography.inkHeading,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Mencakup data pengguna, daftar kelas, mata pelajaran, jadwal pelajaran, kalender akademik, pengaturan sekolah, dan guru pengganti.',
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SchoolBackupService.masterCollections
                          .map(
                            (c) => Chip(
                              backgroundColor: const Color(0xFFF8FAFC),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                              label: Text(
                                _labelForCollection(c),
                                style: AppTypography.supporting(
                                  fontSize: 12,
                                  color: _navy,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    VeloraFormActionFooter(
                      helperNote:
                          'Setiap proses pencadangan otomatis tercatat di Log Audit sekolah dengan kode integritas arsip.',
                      primaryAction: FilledButton.icon(
                        onPressed: _isBackingUp ? null : _runBackup,
                        style: FilledButton.styleFrom(
                          backgroundColor: _navy,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        icon: _isBackingUp
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Buat & Unduh Arsip Cadangan'),
                      ),
                    ),
                  ],
                ),
              ),
              if (last != null) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DesktopStatusDot.active(
                        label: 'Snapshot Terakhir Berhasil Dibuat (${last.generatedAtWita})',
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Berkas: ${last.fileName}',
                        style: AppTypography.cardTitle(
                          fontSize: 13.5,
                          color: _navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Total Dokumen: ${last.totalDocuments} • Ukuran: ${(last.jsonBytes.lengthInBytes / 1024).toStringAsFixed(1)} KB',
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'SHA-256: ${last.sha256Checksum}',
                        style: AppTypography.supporting(
                          fontSize: 11.5,
                          color: AppTypography.inkSecondary,
                        ),
                      ),
                    ],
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

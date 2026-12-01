import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/master/master_teachers.dart';
import '../../../services/teacher_schedule_sync_service.dart';

/// Modal Bottom Sheet pratinjau & eksekusi **Sinkronisasi 19 Guru Resmi & Penautan Jadwal Otomatis**
/// untuk halaman **Kelola Jadwal Pelajaran Admin**.
class TeacherSyncPreviewSheet extends StatefulWidget {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs;

  const TeacherSyncPreviewSheet({
    super.key,
    required this.allScheduleDocs,
    required this.allUserDocs,
  });

  static Future<OfficialSyncResult?> show(
    BuildContext context, {
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs,
  }) {
    return showModalBottomSheet<OfficialSyncResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => TeacherSyncPreviewSheet(
        allScheduleDocs: allScheduleDocs,
        allUserDocs: allUserDocs,
      ),
    );
  }

  /// Menampilkan dialog ringkasan hasil sinkronisasi dengan tombol salin sandi awal.
  static Future<void> showResultDialog(
    BuildContext context,
    OfficialSyncResult result,
  ) {
    bool copied = false;
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              title: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFA7F3D0)),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF15803D),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sinkronisasi Selesai',
                          style: AppTypography.sectionTitle(
                            fontSize: 16,
                            color: const Color(0xFF0B1F4B),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '19 Guru Resmi SMA Negeri 2 Tondano',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          _ResultMetricRow(
                            icon: Icons.person_add_alt_1_rounded,
                            iconColor: const Color(0xFF1E5AA8),
                            label: 'Guru Baru Ditambahkan',
                            sublabel: result.createdTeacherCount > 0
                                ? 'Akun Firebase Auth & profil aktif dibuat'
                                : 'Semua guru resmi sudah terdaftar',
                            valueText: '${result.createdTeacherCount} guru',
                            valueColor: const Color(0xFF1E5AA8),
                          ),
                          const Divider(
                            height: 1,
                            color: Color(0xFFE2E8F0),
                          ),
                          _ResultMetricRow(
                            icon: Icons.verified_user_outlined,
                            iconColor: const Color(0xFF15803D),
                            label: 'Guru Eksisting Dipertahankan',
                            sublabel: result.standardizedTeacherCount > 0
                                ? 'Tanpa double • ${result.standardizedTeacherCount} profil dirapikan'
                                : 'Tanpa duplikasi akun maupun UID',
                            valueText: '${result.existingTeacherCount} guru',
                            valueColor: const Color(0xFF15803D),
                          ),
                          const Divider(
                            height: 1,
                            color: Color(0xFFE2E8F0),
                          ),
                          _ResultMetricRow(
                            icon: Icons.calendar_month_rounded,
                            iconColor: const Color(0xFF0B1F4B),
                            label: 'Sesi Jadwal Tertaut',
                            sublabel:
                                'Reguler ${result.regulerLinkedTotal} • Mapel Pilihan ${result.mapelPilihanLinkedTotal}'
                                '${result.linkedScheduleCount > 0 ? ' (${result.linkedScheduleCount} diperbarui)' : ' (sudah sesuai)'}',
                            valueText:
                                '${result.totalLinkedAndVerifiedSchedules} sesi',
                            valueColor: const Color(0xFF0B1F4B),
                          ),
                          if (result.classXConsolidation.hadAnyChanges) ...[
                            const Divider(
                              height: 1,
                              color: Color(0xFFE2E8F0),
                            ),
                            _ResultMetricRow(
                              icon: Icons.layers_outlined,
                              iconColor: const Color(0xFF4338CA),
                              label: 'Normalisasi Kelas X',
                              sublabel:
                                  '${result.classXConsolidation.migratedUserClassCount + result.classXConsolidation.migratedWaliKelasCount} akun diselaraskan • '
                                  '${result.classXConsolidation.renamedScheduleXACount} jadwal ke Kelas X • '
                                  '${result.classXConsolidation.deletedScheduleXBCCount} duplikat X-B/X-C dihapus',
                              valueText: '1 Rombel',
                              valueColor: const Color(0xFF4338CA),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (result.createdTeacherCount > 0) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFBFDBFE)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sandi Awal Akun Guru Baru',
                              style: AppTypography.subtitle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1E3A8A),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: const Color(0xFFBFDBFE),
                                      ),
                                    ),
                                    child: Text(
                                      TeacherScheduleSyncService
                                          .defaultInitialPassword,
                                      style: AppTypography.clockStatus(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0B1F4B),
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: copied
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFF1E5AA8),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(0, 38),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      const ClipboardData(
                                        text: TeacherScheduleSyncService
                                            .defaultInitialPassword,
                                      ),
                                    );
                                    setDialogState(() => copied = true);
                                  },
                                  icon: Icon(
                                    copied
                                        ? Icons.check_rounded
                                        : Icons.copy_rounded,
                                    size: 15,
                                  ),
                                  label: Text(
                                    copied ? 'Tersalin' : 'Salin',
                                    style: AppTypography.button(
                                      fontSize: 12.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Bagikan sandi awal ini kepada guru baru agar segera menggantinya setelah login pertama.',
                              style: AppTypography.supporting(
                                fontSize: 11,
                                color: const Color(0xFF3B5284),
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (result.warnings.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFDE68A)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: Color(0xFFB45309),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Catatan (${result.warnings.length})',
                                  style: AppTypography.subtitle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFFB45309),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ...result.warnings.map(
                              (String w) => Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  '• $w',
                                  style: AppTypography.supporting(
                                    fontSize: 11.5,
                                    color: const Color(0xFF92400E),
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0B1F4B),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(
                      'Tutup',
                      style: AppTypography.button(
                        fontSize: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  State<TeacherSyncPreviewSheet> createState() =>
      _TeacherSyncPreviewSheetState();
}

class _TeacherSyncPreviewSheetState extends State<TeacherSyncPreviewSheet> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _greenText = Color(0xFF15803D);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _redText = Color(0xFFDC2626);

  bool _overwriteExisting = true;
  late OfficialSyncPreview _preview;
  bool _isRunning = false;
  OfficialSyncProgress _progress = const OfficialSyncProgress(
    fraction: 0,
    message: '',
  );
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _recomputePreview();
  }

  void _recomputePreview() {
    _preview = TeacherScheduleSyncService.evaluateSyncPreview(
      allUserDocs: widget.allUserDocs,
      allScheduleDocs: widget.allScheduleDocs,
      overwriteExisting: _overwriteExisting,
    );
  }

  void _toggleOverwrite(bool value) {
    if (_isRunning || _overwriteExisting == value) return;
    setState(() {
      _overwriteExisting = value;
      _errorMessage = null;
      _recomputePreview();
    });
  }

  Future<void> _runSync() async {
    if (_isRunning) return;
    setState(() {
      _isRunning = true;
      _errorMessage = null;
      _progress = const OfficialSyncProgress(
        fraction: 0.04,
        message: 'Memulai sinkronisasi 19 guru resmi...',
      );
    });

    try {
      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      final OfficialSyncResult result =
          await TeacherScheduleSyncService.executeOfficialSync(
        overwriteExisting: _overwriteExisting,
        actorName: actorName,
        onProgress: (OfficialSyncProgress p) {
          if (!mounted) return;
          setState(() => _progress = p);
        },
      );

      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isRunning = false;
        _errorMessage = 'Gagal menjalankan sinkronisasi: $e';
      });
    }
  }

  Widget _buildStatCard({
    required String label,
    required int count,
    required String caption,
    required Color bg,
    required Color border,
    required Color accentColor,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: accentColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.subtitle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$count',
              style: AppTypography.clockStatus(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _navyPrimary,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.supporting(
                fontSize: 11,
                color: AppTypography.inkSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCountPill({
    required String title,
    required int totalCovered,
    required int toLinkCount,
    required Color bg,
    required Color border,
    required Color accentColor,
  }) {
    final String detailText = toLinkCount > 0
        ? '$toLinkCount sesi akan diperbarui'
        : 'Seluruh sesi sudah tepat';
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.subtitle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '$totalCovered sesi',
              style: AppTypography.clockStatus(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _navyPrimary,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              detailText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.supporting(
                fontSize: 10.5,
                color: AppTypography.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNewTeacherRow(MasterTeacherData teacher, int index) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              '${index + 1}',
              style: AppTypography.clockStatus(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _brightBlue,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  teacher.namaLengkap,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _navyPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${teacher.bidang.join(', ')} • ${teacher.email}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.supporting(
                    fontSize: 11.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int progressPercent = (_progress.fraction * 100).round();

    return PopScope(
      canPop: !_isRunning,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.90,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 10, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.sync_rounded,
                        size: 21,
                        color: _brightBlue,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sinkron & Tautkan Guru',
                            style: AppTypography.sectionTitle(
                              fontSize: 16,
                              color: _navyPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Sinkronisasi 19 guru resmi tanpa duplikasi & penautan otomatis seluruh jadwal.',
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed:
                          _isRunning ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 1, color: Color(0xFFE2E8F0)),

              // Konten Scrollable
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Banner Error jika ada
                      if (_errorMessage != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(11),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: const Color(0xFFFECACA)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.error_outline_rounded,
                                size: 17,
                                color: _redText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: _redText,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Bagian 1: Ringkasan 19 Guru Resmi
                      Text(
                        '1. Status Master 19 Guru Resmi',
                        style: AppTypography.sectionTitle(
                          fontSize: 13.5,
                          color: _navyPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildStatCard(
                            label: 'Sudah Ada di DB',
                            count: _preview.existingTeachers.length,
                            caption: 'Dipertahankan tanpa double',
                            bg: const Color(0xFFECFDF5),
                            border: const Color(0xFFA7F3D0),
                            accentColor: _greenText,
                            icon: Icons.verified_user_outlined,
                          ),
                          const SizedBox(width: 10),
                          _buildStatCard(
                            label: 'Guru Baru',
                            count: _preview.newTeachers.length,
                            caption: 'Akan ditambahkan',
                            bg: const Color(0xFFEFF6FF),
                            border: const Color(0xFFBFDBFE),
                            accentColor: _brightBlue,
                            icon: Icons.person_add_alt_1_rounded,
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),
                      if (_preview.newTeachers.isNotEmpty)
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(11),
                                  ),
                                ),
                                child: Text(
                                  'Daftar Guru Baru (${_preview.newTeachers.length} akun • sandi awal Velora2026!)',
                                  style: AppTypography.subtitle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppTypography.inkSecondary,
                                  ),
                                ),
                              ),
                              const Divider(
                                height: 1,
                                color: Color(0xFFE2E8F0),
                              ),
                              ...List<Widget>.generate(
                                _preview.newTeachers.length,
                                (int i) => Column(
                                  children: [
                                    if (i > 0)
                                      const Divider(
                                        height: 1,
                                        thickness: 0.8,
                                        color: Color(0xFFF1F5F9),
                                      ),
                                    _buildNewTeacherRow(
                                      _preview.newTeachers[i],
                                      i,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: const Color(0xFFA7F3D0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline_rounded,
                                size: 17,
                                color: _greenText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Seluruh 19 guru resmi sudah ada di database. Tidak ada akun baru maupun duplikat yang dibuat.',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: _greenText,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 16),

                      // Info Normalisasi Kelas X (tampil otomatis bila masih ada data lama X-A/X-B/X-C)
                      if (_preview.hasPendingClassXConsolidation) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF2FF),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: const Color(0xFFC7D2FE)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.layers_outlined,
                                size: 18,
                                color: Color(0xFF4338CA),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Normalisasi Otomatis Tingkat X (1 Rombel: Kelas X)',
                                      style: AppTypography.subtitle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF3730A3),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Menyatukan ${_preview.legacyClassXUserCount + _preview.legacyClassXWaliCount} data pengguna/wali kelas ke Kelas X, '
                                      'mengubah ${_preview.legacyClassXAScheduleCount} jadwal X-A ke Kelas X (Ruang X), '
                                      'dan menghapus ${_preview.legacyClassXBCScheduleCount} jadwal ganda X-B/X-C menjadi total bersih 131 sesi.',
                                      style: AppTypography.supporting(
                                        fontSize: 11.5,
                                        color: const Color(0xFF3730A3),
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Bagian 2: Ringkasan Penautan 131 Sesi Jadwal
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '2. Penautan Sesi Jadwal',
                              style: AppTypography.sectionTitle(
                                fontSize: 13.5,
                                color: _navyPrimary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_preview.totalOfficialCovered} / ${_preview.totalSchedulesInDb} Sesi',
                              style: AppTypography.clockStatus(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _navyPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildCategoryCountPill(
                            title: 'Reguler',
                            totalCovered: _preview.totalRegulerCovered,
                            toLinkCount: _preview.regulerToLinkCount,
                            bg: const Color(0xFFF8FAFC),
                            border: const Color(0xFFE2E8F0),
                            accentColor: const Color(0xFF334155),
                          ),
                          const SizedBox(width: 10),
                          _buildCategoryCountPill(
                            title: 'Mapel Pilihan',
                            totalCovered: _preview.totalMapelPilihanCovered,
                            toLinkCount: _preview.mapelPilihanToLinkCount,
                            bg: const Color(0xFFEEF2FF),
                            border: const Color(0xFFC7D2FE),
                            accentColor: const Color(0xFF4338CA),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // Verifikasi 0 Salah Sasaran
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: _preview.isZeroMismatch
                              ? const Color(0xFFECFDF5)
                              : const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: _preview.isZeroMismatch
                                ? const Color(0xFFA7F3D0)
                                : const Color(0xFFFDE68A),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              _preview.isZeroMismatch
                                  ? Icons.verified_rounded
                                  : Icons.info_outline_rounded,
                              size: 18,
                              color: _preview.isZeroMismatch
                                  ? _greenText
                                  : _amberText,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _preview.isZeroMismatch
                                        ? 'Verifikasi: 0 Salah Sasaran'
                                        : '${_preview.unmappedScheduleCount} Sesi di Luar Daftar Mapel Resmi',
                                    style: AppTypography.subtitle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: _preview.isZeroMismatch
                                          ? _greenText
                                          : _amberText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _preview.isZeroMismatch
                                        ? 'Seluruh ${_preview.totalOfficialCovered} sesi terpetakan 100% eksak ke 19 guru resmi (Ekonomi & Sosiologi dipisahkan Reguler vs Mapel Pilihan) tanpa menambah duplikat jadwal.'
                                        : 'Sesi mapel non-resmi (${_preview.unmappedSubjects.join(', ')}) dilewati secara aman tanpa menimpa pengampunya.',
                                    style: AppTypography.supporting(
                                      fontSize: 11.5,
                                      color: _preview.isZeroMismatch
                                          ? const Color(0xFF166534)
                                          : const Color(0xFF92400E),
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Opsi Toggle: Perbaiki juga jadwal yang sudah terisi
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Perbaiki juga jadwal yang sudah terisi',
                                    style: AppTypography.bodyStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: _navyPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _overwriteExisting
                                        ? (_preview.willFixReassignedCount > 0
                                            ? 'Menyelaraskan ${_preview.totalSchedulesToWrite} sesi (termasuk ${_preview.willFixReassignedCount} sesi terisi lama) agar 100% sesuai jadwal resmi.'
                                            : 'Memastikan seluruh 131 sesi resmi 100% sesuai pemetaan dua file jadwal.')
                                        : (_preview.skippedExistingCount > 0
                                            ? 'Hanya menautkan jadwal kosong; ${_preview.skippedExistingCount} sesi yang sudah terisi dipertahankan.'
                                            : 'Hanya menautkan jadwal yang belum memiliki guru.'),
                                    style: AppTypography.supporting(
                                      fontSize: 11.5,
                                      color: AppTypography.inkMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Switch.adaptive(
                              value: _overwriteExisting,
                              activeTrackColor: _navyPrimary,
                              onChanged: _isRunning ? null : _toggleOverwrite,
                            ),
                          ],
                        ),
                      ),

                      // Indikator Loading Progress Saat Eksekusi Berjalan
                      if (_isRunning) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFBFDBFE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: _brightBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      _progress.message.isNotEmpty
                                          ? _progress.message
                                          : 'Menjalankan sinkronisasi...',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.subtitle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: _navyPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$progressPercent%',
                                    style: AppTypography.clockStatus(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: _brightBlue,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 9),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: _progress.fraction > 0
                                      ? _progress.fraction
                                      : null,
                                  minHeight: 6,
                                  backgroundColor: const Color(0xFFDBEAFE),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    _brightBlue,
                                  ),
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

              // Footer Aksi Bawah
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                    child: Row(
                      children: [
                        SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _navyPrimary,
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 18),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _isRunning
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: Text(
                              'Batal',
                              style: AppTypography.button(
                                fontSize: 13.5,
                                color: _navyPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _navyPrimary,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor:
                                    const Color(0xFFE2E8F0),
                                disabledForegroundColor: AppTypography.inkMuted,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _isRunning ? null : _runSync,
                              child: _isRunning
                                  ? Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppTypography.inkMuted,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Menyinkronkan...',
                                          style: AppTypography.button(
                                            fontSize: 13.5,
                                            color: AppTypography.inkMuted,
                                          ),
                                        ),
                                      ],
                                    )
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        'Jalankan Sinkronisasi',
                                        maxLines: 1,
                                        style: AppTypography.button(
                                          fontSize: 14,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultMetricRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String sublabel;
  final String valueText;
  final Color valueColor;

  const _ResultMetricRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.sublabel,
    required this.valueText,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.bodyStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1F4B),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sublabel,
                  style: AppTypography.supporting(
                    fontSize: 11,
                    color: AppTypography.inkMuted,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            valueText,
            style: AppTypography.clockStatus(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

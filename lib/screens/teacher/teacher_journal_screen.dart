import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/report_export_service.dart';
import '../../services/teaching_journal_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Dialog cepat untuk mengisi Jurnal Mengajar tepat setelah Guru menutup sesi presensi.
Future<bool> showTeachingJournalDialog({
  required BuildContext context,
  required String sessionId,
  required String scheduleId,
  required String teacherUid,
  required String teacherName,
  required String className,
  required String subject,
  int pertemuanKe = 1,
  int hadirCount = 0,
  int izinCount = 0,
  int sakitCount = 0,
  int alpaCount = 0,
}) async {
  final TextEditingController materiCtrl = TextEditingController();
  final TextEditingController ringkasanCtrl = TextEditingController();
  final TextEditingController catatanCtrl = TextEditingController();
  bool isSaving = false;

  final bool? saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext ctx) {
      return StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocalState) {
          return AlertDialog(
            title: Row(
              children: [
                const Velora3DIconBadge(
                  icon: Icons.menu_book_rounded,
                  tone: Velora3DIconTone.primary,
                  size: Velora3DIconSize.medium,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Isi Jurnal Mengajar Sesi Ini',
                        style: AppTypography.cardTitle(
                          fontSize: 15.5,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      Text(
                        '$subject • $className (P-$pertemuanKe)',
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
              child: SizedBox(
                width: 460,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        'Ringkasan Presensi Sesi: Hadir $hadirCount • Izin $izinCount • Sakit $sakitCount • Alpa $alpaCount',
                        style: AppTypography.heroMetric(
                          fontSize: 12.5,
                          color: const Color(0xFF0B1F4B),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: materiCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Materi Pokok / Kompetensi Dasar *',
                        hintText: 'Tuliskan pokok bahasan pertemuan ini',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: ringkasanCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Ringkasan Kegiatan Pembelajaran',
                        hintText: 'Metode pembelajaran, latihan, atau tugas kelas',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: catatanCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Catatan Kejadian Kelas (Opsional)',
                        hintText: 'Kendala kelas, keaktifan, atau tindak lanjut',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.of(ctx).pop(false),
                child: const Text('Nanti Saja'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0B1F4B),
                ),
                onPressed: isSaving
                    ? null
                    : () async {
                        if (materiCtrl.text.trim().length < 3) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Materi pokok wajib diisi minimal 3 karakter.',
                              ),
                              backgroundColor: Color(0xFFB45309),
                            ),
                          );
                          return;
                        }
                        setLocalState(() => isSaving = true);
                        try {
                          await TeachingJournalService.saveJournal(
                            TeachingJournalEntry(
                              id: '',
                              sessionId: sessionId,
                              scheduleId: scheduleId,
                              teacherUid: teacherUid,
                              teacherName: teacherName,
                              className: className,
                              subject: subject,
                              tanggalKey:
                                  AcademicCalendarService.todayWitaDateKey(),
                              pertemuanKe: pertemuanKe,
                              materiPokok: materiCtrl.text.trim(),
                              ringkasanKegiatan: ringkasanCtrl.text.trim(),
                              catatanKelas: catatanCtrl.text.trim(),
                              hadirCount: hadirCount,
                              izinCount: izinCount,
                              sakitCount: sakitCount,
                              alpaCount: alpaCount,
                            ),
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop(true);
                        } catch (e) {
                          setLocalState(() => isSaving = false);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('Gagal menyimpan jurnal: $e'),
                                backgroundColor: const Color(0xFFDC2626),
                              ),
                            );
                          }
                        }
                      },
                icon: isSaving
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_rounded, size: 17),
                label: const Text('Simpan Jurnal'),
              ),
            ],
          );
        },
      );
    },
  );

  materiCtrl.dispose();
  ringkasanCtrl.dispose();
  catatanCtrl.dispose();
  return saved == true;
}

/// Halaman Jurnal Mengajar & Berita Acara KBM (Untuk Guru maupun Monitoring Admin).
class TeacherJournalScreen extends StatefulWidget {
  final bool adminViewAll;
  final String? teacherUid;
  final String? teacherName;

  const TeacherJournalScreen({
    super.key,
    this.adminViewAll = false,
    this.teacherUid,
    this.teacherName,
  });

  @override
  State<TeacherJournalScreen> createState() => _TeacherJournalScreenState();
}

class _TeacherJournalScreenState extends State<TeacherJournalScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _subjectCtrl = TextEditingController();
  final TextEditingController _materiCtrl = TextEditingController();
  final TextEditingController _ringkasanCtrl = TextEditingController();
  final TextEditingController _catatanCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();

  String _selectedClass = ClassService.standardClassNames.first;
  int _pertemuanKe = 1;
  bool _isSaving = false;
  bool _isExporting = false;
  late final Stream<List<TeachingJournalEntry>> _journalsStream;

  @override
  void initState() {
    super.initState();
    _journalsStream = widget.adminViewAll
        ? TeachingJournalService.streamAllJournals()
        : TeachingJournalService.streamTeacherJournals(_resolvedTeacherUid);
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    _materiCtrl.dispose();
    _ringkasanCtrl.dispose();
    _catatanCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _resolvedTeacherUid =>
      (widget.teacherUid?.trim().isNotEmpty == true)
          ? widget.teacherUid!.trim()
          : (FirebaseAuth.instance.currentUser?.uid ?? '');

  String get _resolvedTeacherName =>
      (widget.teacherName?.trim().isNotEmpty == true)
          ? widget.teacherName!.trim()
          : (FirebaseAuth.instance.currentUser?.displayName?.trim().isNotEmpty ==
                  true
              ? FirebaseAuth.instance.currentUser!.displayName!.trim()
              : (FirebaseAuth.instance.currentUser?.email ?? 'Guru'));

  Future<void> _saveManualJournal() async {
    if (_subjectCtrl.text.trim().length < 2 ||
        _materiCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mata pelajaran dan Materi Pokok wajib diisi.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await TeachingJournalService.saveJournal(
        TeachingJournalEntry(
          id: '',
          sessionId: '',
          scheduleId: '',
          teacherUid: _resolvedTeacherUid,
          teacherName: _resolvedTeacherName,
          className: _selectedClass,
          subject: _subjectCtrl.text.trim(),
          tanggalKey: AcademicCalendarService.todayWitaDateKey(),
          pertemuanKe: _pertemuanKe,
          materiPokok: _materiCtrl.text.trim(),
          ringkasanKegiatan: _ringkasanCtrl.text.trim(),
          catatanKelas: _catatanCtrl.text.trim(),
          hadirCount: 0,
          izinCount: 0,
          sakitCount: 0,
          alpaCount: 0,
        ),
      );
      if (!mounted) return;
      _materiCtrl.clear();
      _ringkasanCtrl.clear();
      _catatanCtrl.clear();
      setState(() => _pertemuanKe = (_pertemuanKe + 1).clamp(1, 32));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Jurnal Mengajar berhasil disimpan.'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan jurnal: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _exportPdf(List<TeachingJournalEntry> journals) async {
    if (journals.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada entri jurnal untuk diekspor ke PDF.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      final Uint8List bytes =
          await ReportExportService.generateTeachingJournalPdfBytes(
        journals: journals,
        teacherName: widget.adminViewAll
            ? 'Seluruh Guru SMA Negeri 2 Tondano'
            : _resolvedTeacherName,
        periodLabel:
            'Tahun Ajaran ${AcademicYearHelper.getCurrentAcademicYear()}',
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Jurnal_Mengajar_${ReportExportService.sanitizeFileSegment(_resolvedTeacherName)}.pdf',
        bytes: bytes,
        mimeType: 'application/pdf',
        subject: 'Berita Acara & Jurnal Mengajar SMA Negeri 2 Tondano',
        text: 'Terlampir PDF Resmi Berita Acara & Jurnal Mengajar Guru.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor PDF Jurnal: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _buildComposeCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.edit_note_rounded,
                tone: Velora3DIconTone.primary,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catat Jurnal Mengajar Baru',
                      style: AppTypography.cardTitle(
                        fontSize: 15.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Tersinkron untuk Berita Acara Kurikulum & Export PDF',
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
          const SizedBox(height: 16),
          VeloraFormFieldRow(
            left: DropdownButtonFormField<String>(
              initialValue: _selectedClass,
              decoration: const InputDecoration(
                labelText: 'Rombel / Kelas',
                prefixIcon: Icon(Icons.class_outlined),
              ),
              items: ClassService.standardClassNames
                  .map(
                    (c) => DropdownMenuItem<String>(value: c, child: Text(c)),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedClass = v);
              },
            ),
            right: DropdownButtonFormField<int>(
              key: ValueKey<int>(_pertemuanKe),
              initialValue: _pertemuanKe.clamp(1, 32),
              decoration: const InputDecoration(
                labelText: 'Pertemuan Ke',
                prefixIcon: Icon(Icons.tag_rounded),
              ),
              items: List<DropdownMenuItem<int>>.generate(
                32,
                (i) => DropdownMenuItem<int>(
                  value: i + 1,
                  child: Text('Pertemuan ${i + 1}'),
                ),
              ),
              onChanged: (v) {
                if (v != null) setState(() => _pertemuanKe = v);
              },
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _subjectCtrl,
            decoration: const InputDecoration(
              labelText: 'Mata Pelajaran',
              hintText: 'Masukkan nama mata pelajaran',
              prefixIcon: Icon(Icons.menu_book_outlined),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _materiCtrl,
            decoration: const InputDecoration(
              labelText: 'Materi Pokok / Kompetensi Dasar',
              hintText: 'Pokok bahasan yang diajarkan hari ini',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _ringkasanCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Ringkasan Kegiatan KBM',
              hintText: 'Metode pembelajaran, tugas, atau praktikum',
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _catatanCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Catatan Kelas (Opsional)',
              hintText: 'Kendala kelas, keaktifan, atau tindak lanjut siswa',
            ),
          ),
          VeloraFormActionFooter(
            primaryAction: FilledButton.icon(
              onPressed: _isSaving ? null : _saveManualJournal,
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 18),
              label: const Text('Simpan Jurnal'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return StreamBuilder<List<TeachingJournalEntry>>(
      stream: _journalsStream,
      builder: (
        BuildContext context,
        AsyncSnapshot<List<TeachingJournalEntry>> snap,
      ) {
        final List<TeachingJournalEntry> all =
            snap.data ?? const <TeachingJournalEntry>[];
        final String q = _searchCtrl.text.trim().toLowerCase();
        final List<TeachingJournalEntry> filtered = all.where((j) {
          if (q.isEmpty) return true;
          return j.subject.toLowerCase().contains(q) ||
              j.className.toLowerCase().contains(q) ||
              j.materiPokok.toLowerCase().contains(q) ||
              j.teacherName.toLowerCase().contains(q);
        }).toList();

        final Widget listPanel = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  hintText: 'Cari mata pelajaran, kelas, materi, atau guru...',
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 14),
            DesktopDataTableCard(
              emptyTitle: 'Belum ada Jurnal Mengajar tercatat',
              emptySubtitle:
                  'Isi formulir jurnal atau lengkapi otomatis saat menutup sesi presensi.',
              emptyIcon: Icons.menu_book_outlined,
              columns: const [
                DesktopTableColumn(label: 'Tanggal & Kelas', flex: 2),
                DesktopTableColumn(label: 'Mata Pelajaran & Materi', flex: 4),
                DesktopTableColumn(label: 'Rekap H/I/S/A', fixedWidth: 118),
                DesktopTableColumn(
                  label: 'Aksi',
                  fixedWidth: 56,
                  alignment: Alignment.centerRight,
                ),
              ],
              rows: filtered.map((j) {
                return DesktopTableRowData(
                  cells: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          j.tanggalKey,
                          style: AppTypography.heroMetric(
                            fontSize: 13,
                            color: _navy,
                          ),
                        ),
                        Text(
                          '${j.className} • P-${j.pertemuanKe}',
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
                          '${j.subject} — ${j.materiPokok}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.cardTitle(
                            fontSize: 13.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        if (widget.adminViewAll)
                          Text(
                            'Guru: ${j.teacherName}',
                            style: AppTypography.supporting(
                              fontSize: 11.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        if (j.catatanKelas.isNotEmpty)
                          Text(
                            'Catatan: ${j.catatanKelas}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      '${j.hadirCount} / ${j.izinCount} / ${j.sakitCount} / ${j.alpaCount}',
                      style: AppTypography.heroMetric(
                        fontSize: 12.5,
                        color: AppTypography.inkBody,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus Jurnal',
                      onPressed: () async {
                        final bool? ok = await showDialog<bool>(
                          context: context,
                          builder: (BuildContext ctx) => AlertDialog(
                            title: const Text('Hapus Jurnal Mengajar?'),
                            content: Text(
                              'Jurnal ${j.subject} (${j.className} • P-${j.pertemuanKe}) akan dihapus permanen.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Batal'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                ),
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Hapus'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await TeachingJournalService.deleteJournal(j.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Jurnal Mengajar berhasil dihapus.'),
                              backgroundColor: Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Gagal menghapus jurnal: $e'),
                              backgroundColor: const Color(0xFFDC2626),
                            ),
                          );
                        }
                      },
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ],
        );

        return Scaffold(
          backgroundColor: _bg,
          appBar: VeloraAdaptivePageHeader(
            title: widget.adminViewAll
                ? 'Monitoring Jurnal Mengajar Sekolah'
                : 'Jurnal Mengajar & Berita Acara',
            subtitle: widget.adminViewAll
                ? 'Rekap seluruh materi KBM guru SMA Negeri 2 Tondano'
                : 'Dokumentasi materi pokok & berita acara resmi setiap sesi KBM',
            desktopActions: [
              FilledButton.icon(
                onPressed:
                    _isExporting ? null : () => _exportPdf(filtered),
                style: FilledButton.styleFrom(
                  backgroundColor: _navy,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _isExporting
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf_rounded, size: 17),
                label: const Text('Ekspor Berita Acara PDF'),
              ),
            ],
            mobileActions: [
              IconButton(
                tooltip: 'Ekspor PDF Berita Acara',
                onPressed: _isExporting ? null : () => _exportPdf(filtered),
                icon: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: Colors.white,
                ),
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
              child: widget.adminViewAll
                  ? listPanel
                  : (isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 430, child: _buildComposeCard()),
                            const SizedBox(width: 22),
                            Expanded(child: listPanel),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildComposeCard(),
                            const SizedBox(height: 18),
                            listPanel,
                          ],
                        )),
            ),
          ),
        );
      },
    );
  }
}

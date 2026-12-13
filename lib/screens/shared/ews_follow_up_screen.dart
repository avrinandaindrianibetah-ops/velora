
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/attendance_analytics_service.dart';
import '../../services/ews_counseling_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Tindak Lanjut EWS, Log Pembinaan Siswa, Surat Panggilan Orang Tua PDF & WhatsApp.
class EwsFollowUpScreen extends StatefulWidget {
  final EwsStudentAlert student;

  const EwsFollowUpScreen({
    super.key,
    required this.student,
  });

  @override
  State<EwsFollowUpScreen> createState() => _EwsFollowUpScreenState();
}

class _EwsFollowUpScreenState extends State<EwsFollowUpScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _parentNameCtrl = TextEditingController();
  final TextEditingController _parentPhoneCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();

  static const List<String> _warningLevels = <String>[
    'Pemantauan Rutin',
    'SP 1 / Pembinaan Wali Kelas',
    'SP 2 / Surat Panggilan Orang Tua',
  ];

  late String _status;
  late String _warningLevel;
  late final Stream<EwsCaseRecord?> _caseStream;
  bool _initializedFromRemote = false;
  bool _isSaving = false;
  bool _isExportingPdf = false;
  String _actorName = 'Wali Kelas / BK';

  String _sanitizeWarningLevel(String raw) {
    final String clean = raw.trim();
    if (_warningLevels.contains(clean)) return clean;
    final String lower = clean.toLowerCase();
    if (lower.contains('sp 2') || lower.contains('panggilan')) {
      return _warningLevels[2];
    }
    if (lower.contains('sp 1') || lower.contains('wali')) {
      return _warningLevels[1];
    }
    return _warningLevels.first;
  }

  @override
  void initState() {
    super.initState();
    _status = EwsFollowUpStatus.monitored;
    _warningLevel = _sanitizeWarningLevel(
      EwsCounselingService.recommendedWarningLevel(
        attendancePercent: widget.student.attendancePercent,
        alpaCount: widget.student.alpa,
      ),
    );
    _caseStream = EwsCounselingService.streamCase(widget.student.studentUid);
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  @override
  void dispose() {
    _parentNameCtrl.dispose();
    _parentPhoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _syncInitialCase(EwsCaseRecord? record) {
    if (_initializedFromRemote || record == null) return;
    _initializedFromRemote = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _status = EwsFollowUpStatus.all.contains(record.status)
            ? record.status
            : EwsFollowUpStatus.monitored;
        if (record.warningLevel.isNotEmpty) {
          _warningLevel = _sanitizeWarningLevel(record.warningLevel);
        }
        if (_parentNameCtrl.text.isEmpty) {
          _parentNameCtrl.text = record.parentName;
        }
        if (_parentPhoneCtrl.text.isEmpty) {
          _parentPhoneCtrl.text = record.parentPhone;
        }
      });
    });
  }

  Future<void> _saveFollowUp({String actionType = 'Pembaruan Status'}) async {
    final String note = _noteCtrl.text.trim();
    if (note.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tuliskan catatan tindak lanjut pembinaan terlebih dahulu.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await EwsCounselingService.saveCaseUpdate(
        studentUid: widget.student.studentUid,
        studentName: widget.student.studentName,
        nisn: widget.student.nisn,
        kelas: widget.student.kelas,
        status: _status,
        warningLevel: _warningLevel,
        parentName: _parentNameCtrl.text.trim(),
        parentPhone: _parentPhoneCtrl.text.trim(),
        actionType: actionType,
        note: note,
        actorName: _actorName,
      );
      if (!mounted) return;
      _noteCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Log tindak lanjut pembinaan EWS berhasil disimpan.'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan log pembinaan: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _exportSummonsPdf() async {
    setState(() => _isExportingPdf = true);
    try {
      final Uint8List pdfBytes =
          await ReportExportService.generateParentSummonsPdfBytes(
        studentName: widget.student.studentName,
        nisn: widget.student.nisn,
        kelas: widget.student.kelas,
        attendancePercent: widget.student.attendancePercent,
        alpaCount: widget.student.alpa,
        warningLevel: _warningLevel,
        counselingNote: _noteCtrl.text.trim(),
        waliKelasName: _actorName,
        parentName: _parentNameCtrl.text.trim(),
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Surat_Panggilan_OrangTua_${ReportExportService.sanitizeFileSegment(widget.student.studentName)}.pdf',
        bytes: pdfBytes,
        mimeType: 'application/pdf',
        subject: 'Surat Panggilan Orang Tua - ${widget.student.studentName}',
        text:
            'Terlampir Surat Panggilan Orang Tua / Pembinaan EWS SMA Negeri 2 Tondano.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencetak Surat Panggilan PDF: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExportingPdf = false);
    }
  }

  Future<void> _shareOrCopyWhatsApp({required bool copyOnly}) async {
    final String message = EwsCounselingService.buildWhatsAppParentMessage(
      studentName: widget.student.studentName,
      kelas: widget.student.kelas,
      attendancePercent: widget.student.attendancePercent,
      alpaCount: widget.student.alpa,
      warningLevel: _warningLevel,
      counselingNote: _noteCtrl.text.trim(),
      senderName: _actorName,
      parentName: _parentNameCtrl.text.trim(),
    );
    final String waLink = EwsCounselingService.buildWhatsAppDeepLink(
      rawPhone: _parentPhoneCtrl.text.trim(),
      message: message,
    );

    if (copyOnly) {
      await Clipboard.setData(
        ClipboardData(text: '$message\n\nTautan WhatsApp:\n$waLink'),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pesan & tautan WhatsApp Orang Tua berhasil disalin ke clipboard.',
          ),
          backgroundColor: Color(0xFF059669),
        ),
      );
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        text: '$message\n\nTautan langsung: $waLink',
        subject:
            'Pemberitahuan Kehadiran ${widget.student.studentName} - SMA Negeri 2 Tondano',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final EwsStudentAlert s = widget.student;

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Tindak Lanjut Pembinaan EWS',
        subtitle: '${s.studentName} (${s.kelas}) • NISN ${s.nisn}',
        desktopActions: [
          OutlinedButton.icon(
            onPressed: () => _shareOrCopyWhatsApp(copyOnly: true),
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: const Text('Salin Pesan WhatsApp'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _isExportingPdf ? null : _exportSummonsPdf,
            style: FilledButton.styleFrom(
              backgroundColor: _navy,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: _isExportingPdf
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.picture_as_pdf_rounded, size: 17),
            label: const Text('Cetak Surat Panggilan PDF'),
          ),
        ],
        mobileActions: [
          IconButton(
            tooltip: 'Cetak Surat Panggilan PDF',
            onPressed: _isExportingPdf ? null : _exportSummonsPdf,
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
          ),
        ],
      ),
      body: StreamBuilder<EwsCaseRecord?>(
        stream: _caseStream,
        builder: (
          BuildContext context,
          AsyncSnapshot<EwsCaseRecord?> snap,
        ) {
          final EwsCaseRecord? record = snap.data;
          _syncInitialCase(record);

          final Widget formCard = Container(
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
                    Velora3DIconBadge(
                      icon: Icons.support_agent_rounded,
                      tone: s.severity == EwsSeverity.critical
                          ? Velora3DIconTone.danger
                          : Velora3DIconTone.warning,
                      size: Velora3DIconSize.medium,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Form Tindak Lanjut & Surat Panggilan',
                            style: AppTypography.cardTitle(
                              fontSize: 15.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            'Kehadiran ${s.attendancePercent.toStringAsFixed(1)}% • Alpa ${s.alpa} • Terlambat ${s.terlambat}',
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
                    key: ValueKey<String>('ews_status_$_status'),
                    initialValue: EwsFollowUpStatus.all.contains(_status)
                        ? _status
                        : EwsFollowUpStatus.monitored,
                    decoration: const InputDecoration(
                      labelText: 'Tahap Penanganan Kasus',
                      prefixIcon: Icon(Icons.flag_outlined),
                    ),
                    items: EwsFollowUpStatus.all
                        .map(
                          (st) => DropdownMenuItem<String>(
                            value: st,
                            child: Text(st),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                  right: DropdownButtonFormField<String>(
                    key: ValueKey<String>('ews_warn_$_warningLevel'),
                    initialValue: _sanitizeWarningLevel(_warningLevel),
                    decoration: const InputDecoration(
                      labelText: 'Tingkat Pembinaan',
                      prefixIcon: Icon(Icons.gavel_rounded),
                    ),
                    items: _warningLevels
                        .map(
                          (lv) => DropdownMenuItem<String>(
                            value: lv,
                            child: Text(lv),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _warningLevel = v);
                    },
                  ),
                ),
                const SizedBox(height: 14),
                VeloraFormFieldRow(
                  left: TextField(
                    controller: _parentNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Orang Tua / Wali (Opsional)',
                      prefixIcon: Icon(Icons.family_restroom_rounded),
                    ),
                  ),
                  right: TextField(
                    controller: _parentPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Nomor WhatsApp Orang Tua',
                      hintText: '0812xxxxxxxx',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _noteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Hasil Konseling / Pembinaan',
                    hintText:
                        'Catat hasil wawancara siswa, komitmen perbaikan, atau respons orang tua',
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _shareOrCopyWhatsApp(copyOnly: false),
                      icon: const Icon(
                        Icons.chat_rounded,
                        size: 17,
                        color: Color(0xFF059669),
                      ),
                      label: const Text('Bagikan ke WhatsApp Orang Tua'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _isExportingPdf ? null : _exportSummonsPdf,
                      icon: const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 17,
                        color: Color(0xFFDC2626),
                      ),
                      label: const Text('Surat Panggilan PDF'),
                    ),
                  ],
                ),
                VeloraFormActionFooter(
                  primaryAction: FilledButton.icon(
                    onPressed: _isSaving ? null : () => _saveFollowUp(),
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
                    label: const Text('Simpan Log Pembinaan'),
                  ),
                ),
              ],
            ),
          );

          final List<EwsCounselingLogItem> logs =
              record?.logs ?? const <EwsCounselingLogItem>[];

          final Widget timelineCard = Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Riwayat Kronologis Pembinaan (${logs.length})',
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                const SizedBox(height: 14),
                if (logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'Belum ada catatan pembinaan untuk siswa ini. Simpan log pertama melalui formulir.',
                      style: AppTypography.supporting(
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  )
                else
                  ...logs.map(
                    (log) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              DesktopStatusDot(
                                label: log.status,
                                color: log.status == EwsFollowUpStatus.resolved
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFD97706),
                              ),
                              const Spacer(),
                              Text(
                                log.timestampLabel,
                                style: AppTypography.supporting(
                                  fontSize: 11.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            log.note,
                            style: AppTypography.body(
                              fontSize: 13,
                              color: AppTypography.inkBody,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Oleh: ${log.actorName} • ${log.actionType}',
                            style: AppTypography.supporting(
                              fontSize: 11.5,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: formCard),
                        const SizedBox(width: 22),
                        Expanded(flex: 2, child: timelineCard),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        formCard,
                        const SizedBox(height: 16),
                        timelineCard,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

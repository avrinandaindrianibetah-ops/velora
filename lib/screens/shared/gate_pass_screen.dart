import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/gate_attendance_service.dart';
import '../../services/gate_pass_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Digital Gate Pass / Izin Keluar Lingkungan Sekolah Saat Jam KBM.
/// - `staffMode: false`: Siswa mengajukan izin keluar/dispensasi & menampilkan QR sah.
/// - `staffMode: true`: Guru Piket / Wali Kelas / Admin menyetujui & memindai keluar/kembali.
class GatePassScreen extends StatefulWidget {
  final bool staffMode;
  final String studentUid;
  final String studentName;
  final String studentNisn;
  final String studentClass;

  const GatePassScreen({
    super.key,
    this.staffMode = false,
    this.studentUid = '',
    this.studentName = '',
    this.studentNisn = '',
    this.studentClass = '',
  });

  @override
  State<GatePassScreen> createState() => _GatePassScreenState();
}

class _GatePassScreenState extends State<GatePassScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _reasonCtrl = TextEditingController();
  final TextEditingController _exitTimeCtrl = TextEditingController(
    text: GateAttendanceService.formatWitaTime(
      AcademicCalendarService.nowWita(),
      alreadyWita: true,
    ),
  );
  final TextEditingController _returnTimeCtrl = TextEditingController();
  final TextEditingController _qrVerifyCtrl = TextEditingController();

  String _category = GatePassService.categories.first;
  String _staffStatusFilter = 'semua';
  bool _isEarlyDismissal = true;
  bool _isSubmitting = false;
  String? _busyPassId;
  String _resolvedActorName = 'Petugas Sekolah';
  late final Stream<List<GatePassRecord>> _passesStream;

  @override
  void initState() {
    super.initState();
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    _passesStream = widget.staffMode
        ? GatePassService.streamAllGatePasses()
        : GatePassService.streamForStudent(uid);
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _resolvedActorName = name);
    });
  }

  Future<void> _runStaffAction({
    required String passId,
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    if (_busyPassId != null) return;
    setState(() => _busyPassId = passId);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(successMessage),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memproses Gate Pass: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyPassId = null);
    }
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _exitTimeCtrl.dispose();
    _returnTimeCtrl.dispose();
    _qrVerifyCtrl.dispose();
    super.dispose();
  }

  String get _actorName => _resolvedActorName;

  Future<void> _verifyQrCode(List<GatePassRecord> items) async {
    final String raw = _qrVerifyCtrl.text.trim();
    if (raw.isEmpty) return;
    final GatePassQrVerificationResult ver = GatePassService.verifyGatePassQr(
      raw,
      expectedTodayKey: AcademicCalendarService.todayWitaDateKey(),
    );
    if (!ver.isValid || ver.passId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ver.errorMessage ?? 'QR Izin Keluar tidak valid.'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
      return;
    }
    final GatePassRecord? match = items.cast<GatePassRecord?>().firstWhere(
          (GatePassRecord? p) => p?.id == ver.passId,
          orElse: () => null,
        );
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QR valid, namun data Gate Pass tidak ditemukan di daftar aktif.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    try {
      if (match.status == GatePassStatus.approved) {
        await GatePassService.markGatePassScanned(
          pass: match,
          markReturned: false,
          officerName: _actorName,
        );
        _qrVerifyCtrl.clear();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR Sah — ${match.studentName} dicatat keluar gerbang.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      } else if (match.status == GatePassStatus.exited && !match.isEarlyDismissal) {
        await GatePassService.markGatePassScanned(
          pass: match,
          markReturned: true,
          officerName: _actorName,
        );
        _qrVerifyCtrl.clear();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR Sah — ${match.studentName} dicatat kembali ke sekolah.'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'QR terverifikasi milik ${match.studentName} (Status saat ini: ${match.status}).',
            ),
            backgroundColor: _navy,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memverifikasi QR Gate Pass: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _submitRequest() async {
    if (_reasonCtrl.text.trim().length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Jelaskan alasan izin keluar minimal 5 karakter.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    if (!_isEarlyDismissal && _returnTimeCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi estimasi jam kembali (WITA) untuk izin sementara.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    final String uid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    if (uid.isEmpty) return;

    setState(() => _isSubmitting = true);
    try {
      await GatePassService.requestGatePass(
        studentUid: uid,
        studentName: widget.studentName.isEmpty ? _actorName : widget.studentName,
        studentNisn: widget.studentNisn,
        studentClass: widget.studentClass,
        category: _category,
        reason: _reasonCtrl.text.trim(),
        exitTimeTarget: _exitTimeCtrl.text.trim(),
        returnTimeTarget: _returnTimeCtrl.text.trim(),
        isEarlyDismissal: _isEarlyDismissal,
      );
      if (!mounted) return;
      _reasonCtrl.clear();
      _returnTimeCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Permohonan Digital Gate Pass terkirim. Menunggu persetujuan Guru Piket / Wali Kelas.',
          ),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengirim permohonan Gate Pass: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case GatePassStatus.approved:
        return const Color(0xFF10B981);
      case GatePassStatus.exited:
        return const Color(0xFF2563EB);
      case GatePassStatus.returned:
        return const Color(0xFF0F766E);
      case GatePassStatus.rejected:
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFFD97706);
    }
  }

  void _showQrModal(GatePassRecord pass) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Digital Gate Pass Resmi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: pass.qrPayload,
              size: 190,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: _navy,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${pass.studentName} (${pass.studentClass})',
              style: AppTypography.cardTitle(fontSize: 14, color: _navy),
            ),
            Text(
              '${pass.category} • Disetujui: ${pass.approvedBy}',
              textAlign: TextAlign.center,
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkMuted,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _navy),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestForm() {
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
          const Row(
            children: [
              Velora3DIconBadge(
                icon: Icons.directions_walk_rounded,
                tone: Velora3DIconTone.warning,
                size: Velora3DIconSize.medium,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Ajukan Izin Keluar / Dispensasi',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(
              labelText: 'Keperluan / Kategori',
              prefixIcon: Icon(Icons.category_outlined),
            ),
            items: GatePassService.categories
                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => _category = v);
            },
          ),
          const SizedBox(height: 12),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _isEarlyDismissal,
            activeTrackColor: _navy,
            title: Text(
              'Pulang Lebih Awal (Tidak Kembali Hari Ini)',
              style: AppTypography.subtitle(fontSize: 13),
            ),
            onChanged: (v) => setState(() => _isEarlyDismissal = v),
          ),
          const SizedBox(height: 8),
          VeloraFormFieldRow(
            left: TextField(
              controller: _exitTimeCtrl,
              decoration: const InputDecoration(
                labelText: 'Rencana Jam Keluar (WITA)',
                hintText: '10:30',
              ),
            ),
            right: _isEarlyDismissal
                ? null
                : TextField(
                    controller: _returnTimeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Estimasi Kembali (WITA)',
                      hintText: '12:00',
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Keterangan Lengkap',
              hintText: 'Tuliskan keperluan izin keluar atau penjemput secara jelas',
            ),
          ),
          VeloraFormActionFooter(
            primaryAction: FilledButton.icon(
              onPressed: _isSubmitting ? null : _submitRequest,
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 17),
              label: const Text('Ajukan Gate Pass'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: widget.staffMode
            ? 'Persetujuan Digital Gate Pass & Dispensasi'
            : 'Izin Keluar / Digital Gate Pass',
        subtitle: widget.staffMode
            ? 'Setujui dispensasi jam KBM & catat keluar/kembali gerbang sekolah'
            : 'Dispensasi keluar sementara atau pulang awal terverifikasi Orang Tua',
      ),
      body: StreamBuilder<List<GatePassRecord>>(
        stream: _passesStream,
        builder: (
          BuildContext context,
          AsyncSnapshot<List<GatePassRecord>> snap,
        ) {
          final List<GatePassRecord> allItems =
              snap.data ?? const <GatePassRecord>[];
          final List<GatePassRecord> items = widget.staffMode
              ? allItems.where((p) {
                  if (_staffStatusFilter == 'menunggu') {
                    return p.status == GatePassStatus.pending;
                  }
                  if (_staffStatusFilter == 'disetujui') {
                    return p.status == GatePassStatus.approved;
                  }
                  if (_staffStatusFilter == 'keluar') {
                    return p.status == GatePassStatus.exited;
                  }
                  if (_staffStatusFilter == 'selesai') {
                    return p.status == GatePassStatus.returned ||
                        p.status == GatePassStatus.rejected;
                  }
                  return true;
                }).toList()
              : allItems;

          final Widget listTable = LayoutBuilder(
            builder: (BuildContext ctx, BoxConstraints constraints) {
              final Widget table = DesktopDataTableCard(
                emptyTitle: 'Belum ada permohonan Digital Gate Pass',
                emptySubtitle: widget.staffMode
                    ? 'Permohonan izin keluar sementara atau pulang awal dari siswa tampil di sini.'
                    : 'Ajukan izin keluar jika memiliki dispensasi lomba atau izin UKS.',
                emptyIcon: Icons.directions_walk_rounded,
                columns: [
                  const DesktopTableColumn(label: 'Siswa & Keperluan', flex: 3),
                  const DesktopTableColumn(label: 'Jam & Tanggal', flex: 2),
                  const DesktopTableColumn(label: 'Status', flex: 2),
                  DesktopTableColumn(
                    label: 'Aksi',
                    fixedWidth: widget.staffMode ? 190 : 120,
                    alignment: Alignment.centerRight,
                  ),
                ],
                rows: items.map((pass) {
                  final bool isBusy = _busyPassId == pass.id;
                  return DesktopTableRowData(
                    cells: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${pass.studentName} (${pass.studentClass})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle(
                              fontSize: 13.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            '${pass.category} • ${pass.reason}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${pass.tanggalKey}\n${pass.exitTimeTarget} → ${pass.returnTimeTarget}',
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkBody,
                        ),
                      ),
                      DesktopStatusDot(
                        label: pass.status,
                        color: _statusColor(pass.status),
                      ),
                      if (widget.staffMode)
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.end,
                          children: [
                            if (pass.status == GatePassStatus.pending) ...[
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF059669),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  minimumSize: Size.zero,
                                ),
                                onPressed: isBusy
                                    ? null
                                    : () => _runStaffAction(
                                          passId: pass.id,
                                          action: () =>
                                              GatePassService.approveGatePass(
                                            pass: pass,
                                            approverName: _actorName,
                                          ),
                                          successMessage:
                                              'Gate Pass ${pass.studentName} disetujui.',
                                        ),
                                child: const Text('Setujui'),
                              ),
                              TextButton(
                                onPressed: isBusy
                                    ? null
                                    : () => _runStaffAction(
                                          passId: pass.id,
                                          action: () =>
                                              GatePassService.rejectGatePass(
                                            passId: pass.id,
                                            actorName: _actorName,
                                            studentUid: pass.studentUid,
                                            category: pass.category,
                                          ),
                                          successMessage:
                                              'Gate Pass ${pass.studentName} ditolak.',
                                        ),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFFDC2626),
                                  minimumSize: Size.zero,
                                ),
                                child: const Text('Tolak'),
                              ),
                            ] else if (pass.status == GatePassStatus.approved)
                              OutlinedButton(
                                onPressed: isBusy
                                    ? null
                                    : () => _runStaffAction(
                                          passId: pass.id,
                                          action: () => GatePassService
                                              .markGatePassScanned(
                                            pass: pass,
                                            markReturned: false,
                                            officerName: _actorName,
                                          ),
                                          successMessage:
                                              '${pass.studentName} dicatat keluar gerbang.',
                                        ),
                                child: const Text('Catat Keluar'),
                              )
                            else if (pass.status == GatePassStatus.exited &&
                                !pass.isEarlyDismissal)
                              OutlinedButton(
                                onPressed: isBusy
                                    ? null
                                    : () => _runStaffAction(
                                          passId: pass.id,
                                          action: () => GatePassService
                                              .markGatePassScanned(
                                            pass: pass,
                                            markReturned: true,
                                            officerName: _actorName,
                                          ),
                                          successMessage:
                                              '${pass.studentName} dicatat kembali ke sekolah.',
                                        ),
                                child: const Text('Catat Kembali'),
                              )
                            else
                              Text(
                                pass.verifiedExitWita.isNotEmpty
                                    ? 'Keluar ${pass.verifiedExitWita}'
                                    : '-',
                                style: AppTypography.supporting(
                                  fontSize: 11.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                          ],
                        )
                      else if (pass.canShowQr && pass.qrPayload.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => _showQrModal(pass),
                          icon: const Icon(Icons.qr_code_rounded, size: 16),
                          label: const Text('QR Pass'),
                        )
                      else
                        Text(
                          '-',
                          style: AppTypography.supporting(
                            color: AppTypography.inkMuted,
                          ),
                        ),
                    ],
                  );
                }).toList(),
              );
              if (constraints.maxWidth < 720) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: 720, child: table),
                );
              }
              return table;
            },
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: widget.staffMode
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _qrVerifyCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Verifikasi Kode QR Gate Pass di Pos Gerbang',
                                    hintText: 'Tempel atau pindai kode VLRGP1|...',
                                    prefixIcon: Icon(Icons.qr_code_scanner_rounded),
                                  ),
                                  onSubmitted: (_) => _verifyQrCode(allItems),
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: _navy,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                ),
                                onPressed: () => _verifyQrCode(allItems),
                                child: const Text('Verifikasi'),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text('Semua (${allItems.length})'),
                                selected: _staffStatusFilter == 'semua',
                                onSelected: (_) => setState(
                                    () => _staffStatusFilter = 'semua'),
                              ),
                              ChoiceChip(
                                label: Text(
                                  'Menunggu (${allItems.where((p) => p.status == GatePassStatus.pending).length})',
                                ),
                                selected: _staffStatusFilter == 'menunggu',
                                onSelected: (_) => setState(
                                    () => _staffStatusFilter = 'menunggu'),
                              ),
                              ChoiceChip(
                                label: Text(
                                  'Disetujui (${allItems.where((p) => p.status == GatePassStatus.approved).length})',
                                ),
                                selected: _staffStatusFilter == 'disetujui',
                                onSelected: (_) => setState(
                                    () => _staffStatusFilter = 'disetujui'),
                              ),
                              ChoiceChip(
                                label: Text(
                                  'Keluar (${allItems.where((p) => p.status == GatePassStatus.exited).length})',
                                ),
                                selected: _staffStatusFilter == 'keluar',
                                onSelected: (_) => setState(
                                    () => _staffStatusFilter = 'keluar'),
                              ),
                              ChoiceChip(
                                label: Text(
                                  'Selesai/Ditolak (${allItems.where((p) => p.status == GatePassStatus.returned || p.status == GatePassStatus.rejected).length})',
                                ),
                                selected: _staffStatusFilter == 'selesai',
                                onSelected: (_) => setState(
                                    () => _staffStatusFilter = 'selesai'),
                              ),
                            ],
                          ),
                        ),
                        listTable,
                      ],
                    )
                  : (isDesktop
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 420, child: _buildRequestForm()),
                            const SizedBox(width: 22),
                            Expanded(child: listTable),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildRequestForm(),
                            const SizedBox(height: 16),
                            listTable,
                          ],
                        )),
            ),
          );
        },
      ),
    );
  }
}

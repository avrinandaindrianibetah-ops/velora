import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/school_event_attendance_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Presensi Kegiatan Non-KBM, Upacara Bendera & Ekstrakurikuler
/// menggunakan pemindaian QR Kartu Pelajar Digital secara beruntun.
class SchoolEventsScreen extends StatefulWidget {
  const SchoolEventsScreen({super.key});

  @override
  State<SchoolEventsScreen> createState() => _SchoolEventsScreenState();
}

class _SchoolEventsScreenState extends State<SchoolEventsScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _locationCtrl = TextEditingController(
    text: 'Lapangan Utama SMA Negeri 2 Tondano',
  );
  final TextEditingController _manualQrCtrl = TextEditingController();

  String _category = SchoolEventAttendanceService.categories.first;
  String? _activeScanEventId;
  bool _showCamera = false;
  bool _isSaving = false;
  bool _isProcessingScan = false;
  String? _lastFeedback;
  String _lastScannedRaw = '';
  DateTime? _lastScannedAt;
  String _actorName = 'Pembina Kegiatan';
  late final Stream<List<SchoolEventSession>> _eventsStream;

  @override
  void initState() {
    super.initState();
    _eventsStream = SchoolEventAttendanceService.streamAllEvents();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locationCtrl.dispose();
    _manualQrCtrl.dispose();
    super.dispose();
  }

  void _showAttendeesDialog(SchoolEventSession ev) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(
          'Peserta Hadir — ${ev.title}',
          style: AppTypography.cardTitle(fontSize: 15, color: _navy),
        ),
        content: SizedBox(
          width: 440,
          child: ev.attendees.isEmpty
              ? Text(
                  'Belum ada siswa yang tercatat hadir pada kegiatan ini.',
                  style: AppTypography.supporting(color: AppTypography.inkMuted),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: ev.attendees.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    itemBuilder: (_, int i) {
                      final EventAttendeeEntry a = ev.attendees[i];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          a.studentName,
                          style: AppTypography.subtitle(
                            fontSize: 13.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        subtitle: Text(
                          '${a.studentClass}${a.studentNisn.isNotEmpty ? ' • NISN ${a.studentNisn}' : ''}',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                        trailing: Text(
                          '${a.checkedInWita} WITA',
                          style: AppTypography.dataValue(
                            fontSize: 12,
                            color: _navy,
                          ),
                        ),
                      );
                    },
                  ),
                ),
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

  Future<void> _createEvent() async {
    if (_titleCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama kegiatan minimal 3 karakter.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    setState(() => _isSaving = true);
    try {
      final String id = await SchoolEventAttendanceService.createEvent(
        title: _titleCtrl.text.trim(),
        category: _category,
        location: _locationCtrl.text.trim(),
        organizerName: _actorName,
      );
      if (!mounted) return;
      _titleCtrl.clear();
      setState(() => _activeScanEventId = id);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sesi kegiatan dibuat & siap memindai QR Kartu Pelajar.'),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal membuat sesi kegiatan: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _handleScan(
    String eventId,
    String rawQr, {
    bool fromCamera = false,
  }) async {
    final String cleanRaw = rawQr.trim();
    if (_isProcessingScan || cleanRaw.isEmpty) return;
    if (fromCamera &&
        cleanRaw == _lastScannedRaw &&
        _lastScannedAt != null &&
        DateTime.now().difference(_lastScannedAt!) <
            const Duration(milliseconds: 2500)) {
      return;
    }
    _lastScannedRaw = cleanRaw;
    _lastScannedAt = DateTime.now();
    setState(() => _isProcessingScan = true);
    try {
      final res = await SchoolEventAttendanceService.checkInViaStudentIdQr(
        eventId: eventId,
        rawQrPayload: cleanRaw,
      );
      if (!mounted) return;
      _manualQrCtrl.clear();
      setState(() => _lastFeedback = res.message);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor:
              res.added ? const Color(0xFF059669) : const Color(0xFFB45309),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat kehadiran QR: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessingScan = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Presensi Upacara, Ekskul & Kegiatan',
        subtitle:
            'Pindai QR Kartu Pelajar Digital secara cepat untuk kegiatan non-KBM',
      ),
      body: StreamBuilder<List<SchoolEventSession>>(
        stream: _eventsStream,
        builder: (
          BuildContext context,
          AsyncSnapshot<List<SchoolEventSession>> snap,
        ) {
          final List<SchoolEventSession> events =
              snap.data ?? const <SchoolEventSession>[];
          final SchoolEventSession? activeEvent = _activeScanEventId != null
              ? events.cast<SchoolEventSession?>().firstWhere(
                    (e) => e?.id == _activeScanEventId,
                    orElse: () => events.isNotEmpty ? events.first : null,
                  )
              : (events.isNotEmpty ? events.first : null);

          final Widget createAndScanCard = Container(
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
                      icon: Icons.flag_rounded,
                      tone: Velora3DIconTone.primary,
                      size: Velora3DIconSize.medium,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Buka Sesi Kegiatan Sekolah',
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
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Kegiatan',
                    hintText: 'Masukkan nama kegiatan sekolah / ekstrakurikuler',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: SchoolEventAttendanceService.categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(labelText: 'Lokasi'),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _isSaving ? null : _createEvent,
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: const Text('Buat Sesi Kegiatan Baru'),
                ),
                if (activeEvent != null) ...[
                  const SizedBox(height: 20),
                  const Divider(height: 1),
                  const SizedBox(height: 16),
                  Text(
                    'Scan QR Peserta: ${activeEvent.title}',
                    style: AppTypography.cardTitle(fontSize: 14, color: _navy),
                  ),
                  const SizedBox(height: 8),
                  if (!activeEvent.isOpen)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Text(
                        'Sesi kegiatan ini sedang ditutup. Buka kembali sesi pada daftar di samping untuk memindai QR peserta.',
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkSecondary,
                        ),
                      ),
                    )
                  else ...[
                    if (_showCamera) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          height: 220,
                          child: MobileScanner(
                            errorBuilder: (ctx, error) => Container(
                              color: const Color(0xFF0F172A),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.all(16),
                              child: const Text(
                                'Kamera tidak tersedia atau izin ditolak. Gunakan kolom token manual di bawah.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            onDetect: (BarcodeCapture cap) {
                              for (final Barcode b in cap.barcodes) {
                                final String? raw = b.rawValue;
                                if (raw != null && raw.startsWith('VLRID1|')) {
                                  _handleScan(
                                    activeEvent.id,
                                    raw,
                                    fromCamera: true,
                                  );
                                  break;
                                }
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        onPressed: () => setState(() => _showCamera = false),
                        child: const Text('Tutup Kamera'),
                      ),
                    ] else
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showCamera = true),
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                        label: const Text('Scan QR Kartu Pelajar (Beruntun)'),
                      ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _manualQrCtrl,
                      decoration: InputDecoration(
                        labelText: 'Atau Tempel Token QR Kartu Pelajar',
                        hintText: 'VLRID1|...',
                        suffixIcon: IconButton(
                          onPressed: () =>
                              _handleScan(activeEvent.id, _manualQrCtrl.text),
                          icon: const Icon(Icons.send_rounded, color: _navy),
                        ),
                      ),
                      onSubmitted: (val) => _handleScan(activeEvent.id, val),
                    ),
                  ],
                  if (_lastFeedback != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _lastFeedback!,
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: const Color(0xFF065F46),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );

          final Widget eventsListCard = LayoutBuilder(
            builder: (BuildContext ctx, BoxConstraints constraints) {
              final Widget table = DesktopDataTableCard(
                emptyTitle: 'Belum ada sesi kegiatan non-KBM',
                emptySubtitle:
                    'Buat sesi Upacara Bendera, Pramuka, atau Ekstrakurikuler di samping.',
                emptyIcon: Icons.flag_outlined,
                columns: const [
                  DesktopTableColumn(label: 'Kegiatan & Lokasi', flex: 3),
                  DesktopTableColumn(label: 'Tanggal', fixedWidth: 96),
                  DesktopTableColumn(label: 'Peserta', fixedWidth: 94),
                  DesktopTableColumn(
                    label: 'Status & Aksi',
                    fixedWidth: 190,
                    alignment: Alignment.centerRight,
                  ),
                ],
                rows: events.map((ev) {
                  final bool isSelected = activeEvent?.id == ev.id;
                  return DesktopTableRowData(
                    onTap: () => setState(() => _activeScanEventId = ev.id),
                    cells: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${ev.title}${isSelected ? ' (Dipilih)' : ''}',
                            style: AppTypography.cardTitle(
                              fontSize: 13.5,
                              color:
                                  isSelected ? const Color(0xFF1D4ED8) : _navy,
                            ),
                          ),
                          Text(
                            '${ev.category} • ${ev.location}',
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
                        ev.tanggalKey,
                        style: AppTypography.supporting(fontSize: 12),
                      ),
                      InkWell(
                        onTap: () => _showAttendeesDialog(ev),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '${ev.attendees.length} siswa',
                            style: AppTypography.dataValue(
                              fontSize: 13,
                              color: const Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DesktopStatusDot(
                            label: ev.isOpen ? 'Dibuka' : 'Ditutup',
                            color: ev.isOpen
                                ? const Color(0xFF10B981)
                                : const Color(0xFF94A3B8),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              foregroundColor: ev.isOpen
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF059669),
                            ),
                            onPressed: () async {
                              final ScaffoldMessengerState messenger =
                                  ScaffoldMessenger.of(context);
                              try {
                                await SchoolEventAttendanceService
                                    .toggleEventOpen(ev.id, !ev.isOpen);
                                if (!mounted) return;
                                if (ev.isOpen && activeEvent?.id == ev.id) {
                                  setState(() => _showCamera = false);
                                }
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ev.isOpen
                                          ? 'Sesi "${ev.title}" ditutup.'
                                          : 'Sesi "${ev.title}" dibuka kembali.',
                                    ),
                                  ),
                                );
                              } catch (e) {
                                if (!mounted) return;
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Gagal mengubah status sesi: $e',
                                    ),
                                    backgroundColor: const Color(0xFFDC2626),
                                  ),
                                );
                              }
                            },
                            child: Text(ev.isOpen ? 'Tutup' : 'Buka'),
                          ),
                        ],
                      ),
                    ],
                  );
                }).toList(),
              );
              if (constraints.maxWidth < 680) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(width: 680, child: table),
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
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 420, child: createAndScanCard),
                        const SizedBox(width: 22),
                        Expanded(child: eventsListCard),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        createAndScanCard,
                        const SizedBox(height: 16),
                        eventsListCard,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/report_export_service.dart';
import '../../services/teacher_daily_attendance_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Rekap & Pemantauan Kehadiran Harian Guru / Tendik (Admin & Kepala Sekolah).
class AdminTeacherAttendanceScreen extends StatefulWidget {
  const AdminTeacherAttendanceScreen({super.key});

  @override
  State<AdminTeacherAttendanceScreen> createState() =>
      _AdminTeacherAttendanceScreenState();
}

class _AdminTeacherAttendanceScreenState
    extends State<AdminTeacherAttendanceScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  String _viewTab = 'hari_ini'; // 'hari_ini' | 'ringkasan'
  String _selectedDateKey = AcademicCalendarService.todayWitaDateKey();
  String _searchQuery = '';
  bool _isExporting = false;
  String _actorName = 'Administrator';
  late final TextEditingController _searchCtrl;
  late final Stream<List<TeacherDailyAttendanceRecord>> _recordsStream;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _recordsStream = TeacherDailyAttendanceService.streamAllRecords();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final DateTime initial = DateTime.tryParse(_selectedDateKey) ??
        AcademicCalendarService.nowWita();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDateKey = AcademicCalendarService.formatWitaDateKey(
          picked,
          alreadyWita: true,
        );
      });
    }
  }

  Future<void> _exportPdf(List<TeacherMonthlySummary> summaries) async {
    if (summaries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada catatan kehadiran guru untuk diekspor.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      final Uint8List pdfBytes =
          await ReportExportService.generateTeacherAttendancePdfBytes(
        summaries: summaries,
        periodLabel:
            'Tahun Ajaran ${AcademicYearHelper.getCurrentAcademicYear()}',
        issuedBy: _actorName,
        registerStamp: true,
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Rekap_Kehadiran_Guru_${AcademicCalendarService.todayWitaDateKey()}.pdf',
        bytes: pdfBytes,
        mimeType: 'application/pdf',
        subject: 'Rekap Kehadiran Harian Guru SMA Negeri 2 Tondano',
        text: 'Terlampir PDF Resmi Rekap Kehadiran Guru lengkap dengan QR verifikasi.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor PDF kehadiran guru: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String todayKey = AcademicCalendarService.todayWitaDateKey();
    final bool isViewingToday = _selectedDateKey == todayKey;
    final String q = _searchQuery.trim().toLowerCase();

    return StreamBuilder<List<TeacherDailyAttendanceRecord>>(
      stream: _recordsStream,
      builder: (
        BuildContext context,
        AsyncSnapshot<List<TeacherDailyAttendanceRecord>> snap,
      ) {
        final List<TeacherDailyAttendanceRecord> all =
            snap.data ?? const <TeacherDailyAttendanceRecord>[];
        final List<TeacherDailyAttendanceRecord> dateRecords = all
            .where((r) => r.tanggalKey == _selectedDateKey)
            .where((r) =>
                q.isEmpty ||
                r.teacherName.toLowerCase().contains(q) ||
                r.nip.toLowerCase().contains(q) ||
                r.status.toLowerCase().contains(q) ||
                r.note.toLowerCase().contains(q))
            .toList();
        final List<TeacherMonthlySummary> summaries =
            TeacherDailyAttendanceService.summarizeByTeacher(all)
                .where((s) =>
                    q.isEmpty ||
                    s.teacherName.toLowerCase().contains(q) ||
                    s.nip.toLowerCase().contains(q))
                .toList();

        final int presentToday = dateRecords
            .where((r) =>
                r.status == TeacherDutyStatus.present ||
                r.status == TeacherDutyStatus.late)
            .length;
        final int dinasToday = dateRecords
            .where((r) => r.status == TeacherDutyStatus.officialDuty)
            .length;
        final int leaveToday = dateRecords
            .where((r) => r.status == TeacherDutyStatus.leave)
            .length;

        return Scaffold(
          backgroundColor: _bg,
          appBar: VeloraAdaptivePageHeader(
            title: 'Kehadiran & Kedisiplinan Guru',
            subtitle: 'Pemantauan Check-In/Check-Out, Dinas Luar & Rekap Pendidik',
            desktopActions: [
              FilledButton.icon(
                onPressed: _isExporting ? null : () => _exportPdf(summaries),
                style: FilledButton.styleFrom(
                  backgroundColor: _navy,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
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
                label: const Text('Ekspor Rekap Guru PDF'),
              ),
            ],
            mobileActions: [
              IconButton(
                tooltip: 'Ekspor PDF',
                onPressed: _isExporting ? null : () => _exportPdf(summaries),
                icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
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
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      SizedBox(
                        width: isDesktop ? 260 : double.infinity,
                        child: DesktopKpiCard(
                          label: isViewingToday
                              ? 'Guru Hadir Hari Ini'
                              : 'Guru Hadir ($_selectedDateKey)',
                          value: '$presentToday',
                          icon: Icons.how_to_reg_rounded,
                          iconTone: Velora3DIconTone.success,
                          subtitle: _selectedDateKey,
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 260 : double.infinity,
                        child: DesktopKpiCard(
                          label: isViewingToday
                              ? 'Dinas Luar Hari Ini'
                              : 'Dinas Luar',
                          value: '$dinasToday',
                          icon: Icons.work_outline_rounded,
                          iconTone: Velora3DIconTone.info,
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 260 : double.infinity,
                        child: DesktopKpiCard(
                          label: isViewingToday
                              ? 'Izin / Sakit Hari Ini'
                              : 'Izin / Sakit',
                          value: '$leaveToday',
                          icon: Icons.medical_information_outlined,
                          iconTone: leaveToday > 0
                              ? Velora3DIconTone.warning
                              : Velora3DIconTone.neutral,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (isDesktop)
                    DesktopFilterToolbar(
                      options: [
                        DesktopFilterOption(
                          value: 'hari_ini',
                          label: isViewingToday
                              ? 'Log Hari Ini'
                              : 'Log $_selectedDateKey',
                          count: dateRecords.length,
                        ),
                        DesktopFilterOption(
                          value: 'ringkasan',
                          label: 'Rekap Per Guru',
                          count: summaries.length,
                        ),
                      ],
                      selectedValue: _viewTab,
                      onSelected: (v) => setState(() => _viewTab = v),
                      searchController: _searchCtrl,
                      searchHint: 'Cari nama guru atau NIP...',
                      onSearchChanged: (v) => setState(() => _searchQuery = v),
                      onClearSearch: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                      trailingAction: _viewTab == 'hari_ini'
                          ? OutlinedButton.icon(
                              onPressed: _pickDate,
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 15,
                              ),
                              label: Text(_selectedDateKey),
                            )
                          : null,
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: Text(
                                '${isViewingToday ? 'Log Hari Ini' : 'Log $_selectedDateKey'} (${dateRecords.length})',
                              ),
                              selected: _viewTab == 'hari_ini',
                              onSelected: (_) =>
                                  setState(() => _viewTab = 'hari_ini'),
                            ),
                            ChoiceChip(
                              label: Text(
                                'Rekap Per Guru (${summaries.length})',
                              ),
                              selected: _viewTab == 'ringkasan',
                              onSelected: (_) =>
                                  setState(() => _viewTab = 'ringkasan'),
                            ),
                            if (_viewTab == 'hari_ini')
                              ActionChip(
                                avatar: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 15,
                                ),
                                label: Text(_selectedDateKey),
                                onPressed: _pickDate,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: 'Cari nama guru atau NIP...',
                            prefixIcon: const Icon(Icons.search_rounded, size: 19),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: Colors.white,
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11),
                              borderSide:
                                  const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(11),
                              borderSide:
                                  const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  if (_viewTab == 'hari_ini')
                    isDesktop
                        ? DesktopDataTableCard(
                            emptyTitle:
                                'Belum ada Guru yang melakukan Check-In pada $_selectedDateKey',
                            emptySubtitle:
                                'Guru dapat mencatat Check-In/Check-Out atau Dinas Luar dari Beranda Guru.',
                            emptyIcon: Icons.badge_outlined,
                            columns: const [
                              DesktopTableColumn(
                                label: 'Pendidik & NIP',
                                flex: 3,
                              ),
                              DesktopTableColumn(
                                label: 'Masuk / Pulang',
                                flex: 2,
                              ),
                              DesktopTableColumn(label: 'Status', flex: 2),
                              DesktopTableColumn(label: 'Keterangan', flex: 3),
                            ],
                            rows: dateRecords.map((r) {
                              return DesktopTableRowData(
                                cells: [
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        r.teacherName,
                                        style: AppTypography.cardTitle(
                                          fontSize: 13.5,
                                          color: AppTypography.inkHeading,
                                        ),
                                      ),
                                      Text(
                                        'NIP: ${r.nip}',
                                        style: AppTypography.supporting(
                                          fontSize: 12,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    '${r.checkInWita} / ${r.hasCheckedOut ? r.checkOutWita : '-'}',
                                    style: AppTypography.dataValue(
                                      fontSize: 13,
                                      color: _navy,
                                    ),
                                  ),
                                  DesktopStatusDot.attendance(
                                    r.lateMinutes > 0
                                        ? 'Terlambat (+${r.lateMinutes}m)'
                                        : r.status,
                                  ),
                                  Text(
                                    r.note.isEmpty ? '-' : r.note,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.supporting(
                                      fontSize: 12,
                                      color: AppTypography.inkMuted,
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          )
                        : _buildMobileDailyCards(dateRecords)
                  else if (isDesktop)
                    DesktopDataTableCard(
                      emptyTitle: 'Belum ada data rekap kehadiran guru',
                      columns: const [
                        DesktopTableColumn(label: 'Nama Pendidik', flex: 3),
                        DesktopTableColumn(label: 'Hadir', fixedWidth: 72),
                        DesktopTableColumn(label: 'Terlambat', fixedWidth: 88),
                        DesktopTableColumn(label: 'Dinas Luar', fixedWidth: 88),
                        DesktopTableColumn(label: 'Izin/Sakit', fixedWidth: 88),
                        DesktopTableColumn(label: 'Skor', fixedWidth: 84),
                      ],
                      rows: summaries.map((s) {
                        return DesktopTableRowData(
                          cells: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  s.teacherName,
                                  style: AppTypography.cardTitle(
                                    fontSize: 13.5,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                Text(
                                  'NIP: ${s.nip}',
                                  style: AppTypography.supporting(
                                    fontSize: 12,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                            Text('${s.hadirCount}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.lateCount}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.dinasLuarCount}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.izinCount}',
                                style: AppTypography.dataValue(fontSize: 13)),
                            Text(
                              '${s.attendanceScorePct.toStringAsFixed(1)}%',
                              style: AppTypography.dataValue(
                                fontSize: 13,
                                color: const Color(0xFF059669),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    )
                  else
                    _buildMobileSummaryCards(summaries),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMobileDailyCards(List<TeacherDailyAttendanceRecord> records) {
    if (records.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          children: [
            const Icon(Icons.badge_outlined, size: 32, color: Color(0xFF94A3B8)),
            const SizedBox(height: 8),
            Text(
              'Belum ada Guru yang melakukan Check-In pada $_selectedDateKey',
              textAlign: TextAlign.center,
              style: AppTypography.cardTitle(
                fontSize: 14,
                color: AppTypography.inkHeading,
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      children: records.map((r) {
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.teacherName,
                          style: AppTypography.cardTitle(
                            fontSize: 14,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        Text(
                          'NIP: ${r.nip}',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  DesktopStatusDot.attendance(
                    r.lateMinutes > 0
                        ? 'Terlambat (+${r.lateMinutes}m)'
                        : r.status,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Masuk / Pulang: ${r.checkInWita} / ${r.hasCheckedOut ? r.checkOutWita : '-'}',
                style: AppTypography.dataValue(fontSize: 12.5, color: _navy),
              ),
              if (r.note.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  r.note,
                  style: AppTypography.supporting(
                    fontSize: 12,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMobileSummaryCards(List<TeacherMonthlySummary> summaries) {
    if (summaries.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          'Belum ada data rekap kehadiran guru',
          textAlign: TextAlign.center,
          style: AppTypography.cardTitle(
            fontSize: 14,
            color: AppTypography.inkHeading,
          ),
        ),
      );
    }
    return Column(
      children: summaries.map((s) {
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.teacherName,
                          style: AppTypography.cardTitle(
                            fontSize: 14,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                        Text(
                          'NIP: ${s.nip}',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${s.attendanceScorePct.toStringAsFixed(1)}%',
                    style: AppTypography.dataValue(
                      fontSize: 15,
                      color: const Color(0xFF059669),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text('Hadir: ${s.hadirCount}',
                      style: AppTypography.supporting(fontSize: 12)),
                  Text('Terlambat: ${s.lateCount}',
                      style: AppTypography.supporting(fontSize: 12)),
                  Text('Dinas Luar: ${s.dinasLuarCount}',
                      style: AppTypography.supporting(fontSize: 12)),
                  Text('Izin/Sakit: ${s.izinCount}',
                      style: AppTypography.supporting(fontSize: 12)),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

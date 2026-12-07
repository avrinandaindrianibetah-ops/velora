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
  bool _isExporting = false;
  String _actorName = 'Administrator';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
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

    return StreamBuilder<List<TeacherDailyAttendanceRecord>>(
      stream: TeacherDailyAttendanceService.streamAllRecords(),
      builder: (
        BuildContext context,
        AsyncSnapshot<List<TeacherDailyAttendanceRecord>> snap,
      ) {
        final List<TeacherDailyAttendanceRecord> all =
            snap.data ?? const <TeacherDailyAttendanceRecord>[];
        final List<TeacherDailyAttendanceRecord> todayRecords =
            all.where((r) => r.tanggalKey == todayKey).toList();
        final List<TeacherMonthlySummary> summaries =
            TeacherDailyAttendanceService.summarizeByTeacher(all);

        final int presentToday = todayRecords
            .where((r) => r.status == TeacherDutyStatus.present || r.status == TeacherDutyStatus.late)
            .length;
        final int dinasToday = todayRecords
            .where((r) => r.status == TeacherDutyStatus.officialDuty)
            .length;
        final int leaveToday = todayRecords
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
                          label: 'Guru Hadir Hari Ini',
                          value: '$presentToday',
                          icon: Icons.how_to_reg_rounded,
                          iconTone: Velora3DIconTone.success,
                          subtitle: todayKey,
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 260 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Dinas Luar Hari Ini',
                          value: '$dinasToday',
                          icon: Icons.work_outline_rounded,
                          iconTone: Velora3DIconTone.info,
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 260 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Izin / Sakit Hari Ini',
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
                  DesktopFilterToolbar(
                    options: [
                      DesktopFilterOption(
                        value: 'hari_ini',
                        label: 'Log Hari Ini',
                        count: todayRecords.length,
                      ),
                      DesktopFilterOption(
                        value: 'ringkasan',
                        label: 'Rekap Per Guru',
                        count: summaries.length,
                      ),
                    ],
                    selectedValue: _viewTab,
                    onSelected: (v) => setState(() => _viewTab = v),
                  ),
                  const SizedBox(height: 14),
                  if (_viewTab == 'hari_ini')
                    DesktopDataTableCard(
                      emptyTitle: 'Belum ada Guru yang melakukan Check-In hari ini',
                      emptySubtitle:
                          'Guru dapat mencatat Check-In/Check-Out atau Dinas Luar dari Beranda Guru.',
                      emptyIcon: Icons.badge_outlined,
                      columns: const [
                        DesktopTableColumn(label: 'Pendidik & NIP', flex: 3),
                        DesktopTableColumn(label: 'Masuk / Pulang', flex: 2),
                        DesktopTableColumn(label: 'Status', flex: 2),
                        DesktopTableColumn(label: 'Keterangan', flex: 3),
                      ],
                      rows: todayRecords.map((r) {
                        return DesktopTableRowData(
                          cells: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                  else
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
                            Text('${s.hadirCount}', style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.lateCount}', style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.dinasLuarCount}', style: AppTypography.dataValue(fontSize: 13)),
                            Text('${s.izinCount}', style: AppTypography.dataValue(fontSize: 13)),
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
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

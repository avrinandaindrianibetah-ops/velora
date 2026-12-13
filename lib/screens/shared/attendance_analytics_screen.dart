import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../services/attendance_analytics_service.dart';
import '../../services/ews_counseling_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import 'ews_follow_up_screen.dart';

/// Layar **Analitik Kehadiran & Early Warning System (EWS)** untuk Admin dan Guru/Wali Kelas.
/// Menampilkan:
/// - KPI kehadiran keseluruhan, keterlambatan, dan jumlah siswa berisiko
/// - Grafik batang tren kehadiran harian (7 / 14 / 30 hari WITA)
/// - Perbandingan persentase kehadiran per kelas
/// - Daftar Early Warning System (Kritis / Perhatian) beserta pencatatan tindak lanjut pembinaan
/// - Ekspor laporan resmi PDF Berkop Sekolah / Excel (`.xlsx`) / CSV
class AttendanceAnalyticsScreen extends StatefulWidget {
  final String actorRole; // 'admin' | 'guru'
  final String actorName;
  final Set<String>? allowedClasses;

  const AttendanceAnalyticsScreen({
    super.key,
    required this.actorRole,
    required this.actorName,
    this.allowedClasses,
  });

  @override
  State<AttendanceAnalyticsScreen> createState() =>
      _AttendanceAnalyticsScreenState();
}

class _AttendanceAnalyticsScreenState extends State<AttendanceAnalyticsScreen> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _amberWarn = Color(0xFFD97706);
  static const Color _dangerRed = Color(0xFFDC2626);

  int _trendDays = 7;
  String _selectedClass = 'Semua Kelas';
  bool _isExporting = false;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _attendanceStream;
  late final Stream<Map<String, EwsCaseRecord>> _ewsCasesStream;

  @override
  void initState() {
    super.initState();
    _studentsStream = FirebaseFirestore.instance
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .snapshots();
    _attendanceStream = FirebaseFirestore.instance
        .collection('attendance_records')
        .snapshots();
    _ewsCasesStream = EwsCounselingService.streamAllCasesMap();
  }

  List<String> get _classOptions {
    final List<String> base = widget.allowedClasses != null
        ? widget.allowedClasses!
            .map((String c) => ClassService.normalizeToStandardClassName(c) ?? c)
            .toSet()
            .toList()
        : List<String>.from(ClassService.standardClassNames);
    base.sort();
    return <String>['Semua Kelas', ...base];
  }

  Future<void> _exportAnalyticsReport(
    AttendanceAnalyticsSnapshot snapshot,
  ) async {
    if (_isExporting) return;
    final ReportExportFormat? format =
        await ReportExportService.showExportFormatSheet(
      context,
      title: 'Ekspor Laporan Analitik & EWS',
    );
    if (format == null || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final String stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final String scopeLabel = _selectedClass == 'Semua Kelas'
          ? (widget.allowedClasses != null && widget.allowedClasses!.isNotEmpty
              ? widget.allowedClasses!.join(', ')
              : 'Seluruh Kelas SMA Negeri 2 Tondano')
          : _selectedClass;

      final List<StudentRecapReportRow> recapRows = snapshot.allStudentRecaps
          .map(
            (EwsStudentAlert s) => StudentRecapReportRow(
              studentName: s.studentName,
              nisn: s.nisn,
              kelas: s.kelas,
              total: s.total,
              hadir: s.hadir,
              terlambat: s.terlambat,
              izin: s.izin,
              sakit: s.sakit,
              alpa: s.alpa,
              attendancePercent: s.attendancePercent,
              ewsStatus: s.severityLabel,
            ),
          )
          .toList();

      if (format == ReportExportFormat.pdf) {
        final String fileName = 'Analitik_EWS_$stamp.pdf';
        final Uint8List pdfBytes =
            await ReportExportService.generateOfficialAttendancePdfBytes(
          reportTitle: 'Laporan Analitik Kehadiran & Early Warning System',
          scopeLabel: scopeLabel,
          periodLabel: 'Analisis $_trendDays Hari & Akumulasi Semester',
          teacherOrActorName: widget.actorName,
          signerRoleLabel: widget.actorRole == 'admin'
              ? 'Administrator / Wakil Kepala Sekolah'
              : 'Wali Kelas / Guru Pengampu',
          recapRows: recapRows,
        );
        if (!mounted) return;
        await ReportExportService.shareBinaryReport(
          context: context,
          fileName: fileName,
          bytes: pdfBytes,
          mimeType: 'application/pdf',
          subject: 'Laporan Analitik & EWS SMA Negeri 2 Tondano',
          text: 'Laporan PDF Resmi Analitik Kehadiran & EWS ($fileName)',
        );
      } else if (format == ReportExportFormat.excel) {
        final String fileName = 'Analitik_EWS_$stamp.xlsx';
        final Uint8List xlsxBytes =
            ReportExportService.generateAttendanceExcelBytes(
          reportTitle: 'Analitik Kehadiran & Early Warning System',
          scopeLabel: scopeLabel,
          periodLabel: '$_trendDays Hari Terakhir',
          teacherOrActorName: widget.actorName,
          recapRows: recapRows,
        );
        if (!mounted) return;
        await ReportExportService.shareBinaryReport(
          context: context,
          fileName: fileName,
          bytes: xlsxBytes,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          subject: 'Rekap Excel Analitik & EWS',
          text: 'Export Excel Analitik Kehadiran & EWS ($fileName)',
        );
      } else {
        final String fileName = 'Analitik_EWS_$stamp.csv';
        final List<List<dynamic>> rows = <List<dynamic>>[
          <dynamic>[
            'Nama Siswa',
            'NISN',
            'Kelas',
            'Total',
            'Hadir',
            'Terlambat',
            'Izin',
            'Sakit',
            'Alpa',
            'Persentase (%)',
            'Status EWS',
          ],
          ...recapRows.map(
            (StudentRecapReportRow r) => <dynamic>[
              r.studentName,
              r.nisn,
              r.kelas,
              r.total,
              r.hadir,
              r.terlambat,
              r.izin,
              r.sakit,
              r.alpa,
              r.attendancePercent.toStringAsFixed(1),
              r.ewsStatus,
            ],
          ),
        ];
        final XFile csvFile = await buildCsvExportXFile(
          fileName: fileName,
          csvContent: Csv(addBom: true).encode(rows),
        );
        await SharePlus.instance.share(
          ShareParams(
            files: <XFile>[csvFile],
            text: 'Export CSV Analitik & EWS ($fileName)',
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: _dangerRed,
          content: Text('Gagal mengekspor laporan: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _studentsStream,
      builder: (context, studentSnap) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _attendanceStream,
          builder: (context, attSnap) {
            return StreamBuilder<Map<String, EwsCaseRecord>>(
              stream: _ewsCasesStream,
              builder: (context, ewsCasesSnap) {
                final bool isLoading =
                    (studentSnap.connectionState == ConnectionState.waiting &&
                            !studentSnap.hasData) ||
                        (attSnap.connectionState == ConnectionState.waiting &&
                            !attSnap.hasData);

                final AttendanceAnalyticsSnapshot analytics =
                    AttendanceAnalyticsService.compute(
                  studentDocs: (studentSnap.data?.docs ??
                          const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                      .map((d) => (id: d.id, data: d.data()))
                      .toList(),
                  attendanceDocs: (attSnap.data?.docs ??
                          const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                      .map((d) => (id: d.id, data: d.data()))
                      .toList(),
                  trendDays: _trendDays,
                  filterClass: _selectedClass,
                  allowedClasses: widget.allowedClasses,
                );

                // Peta tindak lanjut terbaru dari koleksi terpadu `ews_cases`
                final Map<String, String> latestFollowUpByUid =
                    <String, String>{};
                final Map<String, EwsCaseRecord> casesMap =
                    ewsCasesSnap.data ?? const <String, EwsCaseRecord>{};
                for (final MapEntry<String, EwsCaseRecord> entry
                    in casesMap.entries) {
                  final EwsCaseRecord c = entry.value;
                  latestFollowUpByUid[entry.key] = c.logs.isNotEmpty
                      ? '${c.status} • ${c.logs.first.actionType}'
                      : c.status;
                }

                return Scaffold(
                  backgroundColor: _bgSoft,
                  appBar: VeloraAdaptivePageHeader(
                    title: 'Analitik & Pembinaan Dini (EWS)',
                    subtitle: 'Tren kehadiran kelas & deteksi siswa perlu perhatian',
                    desktopActions: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _navyDark,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: _isExporting
                            ? null
                            : () => _exportAnalyticsReport(analytics),
                        icon: _isExporting
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Ekspor Laporan'),
                      ),
                    ],
                    mobileActions: [
                      IconButton(
                        tooltip: 'Ekspor PDF / Excel / CSV',
                        icon: _isExporting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.download_rounded,
                                color: Colors.white,
                              ),
                        onPressed: _isExporting
                            ? null
                            : () => _exportAnalyticsReport(analytics),
                      ),
                    ],
                  ),
                  body: isLoading
                      ? const Center(
                          child: CircularProgressIndicator(color: _navyDark),
                        )
                      : ResponsivePageContainer(
                          type: ResponsivePageWidth.wide,
                          child: ListView(
                            padding: EdgeInsets.symmetric(
                              horizontal:
                                  ResponsiveLayout.horizontalPadding(context),
                              vertical: 16,
                            ),
                            children: [
                              _buildFilterControls(),
                              const SizedBox(height: 14),
                              _buildOverviewKpiGrid(analytics),
                              const SizedBox(height: 16),
                              if (ResponsiveLayout.isDesktop(context))
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 7,
                                      child:
                                          _buildDailyTrendChartCard(analytics),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      flex: 5,
                                      child:
                                          _buildClassComparisonCard(analytics),
                                    ),
                                  ],
                                )
                              else ...[
                                _buildDailyTrendChartCard(analytics),
                                const SizedBox(height: 16),
                                _buildClassComparisonCard(analytics),
                              ],
                              const SizedBox(height: 18),
                              _buildEwsSection(analytics, latestFollowUpByUid),
                              const SizedBox(height: 24),
                            ],
                          ),
                        ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildFilterControls() {
    const List<int> dayOptions = <int>[7, 14, 30];
    return Container(
      padding: const EdgeInsets.all(14),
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
              const Icon(Icons.filter_list_rounded, size: 17, color: _brightBlue),
              const SizedBox(width: 6),
              Text(
                'Filter Periode & Kelas',
                style: AppTypography.cardTitle(fontSize: 13.5, color: _navyDark),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: dayOptions.map((int days) {
                  final bool selected = _trendDays == days;
                  return ChoiceChip(
                    label: Text(
                      'Tren $days Hari',
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        color: selected ? Colors.white : _navyDark,
                      ),
                    ),
                    selected: selected,
                    selectedColor: _navyDark,
                    backgroundColor: const Color(0xFFF1F5F9),
                    onSelected: (_) => setState(() => _trendDays = days),
                  );
                }).toList(),
              ),
              DropdownButtonHideUnderline(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _bgSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: DropdownButton<String>(
                    value: _classOptions.contains(_selectedClass)
                        ? _selectedClass
                        : 'Semua Kelas',
                    isDense: true,
                    style: AppTypography.subtitle(
                      fontSize: 12.5,
                      color: _navyDark,
                    ),
                    items: _classOptions
                        .map(
                          (String c) => DropdownMenuItem<String>(
                            value: c,
                            child: Text(c),
                          ),
                        )
                        .toList(),
                    onChanged: (String? val) {
                      if (val != null) {
                        setState(() => _selectedClass = val);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewKpiGrid(AttendanceAnalyticsSnapshot analytics) {
    final int criticalCount = analytics.ewsAlerts
        .where((EwsStudentAlert e) => e.severity == EwsSeverity.critical)
        .length;
    if (ResponsiveLayout.isDesktop(context)) {
      return Row(
        children: [
          Expanded(
            child: DesktopKpiCard(
              label: 'Persentase Kehadiran',
              value: '${analytics.overallAttendancePercent.toStringAsFixed(0)}%',
              subtitle: '${analytics.totalHadir}/${analytics.totalRecords} sesi tercatat',
              icon: Icons.verified_outlined,
              iconColor: _greenSuccess,
              valueColor: const Color(0xFF065F46),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: DesktopKpiCard(
              label: 'Keterlambatan',
              value: '${analytics.totalTerlambat}',
              subtitle: 'Melewati batas toleransi',
              icon: Icons.schedule_outlined,
              iconColor: _amberWarn,
              valueColor: const Color(0xFF92400E),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: DesktopKpiCard(
              label: 'Siswa EWS (<75%)',
              value: '${analytics.ewsAlerts.length}',
              subtitle: '$criticalCount berstatus kritis',
              icon: Icons.warning_amber_rounded,
              iconColor:
                  analytics.ewsAlerts.isNotEmpty ? _dangerRed : _brightBlue,
              valueColor:
                  analytics.ewsAlerts.isNotEmpty ? _dangerRed : _navyDark,
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: _buildKpiCard(
            label: 'Kehadiran',
            value: '${analytics.overallAttendancePercent.toStringAsFixed(0)}%',
            sub: '${analytics.totalHadir}/${analytics.totalRecords} sesi',
            color: _greenSuccess,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKpiCard(
            label: 'Terlambat',
            value: '${analytics.totalTerlambat}',
            sub: 'Lewat toleransi',
            color: _amberWarn,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _buildKpiCard(
            label: 'Siswa EWS',
            value: '${analytics.ewsAlerts.length}',
            sub: '$criticalCount kritis',
            color: analytics.ewsAlerts.isNotEmpty ? _dangerRed : _brightBlue,
          ),
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required String label,
    required String value,
    required String sub,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.supporting(
              fontSize: 11.5,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.heroMetric(fontSize: 22, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.supporting(
              fontSize: 11,
              color: AppTypography.inkMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyTrendChartCard(AttendanceAnalyticsSnapshot analytics) {
    final List<DailyTrendPoint> points = analytics.dailyTrend;
    return Container(
      padding: const EdgeInsets.all(16),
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
              const Icon(Icons.bar_chart_rounded, size: 19, color: _brightBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tren Persentase Kehadiran ($_trendDays Hari Terakhir)',
                  style: AppTypography.cardTitle(color: _navyDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Hijau ≥ 85% • Biru ≥ 75% • Oranye/Merah di bawah batas 75%',
            style: AppTypography.supporting(
              fontSize: 11.5,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 158,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: points.map((DailyTrendPoint pt) {
                  final double pct = pt.attendancePercent;
                  final double barHeight =
                      pt.total == 0 ? 6.0 : (pct / 100.0 * 102.0).clamp(10.0, 102.0);
                  final Color barColor = pt.total == 0
                      ? const Color(0xFFE2E8F0)
                      : (pct >= 85.0
                          ? _greenSuccess
                          : pct >= 75.0
                              ? _brightBlue
                              : pct >= 65.0
                                  ? _amberWarn
                                  : _dangerRed);
                  return Container(
                    width: points.length <= 7 ? 42 : 34,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          pt.total > 0 ? '${pct.round()}%' : '-',
                          style: AppTypography.supporting(
                            fontSize: 10,
                            color: pt.total > 0
                                ? _navyDark
                                : AppTypography.inkHint,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          width: 22,
                          height: barHeight,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          pt.shortLabel,
                          style: AppTypography.supporting(
                            fontSize: 10,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClassComparisonCard(AttendanceAnalyticsSnapshot analytics) {
    return Container(
      padding: const EdgeInsets.all(16),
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
              const Icon(Icons.leaderboard_rounded, size: 19, color: _brightBlue),
              const SizedBox(width: 8),
              Text(
                'Perbandingan Kehadiran Per Kelas',
                style: AppTypography.cardTitle(color: _navyDark),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (analytics.classStats.isEmpty)
            Text(
              'Belum ada data kelas pada filter saat ini.',
              style: AppTypography.body(color: AppTypography.inkMuted),
            )
          else
            ...analytics.classStats.map((ClassAttendanceStat stat) {
              final double pct = stat.attendancePercent;
              final Color barColor = stat.total == 0
                  ? const Color(0xFFCBD5E1)
                  : (pct >= 85.0
                      ? _greenSuccess
                      : pct >= 75.0
                          ? _brightBlue
                          : _dangerRed);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            stat.className,
                            style: AppTypography.dataValue(
                              fontSize: 13.5,
                              color: _navyDark,
                            ),
                          ),
                        ),
                        if (stat.atRiskCount > 0) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${stat.atRiskCount} EWS',
                              style: AppTypography.subtitle(
                                fontSize: 10.5,
                                color: _dangerRed,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          stat.total > 0 ? '${pct.toStringAsFixed(0)}%' : '0%',
                          style: AppTypography.dataValue(
                            fontSize: 13,
                            color: barColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (pct / 100.0).clamp(0.0, 1.0),
                        minHeight: 7,
                        backgroundColor: const Color(0xFFF1F5F9),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildEwsSection(
    AttendanceAnalyticsSnapshot analytics,
    Map<String, String> latestFollowUpByUid,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.warning_amber_rounded, size: 20, color: _dangerRed),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Early Warning System — Siswa Perlu Pembinaan',
                style: AppTypography.sectionTitle(color: _navyDark),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Otomatis menandai siswa dengan kehadiran < 75%, Alpa ≥ 2x, atau Terlambat ≥ 3x.',
          style: AppTypography.supporting(color: AppTypography.inkMuted),
        ),
        const SizedBox(height: 10),
        if (analytics.ewsAlerts.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  size: 40,
                  color: _greenSuccess,
                ),
                const SizedBox(height: 8),
                Text(
                  'Seluruh Siswa dalam Kondisi Aman',
                  style: AppTypography.cardTitle(color: _navyDark),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tidak ada siswa yang melewati ambang risiko kehadiran pada filter ini.',
                  textAlign: TextAlign.center,
                  style: AppTypography.body(
                    fontSize: 13,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          )
        else
          ResponsiveCardGrid(
            mobileColumns: 1,
            tabletColumns: 2,
            desktopColumns: 2,
            spacing: 14,
            runSpacing: 10,
            children: analytics.ewsAlerts.map((EwsStudentAlert s) {
              final bool isCritical = s.severity == EwsSeverity.critical;
              final Color accent = isCritical ? _dangerRed : _amberWarn;
              final Color bgAccent = isCritical
                  ? const Color(0xFFFEF2F2)
                  : const Color(0xFFFFFBEB);
              final String? followUp = latestFollowUpByUid[s.studentUid];

              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isCritical
                        ? const Color(0xFFFECACA)
                        : const Color(0xFFFDE68A),
                  ),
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
                                s.studentName,
                                style: AppTypography.cardTitle(
                                  fontSize: 14.5,
                                  color: _navyDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${s.kelas} • NISN ${s.nisn.isNotEmpty ? s.nisn : '-'}',
                                style: AppTypography.supporting(
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: bgAccent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            s.severityLabel,
                            style: AppTypography.subtitle(
                              fontSize: 11.5,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.reasonSummary,
                      style: AppTypography.dataValue(
                        fontSize: 12.5,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Hadir ${s.hadir} • Terlambat ${s.terlambat} • Izin ${s.izin} • Sakit ${s.sakit} • Alpa ${s.alpa}',
                      style: AppTypography.supporting(
                        fontSize: 11.5,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                    if (followUp != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Tindak lanjut terakhir: $followUp',
                          style: AppTypography.supporting(
                            fontSize: 11.5,
                            color: _brightBlue,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _navyDark,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => EwsFollowUpScreen(student: s),
                            ),
                          );
                        },
                        icon: const Icon(
                          Icons.assignment_ind_outlined,
                          size: 16,
                        ),
                        label: Text(
                          'Pembinaan & Surat PDF',
                          style: AppTypography.subtitle(
                            fontSize: 12,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}

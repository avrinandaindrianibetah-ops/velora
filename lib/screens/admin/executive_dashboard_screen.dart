import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/fcm_service.dart';
import '../../services/gate_attendance_service.dart';
import '../../services/notification_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../shared/settings_menu_screen.dart';

/// Dashboard Eksekutif Kepala Sekolah / Wakasek (Read-Only Macro View).
/// Dapat dibuka baik langsung sebagai portal role `kepsek`/`wakasek`
/// maupun dari Beranda Administrator (`PEMANTAUAN HARIAN`).
class ExecutiveDashboardScreen extends StatefulWidget {
  final bool standaloneMode;

  const ExecutiveDashboardScreen({
    super.key,
    this.standaloneMode = false,
  });

  @override
  State<ExecutiveDashboardScreen> createState() =>
      _ExecutiveDashboardScreenState();
}

class _ExecutiveDashboardScreenState extends State<ExecutiveDashboardScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  bool _isLoading = true;
  bool _isExporting = false;

  int _totalStudents = 0;
  int _totalTeachers = 0;
  int _activeSessionsToday = 0;
  int _gateCheckInToday = 0;
  int _ewsCount = 0;
  double _schoolAttendancePct = 0.0;
  List<({String kelas, int siswa, double pct, int alpa})> _classStats =
      <({String kelas, int siswa, double pct, int alpa})>[];
  List<({String mapel, String kelas, String guru, String jam})> _liveSessions =
      <({String mapel, String kelas, String guru, String jam})>[];

  @override
  void initState() {
    super.initState();
    _loadExecutiveMetrics();
  }

  Future<void> _loadExecutiveMetrics() async {
    setState(() => _isLoading = true);
    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;
      final String todayKey = AcademicCalendarService.todayWitaDateKey();

      final List<QuerySnapshot<Map<String, dynamic>>> snaps = await Future.wait([
        db.collection('users').get(),
        db.collection('attendance_records').get(),
        db
            .collection('sessions')
            .where('isActive', isEqualTo: true)
            .where('tanggalKey', isEqualTo: todayKey)
            .get(),
        db
            .collection(GateAttendanceService.collectionName)
            .where('tanggal_key', isEqualTo: todayKey)
            .get(),
      ]);

      int students = 0;
      int teachers = 0;
      final Map<String, int> studentsPerClass = <String, int>{
        for (final String c in ClassService.standardClassNames) c: 0,
      };

      final Set<String> activeStudentUids = <String>{};
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snaps[0].docs) {
        final Map<String, dynamic> d = doc.data();
        if (!UserFieldHelper.isActiveAccount(d)) continue;
        final String role = (d['role'] ?? '').toString().trim().toLowerCase();
        if (role == 'siswa') {
          students++;
          activeStudentUids.add(doc.id);
          final String? std =
              ClassService.normalizeToStandardClassName((d['kelas'] ?? '').toString());
          if (std != null) {
            studentsPerClass[std] = (studentsPerClass[std] ?? 0) + 1;
          }
        } else if (role == 'guru') {
          teachers++;
        }
      }

      int totalHadir = 0;
      int totalAll = 0;
      final Map<String, ({int hadir, int total, int alpa})> classAgg =
          <String, ({int hadir, int total, int alpa})>{
        for (final String c in ClassService.standardClassNames)
          c: (hadir: 0, total: 0, alpa: 0),
      };
      final Map<String, ({int hadir, int total, int alpa})> studentAgg =
          <String, ({int hadir, int total, int alpa})>{};

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snaps[1].docs) {
        final Map<String, dynamic> d = doc.data();
        final String recRole = (d['role'] ?? '').toString().trim().toLowerCase();
        if (recRole == 'guru' || recRole == 'admin') continue;
        final String verifLower = (d['status_verifikasi'] ??
                d['statusVerifikasi'] ??
                d['status_pengajuan'] ??
                '')
            .toString()
            .trim()
            .toLowerCase();
        if (verifLower == 'ditolak' || verifLower == 'menunggu') continue;

        final String uid =
            (d['siswa_id'] ?? d['uid'] ?? d['userId'] ?? d['student_uid'] ?? '')
                .toString()
                .trim();
        if (activeStudentUids.isNotEmpty &&
            uid.isNotEmpty &&
            !activeStudentUids.contains(uid)) {
          continue;
        }

        final String status =
            (d['status'] ?? 'Hadir').toString().trim().toLowerCase();
        final bool isHadir = status == 'hadir' || status == 'terlambat';
        final bool isAlpa = status == 'alpa' || status == 'alpha';
        totalAll++;
        if (isHadir) totalHadir++;

        final String? stdKelas = ClassService.normalizeToStandardClassName(
          (d['kelas'] ?? '').toString(),
        );
        if (stdKelas != null) {
          final cur = classAgg[stdKelas]!;
          classAgg[stdKelas] = (
            hadir: cur.hadir + (isHadir ? 1 : 0),
            total: cur.total + 1,
            alpa: cur.alpa + (isAlpa ? 1 : 0),
          );
        }

        if (uid.isNotEmpty) {
          final cur = studentAgg[uid] ?? (hadir: 0, total: 0, alpa: 0);
          studentAgg[uid] = (
            hadir: cur.hadir + (isHadir ? 1 : 0),
            total: cur.total + 1,
            alpa: cur.alpa + (isAlpa ? 1 : 0),
          );
        }
      }

      int ewsCount = 0;
      for (final entry in studentAgg.values) {
        final double pct =
            entry.total > 0 ? (entry.hadir / entry.total) * 100.0 : 100.0;
        if (entry.alpa >= 2 || (entry.total >= 3 && pct < 75.0)) {
          ewsCount++;
        }
      }

      final List<({String kelas, int siswa, double pct, int alpa})> stats =
          ClassService.standardClassNames.map((kelas) {
        final cur = classAgg[kelas]!;
        final double pct = cur.total > 0 ? (cur.hadir / cur.total) * 100.0 : 0.0;
        return (
          kelas: kelas,
          siswa: studentsPerClass[kelas] ?? 0,
          pct: pct,
          alpa: cur.alpa,
        );
      }).toList()
            ..sort((a, b) => b.pct.compareTo(a.pct));

      final List<({String mapel, String kelas, String guru, String jam})>
          liveSessions = snaps[2].docs.map((doc) {
        final Map<String, dynamic> d = doc.data();
        final String startStr = (d['waktuMulai'] ?? d['waktu_mulai'] ?? '').toString().trim();
        final String endStr = (d['waktuTutup'] ?? d['waktu_tutup'] ?? '').toString().trim();
        final String jamFormatted = (startStr.isNotEmpty && endStr.isNotEmpty)
            ? '$startStr - $endStr WITA'
            : (d['jam'] ?? 'Sedang berlangsung').toString().trim();
        return (
          mapel: (d['mataPelajaran'] ?? d['mata_pelajaran'] ?? '-')
              .toString()
              .trim(),
          kelas: (d['kelas'] ?? '-').toString().trim(),
          guru: (d['guruNama'] ?? d['guru_nama'] ?? d['guruName'] ?? 'Guru')
              .toString()
              .trim(),
          jam: jamFormatted,
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _totalStudents = students;
        _totalTeachers = teachers;
        _schoolAttendancePct =
            totalAll > 0 ? (totalHadir / totalAll) * 100.0 : 0.0;
        _activeSessionsToday = liveSessions.length;
        _gateCheckInToday = snaps[3].docs.length;
        _ewsCount = ewsCount;
        _classStats = stats;
        _liveSessions = liveSessions;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat ringkasan eksekutif: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  Future<void> _exportExecutivePdf() async {
    setState(() => _isExporting = true);
    try {
      final Uint8List pdfBytes =
          await ReportExportService.generateExecutiveMonthlyPdfBytes(
        periodLabel:
            'Tahun Ajaran ${AcademicYearHelper.getCurrentAcademicYear()}',
        totalStudents: _totalStudents,
        totalTeachers: _totalTeachers,
        schoolAttendancePct: _schoolAttendancePct,
        gateCheckInToday: _gateCheckInToday,
        activeSessionsToday: _activeSessionsToday,
        ewsStudentCount: _ewsCount,
        classStats: _classStats,
      );
      if (!mounted) return;
      await ReportExportService.shareBinaryReport(
        context: context,
        fileName:
            'Laporan_Eksekutif_SMAN2_Tondano_${AcademicCalendarService.todayWitaDateKey()}.pdf',
        bytes: pdfBytes,
        mimeType: 'application/pdf',
        subject: 'Laporan Eksekutif Kedisiplinan SMA Negeri 2 Tondano',
        text: 'Terlampir Ringkasan Eksekutif Kehadiran SMA Negeri 2 Tondano.',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengekspor PDF Eksekutif: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _confirmLogoutStandalone() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Anda akan keluar dari Dashboard Pimpinan dan kembali ke halaman masuk VELORA.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final String? uid = FirebaseAuth.instance.currentUser?.uid;
      try {
        NotificationService.stopListening();
      } catch (_) {}
      try {
        await FcmService.clearOnLogout(uid: uid);
      } catch (_) {}
      NotificationService.scaffoldMessengerKey.currentState?.clearSnackBars();
      // Cukup signOut agar AuthGate tetap utuh dan otomatis mengembalikan ke LoginScreen
      await FirebaseAuth.instance.signOut();
    }
  }

  void _openStandaloneSettings() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsMenuScreen(role: 'kepsek'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    final Widget exportButton = FilledButton.icon(
      onPressed: _isExporting || _isLoading ? null : _exportExecutivePdf,
      style: FilledButton.styleFrom(
        backgroundColor: _navy,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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
      label: const Text('Unduh Laporan PDF'),
    );

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Ringkasan Pimpinan Sekolah',
        subtitle: 'Pemantauan Kehadiran Kepala Sekolah & Wakasek',
        showBackButton: !widget.standaloneMode,
        desktopActions: [
          IconButton(
            tooltip: 'Muat Ulang',
            onPressed: _isLoading ? null : _loadExecutiveMetrics,
            icon: const Icon(Icons.refresh_rounded, color: _navy),
          ),
          const SizedBox(width: 8),
          exportButton,
          if (widget.standaloneMode) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Pengaturan Akun',
              onPressed: _openStandaloneSettings,
              icon: const Icon(Icons.settings_outlined, color: _navy),
            ),
            const SizedBox(width: 4),
            OutlinedButton.icon(
              onPressed: _confirmLogoutStandalone,
              icon: const Icon(Icons.logout_rounded, size: 17),
              label: const Text('Keluar'),
            ),
          ],
        ],
        mobileActions: [
          IconButton(
            tooltip: 'Unduh Laporan PDF',
            onPressed: _isExporting || _isLoading ? null : _exportExecutivePdf,
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Muat Ulang',
            onPressed: _isLoading ? null : _loadExecutiveMetrics,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
          ),
          if (widget.standaloneMode) ...[
            IconButton(
              tooltip: 'Pengaturan Akun',
              onPressed: _openStandaloneSettings,
              icon: const Icon(Icons.settings_outlined, color: Colors.white),
            ),
            IconButton(
              tooltip: 'Keluar Akun',
              onPressed: _confirmLogoutStandalone,
              icon: const Icon(Icons.logout_rounded, color: Colors.white),
            ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadExecutiveMetrics,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(
                  horizontal: ResponsiveLayout.horizontalPadding(context),
                  vertical: 20,
                ),
                child: ResponsivePageContainer(
                  type: ResponsivePageWidth.wide,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Grid KPI Makro Sekolah
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: isDesktop ? 4 : 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        childAspectRatio: isDesktop ? 2.15 : 1.35,
                        children: [
                          DesktopKpiCard(
                            label: 'Indeks Kehadiran Sekolah',
                            value: '${_schoolAttendancePct.round()}%',
                            icon: Icons.verified_rounded,
                            iconTone: Velora3DIconTone.success,
                            subtitle:
                                'Akurat ${_schoolAttendancePct.toStringAsFixed(1)}%',
                          ),
                          DesktopKpiCard(
                            label: 'Check-In Gerbang Hari Ini',
                            value: '$_gateCheckInToday',
                            icon: Icons.sensor_door_rounded,
                            iconTone: Velora3DIconTone.info,
                            subtitle: 'Dari $_totalStudents total siswa',
                          ),
                          DesktopKpiCard(
                            label: 'Sesi KBM Berlangsung',
                            value: '$_activeSessionsToday',
                            icon: Icons.cast_for_education_rounded,
                            iconTone: Velora3DIconTone.primary,
                            subtitle: '$_totalTeachers pendidik terdaftar',
                          ),
                          DesktopKpiCard(
                            label: 'Siswa Perlu Pembinaan EWS',
                            value: '$_ewsCount',
                            icon: Icons.warning_amber_rounded,
                            iconTone: _ewsCount > 0
                                ? Velora3DIconTone.danger
                                : Velora3DIconTone.success,
                            subtitle: 'Kehadiran < 75% atau Alpa >= 2',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Layout 2 Kolom Desktop: Peringkat 7 Rombel + Live Sesi Guru
                      if (isDesktop)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: _buildClassRankingCard()),
                            const SizedBox(width: 20),
                            Expanded(flex: 2, child: _buildLiveSessionsCard()),
                          ],
                        )
                      else ...[
                        _buildClassRankingCard(),
                        const SizedBox(height: 16),
                        _buildLiveSessionsCard(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildClassRankingCard() {
    return Container(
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
              const Velora3DIconBadge(
                icon: Icons.leaderboard_rounded,
                tone: Velora3DIconTone.primary,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Peringkat Kedisiplinan 7 Rombel Resmi',
                      style: AppTypography.cardTitle(
                        fontSize: 15.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Perbandingan persentase kehadiran & akumulasi Alpa antar kelas',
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
          const SizedBox(height: 18),
          ..._classStats.map((item) {
            final Color barColor = item.pct >= 90
                ? const Color(0xFF10B981)
                : (item.pct >= 80
                    ? const Color(0xFF2563EB)
                    : const Color(0xFFD97706));
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item.kelas} (${item.siswa} siswa)',
                          style: AppTypography.cardTitle(
                            fontSize: 13.5,
                            color: AppTypography.inkHeading,
                          ),
                        ),
                      ),
                      Text(
                        '${item.pct.toStringAsFixed(1)}% • Alpa: ${item.alpa}',
                        style: AppTypography.heroMetric(
                          fontSize: 13,
                          color: barColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (item.pct / 100.0).clamp(0.0, 1.0),
                      minHeight: 8,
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

  Widget _buildLiveSessionsCard() {
    return Container(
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
              const Velora3DIconBadge(
                icon: Icons.sensors_rounded,
                tone: Velora3DIconTone.success,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sesi KBM Aktif Saat Ini',
                      style: AppTypography.cardTitle(
                        fontSize: 15.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Pemantauan real-time ruang kelas & kehadiran guru',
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
          if (_liveSessions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'Belum ada sesi KBM aktif yang dibuka guru pada menit ini.',
                  textAlign: TextAlign.center,
                  style: AppTypography.supporting(
                    color: AppTypography.inkMuted,
                  ),
                ),
              ),
            )
          else
            ..._liveSessions.map(
              (s) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.mapel} • ${s.kelas}',
                            style: AppTypography.cardTitle(
                              fontSize: 13.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${s.guru} • ${s.jam}',
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DesktopStatusDot.active(label: 'Live'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

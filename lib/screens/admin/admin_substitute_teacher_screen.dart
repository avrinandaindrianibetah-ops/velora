import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/substitute_teacher_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Penugasan Guru Pengganti / Piket Sementara (Admin SMA Negeri 2 Tondano).
class AdminSubstituteTeacherScreen extends StatefulWidget {
  const AdminSubstituteTeacherScreen({super.key});

  @override
  State<AdminSubstituteTeacherScreen> createState() =>
      _AdminSubstituteTeacherScreenState();
}

class _AdminSubstituteTeacherScreenState
    extends State<AdminSubstituteTeacherScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _reasonController = TextEditingController();
  DateTime _selectedDate = AcademicCalendarService.nowWita();
  String? _selectedScheduleId;
  String? _selectedSubTeacherUid;
  bool _isSaving = false;

  List<Map<String, dynamic>> _schedules = <Map<String, dynamic>>[];
  List<({String uid, String nama})> _teachers =
      <({String uid, String nama})>[];
  bool _isLoadingMaster = true;
  String _actorName = 'Administrator';

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
    _loadMasterData();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _loadMasterData() async {
    try {
      final List<QuerySnapshot<Map<String, dynamic>>> snaps = await Future.wait([
        FirebaseFirestore.instance.collection('schedules').get(),
        FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: 'guru')
            .get(),
      ]);

      final List<Map<String, dynamic>> schedules = snaps[0].docs.map((doc) {
        return <String, dynamic>{'id': doc.id, ...doc.data()};
      }).toList()
        ..sort((a, b) {
          final String c1 = '${a['hari'] ?? ''} ${a['kelas'] ?? ''} ${a['jam'] ?? ''}';
          final String c2 = '${b['hari'] ?? ''} ${b['kelas'] ?? ''} ${b['jam'] ?? ''}';
          return c1.compareTo(c2);
        });

      final List<({String uid, String nama})> teachers = snaps[1].docs
          .where((doc) => UserFieldHelper.isActiveAccount(doc.data()))
          .map((doc) {
        final Map<String, dynamic> d = doc.data();
        return (
          uid: doc.id,
          nama: UserFieldHelper.extractDisplayName(d, fallback: 'Guru'),
        );
      }).toList()
        ..sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _schedules = schedules;
        _teachers = teachers;
        _isLoadingMaster = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMaster = false);
    }
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2025, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _createAssignment() async {
    if (_selectedScheduleId == null || _selectedSubTeacherUid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih jadwal pelajaran dan Guru Pengganti terlebih dahulu.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }

    final Map<String, dynamic> sch = _schedules.firstWhere(
      (s) => s['id'] == _selectedScheduleId,
    );
    final ({String uid, String nama}) sub = _teachers.firstWhere(
      (t) => t.uid == _selectedSubTeacherUid,
    );

    final String origUid =
        (sch['guru_uid'] ?? sch['guruId'] ?? '').toString().trim();
    final String origName =
        (sch['guru_nama'] ?? sch['guruName'] ?? sch['guru'] ?? 'Guru Utama')
            .toString()
            .trim();
    if (origUid.isNotEmpty && origUid == sub.uid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Guru Pengganti harus berbeda dari guru utama jadwal ini.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final SubstituteAssignment item = SubstituteAssignment(
        id: '',
        scheduleId: _selectedScheduleId!,
        tanggalKey: AcademicCalendarService.formatWitaDateKey(
          _selectedDate,
          alreadyWita: true,
        ),
        dayName: (sch['hari'] ?? '').toString().trim(),
        className: (sch['kelas'] ?? '-').toString().trim(),
        subject: (sch['mataPelajaran'] ?? sch['mata_pelajaran'] ?? sch['mapel'] ?? '-')
            .toString()
            .trim(),
        timeRange: _extractScheduleTimeRange(sch),
        room: (sch['ruangan'] ?? sch['ruang'] ?? '-').toString().trim(),
        originalTeacherUid: origUid,
        originalTeacherName: origName,
        substituteTeacherUid: sub.uid,
        substituteTeacherName: sub.nama,
        reason: _reasonController.text.trim().isEmpty
            ? 'Guru utama berhalangan hadir'
            : _reasonController.text.trim(),
        status: 'aktif',
        assignedBy: _actorName,
      );
      await SubstituteTeacherService.createSubstitution(item);
      if (!mounted) return;
      setState(() {
        _selectedScheduleId = null;
        _selectedSubTeacherUid = null;
        _reasonController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Penugasan ${sub.nama} berhasil dikirim dan tampil di Beranda Guru Pengganti.',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menugaskan guru pengganti: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _extractScheduleTimeRange(Map<String, dynamic> s) {
    final String direct = (s['waktu'] ?? s['jam'] ?? '').toString().trim();
    if (direct.isNotEmpty && direct != '-') return direct;
    final String start =
        (s['jamMulai'] ?? s['jam_mulai'] ?? '').toString().trim();
    final String end =
        (s['jamSelesai'] ?? s['jam_selesai'] ?? '').toString().trim();
    if (start.isNotEmpty && end.isNotEmpty) return '$start - $end';
    if (start.isNotEmpty) return start;
    return '-';
  }

  Widget _buildFormCard() {
    final String dateStr = AcademicCalendarService.formatWitaDateKey(
      _selectedDate,
      alreadyWita: true,
    );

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
                icon: Icons.swap_horiz_rounded,
                tone: Velora3DIconTone.info,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tugaskan Guru Pengganti Sementara',
                      style: AppTypography.cardTitle(
                        fontSize: 15.5,
                        color: AppTypography.inkHeading,
                      ),
                    ),
                    Text(
                      'Tidak mengubah jadwal induk sekolah — berlaku khusus pada tanggal dipilih',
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
          if (_isLoadingMaster)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            OutlinedButton.icon(
              onPressed: _pickDate,
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.calendar_today_rounded, size: 17),
              label: Text('Tanggal Penugasan: $dateStr'),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: ValueKey<String?>('sub_sched_$_selectedScheduleId'),
              initialValue: _selectedScheduleId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pilih Jadwal Sesi yang Digantikan',
                prefixIcon: Icon(Icons.schedule_rounded),
              ),
              items: _schedules.map((s) {
                final String mapel = (s['mataPelajaran'] ??
                        s['mata_pelajaran'] ??
                        s['mapel'] ??
                        '-')
                    .toString();
                final String timeLabel = _extractScheduleTimeRange(s);
                final String label =
                    '${s['hari'] ?? '-'} • ${s['kelas'] ?? '-'} • $mapel ($timeLabel)';
                return DropdownMenuItem<String>(
                  value: s['id'].toString(),
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                );
              }).toList(),
              onChanged: (v) => setState(() => _selectedScheduleId = v),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              key: ValueKey<String?>('sub_teacher_$_selectedSubTeacherUid'),
              initialValue: _selectedSubTeacherUid,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pilih Guru Pengganti / Guru Piket',
                prefixIcon: Icon(Icons.person_search_rounded),
              ),
              items: _teachers
                  .map(
                    (t) => DropdownMenuItem<String>(
                      value: t.uid,
                      child: Text(t.nama),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _selectedSubTeacherUid = v),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _reasonController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Alasan Penugasan',
                hintText: 'Tuliskan alasan penggantian guru secara singkat',
              ),
            ),
            VeloraFormActionFooter(
              primaryAction: FilledButton.icon(
                onPressed: _isSaving ? null : _createAssignment,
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
                    : const Icon(Icons.assignment_ind_rounded, size: 18),
                label: const Text('Tetapkan Guru Pengganti'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String todayKey = AcademicCalendarService.todayWitaDateKey();

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Guru Pengganti & Piket Sementara',
        subtitle: 'Delegasi pembukaan sesi presensi tanpa mengubah jadwal induk',
      ),
      body: StreamBuilder<List<SubstituteAssignment>>(
        stream: SubstituteTeacherService.streamAllSubstitutions(),
        builder: (
          BuildContext context,
          AsyncSnapshot<List<SubstituteAssignment>> snap,
        ) {
          final List<SubstituteAssignment> items =
              snap.data ?? const <SubstituteAssignment>[];
          final int todayActive = items
              .where((i) => i.isActive && i.tanggalKey == todayKey)
              .length;

          final Widget tableSection = DesktopDataTableCard(
            emptyTitle: 'Belum ada penugasan guru pengganti',
            emptySubtitle:
                'Tambahkan penugasan sementara bila ada guru utama yang izin atau dinas luar.',
            emptyIcon: Icons.swap_horiz_rounded,
            columns: const [
              DesktopTableColumn(label: 'Tanggal & Sesi', flex: 3),
              DesktopTableColumn(label: 'Guru Utama → Pengganti', flex: 3),
              DesktopTableColumn(label: 'Status', flex: 2),
              DesktopTableColumn(
                label: 'Aksi',
                fixedWidth: 100,
                alignment: Alignment.centerRight,
              ),
            ],
            rows: items.map((item) {
              return DesktopTableRowData(
                cells: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${item.subject} (${item.className})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.cardTitle(
                          fontSize: 13.5,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      Text(
                        '${item.tanggalKey} • ${item.timeRange}',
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
                        item.substituteTeacherName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.heroMetric(
                          fontSize: 13,
                          color: _navy,
                        ),
                      ),
                      Text(
                        'Menggantikan: ${item.originalTeacherName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ],
                  ),
                  DesktopStatusDot(
                    label: item.isActive ? 'Aktif' : 'Dibatalkan',
                    color: item.isActive
                        ? const Color(0xFF10B981)
                        : const Color(0xFF94A3B8),
                  ),
                  if (item.isActive)
                    TextButton(
                      onPressed: () async {
                        final bool? ok = await showDialog<bool>(
                          context: context,
                          builder: (BuildContext ctx) => AlertDialog(
                            title: const Text('Batalkan Penugasan?'),
                            content: Text(
                              'Batalkan penugasan ${item.substituteTeacherName} untuk ${item.subject} (${item.className}) tanggal ${item.tanggalKey}?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(false),
                                child: const Text('Kembali'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                ),
                                onPressed: () => Navigator.of(ctx).pop(true),
                                child: const Text('Ya, Batalkan'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await SubstituteTeacherService.cancelSubstitution(
                            item.id,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Penugasan guru pengganti dibatalkan.'),
                              backgroundColor: Color(0xFF059669),
                            ),
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Gagal membatalkan penugasan: $e'),
                              backgroundColor: const Color(0xFFDC2626),
                            ),
                          );
                        }
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                      ),
                      child: const Text('Batalkan'),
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

          return SingleChildScrollView(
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
                        width: isDesktop ? 280 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Penugasan Aktif Hari Ini',
                          value: '$todayActive',
                          icon: Icons.today_rounded,
                          iconTone: Velora3DIconTone.success,
                          subtitle: todayKey,
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 280 : double.infinity,
                        child: DesktopKpiCard(
                          label: 'Total Riwayat Delegasi',
                          value: '${items.length}',
                          icon: Icons.history_rounded,
                          iconTone: Velora3DIconTone.primary,
                          subtitle: 'Terintegrasi dengan Beranda Guru',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 420, child: _buildFormCard()),
                        const SizedBox(width: 22),
                        Expanded(child: tableSection),
                      ],
                    )
                  else ...[
                    _buildFormCard(),
                    const SizedBox(height: 18),
                    tableSection,
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

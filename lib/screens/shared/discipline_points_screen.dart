import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../services/discipline_points_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Buku Poin Tata Tertib, Pelanggaran & Apresiasi Prestasi Siswa.
/// - `staffMode: true`: Guru / Wali Kelas / BK / Admin mencatat pelanggaran atau prestasi.
/// - `staffMode: false`: Siswa atau Orang Tua memantau skor kedisiplinan & riwayat poin.
class DisciplinePointsScreen extends StatefulWidget {
  final bool staffMode;
  final String studentUid;
  final String studentName;
  final String studentClass;

  const DisciplinePointsScreen({
    super.key,
    this.staffMode = false,
    this.studentUid = '',
    this.studentName = '',
    this.studentClass = '',
  });

  @override
  State<DisciplinePointsScreen> createState() => _DisciplinePointsScreenState();
}

class _DisciplinePointsScreenState extends State<DisciplinePointsScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _pointsCtrl = TextEditingController(text: '10');
  final TextEditingController _notesCtrl = TextEditingController();

  DisciplineRecordType _type = DisciplineRecordType.violation;
  String? _selectedStudentUid;
  List<({String uid, String nama, String nisn, String kelas})> _students =
      <({String uid, String nama, String nisn, String kelas})>[];
  String _actorDisplayName = '';
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    if (widget.staffMode) {
      _loadStudents();
      _loadActorName();
    }
  }

  Future<void> _loadActorName() async {
    final String name =
        await UserFieldHelper.fetchCurrentActorName(fallback: 'Guru / BK');
    if (mounted) setState(() => _actorDisplayName = name);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _pointsCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String get _actorName {
    if (_actorDisplayName.trim().isNotEmpty) return _actorDisplayName.trim();
    final User? user = FirebaseAuth.instance.currentUser;
    if (user?.displayName?.trim().isNotEmpty == true) {
      return user!.displayName!.trim();
    }
    final String email = user?.email ?? '';
    return email.contains('@') ? email.split('@').first : 'Guru / BK';
  }

  Future<void> _loadStudents() async {
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get();
      final List<({String uid, String nama, String nisn, String kelas})> list =
          snap.docs
              .where((d) => UserFieldHelper.isActiveAccount(d.data()))
              .map((d) {
                final Map<String, dynamic> m = d.data();
                return (
                  uid: d.id,
                  nama: UserFieldHelper.extractDisplayName(
                    m,
                    fallback: 'Siswa',
                  ),
                  nisn: UserFieldHelper.extractIdentifier(m),
                  kelas: (m['kelas'] ?? '-').toString().trim(),
                );
              })
              .toList()
            ..sort(
              (a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()),
            );
      if (!mounted) return;
      setState(() => _students = list);
    } catch (_) {}
  }

  Future<void> _saveRecord() async {
    if (_selectedStudentUid == null || _titleCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih siswa dan tuliskan judul pelanggaran/prestasi.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    final int pts = int.tryParse(_pointsCtrl.text.trim()) ?? 5;
    final st = _students.firstWhere((s) => s.uid == _selectedStudentUid);

    setState(() => _isSaving = true);
    try {
      await DisciplinePointsService.addRecord(
        studentUid: st.uid,
        studentName: st.nama,
        studentClass: st.kelas,
        type: _type,
        title: _titleCtrl.text.trim(),
        points: pts.clamp(1, 100),
        notes: _notesCtrl.text.trim(),
        recordedBy: _actorName,
      );
      if (!mounted) return;
      _titleCtrl.clear();
      _notesCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Catatan poin berhasil disimpan & pemberitahuan dikirim ke Portal Orang Tua.',
          ),
          backgroundColor: Color(0xFF059669),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildStaffForm() {
    final List<({String title, int points})> presets =
        _type == DisciplineRecordType.violation
            ? DisciplinePointsService.violationPresets
            : DisciplinePointsService.achievementPresets;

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
                icon: Icons.gavel_rounded,
                tone: Velora3DIconTone.warning,
                size: Velora3DIconSize.medium,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Catat Poin Tata Tertib / Prestasi',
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
          SegmentedButton<DisciplineRecordType>(
            segments: const <ButtonSegment<DisciplineRecordType>>[
              ButtonSegment<DisciplineRecordType>(
                value: DisciplineRecordType.violation,
                label: Text('Pelanggaran (-)'),
                icon: Icon(Icons.warning_amber_rounded, size: 17),
              ),
              ButtonSegment<DisciplineRecordType>(
                value: DisciplineRecordType.achievement,
                label: Text('Prestasi (+)'),
                icon: Icon(Icons.emoji_events_rounded, size: 17),
              ),
            ],
            selected: <DisciplineRecordType>{_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _selectedStudentUid,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Pilih Peserta Didik',
              prefixIcon: Icon(Icons.person_search_rounded),
            ),
            items: _students
                .map(
                  (s) => DropdownMenuItem<String>(
                    value: s.uid,
                    child: Text(
                      s.nisn != '-'
                          ? '${s.nama} (${s.kelas} • ${s.nisn})'
                          : '${s.nama} (${s.kelas})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _selectedStudentUid = v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: presets.map((p) {
              return ActionChip(
                backgroundColor: const Color(0xFFF8FAFC),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                label: Text(
                  '${p.title} (${p.points})',
                  style: AppTypography.supporting(fontSize: 11),
                ),
                onPressed: () {
                  setState(() {
                    _titleCtrl.text = p.title;
                    _pointsCtrl.text = '${p.points}';
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          VeloraFormFieldRow(
            left: TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Uraian Pelanggaran / Prestasi',
              ),
            ),
            right: TextField(
              controller: _pointsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Bobot Poin',
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Catatan Tindak Lanjut (Opsional)',
            ),
          ),
          VeloraFormActionFooter(
            primaryAction: FilledButton.icon(
              onPressed: _isSaving ? null : _saveRecord,
              style: FilledButton.styleFrom(
                backgroundColor: _type == DisciplineRecordType.achievement
                    ? const Color(0xFF059669)
                    : _navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
              ),
              icon: const Icon(Icons.save_rounded, size: 17),
              label: const Text('Simpan Catatan Poin'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Stream<List<DisciplinePointRecord>> stream = widget.staffMode
        ? DisciplinePointsService.streamAllRecords()
        : DisciplinePointsService.streamForStudent(widget.studentUid);

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Buku Poin Tata Tertib & Prestasi',
        subtitle: widget.staffMode
            ? 'Pencatatan pembinaan kedisiplinan & penghargaan siswa SMA Negeri 2 Tondano'
            : '${widget.studentName} (${widget.studentClass})',
      ),
      body: StreamBuilder<List<DisciplinePointRecord>>(
        stream: stream,
        builder: (
          BuildContext context,
          AsyncSnapshot<List<DisciplinePointRecord>> snap,
        ) {
          final List<DisciplinePointRecord> records =
              snap.data ?? const <DisciplinePointRecord>[];
          final DisciplineSummary summary =
              DisciplinePointsService.computeSummary(records);

          final Widget tableCard = DesktopDataTableCard(
            emptyTitle: 'Belum ada catatan poin tata tertib atau prestasi',
            emptyIcon: Icons.workspace_premium_outlined,
            columns: [
              const DesktopTableColumn(label: 'Siswa & Uraian', flex: 4),
              const DesktopTableColumn(label: 'Tanggal', fixedWidth: 100),
              const DesktopTableColumn(label: 'Poin', fixedWidth: 96),
              if (widget.staffMode)
                const DesktopTableColumn(
                  label: 'Aksi',
                  fixedWidth: 56,
                  alignment: Alignment.centerRight,
                ),
            ],
            rows: records.map((r) {
              final bool isAch = r.type == DisciplineRecordType.achievement;
              String displayStudentName = r.studentName;
              if (displayStudentName.isEmpty ||
                  displayStudentName.toLowerCase() == 'siswa') {
                final matched = _students
                    .cast<({String uid, String nama, String nisn, String kelas})?>()
                    .firstWhere(
                      (s) => s?.uid == r.studentUid,
                      orElse: () => null,
                    );
                if (matched != null && matched.nama.isNotEmpty) {
                  displayStudentName = matched.nama;
                }
              }
              return DesktopTableRowData(
                cells: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.staffMode
                            ? '$displayStudentName (${r.studentClass}) — ${r.title}'
                            : r.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.cardTitle(
                          fontSize: 13.5,
                          color: AppTypography.inkHeading,
                        ),
                      ),
                      Text(
                        'Dicatat oleh ${r.recordedBy}${r.notes.isNotEmpty ? ' • ${r.notes}' : ''}',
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
                    r.tanggalKey,
                    style: AppTypography.supporting(fontSize: 12),
                  ),
                  DesktopStatusDot(
                    label: isAch ? '+${r.points} Poin' : '-${r.points} Poin',
                    color: isAch
                        ? const Color(0xFF10B981)
                        : const Color(0xFFDC2626),
                    textColor: isAch
                        ? const Color(0xFF065F46)
                        : const Color(0xFF991B1B),
                  ),
                  if (widget.staffMode)
                    IconButton(
                      tooltip: 'Hapus',
                      onPressed: () => DisciplinePointsService.deleteRecord(r.id),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: Color(0xFFDC2626),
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
                  if (!widget.staffMode) ...[
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        SizedBox(
                          width: isDesktop ? 260 : double.infinity,
                          child: DesktopKpiCard(
                            label: 'Skor Kedisiplinan Bersih',
                            value: '${summary.netScore}',
                            icon: Icons.verified_rounded,
                            iconTone: summary.needsBkIntervention
                                ? Velora3DIconTone.danger
                                : Velora3DIconTone.success,
                            subtitle: summary.standingLabel,
                          ),
                        ),
                        SizedBox(
                          width: isDesktop ? 240 : double.infinity,
                          child: DesktopKpiCard(
                            label: 'Poin Prestasi (+)',
                            value: '+${summary.totalAchievementPoints}',
                            icon: Icons.emoji_events_rounded,
                            iconTone: Velora3DIconTone.info,
                          ),
                        ),
                        SizedBox(
                          width: isDesktop ? 240 : double.infinity,
                          child: DesktopKpiCard(
                            label: 'Poin Pelanggaran (-)',
                            value: '-${summary.totalViolationPoints}',
                            icon: Icons.warning_amber_rounded,
                            iconTone: summary.totalViolationPoints > 0
                                ? Velora3DIconTone.warning
                                : Velora3DIconTone.neutral,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (widget.staffMode && isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 430, child: _buildStaffForm()),
                        const SizedBox(width: 22),
                        Expanded(child: tableCard),
                      ],
                    )
                  else ...[
                    if (widget.staffMode) ...[
                      _buildStaffForm(),
                      const SizedBox(height: 16),
                    ],
                    tableCard,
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

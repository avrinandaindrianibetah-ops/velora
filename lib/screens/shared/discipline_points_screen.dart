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
  static const Color _border = Color(0xFFE2E8F0);

  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _pointsCtrl = TextEditingController(text: '10');
  final TextEditingController _notesCtrl = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();

  DisciplineRecordType _type = DisciplineRecordType.violation;
  String _tableFilter = 'Semua';
  String _searchQuery = '';
  String? _selectedStudentUid;
  List<({String uid, String nama, String nisn, String kelas})> _students =
      <({String uid, String nama, String nisn, String kelas})>[];
  String _actorDisplayName = '';
  bool _isSaving = false;
  late final Stream<List<DisciplinePointRecord>> _recordsStream;

  @override
  void initState() {
    super.initState();
    final String effectiveUid = widget.studentUid.trim().isNotEmpty
        ? widget.studentUid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '');
    _recordsStream = widget.staffMode
        ? DisciplinePointsService.streamAllRecords()
        : DisciplinePointsService.streamForStudent(effectiveUid);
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
    _searchCtrl.dispose();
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
          content: Text('Pilih siswa dan tuliskan uraian pelanggaran/prestasi.'),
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
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal menyimpan catatan poin: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDeleteRecord(
    DisciplinePointRecord record,
    String studentLabel,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Hapus Catatan Poin'),
        content: Text(
          'Hapus catatan "${record.title}" untuk $studentLabel? Tindakan ini tidak dapat dibatalkan.',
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
    if (confirmed == true) {
      try {
        await DisciplinePointsService.deleteRecord(record.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Catatan poin berhasil dihapus.'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus catatan poin: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Widget _buildFieldOverline(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        text,
        style: AppTypography.groupLabel(
          fontSize: 11,
          color: AppTypography.inkMuted,
        ),
      ),
    );
  }

  Widget _buildStaffForm() {
    final bool isViolation = _type == DisciplineRecordType.violation;
    final List<({String title, int points})> presets = isViolation
        ? DisciplinePointsService.violationPresets
        : DisciplinePointsService.achievementPresets;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catat Poin Tata Tertib & Prestasi',
                  style: AppTypography.sectionTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Catatan pembinaan dan apresiasi otomatis tersinkron ke Portal Orang Tua.',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildFieldOverline('KATEGORI CATATAN'),
                SegmentedButton<DisciplineRecordType>(
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<DisciplineRecordType>>[
                    ButtonSegment<DisciplineRecordType>(
                      value: DisciplineRecordType.violation,
                      label: Text('Pelanggaran (-)'),
                      icon: Icon(Icons.warning_amber_outlined, size: 16),
                    ),
                    ButtonSegment<DisciplineRecordType>(
                      value: DisciplineRecordType.achievement,
                      label: Text('Prestasi (+)'),
                      icon: Icon(Icons.emoji_events_outlined, size: 16),
                    ),
                  ],
                  selected: <DisciplineRecordType>{_type},
                  onSelectionChanged: (s) {
                    final DisciplineRecordType next = s.first;
                    if (next == _type) return;
                    setState(() {
                      _type = next;
                      _titleCtrl.clear();
                      _pointsCtrl.text =
                          next == DisciplineRecordType.violation ? '10' : '5';
                    });
                  },
                ),
                const SizedBox(height: 18),
                _buildFieldOverline('PESERTA DIDIK'),
                DropdownButtonFormField<String>(
                  key: ValueKey<String?>('dp_student_$_selectedStudentUid'),
                  initialValue: _students.any((s) => s.uid == _selectedStudentUid)
                      ? _selectedStudentUid
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    hintText: 'Pilih siswa berdasarkan nama / kelas',
                    prefixIcon: Icon(Icons.person_search_outlined, size: 19),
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
                            style: AppTypography.body(fontSize: 13.5),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedStudentUid = v),
                ),
                const SizedBox(height: 18),
                _buildFieldOverline('PILIHAN CEPAT (OPSIONAL)'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: presets.map((p) {
                    final bool activePreset = _titleCtrl.text.trim() == p.title;
                    return ActionChip(
                      backgroundColor: activePreset
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF8FAFC),
                      side: BorderSide(
                        color: activePreset
                            ? const Color(0xFF93C5FD)
                            : _border,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      label: Text(
                        '${p.title} (${isViolation ? '-' : '+'}${p.points})',
                        style: AppTypography.caption(
                          fontSize: 11.5,
                          fontWeight:
                              activePreset ? FontWeight.w600 : FontWeight.w500,
                          color: activePreset
                              ? const Color(0xFF1D4ED8)
                              : AppTypography.inkSecondary,
                        ),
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
                const SizedBox(height: 18),
                _buildFieldOverline('URAIAN & BOBOT POIN'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _titleCtrl,
                        style: AppTypography.body(fontSize: 13.5),
                        decoration: const InputDecoration(
                          labelText: 'Uraian Pelanggaran / Prestasi',
                          hintText: 'Tuliskan uraian catatan secara singkat',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 104,
                      child: TextField(
                        controller: _pointsCtrl,
                        keyboardType: TextInputType.number,
                        style: AppTypography.dataValue(fontSize: 13.5),
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          labelText: 'Poin',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  style: AppTypography.body(fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'Catatan Tindak Lanjut (Opsional)',
                    hintText: 'Tambahkan catatan pembinaan atau tindak lanjut bila perlu',
                  ),
                ),
                VeloraFormActionFooter(
                  primaryAction: FilledButton.icon(
                    onPressed: _isSaving ? null : _saveRecord,
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isViolation ? _navy : const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 17),
                    label: Text(
                      _isSaving ? 'Menyimpan...' : 'Simpan Catatan Poin',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _resolveStudentName(DisciplinePointRecord r) {
    if (r.studentName.isNotEmpty &&
        r.studentName.toLowerCase() != 'siswa') {
      return r.studentName;
    }
    final matched = _students
        .cast<({String uid, String nama, String nisn, String kelas})?>()
        .firstWhere(
          (s) => s?.uid == r.studentUid,
          orElse: () => null,
        );
    if (matched != null && matched.nama.isNotEmpty) {
      return matched.nama;
    }
    return r.studentName.isNotEmpty ? r.studentName : 'Siswa';
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    return Scaffold(
      backgroundColor: _bg,
      appBar: VeloraAdaptivePageHeader(
        title: 'Buku Poin Tata Tertib & Prestasi',
        subtitle: widget.staffMode
            ? 'Pencatatan pembinaan kedisiplinan & penghargaan siswa SMA Negeri 2 Tondano'
            : '${widget.studentName} (${widget.studentClass})',
      ),
      body: StreamBuilder<List<DisciplinePointRecord>>(
        stream: _recordsStream,
        builder: (
          BuildContext context,
          AsyncSnapshot<List<DisciplinePointRecord>> snap,
        ) {
          final List<DisciplinePointRecord> allRecords =
              snap.data ?? const <DisciplinePointRecord>[];
          final DisciplineSummary summary =
              DisciplinePointsService.computeSummary(allRecords);

          final int violationCount = allRecords
              .where((r) => r.type == DisciplineRecordType.violation)
              .length;
          final int achievementCount = allRecords
              .where((r) => r.type == DisciplineRecordType.achievement)
              .length;

          final String q = _searchQuery.trim().toLowerCase();
          final List<DisciplinePointRecord> records = allRecords.where((r) {
            if (_tableFilter == 'Pelanggaran' &&
                r.type != DisciplineRecordType.violation) {
              return false;
            }
            if (_tableFilter == 'Prestasi' &&
                r.type != DisciplineRecordType.achievement) {
              return false;
            }
            if (q.isEmpty) return true;
            final String resolvedName = _resolveStudentName(r).toLowerCase();
            return resolvedName.contains(q) ||
                r.studentClass.toLowerCase().contains(q) ||
                r.title.toLowerCase().contains(q) ||
                r.recordedBy.toLowerCase().contains(q);
          }).toList();

          final Widget tableSection = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DesktopFilterToolbar(
                options: <DesktopFilterOption>[
                  DesktopFilterOption(
                    value: 'Semua',
                    label: 'Semua',
                    count: allRecords.length,
                  ),
                  DesktopFilterOption(
                    value: 'Pelanggaran',
                    label: 'Pelanggaran',
                    count: violationCount,
                  ),
                  DesktopFilterOption(
                    value: 'Prestasi',
                    label: 'Prestasi',
                    count: achievementCount,
                  ),
                ],
                selectedValue: _tableFilter,
                onSelected: (v) => setState(() => _tableFilter = v),
                searchController: _searchCtrl,
                searchHint: 'Cari siswa, kelas, atau uraian...',
                searchWidth: 280,
                onSearchChanged: (v) => setState(() => _searchQuery = v),
                onClearSearch: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              ),
              const SizedBox(height: 12),
              DesktopDataTableCard(
                emptyTitle: _searchQuery.isNotEmpty || _tableFilter != 'Semua'
                    ? 'Tidak ada catatan yang cocok dengan filter'
                    : 'Belum ada catatan poin tata tertib atau prestasi',
                emptySubtitle: widget.staffMode
                    ? 'Gunakan formulir pencatatan untuk menambahkan pelanggaran atau penghargaan siswa.'
                    : 'Catatan pembinaan dan apresiasi sekolah akan tampil secara otomatis di sini.',
                emptyIcon: Icons.workspace_premium_outlined,
                columns: [
                  if (widget.staffMode)
                    const DesktopTableColumn(label: 'Peserta Didik', flex: 3),
                  const DesktopTableColumn(label: 'Uraian & Pencatat', flex: 4),
                  const DesktopTableColumn(label: 'Tanggal', fixedWidth: 102),
                  const DesktopTableColumn(label: 'Poin', fixedWidth: 106),
                  if (widget.staffMode)
                    const DesktopTableColumn(
                      label: 'Aksi',
                      fixedWidth: 52,
                      alignment: Alignment.centerRight,
                    ),
                ],
                rows: records.map((r) {
                  final bool isAch = r.type == DisciplineRecordType.achievement;
                  final String displayStudentName = _resolveStudentName(r);
                  return DesktopTableRowData(
                    cells: [
                      if (widget.staffMode)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              displayStudentName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.primaryInfo(
                                fontSize: 13.5,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              r.studentClass.isNotEmpty
                                  ? 'Kelas ${r.studentClass}'
                                  : 'Kelas -',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption(
                                fontSize: 11.5,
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
                            r.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.dataValue(
                              fontSize: 13.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          const SizedBox(height: 2),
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
                        style: AppTypography.clockStatus(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkSecondary,
                        ),
                      ),
                      DesktopStatusDot(
                        label: isAch ? '+${r.points} Poin' : '-${r.points} Poin',
                        color: isAch
                            ? const Color(0xFF059669)
                            : const Color(0xFFDC2626),
                        textColor: isAch
                            ? const Color(0xFF065F46)
                            : const Color(0xFF991B1B),
                      ),
                      if (widget.staffMode)
                        IconButton(
                          tooltip: 'Hapus catatan',
                          onPressed: () =>
                              _confirmDeleteRecord(r, displayStudentName),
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
                  if (widget.staffMode) ...[
                    ResponsiveCardGrid(
                      mobileColumns: 1,
                      tabletColumns: 3,
                      desktopColumns: 3,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        DesktopKpiCard(
                          label: 'Total Catatan',
                          value: '${allRecords.length}',
                          icon: Icons.assignment_outlined,
                          iconTone: Velora3DIconTone.primary,
                          isActive: _tableFilter == 'Semua',
                          onTap: () => setState(() => _tableFilter = 'Semua'),
                        ),
                        DesktopKpiCard(
                          label: 'Catatan Pelanggaran',
                          value: '$violationCount',
                          icon: Icons.warning_amber_outlined,
                          iconTone: Velora3DIconTone.danger,
                          subtitle: '-${summary.totalViolationPoints} poin total',
                          isActive: _tableFilter == 'Pelanggaran',
                          onTap: () =>
                              setState(() => _tableFilter = 'Pelanggaran'),
                        ),
                        DesktopKpiCard(
                          label: 'Catatan Prestasi',
                          value: '$achievementCount',
                          icon: Icons.emoji_events_outlined,
                          iconTone: Velora3DIconTone.success,
                          subtitle: '+${summary.totalAchievementPoints} poin total',
                          isActive: _tableFilter == 'Prestasi',
                          onTap: () =>
                              setState(() => _tableFilter = 'Prestasi'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ] else ...[
                    ResponsiveCardGrid(
                      mobileColumns: 1,
                      tabletColumns: 3,
                      desktopColumns: 3,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        DesktopKpiCard(
                          label: 'Skor Kedisiplinan Bersih',
                          value: '${summary.netScore}',
                          icon: Icons.verified_outlined,
                          iconTone: summary.needsBkIntervention
                              ? Velora3DIconTone.danger
                              : Velora3DIconTone.success,
                          subtitle: summary.standingLabel,
                        ),
                        DesktopKpiCard(
                          label: 'Poin Prestasi (+)',
                          value: '+${summary.totalAchievementPoints}',
                          icon: Icons.emoji_events_outlined,
                          iconTone: Velora3DIconTone.info,
                        ),
                        DesktopKpiCard(
                          label: 'Poin Pelanggaran (-)',
                          value: '-${summary.totalViolationPoints}',
                          icon: Icons.warning_amber_outlined,
                          iconTone: summary.totalViolationPoints > 0
                              ? Velora3DIconTone.warning
                              : Velora3DIconTone.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (widget.staffMode && isDesktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 440, child: _buildStaffForm()),
                        const SizedBox(width: 20),
                        Expanded(child: tableSection),
                      ],
                    )
                  else ...[
                    if (widget.staffMode) ...[
                      _buildStaffForm(),
                      const SizedBox(height: 18),
                    ],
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

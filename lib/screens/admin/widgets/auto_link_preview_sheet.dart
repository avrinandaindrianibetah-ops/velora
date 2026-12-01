import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/app_typography.dart';
import '../../../services/schedule_auto_link_service.dart';
import '../../../widgets/common/class_level_filter.dart';
import '../../../widgets/common/responsive_container.dart';

/// Modal Bottom Sheet pratinjau *dry-run* untuk **Tautkan Guru Otomatis (Safe Auto-Assign)**
/// pada halaman Kelola Jadwal Pelajaran Admin.
class AutoLinkPreviewSheet extends StatefulWidget {
  final String activeClassName;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs;
  final VoidCallback? onOpenOfficialSync;

  const AutoLinkPreviewSheet({
    super.key,
    required this.activeClassName,
    required this.allScheduleDocs,
    required this.allUserDocs,
    this.onOpenOfficialSync,
  });

  static Future<int?> show(
    BuildContext context, {
    required String activeClassName,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allScheduleDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allUserDocs,
    VoidCallback? onOpenOfficialSync,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => AutoLinkPreviewSheet(
        activeClassName: activeClassName,
        allScheduleDocs: allScheduleDocs,
        allUserDocs: allUserDocs,
        onOpenOfficialSync: onOpenOfficialSync,
      ),
    );
  }

  @override
  State<AutoLinkPreviewSheet> createState() => _AutoLinkPreviewSheetState();
}

class _AutoLinkPreviewSheetState extends State<AutoLinkPreviewSheet> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _greenText = Color(0xFF15803D);
  static const Color _tealText = Color(0xFF0F766E);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _redText = Color(0xFFDC2626);

  late final List<AutoLinkTeacherCandidate> _activeTeachers;
  bool _isAllClassesScope = false;
  late AutoLinkDryRunResult _result;
  final Set<String> _selectedReadyDocIds = <String>{};
  bool _skippedExpanded = false;
  bool _isApplying = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _activeTeachers = ScheduleAutoLinkService.extractActiveTeachers(
      widget.allUserDocs,
    );
    _isAllClassesScope = widget.activeClassName.trim().isEmpty;
    _recomputeDryRun();
  }

  void _recomputeDryRun() {
    final AutoLinkDryRunResult next = ScheduleAutoLinkService.evaluateDryRun(
      allScheduleDocs: widget.allScheduleDocs,
      activeTeachers: _activeTeachers,
      scopeClassName: _isAllClassesScope ? null : widget.activeClassName,
    );
    _result = next;
    _selectedReadyDocIds
      ..clear()
      ..addAll(next.readyItems.map((item) => item.docId));
    // Buka otomatis bagian Dilewati jika tidak ada satupun sesi Siap Ditautkan
    _skippedExpanded = next.readyItems.isEmpty && next.totalSkipped > 0;
    _errorMessage = null;
  }

  void _setScope({required bool allClasses}) {
    if (_isApplying || _isAllClassesScope == allClasses) return;
    setState(() {
      _isAllClassesScope = allClasses;
      _recomputeDryRun();
    });
  }

  Future<void> _applySelected() async {
    if (_isApplying) return;
    final List<AutoLinkItem> chosen = _result.readyItems
        .where((item) => _selectedReadyDocIds.contains(item.docId))
        .toList();
    if (chosen.isEmpty) return;

    setState(() {
      _isApplying = true;
      _errorMessage = null;
    });

    try {
      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';
      final String scopeLabel = _isAllClassesScope
          ? 'Semua Kelas'
          : widget.activeClassName.trim();

      final int appliedCount = await ScheduleAutoLinkService.applyAssignments(
        selectedItems: chosen,
        actorName: actorName,
        scopeLabel: scopeLabel,
      );

      if (!mounted) return;
      Navigator.of(context).pop(appliedCount);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isApplying = false;
        _errorMessage = 'Gagal menerapkan penautan otomatis: $e';
      });
    }
  }

  Widget _buildScopeSegmentedControl() {
    final String shortActiveClass =
        ClassLevelFilterHelper.shortClassLabel(widget.activeClassName);

    Widget buildTab({
      required String label,
      required bool isSelected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isSelected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
              boxShadow: isSelected
                  ? const <BoxShadow>[
                      BoxShadow(
                        color: Color(0x140F172A),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: AppTypography.subtitle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? _navyPrimary : AppTypography.inkMuted,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 34,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          if (widget.activeClassName.trim().isNotEmpty)
            buildTab(
              label: 'Kelas Ini ($shortActiveClass)',
              isSelected: !_isAllClassesScope,
              onTap: () => _setScope(allClasses: false),
            ),
          buildTab(
            label: 'Semua Kelas',
            isSelected: _isAllClassesScope,
            onTap: () => _setScope(allClasses: true),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTile({
    required String label,
    required int count,
    required Color bg,
    required Color border,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            maxLines: 1,
            style: AppTypography.clockStatus(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: valueColor,
              letterSpacing: -0.3,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: AppTypography.subtitle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: valueColor.withValues(alpha: 0.9),
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadyRow(AutoLinkItem item) {
    final bool isChecked = _selectedReadyDocIds.contains(item.docId);
    final String shortClass = ClassLevelFilterHelper.shortClassLabel(item.kelas);
    final String teacherName = item.matchedTeacher?.name ?? '-';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _isApplying
            ? null
            : () {
                setState(() {
                  if (isChecked) {
                    _selectedReadyDocIds.remove(item.docId);
                  } else {
                    _selectedReadyDocIds.add(item.docId);
                  }
                });
              },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 9, 12, 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Checkbox(
                value: isChecked,
                activeColor: _navyPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                onChanged: _isApplying
                    ? null
                    : (bool? checked) {
                        setState(() {
                          if (checked == true) {
                            _selectedReadyDocIds.add(item.docId);
                          } else {
                            _selectedReadyDocIds.remove(item.docId);
                          }
                        });
                      },
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$shortClass • ${item.hari} • ${item.timeRangeWita}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.clockStatus(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkMuted,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          TextSpan(
                            text: item.mapel,
                            style: AppTypography.primaryInfo(
                              fontSize: 13,
                              color: _navyPrimary,
                              height: 1.3,
                            ),
                          ),
                          TextSpan(
                            text: ' → ',
                            style: AppTypography.supporting(
                              fontSize: 12.5,
                              color: AppTypography.inkHint,
                            ),
                          ),
                          TextSpan(
                            text: teacherName,
                            style: AppTypography.subtitle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _tealText,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkippedItemRow(AutoLinkItem item) {
    final String shortClass = ClassLevelFilterHelper.shortClassLabel(item.kelas);
    String badgeLabel;
    Color badgeBg;
    Color badgeBorder;
    Color badgeText;

    switch (item.status) {
      case AutoLinkStatus.ambiguous:
        badgeLabel = 'Pilih Manual';
        badgeBg = const Color(0xFFFFFBEB);
        badgeBorder = const Color(0xFFFDE68A);
        badgeText = _amberText;
        break;
      case AutoLinkStatus.conflict:
        badgeLabel = 'Bentrok Jam';
        badgeBg = const Color(0xFFFEF2F2);
        badgeBorder = const Color(0xFFFECACA);
        badgeText = _redText;
        break;
      case AutoLinkStatus.unmatched:
      case AutoLinkStatus.ready:
        badgeLabel = 'Belum Ada Guru';
        badgeBg = const Color(0xFFF1F5F9);
        badgeBorder = const Color(0xFFE2E8F0);
        badgeText = AppTypography.inkSecondary;
        break;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$shortClass • ${item.hari} • ${item.timeRangeWita}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.clockStatus(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      item.mapel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.primaryInfo(
                        fontSize: 13,
                        color: _navyPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: badgeBorder),
                ),
                child: Text(
                  badgeLabel,
                  style: AppTypography.subtitle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: badgeText,
                  ),
                ),
              ),
            ],
          ),
          if (item.reason.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              item.reason,
              style: AppTypography.supporting(
                fontSize: 11.5,
                color: AppTypography.inkSecondary,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int selectedCount = _result.readyItems
        .where((item) => _selectedReadyDocIds.contains(item.docId))
        .length;
    final bool allReadySelected = _result.readyItems.isNotEmpty &&
        selectedCount == _result.readyItems.length;

    final List<AutoLinkItem> allSkippedItems = <AutoLinkItem>[
      ..._result.ambiguousItems,
      ..._result.conflictItems,
      ..._result.unmatchedItems,
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag Handle
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 10, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2FF),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.link_rounded,
                      size: 20,
                      color: _brightBlue,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tautkan Guru Otomatis',
                          style: AppTypography.sectionTitle(
                            fontSize: 16,
                            color: _navyPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Hanya menautkan jadwal kosong ke 1 guru yang cocok persis & bebas bentrok.',
                          style: AppTypography.supporting(
                            fontSize: 12,
                            color: AppTypography.inkMuted,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed:
                        _isApplying ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppTypography.inkMuted,
                    ),
                  ),
                ],
              ),
            ),

            // Cakupan + 4 Ringkasan Angka (Sticky di atas scroll)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.onOpenOfficialSync != null) ...[
                    Material(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: _isApplying
                            ? null
                            : () {
                                Navigator.of(context).pop();
                                widget.onOpenOfficialSync?.call();
                              },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFFBFDBFE),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.sync_rounded,
                                size: 17,
                                color: _brightBlue,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Sinkron & Tautkan 19 Guru Resmi (131 Sesi)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.subtitle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: _navyPrimary,
                                  ),
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: _brightBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  _buildScopeSegmentedControl(),
                  const SizedBox(height: 12),
                  ResponsiveFourCardGrid(
                    spacing: 8,
                    children: [
                      _buildSummaryTile(
                        label: 'Siap Ditautkan',
                        count: _result.readyItems.length,
                        bg: const Color(0xFFF0FDF4),
                        border: const Color(0xFFBBF7D0),
                        valueColor: _greenText,
                      ),
                      _buildSummaryTile(
                        label: 'Pilih Manual',
                        count: _result.ambiguousItems.length,
                        bg: const Color(0xFFFFFBEB),
                        border: const Color(0xFFFDE68A),
                        valueColor: _amberText,
                      ),
                      _buildSummaryTile(
                        label: 'Bentrok',
                        count: _result.conflictItems.length,
                        bg: const Color(0xFFFEF2F2),
                        border: const Color(0xFFFECACA),
                        valueColor: _redText,
                      ),
                      _buildSummaryTile(
                        label: 'Belum Ada Guru',
                        count: _result.unmatchedItems.length,
                        bg: const Color(0xFFF8FAFC),
                        border: const Color(0xFFE2E8F0),
                        valueColor: AppTypography.inkSecondary,
                      ),
                    ],
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: AppTypography.supporting(
                          fontSize: 12,
                          color: _redText,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const Divider(height: 1, color: Color(0xFFE2E8F0)),

            // Konten Pratinjau Scrollable
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_result.totalUnassignedInScope == 0)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 34,
                              color: _greenText,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Seluruh jadwal pada cakupan ini sudah tertaut guru pengampu.',
                              textAlign: TextAlign.center,
                              style: AppTypography.primaryInfo(
                                fontSize: 13.5,
                                color: _navyPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_result.alreadyAssignedCount} sesi sudah memiliki guru • tidak ada jadwal yang ditimpa.',
                              textAlign: TextAlign.center,
                              style: AppTypography.clockStatus(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: AppTypography.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      // 1. DAFTAR SIAP DITAUTKAN
                      if (_result.readyItems.isNotEmpty) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'SIAP DITAUTKAN ($selectedCount/${_result.readyItems.length})',
                                style: AppTypography.clockStatus(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _greenText,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: _brightBlue,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _isApplying
                                  ? null
                                  : () {
                                      setState(() {
                                        if (allReadySelected) {
                                          _selectedReadyDocIds.clear();
                                        } else {
                                          _selectedReadyDocIds
                                            ..clear()
                                            ..addAll(
                                              _result.readyItems
                                                  .map((e) => e.docId),
                                            );
                                        }
                                      });
                                    },
                              child: Text(
                                allReadySelected
                                    ? 'Lepas Semua'
                                    : 'Pilih Semua',
                                style: AppTypography.subtitle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _brightBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: List<Widget>.generate(
                              _result.readyItems.length,
                              (int i) => Column(
                                children: [
                                  if (i > 0)
                                    const Divider(
                                      height: 1,
                                      thickness: 0.8,
                                      color: Color(0xFFF1F5F9),
                                    ),
                                  _buildReadyRow(_result.readyItems[i]),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ] else
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            'Belum ada sesi yang siap ditautkan otomatis pada cakupan ini. Periksa rincian sesi yang dilewati di bawah.',
                            style: AppTypography.supporting(
                              fontSize: 12.5,
                              color: AppTypography.inkSecondary,
                              height: 1.4,
                            ),
                          ),
                        ),

                      // 2. BAGIAN DILEWATI (Expandable & Transparan)
                      if (allSkippedItems.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: () => setState(
                                    () => _skippedExpanded = !_skippedExpanded,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.info_outline_rounded,
                                          size: 17,
                                          color: AppTypography.inkMuted,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Dilewati (${allSkippedItems.length} sesi)',
                                            style: AppTypography.clockStatus(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: _navyPrimary,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          _skippedExpanded
                                              ? Icons.keyboard_arrow_up_rounded
                                              : Icons
                                                  .keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: AppTypography.inkMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (_skippedExpanded) ...[
                                const Divider(
                                  height: 1,
                                  color: Color(0xFFE2E8F0),
                                ),
                                Container(
                                  color: Colors.white,
                                  child: Column(
                                    children: List<Widget>.generate(
                                      allSkippedItems.length,
                                      (int i) => Column(
                                        children: [
                                          if (i > 0)
                                            const Divider(
                                              height: 1,
                                              thickness: 0.8,
                                              color: Color(0xFFF1F5F9),
                                            ),
                                          _buildSkippedItemRow(
                                            allSkippedItems[i],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),

            // Footer Aksi Bawah (Batal + Terapkan)
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: Row(
                    children: [
                      SizedBox(
                        height: 46,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _navyPrimary,
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _isApplying
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: Text(
                            'Batal',
                            style: AppTypography.button(
                              fontSize: 13.5,
                              color: _navyPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _navyPrimary,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: const Color(0xFFE2E8F0),
                              disabledForegroundColor: AppTypography.inkMuted,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: (selectedCount == 0 || _isApplying)
                                ? null
                                : _applySelected,
                            child: _isApplying
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Terapkan ($selectedCount Sesi)',
                                      maxLines: 1,
                                      style: AppTypography.button(
                                        fontSize: 14,
                                        color: selectedCount == 0
                                            ? AppTypography.inkMuted
                                            : Colors.white,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

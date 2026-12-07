import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/audit_log_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class _ActivityStyle {
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _ActivityStyle({
    required this.icon,
    required this.color,
    required this.bgColor,
  });
}

class _AuditEntry {
  final String action;
  final String actor;
  final String actorRole;
  final DateTime sortTime;
  final String fullTimeWita;
  final String clockWita;
  final String rawCategory;
  final String primaryCategory;
  final String badge;
  final Map<String, String> extras;

  const _AuditEntry({
    required this.action,
    required this.actor,
    required this.actorRole,
    required this.sortTime,
    required this.fullTimeWita,
    required this.clockWita,
    required this.rawCategory,
    required this.primaryCategory,
    required this.badge,
    required this.extras,
  });
}

class _DateAuditGroup {
  final String headerLabel;
  final List<_AuditEntry> entries;

  const _DateAuditGroup({
    required this.headerLabel,
    required this.entries,
  });
}

class AdminActivityScreen extends StatefulWidget {
  const AdminActivityScreen({super.key});

  /// Membuka Modal Bottom Sheet **Kelola Riwayat Audit** dari tombol `⋮` pada AppBar.
  static Future<void> showManageAuditHistorySheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        return const _ManageAuditHistorySheet();
      },
    );
  }

  @override
  State<AdminActivityScreen> createState() => _AdminActivityScreenState();
}

class _AdminActivityScreenState extends State<AdminActivityScreen> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _borderSoft = Color(0xFFE2E8F0);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  static const List<String> _filters = <String>[
    'Semua',
    'Sesi',
    'Kelola Data',
    'Perangkat',
    'Kendala',
    'Keamanan',
    'Hapus',
  ];

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _auditSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _trailSub;

  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _auditDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _trailDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  bool _isLoading = true;
  String _selectedFilter = 'Semua';
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _bindStreams();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _auditSub?.cancel();
    _trailSub?.cancel();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _selectedFilter != 'Semua' || _searchQuery.trim().isNotEmpty;

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  void _resetFilters() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() {
      _searchQuery = '';
      _selectedFilter = 'Semua';
    });
  }

  bool _matchesSearchQuery(_AuditEntry entry, String q) {
    if (q.isEmpty) return true;
    if (entry.action.toLowerCase().contains(q) ||
        entry.actor.toLowerCase().contains(q) ||
        entry.actorRole.toLowerCase().contains(q) ||
        entry.primaryCategory.toLowerCase().contains(q) ||
        entry.badge.toLowerCase().contains(q)) {
      return true;
    }
    for (final String v in entry.extras.values) {
      if (v.toLowerCase().contains(q)) return true;
    }
    return false;
  }

  void _bindStreams() {
    _auditSub = _db
        .collection('audit_logs')
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _auditDocs = snap.docs;
          _isLoading = false;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _isLoading = false);
      },
    );

    _trailSub = _db
        .collection('audit_trail')
        .orderBy('waktu', descending: true)
        .limit(30)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _trailDocs = snap.docs;
        });
      },
      onError: (_) {},
    );
  }

  Future<void> _handleRefresh() async {
    const Duration timeout = Duration(seconds: 6);
    QuerySnapshot<Map<String, dynamic>>? freshAudit;
    QuerySnapshot<Map<String, dynamic>>? freshTrail;

    Future<void> safeRun(Future<void> Function() task) async {
      try {
        await task();
      } catch (_) {}
    }

    await Future.wait<void>(<Future<void>>[
      safeRun(() async {
        freshAudit = await _db
            .collection('audit_logs')
            .orderBy('timestamp', descending: true)
            .limit(100)
            .get()
            .timeout(timeout);
      }),
      safeRun(() async {
        freshTrail = await _db
            .collection('audit_trail')
            .orderBy('waktu', descending: true)
            .limit(30)
            .get()
            .timeout(timeout);
      }),
    ]);

    if (!mounted) return;
    setState(() {
      if (freshAudit != null) _auditDocs = freshAudit!.docs;
      if (freshTrail != null) _trailDocs = freshTrail!.docs;
      _isLoading = false;
    });
  }

  // ==================== FORMATTERS & CLASSIFIERS ====================

  static const List<String> _monthsShort = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  String _formatFullDateTimeWita(DateTime date) {
    final String day = date.day.toString().padLeft(2, '0');
    final String month = _monthsShort[(date.month - 1).clamp(0, 11)];
    final String hour = date.hour.toString().padLeft(2, '0');
    final String minute = date.minute.toString().padLeft(2, '0');
    return '$day $month ${date.year} • $hour:$minute WITA';
  }

  String _formatClockWita(DateTime date) {
    final String hour = date.hour.toString().padLeft(2, '0');
    final String minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute WITA';
  }

  String _formatDateGroupHeader(DateTime dt, DateTime now) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime yesterday = today.subtract(const Duration(days: 1));
    final DateTime target = DateTime(dt.year, dt.month, dt.day);

    if (target == today) return 'HARI INI';
    if (target == yesterday) return 'KEMARIN';

    final String day = dt.day.toString().padLeft(2, '0');
    final String month =
        _monthsShort[(dt.month - 1).clamp(0, 11)].toUpperCase();
    return '$day $month ${dt.year}';
  }

  DateTime _extractDateTime(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    return DateTime.now();
  }

  String _resolvePrimaryCategory({
    required String rawCategory,
    required String rawBadge,
    required String action,
  }) {
    final String cat = rawCategory.trim().toLowerCase();
    final String badge = rawBadge.trim().toLowerCase();
    final String act = action.trim().toLowerCase();

    if (cat == 'sesi' ||
        badge == 'sesi' ||
        act.contains('membuka sesi') ||
        act.contains('menutup sesi')) {
      return 'Sesi';
    }
    if (cat == 'hapus' ||
        badge == 'hapus' ||
        act.contains('menghapus') ||
        act.contains('membersihkan akun')) {
      return 'Hapus';
    }
    if (cat == 'perangkat' ||
        badge == 'perangkat' ||
        act.contains('perangkat') ||
        act.contains('tautan')) {
      return 'Perangkat';
    }
    if (cat == 'kendala' ||
        badge == 'kendala' ||
        act.contains('laporan') ||
        act.contains('kendala')) {
      return 'Kendala';
    }
    if (cat == 'keamanan' ||
        badge == 'keamanan' ||
        badge == 'sistem' ||
        act.contains('keamanan') ||
        act.contains('pengaturan sistem') ||
        act.contains('pelanggaran')) {
      return 'Keamanan';
    }
    return 'Kelola Data';
  }

  bool _matchesSelectedFilter(_AuditEntry entry) {
    if (_selectedFilter == 'Semua') return true;
    if (entry.primaryCategory == _selectedFilter) return true;

    final String rawCat = entry.rawCategory.toLowerCase().trim();
    final String badge = entry.badge.toLowerCase().trim();
    final String act = entry.action.toLowerCase().trim();

    switch (_selectedFilter) {
      case 'Sesi':
        return rawCat == 'sesi' ||
            badge == 'sesi' ||
            act.contains('membuka sesi') ||
            act.contains('menutup sesi');
      case 'Hapus':
        return rawCat == 'hapus' ||
            badge == 'hapus' ||
            act.contains('menghapus') ||
            act.contains('membersihkan akun');
      case 'Perangkat':
        return rawCat == 'perangkat' ||
            badge == 'perangkat' ||
            act.contains('perangkat') ||
            act.contains('tautan');
      case 'Kendala':
        return rawCat == 'kendala' ||
            badge == 'kendala' ||
            act.contains('laporan') ||
            act.contains('kendala');
      case 'Keamanan':
        return rawCat == 'keamanan' ||
            badge == 'keamanan' ||
            badge == 'sistem' ||
            act.contains('pengaturan') ||
            act.contains('pelanggaran');
      case 'Kelola Data':
        return rawCat == 'kelola data' || rawCat == 'migrasi sistem';
      default:
        return true;
    }
  }

  _ActivityStyle _resolveStyle({
    required String action,
    required String primaryCategory,
  }) {
    final String actionLower = action.toLowerCase();
    if (primaryCategory == 'Sesi' ||
        actionLower.contains('membuka sesi') ||
        actionLower.contains('menutup sesi')) {
      return const _ActivityStyle(
        icon: Icons.fact_check_outlined,
        color: Color(0xFF0284C7),
        bgColor: Color(0xFFE0F2FE),
      );
    }
    if (primaryCategory == 'Hapus' ||
        actionLower.contains('menghapus') ||
        actionLower.contains('membersihkan akun')) {
      return const _ActivityStyle(
        icon: Icons.delete_outline_rounded,
        color: Color(0xFFDC2626),
        bgColor: Color(0xFFFEF2F2),
      );
    }
    if (actionLower.contains('direset') ||
        actionLower.contains('catatan audit')) {
      return const _ActivityStyle(
        icon: Icons.auto_delete_outlined,
        color: _navyPrimary,
        bgColor: Color(0xFFEFF6FF),
      );
    }
    if (actionLower.contains('pengaturan') ||
        actionLower.contains('keamanan sistem')) {
      return const _ActivityStyle(
        icon: Icons.tune_rounded,
        color: _navyPrimary,
        bgColor: Color(0xFFEFF6FF),
      );
    }
    if (actionLower.contains('kelas')) {
      return const _ActivityStyle(
        icon: Icons.class_outlined,
        color: _accentBlue,
        bgColor: Color(0xFFEFF6FF),
      );
    }
    if (actionLower.contains('jadwal')) {
      return const _ActivityStyle(
        icon: Icons.calendar_today_outlined,
        color: Color(0xFF0284C7),
        bgColor: Color(0xFFE0F2FE),
      );
    }
    if (primaryCategory == 'Perangkat' ||
        actionLower.contains('perangkat') ||
        actionLower.contains('tautan')) {
      return const _ActivityStyle(
        icon: Icons.devices_outlined,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFF3E8FF),
      );
    }
    if (actionLower.contains('menyelesaikan laporan')) {
      return const _ActivityStyle(
        icon: Icons.task_alt_rounded,
        color: Color(0xFF15803D),
        bgColor: Color(0xFFECFDF5),
      );
    }
    if (primaryCategory == 'Kendala' || actionLower.contains('laporan')) {
      return const _ActivityStyle(
        icon: Icons.report_problem_outlined,
        color: Color(0xFFB45309),
        bgColor: Color(0xFFFFFBEB),
      );
    }
    if (primaryCategory == 'Keamanan') {
      return const _ActivityStyle(
        icon: Icons.shield_outlined,
        color: Color(0xFFB45309),
        bgColor: Color(0xFFFFFBEB),
      );
    }
    if (actionLower.contains('tambah') ||
        actionLower.contains('pengguna baru')) {
      return const _ActivityStyle(
        icon: Icons.person_add_alt_outlined,
        color: _accentBlue,
        bgColor: Color(0xFFEFF6FF),
      );
    }
    return const _ActivityStyle(
      icon: Icons.edit_note_rounded,
      color: _accentBlue,
      bgColor: Color(0xFFEFF6FF),
    );
  }

  List<_AuditEntry> _buildEntries() {
    final List<_AuditEntry> entries = <_AuditEntry>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in _auditDocs) {
      final Map<String, dynamic> data = doc.data();
      final String action =
          (data['action'] ?? 'Aktivitas Sistem').toString().trim();
      final String rawCategory =
          (data['category'] ?? 'Kelola Data').toString().trim();
      final String rawBadge = (data['badge'] ?? '').toString().trim();
      final String primaryCategory = _resolvePrimaryCategory(
        rawCategory: rawCategory,
        rawBadge: rawBadge,
        action: action,
      );
      final String badge =
          rawBadge.isNotEmpty ? rawBadge : primaryCategory;
      final DateTime dt = _extractDateTime(data['timestamp']);

      final Map<String, String> extras = <String, String>{};
      final String kelas = (data['kelas'] ?? '').toString().trim();
      final String mapel =
          (data['mataPelajaran'] ?? data['mapel'] ?? '').toString().trim();
      final String pertemuan =
          (data['pertemuan'] ?? data['pertemuanKe'] ?? '').toString().trim();
      final String deviceName =
          (data['device_name'] ?? data['nama_perangkat'] ?? '')
              .toString()
              .trim();
      final String nisnNip = (data['nisn_nip'] ?? '').toString().trim();

      if (kelas.isNotEmpty && kelas != '-') extras['Kelas'] = kelas;
      if (mapel.isNotEmpty && mapel != '-') extras['Mata Pelajaran'] = mapel;
      if (pertemuan.isNotEmpty && pertemuan != '0') {
        extras['Pertemuan'] = 'Pertemuan $pertemuan';
      }
      if (deviceName.isNotEmpty && deviceName != '-') {
        extras['Perangkat'] = deviceName;
      }
      if (nisnNip.isNotEmpty && nisnNip != '-') extras['NISN / NIP'] = nisnNip;

      final String rawActorName = (data['actor_name'] ?? 'Admin').toString().trim();
      final String actorName = rawActorName.isNotEmpty ? rawActorName : 'Admin';
      final String explicitRole = (data['actor_role'] ?? '').toString().trim();
      final String actorRole = explicitRole.isNotEmpty
          ? explicitRole
          : (primaryCategory == 'Sesi'
              ? 'Guru'
              : (actorName.toLowerCase() == 'sistem'
                  ? 'Sistem'
                  : 'Administrator'));

      entries.add(
        _AuditEntry(
          action: action,
          actor: actorName,
          actorRole: actorRole,
          sortTime: dt,
          fullTimeWita: _formatFullDateTimeWita(dt),
          clockWita: _formatClockWita(dt),
          rawCategory: rawCategory,
          primaryCategory: primaryCategory,
          badge: badge,
          extras: extras,
        ),
      );
    }

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in _trailDocs) {
      final Map<String, dynamic> data = doc.data();
      final DateTime dt = _extractDateTime(data['waktu']);
      final Map<String, String> extras = <String, String>{};
      final String devTry =
          (data['nama_perangkat_percobaan'] ?? '').toString().trim();
      final String uuidTry = (data['uuid_percobaan'] ?? '').toString().trim();
      final String uuidReg = (data['uuid_terdaftar'] ?? '').toString().trim();
      if (devTry.isNotEmpty) extras['Perangkat Percobaan'] = devTry;
      if (uuidTry.isNotEmpty) extras['ID Perangkat Percobaan'] = uuidTry;
      if (uuidReg.isNotEmpty) extras['Perangkat Terdaftar'] = uuidReg;

      entries.add(
        _AuditEntry(
          action: (data['jenis_pelanggaran'] ?? 'Peringatan Keamanan Perangkat')
              .toString()
              .trim(),
          actor: (data['identifier'] ?? 'Pengguna').toString().trim(),
          actorRole: 'Siswa',
          sortTime: dt,
          fullTimeWita: _formatFullDateTimeWita(dt),
          clockWita: _formatClockWita(dt),
          rawCategory: 'Keamanan',
          primaryCategory: 'Keamanan',
          badge: 'Keamanan',
          extras: extras,
        ),
      );
    }

    entries.sort((a, b) => b.sortTime.compareTo(a.sortTime));
    return entries;
  }

  List<_DateAuditGroup> _groupByDate(List<_AuditEntry> entries) {
    final DateTime now = DateTime.now();
    final List<_DateAuditGroup> groups = <_DateAuditGroup>[];
    final Map<String, List<_AuditEntry>> bucketByKey =
        <String, List<_AuditEntry>>{};
    final Map<String, String> labelByKey = <String, String>{};
    final List<String> orderedKeys = <String>[];

    for (final _AuditEntry entry in entries) {
      final String dateKey =
          '${entry.sortTime.year}-${entry.sortTime.month.toString().padLeft(2, '0')}-${entry.sortTime.day.toString().padLeft(2, '0')}';
      if (!bucketByKey.containsKey(dateKey)) {
        bucketByKey[dateKey] = <_AuditEntry>[];
        labelByKey[dateKey] = _formatDateGroupHeader(entry.sortTime, now);
        orderedKeys.add(dateKey);
      }
      bucketByKey[dateKey]!.add(entry);
    }

    for (final String key in orderedKeys) {
      groups.add(
        _DateAuditGroup(
          headerLabel: labelByKey[key]!,
          entries: bucketByKey[key]!,
        ),
      );
    }
    return groups;
  }

  // ==================== DETAIL BOTTOM SHEET (READ-ONLY) ====================

  void _showAuditDetailSheet(_AuditEntry item) {
    final _ActivityStyle style = _resolveStyle(
      action: item.action,
      primaryCategory: item.primaryCategory,
    );

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.80;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Detail Catatan Audit',
                          style: AppTypography.headingStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: _navyPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFF4F7FB),
                          foregroundColor: _navyPrimary,
                          minimumSize: const Size(36, 36),
                          padding: const EdgeInsets.all(6),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.8, color: _dividerColor),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: style.bgColor,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                style.icon,
                                size: 20,
                                color: style.color,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: style.bgColor,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      item.primaryCategory,
                                      style: AppTypography.headingStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: style.color,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    item.action,
                                    style: AppTypography.headingStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                      color: _navyPrimary,
                                      height: 1.4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          decoration: BoxDecoration(
                            color: _bgSoft,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderSoft),
                          ),
                          child: Column(
                            children: <Widget>[
                              _buildDetailRow(
                                'Pelaku',
                                item.actorRole.isNotEmpty
                                    ? '${item.actor} (${item.actorRole})'
                                    : item.actor,
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailRow('Kategori', item.primaryCategory),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailRow('Waktu', item.fullTimeWita),
                              for (final MapEntry<String, String> extra
                                  in item.extras.entries) ...[
                                const Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: _dividerColor,
                                ),
                                _buildDetailRow(extra.key, extra.value),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: AppTypography.bodyStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppTypography.inkMuted,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.tabularNumStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTypography.inkBody,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    final List<_AuditEntry> allEntries = _buildEntries();
    final String normalizedQuery = _searchQuery.trim().toLowerCase();
    final List<_AuditEntry> filteredEntries = allEntries
        .where(
          (entry) =>
              _matchesSelectedFilter(entry) &&
              _matchesSearchQuery(entry, normalizedQuery),
        )
        .toList();
    final List<_DateAuditGroup> dateGroups = _groupByDate(filteredEntries);
    final double hPad = ResponsiveLayout.horizontalPadding(context);
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    if (isDesktop) {
      return ResponsivePageContainer(
        type: ResponsivePageWidth.wide,
        child: RefreshIndicator(
          color: _navyPrimary,
          backgroundColor: Colors.white,
          onRefresh: _handleRefresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DesktopFilterToolbar(
                  options: _filters
                      .map(
                        (String f) => DesktopFilterOption(
                          value: f,
                          label: f,
                          count: f == 'Semua'
                              ? allEntries.length
                              : allEntries
                                  .where((e) => e.primaryCategory == f)
                                  .length,
                        ),
                      )
                      .toList(),
                  selectedValue: _selectedFilter,
                  onSelected: (String f) =>
                      setState(() => _selectedFilter = f),
                  searchController: _searchController,
                  searchFocusNode: _searchFocusNode,
                  searchHint: 'Cari aktivitas, pelaku, kelas, atau mapel...',
                  searchWidth: 330,
                  onSearchChanged: (String val) =>
                      setState(() => _searchQuery = val),
                  onClearSearch: _clearSearch,
                ),
                const SizedBox(height: 16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(
                      child: CircularProgressIndicator(color: _navyPrimary),
                    ),
                  )
                else
                  DesktopDataTableCard(
                    columns: const <DesktopTableColumn>[
                      DesktopTableColumn(label: 'Aktivitas', flex: 38),
                      DesktopTableColumn(label: 'Pelaku', flex: 22),
                      DesktopTableColumn(label: 'Kategori', flex: 14),
                      DesktopTableColumn(label: 'Waktu (WITA)', flex: 18),
                      DesktopTableColumn(
                        label: 'Aksi',
                        fixedWidth: 84,
                        alignment: Alignment.centerRight,
                      ),
                    ],
                    emptyIcon: Icons.history_rounded,
                    emptyTitle: _hasActiveFilters
                        ? 'Tidak ada catatan aktivitas yang cocok dengan filter saat ini.'
                        : 'Belum ada catatan audit tersimpan.',
                    emptyAction: _hasActiveFilters
                        ? OutlinedButton.icon(
                            onPressed: _resetFilters,
                            icon: const Icon(
                              Icons.restart_alt_rounded,
                              size: 16,
                            ),
                            label: const Text('Reset Filter'),
                          )
                        : null,
                    rows: filteredEntries.map((_AuditEntry item) {
                      final _ActivityStyle style = _resolveStyle(
                        action: item.action,
                        primaryCategory: item.primaryCategory,
                      );
                      return DesktopTableRowData(
                        onTap: () => _showAuditDetailSheet(item),
                        cells: <Widget>[
                          Text(
                            item.action,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.dataValue(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.actor,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.subtitle(
                                  fontSize: 12.5,
                                  color: AppTypography.inkBody,
                                ),
                              ),
                              if (item.actorRole.isNotEmpty)
                                Text(
                                  item.actorRole,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.supporting(
                                    fontSize: 11.5,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                            ],
                          ),
                          DesktopStatusDot(
                            label: item.primaryCategory,
                            color: style.color,
                            textColor: AppTypography.inkBody,
                          ),
                          Text(
                            item.fullTimeWita,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkSecondary,
                            ),
                          ),
                          DesktopGhostAction(
                            label: 'Detail',
                            onPressed: () => _showAuditDetailSheet(item),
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
    }

    return Column(
      children: [
        // 1. PENCARIAN & FILTER KATEGORI RINGKAS (Sticky Bar, Logika AND)
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: _dividerColor, width: 1),
            ),
          ),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 6),
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: (String val) => setState(() => _searchQuery = val),
                  onSubmitted: (_) => _searchFocusNode.unfocus(),
                  style: AppTypography.body(
                    fontSize: 13,
                    color: _navyPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cari aktivitas, nama pelaku, kelas, atau mapel...',
                    hintStyle: AppTypography.supporting(
                      fontSize: 12,
                      color: AppTypography.inkHint,
                    ),
                    prefixIcon: IconButton(
                      tooltip: 'Fokus pencarian',
                      onPressed: () => _searchFocusNode.requestFocus(),
                      icon: const Icon(
                        Icons.search_rounded,
                        color: AppTypography.inkMuted,
                        size: 19,
                      ),
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            tooltip: 'Hapus pencarian',
                            onPressed: _clearSearch,
                            icon: const Icon(
                              Icons.close_rounded,
                              color: AppTypography.inkMuted,
                              size: 18,
                            ),
                          )
                        : null,
                    filled: true,
                    fillColor: _bgSoft,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _borderSoft),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _borderSoft),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: _accentBlue,
                        width: 1.3,
                      ),
                    ),
                  ),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 10),
                child: Row(
                  children: _filters.map((String filter) {
                    final bool isSelected = _selectedFilter == filter;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Material(
                        color: isSelected ? _navyPrimary : _bgSoft,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () => setState(() => _selectedFilter = filter),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isSelected ? _navyPrimary : _borderSoft,
                              ),
                            ),
                            child: Text(
                              filter,
                              style: AppTypography.bodyStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: isSelected
                                    ? Colors.white
                                    : AppTypography.inkBody,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              if (_hasActiveFilters)
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Menampilkan ${filteredEntries.length} dari ${allEntries.length} aktivitas',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.clockStatus(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: _accentBlue,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _resetFilters,
                        child: Text(
                          'Reset',
                          style: AppTypography.subtitle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _accentBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            ),
          ),
        ),

        // 2. DAFTAR CLEAN LIST TERKELOMPOK TANGGAL
        Expanded(
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: RefreshIndicator(
              color: _navyPrimary,
              backgroundColor: Colors.white,
              onRefresh: _handleRefresh,
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: _navyPrimary),
                    )
                  : dateGroups.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 28),
                        children: <Widget>[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _borderSoft),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _hasActiveFilters
                                      ? 'Tidak ada catatan aktivitas yang cocok dengan filter saat ini.'
                                      : 'Belum ada catatan audit tersimpan.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppTypography.inkMuted,
                                  ),
                                ),
                                if (_hasActiveFilters) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _navyPrimary,
                                      side: const BorderSide(
                                        color: Color(0xFFCBD5E1),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    onPressed: _resetFilters,
                                    icon: const Icon(
                                      Icons.restart_alt_rounded,
                                      size: 16,
                                    ),
                                    label: Text(
                                      'Reset Filter',
                                      style: AppTypography.button(
                                        fontSize: 12.5,
                                        color: _navyPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 28),
                        itemCount: dateGroups.length,
                        itemBuilder: (BuildContext context, int groupIdx) {
                          final _DateAuditGroup group = dateGroups[groupIdx];
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: groupIdx < dateGroups.length - 1 ? 18 : 0,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    left: 2,
                                    bottom: 8,
                                  ),
                                  child: Text(
                                    group.headerLabel,
                                    style: AppTypography.groupLabel(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppTypography.inkMuted,
                                      letterSpacing: 0.15,
                                    ),
                                  ),
                                ),
                                Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: _borderSoft),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: <Widget>[
                                      for (int i = 0;
                                          i < group.entries.length;
                                          i++) ...[
                                        _buildAuditCleanRow(group.entries[i]),
                                        if (i < group.entries.length - 1)
                                          const Divider(
                                            height: 1,
                                            thickness: 0.8,
                                            color: _dividerColor,
                                            indent: 56,
                                            endIndent: 16,
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAuditCleanRow(_AuditEntry item) {
    final _ActivityStyle style = _resolveStyle(
      action: item.action,
      primaryCategory: item.primaryCategory,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showAuditDetailSheet(item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Kiri: Kotak ikon lembut 38x38
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: style.bgColor,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  style.icon,
                  size: 19,
                  color: style.color,
                ),
              ),
              const SizedBox(width: 10),

              // Tengah: Judul 2 baris penuh + meta ringkas (aktor • HH:mm WITA + tag kategori)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.action,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardTitle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppTypography.inkHeading,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${item.actor} • ${item.clockWita}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.clockStatus(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppTypography.inkMuted,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: style.bgColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.primaryCategory,
                            maxLines: 1,
                            style: AppTypography.bodyStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: style.color,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),

              // Kanan: Chevron halus
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AppTypography.inkHint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================
// MODAL BOTTOM SHEET: KELOLA RIWAYAT AUDIT
// ======================================================
class _ManageAuditHistorySheet extends StatefulWidget {
  const _ManageAuditHistorySheet();

  @override
  State<_ManageAuditHistorySheet> createState() =>
      _ManageAuditHistorySheetState();
}

class _ManageAuditHistorySheetState extends State<_ManageAuditHistorySheet> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _dangerRed = Color(0xFFDC2626);
  static const Color _surfaceSoft = Color(0xFFF4F7FB);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  AuditLogRetentionSummary? _summary;
  String? _loadError;
  bool _isLoadingSummary = true;
  bool _isProcessing = false;
  String _processingMessage = '';

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _isLoadingSummary = true;
      _loadError = null;
    });
    try {
      final AuditLogRetentionSummary summary =
          await AuditLogService.getAuditLogRetentionSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _isLoadingSummary = false;
      });
    } on AuditLogServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoadingSummary = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Gagal memuat ringkasan catatan audit.';
        _isLoadingSummary = false;
      });
    }
  }

  Future<void> _handlePruneOlderThan30Days() async {
    final int olderCount = _summary?.olderThan30DaysCount ?? 0;
    if (olderCount <= 0 || _isProcessing) return;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogCtx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Hapus Catatan > 30 Hari',
            style: AppTypography.headingStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _navyPrimary,
            ),
          ),
          content: Text(
            'Hapus $olderCount catatan audit yang lebih lama dari 30 hari? Tindakan ini tidak dapat dibatalkan.',
            style: AppTypography.bodyStyle(
              fontSize: 13,
              color: AppTypography.inkSecondary,
              height: 1.45,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text(
                'Batal',
                style: AppTypography.headingStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTypography.inkMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _navyPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(
                'Hapus',
                style: AppTypography.headingStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isProcessing = true;
      _processingMessage = 'Menghapus catatan lebih lama dari 30 hari...';
    });

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);

    try {
      final AuditLogCleanupResult result =
          await AuditLogService.pruneAuditLogsOlderThan30Days();
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF15803D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(result.message),
        ),
      );
    } on AuditLogServiceException catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(e.message),
        ),
      );
    }
  }

  Future<void> _handleClearAllAuditLogs() async {
    final int totalCount = _summary?.totalCount ?? 0;
    if (totalCount <= 0 || _isProcessing) return;

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);

    final ({AuditLogCleanupResult? result, String? errorMessage})? outcome =
        await showDialog<
            ({AuditLogCleanupResult? result, String? errorMessage})>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogCtx) {
        return _ClearAllAuditConfirmDialog(totalCount: totalCount);
      },
    );

    if (outcome == null || !mounted) return;

    if (outcome.result != null) {
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF15803D),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(outcome.result!.message),
        ),
      );
    } else if (outcome.errorMessage != null) {
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(outcome.errorMessage!),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final int olderCount = _summary?.olderThan30DaysCount ?? 0;
    final int totalCount = _summary?.totalCount ?? 0;
    final bool canPrune30 = !_isLoadingSummary && !_isProcessing && olderCount > 0;
    final bool canClearAll = !_isLoadingSummary && !_isProcessing && totalCount > 0;

    return PopScope(
      canPop: !_isProcessing,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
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
              padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Kelola Riwayat Audit',
                      style: AppTypography.headingStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: _navyPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: _isProcessing
                        ? null
                        : () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: _surfaceSoft,
                      foregroundColor: _navyPrimary,
                      minimumSize: const Size(36, 36),
                      padding: const EdgeInsets.all(6),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 0.8, color: _dividerColor),

            if (_isProcessing)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        color: _navyPrimary,
                        strokeWidth: 2.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _processingMessage,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppTypography.inkSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else if (_isLoadingSummary)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: _navyPrimary,
                        strokeWidth: 2.2,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Menghitung catatan audit...',
                      style: AppTypography.bodyStyle(
                        fontSize: 13,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              )
            else if (_loadError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyStyle(
                        fontSize: 13,
                        color: _dangerRed,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: _loadSummary,
                      child: Text(
                        'Coba lagi',
                        style: AppTypography.headingStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _accentBlue,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildActionRow(
                      icon: Icons.auto_delete_outlined,
                      iconColor: canPrune30 ? _accentBlue : AppTypography.inkHint,
                      iconBg: canPrune30
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF1F5F9),
                      title: 'Hapus Catatan > 30 Hari',
                      titleColor:
                          canPrune30 ? _navyPrimary : AppTypography.inkHint,
                      subtitle: olderCount > 0
                          ? '$olderCount catatan ditemukan'
                          : 'Tidak ada catatan lebih lama dari 30 hari',
                      enabled: canPrune30,
                      onTap: _handlePruneOlderThan30Days,
                    ),
                    const Divider(
                      height: 1,
                      thickness: 0.8,
                      color: _dividerColor,
                      indent: 66,
                      endIndent: 16,
                    ),
                    _buildActionRow(
                      icon: Icons.delete_sweep_outlined,
                      iconColor: canClearAll ? _dangerRed : AppTypography.inkHint,
                      iconBg: canClearAll
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFF1F5F9),
                      title: 'Bersihkan Semua Catatan',
                      titleColor:
                          canClearAll ? _dangerRed : AppTypography.inkHint,
                      subtitle: 'Hapus seluruh riwayat ($totalCount catatan)',
                      enabled: canClearAll,
                      onTap: _handleClearAllAuditLogs,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required Color titleColor,
    required String subtitle,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.headingStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: titleColor,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTypography.tabularNumStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: enabled
                            ? AppTypography.inkMuted
                            : AppTypography.inkHint,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: enabled
                    ? AppTypography.inkHint
                    : AppTypography.inkHint.withValues(alpha: 0.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ======================================================
// DIALOG KONFIRMASI 1-KETUK: BERSIHKAN SEMUA CATATAN
// ======================================================
class _ClearAllAuditConfirmDialog extends StatefulWidget {
  final int totalCount;

  const _ClearAllAuditConfirmDialog({required this.totalCount});

  @override
  State<_ClearAllAuditConfirmDialog> createState() =>
      _ClearAllAuditConfirmDialogState();
}

class _ClearAllAuditConfirmDialogState
    extends State<_ClearAllAuditConfirmDialog> {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _dangerRed = Color(0xFFDC2626);

  bool _isDeleting = false;

  Future<void> _confirmAndClear() async {
    if (_isDeleting) return;
    setState(() => _isDeleting = true);

    try {
      final AuditLogCleanupResult result =
          await AuditLogService.clearAllAuditLogs();
      if (!mounted) return;
      Navigator.of(context).pop((result: result, errorMessage: null));
    } on AuditLogServiceException catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop((result: null, errorMessage: e.message));
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop((
        result: null,
        errorMessage: 'Gagal membersihkan catatan audit. Silakan coba lagi.',
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isDeleting,
      child: AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: Text(
          'Bersihkan Semua Catatan',
          style: AppTypography.headingStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: _navyPrimary,
          ),
        ),
        content: Text(
          'Seluruh ${widget.totalCount} catatan audit akan dihapus permanen. Tindakan ini tidak dapat dibatalkan.',
          style: AppTypography.tabularNumStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: AppTypography.inkSecondary,
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
            child: Text(
              'Batal',
              style: AppTypography.headingStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _isDeleting
                    ? AppTypography.inkHint
                    : AppTypography.inkMuted,
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _dangerRed,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _dangerRed.withValues(alpha: 0.72),
              disabledForegroundColor: Colors.white,
              minimumSize: const Size(112, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _isDeleting ? null : _confirmAndClear,
            child: _isDeleting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : Text(
                    'Bersihkan',
                    style: AppTypography.headingStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

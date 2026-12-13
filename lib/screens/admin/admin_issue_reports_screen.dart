import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class AdminIssueReportsScreen extends StatefulWidget {
  const AdminIssueReportsScreen({super.key});

  @override
  State<AdminIssueReportsScreen> createState() =>
      _AdminIssueReportsScreenState();
}

class _AdminIssueReportsScreenState extends State<AdminIssueReportsScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _amberWaiting = Color(0xFFD97706);

  String _selectedFilter = 'Semua';

  String _normalizeStatus(Map<String, dynamic> data) {
    final String raw =
        (data['status'] ?? 'Menunggu').toString().trim().toLowerCase();
    if (raw == 'selesai' ||
        raw == 'resolved' ||
        raw == 'closed' ||
        raw == 'ditutup') {
      return 'Selesai';
    }
    return 'Menunggu';
  }

  String _formatReporterRole(String rawRole) {
    switch (rawRole.trim().toLowerCase()) {
      case 'guru':
        return 'Guru';
      case 'ortu':
        return 'Orang Tua';
      case 'kepsek':
        return 'Kepala Sekolah';
      case 'wakasek':
        return 'Wakasek';
      case 'operator':
        return 'Operator';
      case 'admin':
        return 'Admin';
      default:
        return 'Siswa';
    }
  }

  DateTime _extractCreatedAt(Map<String, dynamic> data) {
    final dynamic ts = data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) return ts.toDate();
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatDateTime(dynamic rawTs) {
    if (rawTs is! Timestamp) return 'Baru saja';
    final DateTime dt = rawTs.toDate().toUtc().add(const Duration(hours: 8));
    const List<String> months = [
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
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[dt.month - 1];
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month ${dt.year} • $hour:$minute WITA';
  }

  Future<void> _openResolveIssuePage({
    required String docId,
    required String reporterUid,
    required String reporterRole,
    required String reporterName,
    required String identifier,
    required String category,
    required String description,
    required String createdTime,
    required bool isResolved,
    required String existingAdminNote,
    String? resolvedTime,
  }) async {
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _AdminIssueReportDetailPage(
          docId: docId,
          reporterUid: reporterUid,
          reporterRole: reporterRole,
          reporterName: reporterName,
          identifier: identifier,
          category: category,
          description: description,
          createdTime: createdTime,
          isResolved: isResolved,
          existingAdminNote: existingAdminNote,
          resolvedTime: resolvedTime,
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String value,
    required String label,
    required int count,
  }) {
    final bool isSelected = _selectedFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$label ($count)'),
        selected: isSelected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _selectedFilter = value),
        selectedColor: _navyDark,
        backgroundColor: Colors.white,
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : _navyDark,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isSelected ? _navyDark : const Color(0xFFE2E8F0),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Laporan Kendala Teknis',
        subtitle: 'Keluhan akun, perangkat & operasional aplikasi',
      ),
      body: ResponsivePageContainer(
        type: ResponsivePageWidth.wide,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('issue_reports')
              .orderBy('createdAt', descending: true)
              .limit(150)
              .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(color: _navyDark),
            );
          }

          final List<QueryDocumentSnapshot<Map<String, dynamic>>> allDocs =
              List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
            snapshot.data?.docs ?? const [],
          );

          allDocs.sort((a, b) {
            final DateTime ta = _extractCreatedAt(a.data());
            final DateTime tb = _extractCreatedAt(b.data());
            return tb.compareTo(ta);
          });

          final int totalCount = allDocs.length;
          final int waitingCount = allDocs
              .where((d) => _normalizeStatus(d.data()) == 'Menunggu')
              .length;
          final int resolvedCount = allDocs
              .where((d) => _normalizeStatus(d.data()) == 'Selesai')
              .length;

          final List<QueryDocumentSnapshot<Map<String, dynamic>>> filteredDocs =
              allDocs.where((doc) {
            if (_selectedFilter == 'Semua') return true;
            return _normalizeStatus(doc.data()) == _selectedFilter;
          }).toList();

          final double hPad = ResponsiveLayout.horizontalPadding(context);
          final bool isWide = !ResponsiveLayout.isMobile(context);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Filter Chip Interaktif (Semua, Menunggu, Selesai)
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        value: 'Semua',
                        label: 'Semua',
                        count: totalCount,
                      ),
                      _buildFilterChip(
                        value: 'Menunggu',
                        label: 'Menunggu',
                        count: waitingCount,
                      ),
                      _buildFilterChip(
                        value: 'Selesai',
                        label: 'Selesai',
                        count: resolvedCount,
                      ),
                    ],
                  ),
                ),
              ),

              Expanded(
                child: filteredDocs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border:
                                  Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.mark_email_read_outlined,
                                  size: 42,
                                  color: AppTypography.inkHint,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _selectedFilter == 'Menunggu'
                                      ? 'Tidak ada laporan kendala yang menunggu tinjauan.'
                                      : _selectedFilter == 'Selesai'
                                          ? 'Belum ada laporan kendala yang selesai ditindaklanjuti.'
                                          : 'Belum ada laporan kendala dari Guru maupun Siswa.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.cardTitle(
                                    fontSize: 14,
                                    color: AppTypography.inkHeading,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Laporan baru akan tampil secara real-time di halaman ini.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : ResponsiveLayout.isDesktop(context)
                        ? SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 28),
                            child: DesktopDataTableCard(
                              columns: const <DesktopTableColumn>[
                                DesktopTableColumn(label: 'Pelapor', flex: 22),
                                DesktopTableColumn(label: 'Kategori', flex: 14),
                                DesktopTableColumn(
                                  label: 'Deskripsi Kendala',
                                  flex: 32,
                                ),
                                DesktopTableColumn(label: 'Waktu', flex: 16),
                                DesktopTableColumn(label: 'Status', flex: 12),
                                DesktopTableColumn(
                                  label: 'Aksi',
                                  fixedWidth: 132,
                                  alignment: Alignment.centerRight,
                                ),
                              ],
                              rows: filteredDocs.map((doc) {
                                final Map<String, dynamic> data = doc.data();
                                final String reporterName = (data['userName'] ??
                                        data['nama_pelapor'] ??
                                        'Pengguna')
                                    .toString()
                                    .trim();
                                final String rawRole = (data['userRole'] ??
                                        data['role'] ??
                                        'siswa')
                                    .toString()
                                    .trim()
                                    .toLowerCase();
                                final String roleLabel =
                                    _formatReporterRole(rawRole);
                                final String identifier =
                                    (data['userIdentifier'] ??
                                            data['nisn_nip'] ??
                                            '')
                                        .toString()
                                        .trim();
                                final String category = (data['category'] ??
                                        data['kategori'] ??
                                        'Lainnya')
                                    .toString()
                                    .trim();
                                final String description =
                                    (data['description'] ??
                                            data['deskripsi'] ??
                                            '-')
                                        .toString()
                                        .trim();
                                final String adminNote =
                                    (data['adminNote'] ?? '').toString().trim();
                                final bool isResolved =
                                    _normalizeStatus(data) == 'Selesai';
                                final String createdTime = _formatDateTime(
                                  data['createdAt'] ?? data['created_at'],
                                );
                                final dynamic resolvedTs = data['resolvedAt'];

                                void openDetail() => _openResolveIssuePage(
                                      docId: doc.id,
                                      reporterUid: (data['userId'] ??
                                              data['uid'] ??
                                              '')
                                          .toString()
                                          .trim(),
                                      reporterRole: rawRole,
                                      reporterName: reporterName,
                                      identifier: identifier,
                                      category: category,
                                      description: description,
                                      createdTime: createdTime,
                                      isResolved: isResolved,
                                      existingAdminNote: adminNote,
                                      resolvedTime: resolvedTs is Timestamp
                                          ? _formatDateTime(resolvedTs)
                                          : null,
                                    );

                                return DesktopTableRowData(
                                  onTap: openDetail,
                                  cells: <Widget>[
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          reporterName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.dataValue(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTypography.inkHeading,
                                          ),
                                        ),
                                        Text(
                                          identifier.isNotEmpty &&
                                                  identifier != '-'
                                              ? '$roleLabel • $identifier'
                                              : roleLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.supporting(
                                            fontSize: 11.5,
                                            color: AppTypography.inkMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Text(
                                      category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.subtitle(
                                        fontSize: 12.5,
                                        color: _navyDark,
                                      ),
                                    ),
                                    Text(
                                      description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.supporting(
                                        fontSize: 12.5,
                                        color: AppTypography.inkSecondary,
                                      ),
                                    ),
                                    Text(
                                      createdTime,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.supporting(
                                        fontSize: 12,
                                        color: AppTypography.inkMuted,
                                      ),
                                    ),
                                    isResolved
                                        ? DesktopStatusDot.active(
                                            label: 'Selesai',
                                          )
                                        : const DesktopStatusDot(
                                            label: 'Menunggu',
                                            color: Color(0xFFD97706),
                                            textColor: Color(0xFF92400E),
                                          ),
                                    DesktopGhostAction(
                                      label: isResolved
                                          ? 'Detail'
                                          : 'Tindak Lanjut',
                                      onPressed: openDetail,
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          )
                        : isWide
                        ? SingleChildScrollView(
                            padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
                            child: ResponsiveCardGrid(
                              mobileColumns: 1,
                              tabletColumns: 2,
                              desktopColumns: 2,
                              spacing: 14,
                              runSpacing: 12,
                              children: filteredDocs
                                  .map(
                                    (doc) => _buildIssueCard(
                                      doc,
                                      bottomMargin: 0,
                                    ),
                                  )
                                  .toList(),
                            ),
                          )
                        : ListView.builder(
                            padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 20),
                            itemCount: filteredDocs.length,
                            itemBuilder: (context, index) => _buildIssueCard(
                              filteredDocs[index],
                              bottomMargin: 12,
                            ),
                          ),
              ),
            ],
          );
        },
        ),
      ),
    );
  }

  Widget _buildIssueCard(
    QueryDocumentSnapshot<Map<String, dynamic>> doc, {
    double bottomMargin = 12,
  }) {
    final Map<String, dynamic> data = doc.data();

    final String reporterName =
        (data['userName'] ?? data['nama_pelapor'] ?? 'Pengguna')
            .toString()
            .trim();
    final String rawRole = (data['userRole'] ?? data['role'] ?? 'siswa')
        .toString()
        .trim()
        .toLowerCase();
    final bool isGuru = rawRole == 'guru';
    final String roleLabel = isGuru ? 'Guru' : 'Siswa';
    final String identifier =
        (data['userIdentifier'] ?? data['nisn_nip'] ?? '').toString().trim();
    final String category =
        (data['category'] ?? data['kategori'] ?? 'Lainnya').toString().trim();
    final String description =
        (data['description'] ?? data['deskripsi'] ?? '-').toString().trim();
    final String adminNote = (data['adminNote'] ?? '').toString().trim();
    final String status = _normalizeStatus(data);
    final bool isResolved = status == 'Selesai';
    final String createdTime = _formatDateTime(
      data['createdAt'] ?? data['created_at'],
    );
    final dynamic resolvedTs = data['resolvedAt'];

    final Color roleBg =
        isGuru ? const Color(0xFFF3E8FF) : const Color(0xFFEAF2FF);
    final Color roleColor = isGuru ? const Color(0xFF7C3AED) : _brightBlue;

    final Color statusBg =
        isResolved ? const Color(0xFFDCFCE7) : const Color(0xFFFFF3E0);
    final Color statusColor =
        isResolved ? const Color(0xFF15803D) : _amberWaiting;

    return Container(
      margin: EdgeInsets.only(bottom: bottomMargin),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              isResolved ? const Color(0xFFE2E8F0) : const Color(0xFFFED7AA),
        ),
        boxShadow: [
          BoxShadow(
            color: _navyDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: roleBg,
                child: Icon(
                  isGuru ? Icons.co_present_rounded : Icons.school_rounded,
                  size: 19,
                  color: roleColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            reporterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: roleBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            roleLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: roleColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      identifier.isNotEmpty && identifier != '-'
                          ? '${isGuru ? 'NIP' : 'NISN'}: $identifier'
                          : 'Pelapor $roleLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  isResolved ? 'Selesai' : 'Menunggu',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  category,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _navyDark,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 13,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    createdTime,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _bgSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFE2E8F0),
              ),
            ),
            child: Text(
              description,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF1E293B),
                height: 1.45,
              ),
            ),
          ),
          if (isResolved) ...[
            if (adminNote.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFBBF7D0),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                      color: Color(0xFF15803D),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Catatan Tindak Lanjut',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF15803D),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            adminNote,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF334155),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (resolvedTs is Timestamp) ...[
              const SizedBox(height: 8),
              Text(
                'Diselesaikan pada ${_formatDateTime(resolvedTs)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF15803D),
                ),
              ),
            ],
          ] else ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _navyDark,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _openResolveIssuePage(
                  docId: doc.id,
                  reporterUid: (data['userId'] ?? data['uid'] ?? '')
                      .toString()
                      .trim(),
                  reporterRole: rawRole,
                  reporterName: reporterName,
                  identifier: identifier,
                  category: category,
                  description: description,
                  createdTime: createdTime,
                  isResolved: isResolved,
                  existingAdminNote: adminNote,
                  resolvedTime: resolvedTs is Timestamp
                      ? _formatDateTime(resolvedTs)
                      : null,
                ),
                icon: const Icon(
                  Icons.task_alt_rounded,
                  size: 18,
                ),
                label: const Text(
                  'Tindak Lanjuti / Tandai Selesai',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AdminIssueReportDetailPage extends StatefulWidget {
  final String docId;
  final String reporterUid;
  final String reporterRole;
  final String reporterName;
  final String identifier;
  final String category;
  final String description;
  final String createdTime;
  final bool isResolved;
  final String existingAdminNote;
  final String? resolvedTime;

  const _AdminIssueReportDetailPage({
    required this.docId,
    required this.reporterUid,
    required this.reporterRole,
    required this.reporterName,
    required this.identifier,
    required this.category,
    required this.description,
    required this.createdTime,
    required this.isResolved,
    required this.existingAdminNote,
    this.resolvedTime,
  });

  @override
  State<_AdminIssueReportDetailPage> createState() =>
      _AdminIssueReportDetailPageState();
}

class _AdminIssueReportDetailPageState
    extends State<_AdminIssueReportDetailPage> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _amberWaiting = Color(0xFFD97706);

  late final TextEditingController _noteCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _noteCtrl = TextEditingController(text: widget.existingAdminNote);
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSaveResolve() async {
    FocusScope.of(context).unfocus();
    setState(() => _isSaving = true);
    final String noteText = _noteCtrl.text.trim();
    final String actorName =
        FirebaseAuth.instance.currentUser?.email?.split('@').first ?? 'Admin';

    try {
      await FirebaseFirestore.instance
          .collection('issue_reports')
          .doc(widget.docId)
          .set(
        {
          'status': 'Selesai',
          'adminNote': noteText,
          'resolvedAt': FieldValue.serverTimestamp(),
          'resolvedBy': actorName,
        },
        SetOptions(merge: true),
      );

      await NotificationService.sendIssueResolvedNotification(
        targetUserId: widget.reporterUid,
        category: widget.category,
        adminNote: noteText,
        targetRole: widget.reporterRole,
      );

      try {
        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': 'Menyelesaikan laporan kendala dari ${widget.reporterName}',
          'actor_name': actorName,
          'category': 'Keamanan',
          'badge': 'Kendala',
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (_) {}

      if (!mounted) return;
      Navigator.of(context).pop(true);
      NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Laporan kendala dari ${widget.reporterName} telah ditandai Selesai.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      NotificationService.scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFFDC2626),
          content: Text(
            'Gagal memperbarui status laporan. Silakan coba lagi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isGuru = widget.reporterRole.toLowerCase().trim() == 'guru';
    final String roleLabel = isGuru ? 'Guru' : 'Siswa';
    final Color roleBg =
        isGuru ? const Color(0xFFE1F7EE) : const Color(0xFFEAF2FF);
    final Color roleColor = isGuru ? _greenSuccess : _brightBlue;

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget resolveButton = SizedBox(
      height: 46,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: _greenSuccess,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
        onPressed: _isSaving ? null : _handleSaveResolve,
        icon: _isSaving
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.check_rounded, size: 18),
        label: Text(
          _isSaving ? 'Menyimpan...' : 'Simpan & Tandai Selesai',
          style: AppTypography.button(fontSize: 14, color: Colors.white),
        ),
      ),
    );

    final Widget detailCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 21,
                backgroundColor: roleBg,
                child: Icon(
                  isGuru ? Icons.co_present_rounded : Icons.school_rounded,
                  size: 20,
                  color: roleColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            widget.reporterName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.cardTitle(
                              fontSize: 15,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: roleBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            roleLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: roleColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.identifier.isNotEmpty && widget.identifier != '-'
                          ? '${isGuru ? 'NIP' : 'NISN'}: ${widget.identifier}'
                          : 'Pelapor $roleLabel',
                      style: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.isResolved
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.isResolved ? 'Selesai' : 'Menunggu',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: widget.isResolved
                        ? const Color(0xFF15803D)
                        : _amberWaiting,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  widget.category,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: _navyDark,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 13,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    widget.createdTime,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Deskripsi Masalah',
            style: AppTypography.cardTitle(
              fontSize: 13.5,
              color: AppTypography.inkHeading,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Text(
              widget.description,
              style: AppTypography.body(
                fontSize: 13.5,
                color: const Color(0xFF1E293B),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );

    final Widget actionCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.task_alt_rounded, size: 19, color: _greenSuccess),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Penanganan & Catatan Admin',
                  style: AppTypography.sectionTitle(
                    fontSize: 15,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            enabled: !_isSaving && !widget.isResolved,
            maxLines: 5,
            minLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Tambahkan catatan penanganan (opsional)...',
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFDCE4F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _navyDark, width: 1.5),
              ),
            ),
          ),
          if (widget.resolvedTime != null) ...[
            const SizedBox(height: 12),
            Text(
              'Diselesaikan pada ${widget.resolvedTime}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF15803D),
              ),
            ),
          ],
          if (isDesktop && !widget.isResolved)
            VeloraFormActionFooter(
              onCancel: _isSaving ? null : () => Navigator.of(context).pop(),
              primaryAction: resolveButton,
            ),
        ],
      ),
    );

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Tindak Lanjut Laporan Kendala',
        subtitle: 'SMA Negeri 2 Tondano',
        backEnabled: !_isSaving,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: isDesktop ? 24 : 16,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.form,
          child: isDesktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(flex: 7, child: detailCard),
                    const SizedBox(width: 24),
                    Expanded(flex: 5, child: actionCard),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    detailCard,
                    const SizedBox(height: 14),
                    actionCard,
                  ],
                ),
        ),
      ),
      bottomNavigationBar: (widget.isResolved || isDesktop)
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(width: double.infinity, child: resolveButton),
            ),
      ),
    );
  }
}

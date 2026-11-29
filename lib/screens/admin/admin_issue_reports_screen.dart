import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/responsive_container.dart';

class AdminIssueReportsScreen extends StatefulWidget {
  const AdminIssueReportsScreen({super.key});

  @override
  State<AdminIssueReportsScreen> createState() =>
      _AdminIssueReportsScreenState();
}

class _AdminIssueReportsScreenState extends State<AdminIssueReportsScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _amberWaiting = Color(0xFFD97706);

  String _selectedFilter = 'Semua';

  String _normalizeStatus(Map<String, dynamic> data) {
    final String raw =
        (data['status'] ?? 'Menunggu').toString().trim().toLowerCase();
    if (raw == 'selesai') return 'Selesai';
    return 'Menunggu';
  }

  DateTime _extractCreatedAt(Map<String, dynamic> data) {
    final dynamic ts = data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) return ts.toDate();
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _formatDateTime(dynamic rawTs) {
    if (rawTs is! Timestamp) return 'Baru saja';
    final DateTime dt = rawTs.toDate();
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
      appBar: AppBar(
        backgroundColor: _navyDark,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: Colors.white,
            size: 22,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Laporan Kendala',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('issue_reports')
              .limit(50)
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

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Filter Chip Interaktif (Semua, Menunggu, Selesai)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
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
                                Icon(
                                  Icons.mark_email_read_outlined,
                                  size: 44,
                                  color: Colors.grey.shade400,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _selectedFilter == 'Menunggu'
                                      ? 'Tidak ada laporan kendala yang menunggu tinjauan.'
                                      : _selectedFilter == 'Selesai'
                                          ? 'Belum ada laporan kendala yang selesai ditindaklanjuti.'
                                          : 'Belum ada laporan kendala dari Guru maupun Siswa.',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: _navyDark,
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
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: filteredDocs.length,
                        itemBuilder: (context, index) {
                          final QueryDocumentSnapshot<Map<String, dynamic>>
                              doc = filteredDocs[index];
                          final Map<String, dynamic> data = doc.data();

                          final String reporterName = (data['userName'] ??
                                  data['nama_pelapor'] ??
                                  'Pengguna')
                              .toString()
                              .trim();
                          final String rawRole =
                              (data['userRole'] ?? data['role'] ?? 'siswa')
                                  .toString()
                                  .trim()
                                  .toLowerCase();
                          final bool isGuru = rawRole == 'guru';
                          final String roleLabel = isGuru ? 'Guru' : 'Siswa';
                          final String identifier = (data['userIdentifier'] ??
                                  data['nisn_nip'] ??
                                  '')
                              .toString()
                              .trim();
                          final String category = (data['category'] ??
                                  data['kategori'] ??
                                  'Lainnya')
                              .toString()
                              .trim();
                          final String description = (data['description'] ??
                                  data['deskripsi'] ??
                                  '-')
                              .toString()
                              .trim();
                          final String adminNote =
                              (data['adminNote'] ?? '').toString().trim();
                          final String status = _normalizeStatus(data);
                          final bool isResolved = status == 'Selesai';
                          final String createdTime = _formatDateTime(
                            data['createdAt'] ?? data['created_at'],
                          );
                          final dynamic resolvedTs = data['resolvedAt'];

                          final Color roleBg = isGuru
                              ? const Color(0xFFF3E8FF)
                              : const Color(0xFFEAF2FF);
                          final Color roleColor = isGuru
                              ? const Color(0xFF7C3AED)
                              : _brightBlue;

                          final Color statusBg = isResolved
                              ? const Color(0xFFDCFCE7)
                              : const Color(0xFFFFF3E0);
                          final Color statusColor = isResolved
                              ? const Color(0xFF15803D)
                              : _amberWaiting;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(15),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isResolved
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFFFED7AA),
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
                                // Baris 1: Pelapor + Peran + Status
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 19,
                                      backgroundColor: roleBg,
                                      child: Icon(
                                        isGuru
                                            ? Icons.co_present_rounded
                                            : Icons.school_rounded,
                                        size: 19,
                                        color: roleColor,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  reporterName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.bold,
                                                    color: _navyDark,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: roleBg,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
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
                                            identifier.isNotEmpty &&
                                                    identifier != '-'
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

                                // Baris 2: Kategori & Waktu Kirim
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

                                // Baris 3: Deskripsi Lengkap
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

                                // Baris 4: Catatan Tindak Lanjut (jika Selesai) atau Tombol Aksi (jika Menunggu)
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Icon(
                                            Icons.check_circle_outline_rounded,
                                            size: 16,
                                            color: Color(0xFF15803D),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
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
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                      ),
                                      onPressed: () => _openResolveIssuePage(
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
                        },
                      ),
              ),
            ],
          );
        },
        ),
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
  static const Color _bgSoft = Color(0xFFF3F6FC);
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

    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: AppBar(
        backgroundColor: _navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tindak Lanjut Laporan Kendala',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        maxWidth: 760,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // KARTU 1: DETAIL LAPORAN KENDALA
              Container(
                width: double.infinity,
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 21,
                          backgroundColor: roleBg,
                          child: Icon(
                            isGuru
                                ? Icons.co_present_rounded
                                : Icons.school_rounded,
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
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.bold,
                                        color: _navyDark,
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
                                widget.identifier.isNotEmpty &&
                                        widget.identifier != '-'
                                    ? '${isGuru ? 'NIP' : 'NISN'}: ${widget.identifier}'
                                    : 'Pelapor $roleLabel',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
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
                    const SizedBox(height: 12),
                    const Text(
                      'Deskripsi Masalah',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _bgSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        widget.description,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF1E293B),
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // KARTU 2: FORM TINDAK LANJUT ADMIN
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.task_alt_rounded,
                          size: 18,
                          color: _greenSuccess,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Penanganan & Catatan Admin',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      enabled: !_isSaving && !widget.isResolved,
                      maxLines: 4,
                      minLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Catatan Tindak Lanjut',
                        hintText: 'Tambahkan catatan penanganan (opsional)...',
                        alignLabelWithHint: true,
                        hintStyle: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF94A3B8),
                        ),
                        labelStyle: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF475569),
                          fontWeight: FontWeight.w600,
                        ),
                        floatingLabelStyle: const TextStyle(
                          fontSize: 13.5,
                          color: _navyDark,
                          fontWeight: FontWeight.bold,
                        ),
                        filled: true,
                        fillColor: _bgSoft,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _navyDark,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                    if (widget.resolvedTime != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Diselesaikan pada ${widget.resolvedTime}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: widget.isResolved
          ? null
          : SafeArea(
              top: false,
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: ResponsiveContainer(
                  maxWidth: 760,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _greenSuccess,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _isSaving ? null : _handleSaveResolve,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded, size: 19),
                        label: Text(
                          _isSaving ? 'Menyimpan...' : 'Simpan & Tandai Selesai',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

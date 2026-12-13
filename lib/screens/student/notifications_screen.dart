import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_typography.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class StudentNotificationsScreen extends StatefulWidget {
  final String uid;
  final String studentKelas;
  final double persentaseKehadiran;
  final int totalCompletedSessions;

  const StudentNotificationsScreen({
    super.key,
    required this.uid,
    required this.studentKelas,
    required this.persentaseKehadiran,
    required this.totalCompletedSessions,
  });

  @override
  State<StudentNotificationsScreen> createState() =>
      _StudentNotificationsScreenState();
}

class _StudentNotificationsScreenState
    extends State<StudentNotificationsScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _unreadBg = Color(0xFFEEF5FF);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _orangeWarning = Color(0xFFD97706);

  String _selectedFilter = 'Semua';
  bool _earlyWarningDismissedRead = false;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _notificationsStream;

  String get _ewsReadPrefKey {
    final DateTime wita =
        DateTime.now().toUtc().add(const Duration(hours: 8));
    final String y = wita.year.toString().padLeft(4, '0');
    final String m = wita.month.toString().padLeft(2, '0');
    final String d = wita.day.toString().padLeft(2, '0');
    return 'velora_ews_notif_read_${widget.uid}_$y$m$d';
  }

  @override
  void initState() {
    super.initState();
    _notificationsStream = FirebaseFirestore.instance
        .collection('notifications')
        .orderBy('createdAt', descending: true)
        .limit(150)
        .snapshots();
    _loadEarlyWarningReadState();
  }

  Future<void> _loadEarlyWarningReadState() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool dismissed = prefs.getBool(_ewsReadPrefKey) ?? false;
      if (dismissed && mounted) {
        setState(() => _earlyWarningDismissedRead = true);
      }
    } catch (_) {}
  }

  Future<void> _markEarlyWarningRead() async {
    if (!_earlyWarningDismissedRead && mounted) {
      setState(() => _earlyWarningDismissedRead = true);
    }
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_ewsReadPrefKey, true);
    } catch (_) {}
  }

  bool get _hasEarlyWarning =>
      widget.totalCompletedSessions >= 1 && widget.persentaseKehadiran < 75.0;

  DateTime _extractTime(Map<String, dynamic> data) {
    final dynamic ts = data['createdAt'];
    if (ts is Timestamp) return ts.toDate();
    return DateTime.now();
  }

  String _formatRelativeTime(dynamic rawTs) {
    if (rawTs is! Timestamp) return 'Baru saja';
    final DateTime dtUtc = rawTs.toDate().toUtc();
    final Duration diff = DateTime.now().toUtc().difference(dtUtc);
    if (diff.inMinutes >= 0 && diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes >= 1 && diff.inMinutes < 60) {
      return '${diff.inMinutes} menit lalu';
    }
    if (diff.inHours >= 1 && diff.inHours < 24) {
      return '${diff.inHours} jam lalu';
    }
    final DateTime dt = dtUtc.add(const Duration(hours: 8));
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

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _notificationsStream,
      builder: (context, snapshot) {
        final List<QueryDocumentSnapshot<Map<String, dynamic>>> matchedDocs =
            (snapshot.data?.docs ?? const [])
                .where(
                  (doc) => NotificationService.matchesStudent(
                    data: doc.data(),
                    uid: widget.uid,
                    studentKelas: widget.studentKelas,
                  ),
                )
                .toList();

        matchedDocs.sort((a, b) {
          return _extractTime(b.data()).compareTo(_extractTime(a.data()));
        });

        final List<Map<String, dynamic>> allItems = <Map<String, dynamic>>[];

        if (_hasEarlyWarning) {
          allItems.add({
            'id': '__early_warning__',
            'isSynthetic': true,
            'type': 'peringatan_kehadiran',
            'title': 'Peringatan Dini Kehadiran',
            'body':
                'Persentase kehadiran Anda saat ini ${widget.persentaseKehadiran.round()}% (di bawah batas minimal 75%). Segera tingkatkan kehadiran pada pertemuan berikutnya.',
            'isUnread': !_earlyWarningDismissedRead,
            'timeLabel': 'Status Semester Aktif',
          });
        }

        final List<String> unreadFirestoreDocIds = <String>[];
        for (final doc in matchedDocs) {
          final Map<String, dynamic> data = doc.data();
          final bool unread = NotificationService.isUnreadBy(data, widget.uid);
          if (unread) unreadFirestoreDocIds.add(doc.id);
          allItems.add({
            'id': doc.id,
            'isSynthetic': false,
            'type': (data['type'] ?? 'info').toString().trim(),
            'title': (data['title'] ?? 'Notifikasi VELORA').toString().trim(),
            'body': (data['body'] ?? '-').toString().trim(),
            'isUnread': unread,
            'timeLabel': _formatRelativeTime(data['createdAt']),
          });
        }

        final int totalCount = allItems.length;
        final int unreadCount =
            allItems.where((item) => item['isUnread'] == true).length;

        final List<Map<String, dynamic>> visibleItems =
            _selectedFilter == 'Belum Dibaca'
                ? allItems.where((item) => item['isUnread'] == true).toList()
                : allItems;

        return Scaffold(
          backgroundColor: _bgSoft,
          appBar: VeloraAdaptivePageHeader(
            title: 'Notifikasi',
            subtitle: 'Pengumuman sekolah & pemberitahuan kehadiran',
            onBack: () => Navigator.of(context).maybePop(false),
            desktopActions: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _navyDark,
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: unreadCount == 0
                    ? null
                    : () async {
                        if (_hasEarlyWarning && !_earlyWarningDismissedRead) {
                          await _markEarlyWarningRead();
                        }
                        if (unreadFirestoreDocIds.isNotEmpty) {
                          await NotificationService.markAllAsRead(
                            unreadFirestoreDocIds,
                            widget.uid,
                          );
                        }
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: _navyDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            content: const Text(
                              'Semua notifikasi telah ditandai dibaca.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.done_all_rounded, size: 16),
                label: const Text('Tandai Semua Dibaca'),
              ),
            ],
            mobileActions: [
              TextButton(
                onPressed: unreadCount == 0
                    ? null
                    : () async {
                        if (_hasEarlyWarning && !_earlyWarningDismissedRead) {
                          await _markEarlyWarningRead();
                        }
                        if (unreadFirestoreDocIds.isNotEmpty) {
                          await NotificationService.markAllAsRead(
                            unreadFirestoreDocIds,
                            widget.uid,
                          );
                        }
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: _navyDark,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            content: const Text(
                              'Semua notifikasi telah ditandai dibaca.',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        );
                      },
                child: Text(
                  'Tandai Dibaca',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: unreadCount == 0
                        ? Colors.white38
                        : Colors.white,
                  ),
                ),
              ),
            ],
          ),
          body: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              // Filter Chip: Semua & Belum Dibaca
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        value: 'Semua',
                        label: 'Semua ($totalCount)',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        value: 'Belum Dibaca',
                        label: 'Belum Dibaca ($unreadCount)',
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: snapshot.connectionState == ConnectionState.waiting &&
                        allItems.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(color: _navyDark),
                      )
                    : visibleItems.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.notifications_none_rounded,
                                      size: 42,
                                      color: AppTypography.inkHint,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _selectedFilter == 'Belum Dibaca'
                                          ? 'Semua notifikasi sudah dibaca.'
                                          : 'Belum ada notifikasi masuk.',
                                      textAlign: TextAlign.center,
                                      style: AppTypography.cardTitle(
                                        fontSize: 14.5,
                                        color: AppTypography.inkHeading,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text(
                                      'Pemberitahuan sesi presensi dibuka, tindak lanjut laporan kendala, dan peringatan kehadiran akan tampil di sini.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF64748B),
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: visibleItems.length,
                            itemBuilder: (context, index) {
                              final Map<String, dynamic> item =
                                  visibleItems[index];
                              return _buildNotificationCard(item);
                            },
                          ),
              ),
            ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterChip({required String value, required String label}) {
    final bool isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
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
    );
  }

  Widget _buildNotificationCard(Map<String, dynamic> item) {
    final String id = (item['id'] ?? '').toString();
    final bool isSynthetic = item['isSynthetic'] == true;
    final String type = (item['type'] ?? '').toString();
    final String title = (item['title'] ?? 'Notifikasi').toString();
    final String body = (item['body'] ?? '').toString();
    final String timeLabel = (item['timeLabel'] ?? '').toString();
    final bool isUnread = item['isUnread'] == true;

    IconData iconData = Icons.notifications_rounded;
    Color iconColor = _brightBlue;
    Color iconBg = const Color(0xFFEAF2FF);

    if (type == 'sesi_dibuka') {
      iconData = Icons.play_circle_filled_rounded;
      iconColor = _brightBlue;
      iconBg = const Color(0xFFEAF2FF);
    } else if (type == 'kendala_selesai' ||
        type == 'leave_verification' ||
        type == 'koreksi_kehadiran') {
      iconData = Icons.task_alt_rounded;
      iconColor = _greenSuccess;
      iconBg = const Color(0xFFDCFCE7);
    } else if (type == 'pengumuman') {
      iconData = Icons.campaign_rounded;
      iconColor = _navyDark;
      iconBg = const Color(0xFFE8EFFB);
    } else if (type == 'gate_pass') {
      iconData = Icons.badge_outlined;
      iconColor = _brightBlue;
      iconBg = const Color(0xFFEAF2FF);
    } else if (type == 'peringatan_kehadiran') {
      iconData = Icons.warning_amber_rounded;
      iconColor = _orangeWarning;
      iconBg = const Color(0xFFFEF3C7);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isUnread ? _unreadBg : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            if (isSynthetic) {
              await _markEarlyWarningRead();
              return;
            }
            if (isUnread) {
              await NotificationService.markAsRead(id, widget.uid);
            }
            if (type == 'sesi_dibuka' && mounted) {
              Navigator.of(context).pop(true);
            }
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isUnread
                    ? const Color(0xFFBFDBFE)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: _navyDark.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(iconData, color: iconColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: isUnread
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                color: _navyDark,
                              ),
                            ),
                          ),
                          if (isUnread) ...[
                            const SizedBox(width: 6),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: _brightBlue,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF334155),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              timeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ),
                          if (type == 'sesi_dibuka')
                            const Text(
                              'Buka Beranda >',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _brightBlue,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

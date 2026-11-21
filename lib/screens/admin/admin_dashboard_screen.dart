import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'admin_user_form_sheet.dart';
import 'admin_users_screen.dart';
import 'admin_devices_screen.dart';
import 'admin_activity_screen.dart';
import 'admin_profile_screen.dart';
import 'admin_classes_screen.dart';
import 'admin_schedules_screen.dart';
import 'admin_issue_reports_screen.dart';
import 'security_settings_screen.dart';
import '../settings_menu_screen.dart';
import '../../widgets/responsive_container.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentIndex = 0;

  void _switchToTab(int index) {
    if (!mounted) return;
    setState(() {
      _currentIndex = index;
    });
  }

  String _getAppBarTitle() {
    switch (_currentIndex) {
      case 1:
        return 'Pengguna';
      case 2:
        return 'Perangkat';
      case 3:
        return 'Aktivitas & Catatan Audit';
      case 4:
        return 'Profil';
      default:
        return 'Beranda';
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      AdminHomeTab(onNavigateTab: _switchToTab),
      const AdminUsersScreen(),
      const AdminDevicesScreen(),
      const AdminActivityScreen(),
      const AdminProfileScreen(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6FC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B2454),
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _getAppBarTitle(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const Text(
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
        actions: [
          if (_currentIndex == 1)
            Padding(
              padding: const EdgeInsets.only(right: 8, top: 9, bottom: 9),
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1769D2),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  elevation: 0,
                ),
                onPressed: () => AdminUserFormSheet.showAddOptions(context),
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text(
                  'Tambah',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          if (_currentIndex == 2)
            IconButton(
              tooltip: 'Segarkan Data Perangkat',
              icon: const Icon(
                Icons.refresh_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => setState(() {}),
            ),
          if (_currentIndex == 4)
            IconButton(
              tooltip: 'Menu',
              icon: const Icon(
                Icons.menu,
                color: Colors.white,
                size: 24,
              ),
              onPressed: () {
                Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsMenuScreen(role: 'admin'),
                  ),
                );
              },
            ),
        ],
      ),
      body: ResponsiveContainer(
        child: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: const Color(0xFF0B2454),
        unselectedItemColor: Colors.grey,
        selectedLabelStyle: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 11,
        ),
        onTap: _switchToTab,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.people_alt_outlined),
            activeIcon: Icon(Icons.people_alt_rounded),
            label: 'Pengguna',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.devices_outlined),
            activeIcon: Icon(Icons.devices_rounded),
            label: 'Perangkat',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history_rounded),
            label: 'Aktivitas',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            activeIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}

// ==========================================
// KONTEN TAB 0: BERANDA ADMIN (DASHBOARD)
// ==========================================
class AdminHomeTab extends StatelessWidget {
  final ValueChanged<int> onNavigateTab;

  const AdminHomeTab({super.key, required this.onNavigateTab});

  String _formatSyncNow() {
    final DateTime now = DateTime.now();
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
    final String d = now.day.toString().padLeft(2, '0');
    final String m = months[now.month - 1];
    final String h = now.hour.toString().padLeft(2, '0');
    final String min = now.minute.toString().padLeft(2, '0');
    return '$d $m ${now.year} • $h:$min';
  }

  String _formatRelativeOrTime(Timestamp? ts) {
    if (ts == null) return 'Baru saja';
    final DateTime dt = ts.toDate();
    final Duration diff = DateTime.now().difference(dt);
    if (diff.inMinutes >= 0 && diff.inMinutes < 1) {
      return 'Baru saja';
    }
    if (diff.inMinutes >= 1 && diff.inMinutes < 60) {
      return '${diff.inMinutes} menit lalu';
    }
    if (diff.inHours >= 1 && diff.inHours < 24) {
      return '${diff.inHours} jam lalu';
    }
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
    final String d = dt.day.toString().padLeft(2, '0');
    final String m = months[dt.month - 1];
    final String h = dt.hour.toString().padLeft(2, '0');
    final String min = dt.minute.toString().padLeft(2, '0');
    return '$d $m • $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String currentUid = currentUser?.uid ?? '';

    return StreamBuilder<DocumentSnapshot>(
      stream: currentUid.isNotEmpty
          ? FirebaseFirestore.instance
              .collection('users')
              .doc(currentUid)
              .snapshots()
          : null,
      builder: (context, adminSnapshot) {
        final Map<String, dynamic> adminData =
            adminSnapshot.data?.data() as Map<String, dynamic>? ?? {};
        final String rawName =
            (adminData['nama_lengkap'] ?? '').toString().trim();
        final String fallbackEmailName =
            currentUser?.email?.split('@').first ?? 'Admin';
        final String adminName =
            rawName.isNotEmpty && !rawName.contains('@')
                ? rawName
                : (fallbackEmailName.isNotEmpty
                    ? fallbackEmailName[0].toUpperCase() +
                        fallbackEmailName.substring(1)
                    : 'Admin');

        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance.collection('users').snapshots(),
          builder: (context, usersSnapshot) {
            final docs = usersSnapshot.data?.docs ?? [];
            final int totalSiswa = docs.where((d) {
              final Map<String, dynamic> u =
                  d.data() as Map<String, dynamic>? ?? {};
              final String r = (u['role'] ?? '').toString().toLowerCase().trim();
              final String st = (u['status'] ?? u['account_status'] ?? 'aktif')
                  .toString()
                  .toLowerCase()
                  .trim();
              return r == 'siswa' && st != 'lulus' && st != 'nonaktif';
            }).length;

            return StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('attendance_records')
                  .orderBy('waktu_absen', descending: true)
                  .limit(50)
                  .snapshots(),
              builder: (context, attendanceSnapshot) {
                final attendanceDocs = attendanceSnapshot.data?.docs ?? [];
                final DateTime now = DateTime.now();

                int hadirToday = 0;
                int totalRecordsToday = 0;
                int totalHadirAll = 0;

                for (final doc in attendanceDocs) {
                  final data = doc.data() as Map<String, dynamic>;
                  final String status =
                      (data['status'] ?? 'Hadir').toString().trim();
                  final Timestamp? ts = data['waktu_absen'] as Timestamp?;
                  if (status == 'Hadir') {
                    totalHadirAll++;
                  }
                  if (ts != null) {
                    final DateTime dt = ts.toDate();
                    if (dt.year == now.year &&
                        dt.month == now.month &&
                        dt.day == now.day) {
                      totalRecordsToday++;
                      if (status == 'Hadir') {
                        hadirToday++;
                      }
                    }
                  }
                }

                double presensiPct = 0.0;
                String trendBadgeText = '0 Hadir';

                if (totalRecordsToday > 0) {
                  final int denom =
                      totalSiswa > 0 ? totalSiswa : totalRecordsToday;
                  presensiPct =
                      ((hadirToday / denom) * 100.0).clamp(0.0, 100.0);
                  trendBadgeText = '↑ $hadirToday Hadir';
                } else if (attendanceDocs.isNotEmpty) {
                  presensiPct =
                      ((totalHadirAll / attendanceDocs.length) * 100.0)
                          .clamp(0.0, 100.0);
                  trendBadgeText = '↑ $totalHadirAll Tercatat';
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // BAGIAN 1: KARTU SAPAAN ADMIN
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF1E5AA8),
                                    Color(0xFF0B2454),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: const Icon(
                                Icons.person_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Halo, $adminName 👋',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0B2454),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Kelola sistem dengan bijak.',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // BAGIAN 2: KARTU PRESENSI HARI INI + STATUS SISTEM RINGKAS
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18.0),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF0B2454),
                              Color(0xFF1769D2),
                            ],
                            begin: Alignment.bottomLeft,
                            end: Alignment.topRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.event_available_rounded,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Flexible(
                                        child: Text(
                                          'Presensi Hari Ini',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        '${presensiPct.toStringAsFixed(1)}%',
                                        style: const TextStyle(
                                          fontSize: 30,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.white,
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF19B77A)
                                              .withValues(alpha: 0.22),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        child: Text(
                                          trendBadgeText,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF6EE7B7),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              height: 60,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _buildMiniBar(20, 0.35),
                                  const SizedBox(width: 5),
                                  _buildMiniBar(32, 0.5),
                                  const SizedBox(width: 5),
                                  _buildMiniBar(44, 0.7),
                                  const SizedBox(width: 5),
                                  _buildMiniBar(56, 0.95),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // INDIKATOR STATUS SISTEM RINGKAS (1 BARIS)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F8F0),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF19B77A)
                                .withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFF19B77A),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sistem normal • Sinkronisasi terakhir: ${_formatSyncNow()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // BAGIAN 3: MENU CEPAT (GRID 2x2: KELOLA KELAS, KELOLA JADWAL, PENGATURAN SISTEM, LAPORAN KENDALA)
                      const Text(
                        'Menu Cepat',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0B2454),
                        ),
                      ),
                      const SizedBox(height: 10),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _buildQuickMenuCard(
                                icon: Icons.class_rounded,
                                title: 'Kelola Kelas',
                                subtitle: 'Atur daftar kelas & wali kelas',
                                onTap: () {
                                  Navigator.of(context, rootNavigator: true)
                                      .push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const AdminClassesScreen(),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildQuickMenuCard(
                                icon: Icons.calendar_month_rounded,
                                title: 'Kelola Jadwal',
                                subtitle: 'Atur jadwal pelajaran kelas',
                                onTap: () {
                                  Navigator.of(context, rootNavigator: true)
                                      .push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const AdminSchedulesScreen(),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _buildQuickMenuCard(
                                icon: Icons.tune_rounded,
                                title: 'Pengaturan Sistem',
                                subtitle: 'Atur radius GPS & batas perangkat',
                                onTap: () {
                                  Navigator.of(context, rootNavigator: true)
                                      .push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const SecuritySettingsScreen(),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildIssueReportsQuickCard(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // BAGIAN 4: AKTIVITAS TERBARU (Data Real-Time dari Firestore)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Aktivitas Terbaru',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0B2454),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => onNavigateTab(3),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Lihat Semua',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1769D2),
                                    ),
                                  ),
                                  SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: Color(0xFF1769D2),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildRecentActivitiesStream(attendanceDocs),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildRecentActivitiesStream(
    List<QueryDocumentSnapshot> attendanceDocs,
  ) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('audit_logs')
          .orderBy('timestamp', descending: true)
          .limit(5)
          .snapshots(),
      builder: (context, auditSnapshot) {
        final List<Map<String, dynamic>> combined = [];

        if (auditSnapshot.hasData && auditSnapshot.data!.docs.isNotEmpty) {
          for (final doc in auditSnapshot.data!.docs) {
            final data = doc.data() as Map<String, dynamic>;
            final String actionText =
                (data['action'] ?? 'Aktivitas Sistem').toString();
            final String actionLower = actionText.toLowerCase();
            final String category =
                (data['category'] ?? 'Sistem').toString().toLowerCase();

            IconData icon = Icons.history_rounded;
            Color color = const Color(0xFF1769D2);

            if (actionLower.contains('pengaturan') ||
                actionLower.contains('keamanan sistem')) {
              icon = Icons.tune_rounded;
              color = const Color(0xFF0B2454);
            } else if (actionLower.contains('kelas')) {
              icon = Icons.class_rounded;
              color = const Color(0xFF1769D2);
            } else if (actionLower.contains('jadwal')) {
              icon = Icons.calendar_today_rounded;
              color = const Color(0xFF0284C7);
            } else if (actionLower.contains('perangkat') ||
                actionLower.contains('tautan') ||
                category.contains('perangkat')) {
              icon = Icons.devices_rounded;
              color = const Color(0xFF7C3AED);
            } else if (actionLower.contains('menghapus akun') ||
                actionLower.contains('membersihkan akun')) {
              icon = Icons.person_remove_rounded;
              color = const Color(0xFFDC2626);
            } else if (actionLower.contains('tambah') ||
                actionLower.contains('pengguna baru')) {
              icon = Icons.person_add_alt_1_rounded;
              color = const Color(0xFF1769D2);
            } else if (actionLower.contains('lulus') ||
                actionLower.contains('nonaktif') ||
                actionLower.contains('memperbarui data')) {
              icon = Icons.manage_accounts_rounded;
              color = const Color(0xFFF59E0B);
            } else if (actionLower.contains('menyelesaikan laporan')) {
              icon = Icons.task_alt_rounded;
              color = const Color(0xFF19B77A);
            } else if (actionLower.contains('laporan') ||
                category.contains('keamanan')) {
              icon = Icons.report_problem_outlined;
              color = const Color(0xFFF59E0B);
            } else if (category.contains('login') ||
                category.contains('masuk')) {
              icon = Icons.check_circle_rounded;
              color = const Color(0xFF19B77A);
            }

            combined.add({
              'title': actionText,
              'subtitle':
                  'oleh ${data['actor_name'] ?? 'Admin'} • ${_formatRelativeOrTime(data['timestamp'] as Timestamp?)}',
              'icon': icon,
              'color': color,
            });
          }
        }

        // Tambahkan juga aktivitas presensi siswa terbaru dari Firestore jika belum mencapai 3 item
        for (final doc in attendanceDocs) {
          if (combined.length >= 3) break;
          final data = doc.data() as Map<String, dynamic>;
          final String nama =
              (data['nama_lengkap'] ?? data['nama'] ?? 'Siswa').toString();
          final String status = (data['status'] ?? 'Hadir').toString();
          combined.add({
            'title': 'Presensi tercatat ($status)',
            'subtitle':
                'oleh $nama • ${_formatRelativeOrTime(data['waktu_absen'] as Timestamp?)}',
            'icon': Icons.check_circle_rounded,
            'color': const Color(0xFF19B77A),
          });
        }

        if (combined.isEmpty) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Center(
              child: Text(
                'Belum ada aktivitas terbaru yang tercatat di sistem.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          );
        }

        return Column(
          children: combined.take(3).map((item) {
            final Color c = item['color'] as Color;
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: c.withValues(alpha: 0.12),
                    child: Icon(
                      item['icon'] as IconData,
                      color: c,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['title'].toString(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0B2454),
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item['subtitle'].toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildIssueReportsQuickCard(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('issue_reports')
          .limit(50)
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? const [];
        final int pendingCount = docs.where((d) {
          final String st = (d.data()['status'] ?? 'Menunggu')
              .toString()
              .trim()
              .toLowerCase();
          return st != 'selesai' &&
              st != 'resolved' &&
              st != 'closed' &&
              st != 'ditutup';
        }).length;

        final bool hasPending = pendingCount > 0;

        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AdminIssueReportsScreen(),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasPending
                      ? const Color(0xFFFECACA)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: hasPending
                              ? const Color(0xFFFEF2F2)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(
                          Icons.report_problem_outlined,
                          color: hasPending
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF1769D2),
                          size: 20,
                        ),
                      ),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: hasPending
                                ? const Color(0xFFFEE2E2)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$pendingCount Baru',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: hasPending
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Laporan Kendala',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0B2454),
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Tinjau laporan guru & siswa',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuickMenuCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2FF),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      icon,
                      color: const Color(0xFF1769D2),
                      size: 20,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 19,
                    color: Color(0xFF1769D2),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0B2454),
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniBar(double height, double opacity) {
    return Container(
      width: 9,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
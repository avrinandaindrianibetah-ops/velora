import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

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

class AdminActivityScreen extends StatefulWidget {
  const AdminActivityScreen({super.key});

  @override
  State<AdminActivityScreen> createState() => _AdminActivityScreenState();
}

class _AdminActivityScreenState extends State<AdminActivityScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);

  String _selectedFilter = 'Semua';
  static const List<String> _filters = <String>[
    'Semua',
    'Sesi',
    'Kelola Data',
    'Perangkat',
    'Keamanan',
    'Hapus',
    'Masuk',
  ];

  String _formatDateTimeWita(DateTime date) {
    const List<String> months = <String>[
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
    final String day = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    final int year = date.year;
    final String hour = date.hour.toString().padLeft(2, '0');
    final String minute = date.minute.toString().padLeft(2, '0');
    return '$day $month $year • $hour:$minute WITA';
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
    if (cat == 'login' || cat == 'masuk' || act.startsWith('masuk')) {
      return 'Masuk';
    }
    if (cat == 'keamanan' ||
        badge == 'keamanan' ||
        badge == 'kendala' ||
        badge == 'sistem' ||
        act.contains('keamanan') ||
        act.contains('pengaturan sistem') ||
        act.contains('laporan') ||
        act.contains('pelanggaran')) {
      return 'Keamanan';
    }
    return 'Kelola Data';
  }

  bool _matchesSelectedFilter(Map<String, dynamic> entry) {
    if (_selectedFilter == 'Semua') return true;
    final String primaryCat = (entry['primaryCategory'] ?? '').toString();
    if (primaryCat == _selectedFilter) return true;

    final String rawCat =
        (entry['rawCategory'] ?? '').toString().toLowerCase().trim();
    final String badge = (entry['badge'] ?? '').toString().toLowerCase().trim();
    final String act = (entry['action'] ?? '').toString().toLowerCase().trim();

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
      case 'Keamanan':
        return rawCat == 'keamanan' ||
            badge == 'keamanan' ||
            badge == 'kendala' ||
            badge == 'sistem' ||
            act.contains('laporan') ||
            act.contains('pengaturan') ||
            act.contains('pelanggaran');
      case 'Masuk':
        return rawCat == 'login' ||
            rawCat == 'masuk' ||
            act.startsWith('masuk');
      case 'Kelola Data':
        return rawCat == 'kelola data' && primaryCat != 'Sesi';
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
        icon: Icons.fact_check_rounded,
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
    if (actionLower.contains('pengaturan') ||
        actionLower.contains('keamanan sistem')) {
      return const _ActivityStyle(
        icon: Icons.tune_rounded,
        color: _navyDark,
        bgColor: Color(0xFFEAF2FF),
      );
    }
    if (actionLower.contains('kelas')) {
      return const _ActivityStyle(
        icon: Icons.class_rounded,
        color: _brightBlue,
        bgColor: Color(0xFFEAF2FF),
      );
    }
    if (actionLower.contains('jadwal')) {
      return const _ActivityStyle(
        icon: Icons.calendar_today_rounded,
        color: Color(0xFF0284C7),
        bgColor: Color(0xFFE0F2FE),
      );
    }
    if (primaryCategory == 'Perangkat' ||
        actionLower.contains('perangkat') ||
        actionLower.contains('tautan')) {
      return const _ActivityStyle(
        icon: Icons.devices_rounded,
        color: Color(0xFF7C3AED),
        bgColor: Color(0xFFF3E8FF),
      );
    }
    if (actionLower.contains('tambah') ||
        actionLower.contains('pengguna baru')) {
      return const _ActivityStyle(
        icon: Icons.person_add_alt_1_rounded,
        color: _brightBlue,
        bgColor: Color(0xFFEAF2FF),
      );
    }
    if (actionLower.contains('menyelesaikan laporan')) {
      return const _ActivityStyle(
        icon: Icons.task_alt_rounded,
        color: Color(0xFF19B77A),
        bgColor: Color(0xFFE1F7EE),
      );
    }
    if (actionLower.contains('laporan')) {
      return const _ActivityStyle(
        icon: Icons.report_problem_outlined,
        color: Color(0xFFF59E0B),
        bgColor: Color(0xFFFFF3E0),
      );
    }
    if (primaryCategory == 'Masuk') {
      return const _ActivityStyle(
        icon: Icons.check_circle_rounded,
        color: Color(0xFF19B77A),
        bgColor: Color(0xFFE1F7EE),
      );
    }
    if (primaryCategory == 'Keamanan') {
      return const _ActivityStyle(
        icon: Icons.shield_outlined,
        color: Color(0xFFF59E0B),
        bgColor: Color(0xFFFFF3E0),
      );
    }
    return const _ActivityStyle(
      icon: Icons.edit_note_rounded,
      color: _brightBlue,
      bgColor: Color(0xFFEAF2FF),
    );
  }

  void _showActivityDetailSheet(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final String action = (item['action'] ?? 'Aktivitas Sistem').toString();
    final String actor = (item['actor'] ?? 'Admin').toString();
    final String actorRole = (item['actorRole'] ?? '').toString().trim();
    final String timeStr = (item['timeStr'] ?? '-').toString();
    final String primaryCategory =
        (item['primaryCategory'] ?? 'Kelola Data').toString();
    final String badge = (item['badge'] ?? primaryCategory).toString();
    final Map<String, String> extras =
        (item['extras'] as Map<String, String>?) ?? const <String, String>{};
    final _ActivityStyle style = _resolveStyle(
      action: action,
      primaryCategory: primaryCategory,
    );

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: style.bgColor,
                      child: Icon(style.icon, color: style.color, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Detail Aktivitas',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: style.bgColor,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  primaryCategory,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: style.color,
                                  ),
                                ),
                              ),
                              if (badge.toLowerCase() !=
                                  primaryCategory.toLowerCase())
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    badge,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _bgSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Keterangan Aktivitas',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        action,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: _navyDark,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      _buildDetailInfoRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Pelaku',
                        value: actorRole.isNotEmpty
                            ? '$actor ($actorRole)'
                            : actor,
                      ),
                      const Divider(height: 18, color: Color(0xFFF1F5F9)),
                      _buildDetailInfoRow(
                        icon: Icons.schedule_rounded,
                        label: 'Waktu Tercatat',
                        value: timeStr,
                      ),
                      for (final MapEntry<String, String> extra
                          in extras.entries) ...[
                        const Divider(height: 18, color: Color(0xFFF1F5F9)),
                        _buildDetailInfoRow(
                          icon: Icons.info_outline_rounded,
                          label: extra.key,
                          value: extra.value,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _navyDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text(
                      'Tutup',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  Widget _buildDetailInfoRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: _brightBlue),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _navyDark,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    return Container(
      color: _bgSoft,
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. FILTER KATEGORI AKTIVITAS INTERAKTIF (7 CHIP LENGKAP)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filters.map((filter) {
                final bool isSelected = _selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter),
                    selected: isSelected,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _selectedFilter = filter),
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
                        color: isSelected
                            ? _navyDark
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // 2. DAFTAR TIMELINE AKTIVITAS REAL-TIME DARI FIRESTORE
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('audit_logs')
                  .orderBy('timestamp', descending: true)
                  .limit(50)
                  .snapshots(),
              builder: (context, auditSnapshot) {
                return StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('audit_trail')
                      .orderBy('waktu', descending: true)
                      .limit(20)
                      .snapshots(),
                  builder: (context, trailSnapshot) {
                    if (auditSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: _navyDark),
                      );
                    }

                    final List<Map<String, dynamic>> allEntries =
                        <Map<String, dynamic>>[];

                    // 1. Muat log dari koleksi audit_logs
                    final auditDocs = auditSnapshot.data?.docs ?? [];
                    for (final doc in auditDocs) {
                      final Map<String, dynamic> data =
                          doc.data() as Map<String, dynamic>;
                      final String action =
                          (data['action'] ?? 'Aktivitas Sistem').toString();
                      final String rawCategory =
                          (data['category'] ?? 'Kelola Data').toString();
                      final String rawBadge = (data['badge'] ?? '').toString();
                      final String primaryCategory = _resolvePrimaryCategory(
                        rawCategory: rawCategory,
                        rawBadge: rawBadge,
                        action: action,
                      );
                      final String badge = rawBadge.trim().isNotEmpty
                          ? rawBadge.trim()
                          : primaryCategory;
                      final DateTime dt = _extractDateTime(data['timestamp']);

                      final Map<String, String> extras = <String, String>{};
                      final String kelas =
                          (data['kelas'] ?? '').toString().trim();
                      final String mapel = (data['mataPelajaran'] ??
                              data['mapel'] ??
                              '')
                          .toString()
                          .trim();
                      final String pertemuan =
                          (data['pertemuan'] ?? data['pertemuanKe'] ?? '')
                              .toString()
                              .trim();
                      final String deviceName = (data['device_name'] ??
                              data['nama_perangkat'] ??
                              '')
                          .toString()
                          .trim();
                      final String nisnNip =
                          (data['nisn_nip'] ?? '').toString().trim();

                      if (kelas.isNotEmpty && kelas != '-') {
                        extras['Kelas'] = kelas;
                      }
                      if (mapel.isNotEmpty && mapel != '-') {
                        extras['Mata Pelajaran'] = mapel;
                      }
                      if (pertemuan.isNotEmpty && pertemuan != '0') {
                        extras['Pertemuan'] = 'Pertemuan $pertemuan';
                      }
                      if (deviceName.isNotEmpty && deviceName != '-') {
                        extras['Perangkat'] = deviceName;
                      }
                      if (nisnNip.isNotEmpty && nisnNip != '-') {
                        extras['NISN / NIP'] = nisnNip;
                      }

                      final String inferredRole =
                          (data['actor_role'] ?? '').toString().trim().isNotEmpty
                              ? data['actor_role'].toString().trim()
                              : (primaryCategory == 'Sesi'
                                  ? 'Guru'
                                  : (data['actor_name'] ?? '')
                                              .toString()
                                              .toLowerCase() ==
                                          'sistem'
                                      ? 'Sistem'
                                      : 'Administrator');

                      allEntries.add(<String, dynamic>{
                        'action': action,
                        'actor': (data['actor_name'] ?? 'Admin').toString(),
                        'actorRole': inferredRole,
                        'sortTime': dt,
                        'timeStr': _formatDateTimeWita(dt),
                        'rawCategory': rawCategory,
                        'primaryCategory': primaryCategory,
                        'badge': badge,
                        'extras': extras,
                      });
                    }

                    // 2. Muat log keamanan perangkat dari koleksi audit_trail
                    final trailDocs = trailSnapshot.data?.docs ?? [];
                    for (final doc in trailDocs) {
                      final Map<String, dynamic> data =
                          doc.data() as Map<String, dynamic>;
                      final DateTime dt = _extractDateTime(data['waktu']);
                      final Map<String, String> extras = <String, String>{};
                      final String devTry =
                          (data['nama_perangkat_percobaan'] ?? '')
                              .toString()
                              .trim();
                      final String uuidTry =
                          (data['uuid_percobaan'] ?? '').toString().trim();
                      final String uuidReg =
                          (data['uuid_terdaftar'] ?? '').toString().trim();
                      if (devTry.isNotEmpty) {
                        extras['Perangkat Percobaan'] = devTry;
                      }
                      if (uuidTry.isNotEmpty) {
                        extras['ID Perangkat Percobaan'] = uuidTry;
                      }
                      if (uuidReg.isNotEmpty) {
                        extras['Perangkat Terdaftar'] = uuidReg;
                      }

                      allEntries.add(<String, dynamic>{
                        'action': (data['jenis_pelanggaran'] ??
                                'Peringatan Keamanan Perangkat')
                            .toString(),
                        'actor':
                            (data['identifier'] ?? 'Pengguna').toString(),
                        'actorRole': 'Siswa',
                        'sortTime': dt,
                        'timeStr': _formatDateTimeWita(dt),
                        'rawCategory': 'Keamanan',
                        'primaryCategory': 'Keamanan',
                        'badge': 'Keamanan',
                        'extras': extras,
                      });
                    }

                    // 3. Tambahkan informasi sesi login aktif Admin saat ini
                    if (currentUser != null) {
                      final DateTime lastSignIn =
                          currentUser.metadata.lastSignInTime ?? DateTime.now();
                      final String actorEmailName =
                          currentUser.email?.split('@').first ?? 'Admin';
                      final String displayActor = actorEmailName.isNotEmpty
                          ? actorEmailName[0].toUpperCase() +
                              actorEmailName.substring(1)
                          : 'Admin';
                      allEntries.add(<String, dynamic>{
                        'action': 'Masuk Administrator',
                        'actor': displayActor,
                        'actorRole': 'Administrator',
                        'sortTime': lastSignIn,
                        'timeStr': _formatDateTimeWita(lastSignIn),
                        'rawCategory': 'Masuk',
                        'primaryCategory': 'Masuk',
                        'badge': 'Sukses',
                        'extras': <String, String>{
                          if ((currentUser.email ?? '').isNotEmpty)
                            'Email': currentUser.email!,
                        },
                      });
                    }

                    allEntries.sort((a, b) {
                      final DateTime dtA = a['sortTime'] as DateTime;
                      final DateTime dtB = b['sortTime'] as DateTime;
                      return dtB.compareTo(dtA);
                    });

                    final List<Map<String, dynamic>> filteredEntries =
                        allEntries.where(_matchesSelectedFilter).toList();

                    if (filteredEntries.isEmpty) {
                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.history_rounded,
                              size: 44,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Belum ada riwayat aktivitas pada kategori ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _navyDark,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: filteredEntries.length,
                      itemBuilder: (context, index) {
                        final Map<String, dynamic> item =
                            filteredEntries[index];
                        return _buildTimelineItem(
                          context: context,
                          item: item,
                          isLast: index == filteredEntries.length - 1,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineItem({
    required BuildContext context,
    required Map<String, dynamic> item,
    required bool isLast,
  }) {
    final String action = (item['action'] ?? 'Aktivitas Sistem').toString();
    final String actor = (item['actor'] ?? 'Admin').toString();
    final String timeStr = (item['timeStr'] ?? '-').toString();
    final String primaryCategory =
        (item['primaryCategory'] ?? 'Kelola Data').toString();
    final String badge = (item['badge'] ?? primaryCategory).toString();

    final _ActivityStyle style = _resolveStyle(
      action: action,
      primaryCategory: primaryCategory,
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Garis Timeline Kiri
          Column(
            children: [
              Container(
                width: 11,
                height: 11,
                margin: const EdgeInsets.only(top: 22),
                decoration: BoxDecoration(
                  color: style.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: style.bgColor, width: 2.5),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: const Color(0xFFCBD5E1),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),

          // Kartu Konten Timeline Interaktif
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _showActivityDetailSheet(context, item),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: style.bgColor,
                          child: Icon(style.icon, color: style.color, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      action,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: _navyDark,
                                        height: 1.25,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: style.bgColor,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      badge,
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: style.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                actor,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF475569),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.schedule_rounded,
                                    size: 12,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      timeStr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: Color(0xFF94A3B8),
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
            ),
          ),
        ],
      ),
    );
  }
}

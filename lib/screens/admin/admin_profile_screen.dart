import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../widgets/common/profile_shared_widgets.dart';

class AdminProfileScreen extends StatelessWidget {
  const AdminProfileScreen({super.key});

  String _formatDateOnly(DateTime? dt) {
    if (dt == null) return '-';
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
    return '$d $m ${dt.year}';
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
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
    return '$d $m ${dt.year} • $h:$min WITA';
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String uid = currentUser?.uid ?? '';

    return Container(
      color: ProfileSharedWidgets.bgSoft,
      child: StreamBuilder<DocumentSnapshot>(
        stream: uid.isNotEmpty
            ? FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .snapshots()
            : null,
        builder: (context, snapshot) {
          final Map<String, dynamic> data =
              snapshot.data?.data() as Map<String, dynamic>? ?? {};
          final String rawNama =
              (data['nama_lengkap'] ?? '').toString().trim();
          final String fallbackEmailName =
              currentUser?.email?.split('@').first ?? 'Admin';
          final String nama =
              rawNama.isNotEmpty && !rawNama.contains('@')
                  ? rawNama
                  : (fallbackEmailName.isNotEmpty
                      ? fallbackEmailName[0].toUpperCase() +
                          fallbackEmailName.substring(1)
                      : 'Admin VELORA');
          final String email =
              (data['email'] ?? currentUser?.email ?? '-').toString().trim();
          final String idAdmin =
              (data['nisn_nip'] ?? data['nis_nip'] ?? 'ADMIN-SMAN2-01')
                  .toString()
                  .trim();

          final String joinedDate =
              _formatDateOnly(currentUser?.metadata.creationTime);
          final String lastLoginDate =
              _formatDateTime(currentUser?.metadata.lastSignInTime);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // KARTU 1: IDENTITAS UTAMA
                ProfileSharedWidgets.buildIdentityCard(
                  namaLengkap: nama,
                  roleLabel: 'Administrator',
                  roleIcon: Icons.admin_panel_settings_rounded,
                  roleBadgeBg: const Color(0xFFF3E8FF),
                  roleBadgeTextColor: const Color(0xFF7C3AED),
                  idLine: 'ID Admin: $idAdmin',
                ),
                const SizedBox(height: 14),

                // KARTU 2: INFORMASI AKUN
                ProfileSharedWidgets.buildAccountInfoCard(
                  rows: [
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.badge_outlined,
                      label: 'ID Admin',
                      value: idAdmin.isNotEmpty ? idAdmin : '-',
                      isNumericOrCode: true,
                    ),
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: email.isNotEmpty ? email : '-',
                    ),
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Bergabung Sejak',
                      value: joinedDate,
                      isNumericOrCode: true,
                    ),
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.access_time_rounded,
                      label: 'Masuk Terakhir',
                      value: lastLoginDate,
                      isNumericOrCode: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ProfileSharedWidgets.buildCopyrightFooter(),
              ],
            ),
          );
        },
      ),
    );
  }
}

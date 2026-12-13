import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/velora_responsive_containers.dart';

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
    final DateTime wita = dt.toUtc().add(const Duration(hours: 8));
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
    final String d = wita.day.toString().padLeft(2, '0');
    final String m = months[wita.month - 1];
    final String h = wita.hour.toString().padLeft(2, '0');
    final String min = wita.minute.toString().padLeft(2, '0');
    return '$d $m ${wita.year} • $h:$min WITA';
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String uid = currentUser?.uid ?? '';

    return Container(
      color: AppColors.background,
      child: ResponsivePageContainer(
        type: ResponsivePageWidth.form,
        maxWidthOverride: 780,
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
            final String fallbackEmailName =
                currentUser?.email?.split('@').first ?? 'Administrator';
            final String fallbackDisplay = fallbackEmailName.isNotEmpty
                ? fallbackEmailName[0].toUpperCase() +
                    fallbackEmailName.substring(1)
                : 'Administrator';
            final String nama = UserFieldHelper.extractDisplayName(
              data,
              fallback: fallbackDisplay,
            );
            final String email =
                (data['email'] ?? currentUser?.email ?? '-').toString().trim();
            final String roleRaw =
                (data['role'] ?? 'admin').toString().trim().toLowerCase();
            final bool isOperator = roleRaw == 'operator';
            final String roleLabel =
                isOperator ? 'Operator Sekolah' : 'Administrator';
            final String idAdmin = UserFieldHelper.extractIdentifier(
              data,
              fallback: '-',
            );

            final String joinedDate =
                _formatDateOnly(currentUser?.metadata.creationTime);
            final String lastLoginDate =
                _formatDateTime(currentUser?.metadata.lastSignInTime);

            final bool isDesktop = ResponsiveLayout.isDesktop(context);

            final Widget headerBanner = ProfileSharedWidgets.buildIdentityCard(
              namaLengkap: nama,
              roleLabel: roleLabel,
              roleIcon: Icons.admin_panel_settings_outlined,
              roleBadgeBg: const Color(0xFFE8F1FD),
              roleBadgeTextColor: const Color(0xFF1554B5),
              idLine: '${isOperator ? 'ID Operator' : 'ID Admin'}: $idAdmin',
            );

            final Widget infoCard = ProfileSharedWidgets.buildAccountInfoCard(
              title: 'Informasi Pribadi & Akun',
              subtitle: 'Identitas resmi pengelola sistem absensi sekolah',
              rows: [
                ProfileSharedWidgets.buildInfoRow(
                  icon: Icons.badge_outlined,
                  label: isOperator ? 'ID Operator' : 'ID Admin',
                  value: idAdmin.isNotEmpty ? idAdmin : '-',
                  isNumericOrCode: true,
                ),
                ProfileSharedWidgets.buildInfoRow(
                  icon: Icons.email_outlined,
                  label: 'Email Terdaftar',
                  value: email.isNotEmpty ? email : '-',
                ),
                ProfileSharedWidgets.buildInfoRow(
                  icon: Icons.verified_user_outlined,
                  label: 'Hak Akses',
                  value: isOperator
                      ? 'Operator Data & Monitoring'
                      : 'Administrator Penuh',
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
            );

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveLayout.horizontalPadding(context),
                vertical: isDesktop ? 28 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  headerBanner,
                  const SizedBox(height: 18),
                  infoCard,
                  ProfileSharedWidgets.buildCopyrightFooter(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

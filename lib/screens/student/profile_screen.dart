import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class ProfileScreen extends StatefulWidget {
  final bool? isTeacher;
  final bool? isAdmin;

  const ProfileScreen({super.key, this.isTeacher, this.isAdmin});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _formatKelasDisplay(String rawKelas) {
    final String cleaned = rawKelas.trim();
    if (cleaned.isEmpty || cleaned == '-') return '-';
    if (cleaned.toLowerCase().startsWith('kelas ')) {
      return cleaned;
    }
    return 'Kelas $cleaned';
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String uid = currentUser?.uid ?? '';
    final String authEmail = currentUser?.email ?? '-';

    return Container(
      color: AppColors.background,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: uid.isNotEmpty
            ? FirebaseFirestore.instance.collection('users').doc(uid).snapshots()
            : null,
        builder: (context, snapshot) {
          final Map<String, dynamic> rawData =
              snapshot.data?.data() ?? const <String, dynamic>{};
          final String namaLengkap = UserFieldHelper.extractDisplayName(
            rawData,
            fallback: currentUser?.displayName ?? 'Siswa SMA Negeri 2 Tondano',
          );
          final String nisn = UserFieldHelper.extractIdentifier(
            rawData,
            fallback: '-',
          );
          final String rawKelas = (rawData['kelas'] ??
                  rawData['className'] ??
                  rawData['class'] ??
                  '-')
              .toString()
              .trim();
          final String tahunAjaran = AcademicYearHelper.normalizeAcademicYear(
            (rawData['tahun_ajaran'] ?? '').toString().trim(),
          );
          final String rawSemester =
              (rawData['semester'] ?? 'Ganjil').toString().trim();
          final String semester = rawSemester.isNotEmpty
              ? rawSemester.replaceFirst(
                  RegExp(r'^semester\s+', caseSensitive: false),
                  '',
                )
              : 'Ganjil';
          final String email =
              (rawData['email'] ?? authEmail).toString().trim();
          final String kelasLabel = _formatKelasDisplay(rawKelas);

          final bool isDesktop = ResponsiveLayout.isDesktop(context);
          final Widget headerBanner = ProfileSharedWidgets.buildIdentityCard(
            namaLengkap: namaLengkap,
            roleLabel: 'Siswa',
            roleIcon: Icons.school_outlined,
            roleBadgeBg: const Color(0xFFE0F2FE),
            roleBadgeTextColor: const Color(0xFF0369A1),
            secondaryBadgeLabel: kelasLabel != '-' ? kelasLabel : null,
            secondaryBadgeIcon: Icons.class_outlined,
            secondaryBadgeBg: const Color(0xFFE8F1FD),
            secondaryBadgeTextColor: const Color(0xFF1554B5),
            idLine: 'NISN: $nisn',
          );

          final Widget infoCard = ProfileSharedWidgets.buildAccountInfoCard(
            title: 'Informasi Pribadi & Akademik',
            subtitle: 'Identitas peserta didik terdaftar di SMA Negeri 2 Tondano',
            rows: [
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.badge_outlined,
                label: 'NISN',
                value: nisn,
                isNumericOrCode: true,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.groups_outlined,
                label: 'Rombongan Belajar',
                value: kelasLabel,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.calendar_today_outlined,
                label: 'Tahun Ajaran',
                value: tahunAjaran,
                isNumericOrCode: true,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.date_range_outlined,
                label: 'Semester',
                value: semester,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.email_outlined,
                label: 'Email Terdaftar',
                value: email,
              ),
            ],
          );

          return ResponsivePageContainer(
            type: ResponsivePageWidth.form,
            maxWidthOverride: 780,
            child: SingleChildScrollView(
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
            ),
          );
        },
      ),
    );
  }
}

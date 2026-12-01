import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../widgets/common/profile_shared_widgets.dart';

class ProfileScreen extends StatefulWidget {
  final bool? isTeacher;
  final bool? isAdmin;

  const ProfileScreen({super.key, this.isTeacher, this.isAdmin});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _formatCleanName(String rawName, String email, String fallback) {
    String source = rawName.trim();
    if (source.isEmpty || source.contains('@')) {
      source = email.isNotEmpty ? email.split('@').first : fallback;
    }
    final String spaced = source.replaceAll('.', ' ').replaceAll('_', ' ');
    final String formatted = spaced
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
    return formatted.isNotEmpty ? formatted : fallback;
  }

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
      color: ProfileSharedWidgets.bgSoft,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: uid.isNotEmpty
            ? FirebaseFirestore.instance.collection('users').doc(uid).snapshots()
            : null,
        builder: (context, snapshot) {
          String rawNama = currentUser?.displayName ?? '';
          String nisn = '-';
          String rawKelas = '-';
          String tahunAjaran = AcademicYearHelper.getCurrentAcademicYear();
          String semester = 'Ganjil';
          String email = authEmail;

          if (snapshot.hasData && snapshot.data!.exists) {
            final Map<String, dynamic>? rawData = snapshot.data!.data();
            if (rawData != null) {
              final String dbNama =
                  (rawData['nama_lengkap'] ?? rawData['nama'] ?? '')
                      .toString()
                      .trim();
              final String dbId = (rawData['nisn_nip'] ??
                      rawData['nis_nip'] ??
                      rawData['nisn'] ??
                      '')
                  .toString()
                  .trim();
              final String dbKelas = (rawData['kelas'] ??
                      rawData['className'] ??
                      rawData['class'] ??
                      '')
                  .toString()
                  .trim();
              final String dbTahunAjaran =
                  (rawData['tahun_ajaran'] ?? '').toString().trim();
              final String dbSemester =
                  (rawData['semester'] ?? '').toString().trim();
              final String dbEmail = (rawData['email'] ?? '').toString().trim();

              if (dbNama.isNotEmpty) rawNama = dbNama;
              if (dbId.isNotEmpty) nisn = dbId;
              if (dbKelas.isNotEmpty) rawKelas = dbKelas;
              tahunAjaran =
                  AcademicYearHelper.normalizeAcademicYear(dbTahunAjaran);
              if (dbSemester.isNotEmpty) {
                semester = dbSemester.replaceFirst(
                  RegExp(r'^semester\s+', caseSensitive: false),
                  '',
                );
              }
              if (dbEmail.isNotEmpty) email = dbEmail;
            }
          }

          final String namaLengkap = _formatCleanName(
            rawNama,
            authEmail,
            'Siswa SMA Negeri 2 Tondano',
          );
          final String kelasLabel = _formatKelasDisplay(rawKelas);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // KARTU 1: IDENTITAS UTAMA SISWA
                ProfileSharedWidgets.buildIdentityCard(
                  namaLengkap: namaLengkap,
                  roleLabel: 'Siswa',
                  roleIcon: Icons.school_rounded,
                  roleBadgeBg: const Color(0xFFEAF2FF),
                  roleBadgeTextColor: ProfileSharedWidgets.brightBlue,
                  idLine: kelasLabel != '-'
                      ? 'NISN: $nisn • $kelasLabel'
                      : 'NISN: $nisn',
                ),
                const SizedBox(height: 14),

                // KARTU 2: INFORMASI AKUN SISWA (Tanpa Jurusan & Tanpa Perangkat)
                ProfileSharedWidgets.buildAccountInfoCard(
                  rows: [
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.badge_outlined,
                      label: 'NISN',
                      value: nisn,
                      isNumericOrCode: true,
                    ),
                    ProfileSharedWidgets.buildInfoRow(
                      icon: Icons.groups_rounded,
                      label: 'Kelas',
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
                      label: 'Email',
                      value: email,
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

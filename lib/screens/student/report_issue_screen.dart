import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class ReportIssueScreen extends StatefulWidget {
  final String role;
  final String? uid;
  final String? nama;
  final String? idNumber;
  final String? extraInfo;

  const ReportIssueScreen({
    super.key,
    required this.role,
    this.uid,
    this.nama,
    this.idNumber,
    this.extraInfo,
  });

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);
  static const Color _amberWaiting = Color(0xFFD97706);

  static const List<String> _guruCategories = <String>[
    'Jadwal & Kelas Mengajar',
    'Sesi Presensi',
    'Rekap & Ekspor Data',
    'Akun & Aplikasi',
    'Lainnya',
  ];

  static const List<String> _siswaCategories = <String>[
    'GPS / Lokasi',
    'Kamera Presensi',
    'Jadwal / Sesi',
    'Akun & Perangkat',
    'Lainnya',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _descCtrl = TextEditingController();

  late String _selectedCategory;
  bool _isSubmitting = false;
  AutovalidateMode _autoValidateMode = AutovalidateMode.disabled;

  String _resolvedUid = '';
  String _resolvedNama = '';
  String _resolvedIdNumber = '';
  String _resolvedExtraInfo = '';

  String get _normalizedRole {
    final String r = widget.role.toLowerCase().trim();
    if (r == 'guru' ||
        r == 'ortu' ||
        r == 'admin' ||
        r == 'operator' ||
        r == 'kepsek' ||
        r == 'wakasek') {
      return r;
    }
    return 'siswa';
  }

  bool get _isGuru => _normalizedRole == 'guru';

  String get _roleLabel {
    switch (_normalizedRole) {
      case 'guru':
        return 'Guru';
      case 'ortu':
        return 'Orang Tua';
      case 'admin':
        return 'Administrator';
      case 'operator':
        return 'Operator';
      case 'kepsek':
        return 'Kepala Sekolah';
      case 'wakasek':
        return 'Wakil Kepala Sekolah';
      default:
        return 'Siswa';
    }
  }

  List<String> get _categories => _isGuru ? _guruCategories : _siswaCategories;

  @override
  void initState() {
    super.initState();
    _selectedCategory = _categories.first;
    final User? currentUser = FirebaseAuth.instance.currentUser;
    _resolvedUid = (widget.uid ?? currentUser?.uid ?? '').trim();
    _resolvedNama = (widget.nama ?? '').trim();
    _resolvedIdNumber = (widget.idNumber ?? '').trim();
    _resolvedExtraInfo = (widget.extraInfo ?? '').trim();
    if (_resolvedNama.isEmpty ||
        _resolvedIdNumber.isEmpty ||
        _resolvedExtraInfo.isEmpty) {
      _loadReporterProfile();
    }
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReporterProfile() async {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String uid = _resolvedUid.isNotEmpty
        ? _resolvedUid
        : (currentUser?.uid ?? '');
    if (uid.isEmpty) return;

    try {
      final DocumentSnapshot<Map<String, dynamic>> doc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .get()
              .timeout(const Duration(seconds: 4));
      final Map<String, dynamic>? data = doc.data();
      if (data == null || !mounted) return;

      final String dbNama =
          (data['nama_lengkap'] ?? data['nama'] ?? '').toString().trim();
      final String dbId = (data['nisn_nip'] ??
              data['nis_nip'] ??
              data['nisn'] ??
              data['nip'] ??
              '')
          .toString()
          .trim();
      final String dbExtra = _isGuru
          ? (data['mapel'] ?? data['mata_pelajaran'] ?? '').toString().trim()
          : (data['kelas'] ?? '').toString().trim();

      setState(() {
        _resolvedUid = uid;
        if (_resolvedNama.isEmpty && dbNama.isNotEmpty) _resolvedNama = dbNama;
        if ((_resolvedIdNumber.isEmpty || _resolvedIdNumber == '-') &&
            dbId.isNotEmpty) {
          _resolvedIdNumber = dbId;
        }
        if ((_resolvedExtraInfo.isEmpty || _resolvedExtraInfo == '-') &&
            dbExtra.isNotEmpty) {
          _resolvedExtraInfo = dbExtra;
        }
      });
    } catch (_) {
      // Gunakan fallback nama email bila Firestore tidak terjangkau
    }
  }

  String _buildPelaporSubtitle() {
    final bool hasValidId =
        _resolvedIdNumber.isNotEmpty && _resolvedIdNumber != '-';
    final bool hasValidExtra =
        _resolvedExtraInfo.isNotEmpty && _resolvedExtraInfo != '-';

    if (_isGuru) {
      if (!hasValidId) {
        return hasValidExtra ? _resolvedExtraInfo : 'Guru Pengampu';
      }
      return hasValidExtra
          ? 'NIP: $_resolvedIdNumber • $_resolvedExtraInfo'
          : 'NIP: $_resolvedIdNumber';
    }

    if (!hasValidId) {
      return hasValidExtra ? _resolvedExtraInfo : 'Siswa SMA Negeri 2 Tondano';
    }
    return hasValidExtra
        ? 'NISN: $_resolvedIdNumber • $_resolvedExtraInfo'
        : 'NISN: $_resolvedIdNumber';
  }

  String _formatDateTime(dynamic rawTs) {
    final DateTime dt =
        rawTs is Timestamp ? rawTs.toDate() : DateTime.now();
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

  DateTime _extractTimestamp(Map<String, dynamic> data) {
    final dynamic ts = data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) return ts.toDate();
    return DateTime.now();
  }

  bool _isStatusResolved(Map<String, dynamic> data) {
    final String rawStatus = (data['status'] ?? 'Menunggu')
        .toString()
        .trim()
        .toLowerCase();
    return rawStatus == 'selesai';
  }

  Future<void> _handleSubmit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() => _autoValidateMode = AutovalidateMode.onUserInteraction);
      return;
    }

    setState(() => _isSubmitting = true);

    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String uid =
        _resolvedUid.isNotEmpty ? _resolvedUid : (currentUser?.uid ?? '');
    final String fallbackEmailName =
        currentUser?.email?.split('@').first ?? _roleLabel;
    final String nama = _resolvedNama.isNotEmpty
        ? _resolvedNama
        : (fallbackEmailName.isNotEmpty
            ? fallbackEmailName[0].toUpperCase() +
                fallbackEmailName.substring(1)
            : _roleLabel);
    final String idNumber =
        _resolvedIdNumber.isNotEmpty ? _resolvedIdNumber : '-';
    final String extraInfo =
        _resolvedExtraInfo.isNotEmpty ? _resolvedExtraInfo : '-';
    final String deskripsi = _descCtrl.text.trim();

    try {
      await FirebaseFirestore.instance.collection('issue_reports').add({
        'userId': uid,
        'userName': nama,
        'userRole': _normalizedRole,
        'userIdentifier': idNumber,
        'extraInfo': extraInfo,
        'category': _selectedCategory,
        'description': deskripsi,
        'status': 'Menunggu',
        'adminNote': '',
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 6));

      try {
        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action': 'Laporan kendala dari $nama ($_selectedCategory)',
          'actor_name': nama,
          'uid': uid,
          'nisn_nip': idNumber,
          'kelas': extraInfo,
          'category': 'Keamanan',
          'badge': 'Kendala',
          'timestamp': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 4));
      } catch (_) {
        // Tetap sukses selama dokumen utama issue_reports tersimpan
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _autoValidateMode = AutovalidateMode.disabled;
        _descCtrl.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Laporan kendala berhasil dikirim dan masuk ke daftar antrean Administrator.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Gagal mengirim laporan. Periksa koneksi internet Anda lalu coba lagi.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    IconData? icon,
    bool alignLabelWithHint = false,
    EdgeInsetsGeometry? contentPadding,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      alignLabelWithHint: alignLabelWithHint,
      hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF94A3B8)),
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
      prefixIcon:
          icon != null ? Icon(icon, size: 19, color: _navyDark) : null,
      filled: true,
      fillColor: _bgSoft,
      isDense: true,
      errorMaxLines: 2,
      errorStyle: const TextStyle(
        color: _dangerRed,
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
      ),
      contentPadding: contentPadding ??
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _navyDark, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _dangerRed, width: 1.8),
      ),
    );
  }

  Widget _buildMyReportsSection(String effectiveUid) {
    if (effectiveUid.isEmpty) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('issue_reports')
          .where('userId', isEqualTo: effectiveUid)
          .snapshots(),
      builder: (context, snapshot) {
        final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs =
            List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
          snapshot.data?.docs ?? const [],
        );

        docs.sort((a, b) {
          final DateTime ta = _extractTimestamp(a.data());
          final DateTime tb = _extractTimestamp(b.data());
          return tb.compareTo(ta);
        });

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.history_rounded,
                  size: 19,
                  color: _navyDark,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Riwayat Laporan Saya',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: _navyDark,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF2FF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${docs.length} Laporan',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _brightBlue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (snapshot.connectionState == ConnectionState.waiting &&
                docs.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _navyDark,
                    ),
                  ),
                ),
              )
            else if (docs.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.inbox_outlined,
                      size: 36,
                      color: AppTypography.inkHint,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Belum ada laporan kendala yang pernah Anda kirim.',
                      textAlign: TextAlign.center,
                      style: AppTypography.supporting(
                        fontSize: 13,
                        color: AppTypography.inkMuted,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final Map<String, dynamic> data = docs[index].data();
                  final String category =
                      (data['category'] ?? data['kategori'] ?? 'Lainnya')
                          .toString()
                          .trim();
                  final String description =
                      (data['description'] ?? data['deskripsi'] ?? '-')
                          .toString()
                          .trim();
                  final String adminNote =
                      (data['adminNote'] ?? '').toString().trim();
                  final bool isResolved = _isStatusResolved(data);
                  final String timeText =
                      _formatDateTime(data['createdAt'] ?? data['created_at']);

                  final Color statusBg = isResolved
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFFF3E0);
                  final Color statusColor = isResolved
                      ? const Color(0xFF15803D)
                      : _amberWaiting;
                  final IconData statusIcon = isResolved
                      ? Icons.check_circle_rounded
                      : Icons.schedule_rounded;
                  final String statusLabel =
                      isResolved ? 'Selesai' : 'Menunggu Tinjauan';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: _navyDark.withValues(alpha: 0.03),
                          blurRadius: 8,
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
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: _navyDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    timeText,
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
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    statusIcon,
                                    size: 13,
                                    color: statusColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    statusLabel,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: statusColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF334155),
                            height: 1.4,
                          ),
                        ),
                        if (adminNote.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isResolved
                                  ? const Color(0xFFF0FDF4)
                                  : const Color(0xFFEAF2FF),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isResolved
                                    ? const Color(0xFFBBF7D0)
                                    : const Color(0xFFBFDBFE),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.admin_panel_settings_outlined,
                                  size: 16,
                                  color: isResolved
                                      ? const Color(0xFF15803D)
                                      : _brightBlue,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Catatan Tindak Lanjut Admin',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: isResolved
                                              ? const Color(0xFF15803D)
                                              : _navyDark,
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
                      ],
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String effectiveUid =
        _resolvedUid.isNotEmpty ? _resolvedUid : (currentUser?.uid ?? '');
    final String fallbackEmail =
        currentUser?.email?.split('@').first ?? _roleLabel;
    final String pelaporNama = _resolvedNama.isNotEmpty
        ? _resolvedNama
        : (fallbackEmail.isNotEmpty
            ? fallbackEmail[0].toUpperCase() + fallbackEmail.substring(1)
            : _roleLabel);
    final String pelaporSub = _buildPelaporSubtitle();

    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final Widget formCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 24.0 : 16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: _autoValidateMode,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
                    // Info Pelapor
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            size: 20,
                            color: _brightBlue,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pelaporNama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: _navyDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  pelaporSub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Kategori Kendala (disesuaikan untuk Guru vs Siswa)
                    DropdownButtonFormField<String>(
                      initialValue: _categories.contains(_selectedCategory)
                          ? _selectedCategory
                          : _categories.first,
                      isExpanded: true,
                      decoration: _inputDecoration(
                        label: 'Kategori Kendala',
                        icon: Icons.category_outlined,
                      ),
                      items: _categories
                          .map(
                            (cat) => DropdownMenuItem<String>(
                              value: cat,
                              child: Text(cat, overflow: TextOverflow.ellipsis),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() => _selectedCategory = val);
                              }
                            },
                    ),
                    const SizedBox(height: 14),

                    // Deskripsi Masalah (tanpa prefixIcon agar sejajar rata kiri atas)
                    TextFormField(
                      controller: _descCtrl,
                      enabled: !_isSubmitting,
                      maxLines: 5,
                      minLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: _inputDecoration(
                        label: 'Deskripsi Masalah',
                        hint: 'Tuliskan kendala yang Anda alami...',
                        alignLabelWithHint: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      validator: (value) {
                        final String text = (value ?? '').trim();
                        if (text.isEmpty) {
                          return 'Deskripsi kendala wajib diisi';
                        }
                        if (text.length < 10) {
                          return 'Jelaskan kendala minimal 10 karakter';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),

                    // Kotak Informasi Antrean Realistis
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFBFDBFE)),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 17,
                            color: _brightBlue,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Laporan Anda akan masuk ke daftar antrean dan ditinjau secara berkala oleh Administrator SMA Negeri 2 Tondano. Pantau perkembangan status laporan Anda di bawah ini.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF1E3A8A),
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _navyDark,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 50),
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isSubmitting ? null : _handleSubmit,
                        icon: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2.2,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 19),
                        label: Text(
                          _isSubmitting
                              ? 'MENGIRIM...'
                              : 'KIRIM LAPORAN KENDALA',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );

    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Lapor Kendala',
        subtitle: 'Bantuan Teknis • SMA Negeri 2 Tondano',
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
                    Expanded(flex: 7, child: formCard),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 5,
                      child: _buildMyReportsSection(effectiveUid),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    formCard,
                    const SizedBox(height: 20),
                    _buildMyReportsSection(effectiveUid),
                    const SizedBox(height: 12),
                  ],
                ),
        ),
      ),
    );
  }
}

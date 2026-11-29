import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../widgets/common/responsive_container.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  bool _isLoading = true;
  bool _isSaving = false;

  bool _deviceBindingEnabled = SecuritySettings.defaults.deviceBindingEnabled;
  int _maxStudentDevices = SecuritySettings.defaults.maxStudentDevices;
  double _schoolRadiusMeters = SecuritySettings.defaults.schoolRadiusMeters;
  double _maxGpsAccuracyMeters = SecuritySettings.defaults.maxGpsAccuracyMeters;
  bool _blockMockLocation = SecuritySettings.defaults.blockMockLocation;
  Timestamp? _updatedAt;
  String _updatedBy = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentSettings();
  }

  Future<void> _loadCurrentSettings() async {
    final SecuritySettings loaded =
        await SecuritySettingsService.fetchSettings();
    if (!mounted) return;
    setState(() {
      _deviceBindingEnabled = loaded.deviceBindingEnabled;
      _maxStudentDevices = loaded.maxStudentDevices.clamp(1, 2);
      _schoolRadiusMeters =
          (loaded.schoolRadiusMeters / 10.0).round() * 10.0;
      if (_schoolRadiusMeters < 50.0) _schoolRadiusMeters = 50.0;
      if (_schoolRadiusMeters > 300.0) _schoolRadiusMeters = 300.0;
      _maxGpsAccuracyMeters =
          (loaded.maxGpsAccuracyMeters / 5.0).round() * 5.0;
      if (_maxGpsAccuracyMeters < 10.0) _maxGpsAccuracyMeters = 10.0;
      if (_maxGpsAccuracyMeters > 50.0) _maxGpsAccuracyMeters = 50.0;
      _blockMockLocation = loaded.blockMockLocation;
      _updatedAt = loaded.updatedAt;
      _updatedBy = loaded.updatedBy;
      _isLoading = false;
    });
  }

  Future<String> _resolveAdminDisplayName() async {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String fallback = currentUser?.email ?? 'Administrator';
    if (currentUser == null) return fallback;
    try {
      final DocumentSnapshot<Map<String, dynamic>> userDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .get()
              .timeout(const Duration(seconds: 3));
      final String dbName =
          (userDoc.data()?['nama_lengkap'] ?? '').toString().trim();
      if (dbName.isNotEmpty) return dbName;
    } catch (_) {}
    final String? email = currentUser.email;
    if (email != null && email.isNotEmpty) return email;
    return 'Administrator';
  }

  Future<void> _handleSave() async {
    setState(() => _isSaving = true);

    try {
      final String adminLabel = await _resolveAdminDisplayName();
      final String actorName =
          FirebaseAuth.instance.currentUser?.email?.split('@').first ??
              adminLabel;

      final SecuritySettings nextSettings = SecuritySettings(
        deviceBindingEnabled: _deviceBindingEnabled,
        maxStudentDevices: _maxStudentDevices,
        schoolRadiusMeters: _schoolRadiusMeters,
        maxGpsAccuracyMeters: _maxGpsAccuracyMeters,
        blockMockLocation: _blockMockLocation,
      );

      await SecuritySettingsService.saveSettings(
        settings: nextSettings,
        updatedBy: adminLabel,
        actorName: actorName,
      );

      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _updatedAt = Timestamp.now();
        _updatedBy = adminLabel;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Pengaturan keamanan berhasil disimpan',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Gagal menyimpan pengaturan keamanan. Periksa koneksi internet Anda.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
  }

  Widget _buildDeviceLimitOption({
    required int count,
    required String label,
    required bool enabled,
  }) {
    final bool isSelected = _maxStudentDevices == count;
    final Color activeBg = enabled ? _navyDark : const Color(0xFF94A3B8);

    return Expanded(
      child: Material(
        color: isSelected ? activeBg : _bgSoft,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: (enabled && !_isSaving)
              ? () => setState(() => _maxStudentDevices = count)
              : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected
                    ? activeBg
                    : const Color(0xFFCBD5E1),
                width: isSelected ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  count == 1
                      ? Icons.smartphone_rounded
                      : Icons.devices_rounded,
                  size: 17,
                  color: isSelected
                      ? Colors.white
                      : (enabled ? _navyDark : const Color(0xFF94A3B8)),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? Colors.white
                          : (enabled ? _navyDark : const Color(0xFF94A3B8)),
                    ),
                  ),
                ),
              ],
            ),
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
              'Pengaturan Sistem',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              'SMA Negeri 2 Tondano • Kebijakan Presensi',
              style: TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _navyDark),
            )
          : ResponsiveContainer(
              child: SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // KARTU 1: PEMBATASAN PERANGKAT SISWA
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16.0),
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
                              Icons.phonelink_lock_rounded,
                              size: 20,
                              color: _brightBlue,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Pembatasan Perangkat Siswa',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: Colors.white,
                          activeTrackColor: _navyDark,
                          title: const Text(
                            'Aktifkan Penguncian Perangkat Siswa',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                          subtitle: const Text(
                            'Validasi jumlah perangkat terdaftar saat siswa masuk ke akun.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              height: 1.35,
                            ),
                          ),
                          value: _deviceBindingEnabled,
                          onChanged: _isSaving
                              ? null
                              : (val) {
                                  setState(() => _deviceBindingEnabled = val);
                                },
                        ),
                        const Divider(height: 18, color: Color(0xFFE2E8F0)),
                        Opacity(
                          opacity: _deviceBindingEnabled ? 1.0 : 0.55,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Batas Maksimal Perangkat per Akun Siswa',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  _buildDeviceLimitOption(
                                    count: 1,
                                    label: '1 Perangkat',
                                    enabled: _deviceBindingEnabled,
                                  ),
                                  const SizedBox(width: 10),
                                  _buildDeviceLimitOption(
                                    count: 2,
                                    label: '2 Perangkat',
                                    enabled: _deviceBindingEnabled,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: _brightBlue,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Akun Guru dan Administrator tetap mendukung akses multiperangkat tanpa penguncian.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: _navyDark,
                                    height: 1.35,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // KARTU 2: VALIDASI LOKASI GPS
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16.0),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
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
                        const Row(
                          children: [
                            Icon(
                              Icons.gps_fixed_rounded,
                              size: 20,
                              color: _brightBlue,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Validasi Lokasi GPS',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Slider 1: Radius Lokasi Sekolah
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Radius Lokasi Sekolah (SMA Negeri 2 Tondano)',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF2FF),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${_schoolRadiusMeters.round()} m',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: _brightBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: _brightBlue,
                            inactiveTrackColor: const Color(0xFFE2E8F0),
                            thumbColor: _navyDark,
                            overlayColor: _brightBlue.withValues(alpha: 0.14),
                          ),
                          child: Slider(
                            value: _schoolRadiusMeters,
                            min: 50.0,
                            max: 300.0,
                            divisions: 25,
                            label: '${_schoolRadiusMeters.round()} m',
                            onChanged: _isSaving
                                ? null
                                : (val) {
                                    setState(() {
                                      _schoolRadiusMeters =
                                          (val / 10.0).round() * 10.0;
                                    });
                                  },
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '50 m',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                'Kelipatan 10 m',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                              Text(
                                '300 m',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 24, color: Color(0xFFE2E8F0)),

                        // Slider 2: Batas Akurasi GPS Maksimal
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Batas Akurasi GPS Maksimal',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: _navyDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF2FF),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '<= ${_maxGpsAccuracyMeters.round()} m',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: _brightBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            activeTrackColor: _brightBlue,
                            inactiveTrackColor: const Color(0xFFE2E8F0),
                            thumbColor: _navyDark,
                            overlayColor: _brightBlue.withValues(alpha: 0.14),
                          ),
                          child: Slider(
                            value: _maxGpsAccuracyMeters,
                            min: 10.0,
                            max: 50.0,
                            divisions: 8,
                            label: '${_maxGpsAccuracyMeters.round()} m',
                            onChanged: _isSaving
                                ? null
                                : (val) {
                                    setState(() {
                                      _maxGpsAccuracyMeters =
                                          (val / 5.0).round() * 5.0;
                                    });
                                  },
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '10 m (Ketat)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                'Standar: 25 m',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                              Text(
                                '50 m (Longgar)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 22, color: Color(0xFFE2E8F0)),

                        // Switch: Deteksi Lokasi Palsu
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeThumbColor: Colors.white,
                          activeTrackColor: _navyDark,
                          title: const Text(
                            'Deteksi Lokasi Palsu (Anti-Fake GPS)',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                          subtitle: const Text(
                            'Menolak presensi apabila perangkat terdeteksi menggunakan aplikasi lokasi tiruan (mock location).',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              height: 1.35,
                            ),
                          ),
                          value: _blockMockLocation,
                          onChanged: _isSaving
                              ? null
                              : (val) {
                                  setState(() => _blockMockLocation = val);
                                },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // INFO PEMBARUAN TERAKHIR
                  if (_updatedAt != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.history_rounded,
                            size: 16,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _updatedBy.isNotEmpty
                                  ? 'Terakhir diperbarui: ${SecuritySettingsService.formatUpdatedAt(_updatedAt)} oleh $_updatedBy'
                                  : 'Terakhir diperbarui: ${SecuritySettingsService.formatUpdatedAt(_updatedAt)}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // TOMBOL SIMPAN PENGATURAN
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
                      onPressed: _isSaving ? null : _handleSave,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.2,
                              ),
                            )
                          : const Icon(Icons.save_rounded, size: 20),
                      label: Text(
                        _isSaving ? 'MENYIMPAN...' : 'SIMPAN PENGATURAN',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
            ),
    );
  }
}

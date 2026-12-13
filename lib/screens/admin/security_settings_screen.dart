import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_responsive_containers.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF8FAFC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _dangerRed = Color(0xFFDC2626);

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isLocatingGps = false;

  bool _deviceBindingEnabled = SecuritySettings.defaults.deviceBindingEnabled;
  int _maxStudentDevices = SecuritySettings.defaults.maxStudentDevices;
  double _schoolRadiusMeters = SecuritySettings.defaults.schoolRadiusMeters;
  double _maxGpsAccuracyMeters = SecuritySettings.defaults.maxGpsAccuracyMeters;
  bool _blockMockLocation = SecuritySettings.defaults.blockMockLocation;
  bool _enableLateTracking = SecuritySettings.defaults.enableLateTracking;
  int _lateToleranceMinutes = SecuritySettings.defaults.lateToleranceMinutes;
  bool _requireLivenessCheck = SecuritySettings.defaults.requireLivenessCheck;
  final TextEditingController _latCtrl = TextEditingController(
    text: SecuritySettings.defaultSchoolLat.toStringAsFixed(6),
  );
  final TextEditingController _lngCtrl = TextEditingController(
    text: SecuritySettings.defaultSchoolLng.toStringAsFixed(6),
  );
  final TextEditingController _locationLabelCtrl = TextEditingController(
    text: SecuritySettings.defaultLocationLabel,
  );
  Timestamp? _updatedAt;
  String _updatedBy = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentSettings();
  }

  @override
  void dispose() {
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _locationLabelCtrl.dispose();
    super.dispose();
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
      if (_schoolRadiusMeters > 500.0) _schoolRadiusMeters = 500.0;
      _maxGpsAccuracyMeters =
          (loaded.maxGpsAccuracyMeters / 5.0).round() * 5.0;
      if (_maxGpsAccuracyMeters < 10.0) _maxGpsAccuracyMeters = 10.0;
      if (_maxGpsAccuracyMeters > 150.0) _maxGpsAccuracyMeters = 150.0;
      _blockMockLocation = loaded.blockMockLocation;
      _enableLateTracking = loaded.enableLateTracking;
      _lateToleranceMinutes = ((loaded.lateToleranceMinutes / 5).round() * 5)
          .clamp(5, 60);
      _requireLivenessCheck = loaded.requireLivenessCheck;
      _latCtrl.text = loaded.schoolLat.toStringAsFixed(6);
      _lngCtrl.text = loaded.schoolLng.toStringAsFixed(6);
      _locationLabelCtrl.text = loaded.schoolLocationLabel;
      _updatedAt = loaded.updatedAt;
      _updatedBy = loaded.updatedBy;
      _isLoading = false;
    });
  }

  Future<void> _captureCurrentGpsCoordinates() async {
    if (_isLocatingGps || _isSaving) return;
    setState(() => _isLocatingGps = true);
    try {
      final bool enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        throw Exception('Layanan GPS perangkat belum aktif.');
      }
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        throw Exception('Izin akses lokasi ditolak.');
      }
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      setState(() {
        _latCtrl.text = pos.latitude.toStringAsFixed(6);
        _lngCtrl.text = pos.longitude.toStringAsFixed(6);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Koordinat GPS saat ini diambil (akurasi ${pos.accuracy.round()} m). Ketuk Simpan untuk menerapkan.',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Gagal mengambil koordinat GPS: ${e.toString().replaceFirst('Exception: ', '')}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLocatingGps = false);
    }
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
    final double? parsedLat =
        double.tryParse(_latCtrl.text.trim().replaceAll(',', '.'));
    final double? parsedLng =
        double.tryParse(_lngCtrl.text.trim().replaceAll(',', '.'));
    if (parsedLat == null ||
        parsedLng == null ||
        parsedLat < -90.0 ||
        parsedLat > 90.0 ||
        parsedLng < -180.0 ||
        parsedLng > 180.0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: _dangerRed,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Koordinat Latitude / Longitude tidak valid. Contoh: 1.309400 dan 124.906900.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
      return;
    }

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
        schoolLat: parsedLat,
        schoolLng: parsedLng,
        schoolLocationLabel: _locationLabelCtrl.text.trim().isNotEmpty
            ? _locationLabelCtrl.text.trim()
            : SecuritySettings.defaultLocationLabel,
        enableLateTracking: _enableLateTracking,
        lateToleranceMinutes: _lateToleranceMinutes,
        requireLivenessCheck: _requireLivenessCheck,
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

  Widget _buildSaveButton({bool compact = false}) {
    return SizedBox(
      height: compact ? 40 : 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: _navyDark,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(compact ? 10 : 12),
          ),
        ),
        onPressed: _isSaving ? null : _handleSave,
        icon: _isSaving
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.2,
                ),
              )
            : const Icon(Icons.save_outlined, size: 18),
        label: Text(
          _isSaving ? 'Menyimpan...' : 'Simpan Perubahan',
          style: AppTypography.button(
            fontSize: compact ? 13.5 : 14.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);

    // KARTU 1: PEMBATASAN PERANGKAT SISWA
    final Widget deviceCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22.0 : 16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.phonelink_lock_rounded,
                tone: Velora3DIconTone.primary,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Pembatasan Perangkat Siswa',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
    );

    // KARTU 2: VALIDASI LOKASI GPS
    final Widget gpsCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22.0 : 16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.gps_fixed_rounded,
                tone: Velora3DIconTone.info,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Validasi Lokasi GPS & Geofence',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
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
              value: _schoolRadiusMeters.clamp(50.0, 500.0),
              min: 50.0,
              max: 500.0,
              divisions: 45,
              label: '${_schoolRadiusMeters.round()} m',
              onChanged: _isSaving
                  ? null
                  : (val) {
                      setState(() {
                        _schoolRadiusMeters = (val / 10.0).round() * 10.0;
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
                  '500 m',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 24, color: Color(0xFFE2E8F0)),

          // Koordinat Titik Pusat Geofence Dinamis
          Text(
            'Titik Pusat Koordinat Geofence (Dinamis)',
            style: AppTypography.cardTitle(
              fontSize: 13.5,
              color: _navyDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Disinkronkan langsung ke perangkat Siswa & Guru tanpa perlu rebuild aplikasi.',
            style: AppTypography.supporting(
              fontSize: 11.5,
              color: AppTypography.inkMuted,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _locationLabelCtrl,
            enabled: !_isSaving,
            decoration: InputDecoration(
              labelText: 'Nama Lokasi / Gedung',
              isDense: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _latCtrl,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Latitude',
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _lngCtrl,
                  enabled: !_isSaving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Longitude',
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Color(0xFFCBD5E1),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _brightBlue,
                  side: const BorderSide(color: _brightBlue),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: (_isSaving || _isLocatingGps)
                    ? null
                    : _captureCurrentGpsCoordinates,
                icon: _isLocatingGps
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _brightBlue,
                        ),
                      )
                    : const Icon(
                        Icons.my_location_rounded,
                        size: 16,
                      ),
                label: Text(
                  _isLocatingGps ? 'Membaca GPS...' : 'Gunakan GPS Saat Ini',
                  style: AppTypography.subtitle(
                    fontSize: 12,
                    color: _brightBlue,
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: _navyDark,
                  side: const BorderSide(
                    color: Color(0xFFCBD5E1),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: _isSaving
                    ? null
                    : () {
                        setState(() {
                          _latCtrl.text = SecuritySettings.defaultSchoolLat
                              .toStringAsFixed(6);
                          _lngCtrl.text = SecuritySettings.defaultSchoolLng
                              .toStringAsFixed(6);
                          _locationLabelCtrl.text =
                              SecuritySettings.defaultLocationLabel;
                        });
                      },
                icon: const Icon(Icons.school_outlined, size: 16),
                label: Text(
                  'Reset SMA N 2 Tondano',
                  style: AppTypography.subtitle(
                    fontSize: 12,
                    color: _navyDark,
                  ),
                ),
              ),
            ],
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
              max: 150.0,
              divisions: 28,
              label: '${_maxGpsAccuracyMeters.round()} m',
              onChanged: _isSaving
                  ? null
                  : (val) {
                      setState(() {
                        _maxGpsAccuracyMeters = (val / 5.0).round() * 5.0;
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
                  '150 m (Longgar)',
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
    );

    // KARTU 3: KEBIJAKAN KETERLAMBATAN & LIVENESS CHECK (AI)
    final Widget policyCard = Container(
      width: double.infinity,
      padding: EdgeInsets.all(isDesktop ? 22.0 : 16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(isDesktop ? 14 : 16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Velora3DIconBadge(
                icon: Icons.schedule_rounded,
                tone: Velora3DIconTone.warning,
                size: Velora3DIconSize.medium,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Keterlambatan & Anti-Spoofing Wajah',
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: Colors.white,
            activeTrackColor: _navyDark,
            title: Text(
              'Deteksi Status Terlambat Otomatis',
              style: AppTypography.cardTitle(
                fontSize: 13.5,
                color: _navyDark,
              ),
            ),
            subtitle: Text(
              'Menandai presensi siswa sebagai Terlambat jika melampaui batas toleransi menit sejak sesi dibuka.',
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkMuted,
              ),
            ),
            value: _enableLateTracking,
            onChanged: _isSaving
                ? null
                : (bool val) {
                    setState(() => _enableLateTracking = val);
                  },
          ),
          Opacity(
            opacity: _enableLateTracking ? 1.0 : 0.5,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Batas Toleransi Keterlambatan',
                        style: AppTypography.cardTitle(
                          fontSize: 13,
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
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$_lateToleranceMinutes menit',
                        style: AppTypography.dataValue(
                          fontSize: 12.5,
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
                    value: _lateToleranceMinutes.toDouble(),
                    min: 5.0,
                    max: 60.0,
                    divisions: 11,
                    label: '$_lateToleranceMinutes mnt',
                    onChanged: (_isSaving || !_enableLateTracking)
                        ? null
                        : (double val) {
                            setState(() {
                              _lateToleranceMinutes =
                                  ((val / 5).round() * 5).clamp(5, 60);
                            });
                          },
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 20, color: Color(0xFFE2E8F0)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            activeThumbColor: Colors.white,
            activeTrackColor: _navyDark,
            title: Text(
              'Aktifkan Liveness Check (Anti-Spoofing)',
              style: AppTypography.cardTitle(
                fontSize: 13.5,
                color: _navyDark,
              ),
            ),
            subtitle: Text(
              'Mewajibkan tantangan kedip/senyum cepat saat presensi selfie siswa untuk mencegah kecurangan memakai foto layar.',
              style: AppTypography.supporting(
                fontSize: 12,
                color: AppTypography.inkMuted,
              ),
            ),
            value: _requireLivenessCheck,
            onChanged: _isSaving
                ? null
                : (bool val) {
                    setState(() => _requireLivenessCheck = val);
                  },
          ),
        ],
      ),
    );

    final Widget? updatedInfoCard = _updatedAt != null
        ? Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                      fontSize: 12,
                      color: Color(0xFF64748B),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;

    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Pengaturan Sistem',
        subtitle: 'SMA Negeri 2 Tondano • Kebijakan Presensi',
        backEnabled: !_isSaving,
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: _navyDark),
            )
          : SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: ResponsiveLayout.horizontalPadding(context),
                vertical: isDesktop ? 24 : 16,
              ),
              child: ResponsivePageContainer(
                type: ResponsivePageWidth.form,
                child: isDesktop
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                flex: 6,
                                child: Column(
                                  children: <Widget>[
                                    deviceCard,
                                    const SizedBox(height: 18),
                                    policyCard,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 22),
                              Expanded(
                                flex: 6,
                                child: Column(
                                  children: <Widget>[
                                    gpsCard,
                                    if (updatedInfoCard != null) ...<Widget>[
                                      const SizedBox(height: 18),
                                      updatedInfoCard,
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          VeloraFormActionFooter(
                            helperNote:
                                'Seluruh kebijakan keamanan langsung diterapkan ke perangkat Guru & Siswa.',
                            onCancel: _isSaving
                                ? null
                                : () => Navigator.of(context).maybePop(),
                            primaryAction: _buildSaveButton(),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          deviceCard,
                          const SizedBox(height: 14),
                          gpsCard,
                          const SizedBox(height: 14),
                          policyCard,
                          if (updatedInfoCard != null) ...<Widget>[
                            const SizedBox(height: 14),
                            updatedInfoCard,
                          ],
                          const SizedBox(height: 8),
                        ],
                      ),
              ),
            ),
      bottomNavigationBar: (_isLoading || isDesktop)
          ? null
          : VeloraFormBottomBar(
              child: SizedBox(
                width: double.infinity,
                child: _buildSaveButton(),
              ),
            ),
      ),
    );
  }
}

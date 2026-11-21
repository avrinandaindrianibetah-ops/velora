import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../services/device_binding_service.dart';
import '../services/security_settings_service.dart';
import '../services/notification_service.dart';
import '../widgets/responsive_container.dart';
import 'presence_screen.dart';
import 'profile_screen.dart';
import 'settings_menu_screen.dart';
import 'student_notifications_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _currentIndex = 0;

  // Palet Warna Utama VELORA (Selaras Panel Guru & Panel Admin)
  static const Color navyDark = Color(0xFF0B2454);
  static const Color brightBlue = Color(0xFF1769D2);
  static const Color bgSoft = Color(0xFFF3F6FC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  // Koordinat SMA Negeri 2 Tondano & Konfigurasi Keamanan Real-Time
  static const double schoolLat = 1.3094;
  static const double schoolLng = 124.9069;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  double get _activeMaxRadius => _securitySettings.schoolRadiusMeters;
  double get _activeMaxAccuracy => _securitySettings.maxGpsAccuracyMeters;
  bool get _isMockLocationBlocked =>
      _securitySettings.blockMockLocation && _isMockLocation;

  // Batas maksimal ketidakhadiran (25% dari 16 pertemuan = 4 pertemuan)
  static const int maxAlphaPerSemester = 4;

  static const List<String> _daftarHari = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
  ];

  late String _selectedHari;
  String _selectedRiwayatFilter = 'Semua';
  String _lastNotificationListenKey = '';

  // Status Validasi GPS Real-Time untuk Banner Beranda
  bool _isCheckingGps = true;
  bool _gpsReady = false;
  bool _isMockLocation = false;
  bool _gpsPermissionDenied = false;
  double _distanceToSchool = 0.0;
  double _gpsAccuracy = 0.0;

  @override
  void initState() {
    super.initState();
    _selectedHari = _getTodayDayNameForFilter();
    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
    _refreshGpsStatus();
  }

  @override
  void dispose() {
    NotificationService.stopListening();
    _securitySub?.cancel();
    super.dispose();
  }

  String _getTodayDayNameForFilter() {
    final int weekday = DateTime.now().weekday;
    if (weekday >= 1 && weekday <= 5) {
      return _daftarHari[weekday - 1];
    }
    return 'Senin';
  }

  String _dayNameFromDate(DateTime date) {
    const List<String> days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    return days[date.weekday - 1];
  }

  Future<void> _refreshGpsStatus() async {
    if (!DeviceBindingService.isMobilePlatform) {
      if (mounted) {
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isCheckingGps = true;
      });
    }

    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
          _gpsPermissionDenied = true;
        });
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _isCheckingGps = false;
          _gpsReady = false;
          _gpsPermissionDenied = true;
        });
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      ).timeout(const Duration(seconds: 8));

      final double distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        schoolLat,
        schoolLng,
      );

      if (!mounted) return;
      setState(() {
        _isCheckingGps = false;
        _gpsReady = true;
        _gpsPermissionDenied = false;
        _isMockLocation = position.isMocked;
        _distanceToSchool = distance;
        _gpsAccuracy = position.accuracy;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingGps = false;
        _gpsReady = false;
      });
    }
  }

  String _formatCleanStudentName(String rawName, String email) {
    String source = rawName.trim();
    if (source.isEmpty || source.contains('@')) {
      source = email.isNotEmpty ? email.split('@').first : 'Siswa';
    }
    final String spaced = source.replaceAll('.', ' ').replaceAll('_', ' ');
    final String formatted = spaced
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
    return formatted.isNotEmpty ? formatted : 'Siswa';
  }

  String _formatKelasDisplay(String rawKelas) {
    final String cleaned = rawKelas.trim();
    if (cleaned.isEmpty || cleaned == '-') return 'Kelas Belum Diatur';
    if (cleaned.toLowerCase().startsWith('kelas ')) {
      return cleaned;
    }
    return 'Kelas $cleaned';
  }

  String _formatRuangLabel(String rawRuang) {
    final String cleaned = rawRuang.trim();
    if (cleaned.isEmpty || cleaned == '-') return '-';
    return cleaned.replaceFirst(RegExp(r'^ruang\s+', caseSensitive: false), '');
  }

  String _normalizeClassName(String rawKelas) {
    return rawKelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  double _safePercentage(int part, int total) {
    if (total <= 0) return 0.0;
    final double val = (part / total) * 100.0;
    if (val.isNaN || val.isInfinite) return 0.0;
    return val.clamp(0.0, 100.0);
  }

  double _safeProgress(double percentage) {
    if (percentage.isNaN || percentage.isInfinite) return 0.0;
    return (percentage / 100.0).clamp(0.0, 1.0);
  }

  String _formatDateTimeHistory(dynamic timestampValue) {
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
    DateTime? dt;
    if (timestampValue is Timestamp) {
      dt = timestampValue.toDate();
    } else if (timestampValue is DateTime) {
      dt = timestampValue;
    }
    if (dt == null) {
      return 'Waktu tidak tercatat';
    }
    final String day = dt.day.toString().padLeft(2, '0');
    final String month = months[dt.month - 1];
    final String hour = dt.hour.toString().padLeft(2, '0');
    final String minute = dt.minute.toString().padLeft(2, '0');
    return '$day $month ${dt.year} • $hour:$minute WITA';
  }

  DateTime _extractSortTime(dynamic timestampValue) {
    if (timestampValue is Timestamp) return timestampValue.toDate();
    if (timestampValue is DateTime) return timestampValue;
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  IconData _subjectIcon(String subjectName) {
    final String lower = subjectName.toLowerCase();
    if (lower.contains('matematika')) return Icons.calculate_rounded;
    if (lower.contains('fisika')) return Icons.science_outlined;
    if (lower.contains('kimia')) return Icons.biotech_rounded;
    if (lower.contains('biologi')) return Icons.eco_rounded;
    if (lower.contains('informatika') || lower.contains('komputer')) {
      return Icons.computer_rounded;
    }
    if (lower.contains('inggris') || lower.contains('indonesia')) {
      return Icons.menu_book_rounded;
    }
    if (lower.contains('sejarah') || lower.contains('pkn')) {
      return Icons.account_balance_rounded;
    }
    if (lower.contains('olahraga') || lower.contains('pjok')) {
      return Icons.sports_soccer_rounded;
    }
    return Icons.menu_book_rounded;
  }

  Color _subjectIconColor(String subjectName) {
    final String lower = subjectName.toLowerCase();
    if (lower.contains('biologi')) return greenSuccess;
    if (lower.contains('kimia')) return const Color(0xFF0284C7);
    if (lower.contains('fisika')) return brightBlue;
    return brightBlue;
  }

  int? _parseHourMinuteToMinutes(String timeStr) {
    final RegExpMatch? match =
        RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(timeStr);
    if (match == null) return null;
    final int? h = int.tryParse(match.group(1) ?? '');
    final int? m = int.tryParse(match.group(2) ?? '');
    if (h == null || m == null) return null;
    return (h * 60) + m;
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isSessionDocFromToday(Map<String, dynamic> data) {
    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) {
      return docKey == todayKey;
    }
    final dynamic ts = data['openedAt'] ??
        data['waktu_buka'] ??
        data['created_at'] ??
        data['closedAt'] ??
        data['closed_at'];
    if (ts is Timestamp) {
      return _isSameCalendarDay(ts.toDate(), now);
    }
    if (ts is DateTime) {
      return _isSameCalendarDay(ts, now);
    }
    if (data['isActive'] == true) return true;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocLive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocClosed(Map<String, dynamic> data) {
    if (data['isActive'] == false) return true;
    final String sesiSt =
        (data['status_sesi'] ?? '').toString().toLowerCase().trim();
    final String st = (data['status'] ?? '').toString().toLowerCase().trim();
    return sesiSt == 'ditutup' || st == 'ditutup' || st == 'selesai';
  }

  String _formatScheduleTimeRange({
    required String rawWaktu,
    required String startRaw,
    required String endRaw,
  }) {
    final String startClean = startRaw
        .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
        .trim();
    final String endClean = endRaw
        .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
        .trim();
    if (startClean.isNotEmpty && endClean.isNotEmpty) {
      return '$startClean - $endClean WITA';
    }
    if (rawWaktu.trim().isNotEmpty) {
      return rawWaktu.trim();
    }
    if (startClean.isNotEmpty) {
      return '$startClean WITA';
    }
    return '-';
  }

  String _resolveScheduleStatus({
    required String dayName,
    required bool hasLiveGuruSessionToday,
    required bool hasClosedGuruSessionToday,
    required bool hasStudentAttendedToday,
    required String waktuSelesai,
  }) {
    final DateTime now = DateTime.now();
    final String actualTodayName = _dayNameFromDate(now);
    final bool isToday =
        dayName.toLowerCase().trim() == actualTodayName.toLowerCase();

    // Tab hari bukan hari ini -> "Terjadwal"
    if (!isToday) {
      return 'Terjadwal';
    }

    // Hari ini & siswa sudah menyelesaikan presensi pada mapel/sesi ini
    if (hasStudentAttendedToday) {
      return 'Selesai';
    }

    // Hari ini DAN Guru sedang membuka sesi (BUKA SESI) untuk mapel & kelas ini
    if (hasLiveGuruSessionToday) {
      return 'Berlangsung';
    }

    // Hari ini DAN sesi telah ditutup oleh Guru
    if (hasClosedGuruSessionToday) {
      return 'Selesai';
    }

    // Hari ini & belum ada sesi aktif Guru: cek apakah jam selesai sudah lewat
    final int? endMin = _parseHourMinuteToMinutes(waktuSelesai);
    final int nowMin = (now.hour * 60) + now.minute;
    if (endMin != null && nowMin > endMin) {
      return 'Selesai';
    }

    return 'Terjadwal';
  }

  void _openTab(int index) {
    setState(() {
      if (index == 1 && _currentIndex != 1) {
        _selectedHari = _getTodayDayNameForFilter();
      }
      _currentIndex = index;
    });
  }

  void _bukaHalamanPresensi({
    String? subject,
    String? className,
    String? sessionId,
  }) {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PresenceScreen(
          isTeacher: false,
          subject: subject,
          className: className,
          sessionId: sessionId,
        ),
      ),
    ).then((_) {
      _refreshGpsStatus();
    });
  }

  String _formatDateKey(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatFullIndonesianDate(DateTime date) {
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
    final String dayName = _dayNameFromDate(date);
    final String dayNum = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    return '$dayName, $dayNum $month ${date.year}';
  }

  String _normalizeAttendanceStatusDisplay(String rawStatus) {
    final String lower = rawStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpha' || lower == 'alpa') return 'Alpa';
    return rawStatus.trim().isNotEmpty ? rawStatus.trim() : 'Hadir';
  }

  Future<void> _showAjukanIzinSheet({
    required String uid,
    required String namaLengkap,
    required String nisnSiswa,
    required String kelasSiswa,
  }) async {
    String resolvedKelas = kelasSiswa.trim();
    if ((resolvedKelas.isEmpty || resolvedKelas == '-') && uid.isNotEmpty) {
      try {
        final DocumentSnapshot<Map<String, dynamic>> userDoc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get()
                .timeout(const Duration(seconds: 4));
        final Map<String, dynamic>? uData = userDoc.data();
        if (uData != null) {
          final String fetched = (uData['kelas'] ??
                  uData['className'] ??
                  uData['class'] ??
                  '')
              .toString()
              .trim();
          if (fetched.isNotEmpty && fetched != '-') {
            resolvedKelas = fetched;
          }
        }
      } catch (_) {}
    }

    if (!mounted) return;

    String selectedJenis = 'Izin';
    DateTime selectedDate = DateTime.now();
    final TextEditingController alasanController = TextEditingController();
    bool isSubmitting = false;

    final String? result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final double bottomInset =
                MediaQuery.of(context).viewInsets.bottom;
            final String kelasHeader =
                resolvedKelas.isNotEmpty && resolvedKelas != '-'
                    ? _formatKelasDisplay(resolvedKelas)
                    : '';

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Ajukan Izin / Sakit',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: isSubmitting
                            ? null
                            : () => Navigator.of(sheetContext).pop('cancelled'),
                        icon: const Icon(Icons.close, color: Colors.grey),
                      ),
                    ],
                  ),
                  Text(
                    kelasHeader.isNotEmpty
                        ? '$namaLengkap • $kelasHeader'
                        : namaLengkap,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: brightBlue,
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Jenis Ketidakhadiran:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: ['Izin', 'Sakit'].map((jenis) {
                      final bool isSel = selectedJenis == jenis;
                      return ChoiceChip(
                        label: Text(
                          jenis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isSel ? Colors.white : navyDark,
                          ),
                        ),
                        selected: isSel,
                        showCheckmark: false,
                        selectedColor:
                            jenis == 'Izin' ? brightBlue : orangeWarning,
                        backgroundColor: bgSoft,
                        onSelected: isSubmitting
                            ? null
                            : (_) {
                                setModalState(() => selectedJenis = jenis);
                              },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Tanggal:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Material(
                    color: bgSoft,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: isSubmitting
                          ? null
                          : () async {
                              final DateTime? picked = await showDatePicker(
                                context: sheetContext,
                                initialDate: selectedDate,
                                firstDate: DateTime(2024),
                                lastDate: DateTime(2030),
                                helpText: 'PILIH TANGGAL IZIN / SAKIT',
                                cancelText: 'Batal',
                                confirmText: 'Pilih',
                                fieldLabelText: 'Masukkan Tanggal',
                                errorFormatText: 'Format tanggal tidak valid.',
                                errorInvalidText: 'Tanggal di luar rentang.',
                              );
                              if (picked != null) {
                                setModalState(() => selectedDate = picked);
                              }
                            },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                              color: navyDark,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _formatFullIndonesianDate(selectedDate),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: navyDark,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: Color(0xFF64748B),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pengajuan berlaku untuk satu hari penuh (seluruh mata pelajaran pada tanggal dipilih).',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: alasanController,
                    enabled: !isSubmitting,
                    maxLines: 3,
                    minLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Alasan / Keterangan',
                      hintText: 'Tuliskan alasan ketidakhadiran Anda...',
                      alignLabelWithHint: true,
                      hintStyle: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF94A3B8),
                      ),
                      labelStyle: const TextStyle(
                        fontSize: 13.5,
                        color: Color(0xFF475569),
                        fontWeight: FontWeight.w600,
                      ),
                      floatingLabelStyle: const TextStyle(
                        fontSize: 13.5,
                        color: navyDark,
                        fontWeight: FontWeight.bold,
                      ),
                      filled: true,
                      fillColor: bgSoft,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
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
                        borderSide: const BorderSide(
                          color: navyDark,
                          width: 1.6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 46),
                            foregroundColor: navyDark,
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: isSubmitting
                              ? null
                              : () =>
                                  Navigator.of(sheetContext).pop('cancelled'),
                          child: const Text('Batal'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: navyDark,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 46),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  final String alasanVal =
                                      alasanController.text.trim();
                                  if (alasanVal.isEmpty) {
                                    NotificationService
                                        .scaffoldMessengerKey.currentState
                                        ?.showSnackBar(
                                      const SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: redDanger,
                                        content: Text(
                                          'Alasan / keterangan wajib diisi.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }

                                  setModalState(() => isSubmitting = true);
                                  try {
                                    final String tanggalKey =
                                        _formatDateKey(selectedDate);
                                    final String dailyDocId =
                                        '${uid}_$tanggalKey';
                                    final String tanggalLabel =
                                        _formatFullIndonesianDate(selectedDate);

                                    // Cek duplikasi pengajuan Izin/Sakit untuk tanggal yang sama
                                    bool alreadyExists = false;
                                    final DocumentSnapshot<Map<String, dynamic>>
                                        existingDirect = await FirebaseFirestore
                                            .instance
                                            .collection('izin')
                                            .doc(dailyDocId)
                                            .get()
                                            .timeout(
                                              const Duration(seconds: 5),
                                            );
                                    if (existingDirect.exists) {
                                      alreadyExists = true;
                                    } else {
                                      final QuerySnapshot<Map<String, dynamic>>
                                          existingByUser =
                                          await FirebaseFirestore.instance
                                              .collection('izin')
                                              .where('userId', isEqualTo: uid)
                                              .get()
                                              .timeout(
                                                const Duration(seconds: 5),
                                              );
                                      for (final d in existingByUser.docs) {
                                        final String existingKey =
                                            (d.data()['tanggalKey'] ?? '')
                                                .toString()
                                                .trim();
                                        if (existingKey == tanggalKey) {
                                          alreadyExists = true;
                                          break;
                                        }
                                      }
                                    }

                                    if (alreadyExists) {
                                      if (sheetContext.mounted) {
                                        Navigator.of(sheetContext)
                                            .pop('duplicate');
                                      }
                                      return;
                                    }

                                    final DateTime now = DateTime.now();
                                    final DateTime recordDateTime = DateTime(
                                      selectedDate.year,
                                      selectedDate.month,
                                      selectedDate.day,
                                      now.hour,
                                      now.minute,
                                    );
                                    final String normalizedClass =
                                        _normalizeClassName(resolvedKelas);

                                    final Map<String, dynamic> dailyPayload = {
                                      'tanggalKey': tanggalKey,
                                      'tanggalLabel': tanggalLabel,
                                      'jenis': selectedJenis,
                                      'status': selectedJenis,
                                      'alasan': alasanVal,
                                      'keterangan': alasanVal,
                                      'catatan_guru': alasanVal,
                                      'userId': uid,
                                      'siswa_id': uid,
                                      'userName': namaLengkap,
                                      'nama_lengkap': namaLengkap,
                                      'nama': namaLengkap,
                                      'nisn': nisnSiswa,
                                      'nisn_nip': nisnSiswa,
                                      'nis_nip': nisnSiswa,
                                      'kelas': resolvedKelas,
                                      'kelasNormalized': normalizedClass,
                                      'pengajuan_harian': true,
                                      'status_pengajuan': 'Tercatat',
                                      'waktu_absen':
                                          Timestamp.fromDate(recordDateTime),
                                      'createdAt': FieldValue.serverTimestamp(),
                                      'created_at':
                                          FieldValue.serverTimestamp(),
                                    };

                                    // 1. Simpan 1 dokumen tunggal harian di koleksi `izin`
                                    await FirebaseFirestore.instance
                                        .collection('izin')
                                        .doc(dailyDocId)
                                        .set(dailyPayload)
                                        .timeout(const Duration(seconds: 5));

                                    // 2. Simpan tepat 1 dokumen di `attendance_records` (tidak digandakan per mapel)
                                    await FirebaseFirestore.instance
                                        .collection('attendance_records')
                                        .doc('izin_$dailyDocId')
                                        .set({
                                      ...dailyPayload,
                                      'mapel': '$selectedJenis Harian',
                                      'mata_pelajaran': '$selectedJenis Harian',
                                      'jarak_meter': '-',
                                      'pengajuan_izin': true,
                                    }).timeout(const Duration(seconds: 5));

                                    // 3. Jika izin untuk hari ini, sinkronkan ke sesi kelas hari ini yang sudah dibuka Guru
                                    final String todayKey =
                                        _formatDateKey(DateTime.now());
                                    if (tanggalKey == todayKey &&
                                        normalizedClass.isNotEmpty) {
                                      try {
                                        final QuerySnapshot<
                                                Map<String, dynamic>>
                                            sessionsSnap =
                                            await FirebaseFirestore.instance
                                                .collection('sessions')
                                                .get()
                                                .timeout(
                                                  const Duration(seconds: 4),
                                                );
                                        for (final sDoc in sessionsSnap.docs) {
                                          final Map<String, dynamic> sData =
                                              sDoc.data();
                                          final String sClass =
                                              _normalizeClassName(
                                            (sData['kelas'] ?? '').toString(),
                                          );
                                          if (sClass != normalizedClass) {
                                            continue;
                                          }
                                          if (!_isSessionDocFromToday(sData)) {
                                            continue;
                                          }
                                          await FirebaseFirestore.instance
                                              .collection('sessions')
                                              .doc(sDoc.id)
                                              .collection('presensi')
                                              .doc(uid)
                                              .set(
                                            {
                                              ...dailyPayload,
                                              'uid': uid,
                                              'mapel': (sData['mapel'] ??
                                                      sData['mata_pelajaran'] ??
                                                      'Mata Pelajaran')
                                                  .toString(),
                                              'mata_pelajaran':
                                                  (sData['mata_pelajaran'] ??
                                                          sData['mapel'] ??
                                                          'Mata Pelajaran')
                                                      .toString(),
                                              'jarak_meter': '-',
                                              'pengajuan_izin': true,
                                            },
                                            SetOptions(merge: true),
                                          ).timeout(
                                            const Duration(seconds: 4),
                                          );
                                        }
                                      } catch (_) {
                                        // Sinkronisasi sesi aktif tetap akan ditarik otomatis oleh panel Guru
                                      }
                                    }

                                    if (sheetContext.mounted) {
                                      Navigator.of(sheetContext)
                                          .pop('submitted');
                                    }
                                  } catch (e) {
                                    if (sheetContext.mounted) {
                                      setModalState(() => isSubmitting = false);
                                    }
                                    NotificationService
                                        .scaffoldMessengerKey.currentState
                                        ?.showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        backgroundColor: redDanger,
                                        content: Text(
                                          'Gagal mengirim pengajuan: $e',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          icon: isSubmitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                          label: const Text(
                            'Kirim Pengajuan',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    alasanController.dispose();

    if (!mounted) return;
    if (result == 'duplicate') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: orangeWarning,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Anda sudah mengajukan Izin/Sakit untuk tanggal tersebut.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } else if (result == 'submitted') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Pengajuan $selectedJenis untuk ${_formatFullIndonesianDate(selectedDate)} berhasil dikirim dan tercatat.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }
  }

  List<Map<String, dynamic>> _mergeScheduleItems({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> sessionDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String kelasSiswa,
    required List<Map<String, dynamic>> attendanceList,
  }) {
    final String normalizedStudentClass = _normalizeClassName(kelasSiswa);
    final List<Map<String, dynamic>> items = [];
    final Set<String> seenScheduleKeys = {};
    final Set<String> matchedTodaySessionMapels = {};

    final DateTime now = DateTime.now();
    final String todayKey = _formatDateKey(now);
    final Set<String> attendedTodaySessionIds = <String>{};
    final Set<String> attendedTodayMapels = <String>{};
    bool hasDailyLeaveToday = false;

    for (final rec in attendanceList) {
      final String st = (rec['status'] ?? '').toString().trim();
      final String recKey = (rec['tanggalKey'] ?? '').toString().trim();
      final DateTime? recDt =
          rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
      final bool isTodayRec = recKey == todayKey ||
          (recDt != null && _isSameCalendarDay(recDt, now));
      if (!isTodayRec) continue;

      if (rec['isDailyLeave'] == true && (st == 'Izin' || st == 'Sakit')) {
        hasDailyLeaveToday = true;
      }
      if (st == 'Hadir' || st == 'Izin' || st == 'Sakit') {
        final String sid = (rec['sessionId'] ?? '').toString().trim();
        if (sid.isNotEmpty) attendedTodaySessionIds.add(sid);
        final String m = (rec['mapel'] ?? '').toString().trim().toLowerCase();
        if (m.isNotEmpty) attendedTodayMapels.add(m);
      }
    }

    bool matchesStudentClass(String rawDocClass) {
      if (normalizedStudentClass.isEmpty || normalizedStudentClass == '-') {
        return false;
      }
      final String normDoc = _normalizeClassName(rawDocClass);
      if (normDoc.isEmpty || normDoc == '-') return false;
      return normDoc == normalizedStudentClass;
    }

    final String actualTodayName = _dayNameFromDate(DateTime.now());

    // 1. Kumpulkan sesi nyata dari Guru pada hari ini untuk kelas siswa ini
    final Map<String, Map<String, dynamic>> todaySessionsByMapel = {};
    for (final doc in sessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      if (!matchesStudentClass(docClass)) continue;
      if (!_isSessionDocFromToday(data)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              '')
          .toString()
          .trim();
      if (mapel.isEmpty) continue;

      final bool isActive = _isSessionDocLive(data);
      final bool isClosed = _isSessionDocClosed(data);

      final String mapelKey = mapel.toLowerCase();
      final Map<String, dynamic>? existing = todaySessionsByMapel[mapelKey];
      // Sesi aktif selalu diprioritaskan daripada sesi yang sudah ditutup
      if (existing != null && existing['isActive'] == true && !isActive) {
        continue;
      }

      final String guru = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              'Guru Pengampu')
          .toString()
          .trim();
      final String ruang = (data['ruang'] ??
              data['ruangan'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String waktuMulai = (data['jamMulai'] ??
              data['waktu_mulai'] ??
              data['jam_mulai'] ??
              '')
          .toString()
          .trim();
      final String waktuSelesai = (data['jamSelesai'] ??
              data['waktu_tutup'] ??
              data['jam_selesai'] ??
              data['jam_tutup'] ??
              data['waktu_selesai'] ??
              '')
          .toString()
          .trim();
      final int pertemuanKe =
          int.tryParse((data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString()) ??
              1;

      todaySessionsByMapel[mapelKey] = {
        'id': doc.id,
        'mapel': mapel,
        'guru': guru.isNotEmpty ? guru : 'Guru Pengampu',
        'ruang': ruang.isNotEmpty ? ruang : kelasSiswa,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': pertemuanKe,
        'isActive': isActive,
        'isClosed': isClosed,
      };
    }

    // 2. Masukkan seluruh jadwal terstruktur dari koleksi `schedules` / `jadwal`
    for (final doc in scheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = (data['kelas'] ?? '').toString().trim();
      if (!matchesStudentClass(docClass)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              data['nama_mapel'] ??
              '')
          .toString()
          .trim();
      if (mapel.isEmpty) continue;

      final String rawHari = (data['hari'] ?? '').toString().trim();
      if (rawHari.isEmpty) continue;
      final String hari = _daftarHari.firstWhere(
        (h) => h.toLowerCase() == rawHari.toLowerCase(),
        orElse: () => rawHari,
      );

      final String guru = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              'Guru Pengampu')
          .toString()
          .trim();
      final String ruang = (data['ruangan'] ??
              data['ruang'] ??
              (docClass.isNotEmpty ? docClass : kelasSiswa))
          .toString()
          .trim();
      final String waktuMulai = (data['jamMulai'] ??
              data['jam_mulai'] ??
              data['waktu_mulai'] ??
              '')
          .toString()
          .trim();
      final String waktuSelesai = (data['jamSelesai'] ??
              data['jam_selesai'] ??
              data['waktu_tutup'] ??
              data['jam_tutup'] ??
              data['waktu_selesai'] ??
              '')
          .toString()
          .trim();
      final String waktuLabel = _formatScheduleTimeRange(
        rawWaktu: (data['waktu'] ?? '').toString(),
        startRaw: waktuMulai,
        endRaw: waktuSelesai,
      );

      final bool isToday = hari.toLowerCase() == actualTodayName.toLowerCase();
      final Map<String, dynamic>? liveOrClosedSession =
          isToday ? todaySessionsByMapel[mapel.toLowerCase()] : null;

      final bool hasLiveToday = liveOrClosedSession?['isActive'] == true;
      final bool hasClosedToday = liveOrClosedSession?['isClosed'] == true;
      final String matchedSessionId =
          (liveOrClosedSession?['id'] ?? '').toString().trim();
      final bool hasStudentAttendedToday = isToday &&
          (hasDailyLeaveToday ||
              (matchedSessionId.isNotEmpty &&
                  attendedTodaySessionIds.contains(matchedSessionId)) ||
              attendedTodayMapels.contains(mapel.toLowerCase()));
      if (liveOrClosedSession != null) {
        matchedTodaySessionMapels.add(mapel.toLowerCase());
      }

      final String status = _resolveScheduleStatus(
        dayName: hari,
        hasLiveGuruSessionToday: hasLiveToday,
        hasClosedGuruSessionToday: hasClosedToday,
        hasStudentAttendedToday: hasStudentAttendedToday,
        waktuSelesai: waktuSelesai,
      );

      final String dedupKey =
          '${hari.toLowerCase()}|${mapel.toLowerCase()}|${waktuMulai.toLowerCase()}';
      if (seenScheduleKeys.contains(dedupKey)) continue;
      seenScheduleKeys.add(dedupKey);

      items.add({
        'id': hasLiveToday
            ? (liveOrClosedSession?['id'] ?? doc.id).toString()
            : doc.id,
        'mapel': mapel,
        'guru': guru.isNotEmpty ? guru : 'Guru Pengampu',
        'ruang': ruang.isNotEmpty ? ruang : '-',
        'hari': hari,
        'waktu': waktuLabel,
        'waktuMulai': waktuMulai,
        'waktuSelesai': waktuSelesai,
        'pertemuanKe': liveOrClosedSession?['pertemuanKe'] ?? 1,
        'status': status,
        'isLive': hasLiveToday,
      });
    }

    // 3. Tambahkan sesi Guru hari ini yang belum terdaftar pada `schedules` (Senin–Jumat)
    if (_daftarHari.any(
      (h) => h.toLowerCase() == actualTodayName.toLowerCase(),
    )) {
      for (final entry in todaySessionsByMapel.entries) {
        if (matchedTodaySessionMapels.contains(entry.key)) continue;
        final Map<String, dynamic> sesi = entry.value;
        final String mapel = (sesi['mapel'] ?? '').toString();
        final String waktuMulai = (sesi['waktuMulai'] ?? '').toString();
        final String waktuSelesai = (sesi['waktuSelesai'] ?? '').toString();
        final String sid = (sesi['id'] ?? '').toString().trim();
        final bool hasStudentAttendedToday = hasDailyLeaveToday ||
            (sid.isNotEmpty && attendedTodaySessionIds.contains(sid)) ||
            attendedTodayMapels.contains(mapel.toLowerCase());
        final String status = _resolveScheduleStatus(
          dayName: actualTodayName,
          hasLiveGuruSessionToday: sesi['isActive'] == true,
          hasClosedGuruSessionToday: sesi['isClosed'] == true,
          hasStudentAttendedToday: hasStudentAttendedToday,
          waktuSelesai: waktuSelesai,
        );
        items.add({
          'id': sid,
          'mapel': mapel,
          'guru': (sesi['guru'] ?? 'Guru Pengampu').toString(),
          'ruang': (sesi['ruang'] ?? kelasSiswa).toString(),
          'hari': actualTodayName,
          'waktu': _formatScheduleTimeRange(
            rawWaktu: '',
            startRaw: waktuMulai,
            endRaw: waktuSelesai,
          ),
          'waktuMulai': waktuMulai,
          'waktuSelesai': waktuSelesai,
          'status': status,
          'isLive': sesi['isActive'] == true,
        });
      }
    }

    // Urutkan seluruh jadwal dari pagi ke siang berdasarkan jam mulai
    items.sort((a, b) {
      final int aMin = _parseHourMinuteToMinutes(
            (a['waktuMulai'] ?? a['waktu'] ?? '').toString(),
          ) ??
          9999;
      final int bMin = _parseHourMinuteToMinutes(
            (b['waktuMulai'] ?? b['waktu'] ?? '').toString(),
          ) ??
          9999;
      final int cmp = aMin.compareTo(bMin);
      if (cmp != 0) return cmp;
      return (a['mapel'] ?? '')
          .toString()
          .toLowerCase()
          .compareTo((b['mapel'] ?? '').toString().toLowerCase());
    });

    return items;
  }

  Map<String, dynamic>? _findDirectActiveSessionToday({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> sessionDocs,
    required String kelasSiswa,
  }) {
    final String normalizedStudentClass = _normalizeClassName(kelasSiswa);
    if (normalizedStudentClass.isEmpty || normalizedStudentClass == '-') {
      return null;
    }
    for (final doc in sessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass =
          _normalizeClassName((data['kelas'] ?? '').toString());
      if (docClass != normalizedStudentClass) continue;
      if (!_isSessionDocFromToday(data)) continue;
      if (_isSessionDocLive(data)) {
        final String mapel = (data['mataPelajaran'] ??
                data['mapel'] ??
                data['mata_pelajaran'] ??
                'Mata Pelajaran')
            .toString()
            .trim();
        final String waktuMulai = (data['jamMulai'] ??
                data['waktu_mulai'] ??
                data['jam_mulai'] ??
                '')
            .toString()
            .trim();
        final String waktuSelesai = (data['jamSelesai'] ??
                data['waktu_tutup'] ??
                data['jam_selesai'] ??
                data['jam_tutup'] ??
                '')
            .toString()
            .trim();
        final int pertemuanKe = int.tryParse(
              (data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString(),
            ) ??
            1;
        return {
          'id': doc.id,
          'mapel': mapel,
          'guru': (data['guruName'] ??
                  data['nama_guru'] ??
                  data['guru'] ??
                  'Guru Pengampu')
              .toString()
              .trim(),
          'ruang': (data['ruang'] ?? data['ruangan'] ?? kelasSiswa)
              .toString()
              .trim(),
          'hari': _dayNameFromDate(DateTime.now()),
          'waktu': _formatScheduleTimeRange(
            rawWaktu: '',
            startRaw: waktuMulai,
            endRaw: waktuSelesai,
          ),
          'pertemuanKe': pertemuanKe,
          'status': 'Berlangsung',
          'isLive': true,
        };
      }
    }
    return null;
  }

  Map<String, dynamic>? _pickNearestSchedule(
    List<Map<String, dynamic>> allSchedules,
  ) {
    if (allSchedules.isEmpty) return null;
    for (final item in allSchedules) {
      if (item['status'] == 'Berlangsung') return item;
    }
    final String today = _getTodayDayNameForFilter().toLowerCase();
    for (final item in allSchedules) {
      if ((item['hari'] ?? '').toString().toLowerCase() == today &&
          item['status'] == 'Akan Datang') {
        return item;
      }
    }
    for (final item in allSchedules) {
      if ((item['hari'] ?? '').toString().toLowerCase() == today) {
        return item;
      }
    }
    return allSchedules.first;
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String currentUid = currentUser?.uid ?? '';
    final String currentEmail = currentUser?.email ?? '';

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: currentUid.isNotEmpty
          ? FirebaseFirestore.instance
              .collection('users')
              .doc(currentUid)
              .snapshots()
          : null,
      builder: (context, userSnapshot) {
        String rawNama = currentUser?.displayName ?? '';
        String kelasSiswa = '-';
        String nisnSiswa = '-';

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final Map<String, dynamic>? rawUser = userSnapshot.data!.data();
          if (rawUser != null) {
            final String dbNama =
                (rawUser['nama_lengkap'] ?? rawUser['nama'] ?? '')
                    .toString()
                    .trim();
            final String dbKelas = (rawUser['kelas'] ??
                    rawUser['className'] ??
                    rawUser['class'] ??
                    '')
                .toString()
                .trim();
            final String dbNisn = (rawUser['nisn_nip'] ??
                    rawUser['nis_nip'] ??
                    rawUser['nisn'] ??
                    '')
                .toString()
                .trim();

            if (dbNama.isNotEmpty) rawNama = dbNama;
            if (dbKelas.isNotEmpty) kelasSiswa = dbKelas;
            if (dbNisn.isNotEmpty) nisnSiswa = dbNisn;
          }
        }

        final String namaLengkap =
            _formatCleanStudentName(rawNama, currentEmail);
        final String namaDepan = namaLengkap.split(' ').first;
        final String kelasDisplay = _formatKelasDisplay(kelasSiswa);

        final String nextListenKey = '$currentUid|$kelasSiswa';
        if (currentUid.isNotEmpty &&
            _lastNotificationListenKey != nextListenKey) {
          _lastNotificationListenKey = nextListenKey;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            NotificationService.startListeningForStudent(
              uid: currentUid,
              kelas: kelasSiswa,
            );
          });
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: currentUid.isNotEmpty
              ? FirebaseFirestore.instance
                  .collection('attendance_records')
                  .where('siswa_id', isEqualTo: currentUid)
                  .limit(50)
                  .snapshots()
              : null,
          builder: (context, attendanceSnapshot) {
            final List<Map<String, dynamic>> attendanceList = [];
            final Set<String> seenDailyLeaveKeys = <String>{};
            if (attendanceSnapshot.hasData &&
                attendanceSnapshot.data!.docs.isNotEmpty) {
              for (final doc in attendanceSnapshot.data!.docs) {
                final Map<String, dynamic> raw = doc.data();
                final bool isDailyLeave = raw['pengajuan_harian'] == true;
                final String tanggalKey =
                    (raw['tanggalKey'] ?? '').toString().trim();
                if (isDailyLeave && tanggalKey.isNotEmpty) {
                  if (seenDailyLeaveKeys.contains(tanggalKey)) continue;
                  seenDailyLeaveKeys.add(tanggalKey);
                }

                final String normalizedStatus =
                    _normalizeAttendanceStatusDisplay(
                  (raw['status'] ?? raw['jenis'] ?? 'Hadir').toString(),
                );
                final String rawMapel = (raw['mata_pelajaran'] ??
                        raw['mapel'] ??
                        (isDailyLeave
                            ? '$normalizedStatus Harian'
                            : 'Mata Pelajaran'))
                    .toString()
                    .trim();
                final String catatan = (raw['alasan'] ??
                        raw['catatan_guru'] ??
                        raw['keterangan'] ??
                        '')
                    .toString()
                    .trim();
                final dynamic rawTime =
                    raw['waktu_absen'] ?? raw['createdAt'] ?? raw['created_at'];
                final String tanggalLabel =
                    (raw['tanggalLabel'] ?? '').toString().trim();

                attendanceList.add({
                  'docId': doc.id,
                  'sessionId': (raw['sessionId'] ?? raw['session_id'] ?? '')
                      .toString()
                      .trim(),
                  'tanggalKey': tanggalKey,
                  'mapel': rawMapel.isNotEmpty ? rawMapel : 'Mata Pelajaran',
                  'status': normalizedStatus,
                  'waktuText': isDailyLeave && tanggalLabel.isNotEmpty
                      ? '$tanggalLabel • Satu Hari Penuh'
                      : _formatDateTimeHistory(rawTime),
                  'sortTime': _extractSortTime(rawTime),
                  'catatan': catatan,
                  'isDailyLeave': isDailyLeave,
                });
              }
            }

            attendanceList.sort((a, b) {
              final DateTime dtA = a['sortTime'] is DateTime
                  ? a['sortTime'] as DateTime
                  : DateTime.fromMillisecondsSinceEpoch(0);
              final DateTime dtB = b['sortTime'] is DateTime
                  ? b['sortTime'] as DateTime
                  : DateTime.fromMillisecondsSinceEpoch(0);
              return dtB.compareTo(dtA);
            });

            final int totalPertemuan = attendanceList.length;
            int hadirCount = 0;
            int alpaCount = 0;
            for (final rec in attendanceList) {
              final String st = (rec['status'] ?? '').toString().toLowerCase();
              if (st == 'hadir') {
                hadirCount++;
              } else if (st == 'alpha' || st == 'alpa') {
                alpaCount++;
              }
            }
            final double persentaseKehadiran =
                _safePercentage(hadirCount, totalPertemuan);
            final int sisaJatahAlpa =
                (maxAlphaPerSemester - alpaCount).clamp(0, maxAlphaPerSemester);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('sessions')
                  .snapshots(),
              builder: (context, sessionsSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('schedules')
                      .snapshots(),
                  builder: (context, schedulesSnapshot) {
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('jadwal')
                          .snapshots(),
                      builder: (context, jadwalSnapshot) {
                        final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                            combinedScheduleDocs = [
                          ...(schedulesSnapshot.data?.docs ?? const []),
                          ...(jadwalSnapshot.data?.docs ?? const []),
                        ];
                        final List<Map<String, dynamic>> allSchedules =
                            _mergeScheduleItems(
                          sessionDocs: sessionsSnapshot.data?.docs ?? const [],
                          scheduleDocs: combinedScheduleDocs,
                          kelasSiswa: kelasSiswa,
                          attendanceList: attendanceList,
                        );
                        final Map<String, dynamic>? activeSession = allSchedules
                                .where((s) => s['isLive'] == true)
                                .cast<Map<String, dynamic>?>()
                                .firstWhere((_) => true, orElse: () => null) ??
                            _findDirectActiveSessionToday(
                              sessionDocs:
                                  sessionsSnapshot.data?.docs ?? const [],
                              kelasSiswa: kelasSiswa,
                            );
                        final Map<String, dynamic>? nearestSchedule =
                            activeSession ?? _pickNearestSchedule(allSchedules);

                        final String todayKey = _formatDateKey(DateTime.now());
                        String? todayLeaveStatus;
                        for (final rec in attendanceList) {
                          final String st =
                              (rec['status'] ?? '').toString().trim();
                          final String recKey =
                              (rec['tanggalKey'] ?? '').toString().trim();
                          final DateTime? recDt = rec['sortTime'] is DateTime
                              ? rec['sortTime'] as DateTime
                              : null;
                          final bool isTodayRec = recKey == todayKey ||
                              (recDt != null &&
                                  _isSameCalendarDay(recDt, DateTime.now()));
                          if (isTodayRec && (st == 'Izin' || st == 'Sakit')) {
                            todayLeaveStatus = st;
                            break;
                          }
                        }

                        final String activeSessionDocId = activeSession != null
                            ? (activeSession['id'] ?? '').toString().trim()
                            : '';
                        final bool alreadyCheckedInActiveSession =
                            activeSessionDocId.isNotEmpty &&
                                attendanceList.any((rec) {
                                  final String recSessionId =
                                      (rec['sessionId'] ?? '').toString().trim();
                                  final String st =
                                      (rec['status'] ?? '').toString().trim();
                                  return recSessionId == activeSessionDocId &&
                                      st == 'Hadir';
                                });

                        return Scaffold(
                          backgroundColor: bgSoft,
                          appBar: _buildStudentAppBar(
                            namaLengkap: namaLengkap,
                            kelasDisplay: kelasDisplay,
                            uid: currentUid,
                            nisnSiswa: nisnSiswa,
                            kelasSiswa: kelasSiswa,
                            persentaseKehadiran: persentaseKehadiran,
                            totalCompletedSessions: totalPertemuan,
                          ),
                          body: Container(
                            width: double.infinity,
                            height: double.infinity,
                            color: navyDark,
                            child: Container(
                              width: double.infinity,
                              height: double.infinity,
                              decoration: const BoxDecoration(
                                color: bgSoft,
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(24),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ResponsiveContainer(
                                child: _currentIndex == 1
                                    ? _buildJadwalTab(
                                        allSchedules: allSchedules,
                                        kelasSiswa: kelasSiswa,
                                      )
                                    : _currentIndex == 2
                                        ? _buildRiwayatTab(
                                            attendanceList: attendanceList,
                                            totalPertemuan: totalPertemuan,
                                            persentaseKehadiran:
                                                persentaseKehadiran,
                                          )
                                        : _currentIndex == 3
                                            ? const ProfileScreen(
                                                isTeacher: false,
                                              )
                                            : _buildBerandaTab(
                                                namaDepan: namaDepan,
                                                kelasSiswa: kelasSiswa,
                                                totalPertemuan: totalPertemuan,
                                                persentaseKehadiran:
                                                    persentaseKehadiran,
                                                sisaJatahAlpa: sisaJatahAlpa,
                                                nearestSchedule:
                                                    nearestSchedule,
                                                activeSession: activeSession,
                                                todayLeaveStatus:
                                                    todayLeaveStatus,
                                                alreadyCheckedInActiveSession:
                                                    alreadyCheckedInActiveSession,
                                              ),
                              ),
                            ),
                          ),
                          bottomNavigationBar: BottomNavigationBar(
                            currentIndex: _currentIndex,
                            type: BottomNavigationBarType.fixed,
                            backgroundColor: Colors.white,
                            selectedItemColor: navyDark,
                            unselectedItemColor: const Color(0xFF64748B),
                            selectedLabelStyle: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                            unselectedLabelStyle: const TextStyle(
                              fontSize: 11,
                            ),
                            onTap: _openTab,
                            items: const [
                              BottomNavigationBarItem(
                                icon: Icon(Icons.home_outlined),
                                activeIcon: Icon(Icons.home_rounded),
                                label: 'Beranda',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.calendar_today_outlined),
                                activeIcon: Icon(Icons.calendar_today_rounded),
                                label: 'Jadwal',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.history_outlined),
                                activeIcon: Icon(Icons.history_rounded),
                                label: 'Riwayat',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.person_outline_rounded),
                                activeIcon: Icon(Icons.person_rounded),
                                label: 'Profil',
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  PreferredSizeWidget _buildStudentAppBar({
    required String namaLengkap,
    required String kelasDisplay,
    required String uid,
    required String nisnSiswa,
    required String kelasSiswa,
    required double persentaseKehadiran,
    required int totalCompletedSessions,
  }) {
    if (_currentIndex == 1) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Jadwal Pelajaran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              '$kelasDisplay • SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      );
    }

    if (_currentIndex == 2) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Kehadiran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
              '$kelasDisplay • SMA Negeri 2 Tondano',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 10, bottom: 10),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: navyDark,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () => _showAjukanIzinSheet(
                uid: uid,
                namaLengkap: namaLengkap,
                nisnSiswa: nisnSiswa,
                kelasSiswa: kelasSiswa,
              ),
              icon: const Icon(Icons.add_rounded, size: 16, color: navyDark),
              label: const Text(
                'Ajukan Izin',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: navyDark,
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (_currentIndex == 3) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Profil',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(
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
                  builder: (_) => SettingsMenuScreen(
                    role: 'siswa',
                    uid: uid,
                    nama: namaLengkap,
                    idNumber: nisnSiswa,
                    extraInfo: kelasSiswa,
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    // Tab 0 — Header Beranda Siswa + Lonceng Notifikasi Real-Time
    return AppBar(
      backgroundColor: navyDark,
      elevation: 0,
      automaticallyImplyLeading: false,
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Beranda',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          Text(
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
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('notifications')
              .orderBy('createdAt', descending: true)
              .limit(30)
              .snapshots(),
          builder: (context, notifSnap) {
            int unreadCount = 0;
            final docs = notifSnap.data?.docs ?? const [];
            for (final doc in docs) {
              final Map<String, dynamic> data = doc.data();
              if (NotificationService.matchesStudent(
                    data: data,
                    uid: uid,
                    studentKelas: kelasSiswa,
                  ) &&
                  NotificationService.isUnreadBy(data, uid)) {
                unreadCount++;
              }
            }
            if (totalCompletedSessions >= 1 && persentaseKehadiran < 75.0) {
              unreadCount++;
            }

            return IconButton(
              tooltip: 'Notifikasi',
              onPressed: () async {
                final bool? jumpToHome =
                    await Navigator.of(context, rootNavigator: true).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => StudentNotificationsScreen(
                      uid: uid,
                      studentKelas: kelasSiswa,
                      persentaseKehadiran: persentaseKehadiran,
                      totalCompletedSessions: totalCompletedSessions,
                    ),
                  ),
                );
                if (jumpToHome == true && mounted) {
                  _openTab(0);
                }
              },
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.notifications_outlined,
                    color: Colors.white,
                    size: 24,
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 17,
                          minHeight: 17,
                        ),
                        decoration: BoxDecoration(
                          color: redDanger,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: navyDark, width: 1.4),
                        ),
                        child: Center(
                          child: Text(
                            unreadCount > 9 ? '9+' : '$unreadCount',
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  // ==================== TAB 0: BERANDA SISWA ====================
  Widget _buildBerandaTab({
    required String namaDepan,
    required String kelasSiswa,
    required int totalPertemuan,
    required double persentaseKehadiran,
    required int sisaJatahAlpa,
    required Map<String, dynamic>? nearestSchedule,
    required Map<String, dynamic>? activeSession,
    required String? todayLeaveStatus,
    required bool alreadyCheckedInActiveSession,
  }) {
    final bool isBelowMinimum =
        totalPertemuan > 0 && persentaseKehadiran < 75.0;
    final Color progressColor = isBelowMinimum
        ? redDanger
        : (totalPertemuan > 0 && persentaseKehadiran < 80.0)
            ? orangeWarning
            : greenSuccess;

    final bool hasActiveSession = activeSession != null;
    final bool hasLeaveToday = todayLeaveStatus != null;
    final bool isGpsValid = _gpsReady &&
        !_isMockLocationBlocked &&
        _distanceToSchool <= _activeMaxRadius &&
        _gpsAccuracy <= _activeMaxAccuracy;
    final bool canStartPresence = hasActiveSession &&
        isGpsValid &&
        !hasLeaveToday &&
        !alreadyCheckedInActiveSession;

    final String? activeSubject = activeSession != null
        ? (activeSession['mapel'] ?? '').toString()
        : (nearestSchedule != null
            ? (nearestSchedule['mapel'] ?? '').toString()
            : null);
    final String? activeSessionId = activeSession != null
        ? (activeSession['id'] ?? '').toString()
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. KARTU SAPAAN
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: navyDark.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFEAF2FF),
                    border: Border.all(
                      color: brightBlue.withValues(alpha: 0.25),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    size: 32,
                    color: navyDark,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Halo, $namaDepan!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: navyDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Semangat belajar hari ini!',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF64748B),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (kelasSiswa.trim().isNotEmpty &&
                          kelasSiswa.trim() != '-') ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAF2FF),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.school_outlined,
                                size: 13,
                                color: brightBlue,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _formatKelasDisplay(kelasSiswa),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: navyDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. KARTU RINGKASAN KEHADIRAN (EARLY WARNING SYSTEM)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: navyDark.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      color: brightBlue,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Ringkasan Kehadiran',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: _safeProgress(persentaseKehadiran),
                            strokeWidth: 9,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor:
                                AlwaysStoppedAnimation<Color>(progressColor),
                          ),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${persentaseKehadiran.round()}%',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: navyDark,
                                    ),
                                  ),
                                ),
                                const Text(
                                  'Kehadiran',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        children: [
                          // Kotak 1: Status Batas Minimal 75%
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isBelowMinimum
                                  ? const Color(0xFFFEE2E2)
                                  : const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isBelowMinimum
                                      ? Icons.error_rounded
                                      : Icons.check_circle_rounded,
                                  color: isBelowMinimum
                                      ? redDanger
                                      : greenSuccess,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    totalPertemuan == 0
                                        ? 'Target kehadiran minimal 75%'
                                        : isBelowMinimum
                                            ? 'Di bawah batas minimal 75%'
                                            : 'Memenuhi batas minimal 75%',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isBelowMinimum
                                          ? redDanger
                                          : const Color(0xFF14532D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          // Kotak 2: Sisa Jatah Alpa Dinamis
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  color: orangeWarning,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Sisa Jatah Alpa: $sisaJatahAlpa Pertemuan',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF78350F),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 3. KARTU JADWAL TERDEKAT
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: navyDark.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.event_note_rounded,
                            color: navyDark,
                            size: 19,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Jadwal Terdekat',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _openTab(1),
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
                                  color: brightBlue,
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 17,
                                color: brightBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (nearestSchedule != null)
                  Material(
                    color: bgSoft,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _currentIndex = 1),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF2FF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _subjectIcon(
                                  (nearestSchedule['mapel'] ?? '').toString(),
                                ),
                                color: _subjectIconColor(
                                  (nearestSchedule['mapel'] ?? '').toString(),
                                ),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (nearestSchedule['mapel'] ??
                                            'Mata Pelajaran')
                                        .toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                      color: navyDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${nearestSchedule['waktu'] ?? '-'} • Ruang ${_formatRuangLabel((nearestSchedule['ruang'] ?? kelasSiswa).toString())}',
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
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: navyDark,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: bgSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.event_busy_rounded,
                          color: Color(0xFF94A3B8),
                          size: 22,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Belum ada jadwal atau sesi pelajaran yang dibuka saat ini.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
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

          // 4. BANNER STATUS GPS REAL-TIME
          _buildGpsStatusBanner(),
          const SizedBox(height: 14),

          // 4B. KARTU SESI PRESENSI AKTIF (Menyala khusus untuk kelas siswa ini)
          if (hasActiveSession) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: alreadyCheckedInActiveSession
                      ? greenSuccess.withValues(alpha: 0.5)
                      : brightBlue.withValues(alpha: 0.5),
                  width: 1.4,
                ),
                boxShadow: [
                  BoxShadow(
                    color: brightBlue.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: alreadyCheckedInActiveSession
                              ? const Color(0xFFDCFCE7)
                              : brightBlue,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          alreadyCheckedInActiveSession
                              ? 'SUDAH PRESENSI'
                              : 'SESI AKTIF',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: alreadyCheckedInActiveSession
                                ? const Color(0xFF15803D)
                                : Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pertemuan ke-${activeSession['pertemuanKe'] ?? 1}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (activeSession['mapel'] ?? 'Mata Pelajaran').toString(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Guru: ${activeSession['guru'] ?? 'Guru Pengampu'} • ${activeSession['waktu'] ?? '-'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 5. KONTROL PRESENSI SISWA (Izin/Sakit Harian / Sudah Presensi / PRESENSI SEKARANG)
          if (hasLeaveToday)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: todayLeaveStatus == 'Izin'
                    ? const Color(0xFFEAF2FF)
                    : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: todayLeaveStatus == 'Izin'
                      ? brightBlue.withValues(alpha: 0.4)
                      : orangeWarning.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    todayLeaveStatus == 'Izin'
                        ? Icons.assignment_turned_in_rounded
                        : Icons.medical_services_rounded,
                    color: todayLeaveStatus == 'Izin'
                        ? brightBlue
                        : const Color(0xFFB45309),
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Anda Tercatat $todayLeaveStatus Hari Ini',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: todayLeaveStatus == 'Izin'
                                ? navyDark
                                : const Color(0xFF78350F),
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Pengajuan harian berlaku untuk seluruh mata pelajaran hari ini. Anda tidak perlu melakukan presensi.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF475569),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          else if (alreadyCheckedInActiveSession)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: greenSuccess,
                  disabledBackgroundColor: greenSuccess,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: null,
                icon: const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                label: const Text(
                  'SUDAH PRESENSI',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            )
          else ...[
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: navyDark,
                  disabledBackgroundColor: const Color(0xFF94A3B8),
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white,
                  minimumSize: const Size(0, 52),
                  elevation: canStartPresence ? 2 : 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: canStartPresence
                    ? () => _bukaHalamanPresensi(
                          subject: activeSubject,
                          className: kelasSiswa != '-' ? kelasSiswa : null,
                          sessionId: activeSessionId,
                        )
                    : null,
                icon: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                label: const Text(
                  'PRESENSI SEKARANG',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
            if (!canStartPresence) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: Color(0xFF64748B),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      !hasActiveSession
                          ? 'Belum ada sesi presensi yang dibuka Guru untuk kelas Anda saat ini.'
                          : 'Pastikan GPS aktif dalam radius ${_activeMaxRadius.round()} m (akurasi <= ${_activeMaxAccuracy.round()} m) untuk presensi.',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildGpsStatusBanner() {
    Color bgColor = const Color(0xFFDCFCE7);
    Color borderColor = greenSuccess.withValues(alpha: 0.35);
    Color iconColor = greenSuccess;
    Color textColor = const Color(0xFF14532D);
    IconData iconData = Icons.check_circle_rounded;
    String statusText = 'GPS Terverifikasi • Dalam Radius Sekolah';

    if (_isCheckingGps) {
      bgColor = const Color(0xFFEAF2FF);
      borderColor = brightBlue.withValues(alpha: 0.3);
      iconColor = brightBlue;
      textColor = navyDark;
      iconData = Icons.gps_fixed_rounded;
      statusText = 'Memeriksa lokasi GPS SMA Negeri 2 Tondano...';
    } else if (_isMockLocationBlocked) {
      bgColor = const Color(0xFFFEE2E2);
      borderColor = redDanger.withValues(alpha: 0.35);
      iconColor = redDanger;
      textColor = redDanger;
      iconData = Icons.gpp_bad_rounded;
      statusText = 'Lokasi Palsu Terdeteksi • Matikan Pengaturan Pengembang';
    } else if (!_gpsReady || _gpsPermissionDenied) {
      bgColor = const Color(0xFFFEF3C7);
      borderColor = orangeWarning.withValues(alpha: 0.35);
      iconColor = orangeWarning;
      textColor = const Color(0xFF78350F);
      iconData = Icons.location_off_rounded;
      statusText = 'Layanan / Izin GPS Belum Aktif • Ketuk untuk Periksa';
    } else if (_distanceToSchool > _activeMaxRadius) {
      bgColor = const Color(0xFFFEE2E2);
      borderColor = redDanger.withValues(alpha: 0.35);
      iconColor = redDanger;
      textColor = redDanger;
      iconData = Icons.location_searching_rounded;
      statusText =
          'Di Luar Radius Sekolah (${_distanceToSchool.toStringAsFixed(0)} m • Maks ${_activeMaxRadius.round()} m)';
    } else if (_gpsAccuracy > _activeMaxAccuracy) {
      bgColor = const Color(0xFFFEF3C7);
      borderColor = orangeWarning.withValues(alpha: 0.35);
      iconColor = orangeWarning;
      textColor = const Color(0xFF78350F);
      iconData = Icons.gps_not_fixed_rounded;
      statusText =
          'Dalam Radius • Akurasi GPS ${_gpsAccuracy.toStringAsFixed(0)} m (Wajib <= ${_activeMaxAccuracy.round()} m)';
    }

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _refreshGpsStatus,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              if (_isCheckingGps)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: brightBlue,
                  ),
                )
              else
                Icon(iconData, color: iconColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  statusText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              if (!_isCheckingGps) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.refresh_rounded,
                  size: 16,
                  color: iconColor.withValues(alpha: 0.8),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ==================== TAB 1: JADWAL PELAJARAN ====================
  Widget _buildJadwalTab({
    required List<Map<String, dynamic>> allSchedules,
    required String kelasSiswa,
  }) {
    final List<Map<String, dynamic>> filteredSchedules = allSchedules.where((s) {
      final String day = (s['hari'] ?? '').toString().toLowerCase().trim();
      return day == _selectedHari.toLowerCase().trim();
    }).toList()
      ..sort((a, b) {
        final int aMin = _parseHourMinuteToMinutes(
              (a['waktuMulai'] ?? a['waktu'] ?? '').toString(),
            ) ??
            9999;
        final int bMin = _parseHourMinuteToMinutes(
              (b['waktuMulai'] ?? b['waktu'] ?? '').toString(),
            ) ??
            9999;
        final int cmp = aMin.compareTo(bMin);
        if (cmp != 0) return cmp;
        return (a['mapel'] ?? '')
            .toString()
            .toLowerCase()
            .compareTo((b['mapel'] ?? '').toString().toLowerCase());
      });

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. FILTER HARI (Senin - Jumat) proporsional tanpa terpotong di tepi layar
          Row(
            children: List<Widget>.generate(_daftarHari.length, (index) {
              final String hari = _daftarHari[index];
              final bool isSelected = _selectedHari == hari;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: index == _daftarHari.length - 1 ? 0 : 6,
                  ),
                  child: Material(
                    color: isSelected ? navyDark : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _selectedHari = hari),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected
                                ? navyDark
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              hari,
                              maxLines: 1,
                              style: TextStyle(
                                color: isSelected ? Colors.white : navyDark,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 16),

          // 2. DAFTAR KARTU MATA PELAJARAN REAL-TIME
          if (filteredSchedules.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 42,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada jadwal pelajaran untuk hari $_selectedHari. Jadwal kelas diatur oleh Administrator sekolah.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF475569),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredSchedules.length,
              itemBuilder: (context, index) {
                final Map<String, dynamic> item = filteredSchedules[index];
                final String mapel = (item['mapel'] ?? 'Mata Pelajaran').toString();
                final String guru = (item['guru'] ?? 'Guru Pengampu').toString();
                final String ruang = (item['ruang'] ?? kelasSiswa).toString();
                final String waktu = (item['waktu'] ?? '-').toString();
                final String status = (item['status'] ?? 'Terjadwal').toString();

                Color badgeBg = const Color(0xFFF1F5F9);
                Color badgeText = const Color(0xFF475569);
                if (status == 'Berlangsung') {
                  badgeBg = brightBlue;
                  badgeText = Colors.white;
                } else if (status == 'Selesai') {
                  badgeBg = const Color(0xFFDCFCE7);
                  badgeText = const Color(0xFF15803D);
                }

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: status == 'Berlangsung'
                          ? () {
                              final bool isGpsValid = _gpsReady &&
                                  !_isMockLocationBlocked &&
                                  _distanceToSchool <= _activeMaxRadius &&
                                  _gpsAccuracy <= _activeMaxAccuracy;
                              if (!isGpsValid) {
                                _refreshGpsStatus();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    behavior: SnackBarBehavior.floating,
                                    backgroundColor: orangeWarning,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    content: Text(
                                      'Pastikan GPS aktif dalam radius ${_activeMaxRadius.round()} m (akurasi <= ${_activeMaxAccuracy.round()} m) sebelum memulai presensi.',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                );
                                return;
                              }
                              _bukaHalamanPresensi(
                                subject: mapel,
                                className:
                                    kelasSiswa != '-' ? kelasSiswa : null,
                                sessionId: (item['id'] ?? '').toString(),
                              );
                            }
                          : null,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: status == 'Berlangsung'
                                ? brightBlue.withValues(alpha: 0.45)
                                : const Color(0xFFE2E8F0),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: navyDark.withValues(alpha: 0.03),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEAF2FF),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                _subjectIcon(mapel),
                                color: _subjectIconColor(mapel),
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          waktu,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Color(0xFF64748B),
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
                                          color: badgeBg,
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          status,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: badgeText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    mapel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: navyDark,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Guru: $guru',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Ruang: ${_formatRuangLabel(ruang)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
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
              },
            ),
        ],
      ),
    );
  }

  // ==================== TAB 2: RIWAYAT KEHADIRAN ====================
  Widget _buildRiwayatFilterCard({
    required String label,
    required int count,
    required Color bgColor,
    required Color textColor,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDarkFill = false,
  }) {
    final Color activeBorderColor = isDarkFill ? brightBlue : navyDark;
    final Color idleBorderColor = isDarkFill
        ? navyDark
        : textColor.withValues(alpha: 0.24);

    return Material(
      color: bgColor,
      elevation: isSelected ? 3 : 0,
      shadowColor: navyDark.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? activeBorderColor : idleBorderColor,
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight:
                        isSelected ? FontWeight.bold : FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRiwayatTab({
    required List<Map<String, dynamic>> attendanceList,
    required int totalPertemuan,
    required double persentaseKehadiran,
  }) {
    int hadirCount = 0;
    int izinCount = 0;
    int sakitCount = 0;
    int alpaCount = 0;

    for (final item in attendanceList) {
      final String stLower =
          (item['status'] ?? 'Hadir').toString().trim().toLowerCase();
      if (stLower == 'hadir') {
        hadirCount++;
      } else if (stLower == 'izin') {
        izinCount++;
      } else if (stLower == 'sakit') {
        sakitCount++;
      } else if (stLower == 'alpha' || stLower == 'alpa') {
        alpaCount++;
      }
    }

    final List<Map<String, dynamic>> filteredAttendance =
        attendanceList.where((item) {
      if (_selectedRiwayatFilter == 'Semua') return true;
      final String stLower =
          (item['status'] ?? 'Hadir').toString().trim().toLowerCase();
      if (_selectedRiwayatFilter == 'Hadir') return stLower == 'hadir';
      if (_selectedRiwayatFilter == 'Izin') return stLower == 'izin';
      if (_selectedRiwayatFilter == 'Sakit') return stLower == 'sakit';
      if (_selectedRiwayatFilter == 'Alpa') {
        return stLower == 'alpha' || stLower == 'alpa';
      }
      return true;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 2 KARTU RINGKASAN ATAS (Total Pertemuan & Kehadiran %)
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Total Pertemuan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$totalPertemuan',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 16,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Kehadiran',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${persentaseKehadiran.round()}%',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 2. KARTU FILTER STATUS INTERAKTIF (Semua, Hadir, Izin, Sakit, Alpa)
          Row(
            children: [
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Semua',
                  count: attendanceList.length,
                  bgColor: navyDark,
                  textColor: Colors.white,
                  isSelected: _selectedRiwayatFilter == 'Semua',
                  isDarkFill: true,
                  onTap: () =>
                      setState(() => _selectedRiwayatFilter = 'Semua'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Hadir',
                  count: hadirCount,
                  bgColor: const Color(0xFFDCFCE7),
                  textColor: const Color(0xFF15803D),
                  isSelected: _selectedRiwayatFilter == 'Hadir',
                  onTap: () =>
                      setState(() => _selectedRiwayatFilter = 'Hadir'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Izin',
                  count: izinCount,
                  bgColor: const Color(0xFFEAF2FF),
                  textColor: brightBlue,
                  isSelected: _selectedRiwayatFilter == 'Izin',
                  onTap: () =>
                      setState(() => _selectedRiwayatFilter = 'Izin'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Sakit',
                  count: sakitCount,
                  bgColor: const Color(0xFFFEF3C7),
                  textColor: const Color(0xFFB45309),
                  isSelected: _selectedRiwayatFilter == 'Sakit',
                  onTap: () =>
                      setState(() => _selectedRiwayatFilter = 'Sakit'),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _buildRiwayatFilterCard(
                  label: 'Alpa',
                  count: alpaCount,
                  bgColor: const Color(0xFFFEE2E2),
                  textColor: redDanger,
                  isSelected: _selectedRiwayatFilter == 'Alpa',
                  onTap: () =>
                      setState(() => _selectedRiwayatFilter = 'Alpa'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3. DAFTAR KARTU RIWAYAT REAL-TIME DARI FIRESTORE
          if (attendanceList.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 42,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Belum ada riwayat kehadiran tercatat.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Riwayat presensi maupun pengajuan izin Anda akan muncul otomatis secara langsung di sini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            )
          else if (filteredAttendance.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.filter_list_off_rounded,
                    size: 40,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Tidak ada riwayat berstatus "$_selectedRiwayatFilter".',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () =>
                        setState(() => _selectedRiwayatFilter = 'Semua'),
                    child: const Text(
                      'Tampilkan Semua Riwayat',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: brightBlue,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredAttendance.length,
              itemBuilder: (context, index) {
                final Map<String, dynamic> item = filteredAttendance[index];
                final String mapel =
                    (item['mapel'] ?? 'Mata Pelajaran').toString();
                final String waktuText =
                    (item['waktuText'] ?? '-').toString();
                final String status = _normalizeAttendanceStatusDisplay(
                  (item['status'] ?? 'Hadir').toString(),
                );
                final String catatan = (item['catatan'] ?? '').toString();

                final String stLower = status.toLowerCase();
                Color badgeBg = const Color(0xFFDCFCE7);
                Color badgeColor = const Color(0xFF15803D);
                IconData statusIcon = Icons.check_circle_rounded;

                if (stLower == 'izin') {
                  badgeBg = const Color(0xFFEAF2FF);
                  badgeColor = brightBlue;
                  statusIcon = Icons.assignment_turned_in_rounded;
                } else if (stLower == 'sakit') {
                  badgeBg = const Color(0xFFFEF3C7);
                  badgeColor = const Color(0xFFB45309);
                  statusIcon = Icons.medical_services_rounded;
                } else if (stLower == 'alpha' || stLower == 'alpa') {
                  badgeBg = const Color(0xFFFEE2E2);
                  badgeColor = redDanger;
                  statusIcon = Icons.cancel_rounded;
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: [
                      BoxShadow(
                        color: navyDark.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _subjectIcon(mapel),
                          color: _subjectIconColor(mapel),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mapel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              waktuText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            if (catatan.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                catatan,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontStyle: FontStyle.italic,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(statusIcon, size: 16, color: badgeColor),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

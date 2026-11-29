import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/data_migration_service.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/common/profile_shared_widgets.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/common/student_attendance_history_widgets.dart';
import '../shared/settings_menu_screen.dart';
import 'teacher_schedules_screen.dart';

class TeacherDashboardScreen extends StatefulWidget {
  const TeacherDashboardScreen({super.key});

  @override
  State<TeacherDashboardScreen> createState() => _TeacherDashboardScreenState();
}

class _TeacherDashboardScreenState extends State<TeacherDashboardScreen> {
  int _currentIndex = 0;

  static const double schoolLat = 1.3094;
  static const double schoolLng = 124.9069;

  SecuritySettings _securitySettings = SecuritySettingsService.cached;
  StreamSubscription<SecuritySettings>? _securitySub;

  // Warna Utama Sesuai Mockup VELORA
  static const Color navyDark = Color(0xFF0B2454);
  static const Color brightBlue = Color(0xFF1769D2);
  static const Color bgSoft = Color(0xFFF3F6FC);
  static const Color greenSuccess = Color(0xFF19B77A);
  static const Color orangeWarning = Color(0xFFF59E0B);
  static const Color redDanger = Color(0xFFDC2626);

  // Filter Semester & Kelas Mengajar (Murni dari profil Guru & jadwal di Firestore)
  String _selectedSemester = 'Ganjil';
  final List<String> _semesterList = const ['Ganjil', 'Genap'];

  String? _selectedClass;
  String? _selectedMapel;

  // Filter Halaman Rekap Kelas (Pertemuan ke-, Tanggal, Pencarian, & Status Chip)
  int _selectedPertemuan = 1;
  final List<int> _pertemuanList = List<int>.generate(16, (index) => index + 1);
  DateTime _selectedRekapDate = DateTime.now();
  String _selectedRekapChip = 'Semua';

  TimeOfDay _startTime = const TimeOfDay(hour: 7, minute: 30);
  TimeOfDay _endTime = const TimeOfDay(hour: 9, minute: 0);
  final Map<String, TimeOfDay> _customStartTimesByClass = <String, TimeOfDay>{};
  final Map<String, TimeOfDay> _customEndTimesByClass = <String, TimeOfDay>{};
  bool _isUpdatingSession = false;
  bool _isExporting = false;

  // Penyimpanan lokal sementara untuk koreksi cepat status presensi siswa
  final Map<String, Map<String, dynamic>> _localRekapOverrides = {};

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _securitySub = SecuritySettingsService.watchSettings().listen((settings) {
      if (mounted) {
        setState(() => _securitySettings = settings);
      }
    });
  }

  @override
  void dispose() {
    _securitySub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String _getDynamicGreeting() {
    final int hour = DateTime.now().hour;
    if (hour >= 4 && hour < 11) return 'Selamat Pagi,';
    if (hour >= 11 && hour < 15) return 'Selamat Siang,';
    if (hour >= 15 && hour < 18) return 'Selamat Sore,';
    return 'Selamat Malam,';
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final String hour = time.hour.toString().padLeft(2, '0');
    final String minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute WITA';
  }

  String _formatDateIndonesia(DateTime date) {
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
    final String day = date.day.toString().padLeft(2, '0');
    final String month = months[date.month - 1];
    return '$day $month ${date.year}';
  }

  String _formatDateTimeWita(DateTime? dt) {
    final DateTime target = dt ?? DateTime.now();
    final String datePart = _formatDateIndonesia(target);
    final String hour = target.hour.toString().padLeft(2, '0');
    final String minute = target.minute.toString().padLeft(2, '0');
    return '$datePart • $hour:$minute WITA';
  }

  String _formatTimestamp(dynamic timestampValue) {
    if (timestampValue is Timestamp) {
      final DateTime dt = timestampValue.toDate();
      final String hour = dt.hour.toString().padLeft(2, '0');
      final String minute = dt.minute.toString().padLeft(2, '0');
      return '$hour:$minute WITA';
    }
    if (timestampValue is String && timestampValue.isNotEmpty) {
      return timestampValue;
    }
    return '-';
  }

  String _formatFullTimestamp(dynamic timestampValue) {
    if (timestampValue is Timestamp) {
      return _formatDateTimeWita(timestampValue.toDate());
    }
    return _formatDateTimeWita(DateTime.now());
  }

  String _formatDateKey(DateTime date) {
    final String y = date.year.toString().padLeft(4, '0');
    final String m = date.month.toString().padLeft(2, '0');
    final String d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _normalizeClassName(String rawKelas) {
    return rawKelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  String _normalizeStatusDisplay(String rawStatus) {
    final String lower = rawStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpha' || lower == 'alpa') return 'Alpa';
    return rawStatus.trim().isNotEmpty ? rawStatus.trim() : 'Hadir';
  }

  String _extractLeaveDateKey(Map<String, dynamic> data) {
    final String directKey = (data['tanggalKey'] ?? '').toString().trim();
    if (directKey.isNotEmpty) return directKey;
    final dynamic ts =
        data['waktu_absen'] ?? data['createdAt'] ?? data['created_at'];
    if (ts is Timestamp) {
      return _formatDateKey(ts.toDate());
    }
    return '';
  }

  TimeOfDay? _parseTimeOfDayString(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return null;
    final int? h = int.tryParse(m.group(1) ?? '');
    final int? min = int.tryParse(m.group(2) ?? '');
    if (h == null || min == null || h < 0 || h > 23 || min < 0 || min > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: min);
  }

  String _formatHHmm(TimeOfDay time) {
    final String h = time.hour.toString().padLeft(2, '0');
    final String m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  bool _isSessionDocActive(Map<String, dynamic> data) {
    if (data['isActive'] == true) return true;
    if (data['isActive'] == false) return false;
    final String stSesi =
        (data['status_sesi'] ?? '').toString().trim().toLowerCase();
    final String st = (data['status'] ?? '').toString().trim().toLowerCase();
    return stSesi == 'aktif' || st == 'aktif' || st == 'dibuka';
  }

  bool _isSessionDocCompleted(Map<String, dynamic> data) {
    if (data['isActive'] == false) return true;
    final String stSesi =
        (data['status_sesi'] ?? '').toString().trim().toLowerCase();
    final String st = (data['status'] ?? '').toString().trim().toLowerCase();
    return stSesi == 'ditutup' || st == 'selesai' || st == 'ditutup';
  }

  bool _isSessionDocForToday(Map<String, dynamic> data) {
    final String todayKey = _formatDateKey(DateTime.now());
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) return docKey == todayKey;
    final dynamic ts =
        data['openedAt'] ?? data['waktu_buka'] ?? data['created_at'];
    if (ts is Timestamp) {
      return _formatDateKey(ts.toDate()) == todayKey;
    }
    return _isSessionDocActive(data);
  }

  static const List<String> _orderedWeekdays = <String>[
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];

  String _dayNameFromWeekday(int weekday) {
    if (weekday >= 1 && weekday <= 7) {
      return _orderedWeekdays[weekday - 1];
    }
    return 'Senin';
  }

  int _dayOrderIndex(String rawHari) {
    final String lower = rawHari.trim().toLowerCase();
    for (int i = 0; i < _orderedWeekdays.length; i++) {
      if (_orderedWeekdays[i].toLowerCase() == lower) {
        return i + 1;
      }
    }
    return 99;
  }

  int _parseScheduleStartMinutes(Map<String, dynamic> data) {
    final String raw = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            data['waktu'] ??
            '')
        .toString();
    final TimeOfDay? t = _parseTimeOfDayString(raw);
    if (t == null) return 9999;
    return (t.hour * 60) + t.minute;
  }

  String _formatScheduleRangeText(Map<String, dynamic> data) {
    final String start = (data['jamMulai'] ??
            data['jam_mulai'] ??
            data['waktu_mulai'] ??
            '')
        .toString()
        .trim();
    final String end = (data['jamSelesai'] ??
            data['jam_selesai'] ??
            data['waktu_tutup'] ??
            data['waktu_selesai'] ??
            '')
        .toString()
        .trim();
    if (start.isNotEmpty && end.isNotEmpty) {
      return '$start - $end WITA';
    }
    final String rawWaktu = (data['waktu'] ?? '').toString().trim();
    return rawWaktu.isNotEmpty ? rawWaktu : '-';
  }

  List<Map<String, dynamic>> _collectTeacherSchedules({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> scheduleDocs,
    required String teacherUid,
    required String teacherName,
  }) {
    final String lowerTeacherName = teacherName.trim().toLowerCase();
    final List<Map<String, dynamic>> result = <Map<String, dynamic>>[];

    for (final doc in scheduleDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docGuruId =
          (data['guruId'] ?? data['guru_id'] ?? data['guru_uid'] ?? '')
              .toString()
              .trim();
      final String docGuruName = (data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              data['guru_nama'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();

      final String rawHari = (data['hari'] ?? '').toString().trim();
      if (DataMigrationService.isWeekendDay(rawHari)) continue;

      final bool matchesTeacher =
          (teacherUid.isNotEmpty && docGuruId == teacherUid) ||
              (lowerTeacherName.isNotEmpty &&
                  docGuruName.isNotEmpty &&
                  docGuruName == lowerTeacherName);
      if (!matchesTeacher) continue;

      result.add(<String, dynamic>{...data, '_docId': doc.id});
    }

    result.sort((a, b) {
      final int dayCmp = _dayOrderIndex((a['hari'] ?? '').toString())
          .compareTo(_dayOrderIndex((b['hari'] ?? '').toString()));
      if (dayCmp != 0) return dayCmp;
      return _parseScheduleStartMinutes(a)
          .compareTo(_parseScheduleStartMinutes(b));
    });

    return result;
  }

  Map<String, dynamic>? _findTodayScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
    required String todayName,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;
    final String lowerToday = todayName.trim().toLowerCase();

    for (final data in teacherSchedules) {
      final String docClass =
          _normalizeClassName((data['kelas'] ?? '').toString());
      final String docHari =
          (data['hari'] ?? '').toString().trim().toLowerCase();
      if (docClass == normClass && docHari == lowerToday) {
        return data;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findNextUpcomingScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
    required int todayWeekday,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;

    final List<Map<String, dynamic>> classOnly = teacherSchedules.where((data) {
      return _normalizeClassName((data['kelas'] ?? '').toString()) == normClass;
    }).toList();
    if (classOnly.isEmpty) return null;

    classOnly.sort((a, b) {
      final int dayA = _dayOrderIndex((a['hari'] ?? '').toString());
      final int dayB = _dayOrderIndex((b['hari'] ?? '').toString());
      final int distA =
          dayA <= 7 ? ((dayA - todayWeekday + 7) % 7) : 99;
      final int distB =
          dayB <= 7 ? ((dayB - todayWeekday + 7) % 7) : 99;
      final int effA = distA == 0 ? 7 : distA;
      final int effB = distB == 0 ? 7 : distB;
      final int cmp = effA.compareTo(effB);
      if (cmp != 0) return cmp;
      return _parseScheduleStartMinutes(a)
          .compareTo(_parseScheduleStartMinutes(b));
    });
    return classOnly.first;
  }

  Map<String, dynamic>? _findAnyTeacherScheduleForClass({
    required List<Map<String, dynamic>> teacherSchedules,
    required String className,
  }) {
    final String normClass = _normalizeClassName(className);
    if (normClass.isEmpty) return null;
    for (final data in teacherSchedules) {
      if (_normalizeClassName((data['kelas'] ?? '').toString()) == normClass) {
        return data;
      }
    }
    return null;
  }

  Future<void> _openAllTeacherSchedulesPage({
    required String teacherUid,
    required String teacherName,
    required String activeClass,
  }) async {
    final String? selectedClass = await Navigator.of(
      context,
      rootNavigator: true,
    ).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => TeacherSchedulesScreen(
          teacherUid: teacherUid,
          teacherName: teacherName,
          activeClass: activeClass,
        ),
      ),
    );
    if (!mounted || selectedClass == null || selectedClass.trim().isEmpty) {
      return;
    }
    final String cleanClass = selectedClass.trim();
    setState(() {
      _selectedClass = cleanClass;
      _selectedMapel = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: navyDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          'Kelas aktif diubah ke $cleanClass.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  String _sessionDocIdForClass(String className) {
    final String sanitized =
        className.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
    return 'sesi_${sanitized}_p$_selectedPertemuan';
  }

  Future<void> _pickSessionTime({
    required bool isStart,
    required String activeClass,
    required TimeOfDay currentValue,
  }) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: currentValue,
      helpText: isStart
          ? 'PILIH WAKTU MULAI (WITA)'
          : 'PILIH WAKTU TUTUP (WITA)',
      cancelText: 'Batal',
      confirmText: 'Simpan',
      hourLabelText: 'Jam',
      minuteLabelText: 'Menit',
      errorInvalidText: 'Masukkan waktu yang valid',
    );

    if (picked == null || !mounted) return;

    setState(() {
      if (isStart) {
        _startTime = picked;
        _customStartTimesByClass[activeClass] = picked;
      } else {
        _endTime = picked;
        _customEndTimesByClass[activeClass] = picked;
      }
    });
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

  int _parseSafeInt(dynamic rawVal, {int fallback = 100}) {
    if (rawVal is num) {
      if (rawVal.isNaN || rawVal.isInfinite) return fallback;
      return rawVal.round().clamp(0, 100);
    }
    if (rawVal != null) {
      final double? parsedDouble = double.tryParse(rawVal.toString().trim());
      if (parsedDouble != null &&
          !parsedDouble.isNaN &&
          !parsedDouble.isInfinite) {
        return parsedDouble.round().clamp(0, 100);
      }
    }
    return fallback;
  }

  Future<void> _pickRekapDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedRekapDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
      helpText: 'PILIH TANGGAL REKAPITULASI',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      fieldLabelText: 'Masukkan Tanggal',
      errorFormatText: 'Format tanggal tidak valid.',
      errorInvalidText: 'Tanggal di luar rentang.',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedRekapDate = picked;
    });
  }

  Future<void> _syncDailyLeavesIntoSession({
    required String sessionDocId,
    required String kelasTerpilih,
    required String teacherMapel,
  }) async {
    final String todayKey = _formatDateKey(DateTime.now());
    final String targetNormClass = _normalizeClassName(kelasTerpilih);
    if (targetNormClass.isEmpty) return;

    try {
      final QuerySnapshot<Map<String, dynamic>> leaveSnap =
          await FirebaseFirestore.instance
              .collection('izin')
              .where('tanggalKey', isEqualTo: todayKey)
              .get()
              .timeout(const Duration(seconds: 4));

      if (leaveSnap.docs.isEmpty) return;

      for (final leaveDoc in leaveSnap.docs) {
        final Map<String, dynamic> lData = leaveDoc.data();
        final String lClass = _normalizeClassName(
          (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
        );
        if (lClass != targetNormClass) continue;

        final bool isFullDayLeave = lData['pengajuan_harian'] != false;
        if (!isFullDayLeave) {
          final String leaveMapel = (lData['mataPelajaran'] ??
                  lData['mata_pelajaran'] ??
                  lData['mapel'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (leaveMapel.isNotEmpty &&
              leaveMapel != teacherMapel.trim().toLowerCase()) {
            continue;
          }
        }

        final String studentUid =
            (lData['userId'] ?? lData['siswa_id'] ?? '').toString().trim();
        if (studentUid.isEmpty) continue;

        // Pastikan siswa masih berstatus Aktif sebelum dicatat ke sesi hari ini
        bool isInactive = false;
        try {
          final DocumentSnapshot<Map<String, dynamic>> uDoc =
              await FirebaseFirestore.instance
                  .collection('users')
                  .doc(studentUid)
                  .get()
                  .timeout(const Duration(seconds: 3));
          final Map<String, dynamic>? uData = uDoc.data();
          if (uData != null) {
            final String stAkun =
                (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
                    .toString()
                    .trim()
                    .toLowerCase();
            isInactive = stAkun == 'lulus' ||
                stAkun == 'nonaktif' ||
                stAkun == 'non-aktif' ||
                stAkun == 'tidak aktif';
          }
        } catch (_) {}
        if (isInactive) continue;

        final String jenis = _normalizeStatusDisplay(
          (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
        );
        final String nama =
            (lData['userName'] ?? lData['nama_lengkap'] ?? lData['nama'] ?? 'Siswa')
                .toString()
                .trim();
        final String nisn =
            (lData['nisn'] ?? lData['nisn_nip'] ?? lData['nis_nip'] ?? '-')
                .toString()
                .trim();
        final String alasan =
            (lData['alasan'] ?? lData['keterangan'] ?? lData['catatan_guru'] ?? '')
                .toString()
                .trim();

        await FirebaseFirestore.instance
            .collection('sessions')
            .doc(sessionDocId)
            .collection('presensi')
            .doc(studentUid)
            .set(
          {
            'uid': studentUid,
            'siswa_id': studentUid,
            'nama_lengkap': nama,
            'nama': nama,
            'nisn_nip': nisn,
            'nis_nip': nisn,
            'nisn': nisn,
            'kelas': kelasTerpilih,
            'mapel': teacherMapel,
            'mata_pelajaran': teacherMapel,
            'pertemuan_ke': _selectedPertemuan,
            'status': jenis,
            'jenis': jenis,
            'catatan_guru': alasan,
            'keterangan': alasan,
            'tanggalKey': todayKey,
            'pengajuan_harian': true,
            'jarak_meter': '-',
            'waktu_absen':
                lData['waktu_absen'] ?? lData['createdAt'] ?? FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        ).timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Tetap sinkron secara real-time melalui stream izin di tampilan Guru
    }
  }

  Future<void> _markAbsentStudentsAsAlpa({
    required String sessionDocId,
    required String kelasTerpilih,
    required String teacherMapel,
    required int pertemuanKe,
  }) async {
    final String todayKey = _formatDateKey(DateTime.now());
    final String targetNormClass = _normalizeClassName(kelasTerpilih);
    if (targetNormClass.isEmpty) return;

    try {
      final FirebaseFirestore db = FirebaseFirestore.instance;

      // 1. Ambil seluruh siswa kelas ini yang berstatus Aktif (kecualikan Lulus/Nonaktif)
      final QuerySnapshot<Map<String, dynamic>> studentsSnap = await db
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get()
          .timeout(const Duration(seconds: 5));

      // 2. Ambil daftar presensi yang sudah masuk pada sesi ini
      final QuerySnapshot<Map<String, dynamic>> presensiSnap = await db
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .get()
          .timeout(const Duration(seconds: 5));

      final Set<String> recordedKeys = <String>{};
      for (final pDoc in presensiSnap.docs) {
        recordedKeys.add(pDoc.id);
        final Map<String, dynamic> pData = pDoc.data();
        final String pUid =
            (pData['userId'] ?? pData['uid'] ?? pData['siswa_id'] ?? '')
                .toString()
                .trim();
        final String pNisn = (pData['nisn'] ??
                pData['nisn_nip'] ??
                pData['nis_nip'] ??
                '')
            .toString()
            .trim();
        if (pUid.isNotEmpty) recordedKeys.add(pUid);
        if (pNisn.isNotEmpty && pNisn != '-') recordedKeys.add(pNisn);
      }

      // 3. Ambil daftar siswa dengan pengajuan Izin/Sakit harian pada tanggal hari ini
      final QuerySnapshot<Map<String, dynamic>> leaveSnap = await db
          .collection('izin')
          .where('tanggalKey', isEqualTo: todayKey)
          .get()
          .timeout(const Duration(seconds: 5));

      final Set<String> leaveKeys = <String>{};
      for (final lDoc in leaveSnap.docs) {
        final Map<String, dynamic> lData = lDoc.data();
        final String lClass = _normalizeClassName(
          (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
        );
        if (lClass != targetNormClass) continue;

        final bool isFullDayLeave = lData['pengajuan_harian'] != false;
        if (!isFullDayLeave) {
          final String leaveMapel = (lData['mataPelajaran'] ??
                  lData['mata_pelajaran'] ??
                  lData['mapel'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (leaveMapel.isNotEmpty &&
              leaveMapel != teacherMapel.trim().toLowerCase()) {
            continue;
          }
        }
        final String lUid =
            (lData['userId'] ?? lData['siswa_id'] ?? '').toString().trim();
        final String lNisn =
            (lData['nisn'] ?? lData['nisn_nip'] ?? '').toString().trim();
        if (lUid.isNotEmpty) leaveKeys.add(lUid);
        if (lNisn.isNotEmpty && lNisn != '-') leaveKeys.add(lNisn);
      }

      for (final uDoc in studentsSnap.docs) {
        final Map<String, dynamic> uData = uDoc.data();
        final String uClass = _normalizeClassName(
          (uData['kelas'] ?? uData['className'] ?? uData['class'] ?? '')
              .toString(),
        );
        if (uClass != targetNormClass) continue;

        final String stAkun =
            (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
                .toString()
                .trim()
                .toLowerCase();
        if (stAkun == 'lulus' ||
            stAkun == 'nonaktif' ||
            stAkun == 'non-aktif' ||
            stAkun == 'tidak aktif') {
          continue;
        }

        final String studentUid = uDoc.id;
        final String nisn = (uData['nisn_nip'] ??
                uData['nis_nip'] ??
                uData['nisn'] ??
                '-')
            .toString()
            .trim();
        if (recordedKeys.contains(studentUid) ||
            (nisn != '-' && recordedKeys.contains(nisn))) {
          continue;
        }
        if (leaveKeys.contains(studentUid) ||
            (nisn != '-' && leaveKeys.contains(nisn))) {
          continue;
        }

        final String nama =
            (uData['nama_lengkap'] ?? uData['nama'] ?? 'Siswa')
                .toString()
                .trim();

        final Map<String, dynamic> alpaPayload = <String, dynamic>{
          'sessionId': sessionDocId,
          'session_id': sessionDocId,
          'userId': studentUid,
          'uid': studentUid,
          'siswa_id': studentUid,
          'userName': nama,
          'nama_lengkap': nama,
          'nama': nama,
          'nisn': nisn,
          'nisn_nip': nisn,
          'nis_nip': nisn,
          'kelas': kelasTerpilih,
          'mataPelajaran': teacherMapel,
          'mapel': teacherMapel,
          'mata_pelajaran': teacherMapel,
          'pertemuanKe': pertemuanKe,
          'pertemuan_ke': pertemuanKe,
          'tanggalKey': todayKey,
          'status': 'Alpa',
          'jarak_meter': '-',
          'persentase': 0,
          'catatan_guru': 'Tidak melakukan presensi hingga sesi ditutup',
          'waktuPresensi': FieldValue.serverTimestamp(),
          'waktu_absen': FieldValue.serverTimestamp(),
        };

        await db
            .collection('sessions')
            .doc(sessionDocId)
            .collection('presensi')
            .doc(studentUid)
            .set(alpaPayload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));

        await db
            .collection('attendance_records')
            .doc('alpa_${sessionDocId}_$studentUid')
            .set(alpaPayload, SetOptions(merge: true))
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Tetap selesaikan penutupan sesi meskipun koneksi lambat
    }
  }

  Future<void> _toggleClassSession({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required String kelasTerpilih,
    required bool currentlyOpen,
    required String? existingActiveSessionId,
    required int targetPertemuan,
    required String scheduledHari,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) async {
    if (kelasTerpilih.trim().isEmpty || kelasTerpilih == '-') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          content: Text('Pilih kelas mengajar terlebih dahulu.'),
        ),
      );
      return;
    }

    setState(() {
      _isUpdatingSession = true;
    });

    final User? currentUser = FirebaseAuth.instance.currentUser;
    final String jamMulaiHHmm = _formatHHmm(effectiveStartTime);
    final String jamSelesaiHHmm = _formatHHmm(effectiveEndTime);
    final String waktuMulaiStr = _formatTimeOfDay(effectiveStartTime);
    final String waktuTutupStr = _formatTimeOfDay(effectiveEndTime);
    final String todayKey = _formatDateKey(DateTime.now());
    final String normClass = _normalizeClassName(kelasTerpilih);
    final bool nextOpen = !currentlyOpen;
    bool reusedExistingSession = false;

    try {
      if (nextOpen) {
        // Cegah sesi ganda: periksa apakah kelas & mapel ini sudah memiliki sesi aktif hari ini
        String targetSessionDocId = '';
        final QuerySnapshot<Map<String, dynamic>> existingSessions =
            await FirebaseFirestore.instance
                .collection('sessions')
                .where('tanggalKey', isEqualTo: todayKey)
                .get()
                .timeout(const Duration(seconds: 4));

        for (final doc in existingSessions.docs) {
          final Map<String, dynamic> sData = doc.data();
          final String sClass =
              _normalizeClassName((sData['kelas'] ?? '').toString());
          final String sMapel = (sData['mataPelajaran'] ??
                  sData['mapel'] ??
                  sData['mata_pelajaran'] ??
                  '')
              .toString()
              .trim()
              .toLowerCase();
          if (sClass == normClass &&
              sMapel == teacherMapel.trim().toLowerCase() &&
              _isSessionDocActive(sData)) {
            targetSessionDocId = doc.id;
            reusedExistingSession = true;
            break;
          }
        }

        if (targetSessionDocId.isEmpty) {
          final String sanitizedClass = kelasTerpilih
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '_');
          final String sanitizedMapel = teacherMapel
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '_');
          targetSessionDocId =
              'sesi_${sanitizedClass}_${sanitizedMapel}_${todayKey}_p$targetPertemuan';

          final DocumentReference<Map<String, dynamic>> sessionRef =
              FirebaseFirestore.instance
                  .collection('sessions')
                  .doc(targetSessionDocId);

          await sessionRef.set({
            'session_id': targetSessionDocId,
            'kelas': kelasTerpilih,
            'kelasNormalized': normClass,
            'mataPelajaran': teacherMapel,
            'mapel': teacherMapel,
            'mata_pelajaran': teacherMapel,
            'guruId': currentUser?.uid ?? '-',
            'guru_id': currentUser?.uid ?? '-',
            'id_guru': currentUser?.uid ?? '-',
            'guruName': teacherName,
            'nama_guru': teacherName,
            'nip': nipGuru,
            'tanggalKey': todayKey,
            'hari': scheduledHari,
            'jamMulai': jamMulaiHHmm,
            'jamSelesai': jamSelesaiHHmm,
            'waktu_mulai': waktuMulaiStr,
            'waktu_tutup': waktuTutupStr,
            'pertemuanKe': targetPertemuan,
            'pertemuan_ke': targetPertemuan,
            'semester': 'Semester $_selectedSemester',
            'status': 'aktif',
            'status_sesi': 'aktif',
            'isActive': true,
            'openedAt': FieldValue.serverTimestamp(),
            'waktu_buka': FieldValue.serverTimestamp(),
            'lokasi_pusat': '$schoolLat, $schoolLng',
            'radius_meter': SecuritySettingsService.cached.schoolRadiusMeters,
            'created_at': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));

          // Kirim notifikasi real-time ke seluruh siswa di kelas tersebut
          await NotificationService.sendSessionOpenedNotification(
            kelas: kelasTerpilih,
            mataPelajaran: teacherMapel,
            guruName: teacherName,
            sessionId: targetSessionDocId,
            pertemuanKe: targetPertemuan,
          );

          await FirebaseFirestore.instance.collection('audit_logs').add({
            'action':
                'Membuka sesi $teacherMapel ($kelasTerpilih • Pertemuan $targetPertemuan)',
            'actor_name': teacherName,
            'actor_role': 'Guru',
            'kelas': kelasTerpilih,
            'mataPelajaran': teacherMapel,
            'pertemuan': targetPertemuan,
            'category': 'Sesi',
            'badge': 'Sesi',
            'timestamp': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 3));
        }

        // Sinkronisasi otomatis pengajuan Izin/Sakit harian siswa kelas ini ke sesi aktif
        await _syncDailyLeavesIntoSession(
          sessionDocId: targetSessionDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
        );
      } else {
        final String targetDocId =
            (existingActiveSessionId != null && existingActiveSessionId.isNotEmpty)
                ? existingActiveSessionId
                : _sessionDocIdForClass(kelasTerpilih);

        // 1. Pastikan siswa dengan izin/sakit harian tetap tercatat Izin/Sakit (bukan Alpa)
        await _syncDailyLeavesIntoSession(
          sessionDocId: targetDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
        );

        // 2. Catat Alpa otomatis untuk siswa Aktif yang belum presensi & tidak Izin/Sakit hari ini
        await _markAbsentStudentsAsAlpa(
          sessionDocId: targetDocId,
          kelasTerpilih: kelasTerpilih,
          teacherMapel: teacherMapel,
          pertemuanKe: targetPertemuan,
        );

        // 3. Perbarui dokumen sesi menjadi selesai
        await FirebaseFirestore.instance
            .collection('sessions')
            .doc(targetDocId)
            .set({
          'status': 'selesai',
          'status_sesi': 'ditutup',
          'isActive': false,
          'closedAt': FieldValue.serverTimestamp(),
          'closed_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));

        await FirebaseFirestore.instance.collection('audit_logs').add({
          'action':
              'Menutup sesi $teacherMapel ($kelasTerpilih • Pertemuan $targetPertemuan)',
          'actor_name': teacherName,
          'actor_role': 'Guru',
          'kelas': kelasTerpilih,
          'mataPelajaran': teacherMapel,
          'pertemuan': targetPertemuan,
          'category': 'Sesi',
          'badge': 'Sesi',
          'timestamp': FieldValue.serverTimestamp(),
        }).timeout(const Duration(seconds: 3));
      }
    } catch (_) {
      // Tetap perbarui status UI lokal meskipun koneksi lambat
    }

    if (!mounted) return;

    setState(() {
      _isUpdatingSession = false;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: nextOpen ? greenSuccess : navyDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        content: Text(
          nextOpen
              ? (reusedExistingSession
                  ? 'Menampilkan sesi aktif $teacherMapel ($kelasTerpilih) hari ini.'
                  : 'Sesi $teacherMapel ($kelasTerpilih) dibuka ($waktuMulaiStr - $waktuTutupStr) & notifikasi dikirim ke siswa.')
              : 'Sesi $teacherMapel ($kelasTerpilih) ditutup. Siswa yang tidak hadir dicatat Alpa.',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _updateStudentStatusQuickly({
    required Map item,
    required String newStatus,
    required String teacherMapel,
    required String activeClass,
    String? customNote,
  }) async {
    final String docId = (item['docId'] ?? '').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String catatanText =
        customNote ?? (item['catatan'] ?? '').toString();

    final String normalizedNewStatus = _normalizeStatusDisplay(newStatus);

    int basePersentase = _parseSafeInt(item['persentase'], fallback: 90);
    if (normalizedNewStatus == 'Alpa' && basePersentase >= 75) {
      basePersentase = 70;
    } else if (normalizedNewStatus == 'Hadir' && basePersentase < 75) {
      basePersentase = 85;
    }

    setState(() {
      _localRekapOverrides[nisn] = {
        'status': normalizedNewStatus,
        'catatan': catatanText,
        'persentase': basePersentase,
        'waktu': normalizedNewStatus == 'Hadir'
            ? (item['waktu'] != '-' ? item['waktu'] : '07:40 WITA')
            : '-',
      };
    });

    try {
      final String sessionDocId = _sessionDocIdForClass(activeClass);
      final String studentUid = (item['uid'] ?? docId).toString().trim();
      final String targetRecordId = docId.isNotEmpty
          ? docId
          : 'rekap_${activeClass.replaceAll(' ', '_')}_$nisn';

      final Map<String, dynamic> payload = {
        if (studentUid.isNotEmpty) ...{
          'siswa_id': studentUid,
          'userId': studentUid,
          'uid': studentUid,
        },
        'nama_lengkap': nama,
        'nama': nama,
        'nisn_nip': nisn,
        'nis_nip': nisn,
        'nisn': nisn,
        'kelas': activeClass,
        'mapel': teacherMapel,
        'mataPelajaran': teacherMapel,
        'mata_pelajaran': teacherMapel,
        'pertemuan_ke': _selectedPertemuan,
        'pertemuanKe': _selectedPertemuan,
        'tanggalKey': _formatDateKey(_selectedRekapDate),
        'status': normalizedNewStatus,
        'catatan_guru': catatanText,
        'persentase': basePersentase,
        'dikoreksi_oleh_guru': true,
        'waktu_koreksi': FieldValue.serverTimestamp(),
        'waktu_absen': FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .doc(targetRecordId)
          .set(payload, SetOptions(merge: true))
          .timeout(const Duration(seconds: 3));

      await FirebaseFirestore.instance
          .collection('attendance_records')
          .doc(targetRecordId)
          .set(payload, SetOptions(merge: true))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Perubahan lokal tetap tersimpan di layar meskipun sedang luring
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: greenSuccess,
        content: Text(
          'Status kehadiran $nama ($nisn) diperbarui menjadi $normalizedNewStatus.',
        ),
      ),
    );
  }

  Future<void> _showManualOverrideSheet(
    Map item,
    String teacherMapel,
    String activeClass,
  ) async {
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String kelas = (item['kelas'] ?? activeClass).toString();
    String initialStatus = _normalizeStatusDisplay(
      (item['status'] ?? 'Hadir').toString(),
    );
    if (initialStatus != 'Hadir' &&
        initialStatus != 'Izin' &&
        initialStatus != 'Sakit' &&
        initialStatus != 'Alpa') {
      initialStatus = 'Hadir';
    }

    final ({String status, String note})? result =
        await Navigator.of(context, rootNavigator: true)
            .push<({String status, String note})>(
      MaterialPageRoute<({String status, String note})>(
        builder: (_) => _ManualAttendanceOverridePage(
          studentName: nama,
          studentNisn: nisn,
          studentClass: kelas,
          teacherMapel: teacherMapel,
          initialStatus: initialStatus,
          initialNote: (item['catatan'] ?? '').toString(),
        ),
      ),
    );

    if (result == null) return;

    await _updateStudentStatusQuickly(
      item: item,
      newStatus: result.status,
      teacherMapel: teacherMapel,
      activeClass: activeClass,
      customNote: result.note,
    );
  }

  String _sanitizeFileNamePart(String input) {
    final String cleaned = input
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return cleaned.isEmpty ? 'Data' : cleaned;
  }

  Future<void> _exportAttendanceReport({
    required String teacherName,
    required String teacherMapel,
    required String activeClass,
    required List<Map<String, dynamic>> students,
  }) async {
    if (_isExporting) return;

    if (students.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: const Text(
            'Belum ada data kehadiran siswa untuk diekspor.',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
      return;
    }

    _isExporting = true;

    try {
      final String tanggalSesi = _formatDateIndonesia(_selectedRekapDate);
      final List<List<dynamic>> rows = <List<dynamic>>[
        ['LAPORAN REKAPITULASI KEHADIRAN SISWA'],
        ['Nama Sekolah', 'SMA Negeri 2 Tondano'],
        ['Nama Guru', teacherName],
        ['Mata Pelajaran', teacherMapel],
        ['Kelas Mengajar', activeClass],
        ['Pertemuan Ke-', _selectedPertemuan],
        ['Tanggal Sesi', tanggalSesi],
        <dynamic>[],
        ['No', 'Nama Siswa', 'NISN', 'Status Kehadiran', 'Jam Presensi WITA'],
      ];

      final List<Map<String, dynamic>> sortedStudents =
          List<Map<String, dynamic>>.from(students)
            ..sort(
              (a, b) => (a['nama'] ?? '')
                  .toString()
                  .toLowerCase()
                  .compareTo((b['nama'] ?? '').toString().toLowerCase()),
            );

      for (int i = 0; i < sortedStudents.length; i++) {
        final Map<String, dynamic> student = sortedStudents[i];
        rows.add([
          i + 1,
          (student['nama'] ?? 'Siswa').toString(),
          (student['nisn'] ?? '-').toString(),
          _normalizeStatusDisplay((student['status'] ?? 'Hadir').toString()),
          (student['waktu'] ?? '-').toString(),
        ]);
      }

      final String csvContent = Csv(addBom: true).encode(rows);
      final String safeMapel = _sanitizeFileNamePart(teacherMapel);
      final String safeClass = _sanitizeFileNamePart(activeClass);
      final String fileName =
          'Rekap_${safeMapel}_${safeClass}_Pertemuan_$_selectedPertemuan.csv';

      final XFile exportFile = await buildCsvExportXFile(
        fileName: fileName,
        csvContent: csvContent,
      );

      if (!mounted) return;
      final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
      final Rect? shareOrigin = renderBox != null
          ? (renderBox.localToGlobal(Offset.zero) & renderBox.size)
          : null;

      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[exportFile],
          subject: 'Laporan Kehadiran $teacherMapel - $activeClass',
          text:
              'Laporan Rekapitulasi Kehadiran $teacherMapel ($activeClass • Pertemuan ke-$_selectedPertemuan • $tanggalSesi)',
          sharePositionOrigin: shareOrigin,
        ),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: greenSuccess,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Laporan "$fileName" berhasil diekspor dan siap dibagikan.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: redDanger,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(
            'Gagal mengekspor laporan kehadiran: $e',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    } finally {
      _isExporting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: currentUser != null
          ? FirebaseFirestore.instance
              .collection('users')
              .doc(currentUser.uid)
              .snapshots()
          : null,
      builder: (context, userSnapshot) {
        final String fallbackEmailUser =
            currentUser?.email?.split('@').first ?? 'Guru';
        String teacherName = fallbackEmailUser.isNotEmpty
            ? fallbackEmailUser[0].toUpperCase() +
                fallbackEmailUser.substring(1)
            : 'Guru SMA Negeri 2 Tondano';
        String nipGuru = '';
        List<String> teacherSubjects = <String>[];
        List<String> teacherClasses = <String>[];
        List<String> savedTeacherClasses = <String>[];

        if (userSnapshot.hasData && userSnapshot.data!.exists) {
          final Map<String, dynamic>? rawUser = userSnapshot.data!.data();
          if (rawUser != null) {
            final String dbNama =
                (rawUser['nama_lengkap'] ?? '').toString().trim();
            final String dbNip =
                (rawUser['nisn_nip'] ?? rawUser['nis_nip'] ?? '')
                    .toString()
                    .trim();
            final String dbMapel =
                (rawUser['mapel'] ?? rawUser['mata_pelajaran'] ?? '')
                    .toString()
                    .trim();

            if (dbNama.isNotEmpty && !dbNama.contains('@')) {
              teacherName = dbNama;
            }
            if (dbNip.isNotEmpty && dbNip != '-') {
              nipGuru = dbNip;
            }

            final dynamic rawMapelAmpu = rawUser['mapel_ampu'];
            if (rawMapelAmpu is Iterable) {
              final List<String> parsedSubjects = rawMapelAmpu
                  .map((e) => e.toString().trim())
                  .where((e) => e.isNotEmpty && e != '-')
                  .toSet()
                  .toList();
              if (parsedSubjects.isNotEmpty) {
                teacherSubjects = parsedSubjects;
              }
            } else if (dbMapel.isNotEmpty && dbMapel != '-') {
              final List<String> parsedSubjects = dbMapel
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty && e != '-')
                  .toSet()
                  .toList();
              if (parsedSubjects.isNotEmpty) {
                teacherSubjects = parsedSubjects;
              }
            }

            final dynamic rawKelasAmpu =
                rawUser['kelasMengajar'] ?? rawUser['kelas_ampu'];
            if (rawKelasAmpu is Iterable) {
              final List<String> parsedClasses =
                  DataMigrationService.sanitizeClassList(rawKelasAmpu);
              if (parsedClasses.isNotEmpty) {
                teacherClasses = parsedClasses;
                savedTeacherClasses = parsedClasses;
              }
            } else if (rawKelasAmpu is String &&
                rawKelasAmpu.trim().isNotEmpty) {
              final List<String> parsedClasses =
                  DataMigrationService.sanitizeClassList(
                rawKelasAmpu.split(','),
              );
              if (parsedClasses.isNotEmpty) {
                teacherClasses = parsedClasses;
                savedTeacherClasses = parsedClasses;
              }
            }
          }
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream:
              FirebaseFirestore.instance.collection('schedules').snapshots(),
          builder: (context, schedulesSnapshot) {
            final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                allScheduleDocs = schedulesSnapshot.data?.docs ?? const [];

            // Jika daftar kelas/mapel di profil guru belum terisi, lengkapi murni dari dokumen jadwal milik guru ini
            final String teacherUid = currentUser?.uid ?? '';
            final String lowerTeacherName = teacherName.trim().toLowerCase();
            final List<String> scheduleDerivedClasses = <String>[];
            final List<String> scheduleDerivedSubjects = <String>[];
            for (final doc in allScheduleDocs) {
              final Map<String, dynamic> sData = doc.data();
              final String docGuruId = (sData['guruId'] ??
                      sData['guru_id'] ??
                      sData['guru_uid'] ??
                      '')
                  .toString()
                  .trim();
              final String docGuruName = (sData['guruName'] ??
                      sData['nama_guru'] ??
                      sData['guru'] ??
                      sData['guru_nama'] ??
                      '')
                  .toString()
                  .trim()
                  .toLowerCase();
              final bool owned =
                  (teacherUid.isNotEmpty && docGuruId == teacherUid) ||
                      (lowerTeacherName.isNotEmpty &&
                          docGuruName == lowerTeacherName);
              if (!owned) continue;

              final String k = (sData['kelas'] ?? '').toString().trim();
              if (k.isNotEmpty && !DataMigrationService.isLegacyClassName(k)) {
                final String formattedK =
                    k.toLowerCase().startsWith('kelas ') ? k : 'Kelas $k';
                if (!scheduleDerivedClasses.contains(formattedK)) {
                  scheduleDerivedClasses.add(formattedK);
                }
              }
              final String m = (sData['mataPelajaran'] ??
                      sData['mapel'] ??
                      sData['mata_pelajaran'] ??
                      '')
                  .toString()
                  .trim();
              if (m.isNotEmpty && !scheduleDerivedSubjects.contains(m)) {
                scheduleDerivedSubjects.add(m);
              }
            }

            if (teacherClasses.isEmpty && scheduleDerivedClasses.isNotEmpty) {
              teacherClasses = scheduleDerivedClasses;
              if (savedTeacherClasses.isEmpty) {
                savedTeacherClasses = scheduleDerivedClasses;
              }
            }
            if (teacherSubjects.isEmpty && scheduleDerivedSubjects.isNotEmpty) {
              teacherSubjects = scheduleDerivedSubjects;
            }
            if (teacherSubjects.isEmpty) {
              teacherSubjects = <String>['Mata Pelajaran'];
            }

            final String activeClass = teacherClasses.isEmpty
                ? '-'
                : (_selectedClass != null &&
                        teacherClasses.contains(_selectedClass))
                    ? _selectedClass!
                    : teacherClasses.first;

            final List<Map<String, dynamic>> teacherSchedules =
                _collectTeacherSchedules(
              scheduleDocs: allScheduleDocs,
              teacherUid: teacherUid,
              teacherName: teacherName,
            );

            final DateTime nowDate = DateTime.now();
            final String actualTodayName = _dayNameFromWeekday(nowDate.weekday);
            final bool isWeekendToday =
                nowDate.weekday == DateTime.saturday ||
                    nowDate.weekday == DateTime.sunday;

            final Map<String, dynamic>? todayClassSchedule = isWeekendToday
                ? null
                : _findTodayScheduleForClass(
                    teacherSchedules: teacherSchedules,
                    className: activeClass,
                    todayName: actualTodayName,
                  );
            final Map<String, dynamic>? nextClassSchedule =
                todayClassSchedule == null
                    ? _findNextUpcomingScheduleForClass(
                        teacherSchedules: teacherSchedules,
                        className: activeClass,
                        todayWeekday: nowDate.weekday,
                      )
                    : null;
            final Map<String, dynamic>? referenceClassSchedule =
                todayClassSchedule ??
                    _findAnyTeacherScheduleForClass(
                      teacherSchedules: teacherSchedules,
                      className: activeClass,
                    );

            final String scheduledMapelForClass =
                (referenceClassSchedule?['mataPelajaran'] ??
                        referenceClassSchedule?['mapel'] ??
                        referenceClassSchedule?['mata_pelajaran'] ??
                        '')
                    .toString()
                    .trim();

            final String activeMapel = (_selectedMapel != null &&
                    teacherSubjects.contains(_selectedMapel))
                ? _selectedMapel!
                : (scheduledMapelForClass.isNotEmpty
                    ? scheduledMapelForClass
                    : teacherSubjects.first);

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('users')
                  .where('role', isEqualTo: 'siswa')
                  .snapshots(),
              builder: (context, studentsSnapshot) {
                final Map<String, DateTime?> inactiveSinceByKey =
                    <String, DateTime?>{};

                if (studentsSnapshot.hasData) {
                  for (final doc in studentsSnapshot.data!.docs) {
                    final Map<String, dynamic> uData = doc.data();
                    final String rawStatus =
                        (uData['status_akun'] ?? uData['status'] ?? 'Aktif')
                            .toString()
                            .trim()
                            .toLowerCase();
                    final bool isInactive = rawStatus == 'lulus' ||
                        rawStatus == 'nonaktif' ||
                        rawStatus == 'non-aktif' ||
                        rawStatus == 'tidak aktif';
                    if (!isInactive) continue;

                    final dynamic updatedRaw = uData['status_updated_at'];
                    final DateTime? updatedAt =
                        updatedRaw is Timestamp ? updatedRaw.toDate() : null;

                    inactiveSinceByKey[doc.id] = updatedAt;
                    final String uidField =
                        (uData['uid'] ?? '').toString().trim();
                    if (uidField.isNotEmpty) {
                      inactiveSinceByKey[uidField] = updatedAt;
                    }
                    final String nisnField =
                        (uData['nisn_nip'] ?? uData['nis_nip'] ?? '')
                            .toString()
                            .trim();
                    if (nisnField.isNotEmpty && nisnField != '-') {
                      inactiveSinceByKey[nisnField] = updatedAt;
                    }
                  }
                }

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream:
                      FirebaseFirestore.instance.collection('izin').snapshots(),
                  builder: (context, leaveSnapshot) {
                    final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        dailyLeaveDocs = leaveSnapshot.data?.docs ?? const [];

                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: FirebaseFirestore.instance
                          .collection('sessions')
                          .snapshots(),
                      builder: (context, allSessionsSnapshot) {
                        final List<QueryDocumentSnapshot<Map<String, dynamic>>>
                            allSessionDocs =
                            allSessionsSnapshot.data?.docs ?? const [];

                        return Scaffold(
                          backgroundColor: bgSoft,
                          appBar: _buildMockupAppBar(
                            teacherName: teacherName,
                            nipGuru: nipGuru,
                            teacherMapel: activeMapel,
                            currentUser: currentUser,
                          ),
                          body: ResponsiveContainer(
                            child: _currentIndex == 1
                                ? _buildRekapKelasView(
                                    teacherName: teacherName,
                                    teacherMapel: activeMapel,
                                    teacherClasses: teacherClasses,
                                    activeClass: activeClass,
                                    inactiveSinceByKey: inactiveSinceByKey,
                                    dailyLeaveDocs: dailyLeaveDocs,
                                    allSessionDocs: allSessionDocs,
                                  )
                                : _currentIndex == 2
                                    ? _buildProfilGuruView(
                                        teacherName: teacherName,
                                        nipGuru: nipGuru,
                                        teacherSubjects: teacherSubjects,
                                        teacherClasses: savedTeacherClasses,
                                        currentUser: currentUser,
                                      )
                                    : _buildBerandaGuruView(
                                        teacherName: teacherName,
                                        nipGuru: nipGuru,
                                        teacherMapel: activeMapel,
                                        teacherSubjects: teacherSubjects,
                                        teacherClasses: teacherClasses,
                                        activeClass: activeClass,
                                        currentUser: currentUser,
                                        inactiveSinceByKey: inactiveSinceByKey,
                                        dailyLeaveDocs: dailyLeaveDocs,
                                        actualTodayName: actualTodayName,
                                        isWeekendToday: isWeekendToday,
                                        todayClassSchedule: todayClassSchedule,
                                        nextClassSchedule: nextClassSchedule,
                                        teacherSchedules: teacherSchedules,
                                        allSessionDocs: allSessionDocs,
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
                            onTap: (index) {
                              setState(() {
                                _currentIndex = index;
                              });
                            },
                            items: const [
                              BottomNavigationBarItem(
                                icon: Icon(Icons.home_outlined),
                                activeIcon: Icon(Icons.home_rounded),
                                label: 'Beranda',
                              ),
                              BottomNavigationBarItem(
                                icon: Icon(Icons.assignment_outlined),
                                activeIcon: Icon(Icons.assignment_rounded),
                                label: 'Rekap Kelas',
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

  PreferredSizeWidget _buildMockupAppBar({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required User? currentUser,
  }) {
    if (_currentIndex == 1) {
      return AppBar(
        backgroundColor: navyDark,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rekap Kelas',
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
      );
    }

    if (_currentIndex == 2) {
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
                    role: 'guru',
                    uid: currentUser?.uid,
                    nama: teacherName,
                    idNumber: nipGuru,
                    extraInfo: teacherMapel,
                  ),
                ),
              );
            },
          ),
        ],
      );
    }

    // Tab 0 — Header Beranda seragam dengan tab Pengguna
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
    );
  }

  bool _isInactiveStudentKey(
    String docId,
    String nisn,
    Map<String, DateTime?> inactiveSinceByKey,
  ) {
    return inactiveSinceByKey.containsKey(docId) ||
        (nisn.isNotEmpty && nisn != '-' && inactiveSinceByKey.containsKey(nisn));
  }

  bool _shouldPreserveHistoricalRecord({
    required String docId,
    required String nisn,
    required dynamic waktuAbsen,
    required Map<String, DateTime?> inactiveSinceByKey,
  }) {
    if (!_isInactiveStudentKey(docId, nisn, inactiveSinceByKey)) {
      return true;
    }
    if (waktuAbsen is! Timestamp) return false;
    final DateTime recordTime = waktuAbsen.toDate();
    final DateTime? inactiveSince =
        inactiveSinceByKey[docId] ?? inactiveSinceByKey[nisn];
    if (inactiveSince != null) {
      return recordTime.isBefore(inactiveSince);
    }
    final DateTime now = DateTime.now();
    final DateTime startOfToday = DateTime(now.year, now.month, now.day);
    return recordTime.isBefore(startOfToday);
  }

  // ==================== TAB 0: BERANDA GURU ====================
  Widget _buildBerandaGuruView({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required List<String> teacherSubjects,
    required List<String> teacherClasses,
    required String activeClass,
    required User? currentUser,
    required Map<String, DateTime?> inactiveSinceByKey,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> dailyLeaveDocs,
    required String actualTodayName,
    required bool isWeekendToday,
    required Map<String, dynamic>? todayClassSchedule,
    required Map<String, dynamic>? nextClassSchedule,
    required List<Map<String, dynamic>> teacherSchedules,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allSessionDocs,
  }) {
    final String todayKey = _formatDateKey(DateTime.now());
    final String activeNormClass = _normalizeClassName(activeClass);
    final String activeMapelLower = teacherMapel.trim().toLowerCase();

    // Hitung sesi selesai untuk kelas & mapel ini, serta cari sesi aktif hari ini (jika ada)
    int completedCountForClass = 0;
    QueryDocumentSnapshot<Map<String, dynamic>>? activeSessionTodayDoc;
    for (final sDoc in allSessionDocs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String sClass =
          _normalizeClassName((sData['kelas'] ?? '').toString());
      if (sClass != activeNormClass || activeNormClass.isEmpty) continue;

      final String sMapel = (sData['mataPelajaran'] ??
              sData['mapel'] ??
              sData['mata_pelajaran'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (sMapel.isNotEmpty &&
          activeMapelLower.isNotEmpty &&
          sMapel != activeMapelLower) {
        continue;
      }

      if (_isSessionDocActive(sData) && _isSessionDocForToday(sData)) {
        activeSessionTodayDoc = sDoc;
      } else if (_isSessionDocCompleted(sData)) {
        completedCountForClass++;
      }
    }

    final bool isSessionOpen = activeSessionTodayDoc != null;
    final bool hasScheduleToday = todayClassSchedule != null;
    final int dynamicPertemuan = activeSessionTodayDoc != null
        ? _parseSafeInt(
            activeSessionTodayDoc.data()['pertemuanKe'] ??
                activeSessionTodayDoc.data()['pertemuan_ke'],
            fallback: completedCountForClass + 1,
          )
        : (completedCountForClass + 1);

    final TimeOfDay scheduleStart = _parseTimeOfDayString(
          (todayClassSchedule?['jamMulai'] ??
                  todayClassSchedule?['jam_mulai'] ??
                  todayClassSchedule?['waktu_mulai'] ??
                  '')
              .toString(),
        ) ??
        _startTime;
    final TimeOfDay scheduleEnd = _parseTimeOfDayString(
          (todayClassSchedule?['jamSelesai'] ??
                  todayClassSchedule?['jam_selesai'] ??
                  todayClassSchedule?['waktu_tutup'] ??
                  todayClassSchedule?['waktu_selesai'] ??
                  '')
              .toString(),
        ) ??
        _endTime;

    final TimeOfDay effectiveStartTime =
        _customStartTimesByClass[activeClass] ?? scheduleStart;
    final TimeOfDay effectiveEndTime =
        _customEndTimesByClass[activeClass] ?? scheduleEnd;

    final String liveSessionDocId = activeSessionTodayDoc?.id ??
        _sessionDocIdForClass(activeClass);

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: activeClass != '-'
          ? FirebaseFirestore.instance
              .collection('sessions')
              .doc(liveSessionDocId)
              .collection('presensi')
              .snapshots()
          : null,
      builder: (context, snapshot) {
        final Map<String, Map<String, dynamic>> mergedRecords =
            <String, Map<String, dynamic>>{};

        if (snapshot.hasData && snapshot.data!.docs.isNotEmpty) {
          for (final doc in snapshot.data!.docs) {
            final Map<String, dynamic> rawData = doc.data();
            final String itemClass = (rawData['kelas'] ?? '').toString();
            if (itemClass.isEmpty ||
                _normalizeClassName(itemClass) == activeNormClass) {
              final String nisn = (rawData['nisn_nip'] ??
                      rawData['nis_nip'] ??
                      rawData['nisn'] ??
                      '-')
                  .toString();
              final String studentUid = (rawData['userId'] ??
                      rawData['uid'] ??
                      rawData['siswa_id'] ??
                      doc.id)
                  .toString()
                  .trim();
              // Pada sesi kelas aktif, hanya tampilkan siswa berstatus Aktif
              if (_isInactiveStudentKey(
                    studentUid,
                    nisn,
                    inactiveSinceByKey,
                  ) ||
                  _isInactiveStudentKey(
                    doc.id,
                    nisn,
                    inactiveSinceByKey,
                  )) {
                continue;
              }
              final Map<String, dynamic>? override =
                  _localRekapOverrides[nisn];
              final String dedupKey = nisn != '-' && nisn.isNotEmpty
                  ? nisn
                  : studentUid;
              mergedRecords[dedupKey] = {
                'docId': doc.id,
                'uid': studentUid,
                'nama': (rawData['userName'] ??
                        rawData['nama_lengkap'] ??
                        rawData['nama'] ??
                        'Siswa')
                    .toString(),
                'nisn': nisn,
                'kelas': activeClass,
                'status': _normalizeStatusDisplay(
                  (override?['status'] ?? rawData['status'] ?? 'Hadir')
                      .toString(),
                ),
                'waktu': _formatTimestamp(
                  rawData['waktuPresensi'] ?? rawData['waktu_absen'],
                ),
                'waktuFull': _formatFullTimestamp(
                  rawData['waktuPresensi'] ?? rawData['waktu_absen'],
                ),
                'jarak': (rawData['jarak_meter'] ?? '-').toString(),
                'persentase': _parseSafeInt(
                  override?['persentase'] ?? rawData['persentase'],
                  fallback: 100,
                ),
                'catatan': (override?['catatan'] ??
                        rawData['catatan_guru'] ??
                        rawData['alasan'] ??
                        '')
                    .toString(),
              };
            }
          }
        }

        // Sinkronisasi otomatis siswa berstatus Izin/Sakit harian hari ini pada kelas ini
        for (final leaveDoc in dailyLeaveDocs) {
          final Map<String, dynamic> lData = leaveDoc.data();
          if (_extractLeaveDateKey(lData) != todayKey) continue;
          final String lClass = _normalizeClassName(
            (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
          );
          if (lClass != activeNormClass || activeNormClass.isEmpty) continue;

          final String studentUid =
              (lData['userId'] ?? lData['siswa_id'] ?? leaveDoc.id)
                  .toString()
                  .trim();
          final String nisn = (lData['nisn'] ??
                  lData['nisn_nip'] ??
                  lData['nis_nip'] ??
                  '-')
              .toString()
              .trim();
          if (_isInactiveStudentKey(studentUid, nisn, inactiveSinceByKey)) {
            continue;
          }

          final String dedupKey = nisn != '-' && nisn.isNotEmpty
              ? nisn
              : studentUid;
          final Map<String, dynamic>? existing = mergedRecords[dedupKey];
          final Map<String, dynamic>? override = _localRekapOverrides[nisn];
          final String leaveStatus = _normalizeStatusDisplay(
            (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
          );

          if (existing == null || existing['status'] == 'Alpa') {
            mergedRecords[dedupKey] = {
              'docId': studentUid,
              'uid': studentUid,
              'nama': (lData['userName'] ??
                      lData['nama_lengkap'] ??
                      lData['nama'] ??
                      'Siswa')
                  .toString(),
              'nisn': nisn,
              'kelas': activeClass,
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? leaveStatus).toString(),
              ),
              'waktu': _formatTimestamp(
                lData['waktu_absen'] ?? lData['createdAt'],
              ),
              'waktuFull': _formatFullTimestamp(
                lData['waktu_absen'] ?? lData['createdAt'],
              ),
              'jarak': '-',
              'persentase': 100,
              'catatan': (override?['catatan'] ??
                      lData['alasan'] ??
                      lData['keterangan'] ??
                      '')
                  .toString(),
            };
          }
        }

        final List<Map<String, dynamic>> sessionRecords =
            mergedRecords.values.toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(14.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. KARTU SAPAAN & IDENTITAS GURU + FILTER KELAS
              _buildTeacherIdentityCard(
                teacherName: teacherName,
                nipGuru: nipGuru,
                teacherMapel: teacherMapel,
                teacherSubjects: teacherSubjects,
                teacherClasses: teacherClasses,
                activeClass: activeClass,
              ),
              const SizedBox(height: 12),

              // 2. KARTU KONTROL SESI PRESENSI (Terkunci jika tidak ada jadwal hari ini / akhir pekan)
              _buildSessionControlCard(
                teacherName: teacherName,
                nipGuru: nipGuru,
                teacherMapel: teacherMapel,
                activeClass: activeClass,
                isSessionOpen: isSessionOpen,
                hasScheduleToday: hasScheduleToday,
                isWeekendToday: isWeekendToday,
                existingActiveSessionId: activeSessionTodayDoc?.id,
                pertemuanKe: dynamicPertemuan,
                todayName: actualTodayName,
                effectiveStartTime: effectiveStartTime,
                effectiveEndTime: effectiveEndTime,
              ),
              const SizedBox(height: 12),

              // 2B. DAFTAR KEHADIRAN LIVE SAAT SESI AKTIF
              if (isSessionOpen) ...[
                _buildLiveSessionStudentsCard(
                  sessionRecords: sessionRecords,
                  teacherMapel: teacherMapel,
                  activeClass: activeClass,
                ),
                const SizedBox(height: 12),
              ],

              // 3. KARTU JADWAL MENGAJAR HARI INI (Murni cocok hari ini di Firestore)
              _buildTodayScheduleCard(
                teacherUid: currentUser?.uid ?? '',
                teacherName: teacherName,
                teacherMapel: teacherMapel,
                activeClass: activeClass,
                isSessionOpen: isSessionOpen,
                isWeekendToday: isWeekendToday,
                todayName: actualTodayName,
                todayClassSchedule: todayClassSchedule,
                nextClassSchedule: nextClassSchedule,
                effectiveStartTime: effectiveStartTime,
                effectiveEndTime: effectiveEndTime,
              ),
              const SizedBox(height: 12),

              // 4. KARTU AKTIVITAS TERBARU (Data Real-Time dari Sesi & Presensi)
              _buildRecentTeacherActivitiesCard(
                sessionRecords: sessionRecords,
                teacherMapel: teacherMapel,
                activeClass: activeClass,
                currentUser: currentUser,
                isSessionOpen: isSessionOpen,
                effectiveStartTime: effectiveStartTime,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLiveSessionStudentsCard({
    required List<Map<String, dynamic>> sessionRecords,
    required String teacherMapel,
    required String activeClass,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: greenSuccess.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.people_alt_rounded,
                size: 18,
                color: greenSuccess,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Kehadiran Siswa Live',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: navyDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F7EE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${sessionRecords.length} Tercatat',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: greenSuccess,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (sessionRecords.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Menunggu siswa melakukan presensi pada sesi aktif ini...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF64748B),
                ),
              ),
            )
          else
            ...sessionRecords.take(8).map((item) {
              return _buildMockupRekapStudentCard(
                item: item,
                teacherMapel: teacherMapel,
                activeClass: activeClass,
              );
            }),
        ],
      ),
    );
  }

  Widget _buildTeacherIdentityCard({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required List<String> teacherSubjects,
    required List<String> teacherClasses,
    required String activeClass,
  }) {
    final bool hasMultipleSubjects = teacherSubjects.length > 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: navyDark.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Stack(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFEAF2FF),
                      border: Border.all(
                        color: brightBlue.withValues(alpha: 0.25),
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.co_present_rounded,
                      size: 28,
                      color: brightBlue,
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getDynamicGreeting(),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      teacherName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: navyDark,
                        height: 1.2,
                      ),
                    ),
                    if (nipGuru.trim().isNotEmpty && nipGuru.trim() != '-') ...[
                      const SizedBox(height: 2),
                      Text(
                        'NIP: ${nipGuru.trim()}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: brightBlue,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Baris Filter 1: Mata Pelajaran (Read-only info jika 1 mapel; Dropdown jika >1 mapel)
          if (hasMultipleSubjects)
            _buildFilterCardDropdown(
              label: 'Mata Pelajaran',
              value: teacherMapel,
              items: teacherSubjects,
              onChanged: (val) {
                if (val != null) setState(() => _selectedMapel = val);
              },
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.menu_book_rounded,
                    size: 15,
                    color: brightBlue,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Mata Pelajaran: ',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF475569),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      teacherMapel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: navyDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          // Baris Filter 2: Semester & Kelas Ampu (Lebar proporsional agar tidak terpotong)
          Row(
            children: [
              Expanded(
                flex: 4,
                child: _buildFilterCardDropdown(
                  label: 'Semester',
                  value: _selectedSemester,
                  items: _semesterList,
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedSemester = val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 6,
                child: _buildFilterCardDropdown(
                  label: 'Kelas Mengajar',
                  value: activeClass,
                  items: teacherClasses,
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedClass = val;
                        _selectedMapel = null;
                      });
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodayScheduleCard({
    required String teacherUid,
    required String teacherName,
    required String teacherMapel,
    required String activeClass,
    required bool isSessionOpen,
    required bool isWeekendToday,
    required String todayName,
    required Map<String, dynamic>? todayClassSchedule,
    required Map<String, dynamic>? nextClassSchedule,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) {
    final bool hasScheduleToday = todayClassSchedule != null;
    final String todayRuang = (todayClassSchedule?['ruangan'] ??
            todayClassSchedule?['ruang'] ??
            activeClass)
        .toString()
        .trim();
    final String todayKategoriRaw = (todayClassSchedule?['kategori_jadwal'] ??
            todayClassSchedule?['kategoriJadwal'] ??
            '')
        .toString()
        .trim();
    final String todayCategoryLabel = ScheduleFormatHelper.resolveCategoryLabel(
      kategoriJadwal: todayKategoriRaw,
      ruangan: todayRuang,
    );
    final bool isTodayMapil = todayCategoryLabel == 'Mapel Pilihan';
    final String todayCleanRoom = ScheduleFormatHelper.formatCleanRoomName(
      todayRuang,
      fallbackKelas: activeClass,
    );
    final String nextHari = (nextClassSchedule?['hari'] ?? '').toString().trim();
    final String nextRange = nextClassSchedule != null
        ? _formatScheduleRangeText(nextClassSchedule)
        : '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.event_note_rounded,
                      size: 18,
                      color: navyDark,
                    ),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Jadwal Mengajar Hari Ini',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openAllTeacherSchedulesPage(
                  teacherUid: teacherUid,
                  teacherName: teacherName,
                  activeClass: activeClass,
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Semua Jadwal',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: brightBlue,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!hasScheduleToday)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.event_busy_rounded,
                      size: 18,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isWeekendToday
                              ? 'Hari libur sekolah (Sabtu/Minggu) • Tidak ada sesi terjadwal'
                              : 'Tidak ada jadwal mengajar untuk $activeClass hari ini.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                            height: 1.3,
                          ),
                        ),
                        if (nextHari.isNotEmpty && nextRange != '-') ...[
                          const SizedBox(height: 4),
                          Text(
                            'Jadwal berikutnya: $nextHari, $nextRange',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bgSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: brightBlue,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$todayName, ${_formatHHmm(effectiveStartTime)} - ${_formatHHmm(effectiveEndTime)} WITA',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.tabularNumStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSessionOpen
                              ? const Color(0xFFE1F7EE)
                              : const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 12,
                              color: isSessionOpen ? greenSuccess : brightBlue,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isSessionOpen ? 'Aktif' : 'Terjadwal',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color:
                                    isSessionOpen ? greenSuccess : brightBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: brightBlue,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              teacherMapel,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    activeClass,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: brightBlue,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isTodayMapil
                                        ? const Color(0xFFEEF2FF)
                                        : const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    todayCategoryLabel,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isTodayMapil
                                          ? const Color(0xFF4338CA)
                                          : const Color(0xFF0F766E),
                                    ),
                                  ),
                                ),
                                Text(
                                  todayCleanRoom,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSessionControlCard({
    required String teacherName,
    required String nipGuru,
    required String teacherMapel,
    required String activeClass,
    required bool isSessionOpen,
    required bool hasScheduleToday,
    required bool isWeekendToday,
    required String? existingActiveSessionId,
    required int pertemuanKe,
    required String todayName,
    required TimeOfDay effectiveStartTime,
    required TimeOfDay effectiveEndTime,
  }) {
    final SecuritySettings secSettings = _securitySettings;
    final bool canInteractSession = isSessionOpen || hasScheduleToday;
    final Color statusBadgeBg = isSessionOpen
        ? const Color(0xFFE1F7EE)
        : hasScheduleToday
            ? const Color(0xFFFEE2E2)
            : const Color(0xFFF1F5F9);
    final Color statusBadgeFg = isSessionOpen
        ? greenSuccess
        : hasScheduleToday
            ? redDanger
            : const Color(0xFF64748B);
    final String statusBadgeLabel = isSessionOpen
        ? 'SESI DIBUKA'
        : hasScheduleToday
            ? 'BELUM DIBUKA'
            : 'TIDAK ADA JADWAL';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isSessionOpen
              ? greenSuccess.withValues(alpha: 0.45)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Flexible(
                child: Text(
                  'Kontrol Sesi Presensi',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: navyDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: statusBadgeBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusBadgeLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusBadgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '$teacherMapel • $activeClass',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: navyDark,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            canInteractSession
                ? '$todayName • Pertemuan $pertemuanKe • Semester $_selectedSemester'
                : isWeekendToday
                    ? 'Hari libur sekolah (Sabtu/Minggu) • Tidak ada sesi terjadwal'
                    : '$todayName • Tidak ada jadwal hari ini • Semester $_selectedSemester',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: canInteractSession
                      ? () => _pickSessionTime(
                            isStart: true,
                            activeClass: activeClass,
                            currentValue: effectiveStartTime,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: bgSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFFEAF2FF),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.access_time_rounded,
                            size: 15,
                            color: canInteractSession
                                ? brightBlue
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Waktu Mulai',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                canInteractSession
                                    ? _formatTimeOfDay(effectiveStartTime)
                                    : '--:-- WITA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: canInteractSession
                                      ? navyDark
                                      : const Color(0xFF94A3B8),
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
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: canInteractSession
                      ? () => _pickSessionTime(
                            isStart: false,
                            activeClass: activeClass,
                            currentValue: effectiveEndTime,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: bgSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEE2E2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.timer_off_outlined,
                            size: 15,
                            color: canInteractSession
                                ? redDanger
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Waktu Tutup',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                canInteractSession
                                    ? _formatTimeOfDay(effectiveEndTime)
                                    : '--:-- WITA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: canInteractSession
                                      ? navyDark
                                      : const Color(0xFF94A3B8),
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
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF).withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: brightBlue.withValues(alpha: 0.18)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: navyDark,
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SMA Negeri 2 Tondano • Radius ${secSettings.schoolRadiusMeters.round()} m (Akurasi <= ${secSettings.maxGpsAccuracyMeters.round()} m)',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF334155),
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isSessionOpen ? redDanger : navyDark,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFCBD5E1),
                disabledForegroundColor: const Color(0xFF64748B),
                minimumSize: const Size(0, 46),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: (_isUpdatingSession || !canInteractSession)
                  ? null
                  : () => _toggleClassSession(
                        teacherName: teacherName,
                        nipGuru: nipGuru,
                        teacherMapel: teacherMapel,
                        kelasTerpilih: activeClass,
                        currentlyOpen: isSessionOpen,
                        existingActiveSessionId: existingActiveSessionId,
                        targetPertemuan: pertemuanKe,
                        scheduledHari: todayName,
                        effectiveStartTime: effectiveStartTime,
                        effectiveEndTime: effectiveEndTime,
                      ),
              icon: _isUpdatingSession
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.2,
                      ),
                    )
                  : Icon(
                      isSessionOpen
                          ? Icons.stop_circle_rounded
                          : hasScheduleToday
                              ? Icons.play_circle_fill_rounded
                              : Icons.lock_clock_rounded,
                      size: 20,
                    ),
              label: Text(
                isSessionOpen ? 'TUTUP SESI' : 'BUKA SESI',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
          if (!isSessionOpen && !hasScheduleToday) ...[
            const SizedBox(height: 8),
            const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: Color(0xFF64748B),
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tombol presensi hanya aktif saat terdapat jadwal mengajar hari ini.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentTeacherActivitiesCard({
    required List<Map<String, dynamic>> sessionRecords,
    required String teacherMapel,
    required String activeClass,
    required User? currentUser,
    required bool isSessionOpen,
    required TimeOfDay effectiveStartTime,
  }) {
    final List<Map<String, dynamic>> activities = [];

    // 1. Jika sesi sedang dibuka, tampilkan aktivitas sesi aktif
    if (isSessionOpen) {
      activities.add({
        'title': 'Sesi presensi dibuka ($activeClass)',
        'subtitle':
            '${_formatDateIndonesia(DateTime.now())} • ${_formatTimeOfDay(effectiveStartTime)}',
        'badge': 'Aktif',
        'badgeColor': brightBlue,
        'badgeBg': const Color(0xFFEAF2FF),
        'icon': Icons.fact_check_rounded,
      });
    }

    // 2. Masukkan aktivitas presensi siswa nyata dari Firestore
    for (final rec in sessionRecords.take(3)) {
      final String nama = (rec['nama'] ?? 'Siswa').toString();
      final String status =
          _normalizeStatusDisplay((rec['status'] ?? 'Hadir').toString());
      activities.add({
        'title': status == 'Izin' || status == 'Sakit'
            ? '$nama tercatat $status'
            : '$nama melakukan presensi',
        'subtitle': (rec['waktuFull'] ?? '-').toString(),
        'badge': status,
        'badgeColor': status == 'Hadir'
            ? greenSuccess
            : status == 'Alpa'
                ? redDanger
                : status == 'Izin'
                    ? brightBlue
                    : orangeWarning,
        'badgeBg': status == 'Hadir'
            ? const Color(0xFFE1F7EE)
            : status == 'Alpa'
                ? const Color(0xFFFEE2E2)
                : status == 'Izin'
                    ? const Color(0xFFEAF2FF)
                    : const Color(0xFFFFFBEB),
        'icon': Icons.how_to_reg_rounded,
      });
    }

    // 3. Tambahkan aktivitas masuk nyata Guru dari metadata FirebaseAuth
    if (currentUser != null) {
      activities.add({
        'title': 'Masuk ke sistem',
        'subtitle': _formatDateTimeWita(currentUser.metadata.lastSignInTime),
        'badge': 'Berhasil',
        'badgeColor': greenSuccess,
        'badgeBg': const Color(0xFFE1F7EE),
        'icon': Icons.person_pin_rounded,
      });
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Aktivitas Terbaru',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: navyDark,
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _currentIndex = 1),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat Semua',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: brightBlue,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: brightBlue,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...activities.take(3).map((act) {
            final IconData safeIcon = act['icon'] is IconData
                ? act['icon'] as IconData
                : Icons.info_outline_rounded;
            final Color safeBadgeBg = act['badgeBg'] is Color
                ? act['badgeBg'] as Color
                : const Color(0xFFEAF2FF);
            final Color safeBadgeColor = act['badgeColor'] is Color
                ? act['badgeColor'] as Color
                : brightBlue;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 19,
                    backgroundColor: const Color(0xFFEAF2FF),
                    child: Icon(
                      safeIcon,
                      color: brightBlue,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (act['title'] ?? '-').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (act['subtitle'] ?? '-').toString(),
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
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: safeBadgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      (act['badge'] ?? '-').toString(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: safeBadgeColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ==================== TAB 1: REKAP KELAS (SESUAI MOCKUP + DATA ASLI) ====================
  Widget _buildRekapKelasView({
    required String teacherName,
    required String teacherMapel,
    required List<String> teacherClasses,
    required String activeClass,
    required Map<String, DateTime?> inactiveSinceByKey,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> dailyLeaveDocs,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> allSessionDocs,
  }) {
    final String selectedDateKey = _formatDateKey(_selectedRekapDate);
    final String activeNormClass = _normalizeClassName(activeClass);
    final String activeMapelLower = teacherMapel.trim().toLowerCase();

    // Cari dokumen sesi yang cocok untuk kelas, mapel, dan pertemuan/tanggal terpilih
    String sessionDocId = _sessionDocIdForClass(activeClass);
    for (final sDoc in allSessionDocs) {
      final Map<String, dynamic> sData = sDoc.data();
      final String sClass =
          _normalizeClassName((sData['kelas'] ?? '').toString());
      if (sClass != activeNormClass || activeNormClass.isEmpty) continue;

      final String sMapel = (sData['mataPelajaran'] ??
              sData['mapel'] ??
              sData['mata_pelajaran'] ??
              '')
          .toString()
          .trim()
          .toLowerCase();
      if (sMapel.isNotEmpty &&
          activeMapelLower.isNotEmpty &&
          sMapel != activeMapelLower) {
        continue;
      }

      final int sPertemuan = _parseSafeInt(
        sData['pertemuanKe'] ?? sData['pertemuan_ke'],
        fallback: -1,
      );
      final String sDateKey = (sData['tanggalKey'] ?? '').toString().trim();
      if (sPertemuan == _selectedPertemuan) {
        sessionDocId = sDoc.id;
        if (sDateKey == selectedDateKey) break;
      }
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('sessions')
          .doc(sessionDocId)
          .collection('presensi')
          .snapshots(),
      builder: (context, subSnapshot) {
        final Map<String, Map<String, dynamic>> mergedByNisn = {};

        if (subSnapshot.hasData && subSnapshot.data!.docs.isNotEmpty) {
          for (final doc in subSnapshot.data!.docs) {
            final Map<String, dynamic> raw = doc.data();
            final String nisn = (raw['nisn_nip'] ??
                    raw['nis_nip'] ??
                    raw['nisn'] ??
                    doc.id)
                .toString();
            final String studentUid =
                (raw['uid'] ?? raw['siswa_id'] ?? doc.id).toString().trim();
            final bool keepRecord = _shouldPreserveHistoricalRecord(
              docId: studentUid,
              nisn: nisn,
              waktuAbsen: raw['waktu_absen'],
              inactiveSinceByKey: inactiveSinceByKey,
            );
            if (!keepRecord) continue;

            final Map<String, dynamic>? override = _localRekapOverrides[nisn];
            final int pct = _parseSafeInt(
              override?['persentase'] ?? raw['persentase'],
              fallback: 100,
            );
            mergedByNisn[nisn] = {
              'docId': doc.id,
              'uid': studentUid,
              'nama': (raw['nama_lengkap'] ??
                      raw['nama'] ??
                      'Siswa SMA Negeri 2 Tondano')
                  .toString(),
              'nisn': nisn,
              'kelas': (raw['kelas'] ?? activeClass).toString(),
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? raw['status'] ?? 'Hadir').toString(),
              ),
              'waktu': (override?['waktu'] ??
                      _formatTimestamp(raw['waktu_absen']))
                  .toString(),
              'jarak': (raw['jarak_meter'] ?? '-').toString(),
              'persentase': pct,
              'catatan': (override?['catatan'] ??
                      raw['catatan_guru'] ??
                      raw['alasan'] ??
                      '')
                  .toString(),
            };
          }
        }

        // Sinkronisasi otomatis pengajuan Izin/Sakit harian pada tanggal terpilih
        for (final leaveDoc in dailyLeaveDocs) {
          final Map<String, dynamic> lData = leaveDoc.data();
          if (_extractLeaveDateKey(lData) != selectedDateKey) continue;
          final String lClass = _normalizeClassName(
            (lData['kelas'] ?? lData['kelasNormalized'] ?? '').toString(),
          );
          if (lClass != activeNormClass) continue;

          final String studentUid =
              (lData['userId'] ?? lData['siswa_id'] ?? leaveDoc.id)
                  .toString()
                  .trim();
          final String nisn = (lData['nisn'] ??
                  lData['nisn_nip'] ??
                  lData['nis_nip'] ??
                  studentUid)
              .toString()
              .trim();
          final bool keepLeave = _shouldPreserveHistoricalRecord(
            docId: studentUid,
            nisn: nisn,
            waktuAbsen: lData['waktu_absen'] ?? lData['createdAt'],
            inactiveSinceByKey: inactiveSinceByKey,
          );
          if (!keepLeave) continue;

          final Map<String, dynamic>? existing = mergedByNisn[nisn];
          final Map<String, dynamic>? override = _localRekapOverrides[nisn];
          final String leaveStatus = _normalizeStatusDisplay(
            (lData['jenis'] ?? lData['status'] ?? 'Izin').toString(),
          );

          if (existing == null || existing['status'] == 'Alpa') {
            mergedByNisn[nisn] = {
              'docId': studentUid,
              'uid': studentUid,
              'nama': (lData['userName'] ??
                      lData['nama_lengkap'] ??
                      lData['nama'] ??
                      'Siswa SMA Negeri 2 Tondano')
                  .toString(),
              'nisn': nisn,
              'kelas': activeClass,
              'status': _normalizeStatusDisplay(
                (override?['status'] ?? leaveStatus).toString(),
              ),
              'waktu': (override?['waktu'] ??
                      _formatTimestamp(
                        lData['waktu_absen'] ?? lData['createdAt'],
                      ))
                  .toString(),
              'jarak': '-',
              'persentase': 100,
              'catatan': (override?['catatan'] ??
                      lData['alasan'] ??
                      lData['keterangan'] ??
                      '')
                  .toString(),
            };
          }
        }

        final List<Map<String, dynamic>> allStudents =
            mergedByNisn.values.toList();

        int totalSiswa = allStudents.length;
        int hadirCount = 0;
        int izinCount = 0;
        int sakitCount = 0;
        int alpaCount = 0;

        for (final s in allStudents) {
          final String st = (s['status'] ?? 'Hadir').toString();
          final String stLower = st.toLowerCase();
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

        final double kehadiranPct = _safePercentage(hadirCount, totalSiswa);

        // Filter berdasarkan Status Aktif (Kartu KPI / Chip) & Pencarian Nama/NISN
        final String query = _searchQuery.trim().toLowerCase();
        final List<Map<String, dynamic>> filteredStudents =
            allStudents.where((s) {
          final String stLower =
              (s['status'] ?? 'Hadir').toString().toLowerCase();
          if (_selectedRekapChip == 'Hadir' && stLower != 'hadir') return false;
          if (_selectedRekapChip == 'Izin' && stLower != 'izin') return false;
          if (_selectedRekapChip == 'Sakit' && stLower != 'sakit') return false;
          if (_selectedRekapChip == 'Alpa' &&
              stLower != 'alpha' &&
              stLower != 'alpa') {
            return false;
          }

          if (query.isEmpty) return true;
          final String nama = (s['nama'] ?? '').toString().toLowerCase();
          final String nisn = (s['nisn'] ?? '').toString().toLowerCase();
          return nama.contains(query) || nisn.contains(query);
        }).toList();

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. FILTER 3 KOLOM PROPORSIONAL (Kelas, Pertemuan, Tanggal)
              Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: _buildFilterCardDropdown(
                      label: 'Kelas',
                      value: activeClass,
                      items: teacherClasses,
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedClass = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 3,
                    child: _buildFilterCardDropdown(
                      label: 'Pertemuan',
                      value: '$_selectedPertemuan',
                      items: _pertemuanList.map((e) => '$e').toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(
                            () => _selectedPertemuan = int.tryParse(val) ?? 1,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    flex: 4,
                    child: InkWell(
                      onTap: _pickRekapDate,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Tanggal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 20,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        _formatDateIndonesia(
                                          _selectedRekapDate,
                                        ),
                                        maxLines: 1,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: navyDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: navyDark,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 2. 5 KARTU FILTER STATUS RAMPING INTERAKTIF (Total, Hadir, Izin, Sakit, Alpa)
              Row(
                children: [
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Total',
                      count: totalSiswa,
                      icon: Icons.menu_book_rounded,
                      bgColor: navyDark,
                      textColor: Colors.white,
                      iconColor: Colors.white,
                      isSelected: _selectedRekapChip == 'Semua',
                      isDarkFill: true,
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Semua'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Hadir',
                      count: hadirCount,
                      icon: Icons.check_circle_rounded,
                      bgColor: const Color(0xFFE8F8F0),
                      textColor: greenSuccess,
                      iconColor: greenSuccess,
                      isSelected: _selectedRekapChip == 'Hadir',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Hadir'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Izin',
                      count: izinCount,
                      icon: Icons.assignment_rounded,
                      bgColor: const Color(0xFFEAF2FF),
                      textColor: brightBlue,
                      iconColor: brightBlue,
                      isSelected: _selectedRekapChip == 'Izin',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Izin'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Sakit',
                      count: sakitCount,
                      icon: Icons.favorite_rounded,
                      bgColor: const Color(0xFFFFFBEB),
                      textColor: orangeWarning,
                      iconColor: orangeWarning,
                      isSelected: _selectedRekapChip == 'Sakit',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Sakit'),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: _buildRekapKpiBox(
                      label: 'Alpa',
                      count: alpaCount,
                      icon: Icons.close_rounded,
                      bgColor: const Color(0xFFFEF2F2),
                      textColor: redDanger,
                      iconColor: redDanger,
                      isSelected: _selectedRekapChip == 'Alpa',
                      onTap: () =>
                          setState(() => _selectedRekapChip = 'Alpa'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 3. KARTU RINGKASAN PERSENTASE KEHADIRAN RAMPING
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: _safeProgress(kehadiranPct),
                            strokeWidth: 6.5,
                            backgroundColor: const Color(0xFFE2E8F0),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              greenSuccess,
                            ),
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${kehadiranPct.toStringAsFixed(1)}%',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: navyDark,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$hadirCount / $totalSiswa',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: navyDark,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Flexible(
                                child: Text(
                                  'Siswa Hadir',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF64748B),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                totalSiswa > 0
                                    ? Icons.trending_up_rounded
                                    : Icons.info_outline_rounded,
                                size: 14,
                                color: totalSiswa > 0
                                    ? greenSuccess
                                    : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  totalSiswa > 0
                                      ? 'Kehadiran • $teacherMapel ($activeClass)'
                                      : 'Belum ada data presensi masuk',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: totalSiswa > 0
                                        ? greenSuccess
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 4. PENCARIAN & FILTER CHIP (Semua, Hadir, Izin, Sakit, Alpa)
              TextField(
                controller: _searchController,
                onChanged: (val) => setState(() => _searchQuery = val),
                style: const TextStyle(fontSize: 13, color: navyDark),
                decoration: InputDecoration(
                  hintText: 'Cari nama atau NISN siswa...',
                  hintStyle: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFF64748B),
                    size: 19,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: ['Semua', 'Hadir', 'Izin', 'Sakit', 'Alpa']
                      .map((chipLabel) {
                    final bool isSelected = _selectedRekapChip == chipLabel;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(chipLabel),
                        selected: isSelected,
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _selectedRekapChip = chipLabel),
                        selectedColor: brightBlue,
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: isSelected ? Colors.white : navyDark,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(
                            color: isSelected
                                ? brightBlue
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 10),

              // 5. DAFTAR SISWA REAL-TIME DARI FIRESTORE (Aman dari Unbounded Height & Overflow)
              filteredStudents.isEmpty
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.fact_check_outlined,
                            size: 42,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            allStudents.isNotEmpty
                                ? 'Tidak ada siswa dengan status "$_selectedRekapChip" yang sesuai filter.'
                                : 'Belum ada data kehadiran siswa untuk $activeClass pada Pertemuan $_selectedPertemuan.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: navyDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            allStudents.isNotEmpty
                                ? 'Pilih kategori lain atau ubah kata kunci pencarian untuk melihat daftar siswa.'
                                : 'Data siswa akan tampil otomatis secara langsung saat sesi $teacherMapel dibuka dan siswa melakukan presensi.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filteredStudents.length,
                      itemBuilder: (context, index) {
                        final Map<String, dynamic> item =
                            filteredStudents[index];
                        return _buildMockupRekapStudentCard(
                          item: item,
                          teacherMapel: teacherMapel,
                          activeClass: activeClass,
                        );
                      },
                    ),
              const SizedBox(height: 12),

              // 6. TOMBOL EKSPOR LAPORAN KEHADIRAN
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brightBlue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _exportAttendanceReport(
                    teacherName: teacherName,
                    teacherMapel: teacherMapel,
                    activeClass: activeClass,
                    students: allStudents,
                  ),
                  icon: const Icon(
                    Icons.download_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  label: const Text(
                    'EKSPOR LAPORAN KEHADIRAN',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterCardDropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final List<String> safeItems = items.toSet().toList();
    if (safeItems.isEmpty) {
      safeItems.add(value);
    }
    final String safeValue =
        safeItems.contains(value) ? value : safeItems.first;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 20,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: safeValue,
                isExpanded: true,
                isDense: true,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: navyDark,
                ),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: navyDark,
                ),
                items: safeItems.map((item) {
                  return DropdownMenuItem<String>(
                    value: item,
                    child: Text(item, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRekapKpiBox({
    required String label,
    required int count,
    required IconData icon,
    required Color bgColor,
    required Color textColor,
    required Color iconColor,
    required bool isSelected,
    required VoidCallback onTap,
    bool isDarkFill = false,
  }) {
    final Color activeBorderColor = isDarkFill ? brightBlue : navyDark;
    final Color idleBorderColor = isDarkFill
        ? navyDark
        : textColor.withValues(alpha: 0.22);

    return Material(
      color: bgColor,
      elevation: isSelected ? 3 : 0,
      shadowColor: navyDark.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? activeBorderColor : idleBorderColor,
              width: isSelected ? 1.8 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  count.toString(),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight:
                      isSelected ? FontWeight.bold : FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMockupRekapStudentCard({
    required Map<String, dynamic> item,
    required String teacherMapel,
    required String activeClass,
  }) {
    final String nama = (item['nama'] ?? 'Siswa').toString();
    final String nisn = (item['nisn'] ?? '-').toString();
    final String kelas = (item['kelas'] ?? activeClass).toString();
    final String status =
        _normalizeStatusDisplay((item['status'] ?? 'Hadir').toString());
    final String waktu = (item['waktu'] ?? '-').toString();
    final String jarak = (item['jarak'] ?? '-').toString();

    Color statusColor = greenSuccess;
    Color statusBg = const Color(0xFFE1F7EE);
    if (status == 'Izin') {
      statusColor = brightBlue;
      statusBg = const Color(0xFFEAF2FF);
    } else if (status == 'Sakit') {
      statusColor = orangeWarning;
      statusBg = const Color(0xFFFFFBEB);
    } else if (status == 'Alpa') {
      statusColor = redDanger;
      statusBg = const Color(0xFFFEF2F2);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => StudentAttendanceHistorySheet.show(
            context,
            studentUid: (item['uid'] ?? item['docId'] ?? '').toString().trim(),
            studentName: nama,
            studentNisn: nisn,
            studentClass: kelas,
            teacherMapel: teacherMapel,
            onEditStatus: () =>
                _showManualOverrideSheet(item, teacherMapel, activeClass),
          ),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: statusBg,
                  child: Text(
                    nama.isNotEmpty ? nama[0].toUpperCase() : 'S',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nama,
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
                        'NISN: $nisn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Text(
                        kelas,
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      waktu,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    Text(
                      jarak,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF64748B),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== TAB 2: PROFIL GURU (DATA PRIBADI SERAGAM) ====================
  Widget _buildProfilGuruView({
    required String teacherName,
    required String nipGuru,
    required List<String> teacherSubjects,
    required List<String> teacherClasses,
    required User? currentUser,
  }) {
    final String email = currentUser?.email ?? '-';
    final String trimmedNip = nipGuru.trim();
    final bool hasValidNip = trimmedNip.isNotEmpty && trimmedNip != '-';
    final String mapelDisplay = teacherSubjects.isNotEmpty
        ? teacherSubjects.join(', ')
        : '-';
    final List<String> shortClassBadges = teacherClasses
        .map(
          (k) => k
              .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
              .trim(),
        )
        .where((k) => k.isNotEmpty && k != '-')
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          // KARTU 1: IDENTITAS UTAMA GURU
          ProfileSharedWidgets.buildIdentityCard(
            namaLengkap: teacherName,
            roleLabel: 'Guru',
            roleIcon: Icons.co_present_rounded,
            roleBadgeBg: const Color(0xFFE1F7EE),
            roleBadgeTextColor: greenSuccess,
            idLine: hasValidNip ? 'NIP: $trimmedNip' : null,
          ),
          const SizedBox(height: 14),

          // KARTU 2: INFORMASI AKUN GURU
          ProfileSharedWidgets.buildAccountInfoCard(
            rows: [
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.badge_outlined,
                label: 'NIP',
                value: hasValidNip ? trimmedNip : 'Belum diatur',
                isMutedValue: !hasValidNip,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.menu_book_outlined,
                label: 'Mata Pelajaran',
                value: mapelDisplay,
              ),
              ProfileSharedWidgets.buildChipListRow(
                icon: Icons.class_outlined,
                label: 'Kelas Mengajar',
                items: shortClassBadges,
                emptyText: 'Belum diatur',
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.email_outlined,
                label: 'Email',
                value: email,
              ),
              ProfileSharedWidgets.buildInfoRow(
                icon: Icons.devices_rounded,
                label: 'Status Perangkat',
                trailingWidget: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE1F7EE),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: greenSuccess,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Multiperangkat',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: greenSuccess,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ProfileSharedWidgets.buildCopyrightFooter(),
        ],
      ),
    );
  }
}

class _ManualAttendanceOverridePage extends StatefulWidget {
  final String studentName;
  final String studentNisn;
  final String studentClass;
  final String teacherMapel;
  final String initialStatus;
  final String initialNote;

  const _ManualAttendanceOverridePage({
    required this.studentName,
    required this.studentNisn,
    required this.studentClass,
    required this.teacherMapel,
    required this.initialStatus,
    required this.initialNote,
  });

  @override
  State<_ManualAttendanceOverridePage> createState() =>
      _ManualAttendanceOverridePageState();
}

class _ManualAttendanceOverridePageState
    extends State<_ManualAttendanceOverridePage> {
  static const Color _navyDark = Color(0xFF0B2454);
  static const Color _brightBlue = Color(0xFF1769D2);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _greenSuccess = Color(0xFF19B77A);
  static const Color _orangeWarning = Color(0xFFF59E0B);
  static const Color _redDanger = Color(0xFFDC2626);

  late String _selectedStatus;
  late final TextEditingController _noteController;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.initialStatus;
    _noteController = TextEditingController(text: widget.initialNote);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String initialChar = widget.studentName.trim().isNotEmpty
        ? widget.studentName.trim()[0].toUpperCase()
        : 'S';

    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: AppBar(
        backgroundColor: _navyDark,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ubah Status Kehadiran',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${widget.studentClass} • ${widget.teacherMapel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        maxWidth: 720,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // KARTU IDENTITAS SISWA
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xFFEAF2FF),
                      child: Text(
                        initialChar,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: _navyDark,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.studentName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: _navyDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'NISN: ${widget.studentNisn} • ${widget.studentClass}',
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
              const SizedBox(height: 14),

              // KARTU PILIHAN STATUS & CATATAN GURU
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pilih Status Kehadiran',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: _navyDark,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          const ['Hadir', 'Izin', 'Sakit', 'Alpa'].map((status) {
                        final bool isSelected = _selectedStatus == status;
                        Color chipColor = _greenSuccess;
                        if (status == 'Izin') {
                          chipColor = _brightBlue;
                        } else if (status == 'Sakit') {
                          chipColor = _orangeWarning;
                        } else if (status == 'Alpa') {
                          chipColor = _redDanger;
                        }

                        return ChoiceChip(
                          label: Text(
                            status,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isSelected ? Colors.white : _navyDark,
                            ),
                          ),
                          selected: isSelected,
                          showCheckmark: false,
                          selectedColor: chipColor,
                          backgroundColor: _bgSoft,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: isSelected
                                  ? chipColor
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          onSelected: (_) {
                            setState(() => _selectedStatus = status);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: _noteController,
                      maxLines: 4,
                      minLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: 'Catatan Guru / Keterangan Surat Izin',
                        hintText: 'Tambahkan catatan kehadiran (opsional)...',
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
                          color: _navyDark,
                          fontWeight: FontWeight.bold,
                        ),
                        filled: true,
                        fillColor: _bgSoft,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide:
                              const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: _navyDark,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: ResponsiveContainer(
            maxWidth: 720,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _navyDark,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    Navigator.of(context).pop((
                      status: _selectedStatus,
                      note: _noteController.text.trim(),
                    ));
                  },
                  icon: const Icon(Icons.save_outlined, size: 19),
                  label: const Text(
                    'Simpan Perubahan',
                    style: TextStyle(
                      fontSize: 14,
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
  }
}

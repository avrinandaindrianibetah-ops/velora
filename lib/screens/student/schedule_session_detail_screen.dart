import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/schedule_format_helper.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/local_queue_service.dart';
import '../../widgets/common/responsive_container.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import 'presence_screen.dart';
import 'widgets/local_image_preview.dart';

/// Model data terpadu untuk menampilkan rincian jadwal, status sesi guru,
/// serta bukti kehadiran / pengajuan izin siswa pada Beranda, Tab Jadwal,
/// dan [ScheduleSessionDetailScreen].
class StudentScheduleSessionDetail {
  final String scheduleId;
  final String subjectName;
  final IconData subjectIcon;
  final Color subjectIconColor;
  final String classNameDisplay;
  final String categoryLabel;
  final String cleanRoomName;
  final String teacherLabel;
  final bool isTeacherLinked;
  final String teacherRawName;
  final String dayName;
  final String startTime;
  final String endTime;
  final String timeRangeLabel;
  final bool isToday;

  // Status sesi guru hari ini (kosong jika belum ada sesi dibuka)
  final String sessionId;
  final bool isSessionActive;
  final bool isSessionClosed;
  final DateTime? sessionOpenedAt;
  final DateTime? sessionClosedAt;
  final String sessionCloseDeadlineLabel;
  final int? pertemuanKe;

  // Status kehadiran / izin siswa hari ini (kosong jika belum tercatat)
  final String attendanceStatus; // '', 'Hadir', 'Izin', 'Sakit', 'Alpa'
  final DateTime? recordedAt;
  final String recordedTimeWita;
  final String gpsDistanceLabel;
  final String gpsAccuracyLabel;
  final bool isPendingSync;
  final String reason;
  final String verificationStatus; // '', 'Menunggu', 'Disetujui', 'Ditolak'
  final String photoUrl;
  final String photoBase64;
  final String localPhotoPath;
  final String attachmentName;
  final bool isDailyLeave;
  final bool hasDuplicateSubjectToday;

  const StudentScheduleSessionDetail({
    required this.scheduleId,
    required this.subjectName,
    required this.subjectIcon,
    required this.subjectIconColor,
    required this.classNameDisplay,
    required this.categoryLabel,
    required this.cleanRoomName,
    required this.teacherLabel,
    required this.isTeacherLinked,
    required this.teacherRawName,
    required this.dayName,
    required this.startTime,
    required this.endTime,
    required this.timeRangeLabel,
    required this.isToday,
    this.sessionId = '',
    this.isSessionActive = false,
    this.isSessionClosed = false,
    this.sessionOpenedAt,
    this.sessionClosedAt,
    this.sessionCloseDeadlineLabel = '',
    this.pertemuanKe,
    this.attendanceStatus = '',
    this.recordedAt,
    this.recordedTimeWita = '',
    this.gpsDistanceLabel = '',
    this.gpsAccuracyLabel = '',
    this.isPendingSync = false,
    this.reason = '',
    this.verificationStatus = '',
    this.photoUrl = '',
    this.photoBase64 = '',
    this.localPhotoPath = '',
    this.attachmentName = '',
    this.isDailyLeave = false,
    this.hasDuplicateSubjectToday = false,
  });

  /// Label pil status real-time sesuai prioritas domain VELORA.
  String get resolvedStatusLabel {
    if (!isToday) return 'Terjadwal';
    final String lower = attendanceStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpa' || lower == 'alpha') return 'Alpa';
    if (isSessionActive) return 'Sesi Dibuka';
    if (isSessionClosed) return 'Sesi Selesai';
    final int? endMin = parseHHmmToMinutes(endTime);
    if (endMin != null) {
      final DateTime nowWita =
          DateTime.now().toUtc().add(const Duration(hours: 8));
      final int nowMin = (nowWita.hour * 60) + nowWita.minute;
      if (nowMin > endMin) return 'Sesi Selesai';
    }
    return 'Terjadwal';
  }

  bool get canSubmitPresenceNow =>
      isToday &&
      isSessionActive &&
      sessionId.isNotEmpty &&
      attendanceStatus.trim().isEmpty;

  static int? parseHHmmToMinutes(String raw) {
    final RegExpMatch? match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (match == null) return null;
    final int? h = int.tryParse(match.group(1) ?? '');
    final int? m = int.tryParse(match.group(2) ?? '');
    if (h == null || m == null) return null;
    return (h * 60) + m;
  }

  StudentScheduleSessionDetail copyWith({
    String? classNameDisplay,
    String? categoryLabel,
    String? cleanRoomName,
    String? teacherLabel,
    bool? isTeacherLinked,
    String? teacherRawName,
    bool? isToday,
    String? sessionId,
    bool? isSessionActive,
    bool? isSessionClosed,
    DateTime? sessionOpenedAt,
    bool clearSessionOpenedAt = false,
    DateTime? sessionClosedAt,
    bool clearSessionClosedAt = false,
    String? sessionCloseDeadlineLabel,
    int? pertemuanKe,
    bool clearPertemuanKe = false,
    String? attendanceStatus,
    DateTime? recordedAt,
    bool clearRecordedAt = false,
    String? recordedTimeWita,
    String? gpsDistanceLabel,
    String? gpsAccuracyLabel,
    bool? isPendingSync,
    String? reason,
    String? verificationStatus,
    String? photoUrl,
    String? photoBase64,
    String? localPhotoPath,
    String? attachmentName,
    bool? isDailyLeave,
  }) {
    return StudentScheduleSessionDetail(
      scheduleId: scheduleId,
      subjectName: subjectName,
      subjectIcon: subjectIcon,
      subjectIconColor: subjectIconColor,
      classNameDisplay: classNameDisplay ?? this.classNameDisplay,
      categoryLabel: categoryLabel ?? this.categoryLabel,
      cleanRoomName: cleanRoomName ?? this.cleanRoomName,
      teacherLabel: teacherLabel ?? this.teacherLabel,
      isTeacherLinked: isTeacherLinked ?? this.isTeacherLinked,
      teacherRawName: teacherRawName ?? this.teacherRawName,
      dayName: dayName,
      startTime: startTime,
      endTime: endTime,
      timeRangeLabel: timeRangeLabel,
      isToday: isToday ?? this.isToday,
      sessionId: sessionId ?? this.sessionId,
      isSessionActive: isSessionActive ?? this.isSessionActive,
      isSessionClosed: isSessionClosed ?? this.isSessionClosed,
      sessionOpenedAt: clearSessionOpenedAt
          ? null
          : (sessionOpenedAt ?? this.sessionOpenedAt),
      sessionClosedAt: clearSessionClosedAt
          ? null
          : (sessionClosedAt ?? this.sessionClosedAt),
      sessionCloseDeadlineLabel:
          sessionCloseDeadlineLabel ?? this.sessionCloseDeadlineLabel,
      pertemuanKe:
          clearPertemuanKe ? null : (pertemuanKe ?? this.pertemuanKe),
      attendanceStatus: attendanceStatus ?? this.attendanceStatus,
      recordedAt: clearRecordedAt ? null : (recordedAt ?? this.recordedAt),
      recordedTimeWita: recordedTimeWita ?? this.recordedTimeWita,
      gpsDistanceLabel: gpsDistanceLabel ?? this.gpsDistanceLabel,
      gpsAccuracyLabel: gpsAccuracyLabel ?? this.gpsAccuracyLabel,
      isPendingSync: isPendingSync ?? this.isPendingSync,
      reason: reason ?? this.reason,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      photoUrl: photoUrl ?? this.photoUrl,
      photoBase64: photoBase64 ?? this.photoBase64,
      localPhotoPath: localPhotoPath ?? this.localPhotoPath,
      attachmentName: attachmentName ?? this.attachmentName,
      isDailyLeave: isDailyLeave ?? this.isDailyLeave,
      hasDuplicateSubjectToday: hasDuplicateSubjectToday,
    );
  }
}

/// Halaman penuh rincian mata pelajaran siswa yang memantau sesi guru & catatan
/// kehadiran secara *real-time* dari Firestore tanpa perlu memuat ulang manual.
class ScheduleSessionDetailScreen extends StatefulWidget {
  final StudentScheduleSessionDetail initialDetail;
  final String uid;
  final String studentClass;
  final bool hasDuplicateSubjectToday;
  final Future<void> Function()? onRequestLeave;

  const ScheduleSessionDetailScreen({
    super.key,
    required this.initialDetail,
    required this.uid,
    required this.studentClass,
    this.hasDuplicateSubjectToday = false,
    this.onRequestLeave,
  });

  @override
  State<ScheduleSessionDetailScreen> createState() =>
      _ScheduleSessionDetailScreenState();
}

class _ScheduleSessionDetailScreenState
    extends State<ScheduleSessionDetailScreen> {
  static const Color _navyDark = Color(0xFF0B1F4B);
  static const Color _pageBg = Color(0xFFF8FAFC);
  static const Color _brightBlue = Color(0xFF1E5AA8);
  static const Color _tealDark = Color(0xFF0F766E);
  static const Color _greenText = Color(0xFF15803D);
  static const Color _greenLiveDot = Color(0xFF16A34A);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _redText = Color(0xFFDC2626);

  // Koordinat SMA Negeri 2 Tondano dinamis (disinkronkan dari SecuritySettingsService)
  double get _schoolLat => SecuritySettingsService.cached.schoolLat;
  double get _schoolLng => SecuritySettingsService.cached.schoolLng;

  late String _effectiveUid;
  Timer? _tickTimer;
  DateTime _nowWita = DateTime.now().toUtc().add(const Duration(hours: 8));

  // Langganan stream real-time Firestore
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sessionsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _leaveSub;

  bool _hasSessionsSnapshot = false;
  bool _hasAttendanceSnapshot = false;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestSessionDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestAttendanceDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _latestLeaveDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<Map<String, dynamic>> _pendingOfflineRecords =
      const <Map<String, dynamic>>[];

  // Cache dekode base64 agar tidak re-decode di setiap build
  String _cachedPhotoBase64Raw = '';
  Uint8List? _decodedPhotoBytes;

  DateTime _currentWita() => DateTime.now().toUtc().add(const Duration(hours: 8));
  DateTime _toWita(DateTime dt) => dt.toUtc().add(const Duration(hours: 8));

  @override
  void initState() {
    super.initState();
    _effectiveUid = widget.uid.trim().isNotEmpty
        ? widget.uid.trim()
        : (FirebaseAuth.instance.currentUser?.uid ?? '').trim();
    _syncDecodedPhotoCache(widget.initialDetail.photoBase64);
    _startRealtimeListeners();
    _loadPendingOfflineQueue();

    _tickTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      setState(() {
        _nowWita = _currentWita();
      });
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _sessionsSub?.cancel();
    _attendanceSub?.cancel();
    _leaveSub?.cancel();
    super.dispose();
  }

  void _startRealtimeListeners() {
    final FirebaseFirestore db = FirebaseFirestore.instance;

    _sessionsSub = db.collection('sessions').snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _latestSessionDocs = snap.docs;
          _hasSessionsSnapshot = true;
          _nowWita = _currentWita();
        });
      },
      onError: (_) {},
    );

    if (_effectiveUid.isNotEmpty) {
      _attendanceSub = db
          .collection('attendance_records')
          .where('siswa_id', isEqualTo: _effectiveUid)
          .snapshots()
          .listen(
        (QuerySnapshot<Map<String, dynamic>> snap) {
          if (!mounted) return;
          setState(() {
            _latestAttendanceDocs = snap.docs;
            _hasAttendanceSnapshot = true;
            _nowWita = _currentWita();
          });
        },
        onError: (_) {},
      );

      _leaveSub = db
          .collection('izin')
          .where('siswa_id', isEqualTo: _effectiveUid)
          .snapshots()
          .listen(
        (QuerySnapshot<Map<String, dynamic>> snap) {
          if (!mounted) return;
          setState(() {
            _latestLeaveDocs = snap.docs;
          });
        },
        onError: (_) {},
      );
    }
  }

  Future<void> _loadPendingOfflineQueue() async {
    try {
      final List<Map<String, dynamic>> rows =
          await LocalQueueService.getPendingData();
      final List<Map<String, dynamic>> normalized = <Map<String, dynamic>>[];
      for (final Map<String, dynamic> row in rows) {
        final String rowUid = (row['student_uid'] ?? '').toString().trim();
        if (_effectiveUid.isNotEmpty &&
            rowUid.isNotEmpty &&
            rowUid != _effectiveUid) {
          continue;
        }
        final String sid = (row['session_id'] ?? '').toString().trim();
        final String rowMapel =
            (row['mapel'] ?? row['mata_pelajaran'] ?? '').toString().trim();
        final String tsRaw = (row['timestamp'] ?? '').toString().trim();
        final DateTime parsed = DateTime.tryParse(tsRaw) ?? DateTime.now();
        final DateTime wita = _toWita(parsed);
        final double? lat = row['latitude'] is num
            ? (row['latitude'] as num).toDouble()
            : double.tryParse((row['latitude'] ?? '').toString());
        final double? lng = row['longitude'] is num
            ? (row['longitude'] as num).toDouble()
            : double.tryParse((row['longitude'] ?? '').toString());
        String distLabel = '';
        if (lat != null && lng != null) {
          final double distMeters = Geolocator.distanceBetween(
            lat,
            lng,
            _schoolLat,
            _schoolLng,
          );
          distLabel = _formatDistanceMeters(distMeters);
        }
        normalized.add(<String, dynamic>{
          'docId': 'offline_$sid',
          'sessionId': sid,
          'scheduleId': '',
          'waktuMulai': '',
          'tanggalKey': _formatDateKey(wita),
          'tanggalLabel': '',
          'mapel': rowMapel.isNotEmpty ? rowMapel : '',
          'status': 'Hadir',
          'sortTime': parsed,
          'gpsDistanceLabel': distLabel,
          'gpsAccuracyLabel': '',
          'localPhotoPath': (row['image_path'] ?? '').toString().trim(),
          'photoUrl': '',
          'photoBase64': '',
          'attachmentName': '',
          'verificationStatus': '',
          'catatan': '',
          'isDailyLeave': false,
          'isLeaveRequest': false,
          'isPendingSync': true,
        });
      }
      if (!mounted) return;
      setState(() => _pendingOfflineRecords = normalized);
    } catch (_) {}
  }

  // ==================== HELPER NORMALISASI & WAKTU WITA ====================

  String _normalizeClassName(String rawKelas) {
    return rawKelas
        .replaceFirst(RegExp(r'^kelas\s+', caseSensitive: false), '')
        .trim()
        .toLowerCase();
  }

  String _dayNameFromDate(DateTime dt) {
    switch (dt.weekday) {
      case DateTime.monday:
        return 'Senin';
      case DateTime.tuesday:
        return 'Selasa';
      case DateTime.wednesday:
        return 'Rabu';
      case DateTime.thursday:
        return 'Kamis';
      case DateTime.friday:
        return 'Jumat';
      case DateTime.saturday:
        return 'Sabtu';
      default:
        return 'Minggu';
    }
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _formatDateKey(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _normalizeHHmmKey(String raw) {
    final RegExpMatch? m = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (m == null) return '';
    final String h = (m.group(1) ?? '00').padLeft(2, '0');
    final String min = (m.group(2) ?? '00').padLeft(2, '0');
    return '$h:$min';
  }

  String _cleanHHmm(String raw) {
    final RegExpMatch? match = RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(raw);
    if (match == null) {
      return raw
          .replaceAll(RegExp(r'\s*WITA$', caseSensitive: false), '')
          .trim();
    }
    final String h = (match.group(1) ?? '00').padLeft(2, '0');
    final String m = (match.group(2) ?? '00').padLeft(2, '0');
    return '$h:$m';
  }

  DateTime? _extractOptionalDateTime(dynamic timestampValue) {
    if (timestampValue is Timestamp) return timestampValue.toDate();
    if (timestampValue is DateTime &&
        timestampValue.millisecondsSinceEpoch > 0) {
      return timestampValue;
    }
    return null;
  }

  String _formatClockHHmm(DateTime? dt) {
    if (dt == null || dt.millisecondsSinceEpoch <= 0) return '';
    final DateTime wita = _toWita(dt);
    final String h = wita.hour.toString().padLeft(2, '0');
    final String m = wita.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatClockHHmmWita(DateTime? dt) {
    final String clock = _formatClockHHmm(dt);
    return clock.isNotEmpty ? '$clock WITA' : '';
  }

  String _formatShortIndonesianDate(DateTime dt) {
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
    final DateTime wita = _toWita(dt);
    final String day = wita.day.toString().padLeft(2, '0');
    final String month = months[wita.month - 1];
    return '$day $month ${wita.year}';
  }

  String _formatCountdownMinutes(int totalMinutes) {
    if (totalMinutes <= 1) return 'sebentar lagi';
    final int hours = totalMinutes ~/ 60;
    final int mins = totalMinutes % 60;
    if (hours <= 0) return '$mins menit lagi';
    if (mins == 0) return '$hours jam lagi';
    return '$hours jam $mins menit lagi';
  }

  String _formatDistanceMeters(double meters) {
    if (meters.isNaN || meters.isInfinite || meters < 0) return '';
    if (meters < 1000) return '${meters.round()} m';
    final double km = meters / 1000.0;
    final List<String> parts = km.toStringAsFixed(1).split('.');
    final String intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (Match match) => '${match[1]}.',
    );
    final String decPart = parts.length > 1 ? parts[1] : '0';
    return '$intPart,$decPart km';
  }

  String _formatDistanceDisplay(String raw) {
    final String clean = raw.trim();
    if (clean.isEmpty || clean == '-') return '';
    final RegExpMatch? m =
        RegExp(r'([0-9]+(?:[.,][0-9]+)?)').firstMatch(clean);
    if (m == null) return clean;
    final double? val =
        double.tryParse((m.group(1) ?? '').replaceAll(',', '.'));
    if (val == null || val.isNaN || val.isInfinite || val < 0) return clean;
    final bool isAlreadyKm = clean.toLowerCase().contains('km');
    final double meters = isAlreadyKm ? val * 1000.0 : val;
    return _formatDistanceMeters(meters);
  }

  String _normalizeAttendanceStatusDisplay(String rawStatus) {
    final String lower = rawStatus.trim().toLowerCase();
    if (lower == 'hadir') return 'Hadir';
    if (lower == 'izin') return 'Izin';
    if (lower == 'sakit') return 'Sakit';
    if (lower == 'alpha' || lower == 'alpa') return 'Alpa';
    return rawStatus.trim().isNotEmpty ? rawStatus.trim() : 'Hadir';
  }

  String _extractVerificationStatus(
    Map<String, dynamic> raw,
    String normalizedStatus,
  ) {
    if (normalizedStatus != 'Izin' && normalizedStatus != 'Sakit') return '';
    final String rawSt = (raw['status_verifikasi'] ??
            raw['statusVerifikasi'] ??
            raw['status_pengajuan'] ??
            raw['statusPengajuan'] ??
            '')
        .toString()
        .trim()
        .toLowerCase();
    if (rawSt == 'disetujui' ||
        rawSt == 'approved' ||
        rawSt == 'diterima' ||
        rawSt == 'terverifikasi') {
      return 'Disetujui';
    }
    if (rawSt == 'ditolak' || rawSt == 'rejected') {
      return 'Ditolak';
    }
    return 'Menunggu';
  }

  String _extractPhotoOrAttachmentUrl(Map<String, dynamic> raw) {
    const List<String> urlKeys = <String>[
      'foto_url',
      'photoUrl',
      'photo_url',
      'selfie_url',
      'selfieUrl',
      'image_url',
      'imageUrl',
      'lampiran_url',
      'lampiranUrl',
      'attachment_url',
      'attachmentUrl',
      'bukti_url',
      'buktiUrl',
    ];
    for (final String key in urlKeys) {
      final String val = (raw[key] ?? '').toString().trim();
      if (val.startsWith('http://') || val.startsWith('https://')) {
        return val;
      }
    }
    return '';
  }

  String _extractImageBase64(Map<String, dynamic> raw) {
    const List<String> b64Keys = <String>[
      'foto_base64',
      'photoBase64',
      'selfie_base64',
      'lampiran_base64',
      'attachment_base64',
      'bukti_base64',
    ];
    for (final String key in b64Keys) {
      final String val = (raw[key] ?? '').toString().trim();
      if (val.isNotEmpty) return val;
    }
    return '';
  }

  String _extractCloseDeadlineLabel(Map<String, dynamic> data) {
    final dynamic rawDeadline = data['batasWaktu'] ??
        data['batas_waktu'] ??
        data['expireAt'] ??
        data['expire_at'];
    if (rawDeadline is Timestamp) {
      return _formatClockHHmm(rawDeadline.toDate());
    }
    if (rawDeadline is DateTime) {
      return _formatClockHHmm(rawDeadline);
    }
    final String textDeadline = (rawDeadline ??
            data['waktu_tutup'] ??
            data['jamSelesai'] ??
            data['jam_selesai'] ??
            '')
        .toString()
        .trim();
    return _normalizeHHmmKey(textDeadline);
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

  bool _isSessionDocFromToday(Map<String, dynamic> data, DateTime nowWita) {
    final String todayKey = _formatDateKey(nowWita);
    final String docKey = (data['tanggalKey'] ?? '').toString().trim();
    if (docKey.isNotEmpty) return docKey == todayKey;

    final dynamic ts = data['openedAt'] ??
        data['waktu_buka'] ??
        data['created_at'] ??
        data['closedAt'] ??
        data['closed_at'];
    if (ts is Timestamp) {
      return _isSameCalendarDay(_toWita(ts.toDate()), nowWita);
    }
    if (ts is DateTime) {
      return _isSameCalendarDay(_toWita(ts), nowWita);
    }
    return _isSessionDocLive(data);
  }

  bool _isRecordFromToday(
    Map<String, dynamic> rec,
    String todayKey,
    DateTime nowWita,
  ) {
    final String recKey = (rec['tanggalKey'] ?? '').toString().trim();
    if (recKey.isNotEmpty) return recKey == todayKey;
    final DateTime? recDt =
        rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
    return recDt != null &&
        recDt.millisecondsSinceEpoch > 0 &&
        _isSameCalendarDay(_toWita(recDt), nowWita);
  }

  // ==================== RESOLUSI DATA REAL-TIME ====================

  Map<String, dynamic>? _findLiveTodaySession(DateTime nowWita) {
    final StudentScheduleSessionDetail base = widget.initialDetail;
    final String normStudentClass = _normalizeClassName(
      widget.studentClass.trim().isNotEmpty && widget.studentClass.trim() != '-'
          ? widget.studentClass
          : base.classNameDisplay,
    );
    final String targetSchedId = base.scheduleId.trim();
    final String initialSessionId = base.sessionId.trim();
    final String mapelLower = base.subjectName.trim().toLowerCase();
    final String normStart = _normalizeHHmmKey(base.startTime);
    final int? slotStartMin =
        StudentScheduleSessionDetail.parseHHmmToMinutes(base.startTime);
    final int? slotEndMin =
        StudentScheduleSessionDetail.parseHHmmToMinutes(base.endTime);

    final List<Map<String, dynamic>> todayClassSessions =
        <Map<String, dynamic>>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestSessionDocs) {
      final Map<String, dynamic> data = doc.data();
      final String docClass = _normalizeClassName((data['kelas'] ?? '').toString());
      if (normStudentClass.isNotEmpty &&
          docClass.isNotEmpty &&
          docClass != normStudentClass) {
        continue;
      }
      if (!_isSessionDocFromToday(data, nowWita)) continue;

      final String mapel = (data['mataPelajaran'] ??
              data['mapel'] ??
              data['mata_pelajaran'] ??
              '')
          .toString()
          .trim();
      final bool isActive = _isSessionDocLive(data);
      final bool isClosed = !isActive && _isSessionDocClosed(data);
      final DateTime? openedAt = _extractOptionalDateTime(
        data['openedAt'] ?? data['waktu_buka'] ?? data['created_at'],
      );
      final DateTime? closedAt = _extractOptionalDateTime(
        data['closedAt'] ?? data['closed_at'],
      );
      final String guru = (data['guru_nama'] ??
              data['guruName'] ??
              data['nama_guru'] ??
              data['guru'] ??
              '')
          .toString()
          .trim();
      final String waktuMulai = (data['jamMulai'] ??
              data['waktu_mulai'] ??
              data['jam_mulai'] ??
              '')
          .toString()
          .trim();
      final int pertemuanKe = int.tryParse(
            (data['pertemuanKe'] ?? data['pertemuan_ke'] ?? '').toString(),
          ) ??
          1;

      todayClassSessions.add(<String, dynamic>{
        'sessionId': doc.id,
        'scheduleId':
            (data['scheduleId'] ?? data['schedule_id'] ?? '').toString().trim(),
        'mapel': mapel,
        'guru': guru,
        'waktuMulai': waktuMulai,
        'pertemuanKe': pertemuanKe,
        'isActive': isActive,
        'isClosed': isClosed,
        'openedAt': openedAt,
        'closedAt': closedAt,
        'closeDeadlineLabel': _extractCloseDeadlineLabel(data),
      });
    }

    // Prioritaskan sesi aktif, lalu yang paling baru dibuka
    todayClassSessions.sort((a, b) {
      final bool aAct = a['isActive'] == true;
      final bool bAct = b['isActive'] == true;
      if (aAct != bAct) return aAct ? -1 : 1;
      final DateTime dtA = a['openedAt'] is DateTime
          ? a['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime dtB = b['openedAt'] is DateTime
          ? b['openedAt'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });

    // 1. Cocokkan tepat berdasarkan `scheduleId`
    if (targetSchedId.isNotEmpty) {
      for (final Map<String, dynamic> sesi in todayClassSessions) {
        if ((sesi['scheduleId'] ?? '').toString().trim() == targetSchedId) {
          return sesi;
        }
      }
    }

    // 2. Untuk sesi pengganti tanpa `scheduleId`, cocokkan berdasarkan `initialSessionId`
    if (targetSchedId.isEmpty && initialSessionId.isNotEmpty) {
      for (final Map<String, dynamic> sesi in todayClassSessions) {
        if ((sesi['sessionId'] ?? '').toString().trim() == initialSessionId) {
          return sesi;
        }
      }
    }

    // 3. Fallback dokumen sesi lama tanpa `scheduleId` -> cocokkan `subjectName + startTime`
    if (mapelLower.isNotEmpty && normStart.isNotEmpty) {
      for (final Map<String, dynamic> sesi in todayClassSessions) {
        final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
        if (sSchedId.isNotEmpty &&
            targetSchedId.isNotEmpty &&
            sSchedId != targetSchedId) {
          continue;
        }
        final String sMapel =
            (sesi['mapel'] ?? '').toString().trim().toLowerCase();
        if (sMapel != mapelLower) continue;
        final String sStart =
            _normalizeHHmmKey((sesi['waktuMulai'] ?? '').toString());
        if (sStart.isNotEmpty && sStart == normStart) {
          return sesi;
        }
      }
    }

    // 4. Fallback aman untuk sesi lama tanpa `scheduleId` & tanpa `jamMulai`
    if (mapelLower.isNotEmpty) {
      for (final Map<String, dynamic> sesi in todayClassSessions) {
        final String sSchedId = (sesi['scheduleId'] ?? '').toString().trim();
        if (sSchedId.isNotEmpty) continue;
        final String sMapel =
            (sesi['mapel'] ?? '').toString().trim().toLowerCase();
        if (sMapel != mapelLower) continue;

        if (!widget.hasDuplicateSubjectToday &&
            !base.hasDuplicateSubjectToday) {
          return sesi;
        }
        final DateTime? openedAt =
            sesi['openedAt'] is DateTime ? sesi['openedAt'] as DateTime : null;
        if (openedAt != null && slotStartMin != null && slotEndMin != null) {
          final DateTime openedWita = _toWita(openedAt);
          final int openedMin = (openedWita.hour * 60) + openedWita.minute;
          if (openedMin >= slotStartMin - 15 && openedMin <= slotEndMin + 15) {
            return sesi;
          }
        }
      }
    }

    return null;
  }

  List<Map<String, dynamic>> _buildNormalizedAttendanceRecords() {
    // Indeks dokumen `izin` agar perubahan status verifikasi guru di koleksi `izin`
    // juga tercermin real-time pada halaman ini.
    final Map<String, Map<String, dynamic>> leaveByDocId =
        <String, Map<String, dynamic>>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> lDoc
        in _latestLeaveDocs) {
      leaveByDocId[lDoc.id] = lDoc.data();
    }

    final List<Map<String, dynamic>> records = <Map<String, dynamic>>[];
    final Set<String> seenLeaveIds = <String>{};
    final Set<String> seenDailyLeaveKeys = <String>{};

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _latestAttendanceDocs) {
      final Map<String, dynamic> raw = doc.data();
      final bool isDailyLeave = raw['pengajuan_harian'] == true;
      final String tanggalKey = (raw['tanggalKey'] ?? '').toString().trim();
      if (isDailyLeave && tanggalKey.isNotEmpty) {
        if (seenDailyLeaveKeys.contains(tanggalKey)) continue;
        seenDailyLeaveKeys.add(tanggalKey);
      }

      // Cek apakah ada dokumen pendamping di koleksi `izin`
      Map<String, dynamic>? linkedLeave;
      if (doc.id.startsWith('izin_')) {
        final String leaveId = doc.id.substring(5);
        if (leaveByDocId.containsKey(leaveId)) {
          linkedLeave = leaveByDocId[leaveId];
          seenLeaveIds.add(leaveId);
        }
      }

      final String normalizedStatus = _normalizeAttendanceStatusDisplay(
        (raw['status'] ?? raw['jenis'] ?? 'Hadir').toString(),
      );
      final bool isLeaveRequest = raw['pengajuan_izin'] == true ||
          isDailyLeave ||
          normalizedStatus == 'Izin' ||
          normalizedStatus == 'Sakit';
      final String rawMapel = (raw['mataPelajaran'] ??
              raw['mata_pelajaran'] ??
              raw['mapel'] ??
              (isDailyLeave ? 'Seharian (Semua Mapel)' : 'Mata Pelajaran'))
          .toString()
          .trim();
      final String catatan = (raw['alasan'] ??
              raw['catatan_guru'] ??
              raw['keterangan'] ??
              linkedLeave?['alasan'] ??
              '')
          .toString()
          .trim();
      final dynamic rawTime = raw['waktu_absen'] ??
          raw['waktuPresensi'] ??
          raw['createdAt'] ??
          raw['created_at'];
      final DateTime sortTime = _extractOptionalDateTime(rawTime) ??
          DateTime.fromMillisecondsSinceEpoch(0);

      String verifStatus = _extractVerificationStatus(raw, normalizedStatus);
      if (linkedLeave != null &&
          (normalizedStatus == 'Izin' || normalizedStatus == 'Sakit')) {
        final String leaveVerif =
            _extractVerificationStatus(linkedLeave, normalizedStatus);
        if (leaveVerif == 'Disetujui' || leaveVerif == 'Ditolak') {
          verifStatus = leaveVerif;
        }
      }

      String photoUrl = _extractPhotoOrAttachmentUrl(raw);
      if (photoUrl.isEmpty && linkedLeave != null) {
        photoUrl = _extractPhotoOrAttachmentUrl(linkedLeave);
      }
      String photoBase64 = _extractImageBase64(raw);
      if (photoBase64.isEmpty && linkedLeave != null) {
        photoBase64 = _extractImageBase64(linkedLeave);
      }
      String attachmentName = (raw['lampiran_nama'] ??
              raw['attachment_name'] ??
              raw['file_name'] ??
              linkedLeave?['lampiran_nama'] ??
              '')
          .toString()
          .trim();

      records.add(<String, dynamic>{
        'docId': doc.id,
        'sessionId':
            (raw['sessionId'] ?? raw['session_id'] ?? '').toString().trim(),
        'scheduleId':
            (raw['scheduleId'] ?? raw['schedule_id'] ?? '').toString().trim(),
        'waktuMulai': (raw['jamMulai'] ??
                raw['jam_mulai'] ??
                raw['waktu_mulai'] ??
                '')
            .toString()
            .trim(),
        'tanggalKey': tanggalKey,
        'tanggalLabel': (raw['tanggalLabel'] ?? '').toString().trim(),
        'mapel': rawMapel.isNotEmpty ? rawMapel : 'Mata Pelajaran',
        'status': normalizedStatus,
        'sortTime': sortTime,
        'catatan': catatan,
        'isDailyLeave': isDailyLeave,
        'isLeaveRequest': isLeaveRequest,
        'gpsDistanceLabel':
            (raw['jarak_meter'] ?? raw['jarak'] ?? raw['distance'] ?? '')
                .toString()
                .trim(),
        'gpsAccuracyLabel':
            (raw['akurasi_gps'] ?? raw['accuracy'] ?? '').toString().trim(),
        'verificationStatus': verifStatus,
        'photoUrl': photoUrl,
        'photoBase64': photoBase64,
        'localPhotoPath': (raw['image_path'] ??
                raw['foto_path'] ??
                raw['photo_path'] ??
                '')
            .toString()
            .trim(),
        'attachmentName': attachmentName,
        'isPendingSync': raw['status_sinkronisasi'] == false,
      });
    }

    // Tambahkan dokumen dari koleksi `izin` jika belum memiliki pasangan di `attendance_records`
    for (final QueryDocumentSnapshot<Map<String, dynamic>> lDoc
        in _latestLeaveDocs) {
      if (seenLeaveIds.contains(lDoc.id)) continue;
      final Map<String, dynamic> raw = lDoc.data();
      final bool isDailyLeave = raw['pengajuan_harian'] == true;
      final String tanggalKey = (raw['tanggalKey'] ?? '').toString().trim();
      if (isDailyLeave &&
          tanggalKey.isNotEmpty &&
          seenDailyLeaveKeys.contains(tanggalKey)) {
        continue;
      }
      final String normalizedStatus = _normalizeAttendanceStatusDisplay(
        (raw['jenis'] ?? raw['status'] ?? 'Izin').toString(),
      );
      final String rawMapel = (raw['mataPelajaran'] ??
              raw['mata_pelajaran'] ??
              raw['mapel'] ??
              (isDailyLeave ? 'Seharian (Semua Mapel)' : 'Mata Pelajaran'))
          .toString()
          .trim();
      final dynamic rawTime =
          raw['waktu_absen'] ?? raw['createdAt'] ?? raw['created_at'];
      final DateTime sortTime = _extractOptionalDateTime(rawTime) ??
          DateTime.fromMillisecondsSinceEpoch(0);

      records.add(<String, dynamic>{
        'docId': 'izin_${lDoc.id}',
        'sessionId': '',
        'scheduleId':
            (raw['scheduleId'] ?? raw['schedule_id'] ?? '').toString().trim(),
        'waktuMulai': '',
        'tanggalKey': tanggalKey,
        'tanggalLabel': (raw['tanggalLabel'] ?? '').toString().trim(),
        'mapel': rawMapel.isNotEmpty ? rawMapel : 'Mata Pelajaran',
        'status': normalizedStatus,
        'sortTime': sortTime,
        'catatan': (raw['alasan'] ?? raw['keterangan'] ?? '').toString().trim(),
        'isDailyLeave': isDailyLeave,
        'isLeaveRequest': true,
        'gpsDistanceLabel': '',
        'gpsAccuracyLabel': '',
        'verificationStatus': _extractVerificationStatus(raw, normalizedStatus),
        'photoUrl': _extractPhotoOrAttachmentUrl(raw),
        'photoBase64': _extractImageBase64(raw),
        'localPhotoPath': '',
        'attachmentName': (raw['lampiran_nama'] ??
                raw['attachment_name'] ??
                raw['file_name'] ??
                '')
            .toString()
            .trim(),
        'isPendingSync': false,
      });
    }

    records.sort((a, b) {
      final DateTime dtA = a['sortTime'] is DateTime
          ? a['sortTime'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      final DateTime dtB = b['sortTime'] is DateTime
          ? b['sortTime'] as DateTime
          : DateTime.fromMillisecondsSinceEpoch(0);
      return dtB.compareTo(dtA);
    });

    return records;
  }

  Map<String, dynamic>? _findMatchingTodayAttendanceRecord({
    required List<Map<String, dynamic>> todayFirestoreRecords,
    required List<Map<String, dynamic>> todayOfflineRecords,
    required String sessionId,
    required String scheduleId,
    required String subjectName,
    required String startTime,
    required String endTime,
  }) {
    final String cleanSid = sessionId.trim();
    final String cleanSchedId = scheduleId.trim();
    final String mapelLower = subjectName.trim().toLowerCase();
    final String normStart = _normalizeHHmmKey(startTime);

    // 1. Prioritas utama: `sessionId` persis sama
    if (cleanSid.isNotEmpty) {
      for (final Map<String, dynamic> rec in todayFirestoreRecords) {
        if ((rec['sessionId'] ?? '').toString().trim() == cleanSid) {
          return rec;
        }
      }
      for (final Map<String, dynamic> off in todayOfflineRecords) {
        if ((off['sessionId'] ?? '').toString().trim() == cleanSid) {
          return off;
        }
      }
    }

    // 2. Prioritas kedua: `scheduleId` persis sama
    if (cleanSchedId.isNotEmpty) {
      for (final Map<String, dynamic> rec in todayFirestoreRecords) {
        if ((rec['scheduleId'] ?? '').toString().trim() == cleanSchedId) {
          return rec;
        }
      }
    }

    // 3. Izin / Sakit satu hari penuh
    for (final Map<String, dynamic> rec in todayFirestoreRecords) {
      final String st = (rec['status'] ?? '').toString().trim();
      if (rec['isDailyLeave'] == true && (st == 'Izin' || st == 'Sakit')) {
        return rec;
      }
    }

    // 4. Fallback dokumen lama tanpa `sessionId`/`scheduleId`: `mapel + jamMulai`
    final int? slotStartMin =
        StudentScheduleSessionDetail.parseHHmmToMinutes(startTime);
    final int? slotEndMin =
        StudentScheduleSessionDetail.parseHHmmToMinutes(endTime);

    Map<String, dynamic>? subjectLeaveFallback;
    Map<String, dynamic>? legacySubjectFallback;

    for (final Map<String, dynamic> rec in todayFirestoreRecords) {
      final String recSid = (rec['sessionId'] ?? '').toString().trim();
      final String recSchedId = (rec['scheduleId'] ?? '').toString().trim();
      if (recSid.isNotEmpty && cleanSid.isNotEmpty && recSid != cleanSid) {
        continue;
      }
      if (recSchedId.isNotEmpty &&
          cleanSchedId.isNotEmpty &&
          recSchedId != cleanSchedId) {
        continue;
      }

      final String recMapelLower =
          (rec['mapel'] ?? '').toString().trim().toLowerCase();
      if (recMapelLower != mapelLower) continue;

      final String recStart =
          _normalizeHHmmKey((rec['waktuMulai'] ?? '').toString());
      if (normStart.isNotEmpty && recStart.isNotEmpty && recStart == normStart) {
        return rec;
      }

      if (rec['isLeaveRequest'] == true && recSid.isEmpty && recSchedId.isEmpty) {
        subjectLeaveFallback ??= rec;
        continue;
      }

      if (recSid.isEmpty && recSchedId.isEmpty) {
        if (!widget.hasDuplicateSubjectToday &&
            !widget.initialDetail.hasDuplicateSubjectToday) {
          legacySubjectFallback ??= rec;
        } else if (slotStartMin != null && slotEndMin != null) {
          final DateTime? recDt =
              rec['sortTime'] is DateTime ? rec['sortTime'] as DateTime : null;
          if (recDt != null && recDt.millisecondsSinceEpoch > 0) {
            final DateTime recWita = _toWita(recDt);
            final int recMin = (recWita.hour * 60) + recWita.minute;
            if (recMin >= slotStartMin - 15 && recMin <= slotEndMin + 15) {
              legacySubjectFallback ??= rec;
            }
          }
        }
      }
    }

    return subjectLeaveFallback ?? legacySubjectFallback;
  }

  ({
    StudentScheduleSessionDetail detail,
    List<Map<String, dynamic>> subjectHistory,
  }) _resolveLiveState() {
    final StudentScheduleSessionDetail base = widget.initialDetail;
    final DateTime nowWita = _nowWita;
    final String todayKey = _formatDateKey(nowWita);
    final String actualTodayName = _dayNameFromDate(nowWita);
    final bool isTodayLive = base.dayName.trim().isNotEmpty
        ? base.dayName.trim().toLowerCase() == actualTodayName.toLowerCase()
        : base.isToday;

    // 1. Sesi guru real-time hari ini
    String liveSessionId = isTodayLive ? base.sessionId : '';
    bool liveSessionActive = isTodayLive && base.isSessionActive;
    bool liveSessionClosed = isTodayLive && base.isSessionClosed;
    DateTime? liveOpenedAt = isTodayLive ? base.sessionOpenedAt : null;
    DateTime? liveClosedAt = isTodayLive ? base.sessionClosedAt : null;
    String liveDeadline = isTodayLive ? base.sessionCloseDeadlineLabel : '';
    int? livePertemuan = isTodayLive ? base.pertemuanKe : null;
    String liveTeacherRaw = base.teacherRawName;
    String liveTeacherLabel = base.teacherLabel;
    bool liveTeacherLinked = base.isTeacherLinked;

    if (_hasSessionsSnapshot) {
      final Map<String, dynamic>? matchedSession =
          isTodayLive ? _findLiveTodaySession(nowWita) : null;
      if (matchedSession != null) {
        liveSessionId = (matchedSession['sessionId'] ?? '').toString().trim();
        liveSessionActive = matchedSession['isActive'] == true;
        liveSessionClosed = matchedSession['isClosed'] == true;
        liveOpenedAt = matchedSession['openedAt'] is DateTime
            ? matchedSession['openedAt'] as DateTime
            : null;
        liveClosedAt = matchedSession['closedAt'] is DateTime
            ? matchedSession['closedAt'] as DateTime
            : null;
        liveDeadline =
            (matchedSession['closeDeadlineLabel'] ?? '').toString().trim();
        livePertemuan = matchedSession['pertemuanKe'] is int
            ? matchedSession['pertemuanKe'] as int
            : null;

        final String sessionGuru =
            (matchedSession['guru'] ?? '').toString().trim();
        if (liveTeacherRaw.trim().isEmpty && sessionGuru.isNotEmpty) {
          final ScheduleTeacherDisplay info =
              ScheduleFormatHelper.formatTeacherInfo(sessionGuru);
          liveTeacherRaw = sessionGuru;
          liveTeacherLabel = info.label;
          liveTeacherLinked = info.isLinked;
        }
      } else {
        liveSessionId = '';
        liveSessionActive = false;
        liveSessionClosed = false;
        liveOpenedAt = null;
        liveClosedAt = null;
        liveDeadline = '';
        livePertemuan = null;
      }
    }

    // 2. Riwayat & status kehadiran siswa real-time
    final List<Map<String, dynamic>> allAttendance =
        _buildNormalizedAttendanceRecords();
    final List<Map<String, dynamic>> todayFirestoreRecords = allAttendance
        .where((rec) => _isRecordFromToday(rec, todayKey, nowWita))
        .toList();
    final List<Map<String, dynamic>> todayOfflineRecords =
        _pendingOfflineRecords
            .where((rec) => _isRecordFromToday(rec, todayKey, nowWita))
            .toList();

    StudentScheduleSessionDetail resolvedDetail = base.copyWith(
      isToday: isTodayLive,
      teacherRawName: liveTeacherRaw,
      teacherLabel: liveTeacherLabel,
      isTeacherLinked: liveTeacherLinked,
      sessionId: liveSessionId,
      isSessionActive: liveSessionActive,
      isSessionClosed: liveSessionClosed,
      sessionOpenedAt: liveOpenedAt,
      clearSessionOpenedAt: liveOpenedAt == null,
      sessionClosedAt: liveClosedAt,
      clearSessionClosedAt: liveClosedAt == null,
      sessionCloseDeadlineLabel: liveDeadline,
      pertemuanKe: livePertemuan,
      clearPertemuanKe: livePertemuan == null,
    );

    if (_hasAttendanceSnapshot || _pendingOfflineRecords.isNotEmpty) {
      final Map<String, dynamic>? matchedTodayRec = isTodayLive
          ? _findMatchingTodayAttendanceRecord(
              todayFirestoreRecords: todayFirestoreRecords,
              todayOfflineRecords: todayOfflineRecords,
              sessionId: liveSessionId,
              scheduleId: base.scheduleId,
              subjectName: base.subjectName,
              startTime: base.startTime,
              endTime: base.endTime,
            )
          : null;

      if (matchedTodayRec != null) {
        final String attStatus =
            (matchedTodayRec['status'] ?? '').toString().trim();
        final DateTime? recAt = matchedTodayRec['sortTime'] is DateTime &&
                (matchedTodayRec['sortTime'] as DateTime)
                        .millisecondsSinceEpoch >
                    0
            ? matchedTodayRec['sortTime'] as DateTime
            : null;
        final String recWita =
            attStatus == 'Hadir' ? _formatClockHHmmWita(recAt) : '';

        resolvedDetail = resolvedDetail.copyWith(
          attendanceStatus: attStatus,
          recordedAt: recAt,
          clearRecordedAt: recAt == null,
          recordedTimeWita: recWita,
          gpsDistanceLabel:
              (matchedTodayRec['gpsDistanceLabel'] ?? '').toString().trim(),
          gpsAccuracyLabel:
              (matchedTodayRec['gpsAccuracyLabel'] ?? '').toString().trim(),
          isPendingSync: matchedTodayRec['isPendingSync'] == true,
          reason: (matchedTodayRec['catatan'] ?? '').toString().trim(),
          verificationStatus:
              (matchedTodayRec['verificationStatus'] ?? '').toString().trim(),
          photoUrl: (matchedTodayRec['photoUrl'] ?? '').toString().trim(),
          photoBase64:
              (matchedTodayRec['photoBase64'] ?? '').toString().trim(),
          localPhotoPath:
              (matchedTodayRec['localPhotoPath'] ?? '').toString().trim(),
          attachmentName:
              (matchedTodayRec['attachmentName'] ?? '').toString().trim(),
          isDailyLeave: matchedTodayRec['isDailyLeave'] == true,
        );
      } else if (_hasAttendanceSnapshot) {
        resolvedDetail = resolvedDetail.copyWith(
          attendanceStatus: '',
          clearRecordedAt: true,
          recordedTimeWita: '',
          gpsDistanceLabel: '',
          gpsAccuracyLabel: '',
          isPendingSync: false,
          reason: '',
          verificationStatus: '',
          photoUrl: '',
          photoBase64: '',
          localPhotoPath: '',
          attachmentName: '',
          isDailyLeave: false,
        );
      }
    }

    // 3. Kumpulkan seluruh riwayat kehadiran khusus mata pelajaran ini
    final String mapelLower = base.subjectName.trim().toLowerCase();
    final String schedId = base.scheduleId.trim();
    final List<Map<String, dynamic>> subjectHistory = <Map<String, dynamic>>[];
    final Set<String> seenSessionIds = <String>{};

    for (final Map<String, dynamic> rec in allAttendance) {
      final String recSchedId = (rec['scheduleId'] ?? '').toString().trim();
      final String recMapelLower =
          (rec['mapel'] ?? '').toString().trim().toLowerCase();
      final bool matchesSched =
          schedId.isNotEmpty && recSchedId.isNotEmpty && recSchedId == schedId;
      final bool matchesSubject =
          rec['isDailyLeave'] != true && recMapelLower == mapelLower;
      if (!matchesSched && !matchesSubject) continue;

      final String recSid = (rec['sessionId'] ?? '').toString().trim();
      if (recSid.isNotEmpty) seenSessionIds.add(recSid);
      subjectHistory.add(rec);
    }

    // Sertakan presensi offline hari ini untuk sesi aktif ini jika belum tersinkron ke server
    if (liveSessionId.isNotEmpty && !seenSessionIds.contains(liveSessionId)) {
      for (final Map<String, dynamic> off in todayOfflineRecords) {
        if ((off['sessionId'] ?? '').toString().trim() == liveSessionId) {
          subjectHistory.insert(0, off);
          break;
        }
      }
    }

    return (detail: resolvedDetail, subjectHistory: subjectHistory);
  }

  // ==================== PRATINJAU FOTO & NAVIGASI ====================

  void _syncDecodedPhotoCache(String rawBase64) {
    final String trimmed = rawBase64.trim();
    if (trimmed == _cachedPhotoBase64Raw) return;
    _cachedPhotoBase64Raw = trimmed;
    if (trimmed.isEmpty) {
      _decodedPhotoBytes = null;
      return;
    }
    try {
      final String payload =
          trimmed.contains(',') ? trimmed.split(',').last.trim() : trimmed;
      final Uint8List bytes = base64Decode(payload);
      _decodedPhotoBytes = bytes.isNotEmpty ? bytes : null;
    } catch (_) {
      _decodedPhotoBytes = null;
    }
  }

  bool _hasVisualProof(StudentScheduleSessionDetail d) {
    if (d.photoUrl.trim().isNotEmpty) return true;
    if (_decodedPhotoBytes != null && _decodedPhotoBytes!.isNotEmpty) {
      return true;
    }
    if (localImageFileExists(d.localPhotoPath)) return true;
    return false;
  }

  Widget? _buildProofImage(
    StudentScheduleSessionDetail d, {
    BoxFit fit = BoxFit.cover,
  }) {
    final String url = d.photoUrl.trim();
    if (url.isNotEmpty) {
      return Image.network(
        url,
        fit: fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _brightBlue,
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => Center(
          child: Text(
            'Pratinjau gambar tidak tersedia',
            style: AppTypography.supporting(fontSize: 12),
          ),
        ),
      );
    }
    if (_decodedPhotoBytes != null && _decodedPhotoBytes!.isNotEmpty) {
      return Image.memory(
        _decodedPhotoBytes!,
        fit: fit,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return buildLocalImagePreview(d.localPhotoPath, fit: fit);
  }

  void _openFullScreenPhoto(StudentScheduleSessionDetail d, String title) {
    final Widget? fullImg = _buildProofImage(d, fit: BoxFit.contain);
    if (fullImg == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.88),
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.primaryInfo(
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    color: const Color(0xFF090E1A),
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.72,
                    ),
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: fullImg,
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

  Future<void> _openPresenceScreen(StudentScheduleSessionDetail d) async {
    if (!mounted || !d.canSubmitPresenceNow) return;
    final String rawClass = widget.studentClass.trim();
    final dynamic result = await Navigator.of(context).push<dynamic>(
      MaterialPageRoute<dynamic>(
        builder: (_) => PresenceScreen(
          isTeacher: false,
          subject: d.subjectName,
          subjectName: d.subjectName,
          className: rawClass.isNotEmpty && rawClass != '-' ? rawClass : null,
          sessionId: d.sessionId,
          scheduleId: d.scheduleId.isNotEmpty ? d.scheduleId : null,
          room: d.cleanRoomName,
          teacherName: d.teacherRawName,
          sessionTime: d.timeRangeLabel,
          scheduleTime: d.timeRangeLabel,
        ),
      ),
    );
    await _loadPendingOfflineQueue();
    if (result == true && mounted) {
      setState(() {
        _nowWita = _currentWita();
      });
    }
  }

  // ==================== KOMPONEN VISUAL CLEAN LIST ====================

  ({Color bg, Color border, Color text, bool showLiveDot}) _statusPillStyle(
    String status,
  ) {
    switch (status) {
      case 'Hadir':
        return (
          bg: const Color(0xFFDCFCE7),
          border: const Color(0xFFBBF7D0),
          text: _greenText,
          showLiveDot: false,
        );
      case 'Izin':
        return (
          bg: const Color(0xFFEFF6FF),
          border: const Color(0xFFBFDBFE),
          text: _brightBlue,
          showLiveDot: false,
        );
      case 'Sakit':
        return (
          bg: const Color(0xFFFFFBEB),
          border: const Color(0xFFFDE68A),
          text: _amberText,
          showLiveDot: false,
        );
      case 'Alpa':
        return (
          bg: const Color(0xFFFEF2F2),
          border: const Color(0xFFFECACA),
          text: _redText,
          showLiveDot: false,
        );
      case 'Sesi Dibuka':
        return (
          bg: const Color(0xFFDCFCE7),
          border: const Color(0xFF86EFAC),
          text: _greenText,
          showLiveDot: true,
        );
      case 'Sesi Selesai':
      case 'Terjadwal':
      default:
        return (
          bg: const Color(0xFFF1F5F9),
          border: const Color(0xFFE2E8F0),
          text: AppTypography.inkSecondary,
          showLiveDot: false,
        );
    }
  }

  Widget _buildStatusPill(String statusLabel, {bool compact = false}) {
    final ({Color bg, Color border, Color text, bool showLiveDot}) pill =
        _statusPillStyle(statusLabel);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: pill.bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: pill.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (pill.showLiveDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: _greenLiveDot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            statusLabel,
            style: AppTypography.subtitle(
              fontSize: compact ? 11 : 11.5,
              fontWeight: FontWeight.w600,
              color: pill.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardSurface({
    required Widget child,
    Color backgroundColor = Colors.white,
    Color borderColor = const Color(0xFFE2E8F0),
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }

  /// KARTU 1 — Header Info Mata Pelajaran
  Widget _buildHeaderInfoCard(StudentScheduleSessionDetail d) {
    final String statusLabel = d.resolvedStatusLabel;
    final List<String> roomMetaParts = <String>[
      if (d.classNameDisplay.trim().isNotEmpty && d.classNameDisplay != '-')
        d.classNameDisplay.trim(),
      if (d.categoryLabel.trim().isNotEmpty) d.categoryLabel.trim(),
      if (d.cleanRoomName.trim().isNotEmpty && d.cleanRoomName != '-')
        d.cleanRoomName.trim(),
    ];

    return _buildCardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: d.isSessionActive && d.isToday
                      ? const Color(0xFFF0FDF4)
                      : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  d.subjectIcon,
                  size: 23,
                  color: d.isSessionActive && d.isToday
                      ? _greenText
                      : d.subjectIconColor,
                ),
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
                            d.subjectName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.primaryInfo(
                              fontSize: 16.5,
                              color: _navyDark,
                              height: 1.25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _buildStatusPill(statusLabel),
                      ],
                    ),
                    if (roomMetaParts.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        roomMetaParts.join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.supporting(
                          fontSize: 12.5,
                          color: AppTypography.inkSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(
              height: 1,
              thickness: 0.8,
              color: Color(0xFFF1F5F9),
            ),
          ),
          Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 16,
                color: AppTypography.inkMuted,
              ),
              const SizedBox(width: 8),
              Text(
                'Guru Pengampu',
                style: AppTypography.supporting(
                  fontSize: 12.5,
                  color: AppTypography.inkMuted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  d.teacherLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: AppTypography.supporting(
                    fontSize: 13,
                    fontWeight:
                        d.isTeacherLinked ? FontWeight.w600 : FontWeight.w400,
                    color: d.isTeacherLinked
                        ? _navyDark
                        : AppTypography.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// KARTU 2 — Waktu & Sesi Presensi (kontekstual real-time terhadap waktu WITA)
  Widget _buildTimeAndSessionCard(StudentScheduleSessionDetail d) {
    final String cleanStart = _cleanHHmm(d.startTime);
    final String cleanEnd = _cleanHHmm(d.endTime);

    Widget statusBanner;

    if (d.isToday && d.isSessionActive) {
      final String openedClock = _formatClockHHmm(d.sessionOpenedAt);
      final String openedText = openedClock.isNotEmpty
          ? openedClock
          : (cleanStart.isNotEmpty ? cleanStart : '-');
      final String cleanDeadline = _cleanHHmm(d.sessionCloseDeadlineLabel);

      final List<String> metaNotes = <String>[
        if (d.pertemuanKe != null && d.pertemuanKe! > 0)
          'Pertemuan ${d.pertemuanKe}',
        if (cleanDeadline.isNotEmpty) 'Batas presensi hingga $cleanDeadline WITA',
      ];
      final String actionPrompt = d.attendanceStatus.trim().isEmpty
          ? 'Segera lakukan presensi menggunakan tombol Presensi Sekarang di bawah.'
          : 'Kehadiran Anda untuk sesi ini sudah tercatat.';

      statusBanner = Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDF4),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFBBF7D0)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(top: 4.5),
              decoration: const BoxDecoration(
                color: _greenLiveDot,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sesi presensi sedang dibuka pukul $openedText WITA',
                    style: AppTypography.clockStatus(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _greenText,
                      letterSpacing: -0.15,
                      height: 1.35,
                    ),
                  ),
                  if (metaNotes.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      metaNotes.join(' • '),
                      style: AppTypography.clockStatus(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: _tealDark,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    actionPrompt,
                    style: AppTypography.supporting(
                      fontSize: 12,
                      color: AppTypography.inkSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (d.isToday && d.isSessionClosed) {
      final String openedClock = _formatClockHHmm(d.sessionOpenedAt);
      final String closedClock = _formatClockHHmm(d.sessionClosedAt);
      final String msg = openedClock.isNotEmpty && closedClock.isNotEmpty
          ? 'Sesi presensi berlangsung pukul $openedClock - $closedClock WITA dan telah ditutup.'
          : (openedClock.isNotEmpty
              ? 'Sesi presensi dibuka pukul $openedClock WITA dan telah ditutup.'
              : 'Sesi presensi hari ini telah ditutup oleh guru.');

      statusBanner = _buildNeutralContextRow(
        icon: Icons.lock_clock_outlined,
        iconColor: AppTypography.inkMuted,
        message: msg,
        textColor: AppTypography.inkSecondary,
      );
    } else if (!d.isToday) {
      final String cleanRange = d.timeRangeLabel.trim().isNotEmpty &&
              d.timeRangeLabel.trim() != '-'
          ? d.timeRangeLabel.trim()
          : (cleanStart.isNotEmpty && cleanEnd.isNotEmpty
              ? '$cleanStart - $cleanEnd WITA'
              : (cleanStart.isNotEmpty ? '$cleanStart WITA' : '-'));
      statusBanner = _buildNeutralContextRow(
        icon: Icons.event_note_outlined,
        iconColor: _brightBlue,
        message: 'Dijadwalkan setiap hari ${d.dayName}, pukul $cleanRange.',
        textColor: AppTypography.inkSecondary,
      );
    } else {
      // Hari ini, belum dibuka guru
      final int? startMin =
          StudentScheduleSessionDetail.parseHHmmToMinutes(d.startTime);
      final int? endMin =
          StudentScheduleSessionDetail.parseHHmmToMinutes(d.endTime);
      final int nowMin = (_nowWita.hour * 60) + _nowWita.minute;

      if (startMin != null && nowMin < startMin) {
        final String countdown = _formatCountdownMinutes(startMin - nowMin);
        statusBanner = _buildNeutralContextRow(
          icon: Icons.hourglass_top_rounded,
          iconColor: _brightBlue,
          message:
              'Dimulai pukul $cleanStart WITA ($countdown) — menunggu guru membuka sesi.',
          textColor: AppTypography.inkSecondary,
        );
      } else if (endMin != null && nowMin > endMin) {
        statusBanner = _buildNeutralContextRow(
          icon: Icons.schedule_outlined,
          iconColor: AppTypography.inkMuted,
          message: cleanEnd.isNotEmpty
              ? 'Jam pelajaran berakhir pukul $cleanEnd WITA — tidak ada sesi presensi yang dibuka.'
              : 'Jam pelajaran hari ini telah berakhir.',
          textColor: AppTypography.inkMuted,
        );
      } else {
        statusBanner = _buildNeutralContextRow(
          icon: Icons.pending_actions_rounded,
          iconColor: _amberText,
          message:
              'Jam pelajaran berlangsung — menunggu guru membuka sesi presensi.',
          textColor: AppTypography.inkSecondary,
        );
      }
    }

    return _buildCardSurface(
      borderColor: (d.isToday && d.isSessionActive)
          ? const Color(0xFF86EFAC)
          : const Color(0xFFE2E8F0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'WAKTU & SESI PRESENSI',
            style: AppTypography.groupLabel(fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 17,
                color: _navyDark,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${d.dayName} • ${d.timeRangeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.clockStatus(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _navyDark,
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 11),
            child: Divider(
              height: 1,
              thickness: 0.8,
              color: Color(0xFFF1F5F9),
            ),
          ),
          statusBanner,
        ],
      ),
    );
  }

  Widget _buildNeutralContextRow({
    required IconData icon,
    required Color iconColor,
    required String message,
    required Color textColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1.5),
          child: Icon(icon, size: 17, color: iconColor),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            style: AppTypography.clockStatus(
              fontSize: 12.5,
              fontWeight: FontWeight.w400,
              color: textColor,
              letterSpacing: -0.1,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCleanInfoRow({
    required String label,
    required Widget valueWidget,
    Color dividerColor = const Color(0xFFE2E8F0),
    bool showTopDivider = true,
  }) {
    return Column(
      children: [
        if (showTopDivider)
          Divider(height: 1, thickness: 0.8, color: dividerColor),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 124,
                child: Text(
                  label,
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: AppTypography.inkSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: valueWidget,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProofPreviewTile({
    required StudentScheduleSessionDetail d,
    required String title,
    required Color borderColor,
  }) {
    final Widget? img = _buildProofImage(d, fit: BoxFit.cover);
    if (img == null) return const SizedBox.shrink();

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openFullScreenPhoto(d, title),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                height: 148,
                child: img,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.zoom_in_rounded,
                      size: 15,
                      color: AppTypography.inkMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Ketuk foto untuk memperbesar',
                        style: AppTypography.supporting(
                          fontSize: 11.5,
                          color: AppTypography.inkMuted,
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
    );
  }

  /// KARTU 3 — Status Kehadiran Hari Ini (muncul jika sudah ada catatan hari ini)
  Widget _buildTodayAttendanceStatusCard(StudentScheduleSessionDetail d) {
    final String lower = d.attendanceStatus.trim().toLowerCase();
    if (!d.isToday || lower.isEmpty) return const SizedBox.shrink();

    // 1. HADIR
    if (lower == 'hadir') {
      final String formattedDist = _formatDistanceDisplay(d.gpsDistanceLabel);
      final String recordedText = d.recordedTimeWita.trim().isNotEmpty
          ? d.recordedTimeWita.trim()
          : (_formatClockHHmmWita(d.recordedAt).isNotEmpty
              ? _formatClockHHmmWita(d.recordedAt)
              : 'Tercatat hari ini');

      return _buildCardSurface(
        backgroundColor: const Color(0xFFF0FDF4),
        borderColor: const Color(0xFFBBF7D0),
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: _greenText,
                ),
                const SizedBox(width: 7),
                Text(
                  'STATUS KEHADIRAN HARI INI',
                  style: AppTypography.groupLabel(
                    fontSize: 11,
                    color: _greenText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildCleanInfoRow(
              label: 'Status',
              showTopDivider: false,
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Text(
                'Hadir',
                textAlign: TextAlign.right,
                style: AppTypography.dataValue(
                  fontSize: 13.5,
                  color: _greenText,
                ),
              ),
            ),
            _buildCleanInfoRow(
              label: 'Waktu Tercatat',
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Text(
                recordedText,
                textAlign: TextAlign.right,
                style: AppTypography.clockStatus(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _navyDark,
                ),
              ),
            ),
            if (formattedDist.isNotEmpty)
              _buildCleanInfoRow(
                label: 'Verifikasi GPS',
                dividerColor: const Color(0xFFDCFCE7),
                valueWidget: Text(
                  d.gpsAccuracyLabel.trim().isNotEmpty
                      ? '$formattedDist (Akurasi ${d.gpsAccuracyLabel.trim()})'
                      : formattedDist,
                  textAlign: TextAlign.right,
                  style: AppTypography.clockStatus(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: _navyDark,
                  ),
                ),
              ),
            _buildCleanInfoRow(
              label: 'Sinkronisasi',
              dividerColor: const Color(0xFFDCFCE7),
              valueWidget: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    d.isPendingSync
                        ? Icons.cloud_upload_outlined
                        : Icons.cloud_done_outlined,
                    size: 15,
                    color: d.isPendingSync ? _amberText : _greenText,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      d.isPendingSync
                          ? 'Menunggu sinkronisasi'
                          : 'Tersimpan di server',
                      textAlign: TextAlign.right,
                      style: AppTypography.subtitle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: d.isPendingSync ? _amberText : _greenText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_hasVisualProof(d)) ...[
              const SizedBox(height: 6),
              _buildProofPreviewTile(
                d: d,
                title: 'Foto Verifikasi Kehadiran',
                borderColor: const Color(0xFFBBF7D0),
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      );
    }

    // 2. IZIN / SAKIT
    if (lower == 'izin' || lower == 'sakit') {
      final bool isIzin = lower == 'izin';
      final Color bg =
          isIzin ? const Color(0xFFEFF6FF) : const Color(0xFFFFFBEB);
      final Color border =
          isIzin ? const Color(0xFFBFDBFE) : const Color(0xFFFDE68A);
      final Color divider =
          isIzin ? const Color(0xFFDBEAFE) : const Color(0xFFFEF3C7);
      final Color accent = isIzin ? _brightBlue : _amberText;

      final String verifLabel = d.verificationStatus.trim().isNotEmpty
          ? d.verificationStatus.trim()
          : 'Menunggu';
      Color verifBg = const Color(0xFFFEF3C7);
      Color verifText = _amberText;
      if (verifLabel == 'Disetujui') {
        verifBg = const Color(0xFFDCFCE7);
        verifText = _greenText;
      } else if (verifLabel == 'Ditolak') {
        verifBg = const Color(0xFFFEE2E2);
        verifText = _redText;
      }

      return _buildCardSurface(
        backgroundColor: bg,
        borderColor: border,
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isIzin
                      ? Icons.assignment_turned_in_rounded
                      : Icons.medical_services_outlined,
                  size: 17,
                  color: accent,
                ),
                const SizedBox(width: 7),
                Text(
                  'STATUS KEHADIRAN HARI INI',
                  style: AppTypography.groupLabel(
                    fontSize: 11,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildCleanInfoRow(
              label: 'Status',
              showTopDivider: false,
              dividerColor: divider,
              valueWidget: Text(
                d.isDailyLeave
                    ? '${d.attendanceStatus} (Satu Hari Penuh)'
                    : d.attendanceStatus,
                textAlign: TextAlign.right,
                style: AppTypography.dataValue(
                  fontSize: 13.5,
                  color: accent,
                ),
              ),
            ),
            _buildCleanInfoRow(
              label: 'Verifikasi Guru',
              dividerColor: divider,
              valueWidget: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: verifBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  verifLabel,
                  style: AppTypography.subtitle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: verifText,
                  ),
                ),
              ),
            ),
            if (d.reason.trim().isNotEmpty)
              _buildCleanInfoRow(
                label: 'Alasan',
                dividerColor: divider,
                valueWidget: Text(
                  d.reason.trim(),
                  textAlign: TextAlign.right,
                  style: AppTypography.body(
                    fontSize: 12.5,
                    color: AppTypography.inkBody,
                    height: 1.4,
                  ),
                ),
              ),
            if (_hasVisualProof(d)) ...[
              const SizedBox(height: 6),
              _buildProofPreviewTile(
                d: d,
                title: 'Lampiran Bukti ${d.attendanceStatus}',
                borderColor: border,
              ),
              const SizedBox(height: 6),
            ] else if (d.attachmentName.trim().isNotEmpty)
              _buildCleanInfoRow(
                label: 'Lampiran Bukti',
                dividerColor: divider,
                valueWidget: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_file_rounded, size: 14, color: accent),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        d.attachmentName.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: AppTypography.subtitle(
                          fontSize: 12,
                          color: _navyDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    // 3. ALPA
    return _buildCardSurface(
      backgroundColor: const Color(0xFFFEF2F2),
      borderColor: const Color(0xFFFECACA),
      padding: const EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.cancel_outlined,
            size: 20,
            color: _redText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alpa',
                  style: AppTypography.primaryInfo(
                    fontSize: 14.5,
                    color: _redText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tidak tercatat hadir hingga sesi ditutup',
                  style: AppTypography.supporting(
                    fontSize: 12.5,
                    color: const Color(0xFF991B1B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryMetricTile({
    required String label,
    required int count,
    required Color bgColor,
    required Color borderColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            maxLines: 1,
            style: AppTypography.clockStatus(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: valueColor,
              letterSpacing: -0.3,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.subtitle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: valueColor.withValues(alpha: 0.9),
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }

  /// KARTU 4 — Riwayat Kehadiran Mapel Ini
  Widget _buildSubjectHistoryCard(List<Map<String, dynamic>> history) {
    int hadirCount = 0;
    int izinCount = 0;
    int sakitCount = 0;
    int alpaCount = 0;

    for (final Map<String, dynamic> rec in history) {
      final String st = (rec['status'] ?? '').toString().trim().toLowerCase();
      if (st == 'hadir') {
        hadirCount++;
      } else if (st == 'izin') {
        izinCount++;
      } else if (st == 'sakit') {
        sakitCount++;
      } else if (st == 'alpa' || st == 'alpha') {
        alpaCount++;
      }
    }

    final List<Map<String, dynamic>> latestFive = history.take(5).toList();

    return _buildCardSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'RIWAYAT KEHADIRAN MAPEL INI',
                  style: AppTypography.groupLabel(fontSize: 11),
                ),
              ),
              if (history.isNotEmpty)
                Text(
                  '${history.length} catatan',
                  style: AppTypography.clockStatus(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppTypography.inkMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // 4 kotak ringkasan angka tabular
          ResponsiveFourCardGrid(
            spacing: 8,
            children: [
              _buildSummaryMetricTile(
                label: 'Hadir',
                count: hadirCount,
                bgColor: const Color(0xFFF0FDF4),
                borderColor: const Color(0xFFDCFCE7),
                valueColor: _greenText,
              ),
              _buildSummaryMetricTile(
                label: 'Izin',
                count: izinCount,
                bgColor: const Color(0xFFEFF6FF),
                borderColor: const Color(0xFFDBEAFE),
                valueColor: _brightBlue,
              ),
              _buildSummaryMetricTile(
                label: 'Sakit',
                count: sakitCount,
                bgColor: const Color(0xFFFFFBEB),
                borderColor: const Color(0xFFFEF3C7),
                valueColor: _amberText,
              ),
              _buildSummaryMetricTile(
                label: 'Alpa',
                count: alpaCount,
                bgColor: const Color(0xFFFEF2F2),
                borderColor: const Color(0xFFFEE2E2),
                valueColor: _redText,
              ),
            ],
          ),

          const Padding(
            padding: EdgeInsets.only(top: 14, bottom: 8),
            child: Divider(
              height: 1,
              thickness: 0.8,
              color: Color(0xFFF1F5F9),
            ),
          ),

          if (latestFive.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    size: 16,
                    color: AppTypography.inkHint,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Belum ada riwayat kehadiran untuk mata pelajaran ini.',
                      style: AppTypography.supporting(
                        fontSize: 12.5,
                        color: AppTypography.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: List<Widget>.generate(latestFive.length, (int index) {
                final Map<String, dynamic> rec = latestFive[index];
                final String status =
                    (rec['status'] ?? 'Hadir').toString().trim();
                final DateTime? dt = rec['sortTime'] is DateTime &&
                        (rec['sortTime'] as DateTime).millisecondsSinceEpoch > 0
                    ? rec['sortTime'] as DateTime
                    : null;
                final String tanggalLabel =
                    (rec['tanggalLabel'] ?? '').toString().trim();
                final String dateText = dt != null
                    ? _formatShortIndonesianDate(dt)
                    : (tanggalLabel.isNotEmpty
                        ? tanggalLabel
                        : (rec['tanggalKey'] ?? '-').toString());
                final bool isPending = rec['isPendingSync'] == true;
                final String timeText = isPending
                    ? 'Menunggu sinkronisasi'
                    : (dt != null && status == 'Hadir'
                        ? _formatClockHHmmWita(dt)
                        : (rec['isLeaveRequest'] == true
                            ? 'Pengajuan $status'
                            : (dt != null ? _formatClockHHmmWita(dt) : '-')));

                return Column(
                  children: [
                    if (index > 0)
                      const Divider(
                        height: 1,
                        thickness: 0.8,
                        color: Color(0xFFF1F5F9),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dateText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.primaryInfo(
                                    fontSize: 13.5,
                                    color: _navyDark,
                                    height: 1.25,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  timeText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.clockStatus(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                    color: isPending
                                        ? _amberText
                                        : AppTypography.inkMuted,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          _buildStatusPill(status, compact: true),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
        ],
      ),
    );
  }

  /// STICKY BOTTOM ACTION BAR (Kondisi A, B, dan C)
  Widget _buildStickyBottomBar(StudentScheduleSessionDetail d) {
    final String lowerAtt = d.attendanceStatus.trim().toLowerCase();
    final bool hasTodayRecord = d.isToday && lowerAtt.isNotEmpty;

    Widget content;

    // KONDISI C — Siswa sudah tercatat Hadir / Izin / Sakit / Alpa hari ini
    if (hasTodayRecord) {
      IconData icon = Icons.check_circle_rounded;
      Color iconColor = _greenText;
      Color bgColor = const Color(0xFFF0FDF4);
      Color borderColor = const Color(0xFFBBF7D0);
      String bannerText;

      if (lowerAtt == 'hadir') {
        final String clock = d.recordedTimeWita.trim().isNotEmpty
            ? d.recordedTimeWita.trim()
            : _formatClockHHmmWita(d.recordedAt);
        bannerText = d.isPendingSync
            ? 'Presensi Anda tercatat lokal (menunggu sinkronisasi)'
            : (clock.isNotEmpty
                ? 'Kehadiran Anda sudah tercatat pada $clock'
                : 'Kehadiran Anda hari ini sudah tercatat');
      } else if (lowerAtt == 'izin' || lowerAtt == 'sakit') {
        final bool isIzin = lowerAtt == 'izin';
        icon = isIzin
            ? Icons.assignment_turned_in_rounded
            : Icons.medical_services_outlined;
        iconColor = isIzin ? _brightBlue : _amberText;
        bgColor = isIzin ? const Color(0xFFEFF6FF) : const Color(0xFFFFFBEB);
        borderColor =
            isIzin ? const Color(0xFFBFDBFE) : const Color(0xFFFDE68A);
        final String verif = d.verificationStatus.trim().isNotEmpty
            ? ' • ${d.verificationStatus.trim()}'
            : '';
        bannerText = 'Pengajuan ${d.attendanceStatus} Anda sudah tercatat$verif';
      } else {
        icon = Icons.cancel_outlined;
        iconColor = _redText;
        bgColor = const Color(0xFFFEF2F2);
        borderColor = const Color(0xFFFECACA);
        bannerText = 'Tercatat Alpa — sesi presensi telah ditutup';
      }

      content = Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Icon(icon, size: 19, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                bannerText,
                style: AppTypography.clockStatus(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: iconColor,
                  letterSpacing: -0.15,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // KONDISI A — Sesi sedang AKTIF dibuka guru & siswa belum presensi
    else if (d.canSubmitPresenceNow) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => _openPresenceScreen(d),
              icon: const Icon(Icons.camera_alt_outlined, size: 20),
              label: Text(
                'Presensi Sekarang',
                style: AppTypography.button(
                  fontSize: 14.5,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          if (d.isToday && widget.onRequestLeave != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 36,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: _brightBlue,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => widget.onRequestLeave?.call(),
                child: Text(
                  'Ajukan Izin / Sakit',
                  style: AppTypography.button(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _brightBlue,
                  ),
                ),
              ),
            ),
          ],
        ],
      );
    }
    // KONDISI B — Sesi BELUM dibuka / bukan hari ini / sesi ditutup
    else {
      final int? endMin =
          StudentScheduleSessionDetail.parseHHmmToMinutes(d.endTime);
      final int nowMin = (_nowWita.hour * 60) + _nowWita.minute;
      final bool isClosedOrEndedToday =
          d.isToday && (d.isSessionClosed || (endMin != null && nowMin > endMin));

      final String disabledLabel = isClosedOrEndedToday
          ? 'Sesi Presensi Ditutup'
          : 'Presensi Belum Dibuka';
      final IconData disabledIcon = isClosedOrEndedToday
          ? Icons.lock_outline_rounded
          : Icons.schedule_rounded;

      final Widget disabledPresenceBtn = SizedBox(
        height: 46,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            disabledBackgroundColor: const Color(0xFFE2E8F0),
            disabledForegroundColor: AppTypography.inkMuted,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: null,
          icon: Icon(disabledIcon, size: 18),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              disabledLabel,
              maxLines: 1,
              style: AppTypography.button(
                fontSize: 13.5,
                color: AppTypography.inkMuted,
              ),
            ),
          ),
        ),
      );

      final bool showSecondaryLeave =
          d.isToday && widget.onRequestLeave != null;

      if (showSecondaryLeave) {
        content = Row(
          children: [
            Expanded(
              flex: 5,
              child: SizedBox(
                height: 46,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _brightBlue,
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => widget.onRequestLeave?.call(),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Ajukan Izin / Sakit',
                      maxLines: 1,
                      style: AppTypography.button(
                        fontSize: 13.5,
                        color: _brightBlue,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 6,
              child: disabledPresenceBtn,
            ),
          ],
        );
      } else {
        content = SizedBox(
          width: double.infinity,
          child: disabledPresenceBtn,
        );
      }
    }

    return VeloraFormBottomBar(
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final ({
      StudentScheduleSessionDetail detail,
      List<Map<String, dynamic>> subjectHistory,
    }) resolved = _resolveLiveState();
    final StudentScheduleSessionDetail d = resolved.detail;
    _syncDecodedPhotoCache(d.photoBase64);

    final List<String> appBarSubParts = <String>[
      if (d.classNameDisplay.trim().isNotEmpty && d.classNameDisplay != '-')
        d.classNameDisplay.trim(),
      if (d.cleanRoomName.trim().isNotEmpty && d.cleanRoomName != '-')
        d.cleanRoomName.trim(),
    ];
    final String appBarSubtitle = appBarSubParts.join(' • ');

    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8FAFC) : _pageBg,
      appBar: VeloraAdaptivePageHeader(
        title: d.subjectName,
        subtitle: appBarSubtitle.isNotEmpty
            ? appBarSubtitle
            : 'SMA Negeri 2 Tondano',
        desktopActions: <Widget>[
          if (d.isToday &&
              d.attendanceStatus.trim().isEmpty &&
              widget.onRequestLeave != null)
            OutlinedButton(
              onPressed: () => widget.onRequestLeave?.call(),
              style: OutlinedButton.styleFrom(
                foregroundColor: _brightBlue,
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Ajukan Izin / Sakit',
                style: AppTypography.subtitle(
                  fontSize: 13,
                  color: _brightBlue,
                ),
              ),
            ),
          if (d.canSubmitPresenceNow) ...<Widget>[
            const SizedBox(width: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _navyDark,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () => _openPresenceScreen(d),
              icon: const Icon(Icons.camera_alt_outlined, size: 18),
              label: Text(
                'Presensi Sekarang',
                style: AppTypography.button(
                  fontSize: 13.5,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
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
                    Expanded(
                      flex: 7,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeaderInfoCard(d),
                          const SizedBox(height: 16),
                          _buildTimeAndSessionCard(d),
                          if (d.isToday &&
                              d.attendanceStatus.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildTodayAttendanceStatusCard(d),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 5,
                      child: _buildSubjectHistoryCard(resolved.subjectHistory),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeaderInfoCard(d),
                    const SizedBox(height: 12),
                    _buildTimeAndSessionCard(d),
                    if (d.isToday && d.attendanceStatus.trim().isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildTodayAttendanceStatusCard(d),
                    ],
                    const SizedBox(height: 12),
                    _buildSubjectHistoryCard(resolved.subjectHistory),
                  ],
                ),
        ),
      ),
      bottomNavigationBar: isDesktop ? null : _buildStickyBottomBar(d),
    );
  }
}

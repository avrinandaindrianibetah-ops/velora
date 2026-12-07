import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/platform_io_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/class_service.dart';
import '../../services/report_export_service.dart';
import '../../widgets/pickers/grouped_class_picker.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';
import '../../widgets/common/student_attendance_history_widgets.dart';

/// Halaman **Pantau Presensi & Izin Admin** (read-only lintas seluruh kelas)
/// dengan 2 tab:
/// 1. `Harian`: pantau catatan `Hadir`, `Izin`, `Sakit`, dan `Alpa` per tanggal & kelas.
/// 2. `Pantau EWS`: daftar siswa berisiko batas kehadiran minimal 75% (16 pertemuan).
class AdminAttendanceMonitorScreen extends StatefulWidget {
  /// Filter status awal untuk Tab `Harian`:
  /// `'Semua'`, `'Hadir'`, `'Izin / Sakit'`, `'Izin'`, `'Sakit'`, atau `'Alpa'`.
  final String? initialStatusFilter;

  /// Indeks tab awal (`0` = Harian, `1` = Pantau EWS).
  final int initialTabIndex;

  const AdminAttendanceMonitorScreen({
    super.key,
    this.initialStatusFilter,
    this.initialTabIndex = 0,
  });

  @override
  State<AdminAttendanceMonitorScreen> createState() =>
      _AdminAttendanceMonitorScreenState();
}

class _AdminAttendanceMonitorScreenState
    extends State<AdminAttendanceMonitorScreen>
    with SingleTickerProviderStateMixin {
  static const Color _navyPrimary = Color(0xFF0B1F4B);
  static const Color _accentBlue = Color(0xFF1E5AA8);
  static const Color _bgSoft = Color(0xFFF3F6FC);
  static const Color _borderSoft = Color(0xFFE2E8F0);
  static const Color _dividerColor = Color(0xFFE8EEF5);

  static const Color _greenText = Color(0xFF15803D);
  static const Color _greenBg = Color(0xFFECFDF5);
  static const Color _blueText = Color(0xFF1E5AA8);
  static const Color _blueBg = Color(0xFFEFF6FF);
  static const Color _amberText = Color(0xFFB45309);
  static const Color _amberBg = Color(0xFFFFFBEB);
  static const Color _redText = Color(0xFFDC2626);
  static const Color _redBg = Color(0xFFFEF2F2);

  static const int _maxAlphaPerSemester = 4;
  static const double _ewsThresholdPercent = 75.0;
  static const double _warningThresholdPercent = 80.0;

  static const List<String> _statusFilterChips = <String>[
    'Semua',
    'Hadir',
    'Izin',
    'Sakit',
    'Alpa',
  ];

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  late final TabController _tabController;

  StreamSubscription<List<SchoolClass>>? _classesSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _studentsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _attendanceSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _leaveSub;

  List<String> _availableClasses = List<String>.from(
    ClassService.standardClassNames,
  );
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _studentDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _attendanceDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _leaveDocs =
      const <QueryDocumentSnapshot<Map<String, dynamic>>>[];

  bool _isLoadingData = true;

  // Filter Tab 1: Harian
  late DateTime _selectedDate;
  String _selectedDailyClass = kAllClassesOptionValue;
  late String _selectedStatusFilter;
  late final TextEditingController _dailySearchController;
  late final FocusNode _dailySearchFocusNode;
  String _dailySearchQuery = '';

  // Filter Tab 2: Pantau EWS
  String _selectedEwsClass = kAllClassesOptionValue;
  late final TextEditingController _ewsSearchController;
  late final FocusNode _ewsSearchFocusNode;
  String _ewsSearchQuery = '';

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    _selectedDate = DateTime(now.year, now.month, now.day);
    _selectedStatusFilter = _normalizeInitialFilter(widget.initialStatusFilter);
    _dailySearchController = TextEditingController();
    _dailySearchFocusNode = FocusNode();
    _ewsSearchController = TextEditingController();
    _ewsSearchFocusNode = FocusNode();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _bindStreams();
  }

  @override
  void dispose() {
    _dailySearchController.dispose();
    _dailySearchFocusNode.dispose();
    _ewsSearchController.dispose();
    _ewsSearchFocusNode.dispose();
    _tabController.dispose();
    _classesSub?.cancel();
    _studentsSub?.cancel();
    _attendanceSub?.cancel();
    _leaveSub?.cancel();
    super.dispose();
  }

  String _normalizeInitialFilter(String? raw) {
    final String clean = (raw ?? '').trim().toLowerCase();
    if (clean == 'hadir') return 'Hadir';
    if (clean == 'izin / sakit' || clean == 'izin/sakit') {
      return 'Izin / Sakit';
    }
    if (clean == 'izin') return 'Izin';
    if (clean == 'sakit') return 'Sakit';
    if (clean == 'alpa' || clean == 'alpha') return 'Alpa';
    return 'Semua';
  }

  void _bindStreams() {
    _classesSub = ClassService.streamClasses().listen(
      (List<SchoolClass> classes) {
        if (!mounted) return;
        final List<String> names = classes
            .map((c) => c.nama.trim())
            .where((n) => n.isNotEmpty)
            .toList();
        if (names.isNotEmpty) {
          setState(() => _availableClasses = names);
        }
      },
      onError: (_) {},
    );

    _studentsSub = _db
        .collection('users')
        .where('role', isEqualTo: 'siswa')
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _studentDocs = snap.docs;
          _isLoadingData = false;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _isLoadingData = false);
      },
    );

    _attendanceSub = _db
        .collection('attendance_records')
        .limit(500)
        .snapshots()
        .listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _attendanceDocs = snap.docs;
          _isLoadingData = false;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _isLoadingData = false);
      },
    );

    _leaveSub = _db.collection('izin').limit(300).snapshots().listen(
      (QuerySnapshot<Map<String, dynamic>> snap) {
        if (!mounted) return;
        setState(() {
          _leaveDocs = snap.docs;
          _isLoadingData = false;
        });
      },
      onError: (_) {
        if (mounted) setState(() => _isLoadingData = false);
      },
    );
  }

  Future<void> _handleRefresh() async {
    const Duration timeout = Duration(seconds: 5);
    List<SchoolClass>? freshClasses;
    QuerySnapshot<Map<String, dynamic>>? freshStudents;
    QuerySnapshot<Map<String, dynamic>>? freshAttendance;
    QuerySnapshot<Map<String, dynamic>>? freshLeaves;

    Future<void> safeRun(Future<void> Function() task) async {
      try {
        await task();
      } catch (_) {}
    }

    await Future.wait<void>(<Future<void>>[
      safeRun(() async {
        freshClasses = await ClassService.fetchClassesOnce();
      }),
      safeRun(() async {
        freshStudents = await _db
            .collection('users')
            .where('role', isEqualTo: 'siswa')
            .get()
            .timeout(timeout);
      }),
      safeRun(() async {
        freshAttendance = await _db
            .collection('attendance_records')
            .limit(500)
            .get()
            .timeout(timeout);
      }),
      safeRun(() async {
        freshLeaves = await _db.collection('izin').limit(300).get().timeout(timeout);
      }),
    ]);

    if (!mounted) return;
    setState(() {
      if (freshClasses != null && freshClasses!.isNotEmpty) {
        _availableClasses = freshClasses!
            .map((c) => c.nama.trim())
            .where((n) => n.isNotEmpty)
            .toList();
      }
      if (freshStudents != null) _studentDocs = freshStudents!.docs;
      if (freshAttendance != null) _attendanceDocs = freshAttendance!.docs;
      if (freshLeaves != null) _leaveDocs = freshLeaves!.docs;
      _isLoadingData = false;
    });
  }

  // ==================== FORMATTERS & DATA NORMALIZERS ====================

  String _formatDateKey(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatFullDateIndonesia(DateTime dt) {
    const List<String> days = <String>[
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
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
    final String dayName = days[(dt.weekday - 1).clamp(0, 6)];
    final String monthName = months[(dt.month - 1).clamp(0, 11)];
    return '$dayName, ${dt.day} $monthName ${dt.year}';
  }

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  DateTime? _parseDateKey(String key) {
    final RegExpMatch? m =
        RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(key.trim());
    if (m == null) return null;
    final int? y = int.tryParse(m.group(1) ?? '');
    final int? mo = int.tryParse(m.group(2) ?? '');
    final int? d = int.tryParse(m.group(3) ?? '');
    if (y == null || mo == null || d == null) return null;
    return DateTime(y, mo, d);
  }

  DateTime _extractTimestamp(Map<String, dynamic> raw) {
    final dynamic ts = raw['waktuPresensi'] ??
        raw['waktu_absen'] ??
        raw['waktu_koreksi'] ??
        raw['createdAt'] ??
        raw['created_at'];
    if (ts is Timestamp) return ts.toDate();
    if (ts is DateTime) return ts;
    final DateTime? fromKey = _parseDateKey((raw['tanggalKey'] ?? '').toString());
    return fromKey ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  String _extractTanggalKey(Map<String, dynamic> raw, DateTime dt) {
    final String key = (raw['tanggalKey'] ?? '').toString().trim();
    if (key.isNotEmpty) return key;
    if (dt.millisecondsSinceEpoch > 0) return _formatDateKey(dt);
    return '';
  }

  String _extractTimeWita(Map<String, dynamic> raw, bool isDailyLeave) {
    if (isDailyLeave) return 'Seharian';
    final dynamic ts = raw['waktuPresensi'] ??
        raw['waktu_absen'] ??
        raw['waktu_koreksi'] ??
        raw['createdAt'] ??
        raw['created_at'];
    if (ts is Timestamp) {
      final DateTime dt = ts.toDate();
      final String h = dt.hour.toString().padLeft(2, '0');
      final String m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m WITA';
    }
    if (ts is DateTime) {
      final String h = ts.hour.toString().padLeft(2, '0');
      final String m = ts.minute.toString().padLeft(2, '0');
      return '$h:$m WITA';
    }
    return '-';
  }

  String _extractVerificationStatus(
    Map<String, dynamic> raw,
    String normalizedStatus,
  ) {
    if (raw['needs_teacher_review'] == true) {
      final String faceLabel =
          (raw['face_match_label'] ?? '').toString().trim();
      return faceLabel.isNotEmpty ? faceLabel : 'Perlu Review Wajah';
    }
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

  String _extractStudentKey(Map<String, dynamic> raw, String docId) {
    final String uid =
        (raw['siswa_id'] ?? raw['userId'] ?? raw['uid'] ?? '').toString().trim();
    if (uid.isNotEmpty) return uid.toLowerCase();
    final String nisn =
        (raw['nisn'] ?? raw['nisn_nip'] ?? raw['nis_nip'] ?? '').toString().trim();
    if (nisn.isNotEmpty && nisn != '-') return nisn.toLowerCase();
    final String nama =
        (raw['nama_lengkap'] ?? raw['nama'] ?? raw['userName'] ?? '')
            .toString()
            .trim();
    if (nama.isNotEmpty) return nama.toLowerCase();
    return docId.toLowerCase();
  }

  String _normalizeClassDisplay(String raw) {
    final String clean = raw.trim();
    if (clean.isEmpty || clean == '-') return '-';
    return ClassService.normalizeToStandardClassName(clean) ?? clean;
  }

  String _normalizeSubjectDisplay(Map<String, dynamic> raw, bool isDailyLeave) {
    final String mapel = (raw['mataPelajaran'] ??
            raw['mata_pelajaran'] ??
            raw['mapel'] ??
            '')
        .toString()
        .trim();
    final String lower = mapel.toLowerCase();
    if (isDailyLeave ||
        lower == 'semua mata pelajaran (seharian)' ||
        lower == 'seharian (semua mapel)' ||
        lower == 'izin harian' ||
        lower == 'sakit harian') {
      return 'Seharian (Semua Mapel)';
    }
    return mapel.isNotEmpty && mapel != '-' ? mapel : 'Mata Pelajaran';
  }

  Map<String, ({String nama, String nisn, String kelas})> _buildStudentLookup() {
    final Map<String, ({String nama, String nisn, String kelas})> lookup =
        <String, ({String nama, String nisn, String kelas})>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _studentDocs) {
      final Map<String, dynamic> u = doc.data();
      final String nama =
          (u['nama_lengkap'] ?? u['nama'] ?? '').toString().trim();
      final String nisn =
          (u['nisn'] ?? u['nisn_nip'] ?? u['nis_nip'] ?? '').toString().trim();
      final String kelas =
          _normalizeClassDisplay((u['kelas'] ?? '').toString());
      final ({String nama, String nisn, String kelas}) info = (
        nama: nama,
        nisn: nisn,
        kelas: kelas,
      );
      lookup[doc.id.toLowerCase()] = info;
      if (nisn.isNotEmpty && nisn != '-') {
        lookup[nisn.toLowerCase()] = info;
      }
    }
    return lookup;
  }

  /// Menggabungkan catatan `attendance_records` + `izin` untuk tanggal & kelas terpilih
  /// tanpa duplikasi per siswa/sesi.
  List<_DailyAttendanceRecord> _buildDailyRecords() {
    final String targetDateKey = _formatDateKey(_selectedDate);
    final bool filterAllClasses = _selectedDailyClass == kAllClassesOptionValue;
    final String normTargetClass = filterAllClasses
        ? ''
        : ClassService.normalizeClassName(_selectedDailyClass);
    final Map<String, ({String nama, String nisn, String kelas})> studentLookup =
        _buildStudentLookup();

    // Index dokumen `izin` berdasarkan docId agar detail verifikasi/lampiran terbaru selalu ikut tergabung
    final Map<String, Map<String, dynamic>> leaveByDocId =
        <String, Map<String, dynamic>>{};
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in _leaveDocs) {
      leaveByDocId[doc.id] = doc.data();
    }

    final List<_DailyAttendanceRecord> results = <_DailyAttendanceRecord>[];
    final Set<String> seenKeys = <String>{};
    final Set<String> seenLeaveIds = <String>{};

    void tryAddRecord({
      required String docId,
      required Map<String, dynamic> raw,
      required bool fromLeaveCollection,
    }) {
      // Abaikan dokumen presensi guru bila ada
      final String role = (raw['role'] ?? '').toString().trim().toLowerCase();
      if (role == 'guru' || role == 'admin') return;

      final DateTime dt = _extractTimestamp(raw);
      final String docDateKey = _extractTanggalKey(raw, dt);
      if (docDateKey != targetDateKey) return;

      final String linkedLeaveId =
          docId.startsWith('izin_') ? docId.substring(5) : docId;
      final Map<String, dynamic>? linkedLeave =
          !fromLeaveCollection ? leaveByDocId[linkedLeaveId] : null;
      final Map<String, dynamic> merged = linkedLeave != null
          ? <String, dynamic>{...raw, ...linkedLeave}
          : raw;

      final String studentKey = _extractStudentKey(merged, docId);
      final ({String nama, String nisn, String kelas})? profile =
          studentLookup[studentKey];

      final String rawKelas =
          (merged['kelas'] ?? merged['kelasNormalized'] ?? '').toString().trim();
      final String kelas = rawKelas.isNotEmpty && rawKelas != '-'
          ? _normalizeClassDisplay(rawKelas)
          : (profile?.kelas ?? '-');

      if (!filterAllClasses) {
        if (ClassService.normalizeClassName(kelas) != normTargetClass) return;
      }

      final String status = StudentAttendanceHistoryHelper.normalizeStatus(
        (merged['status'] ?? merged['jenis'] ?? 'Hadir').toString(),
      );
      final bool isDailyLeave = merged['pengajuan_harian'] == true ||
          (fromLeaveCollection &&
              (merged['mataPelajaran'] ?? merged['mapel'] ?? '')
                  .toString()
                  .toLowerCase()
                  .contains('seharian'));
      final String mapel = _normalizeSubjectDisplay(merged, isDailyLeave);
      final String sessionId =
          (merged['sessionId'] ?? merged['session_id'] ?? '').toString().trim();

      // Deduplikasi aman per siswa/sesi/pengajuan harian
      if (fromLeaveCollection && seenLeaveIds.contains(docId)) return;
      if (!fromLeaveCollection && docId.startsWith('izin_')) {
        seenLeaveIds.add(linkedLeaveId);
      }

      final String dedupeKey = isDailyLeave
          ? '$studentKey|$docDateKey|daily'
          : (sessionId.isNotEmpty
              ? '$studentKey|$sessionId|${mapel.toLowerCase()}'
              : '$studentKey|$docDateKey|${mapel.toLowerCase()}|${status.toLowerCase()}');
      if (!seenKeys.add(dedupeKey)) return;

      final String rawNama = (merged['nama_lengkap'] ??
              merged['nama'] ??
              merged['userName'] ??
              '')
          .toString()
          .trim();
      final String nama = rawNama.isNotEmpty
          ? rawNama
          : (profile != null && profile.nama.isNotEmpty
              ? profile.nama
              : 'Siswa');

      final String rawNisn = (merged['nisn'] ??
              merged['nisn_nip'] ??
              merged['nis_nip'] ??
              '')
          .toString()
          .trim();
      final String nisn = rawNisn.isNotEmpty && rawNisn != '-'
          ? rawNisn
          : (profile != null && profile.nisn.isNotEmpty ? profile.nisn : '-');

      final String alasan = (merged['alasan'] ??
              merged['keterangan'] ??
              merged['catatan_guru'] ??
              '')
          .toString()
          .trim();
      final String jarakGps = (merged['jarak_meter'] ?? '').toString().trim();
      final String akurasiGps =
          (merged['akurasi_gps'] ?? '').toString().trim();
      final String attachmentName =
          (merged['lampiran_nama'] ?? '').toString().trim();

      results.add(
        _DailyAttendanceRecord(
          docId: docId,
          studentName: nama,
          nisn: nisn,
          kelas: kelas,
          mapel: mapel,
          status: status,
          verificationStatus: _extractVerificationStatus(merged, status),
          dateDisplay: _formatFullDateIndonesia(_selectedDate),
          timeDisplay: _extractTimeWita(merged, isDailyLeave),
          isDailyLeave: isDailyLeave,
          note: alasan,
          gpsDistance: jarakGps == '-' ? '' : jarakGps,
          gpsAccuracy: akurasiGps == '-' ? '' : akurasiGps,
          photoUrl: _extractPhotoOrAttachmentUrl(merged),
          imageBase64: _extractImageBase64(merged),
          attachmentName: attachmentName,
          sortTime: dt,
        ),
      );
    }

    // 1. Proses `attendance_records`
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _attendanceDocs) {
      tryAddRecord(
        docId: doc.id,
        raw: doc.data(),
        fromLeaveCollection: false,
      );
    }

    // 2. Lengkapi dari `izin` bila belum ada di `attendance_records`
    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in _leaveDocs) {
      tryAddRecord(
        docId: doc.id,
        raw: doc.data(),
        fromLeaveCollection: true,
      );
    }

    results.sort((a, b) => b.sortTime.compareTo(a.sortTime));
    return results;
  }

  /// Menghitung ringkasan EWS per siswa aktif memakai logika `StudentAttendanceHistoryHelper`
  /// (batas minimal 75% / maks 4 alpa dari 16 pertemuan), terurut dari persentase terendah.
  List<_StudentEwsRow> _buildEwsRows() {
    final bool filterAllClasses = _selectedEwsClass == kAllClassesOptionValue;
    final String normTargetClass = filterAllClasses
        ? ''
        : ClassService.normalizeClassName(_selectedEwsClass);

    final List<_StudentEwsRow> rows = <_StudentEwsRow>[];

    for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
        in _studentDocs) {
      final Map<String, dynamic> u = doc.data();
      final String accStatus = (u['status_akun'] ??
              u['status'] ??
              u['account_status'] ??
              'Aktif')
          .toString()
          .trim()
          .toLowerCase();
      if (accStatus == 'lulus' || accStatus == 'nonaktif') continue;

      final String kelas =
          _normalizeClassDisplay((u['kelas'] ?? '').toString());
      if (!filterAllClasses) {
        if (ClassService.normalizeClassName(kelas) != normTargetClass) continue;
      }

      final String nama =
          (u['nama_lengkap'] ?? u['nama'] ?? 'Siswa').toString().trim();
      final String nisn =
          (u['nisn'] ?? u['nisn_nip'] ?? u['nis_nip'] ?? '-').toString().trim();

      final StudentAttendanceSummaryData summary =
          StudentAttendanceHistoryHelper.buildSummary(
        attendanceDocs: _attendanceDocs,
        leaveDocs: _leaveDocs,
        studentUid: doc.id,
        studentNisn: nisn,
      );

      final int sisaAlpa =
          (_maxAlphaPerSemester - summary.alpa).clamp(0, _maxAlphaPerSemester);

      rows.add(
        _StudentEwsRow(
          uid: doc.id,
          nama: nama.isNotEmpty ? nama : 'Siswa',
          nisn: nisn.isNotEmpty ? nisn : '-',
          kelas: kelas,
          summary: summary,
          sisaJatahAlpa: sisaAlpa,
        ),
      );
    }

    rows.sort((a, b) {
      final bool aHasData = a.summary.total > 0;
      final bool bHasData = b.summary.total > 0;
      if (aHasData != bHasData) return aHasData ? -1 : 1;
      if (aHasData && bHasData) {
        final int pctCmp =
            a.summary.attendancePercent.compareTo(b.summary.attendancePercent);
        if (pctCmp != 0) return pctCmp;
        final int alpaCmp = b.summary.alpa.compareTo(a.summary.alpa);
        if (alpaCmp != 0) return alpaCmp;
      }
      return a.nama.toLowerCase().compareTo(b.nama.toLowerCase());
    });

    return rows;
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 1, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      builder: (BuildContext context, Widget? child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _navyPrimary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _navyPrimary,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  void _shiftSelectedDate(int deltaDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: deltaDays));
    });
  }

  ({Color bg, Color text}) _statusPalette(String status) {
    switch (status) {
      case 'Hadir':
        return (bg: _greenBg, text: _greenText);
      case 'Izin':
        return (bg: _blueBg, text: _blueText);
      case 'Sakit':
        return (bg: _amberBg, text: _amberText);
      case 'Alpa':
        return (bg: _redBg, text: _redText);
      default:
        return (bg: const Color(0xFFF1F5F9), text: AppTypography.inkMuted);
    }
  }

  Color _verificationTextColor(String verificationStatus) {
    switch (verificationStatus) {
      case 'Disetujui':
        return _greenText;
      case 'Ditolak':
        return _redText;
      default:
        return _amberText;
    }
  }

  bool _matchesActiveStatusFilter(_DailyAttendanceRecord record) {
    if (_selectedStatusFilter == 'Semua') return true;
    if (_selectedStatusFilter == 'Izin / Sakit') {
      return record.status == 'Izin' || record.status == 'Sakit';
    }
    return record.status == _selectedStatusFilter;
  }

  bool _isChipActive(String chipLabel) {
    if (_selectedStatusFilter == 'Izin / Sakit') {
      return chipLabel == 'Izin' || chipLabel == 'Sakit';
    }
    return _selectedStatusFilter == chipLabel;
  }

  Future<void> _exportReport() async {
    final ReportExportFormat? format =
        await ReportExportService.showExportFormatSheet(
      context,
      title: 'Ekspor Laporan Kehadiran',
    );
    if (format == null || !mounted) return;

    final int currentTab = _tabController.index;
    final String timestamp =
        DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;
    final String activeClassFilter =
        currentTab == 0 ? _selectedDailyClass : _selectedEwsClass;
    final String scopeLabel = activeClassFilter == kAllClassesOptionValue
        ? 'Seluruh Kelas (SMA Negeri 2 Tondano)'
        : activeClassFilter;
    final String dateLabel =
        StudentAttendanceHistoryHelper.formatDateIndonesia(_selectedDate);

    final List<_DailyAttendanceRecord> dailyRecords = _buildDailyRecords();
    final List<_StudentEwsRow> ewsRecords = _buildEwsRows();

    final List<AttendanceDetailReportRow> detailRows = dailyRecords
        .map(
          (_DailyAttendanceRecord r) => AttendanceDetailReportRow(
            studentName: r.studentName,
            nisn: r.nisn,
            kelas: r.kelas,
            mapel: r.mapel,
            status: r.status,
            timeDisplay: r.timeDisplay,
            dateDisplay: dateLabel,
            verificationStatus: r.verificationStatus,
            note: r.note,
          ),
        )
        .toList();

    final List<StudentRecapReportRow> recapRows = ewsRecords.map((
      _StudentEwsRow r,
    ) {
      String ewsStatus = 'Aman';
      if (r.isCritical) {
        ewsStatus = 'Kritis';
      } else if (r.isWarning) {
        ewsStatus = 'Waspada';
      }
      return StudentRecapReportRow(
        studentName: r.nama,
        nisn: r.nisn,
        kelas: r.kelas,
        total: r.summary.total,
        hadir: r.summary.hadir,
        terlambat: r.summary.terlambat,
        izin: r.summary.izin,
        sakit: r.summary.sakit,
        alpa: r.summary.alpa,
        attendancePercent: r.summary.attendancePercent,
        ewsStatus: ewsStatus,
      );
    }).toList();

    try {
      if (format == ReportExportFormat.pdf) {
        final String fileName = currentTab == 0
            ? 'Laporan_Presensi_Harian_$timestamp.pdf'
            : 'Laporan_Rekap_EWS_$timestamp.pdf';
        final Uint8List pdfBytes =
            await ReportExportService.generateOfficialAttendancePdfBytes(
          reportTitle: currentTab == 0
              ? 'Laporan Presensi Harian Siswa'
              : 'Laporan Rekapitulasi & Early Warning Kehadiran',
          scopeLabel: scopeLabel,
          periodLabel: currentTab == 0 ? dateLabel : 'Akumulasi Semester Berjalan',
          signerRoleLabel: 'Administrator / Wakil Kepala Sekolah',
          recapRows: currentTab == 1 ? recapRows : const <StudentRecapReportRow>[],
          detailRows:
              currentTab == 0 ? detailRows : const <AttendanceDetailReportRow>[],
        );
        if (!mounted) return;
        await ReportExportService.shareBinaryReport(
          context: context,
          fileName: fileName,
          bytes: pdfBytes,
          mimeType: 'application/pdf',
          subject: 'Laporan Resmi SMA Negeri 2 Tondano',
          text: 'Laporan PDF Resmi Kehadiran ($fileName)',
        );
        return;
      }

      if (format == ReportExportFormat.excel) {
        final String fileName = currentTab == 0
            ? 'Rekap_Presensi_Harian_$timestamp.xlsx'
            : 'Rekap_Kehadiran_EWS_$timestamp.xlsx';
        final Uint8List xlsxBytes =
            ReportExportService.generateAttendanceExcelBytes(
          reportTitle: 'Rekapitulasi Kehadiran Siswa',
          scopeLabel: scopeLabel,
          periodLabel: dateLabel,
          recapRows: recapRows,
          detailRows: detailRows,
        );
        if (!mounted) return;
        await ReportExportService.shareBinaryReport(
          context: context,
          fileName: fileName,
          bytes: xlsxBytes,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          subject: 'Rekap Excel Kehadiran SMA Negeri 2 Tondano',
          text: 'Export Excel Multi-Sheet Kehadiran ($fileName)',
        );
        return;
      }

      // Format CSV Standar
      String fileName = '';
      String csvData = '';
      if (currentTab == 0) {
        fileName = 'Rekap_Harian_$timestamp.csv';
        final List<List<dynamic>> rows = <List<dynamic>>[
          <dynamic>[
            'Nama',
            'NISN',
            'Kelas',
            'Mata Pelajaran',
            'Status',
            'Verifikasi',
            'Waktu',
            'Keterangan',
            'Jarak GPS',
          ],
        ];
        for (final _DailyAttendanceRecord r in dailyRecords) {
          rows.add(<dynamic>[
            r.studentName,
            r.nisn,
            r.kelas,
            r.mapel,
            r.status,
            r.verificationStatus,
            r.timeDisplay,
            r.note,
            r.gpsDistance,
          ]);
        }
        csvData = Csv(addBom: true).encode(rows);
      } else {
        fileName = 'Rekap_EWS_$timestamp.csv';
        final List<List<dynamic>> rows = <List<dynamic>>[
          <dynamic>[
            'Nama',
            'NISN',
            'Kelas',
            'Total',
            'Hadir',
            'Terlambat',
            'Izin',
            'Sakit',
            'Alpa',
            'Persentase',
            'Status EWS',
          ],
        ];
        for (final StudentRecapReportRow r in recapRows) {
          rows.add(<dynamic>[
            r.studentName,
            r.nisn,
            r.kelas,
            r.total,
            r.hadir,
            r.terlambat,
            r.izin,
            r.sakit,
            r.alpa,
            '${r.attendancePercent.toStringAsFixed(1)}%',
            r.ewsStatus,
          ]);
        }
        csvData = Csv(addBom: true).encode(rows);
      }

      final XFile xFile = await buildCsvExportXFile(
        fileName: fileName,
        csvContent: csvData,
      );
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[xFile],
          text: 'Export Rekap Kehadiran: $fileName',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengekspor data: $e')),
      );
    }
  }

  // ==================== BUILD ====================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgSoft,
      appBar: VeloraAdaptivePageHeader(
        title: 'Pantau Presensi',
        subtitle: 'Kehadiran harian siswa & pantauan cepat per kelas',
        desktopActions: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _navyPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _exportReport,
            icon: const Icon(Icons.download_rounded, size: 17),
            label: const Text('Ekspor Laporan'),
          ),
        ],
        mobileActions: [
          IconButton(
            tooltip: 'Ekspor PDF / Excel / CSV',
            icon: const Icon(Icons.download_rounded, color: Colors.white),
            onPressed: _exportReport,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // TabBar bersih di bawah AppBar
          Container(
            color: Colors.white,
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: TabBar(
                controller: _tabController,
                labelColor: _navyPrimary,
                unselectedLabelColor: AppTypography.inkMuted,
                indicatorColor: _navyPrimary,
                indicatorWeight: 2.5,
                dividerColor: _dividerColor,
                labelStyle: AppTypography.subtitle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _navyPrimary,
                ),
                unselectedLabelStyle: AppTypography.supporting(
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                  color: AppTypography.inkMuted,
                ),
                tabs: const <Tab>[
                  Tab(text: 'Harian'),
                  Tab(text: 'Pantau EWS'),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _buildDailyTab(),
                _buildEwsTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==================== TAB 1: HARIAN ====================

  Widget _buildDailyTab() {
    final List<_DailyAttendanceRecord> allForDateAndClass =
        _buildDailyRecords();
    final int countSemua = allForDateAndClass.length;
    int countHadir = 0;
    int countIzin = 0;
    int countSakit = 0;
    int countAlpa = 0;
    for (final _DailyAttendanceRecord r in allForDateAndClass) {
      switch (r.status) {
        case 'Hadir':
          countHadir++;
          break;
        case 'Izin':
          countIzin++;
          break;
        case 'Sakit':
          countSakit++;
          break;
        case 'Alpa':
          countAlpa++;
          break;
      }
    }

    final Map<String, int> chipCounts = <String, int>{
      'Semua': countSemua,
      'Hadir': countHadir,
      'Izin': countIzin,
      'Sakit': countSakit,
      'Alpa': countAlpa,
    };

    final String dailyQ = _dailySearchQuery.trim().toLowerCase();
    final List<_DailyAttendanceRecord> filtered = allForDateAndClass.where((r) {
      if (!_matchesActiveStatusFilter(r)) return false;
      if (dailyQ.isEmpty) return true;
      return r.studentName.toLowerCase().contains(dailyQ) ||
          r.nisn.toLowerCase().contains(dailyQ) ||
          r.mapel.toLowerCase().contains(dailyQ) ||
          r.kelas.toLowerCase().contains(dailyQ);
    }).toList();
    final bool isToday = _isSameCalendarDay(_selectedDate, DateTime.now());
    final bool hasDailyFilters = dailyQ.isNotEmpty ||
        _selectedStatusFilter != 'Semua' ||
        _selectedDailyClass != kAllClassesOptionValue;

    return Column(
      children: [
        // Sticky Filter Bar
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: _dividerColor, width: 1),
            ),
          ),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Baris 0: Pencarian Nama Siswa / Mapel (Real-Time AND)
                  TextField(
                    controller: _dailySearchController,
                    focusNode: _dailySearchFocusNode,
                    textInputAction: TextInputAction.search,
                    onChanged: (String val) =>
                        setState(() => _dailySearchQuery = val),
                    onSubmitted: (_) => _dailySearchFocusNode.unfocus(),
                    style: AppTypography.body(
                      fontSize: 13,
                      color: _navyPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Cari nama siswa, NISN, atau mata pelajaran...',
                      hintStyle: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkHint,
                      ),
                      prefixIcon: IconButton(
                        tooltip: 'Fokus pencarian',
                        onPressed: () => _dailySearchFocusNode.requestFocus(),
                        icon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      suffixIcon: _dailySearchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Hapus pencarian',
                              onPressed: () {
                                _dailySearchController.clear();
                                setState(() => _dailySearchQuery = '');
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppTypography.inkMuted,
                              ),
                            )
                          : null,
                      filled: true,
                      fillColor: _bgSoft,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _accentBlue,
                          width: 1.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Baris 1: Pemilih Tanggal + Pemilih Kelas
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final Widget datePickerRow = Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: _bgSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Hari sebelumnya',
                              onPressed: () => _shiftSelectedDate(-1),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 42,
                              ),
                              icon: const Icon(
                                Icons.chevron_left_rounded,
                                size: 20,
                                color: _navyPrimary,
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: _pickDate,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                    horizontal: 4,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.calendar_today_outlined,
                                        size: 14,
                                        color: _accentBlue,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _formatFullDateIndonesia(
                                            _selectedDate,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.tabularNumStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: _navyPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (!isToday)
                              TextButton(
                                onPressed: () {
                                  final DateTime now = DateTime.now();
                                  setState(() {
                                    _selectedDate = DateTime(
                                      now.year,
                                      now.month,
                                      now.day,
                                    );
                                  });
                                },
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  minimumSize: const Size(0, 32),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: Text(
                                  'Hari ini',
                                  style: AppTypography.headingStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: _accentBlue,
                                  ),
                                ),
                              ),
                            IconButton(
                              tooltip: 'Hari berikutnya',
                              onPressed: () => _shiftSelectedDate(1),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 42,
                              ),
                              icon: const Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: _navyPrimary,
                              ),
                            ),
                          ],
                        ),
                      );

                      final Widget classField = GroupedClassSelectorField(
                        classes: _availableClasses,
                        selectedClass: _selectedDailyClass,
                        allowAllOption: true,
                        labelText: 'Kelas',
                        hintText: kAllClassesOptionValue,
                        fillColor: _bgSoft,
                        borderRadius: 12,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        onChanged: (String value) {
                          setState(() => _selectedDailyClass = value);
                        },
                      );

                      if (box.maxWidth >= 600) {
                        return Row(
                          children: [
                            Expanded(flex: 5, child: datePickerRow),
                            const SizedBox(width: 10),
                            Expanded(flex: 4, child: classField),
                          ],
                        );
                      }

                      return Column(
                        children: [
                          datePickerRow,
                          const SizedBox(height: 10),
                          classField,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),

                  // Baris 2: Chip Filter Status Horizontal
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _statusFilterChips.map((String label) {
                        final bool isActive = _isChipActive(label);
                        final int count = chipCounts[label] ?? 0;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Material(
                            color: isActive ? _navyPrimary : _bgSoft,
                            borderRadius: BorderRadius.circular(999),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                setState(() => _selectedStatusFilter = label);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isActive
                                        ? _navyPrimary
                                        : _borderSoft,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      label,
                                      style: AppTypography.bodyStyle(
                                        fontSize: 12,
                                        fontWeight: isActive
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: isActive
                                            ? Colors.white
                                            : AppTypography.inkBody,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '$count',
                                      style: AppTypography.tabularNumStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: isActive
                                            ? Colors.white
                                                .withValues(alpha: 0.88)
                                            : AppTypography.inkMuted,
                                        height: 1.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Daftar Baris Bersih (Clean Flat List)
        Expanded(
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: RefreshIndicator(
              color: _navyPrimary,
              backgroundColor: Colors.white,
              onRefresh: _handleRefresh,
              child: _isLoadingData
                  ? const Center(
                      child: CircularProgressIndicator(color: _navyPrimary),
                    )
                  : filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                          children: <Widget>[
                            _buildCalmEmptyState(
                              hasDailyFilters
                                  ? 'Tidak ada catatan kehadiran yang cocok dengan filter saat ini.'
                                  : 'Belum ada catatan presensi pada tanggal ini',
                              onReset: hasDailyFilters
                                  ? () {
                                      _dailySearchController.clear();
                                      _dailySearchFocusNode.unfocus();
                                      setState(() {
                                        _dailySearchQuery = '';
                                        _selectedStatusFilter = 'Semua';
                                        _selectedDailyClass =
                                            kAllClassesOptionValue;
                                      });
                                    }
                                  : null,
                            ),
                          ],
                        )
                      : ResponsiveLayout.isDesktop(context)
                          ? ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                ResponsiveLayout.horizontalPadding(context),
                                16,
                                ResponsiveLayout.horizontalPadding(context),
                                32,
                              ),
                              children: <Widget>[
                                DesktopDataTableCard(
                                  columns: const <DesktopTableColumn>[
                                    DesktopTableColumn(
                                      label: 'Nama Siswa',
                                      flex: 24,
                                    ),
                                    DesktopTableColumn(label: 'Kelas', flex: 14),
                                    DesktopTableColumn(
                                      label: 'Mata Pelajaran',
                                      flex: 24,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Waktu (WITA)',
                                      flex: 16,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Status',
                                      flex: 14,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Aksi',
                                      fixedWidth: 84,
                                      alignment: Alignment.centerRight,
                                    ),
                                  ],
                                  rows: filtered.map((r) {
                                    return DesktopTableRowData(
                                      onTap: () => _showRecordDetailSheet(r),
                                      cells: <Widget>[
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              r.studentName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.dataValue(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: AppTypography.inkHeading,
                                              ),
                                            ),
                                            if (r.nisn.isNotEmpty &&
                                                r.nisn != '-')
                                              Text(
                                                'NISN ${r.nisn}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.supporting(
                                                  fontSize: 11.5,
                                                  color: AppTypography.inkMuted,
                                                ),
                                              ),
                                          ],
                                        ),
                                        Text(
                                          r.kelas,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.supporting(
                                            fontSize: 12.5,
                                            color: AppTypography.inkSecondary,
                                          ),
                                        ),
                                        Text(
                                          r.mapel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.subtitle(
                                            fontSize: 12.5,
                                            color: AppTypography.inkBody,
                                          ),
                                        ),
                                        Text(
                                          r.timeDisplay,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.supporting(
                                            fontSize: 12,
                                            color: AppTypography.inkMuted,
                                          ),
                                        ),
                                        DesktopStatusDot.attendance(r.status),
                                        DesktopGhostAction(
                                          label: 'Detail',
                                          onPressed: () =>
                                              _showRecordDetailSheet(r),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ],
                            )
                          : ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                28,
                              ),
                              children: <Widget>[
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: _borderSoft),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: <Widget>[
                                      for (int i = 0;
                                          i < filtered.length;
                                          i++) ...[
                                        _buildDailyRecordRow(filtered[i]),
                                        if (i < filtered.length - 1)
                                          const Divider(
                                            height: 1,
                                            thickness: 0.8,
                                            color: _dividerColor,
                                            indent: 16,
                                            endIndent: 16,
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDailyRecordRow(_DailyAttendanceRecord record) {
    final ({Color bg, Color text}) palette = _statusPalette(record.status);
    final String metaLine = record.isDailyLeave
        ? '${record.kelas} • ${record.mapel}'
        : '${record.kelas} • ${record.mapel} • ${record.timeDisplay}';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showRecordDetailSheet(record),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        record.studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.headingStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: _navyPrimary,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        metaLine,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.tabularNumStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: AppTypography.inkMuted,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.bg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        record.status,
                        style: AppTypography.headingStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: palette.text,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    if (record.verificationStatus.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        record.verificationStatus,
                        style: AppTypography.bodyStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: _verificationTextColor(
                            record.verificationStatus,
                          ),
                          height: 1.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==================== DETAIL BOTTOM SHEET (READ-ONLY) ====================

  void _showRecordDetailSheet(_DailyAttendanceRecord record) {
    final ({Color bg, Color text}) palette = _statusPalette(record.status);
    final bool isLeave = record.status == 'Izin' || record.status == 'Sakit';
    final Uint8List? decodedBytes = _tryDecodeBase64(record.imageBase64);
    final bool hasImagePreview =
        record.photoUrl.isNotEmpty || decodedBytes != null;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.82;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isLeave ? 'Detail Pengajuan' : 'Detail Presensi',
                          style: AppTypography.headingStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: _navyPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFF4F7FB),
                          foregroundColor: _navyPrimary,
                          minimumSize: const Size(36, 36),
                          padding: const EdgeInsets.all(6),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.8, color: _dividerColor),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Identitas & status semantik
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    record.studentName,
                                    style: AppTypography.headingStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: _navyPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${record.kelas} • NISN ${record.nisn}',
                                    style: AppTypography.tabularNumStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: AppTypography.inkMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: palette.bg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                record.status,
                                style: AppTypography.headingStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: palette.text,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Rincian kunci-nilai bersih
                        Container(
                          decoration: BoxDecoration(
                            color: _bgSoft,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderSoft),
                          ),
                          child: Column(
                            children: <Widget>[
                              _buildDetailKeyValue(
                                'Mata Pelajaran',
                                record.mapel,
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailKeyValue(
                                'Tanggal',
                                record.dateDisplay,
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailKeyValue(
                                'Waktu Tercatat',
                                record.isDailyLeave
                                    ? 'Satu Hari Penuh'
                                    : record.timeDisplay,
                              ),
                              if (record.status == 'Hadir' &&
                                  record.gpsDistance.isNotEmpty) ...[
                                const Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: _dividerColor,
                                ),
                                _buildDetailKeyValue(
                                  'Jarak GPS',
                                  record.gpsAccuracy.isNotEmpty
                                      ? '${record.gpsDistance} (akurasi ${record.gpsAccuracy})'
                                      : record.gpsDistance,
                                ),
                              ],
                              if (isLeave &&
                                  record.verificationStatus.isNotEmpty) ...[
                                const Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: _dividerColor,
                                ),
                                _buildDetailKeyValue(
                                  'Verifikasi Guru',
                                  record.verificationStatus,
                                  valueColor: _verificationTextColor(
                                    record.verificationStatus,
                                  ),
                                ),
                              ],
                              if (record.note.isNotEmpty) ...[
                                const Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: _dividerColor,
                                ),
                                _buildDetailKeyValue(
                                  isLeave ? 'Alasan' : 'Catatan',
                                  record.note,
                                ),
                              ],
                            ],
                          ),
                        ),

                        // Pratinjau Foto Verifikasi / Lampiran Bukti Surat
                        if (hasImagePreview ||
                            record.attachmentName.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            isLeave ? 'LAMPIRAN BUKTI' : 'FOTO VERIFIKASI',
                            style: AppTypography.headingStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTypography.inkMuted,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (hasImagePreview)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                width: double.infinity,
                                constraints: const BoxConstraints(
                                  maxHeight: 260,
                                ),
                                color: const Color(0xFF0F172A),
                                child: decodedBytes != null
                                    ? Image.memory(
                                        decodedBytes,
                                        fit: BoxFit.cover,
                                      )
                                    : Image.network(
                                        record.photoUrl,
                                        fit: BoxFit.cover,
                                        loadingBuilder: (
                                          BuildContext ctx,
                                          Widget child,
                                          ImageChunkEvent? progress,
                                        ) {
                                          if (progress == null) return child;
                                          return const SizedBox(
                                            height: 180,
                                            child: Center(
                                              child: CircularProgressIndicator(
                                                color: Colors.white,
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          );
                                        },
                                        errorBuilder: (_, __, ___) => Container(
                                          height: 120,
                                          alignment: Alignment.center,
                                          padding: const EdgeInsets.all(16),
                                          child: Text(
                                            'Pratinjau gambar tidak dapat dimuat',
                                            style: AppTypography.bodyStyle(
                                              fontSize: 12.5,
                                              color: Colors.white70,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          if (record.attachmentName.isNotEmpty) ...[
                            if (hasImagePreview) const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: _bgSoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: _borderSoft),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.attach_file_rounded,
                                    size: 18,
                                    color: _accentBlue,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      record.attachmentName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: _navyPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetailKeyValue(
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: AppTypography.bodyStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppTypography.inkMuted,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.tabularNumStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? AppTypography.inkBody,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Uint8List? _tryDecodeBase64(String raw) {
    final String clean = raw.trim();
    if (clean.isEmpty) return null;
    try {
      final String payload =
          clean.contains(',') ? clean.split(',').last.trim() : clean;
      return base64Decode(payload);
    } catch (_) {
      return null;
    }
  }

  // ==================== TAB 2: PANTAU EWS ====================

  Widget _buildEwsTab() {
    final List<_StudentEwsRow> allRows = _buildEwsRows();
    final String ewsQ = _ewsSearchQuery.trim().toLowerCase();
    final List<_StudentEwsRow> rows = ewsQ.isEmpty
        ? allRows
        : allRows.where((r) {
            return r.nama.toLowerCase().contains(ewsQ) ||
                r.nisn.toLowerCase().contains(ewsQ) ||
                r.kelas.toLowerCase().contains(ewsQ);
          }).toList();
    int countCritical = 0;
    int countWarning = 0;
    for (final _StudentEwsRow r in rows) {
      if (r.isCritical) {
        countCritical++;
      } else if (r.isWarning) {
        countWarning++;
      }
    }

    return Column(
      children: [
        // Sticky Pencarian + Filter Kelas + Ringkasan EWS
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: _dividerColor, width: 1),
            ),
          ),
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _ewsSearchController,
                    focusNode: _ewsSearchFocusNode,
                    textInputAction: TextInputAction.search,
                    onChanged: (String val) =>
                        setState(() => _ewsSearchQuery = val),
                    onSubmitted: (_) => _ewsSearchFocusNode.unfocus(),
                    style: AppTypography.body(
                      fontSize: 13,
                      color: _navyPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Cari nama siswa, NISN, atau kelas...',
                      hintStyle: AppTypography.supporting(
                        fontSize: 12,
                        color: AppTypography.inkHint,
                      ),
                      prefixIcon: IconButton(
                        tooltip: 'Fokus pencarian',
                        onPressed: () => _ewsSearchFocusNode.requestFocus(),
                        icon: const Icon(
                          Icons.search_rounded,
                          size: 19,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                      suffixIcon: _ewsSearchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Hapus pencarian',
                              onPressed: () {
                                _ewsSearchController.clear();
                                setState(() => _ewsSearchQuery = '');
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: AppTypography.inkMuted,
                              ),
                            )
                          : null,
                      filled: true,
                      fillColor: _bgSoft,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(
                          color: _accentBlue,
                          width: 1.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GroupedClassSelectorField(
                    classes: _availableClasses,
                    selectedClass: _selectedEwsClass,
                    allowAllOption: true,
                    labelText: 'Kelas',
                    hintText: kAllClassesOptionValue,
                    fillColor: _bgSoft,
                    borderRadius: 12,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    onChanged: (String value) {
                      setState(() => _selectedEwsClass = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildEwsSummaryPill(
                        label: 'Rawan (<75%)',
                        count: countCritical,
                        bg: countCritical > 0 ? _redBg : const Color(0xFFF1F5F9),
                        text: countCritical > 0
                            ? _redText
                            : AppTypography.inkMuted,
                      ),
                      _buildEwsSummaryPill(
                        label: 'Waspada (75–80%)',
                        count: countWarning,
                        bg: countWarning > 0
                            ? _amberBg
                            : const Color(0xFFF1F5F9),
                        text: countWarning > 0
                            ? _amberText
                            : AppTypography.inkMuted,
                      ),
                      Text(
                        '${rows.length} siswa aktif',
                        style: AppTypography.tabularNumStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppTypography.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),

        // Daftar Siswa EWS (diurutkan dari persentase terendah ke tertinggi)
        Expanded(
          child: ResponsivePageContainer(
            type: ResponsivePageWidth.wide,
            child: RefreshIndicator(
              color: _navyPrimary,
              backgroundColor: Colors.white,
              onRefresh: _handleRefresh,
              child: _isLoadingData
                  ? const Center(
                      child: CircularProgressIndicator(color: _navyPrimary),
                    )
                  : rows.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                          children: <Widget>[
                            _buildCalmEmptyState(
                              (ewsQ.isNotEmpty ||
                                      _selectedEwsClass !=
                                          kAllClassesOptionValue)
                                  ? 'Tidak ada siswa yang cocok dengan filter saat ini.'
                                  : 'Belum ada data siswa aktif pada pilihan kelas ini',
                              onReset: (ewsQ.isNotEmpty ||
                                      _selectedEwsClass !=
                                          kAllClassesOptionValue)
                                  ? () {
                                      _ewsSearchController.clear();
                                      _ewsSearchFocusNode.unfocus();
                                      setState(() {
                                        _ewsSearchQuery = '';
                                        _selectedEwsClass =
                                            kAllClassesOptionValue;
                                      });
                                    }
                                  : null,
                            ),
                          ],
                        )
                      : ResponsiveLayout.isDesktop(context)
                          ? ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(
                                ResponsiveLayout.horizontalPadding(context),
                                16,
                                ResponsiveLayout.horizontalPadding(context),
                                32,
                              ),
                              children: <Widget>[
                                DesktopDataTableCard(
                                  columns: const <DesktopTableColumn>[
                                    DesktopTableColumn(
                                      label: 'Siswa',
                                      flex: 26,
                                    ),
                                    DesktopTableColumn(label: 'Kelas', flex: 14),
                                    DesktopTableColumn(
                                      label: 'Kehadiran',
                                      flex: 14,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Rincian (H/I/S/A)',
                                      flex: 22,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Status EWS',
                                      flex: 16,
                                    ),
                                    DesktopTableColumn(
                                      label: 'Aksi',
                                      fixedWidth: 84,
                                      alignment: Alignment.centerRight,
                                    ),
                                  ],
                                  rows: rows.map((row) {
                                    final bool hasData = row.summary.total > 0;
                                    final String pctLabel = hasData
                                        ? '${row.summary.attendancePercent.toStringAsFixed(1).replaceAll('.', ',')}%'
                                        : '—';
                                    final DesktopStatusDot ewsDot = !hasData
                                        ? DesktopStatusDot.inactive(
                                            label: 'Belum Ada Sesi',
                                          )
                                        : row.isCritical
                                            ? const DesktopStatusDot(
                                                label: 'Rawan (<75%)',
                                                color: Color(0xFFEF4444),
                                                textColor: Color(0xFF991B1B),
                                              )
                                            : row.isWarning
                                                ? const DesktopStatusDot(
                                                    label: 'Waspada',
                                                    color: Color(0xFFF59E0B),
                                                    textColor:
                                                        Color(0xFF92400E),
                                                  )
                                                : DesktopStatusDot.active(
                                                    label: 'Aman',
                                                  );

                                    return DesktopTableRowData(
                                      onTap: () => _showEwsDetailSheet(row),
                                      cells: <Widget>[
                                        Text(
                                          row.nama,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.dataValue(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTypography.inkHeading,
                                          ),
                                        ),
                                        Text(
                                          row.kelas,
                                          style: AppTypography.supporting(
                                            fontSize: 12.5,
                                            color: AppTypography.inkSecondary,
                                          ),
                                        ),
                                        Text(
                                          pctLabel,
                                          style: AppTypography.dataValue(
                                            fontSize: 13,
                                            color: row.isCritical
                                                ? _redText
                                                : (row.isWarning
                                                    ? _amberText
                                                    : AppTypography.inkHeading),
                                          ),
                                        ),
                                        Text(
                                          '${row.summary.hadir}H • ${row.summary.izin}I • ${row.summary.sakit}S • ${row.summary.alpa}A',
                                          style: AppTypography.supporting(
                                            fontSize: 12.5,
                                            color: AppTypography.inkSecondary,
                                          ),
                                        ),
                                        ewsDot,
                                        DesktopGhostAction(
                                          label: 'Detail',
                                          onPressed: () =>
                                              _showEwsDetailSheet(row),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ],
                            )
                          : ListView(
                              keyboardDismissBehavior:
                                  ScrollViewKeyboardDismissBehavior.onDrag,
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                28,
                              ),
                              children: <Widget>[
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: _borderSoft),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: Column(
                                    children: <Widget>[
                                      for (int i = 0; i < rows.length; i++) ...[
                                        _buildEwsStudentRow(rows[i]),
                                        if (i < rows.length - 1)
                                          const Divider(
                                            height: 1,
                                            thickness: 0.8,
                                            color: _dividerColor,
                                            indent: 16,
                                            endIndent: 16,
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEwsSummaryPill({
    required String label,
    required int count,
    required Color bg,
    required Color text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count $label',
        style: AppTypography.tabularNumStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: text,
        ),
      ),
    );
  }

  Widget _buildEwsStudentRow(_StudentEwsRow row) {
    final bool hasData = row.summary.total > 0;
    final Color? accentBarColor = row.isCritical
        ? _redText
        : (row.isWarning ? const Color(0xFFF59E0B) : null);
    final Color pctBg = !hasData
        ? const Color(0xFFF1F5F9)
        : (row.isCritical
            ? _redBg
            : (row.isWarning ? _amberBg : _greenBg));
    final Color pctText = !hasData
        ? AppTypography.inkMuted
        : (row.isCritical
            ? _redText
            : (row.isWarning ? _amberText : _greenText));
    final String pctLabel = hasData
        ? '${row.summary.attendancePercent.toStringAsFixed(1).replaceAll('.', ',')}%'
        : '—';

    final Color sisaAlpaColor = row.sisaJatahAlpa == 0
        ? _redText
        : (row.sisaJatahAlpa == 1 ? _amberText : AppTypography.inkMuted);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showEwsDetailSheet(row),
        child: Stack(
          children: [
            if (accentBarColor != null)
              Positioned(
                left: 0,
                top: 10,
                bottom: 10,
                child: Container(
                  width: 3.5,
                  decoration: BoxDecoration(
                    color: accentBarColor,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.nama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.headingStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: _navyPrimary,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              row.kelas,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodyStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppTypography.inkMuted,
                                height: 1.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: pctBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          pctLabel,
                          style: AppTypography.tabularNumStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: pctText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'H ${row.summary.hadir} • I ${row.summary.izin} • S ${row.summary.sakit} • A ${row.summary.alpa}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.tabularNumStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: AppTypography.inkSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Sisa alpa: ${row.sisaJatahAlpa}',
                        style: AppTypography.tabularNumStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: sisaAlpaColor,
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
    );
  }

  void _showEwsDetailSheet(_StudentEwsRow row) {
    final bool hasData = row.summary.total > 0;
    final String pctLabel = hasData
        ? '${row.summary.attendancePercent.toStringAsFixed(1).replaceAll('.', ',')}%'
        : '—';
    final String statusLabel = !hasData
        ? 'Belum ada catatan'
        : (row.isCritical
            ? 'Rawan (< 75%)'
            : (row.isWarning ? 'Waspada (75–80%)' : 'Aman'));
    final Color statusColor = !hasData
        ? AppTypography.inkMuted
        : (row.isCritical
            ? _redText
            : (row.isWarning ? _amberText : _greenText));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.78;
        final List<StudentAttendanceEntry> recentEntries =
            row.summary.entries.take(5).toList();

        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFCBD5E1),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ringkasan EWS Siswa',
                          style: AppTypography.headingStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: _navyPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFF4F7FB),
                          foregroundColor: _navyPrimary,
                          minimumSize: const Size(36, 36),
                          padding: const EdgeInsets.all(6),
                        ),
                        icon: const Icon(Icons.close_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.8, color: _dividerColor),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.nama,
                          style: AppTypography.headingStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: _navyPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${row.kelas} • NISN ${row.nisn}',
                          style: AppTypography.tabularNumStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppTypography.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          decoration: BoxDecoration(
                            color: _bgSoft,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _borderSoft),
                          ),
                          child: Column(
                            children: <Widget>[
                              _buildDetailKeyValue(
                                'Kehadiran',
                                '$pctLabel ($statusLabel)',
                                valueColor: statusColor,
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailKeyValue(
                                'Total Tercatat',
                                '${row.summary.total} pertemuan',
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailKeyValue(
                                'Rincian',
                                'Hadir ${row.summary.hadir} • Izin ${row.summary.izin} • Sakit ${row.summary.sakit} • Alpa ${row.summary.alpa}',
                              ),
                              const Divider(
                                height: 1,
                                thickness: 0.8,
                                color: _dividerColor,
                              ),
                              _buildDetailKeyValue(
                                'Sisa Jatah Alpa',
                                '${row.sisaJatahAlpa} dari $_maxAlphaPerSemester pertemuan',
                                valueColor: row.sisaJatahAlpa == 0
                                    ? _redText
                                    : (row.sisaJatahAlpa == 1
                                        ? _amberText
                                        : _navyPrimary),
                              ),
                            ],
                          ),
                        ),
                        if (recentEntries.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'CATATAN TERBARU',
                            style: AppTypography.headingStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTypography.inkMuted,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _borderSoft),
                            ),
                            child: Column(
                              children: <Widget>[
                                for (int i = 0;
                                    i < recentEntries.length;
                                    i++) ...[
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                recentEntries[i].mapel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: AppTypography.bodyStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: _navyPrimary,
                                                  height: 1.25,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${recentEntries[i].dateDisplay} • ${recentEntries[i].timeDisplay}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    AppTypography.tabularNumStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w400,
                                                  color: AppTypography.inkMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Builder(
                                          builder: (_) {
                                            final ({Color bg, Color text}) pal =
                                                _statusPalette(
                                              recentEntries[i].status,
                                            );
                                            return Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: pal.bg,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                recentEntries[i].status,
                                                style:
                                                    AppTypography.headingStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: pal.text,
                                                  letterSpacing: 0,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (i < recentEntries.length - 1)
                                    const Divider(
                                      height: 1,
                                      thickness: 0.8,
                                      color: _dividerColor,
                                      indent: 14,
                                      endIndent: 14,
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCalmEmptyState(String message, {VoidCallback? onReset}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderSoft),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTypography.bodyStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTypography.inkMuted,
              height: 1.4,
            ),
          ),
          if (onReset != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _navyPrimary,
                side: const BorderSide(color: Color(0xFFCBD5E1)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onReset,
              icon: const Icon(Icons.restart_alt_rounded, size: 16),
              label: Text(
                'Reset Filter',
                style: AppTypography.button(
                  fontSize: 12.5,
                  color: _navyPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyAttendanceRecord {
  final String docId;
  final String studentName;
  final String nisn;
  final String kelas;
  final String mapel;
  final String status;
  final String verificationStatus;
  final String dateDisplay;
  final String timeDisplay;
  final bool isDailyLeave;
  final String note;
  final String gpsDistance;
  final String gpsAccuracy;
  final String photoUrl;
  final String imageBase64;
  final String attachmentName;
  final DateTime sortTime;

  const _DailyAttendanceRecord({
    required this.docId,
    required this.studentName,
    required this.nisn,
    required this.kelas,
    required this.mapel,
    required this.status,
    required this.verificationStatus,
    required this.dateDisplay,
    required this.timeDisplay,
    required this.isDailyLeave,
    required this.note,
    required this.gpsDistance,
    required this.gpsAccuracy,
    required this.photoUrl,
    required this.imageBase64,
    required this.attachmentName,
    required this.sortTime,
  });
}

class _StudentEwsRow {
  final String uid;
  final String nama;
  final String nisn;
  final String kelas;
  final StudentAttendanceSummaryData summary;
  final int sisaJatahAlpa;

  const _StudentEwsRow({
    required this.uid,
    required this.nama,
    required this.nisn,
    required this.kelas,
    required this.summary,
    required this.sisaJatahAlpa,
  });

  bool get isCritical =>
      (summary.total > 0 &&
          summary.attendancePercent <
              _AdminAttendanceMonitorScreenState._ewsThresholdPercent) ||
      summary.alpa >= _AdminAttendanceMonitorScreenState._maxAlphaPerSemester;

  bool get isWarning =>
      !isCritical &&
      summary.total > 0 &&
      (summary.attendancePercent <=
              _AdminAttendanceMonitorScreenState._warningThresholdPercent ||
          summary.alpa ==
              _AdminAttendanceMonitorScreenState._maxAlphaPerSemester - 1);
}

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/responsive_layout.dart';
import '../../data/repositories/security_settings_service.dart';
import '../../services/academic_calendar_service.dart';
import '../../services/teacher_daily_attendance_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Halaman Presensi Harian Guru (Check-In / Check-Out Sekolah + Pengajuan Dinas Luar / Izin).
class TeacherDailyCheckInScreen extends StatefulWidget {
  final String teacherUid;
  final String teacherName;
  final String nip;

  const TeacherDailyCheckInScreen({
    super.key,
    required this.teacherUid,
    required this.teacherName,
    required this.nip,
  });

  @override
  State<TeacherDailyCheckInScreen> createState() =>
      _TeacherDailyCheckInScreenState();
}

class _TeacherDailyCheckInScreenState extends State<TeacherDailyCheckInScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  final TextEditingController _dutyNoteCtrl = TextEditingController();
  String _dutyType = TeacherDutyStatus.officialDuty;
  double? _distanceMeters;
  double _schoolRadiusMeters = 100.0;
  bool _isInsideSchoolRadius = false;
  String _gpsInfo = 'Memeriksa lokasi sekolah...';
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _checkGps();
  }

  @override
  void dispose() {
    _dutyNoteCtrl.dispose();
    super.dispose();
  }

  String get _uid => widget.teacherUid.trim().isNotEmpty
      ? widget.teacherUid.trim()
      : (FirebaseAuth.instance.currentUser?.uid ?? '');

  Future<void> _checkGps() async {
    try {
      final SecuritySettings sec = await SecuritySettingsService.fetchSettings();
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() => _gpsInfo = 'Izin lokasi belum aktif.');
        return;
      }
      final Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (pos.isMocked) {
        if (!mounted) return;
        setState(() {
          _distanceMeters = null;
          _isInsideSchoolRadius = false;
          _gpsInfo =
              'Lokasi palsu (Fake GPS) terdeteksi. Nonaktifkan aplikasi lokasi palsu untuk Check-In hadir.';
        });
        return;
      }
      final double dist = Geolocator.distanceBetween(
        pos.latitude,
        pos.longitude,
        sec.schoolLat,
        sec.schoolLng,
      );
      final bool inside = dist <= sec.schoolRadiusMeters;
      if (!mounted) return;
      setState(() {
        _distanceMeters = dist;
        _schoolRadiusMeters = sec.schoolRadiusMeters;
        _isInsideSchoolRadius = inside;
        _gpsInfo = inside
            ? 'Dalam area sekolah (${dist.toStringAsFixed(0)} m dari SMA Negeri 2 Tondano).'
            : 'Di luar area sekolah (${dist.toStringAsFixed(0)} m; batas ${sec.schoolRadiusMeters.toStringAsFixed(0)} m). Gunakan laporan Dinas Luar jika bertugas di luar.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _distanceMeters = null;
        _isInsideSchoolRadius = false;
        _gpsInfo =
            'Koordinat GPS belum terbaca. Aktifkan izin lokasi untuk Check-In hadir di sekolah.';
      });
    }
  }

  Future<void> _handleCheckInOut({required bool isOut}) async {
    if (_uid.isEmpty) return;
    if (!isOut) {
      await _checkGps();
      if (!_isInsideSchoolRadius || _distanceMeters == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _distanceMeters == null
                  ? 'Lokasi GPS belum terverifikasi. Aktifkan izin lokasi untuk Check-In hadir, atau gunakan form Dinas Luar.'
                  : 'Anda berada ${_distanceMeters!.toStringAsFixed(0)} m dari sekolah (batas ${_schoolRadiusMeters.toStringAsFixed(0)} m). Gunakan form Dinas Luar jika bertugas di luar sekolah.',
            ),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
        return;
      }
    }
    setState(() => _isBusy = true);
    try {
      final TeacherDailyAttendanceRecord rec = isOut
          ? await TeacherDailyAttendanceService.submitCheckOut(
              teacherUid: _uid,
              teacherName: widget.teacherName,
              nip: widget.nip,
            )
          : await TeacherDailyAttendanceService.submitCheckIn(
              teacherUid: _uid,
              teacherName: widget.teacherName,
              nip: widget.nip,
              distanceMeters: _distanceMeters,
            );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isOut
                ? 'Check-Out Guru tercatat pukul ${rec.checkOutWita} WITA.'
                : 'Check-In Guru tercatat pukul ${rec.checkInWita} WITA (${rec.status}).',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat presensi guru: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _submitDutyLeave() async {
    if (_dutyNoteCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Isi keterangan Dinas Luar / Izin minimal 4 karakter.'),
          backgroundColor: Color(0xFFB45309),
        ),
      );
      return;
    }
    setState(() => _isBusy = true);
    try {
      await TeacherDailyAttendanceService.submitDutyLeave(
        teacherUid: _uid,
        teacherName: widget.teacherName,
        nip: widget.nip,
        status: _dutyType,
        note: _dutyNoteCtrl.text.trim(),
      );
      if (!mounted) return;
      _dutyNoteCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status $_dutyType hari ini berhasil dicatat untuk Admin & Kurikulum.'),
          backgroundColor: const Color(0xFF059669),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mencatat laporan $_dutyType: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final String todayKey = AcademicCalendarService.todayWitaDateKey();

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Presensi Harian & Dinas Luar Guru',
        subtitle: 'Check-In/Check-Out kedatangan pendidik SMA Negeri 2 Tondano',
      ),
      body: StreamBuilder<TeacherDailyAttendanceRecord?>(
        stream: TeacherDailyAttendanceService.streamTodayForTeacher(_uid),
        builder: (
          BuildContext context,
          AsyncSnapshot<TeacherDailyAttendanceRecord?> snap,
        ) {
          final TeacherDailyAttendanceRecord? rec = snap.data;
          final bool checkedIn = rec?.hasCheckedIn == true && rec?.checkInWita != '-';
          final String lowerStatus = (rec?.status ?? '').trim().toLowerCase();
          final bool hasDutyLeave = rec != null &&
              (lowerStatus == TeacherDutyStatus.officialDuty.toLowerCase() ||
                  lowerStatus == TeacherDutyStatus.leave.toLowerCase() ||
                  lowerStatus == 'izin' ||
                  lowerStatus == 'sakit');
          final bool checkedOut = rec?.hasCheckedOut == true;

          final Widget checkInCard = Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Velora3DIconBadge(
                      icon: Icons.how_to_reg_rounded,
                      tone: Velora3DIconTone.primary,
                      size: Velora3DIconSize.large,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.teacherName,
                            style: AppTypography.cardTitle(
                              fontSize: 15.5,
                              color: AppTypography.inkHeading,
                            ),
                          ),
                          Text(
                            'NIP ${widget.nip} • $todayKey',
                            style: AppTypography.supporting(
                              fontSize: 12,
                              color: AppTypography.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _gpsInfo,
                          style: AppTypography.supporting(
                            fontSize: 12.5,
                            color: AppTypography.inkBody,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Perbarui Lokasi GPS',
                        onPressed: _isBusy ? null : _checkGps,
                        icon: const Icon(
                          Icons.my_location_rounded,
                          size: 19,
                          color: _navy,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (rec != null) ...[
                  DesktopStatusDot.attendance(rec.status),
                  const SizedBox(height: 6),
                  Text(
                    'Masuk: ${rec.checkInWita} WITA • Pulang: ${checkedOut ? '${rec.checkOutWita} WITA' : 'Belum tercatat'}',
                    style: AppTypography.dataValue(fontSize: 13.5, color: _navy),
                  ),
                  const SizedBox(height: 14),
                ],
                VeloraFormFieldRow(
                  left: FilledButton.icon(
                    onPressed: (checkedIn || hasDutyLeave || _isBusy)
                        ? null
                        : () => _handleCheckInOut(isOut: false),
                    style: FilledButton.styleFrom(
                      backgroundColor: _navy,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: Text(
                      checkedIn ? 'Sudah Check-In' : 'Check-In Kehadiran',
                    ),
                  ),
                  right: FilledButton.icon(
                    onPressed: (!checkedIn || checkedOut || _isBusy)
                        ? null
                        : () => _handleCheckInOut(isOut: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF059669),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: Text(
                      checkedOut ? 'Sudah Check-Out' : 'Check-Out Pulang',
                    ),
                  ),
                ),
              ],
            ),
          );

          final Widget dutyCard = Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Catat Dinas Luar / Izin Hari Ini',
                  style: AppTypography.cardTitle(
                    fontSize: 15.5,
                    color: AppTypography.inkHeading,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Membantu Admin Kurikulum segera menugaskan Guru Pengganti pada kelas Anda.',
                  style: AppTypography.supporting(
                    fontSize: 12,
                    color: AppTypography.inkMuted,
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _dutyType,
                  decoration: const InputDecoration(labelText: 'Jenis Status'),
                  items: const <String>[
                    TeacherDutyStatus.officialDuty,
                    TeacherDutyStatus.leave,
                  ]
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _dutyType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dutyNoteCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan / Nomor Surat Tugas',
                    hintText: 'Tuliskan keperluan dinas luar atau keterangan izin',
                  ),
                ),
                VeloraFormActionFooter(
                  helperNote: checkedIn
                      ? 'Anda sudah Check-In hadir hari ini sehingga tidak perlu melapor Dinas Luar/Izin.'
                      : null,
                  primaryAction: FilledButton.icon(
                    onPressed: (_isBusy || checkedIn) ? null : _submitDutyLeave,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF1D4ED8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    icon: const Icon(Icons.assignment_turned_in_rounded, size: 17),
                    label: const Text('Laporkan Status Hari Ini'),
                  ),
                ),
              ],
            ),
          );

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: ResponsiveLayout.horizontalPadding(context),
              vertical: 20,
            ),
            child: ResponsivePageContainer(
              type: ResponsivePageWidth.wide,
              child: isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: checkInCard),
                        const SizedBox(width: 22),
                        Expanded(child: dutyCard),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        checkInCard,
                        const SizedBox(height: 16),
                        dutyCard,
                      ],
                    ),
            ),
          );
        },
      ),
    );
  }
}

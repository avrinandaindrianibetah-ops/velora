import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/academic_year_helper.dart';
import '../../core/utils/responsive_layout.dart';
import '../../core/utils/user_field_helper.dart';
import '../../data/repositories/class_service.dart';
import '../../services/class_promotion_service.dart';
import '../../widgets/common/velora_3d_icon.dart';
import '../../widgets/common/velora_desktop_components.dart';
import '../../widgets/common/velora_responsive_containers.dart';

/// Wizard Kenaikan Kelas & Tutup Tahun Ajaran Massal (Admin SMA Negeri 2 Tondano).
class AdminClassPromotionScreen extends StatefulWidget {
  const AdminClassPromotionScreen({super.key});

  @override
  State<AdminClassPromotionScreen> createState() =>
      _AdminClassPromotionScreenState();
}

class _AdminClassPromotionScreenState extends State<AdminClassPromotionScreen> {
  static const Color _navy = Color(0xFF0B1F4B);
  static const Color _bg = Color(0xFFF8FAFC);

  String _sourceClass = ClassService.standardClassNames.first;
  String _targetAcademicYear = ClassPromotionService.suggestNextAcademicYear(
    AcademicYearHelper.getCurrentAcademicYear(),
  );
  String _targetSemester = 'Ganjil';
  String _actorName = 'Administrator';
  bool _isLoadingStudents = false;
  bool _isExecuting = false;
  List<StudentPromotionPlan> _plans = <StudentPromotionPlan>[];

  @override
  void initState() {
    super.initState();
    UserFieldHelper.fetchCurrentActorName().then((String name) {
      if (mounted) setState(() => _actorName = name);
    });
    _loadStudentsForClass(_sourceClass);
  }

  Future<void> _loadStudentsForClass(String className) async {
    setState(() {
      _isLoadingStudents = true;
      _sourceClass = className;
    });
    try {
      final QuerySnapshot<Map<String, dynamic>> snap = await FirebaseFirestore
          .instance
          .collection('users')
          .where('role', isEqualTo: 'siswa')
          .get();
      final String normTarget = ClassService.normalizeClassName(className);
      final List<({String uid, String nama, String nisn, String currentClass})>
          matched = <({
            String uid,
            String nama,
            String nisn,
            String currentClass
          })>[];

      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in snap.docs) {
        final Map<String, dynamic> d = doc.data();
        if (!UserFieldHelper.isActiveAccount(d)) continue;
        final String kelas = (d['kelas'] ?? '').toString().trim();
        if (ClassService.normalizeClassName(kelas) != normTarget) continue;
        matched.add((
          uid: doc.id,
          nama: UserFieldHelper.extractDisplayName(d, fallback: 'Siswa'),
          nisn: UserFieldHelper.extractIdentifier(d),
          currentClass: ClassService.normalizeToStandardClassName(kelas) ?? kelas,
        ));
      }
      matched.sort((a, b) => a.nama.toLowerCase().compareTo(b.nama.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _plans = ClassPromotionService.buildDefaultPlans(students: matched);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat daftar siswa kelas $className: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoadingStudents = false);
    }
  }

  void _updatePlan(int index, PromotionAction newAction, {String? targetClass}) {
    setState(() {
      final StudentPromotionPlan current = _plans[index];
      String resolvedTarget = targetClass ?? current.targetClass;
      if (newAction == PromotionAction.retain) {
        resolvedTarget = current.currentClass;
      } else if (newAction == PromotionAction.graduate) {
        resolvedTarget = 'Alumni';
      } else if (targetClass == null &&
          !ClassService.standardClassNames.contains(resolvedTarget)) {
        resolvedTarget =
            ClassPromotionService.suggestNextClass(current.currentClass) ??
                ClassService.standardClassNames.last;
      }
      _plans[index] = current.copyWith(
        action: newAction,
        targetClass: resolvedTarget,
      );
    });
  }

  Future<void> _executePromotion() async {
    if (_plans.isEmpty) return;

    final int promoteCount =
        _plans.where((p) => p.action == PromotionAction.promote).length;
    final int retainCount =
        _plans.where((p) => p.action == PromotionAction.retain).length;
    final int graduateCount =
        _plans.where((p) => p.action == PromotionAction.graduate).length;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Konfirmasi Eksekusi Kenaikan Kelas'),
        content: Text(
          'Proses transisi ${_plans.length} siswa dari $_sourceClass menuju TA $_targetAcademicYear ($_targetSemester):\n\n'
          '• Naik Kelas: $promoteCount siswa\n'
          '• Tinggal Kelas: $retainCount siswa\n'
          '• Lulus (Alumni & lepas ikatan perangkat otomatis): $graduateCount siswa\n\n'
          'Tindakan ini akan langsung memperbarui data siswa dan tercatat di Log Audit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _navy),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Jalankan Transisi'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isExecuting = true);
    try {
      final PromotionExecutionSummary summary =
          await ClassPromotionService.executeBatchPromotion(
        sourceClass: _sourceClass,
        plans: _plans,
        targetAcademicYear: _targetAcademicYear,
        targetSemester: _targetSemester,
        actorName: _actorName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Berhasil memproses ${summary.totalProcessed} siswa '
            '(${summary.promotedCount} naik, ${summary.retainedCount} tinggal, ${summary.graduatedCount} lulus).',
          ),
          backgroundColor: const Color(0xFF059669),
        ),
      );
      await _loadStudentsForClass(_sourceClass);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal mengeksekusi kenaikan kelas: $e'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isExecuting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = ResponsiveLayout.isDesktop(context);
    final int promoteCount =
        _plans.where((p) => p.action == PromotionAction.promote).length;
    final int retainCount =
        _plans.where((p) => p.action == PromotionAction.retain).length;
    final int graduateCount =
        _plans.where((p) => p.action == PromotionAction.graduate).length;

    return Scaffold(
      backgroundColor: _bg,
      appBar: const VeloraAdaptivePageHeader(
        title: 'Kenaikan Kelas & Tutup Tahun Ajaran',
        subtitle: 'Wizard transisi rombel massal untuk 7 kelas resmi SMA Negeri 2 Tondano',
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: ResponsiveLayout.horizontalPadding(context),
          vertical: 20,
        ),
        child: ResponsivePageContainer(
          type: ResponsivePageWidth.wide,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Panel Konfigurasi Sumber & Target Tahun Ajaran
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Velora3DIconBadge(
                          icon: Icons.upgrade_rounded,
                          tone: Velora3DIconTone.primary,
                          size: Velora3DIconSize.medium,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Konfigurasi Transisi Rombongan Belajar',
                                style: AppTypography.cardTitle(
                                  fontSize: 15.5,
                                  color: AppTypography.inkHeading,
                                ),
                              ),
                              Text(
                                'Pilih kelas asal untuk mempratinjau status setiap siswa sebelum dieksekusi atomik.',
                                style: AppTypography.supporting(
                                  fontSize: 12.5,
                                  color: AppTypography.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 16,
                      runSpacing: 14,
                      children: [
                        SizedBox(
                          width: isDesktop ? 260 : double.infinity,
                          child: DropdownButtonFormField<String>(
                            initialValue: _sourceClass,
                            decoration: const InputDecoration(
                              labelText: 'Rombel Asal',
                              prefixIcon: Icon(Icons.class_outlined),
                            ),
                            items: ClassService.standardClassNames
                                .map(
                                  (c) => DropdownMenuItem<String>(
                                    value: c,
                                    child: Text(c),
                                  ),
                                )
                                .toList(),
                            onChanged: _isExecuting
                                ? null
                                : (String? v) {
                                    if (v != null) _loadStudentsForClass(v);
                                  },
                          ),
                        ),
                        SizedBox(
                          width: isDesktop ? 220 : double.infinity,
                          child: DropdownButtonFormField<String>(
                            initialValue: _targetAcademicYear,
                            decoration: const InputDecoration(
                              labelText: 'Tahun Ajaran Baru',
                              prefixIcon: Icon(Icons.calendar_today_rounded),
                            ),
                            items: (<String>{
                              ...AcademicYearHelper.getAcademicYearOptions(),
                              _targetAcademicYear,
                            }.toList()
                                  ..sort())
                                .map(
                                  (y) => DropdownMenuItem<String>(
                                    value: y,
                                    child: Text(y),
                                  ),
                                )
                                .toList(),
                            onChanged: _isExecuting
                                ? null
                                : (v) {
                                    if (v != null) {
                                      setState(() => _targetAcademicYear = v);
                                    }
                                  },
                          ),
                        ),
                        SizedBox(
                          width: isDesktop ? 200 : double.infinity,
                          child: DropdownButtonFormField<String>(
                            initialValue: _targetSemester,
                            decoration: const InputDecoration(
                              labelText: 'Semester Tujuan',
                              prefixIcon: Icon(Icons.layers_outlined),
                            ),
                            items: const <String>['Ganjil', 'Genap']
                                .map(
                                  (s) => DropdownMenuItem<String>(
                                    value: s,
                                    child: Text(s),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() => _targetSemester = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // KPI Ringkasan Pratinjau
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: isDesktop ? 240 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Total Siswa di $_sourceClass',
                      value: '${_plans.length}',
                      icon: Icons.groups_rounded,
                      iconTone: Velora3DIconTone.primary,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 240 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Naik Kelas',
                      value: '$promoteCount',
                      icon: Icons.trending_up_rounded,
                      iconTone: Velora3DIconTone.success,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 240 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Tinggal Kelas',
                      value: '$retainCount',
                      icon: Icons.replay_rounded,
                      iconTone: Velora3DIconTone.warning,
                    ),
                  ),
                  SizedBox(
                    width: isDesktop ? 240 : double.infinity,
                    child: DesktopKpiCard(
                      label: 'Lulus (Alumni)',
                      value: '$graduateCount',
                      icon: Icons.school_rounded,
                      iconTone: Velora3DIconTone.info,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_isLoadingStudents)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                DesktopDataTableCard(
                  emptyTitle: 'Tidak ada siswa aktif pada $_sourceClass',
                  emptySubtitle:
                      'Pilih rombongan belajar lain di panel atas untuk memproses kenaikan kelas.',
                  emptyIcon: Icons.groups_outlined,
                  columns: const [
                    DesktopTableColumn(label: 'Siswa & NISN', flex: 3),
                    DesktopTableColumn(label: 'Keputusan Transisi', flex: 2),
                    DesktopTableColumn(label: 'Kelas Tujuan', flex: 2),
                  ],
                  rows: List<DesktopTableRowData>.generate(_plans.length, (i) {
                    final StudentPromotionPlan plan = _plans[i];
                    return DesktopTableRowData(
                      cells: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              plan.nama,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.cardTitle(
                                fontSize: 13.5,
                                color: AppTypography.inkHeading,
                              ),
                            ),
                            Text(
                              'NISN ${plan.nisn} • Saat ini: ${plan.currentClass}',
                              style: AppTypography.supporting(
                                fontSize: 12,
                                color: AppTypography.inkMuted,
                              ),
                            ),
                          ],
                        ),
                        DropdownButton<PromotionAction>(
                          value: plan.action,
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          items: PromotionAction.values
                              .map(
                                (act) => DropdownMenuItem<PromotionAction>(
                                  value: act,
                                  child: Text(
                                    act.label,
                                    style: AppTypography.subtitle(fontSize: 13),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (act) {
                            if (act != null) _updatePlan(i, act);
                          },
                        ),
                        if (plan.action == PromotionAction.promote)
                          DropdownButton<String>(
                            value: ClassService.standardClassNames
                                    .contains(plan.targetClass)
                                ? plan.targetClass
                                : ClassService.standardClassNames.last,
                            isExpanded: true,
                            underline: const SizedBox.shrink(),
                            items: ClassService.standardClassNames
                                .map(
                                  (c) => DropdownMenuItem<String>(
                                    value: c,
                                    child: Text(
                                      c,
                                      style: AppTypography.heroMetric(
                                        fontSize: 13,
                                        color: _navy,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (target) {
                              if (target != null) {
                                _updatePlan(
                                  i,
                                  PromotionAction.promote,
                                  targetClass: target,
                                );
                              }
                            },
                          )
                        else
                          DesktopStatusDot(
                            label: plan.action == PromotionAction.graduate
                                ? 'Alumni ($_targetAcademicYear)'
                                : 'Tetap di ${plan.currentClass}',
                            color: plan.action == PromotionAction.graduate
                                ? const Color(0xFF2563EB)
                                : const Color(0xFFD97706),
                          ),
                      ],
                    );
                  }),
                ),
              if (_plans.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: VeloraFormActionFooter(
                    helperNote:
                        'Siswa yang ditandai Lulus akan dilepas ikatan perangkatnya secara otomatis.',
                    primaryAction: FilledButton.icon(
                      onPressed: _isExecuting ? null : _executePromotion,
                      style: FilledButton.styleFrom(
                        backgroundColor: _navy,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: _isExecuting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded,
                              size: 18),
                      label: Text(
                        'Eksekusi Kenaikan Kelas (${_plans.length} Siswa)',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

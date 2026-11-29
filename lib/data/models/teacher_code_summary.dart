/// Ringkasan dinamis setiap inisial/kode guru (`kode_guru`) dari koleksi `schedules`
/// beserta status kepemilikannya di koleksi `users` (integritas relasi 1-to-1).
class TeacherCodeSummary {
  final String code;
  final List<String> subjects;
  final List<String> classes;
  final int sessionCount;
  final String assignedUid;
  final String assignedTeacherName;

  const TeacherCodeSummary({
    required this.code,
    required this.subjects,
    required this.classes,
    required this.sessionCount,
    this.assignedUid = '',
    this.assignedTeacherName = '',
  });

  bool get isAssigned => assignedUid.isNotEmpty;

  bool isAssignedToOther(String? currentUid) {
    final String cleanCurrent = (currentUid ?? '').trim();
    return assignedUid.isNotEmpty && assignedUid != cleanCurrent;
  }
}

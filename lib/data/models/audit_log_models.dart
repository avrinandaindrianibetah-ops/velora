/// Ringkasan jumlah catatan pada koleksi `audit_logs` untuk pratinjau sebelum pembersihan.
class AuditLogRetentionSummary {
  final int olderThan30DaysCount;
  final int totalCount;

  const AuditLogRetentionSummary({
    required this.olderThan30DaysCount,
    required this.totalCount,
  });
}

/// Hasil operasi pembersihan riwayat catatan audit.
class AuditLogCleanupResult {
  final int deletedCount;
  final String message;

  const AuditLogCleanupResult({
    required this.deletedCount,
    required this.message,
  });
}

/// Exception terstruktur untuk menyampaikan pesan error pembersihan audit yang ramah ke UI.
class AuditLogServiceException implements Exception {
  final String message;

  const AuditLogServiceException(this.message);

  @override
  String toString() => message;
}

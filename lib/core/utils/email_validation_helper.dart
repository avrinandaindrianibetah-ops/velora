import 'dart:math' as math;

/// Hasil deteksi kesalahan penulisan (typo) pada alamat email.
class EmailTypoSuggestion {
  final String originalEmail;
  final String suggestedEmail;
  final String typoDomain;
  final String suggestedDomain;
  final String message;

  const EmailTypoSuggestion({
    required this.originalEmail,
    required this.suggestedEmail,
    required this.typoDomain,
    required this.suggestedDomain,
    required this.message,
  });
}

/// Utilitas validasi format & filter salah ketik (typo) email standar produksi VELORA.
/// Mendeteksi kesalahan penulisan domain umum (mis. `hmail.com` -> `gmail.com`,
/// `gmial.com`, `gmail.con`, `gmail,com`, `yaho.com`, `outlok.com`, `belajr.id`)
/// menggunakan peta typo langsung serta perhitungan jarak edit (Levenshtein).
class EmailValidationHelper {
  EmailValidationHelper._();

  static final RegExp _standardEmailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*\.[a-zA-Z]{2,}$',
  );

  /// Daftar domain terpercaya yang lazim dipakai guru, siswa, orang tua & sekolah.
  static const List<String> trustedDomains = <String>[
    'gmail.com',
    'yahoo.com',
    'yahoo.co.id',
    'ymail.com',
    'rocketmail.com',
    'mail.com',
    'outlook.com',
    'hotmail.com',
    'icloud.com',
    'live.com',
    'proton.me',
    'protonmail.com',
    'belajar.id',
    'sma.belajar.id',
    'guru.sma.belajar.id',
    'admin.sma.belajar.id',
    'sman2tondano.sch.id',
    'velora.sman2tondano.sch.id',
  ];

  /// Peta langsung kesalahan ketik domain yang paling sering terjadi di keyboard HP/laptop.
  static const Map<String, String> _directDomainTypos = <String, String>{
    // Varian typo Gmail
    'hmail.com': 'gmail.com',
    'gmal.com': 'gmail.com',
    'gmial.com': 'gmail.com',
    'gamil.com': 'gmail.com',
    'gnail.com': 'gmail.com',
    'gmaill.com': 'gmail.com',
    'gmai.com': 'gmail.com',
    'gmaiil.com': 'gmail.com',
    'ggmail.com': 'gmail.com',
    'gimail.com': 'gmail.com',
    'gemail.com': 'gmail.com',
    'fmail.com': 'gmail.com',
    'jmail.com': 'gmail.com',
    'bmail.com': 'gmail.com',
    'tmail.com': 'gmail.com',
    'vmail.com': 'gmail.com',
    'qmail.com': 'gmail.com',
    'gmail.con': 'gmail.com',
    'gmail.co': 'gmail.com',
    'gmail.cm': 'gmail.com',
    'gmail.om': 'gmail.com',
    'gmail.cmo': 'gmail.com',
    'gmail.ocm': 'gmail.com',
    'gmail.xom': 'gmail.com',
    'gmail.vom': 'gmail.com',
    'gmail.comm': 'gmail.com',
    'gmail.copm': 'gmail.com',
    'gmail.id': 'gmail.com',
    'gmail.co.id': 'gmail.com',
    'gmailcom': 'gmail.com',
    // Varian typo Yahoo
    'yaho.com': 'yahoo.com',
    'yahooo.com': 'yahoo.com',
    'yhoo.com': 'yahoo.com',
    'yaoo.com': 'yahoo.com',
    'yhaoo.com': 'yahoo.com',
    'yahho.com': 'yahoo.com',
    'yahoo.con': 'yahoo.com',
    'yahoo.cm': 'yahoo.com',
    'yahoo.co': 'yahoo.com',
    'yahoo.cmo': 'yahoo.com',
    'yahoocom': 'yahoo.com',
    'yaho.co.id': 'yahoo.co.id',
    'yahoo.co.di': 'yahoo.co.id',
    'yahoo.coid': 'yahoo.co.id',
    // Varian typo Outlook / Hotmail / iCloud / Belajar.id
    'outlok.com': 'outlook.com',
    'outllok.com': 'outlook.com',
    'otulook.com': 'outlook.com',
    'outlook.con': 'outlook.com',
    'outlook.co': 'outlook.com',
    'hotmal.com': 'hotmail.com',
    'hotmial.com': 'hotmail.com',
    'hotamil.com': 'hotmail.com',
    'hotmaill.com': 'hotmail.com',
    'hotmail.con': 'hotmail.com',
    'hotmail.co': 'hotmail.com',
    'iclod.com': 'icloud.com',
    'icoud.com': 'icloud.com',
    'icloud.con': 'icloud.com',
    'icloud.co': 'icloud.com',
    'belajr.id': 'belajar.id',
    'beljar.id': 'belajar.id',
    'belajar.di': 'belajar.id',
    'belajar.com': 'belajar.id',
    'sman2tondano.sch.di': 'sman2tondano.sch.id',
    'sman2tondano.com': 'sman2tondano.sch.id',
  };

  /// Mengecek apakah penulisan format dasar email valid.
  /// Mengembalikan pesan error dalam Bahasa Indonesia jika tidak valid, atau `null` jika valid.
  static String? validateFormat(
    String rawInput, {
    int minLocalLength = 1,
    bool rejectDomainTypo = false,
  }) {
    final String raw = rawInput.trim();
    if (raw.isEmpty) {
      return 'Alamat email wajib diisi.';
    }
    if (RegExp(r'\s').hasMatch(raw)) {
      return 'Email tidak boleh mengandung spasi.';
    }
    if (raw.contains(',')) {
      final EmailTypoSuggestion? commaFix = detectDomainTypo(raw);
      if (commaFix != null) {
        return 'Penulisan email memakai tanda koma (,). Maksud Anda ${commaFix.suggestedEmail}?';
      }
      return 'Email tidak boleh memakai tanda koma (,). Gunakan titik (.).';
    }
    final List<String> parts = raw.split('@');
    if (parts.length != 2) {
      return 'Format email tidak valid. Pastikan memakai satu tanda @ (contoh: nama@gmail.com).';
    }
    final String localPart = parts[0];
    final String domainPart = parts[1].toLowerCase();

    if (localPart.isEmpty) {
      return "Nama email sebelum tanda '@' belum diisi.";
    }
    if (localPart.length < minLocalLength) {
      return "Nama email sebelum '@' minimal $minLocalLength karakter.";
    }
    if (localPart.startsWith('.') ||
        localPart.endsWith('.') ||
        localPart.contains('..')) {
      return 'Penulisan tanda titik pada nama email tidak valid.';
    }
    if (domainPart.isEmpty || !domainPart.contains('.')) {
      final EmailTypoSuggestion? missingDot = detectDomainTypo(raw);
      if (missingDot != null) {
        return 'Domain email belum lengkap. Maksud Anda ${missingDot.suggestedEmail}?';
      }
      return 'Domain email tidak lengkap (contoh: @gmail.com).';
    }
    if (domainPart.startsWith('.') ||
        domainPart.endsWith('.') ||
        domainPart.contains('..')) {
      return 'Penulisan tanda titik pada domain email tidak valid.';
    }
    if (!_standardEmailRegex.hasMatch(raw)) {
      return 'Format alamat email tidak valid. Periksa kembali penulisan huruf dan simbol.';
    }

    if (rejectDomainTypo) {
      final EmailTypoSuggestion? typo = detectDomainTypo(raw);
      if (typo != null) {
        return 'Terdeteksi salah ketik domain "@${typo.typoDomain}". Maksud Anda ${typo.suggestedEmail}?';
      }
    }
    return null;
  }

  /// Mendeteksi kemungkinan salah ketik domain pada alamat email (mis. `nanda@hmail.com` -> `nanda@gmail.com`).
  /// Mengembalikan `null` jika domain sudah cocok dengan domain terpercaya atau tidak menyerupai typo.
  static EmailTypoSuggestion? detectDomainTypo(String rawInput) {
    final String trimmed = rawInput.trim().toLowerCase();
    if (trimmed.isEmpty || !trimmed.contains('@')) return null;

    final List<String> parts = trimmed.split('@');
    if (parts.length != 2) return null;

    final String localPart = parts[0].trim();
    final String rawDomain = parts[1].trim();
    if (localPart.isEmpty || rawDomain.isEmpty) return null;

    // 1. Tangani typo koma menggantikan titik pada domain (mis. `gmail,com`)
    if (rawDomain.contains(',')) {
      final String dotDomain = rawDomain.replaceAll(',', '.');
      final String finalDomain = _directDomainTypos[dotDomain] ??
          _findClosestTrustedDomain(dotDomain) ??
          dotDomain;
      final String suggested = '$localPart@$finalDomain';
      return EmailTypoSuggestion(
        originalEmail: trimmed,
        suggestedEmail: suggested,
        typoDomain: rawDomain,
        suggestedDomain: finalDomain,
        message: 'Tanda koma terdeteksi pada domain. Maksud Anda $suggested?',
      );
    }

    // Domain sudah resmi / valid -> bukan typo
    if (trustedDomains.contains(rawDomain)) return null;

    // 2. Cek peta typo langsung
    final String? directMatch = _directDomainTypos[rawDomain];
    if (directMatch != null && directMatch != rawDomain) {
      final String suggested = '$localPart@$directMatch';
      return EmailTypoSuggestion(
        originalEmail: trimmed,
        suggestedEmail: suggested,
        typoDomain: rawDomain,
        suggestedDomain: directMatch,
        message:
            'Terdeteksi kemungkinan salah ketik "@$rawDomain". Maksud Anda $suggested?',
      );
    }

    // 3. Cek kedekatan Levenshtein terhadap domain terpercaya
    final String? fuzzyMatch = _findClosestTrustedDomain(rawDomain);
    if (fuzzyMatch != null && fuzzyMatch != rawDomain) {
      final String suggested = '$localPart@$fuzzyMatch';
      return EmailTypoSuggestion(
        originalEmail: trimmed,
        suggestedEmail: suggested,
        typoDomain: rawDomain,
        suggestedDomain: fuzzyMatch,
        message:
            'Terdeteksi kemungkinan salah ketik "@$rawDomain". Maksud Anda $suggested?',
      );
    }

    return null;
  }

  static String? _findClosestTrustedDomain(String domain) {
    // Abaikan domain yang terlalu pendek (< 4 karakter) agar tidak memicu false positive
    if (domain.length < 4) return null;

    String? bestDomain;
    int bestDist = 999;

    for (final String candidate in trustedDomains) {
      final int dist = _levenshtein(domain, candidate);
      // Batas ketat agar domain valid lain (mis. `ymail.com` / `mail.com` berbeda jauh) tidak salah klaim:
      // - Domain <= 10 huruf: maksimal jarak 1 (mis. `hmail.com` <-> `gmail.com` = 1, `yaho.com` <-> `yahoo.com` = 1)
      // - Domain > 10 huruf: maksimal jarak 2 (mis. `outllok.com` <-> `outlook.com` = 1, `hotamil.com` <-> `hotmail.com` = 2)
      final int maxAllowed = candidate.length <= 10 ? 1 : 2;

      // Khusus transposisi 2 huruf bersebelahan (mis. `gmial.com` <-> `gmail.com`, `gamil.com`)
      final bool isAdjacentTranspose = _isSingleTransposition(domain, candidate);
      final int effectiveDist = isAdjacentTranspose ? 1 : dist;

      if (effectiveDist <= maxAllowed && effectiveDist < bestDist) {
        bestDist = effectiveDist;
        bestDomain = candidate;
      }
    }
    return bestDomain;
  }

  static bool _isSingleTransposition(String a, String b) {
    if (a.length != b.length || a.length < 4) return false;
    final List<int> diffs = <int>[];
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        diffs.add(i);
        if (diffs.length > 2) return false;
      }
    }
    if (diffs.length != 2) return false;
    final int i = diffs[0];
    final int j = diffs[1];
    return j == i + 1 && a[i] == b[j] && a[j] == b[i];
  }

  static int _levenshtein(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    List<int> prev = List<int>.generate(t.length + 1, (int i) => i);
    List<int> curr = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < s.length; i++) {
      curr[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        final int cost = s.codeUnitAt(i) == t.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      final List<int> tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[t.length];
  }
}

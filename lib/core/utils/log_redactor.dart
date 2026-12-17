/// Redacts sensitive secrets and masks telephone numbers before logging.
class LogRedactor {
  static final RegExp _authBearerRegex =
      RegExp(r'(Bearer\s+)[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);
  static final RegExp _sipPassRegex =
      RegExp(r'(auth_pass=|sip_password[=:]\s*)[^\s;,"]+', caseSensitive: false);
  static final RegExp _phoneRegex = RegExp(r'\+?\d[\d\-\s]{6,}\d');

  static String maskPhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7) return '***';
    final prefix = input.startsWith('+')
        ? '+${digits.substring(0, 4)}'
        : digits.substring(0, 3);
    final suffix = digits.substring(digits.length - 4);
    return '$prefix***$suffix';
  }

  static String sanitize(String message) {
    var out = message.replaceAllMapped(_authBearerRegex, (m) => '${m[1]}[REDACTED]');
    out = out.replaceAllMapped(_sipPassRegex, (m) => '${m[1]}[REDACTED]');
    out = out.replaceAllMapped(_phoneRegex, (m) => maskPhone(m[0]!));
    return out;
  }
}

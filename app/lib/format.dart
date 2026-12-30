import 'dart:ui';

/// Lap-time and gap formatting. Times are seconds (double) everywhere upstream.
class Fmt {
  Fmt._();

  /// 92.345 -> "1:32.345", 59.9 -> "59.900"
  static String lap(double seconds) {
    if (seconds <= 0) return '—';
    final minutes = seconds ~/ 60;
    final rest = seconds - minutes * 60;
    final whole = rest.floor();
    final millis = ((rest - whole) * 1000).round();
    final secondsPart = whole.toString().padLeft(2, '0');
    final millisPart = millis.toString().padLeft(3, '0');
    return minutes == 0 ? '$whole.$millisPart' : '$minutes:$secondsPart.$millisPart';
  }

  /// 12.345 -> "+12.345", 0 -> "LEADER"
  static String gap(double seconds) =>
      seconds.abs() < 0.001 ? 'LEADER' : '+${seconds.toStringAsFixed(3)}';

  /// Signed delta with one decimal: "+1.4s".
  static String delta(double seconds) =>
      '${seconds >= 0 ? '+' : '−'}${seconds.abs().toStringAsFixed(1)}s';

  static String temp(double value) => '${value.toStringAsFixed(1)}°C';

  /// Compound colour, following the tyre convention everyone already knows.
  static Color compound(String raw) => switch (raw.toUpperCase()) {
    'SOFT' => const Color(0xFFE8322A),
    'MEDIUM' => const Color(0xFFE8B62A),
    'HARD' => const Color(0xFFE8E8E8),
    'INTERMEDIATE' => const Color(0xFF3FBF55),
    'WET' => const Color(0xFF2F7FE8),
    _ => const Color(0xFF8A8F98),
  };

  static String compoundShort(String raw) => switch (raw.toUpperCase()) {
    'SOFT' => 'S',
    'MEDIUM' => 'M',
    'HARD' => 'H',
    'INTERMEDIATE' => 'I',
    'WET' => 'W',
    _ => '?',
  };
}

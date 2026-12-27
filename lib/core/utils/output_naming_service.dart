import 'package:path/path.dart' as p;

/// Generates predictable, Windows/Android-safe output filenames
/// while preserving Unicode scripts such as Tamil.
class OutputNamingService {
  const OutputNamingService._();

  static final RegExp _illegalChars = RegExp(r'[<>:"/\\|?*\x00-\x1F]');
  static final Set<String> _reservedWindowsNames = {
    'CON',
    'PRN',
    'AUX',
    'NUL',
    for (var i = 1; i <= 9; i++) 'COM$i',
    for (var i = 1; i <= 9; i++) 'LPT$i',
  };

  /// Minimum zero-padding width (default 3 digits for page/image files).
  static int padWidth(int totalCount, {int minDigits = 3}) {
    final len = totalCount.abs().toString().length;
    return len < minDigits ? minDigits : len;
  }

  /// Strips extension and sanitizes basename for safe output prefix usage.
  static String stripExtension(String fileNameOrPath) {
    final base = p.basenameWithoutExtension(fileNameOrPath).trim();
    return base.isEmpty ? 'document' : sanitizeBaseName(base);
  }

  /// Sanitizes a filename without extension.
  static String sanitizeBaseName(String raw, {int maxLength = 160}) {
    var cleaned = raw.replaceAll(_illegalChars, '_').trim();
    cleaned = cleaned.replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty) cleaned = 'document';
    if (_reservedWindowsNames.contains(cleaned.toUpperCase())) {
      cleaned = '${cleaned}_file';
    }
    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trimRight();
      cleaned = cleaned.replaceAll(RegExp(r'[. ]+$'), '');
      if (cleaned.isEmpty) cleaned = 'document';
    }
    return cleaned;
  }

  /// Sanitizes a full filename including extension.
  static String sanitizeFileName(String raw) {
    final ext = p.extension(raw);
    final base = p.basenameWithoutExtension(raw);
    final safeBase = sanitizeBaseName(base);
    final safeExt = ext.replaceAll(_illegalChars, '');
    return '$safeBase$safeExt';
  }

  static String withSuffix(String inputName, String suffix, {String ext = '.pdf'}) {
    final base = stripExtension(inputName);
    final normalizedExt = ext.startsWith('.') ? ext : '.$ext';
    return sanitizeFileName('${base}_$suffix$normalizedExt');
  }

  static String mergeOutputName(String firstInputName) =>
      withSuffix(firstInputName, 'merged');

  static String extractOutputName(String inputName) =>
      withSuffix(inputName, 'extracted');

  static String removeOutputName(String inputName) =>
      withSuffix(inputName, 'removed');

  static String reorderOutputName(String inputName) =>
      withSuffix(inputName, 'reordered');

  static String rotateOutputName(String inputName) =>
      withSuffix(inputName, 'rotated');

  static String splitZipName(String inputName) =>
      withSuffix(inputName, 'split', ext: '.zip');

  static String imagesZipName(String inputName) =>
      withSuffix(inputName, 'images', ext: '.zip');

  static String imageToPdfName([DateTime? now]) {
    final t = now ?? DateTime.now();
    final y = t.year.toString().padLeft(4, '0');
    final m = t.month.toString().padLeft(2, '0');
    final d = t.day.toString().padLeft(2, '0');
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return 'images_to_pdf_$y$m${d}_$hh$mm.pdf';
  }

  static String renderedImageName({
    required String baseFileName,
    required int oneBasedPage,
    required int totalPages,
    required String extension,
  }) {
    final base = stripExtension(baseFileName);
    final width = padWidth(totalPages);
    final cleanExt = extension.startsWith('.') ? extension.substring(1) : extension;
    return sanitizeFileName(
      '${base}_page_${oneBasedPage.toString().padLeft(width, '0')}.$cleanExt',
    );
  }

  /// Ensures a batch of filenames has zero case-insensitive collisions.
  static List<String> deduplicateNames(List<String> names) {
    final used = <String>{};
    final result = <String>[];
    for (final name in names) {
      var candidate = sanitizeFileName(name);
      if (used.add(candidate.toLowerCase())) {
        result.add(candidate);
        continue;
      }
      final ext = p.extension(candidate);
      final base = p.basenameWithoutExtension(candidate);
      var counter = 2;
      while (true) {
        final next = '${base}_$counter$ext';
        if (used.add(next.toLowerCase())) {
          result.add(next);
          break;
        }
        counter++;
      }
    }
    return result;
  }
}

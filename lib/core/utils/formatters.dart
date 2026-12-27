/// Formats file sizes in clean binary units (B, KB, MB, GB).
String formatFileSize(int bytes) {
  if (bytes < 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(mb < 10 ? 1 : 1)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2)} GB';
}

/// Formats PDF page dimension pair into human-readable mm or inches summary.
String formatPageSizePt(double widthPt, double heightPt) {
  final wMm = (widthPt * 25.4 / 72.0).round();
  final hMm = (heightPt * 25.4 / 72.0).round();
  return '$wMm × $hMm mm';
}

/// Formats elapsed duration concisely for export success screens.
String formatElapsed(Duration duration) {
  if (duration.inMilliseconds < 1000) {
    return '${duration.inMilliseconds} ms';
  }
  final secs = duration.inMilliseconds / 1000.0;
  return '${secs.toStringAsFixed(secs < 10 ? 1 : 0)} s';
}

import 'package:flutter/foundation.dart';

/// Supported PDF page sizes for Image-to-PDF conversion.
enum TargetPageSize {
  a4('A4', 595.28, 841.89),
  a3('A3', 841.89, 1190.55),
  letter('Letter', 612.0, 792.0),
  original('Original image size', 0, 0);

  const TargetPageSize(this.label, this.widthPt, this.heightPt);
  final String label;
  final double widthPt;
  final double heightPt;
}

/// Orientation setting for Image-to-PDF pages.
enum PageOrientationMode {
  auto('Auto (match image)'),
  portrait('Portrait'),
  landscape('Landscape');

  const PageOrientationMode(this.label);
  final String label;
}

/// How an image fits inside the printable rectangle (preserving aspect ratio).
enum ImageFitMode {
  fit('Fit (contain)'),
  fill('Fill (cover)');

  const ImageFitMode(this.label);
  final String label;
}

/// Output image format for PDF-to-Image conversion.
enum ImageExportFormat {
  png('PNG', 'png', 'image/png'),
  jpeg('JPEG', 'jpg', 'image/jpeg');

  const ImageExportFormat(this.label, this.extension, this.mimeType);
  final String label;
  final String extension;
  final String mimeType;
}

/// Split PDF modes.
enum SplitMode {
  everyPage('Every page'),
  customRanges('Custom ranges'),
  fixedGroups('Fixed group size');

  const SplitMode(this.label);
  final String label;
}

/// Metadata extracted from an opened PDF document.
@immutable
class PdfDocMetadata {
  const PdfDocMetadata({
    required this.path,
    required this.fileName,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.pageSizes,
    required this.pageRotations,
    this.signatureCount = 0,
    this.hasOutline = false,
    this.hasFormFields = false,
    this.formTypeLabel,
    this.isEncrypted = false,
    this.title,
    this.author,
    this.subject,
    this.keywords,
  });

  final String path;
  final String fileName;
  final int fileSizeBytes;
  final int pageCount;

  /// Per-page dimensions in PDF points `(width, height)`.
  final List<({double width, double height})> pageSizes;

  /// Per-page base rotation in degrees (`0`, `90`, `180`, `270`).
  final List<int> pageRotations;

  final int signatureCount;
  final bool hasOutline;
  final bool hasFormFields;
  final String? formTypeLabel;
  final bool isEncrypted;
  final String? title;
  final String? author;
  final String? subject;
  final String? keywords;

  bool get isDigitallySigned => signatureCount > 0;

  bool get hasMetadata =>
      (title?.isNotEmpty ?? false) ||
      (author?.isNotEmpty ?? false) ||
      (subject?.isNotEmpty ?? false) ||
      (keywords?.isNotEmpty ?? false);
}

/// Declarative reference to a page within an opened source PDF document.
/// Used by the unified structural export pipeline for Tools 1–6.
@immutable
class PageSourceRef {
  const PageSourceRef({
    required this.sourceKey,
    required this.zeroBasedPageIndex,
    this.quarterTurnsDelta = 0,
  });

  final String sourceKey;
  final int zeroBasedPageIndex;

  /// Additional clockwise rotation in quarter turns (`0`, `1`, `2`, `3`).
  final int quarterTurnsDelta;

  PageSourceRef withAddedQuarterTurns(int delta) {
    final normalized = (quarterTurnsDelta + delta) % 4;
    return PageSourceRef(
      sourceKey: sourceKey,
      zeroBasedPageIndex: zeroBasedPageIndex,
      quarterTurnsDelta: normalized < 0 ? normalized + 4 : normalized,
    );
  }
}

/// One output PDF group generated during Split PDF.
@immutable
class SplitGroup {
  const SplitGroup({
    required this.label,
    required this.oneBasedPages,
    required this.suggestedFileName,
  });

  final String label;
  final List<int> oneBasedPages;
  final String suggestedFileName;
}

/// Metadata for an image queued for Image-to-PDF conversion.
@immutable
class ImageQueueItem {
  const ImageQueueItem({
    required this.id,
    required this.path,
    required this.fileName,
    required this.fileSizeBytes,
    required this.widthPx,
    required this.heightPx,
    this.hasAlpha = false,
  });

  final String id;
  final String path;
  final String fileName;
  final int fileSizeBytes;
  final int widthPx;
  final int heightPx;
  final bool hasAlpha;
}

/// Options for Image-to-PDF export.
@immutable
class ImageToPdfOptions {
  const ImageToPdfOptions({
    this.pageSize = TargetPageSize.a4,
    this.orientation = PageOrientationMode.auto,
    this.marginPt = 24.0,
    this.fitMode = ImageFitMode.fit,
    this.originalDpi = 150.0,
    this.jpegQuality = 90,
  });

  final TargetPageSize pageSize;
  final PageOrientationMode orientation;
  final double marginPt;
  final ImageFitMode fitMode;
  final double originalDpi;
  final int jpegQuality;
}

/// Options for PDF-to-Image export.
@immutable
class PdfToImageOptions {
  const PdfToImageOptions({
    this.format = ImageExportFormat.png,
    this.dpi = 150,
    this.jpegQuality = 92,
    this.exportAsZip = false,
  });

  final ImageExportFormat format;
  final int dpi;
  final int jpegQuality;
  final bool exportAsZip;
}

/// Progress update reported during long-running export jobs.
@immutable
class ExportProgress {
  const ExportProgress({
    required this.stage,
    required this.completed,
    required this.total,
  });

  final String stage;
  final int completed;
  final int total;

  double? get fraction => total > 0 ? (completed / total).clamp(0.0, 1.0) : null;
}

/// Summary of a completed export operation.
@immutable
class ExportResult {
  const ExportResult({
    required this.toolName,
    required this.outputPaths,
    required this.totalBytes,
    required this.itemCount,
    required this.itemLabel,
    required this.elapsed,
    this.primaryDirectory,
    this.isZip = false,
    this.notes = const [],
  });

  final String toolName;
  final List<String> outputPaths;
  final int totalBytes;
  final int itemCount;
  final String itemLabel;
  final Duration elapsed;
  final String? primaryDirectory;
  final bool isZip;
  final List<String> notes;

  String get primaryPath => outputPaths.first;
}

/// Cooperative cancellation token checked between page/image work units.
class CancellationToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() => _cancelled = true;
}

/// Normalizes any degree delta into quarter turns in `[0, 3]`.
int normalizeQuarterTurns(int turns) {
  final mod = turns % 4;
  return mod < 0 ? mod + 4 : mod;
}

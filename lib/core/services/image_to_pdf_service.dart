import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pdf_gen;
import 'package:pdf/widgets.dart' as pw;

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import '../utils/image_layout_math.dart';
import 'pdf_engine_service.dart';

/// Converts JPG, JPEG, PNG, and WebP images into a single PDF while preserving
/// aspect ratio, honoring EXIF orientation, and keeping PNG transparency lossless.
class ImageToPdfService {
  ImageToPdfService({required PdfEngineService pdfEngine})
    : _pdfEngine = pdfEngine;

  final PdfEngineService _pdfEngine;

  static const Set<String> supportedExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  };

  /// Inspects an image file and returns baked-EXIF dimensions and alpha info.
  Future<ImageQueueItem> inspectImage(String path, {required String id}) async {
    final ext = p.extension(path).toLowerCase();
    if (!supportedExtensions.contains(ext)) {
      throw UnsupportedImageFormatFailure(
        'Unsupported image format "$ext". Use JPG, JPEG, PNG, or WebP.',
      );
    }
    final file = File(path);
    if (!await file.exists()) {
      throw FileAccessFailure('Image not found: ${p.basename(path)}');
    }
    final bytes = await file.readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw UnsupportedImageFormatFailure(
        'Could not decode "${p.basename(path)}". The file may be corrupted.',
      );
    }
    final baked = img.bakeOrientation(decoded);
    return ImageQueueItem(
      id: id,
      path: path,
      fileName: p.basename(path),
      fileSizeBytes: bytes.length,
      widthPx: baked.width,
      heightPx: baked.height,
      hasAlpha: baked.hasAlpha,
    );
  }

  /// Generates a single PDF from [items] according to [options].
  Future<int> buildPdf({
    required List<ImageQueueItem> items,
    required ImageToPdfOptions options,
    required String outputPath,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancelToken,
  }) async {
    if (items.isEmpty) {
      throw const EmptySelectionFailure(
        message: 'Add at least one image before exporting.',
      );
    }

    final document = pw.Document(
      title: p.basenameWithoutExtension(outputPath),
      producer: 'PDF Karuvi',
    );

    for (var i = 0; i < items.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const OperationCancelledFailure();
      }
      final item = items[i];
      onProgress?.call(
        ExportProgress(
          stage: 'Embedding ${item.fileName}',
          completed: i,
          total: items.length,
        ),
      );

      final rawBytes = await File(item.path).readAsBytes();
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) {
        throw UnsupportedImageFormatFailure(
          'Could not decode "${item.fileName}".',
        );
      }

      final ext = p.extension(item.path).toLowerCase();
      final exifOrientation = decoded.exif.imageIfd.orientation;
      final needsExifBake = exifOrientation != null && exifOrientation != 1;
      final img.Image prepared = needsExifBake
          ? img.bakeOrientation(decoded)
          : decoded;

      // Embed JPEG directly when no re-orientation was required to avoid
      // unnecessary lossy re-encoding. Embed PNG (and any alpha image) losslessly
      // as PNG so transparency is preserved cleanly.
      final Uint8List embedBytes;
      if ((ext == '.jpg' || ext == '.jpeg') && !needsExifBake) {
        embedBytes = rawBytes;
      } else if (ext == '.png' || prepared.hasAlpha) {
        embedBytes = ext == '.png' && !needsExifBake
            ? rawBytes
            : Uint8List.fromList(img.encodePng(prepared));
      } else {
        embedBytes = Uint8List.fromList(
          img.encodeJpg(prepared, quality: options.jpegQuality),
        );
      }

      final pageDims = ImageLayoutMath.resolvePageSize(
        imageWidthPx: prepared.width,
        imageHeightPx: prepared.height,
        pageSize: options.pageSize,
        orientation: options.orientation,
        assumedDpi: options.originalDpi,
      );

      final safeMargin = options.pageSize == TargetPageSize.original
          ? options.marginPt.clamp(0.0, (pageDims.widthPt < pageDims.heightPt ? pageDims.widthPt : pageDims.heightPt) * 0.25)
          : options.marginPt.clamp(0.0, 96.0);

      final memImage = pw.MemoryImage(embedBytes);
      final boxFit = options.fitMode == ImageFitMode.fit
          ? pw.BoxFit.contain
          : pw.BoxFit.cover;

      document.addPage(
        pw.Page(
          pageFormat: pdf_gen.PdfPageFormat(
            pageDims.widthPt,
            pageDims.heightPt,
            marginAll: safeMargin,
          ),
          build: (_) {
            final boxW = (pageDims.widthPt - safeMargin * 2).clamp(1.0, pageDims.widthPt);
            final boxH = (pageDims.heightPt - safeMargin * 2).clamp(1.0, pageDims.heightPt);
            return pw.SizedBox(
              width: boxW,
              height: boxH,
              child: pw.Center(
                child: pw.ClipRect(
                  child: pw.Image(
                    memImage,
                    width: boxW,
                    height: boxH,
                    fit: boxFit,
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    if (cancelToken?.isCancelled ?? false) {
      throw const OperationCancelledFailure();
    }

    onProgress?.call(
      ExportProgress(
        stage: 'Saving PDF document',
        completed: items.length,
        total: items.length,
      ),
    );

    final outFile = File(outputPath);
    await outFile.parent.create(recursive: true);
    final pdfBytes = await document.save();
    await outFile.writeAsBytes(pdfBytes, flush: true);

    await _pdfEngine.verifyPdfPageCount(
      outputPath,
      expectedPageCount: items.length,
    );
    return pdfBytes.length;
  }
}

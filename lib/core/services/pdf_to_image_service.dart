import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import '../utils/output_naming_service.dart';
import 'pdf_engine_service.dart';

/// Renders selected PDF pages sequentially (bounded memory: 1 page bitmap in
/// flight at a time) to PNG or JPEG files.
class PdfToImageService {
  PdfToImageService({required PdfEngineService pdfEngine})
    : _pdfEngine = pdfEngine;

  final PdfEngineService _pdfEngine;

  Future<({List<String> paths, int totalBytes, bool anyClamped})> renderPages({
    required PdfDocument doc,
    required String sourceFileName,
    required List<int> oneBasedPages,
    required PdfToImageOptions options,
    required String outputDir,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancelToken,
  }) async {
    if (oneBasedPages.isEmpty) {
      throw const EmptySelectionFailure(
        message: 'Select at least one page to convert.',
      );
    }
    final dir = Directory(outputDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final sortedPages = oneBasedPages.toSet().toList()..sort();
    final names = OutputNamingService.deduplicateNames([
      for (final pageNum in sortedPages)
        OutputNamingService.renderedImageName(
          baseFileName: sourceFileName,
          oneBasedPage: pageNum,
          totalPages: doc.pages.length,
          extension: options.format.extension,
        ),
    ]);

    final writtenPaths = <String>[];
    var totalBytes = 0;
    var anyClamped = false;

    for (var i = 0; i < sortedPages.length; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw const OperationCancelledFailure();
      }
      final pageNum = sortedPages[i];
      onProgress?.call(
        ExportProgress(
          stage: 'Rendering page $pageNum (${options.dpi} DPI)',
          completed: i,
          total: sortedPages.length,
        ),
      );

      final result = await _pdfEngine.renderPageAtDpi(
        doc,
        oneBasedPage: pageNum,
        dpi: options.dpi,
        format: options.format,
        jpegQuality: options.jpegQuality,
      );
      if (result.clamped) anyClamped = true;

      final outPath = p.join(outputDir, names[i]);
      await File(outPath).writeAsBytes(result.bytes, flush: true);
      writtenPaths.add(outPath);
      totalBytes += result.bytes.length;
    }

    onProgress?.call(
      ExportProgress(
        stage: 'Rendered ${sortedPages.length} image(s)',
        completed: sortedPages.length,
        total: sortedPages.length,
      ),
    );
    return (paths: writtenPaths, totalBytes: totalBytes, anyClamped: anyClamped);
  }
}

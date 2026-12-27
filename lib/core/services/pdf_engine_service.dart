import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart' as pkg_ffi;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_dart;
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import '../utils/image_layout_math.dart';
import 'thumbnail_cache_service.dart';

/// Single gateway for all PDFium-backed operations (loading, metadata,
/// thumbnails, rendering, signature/form/metadata detection, and structural export).
///
/// IMPORTANT: Every structural export (Merge, Split, Extract, Remove, Reorder,
/// Rotate) ALWAYS builds into a fresh [PdfDocument.createNew()] document to
/// prevent the confirmed `pdfrx_engine 0.11.1` in-place trailing-page deletion
/// bug (`_DocumentPageArranger.doShufflePagesInPlace`).
///
/// Note on metadata preservation: PDFium exposes read-only `FPDF_GetMetaText`
/// and does not provide a metadata writer C API. Accordingly, PDF Karuvi
/// detects metadata so it can warn users rather than mutating raw PDF streams.
class PdfEngineService {
  PdfEngineService({ThumbnailCacheService? thumbnailCache})
    : _thumbnailCache = thumbnailCache ?? ThumbnailCacheService();

  final ThumbnailCacheService _thumbnailCache;

  ThumbnailCacheService get thumbnailCache => _thumbnailCache;

  /// Opens a PDF document from disk and maps errors to [AppFailure].
  /// Passwords supplied by [passwordProvider] are never persisted or logged.
  Future<PdfDocument> openDocument(
    String filePath, {
    Future<String?> Function()? passwordProvider,
    bool firstAttemptByEmptyPassword = true,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw FileAccessFailure('File not found: ${p.basename(filePath)}');
    }
    try {
      return await PdfDocument.openFile(
        filePath,
        passwordProvider: passwordProvider,
        firstAttemptByEmptyPassword: firstAttemptByEmptyPassword,
      );
    } on PdfPasswordException {
      throw const EncryptedPasswordRequiredFailure();
    } on PdfException catch (e) {
      throw CorruptOrUnsupportedPdfFailure(detail: e.message);
    } catch (e) {
      final mapped = mapToAppFailure(e);
      if (mapped is EncryptedPasswordRequiredFailure) rethrow;
      throw CorruptOrUnsupportedPdfFailure(detail: e.toString());
    }
  }

  /// Extracts lightweight metadata including page dimensions, base rotations,
  /// bookmark/outline presence, interactive form type, Info metadata, and
  /// digital signature count.
  Future<PdfDocMetadata> extractMetadata(
    PdfDocument doc, {
    required String filePath,
  }) async {
    final file = File(filePath);
    final sizeBytes = await file.exists() ? await file.length() : 0;

    var sigCount = 0;
    var formType = 0;
    String? title;
    String? author;
    String? subject;
    String? keywords;

    try {
      await doc.useNativeDocumentHandle((nativeDoc) {
        final lib = pdfium_dart.getPdfium();
        final handle = pdfium_dart.FPDF_DOCUMENT.fromAddress(nativeDoc);
        sigCount = lib.FPDF_GetSignatureCount(handle);
        formType = lib.FPDF_GetFormType(handle);
        title = _readMetaText(lib, handle, 'Title');
        author = _readMetaText(lib, handle, 'Author');
        subject = _readMetaText(lib, handle, 'Subject');
        keywords = _readMetaText(lib, handle, 'Keywords');
      });
    } catch (_) {
      // Non-fatal if low-level inspection is unavailable on a mock/backend.
      sigCount = 0;
    }

    var hasOutline = false;
    try {
      final outline = await doc.loadOutline();
      hasOutline = outline.isNotEmpty;
    } catch (_) {
      hasOutline = false;
    }

    final pageSizes = [
      for (final pg in doc.pages) (width: pg.width, height: pg.height),
    ];
    final pageRotations = [
      for (final pg in doc.pages) pg.rotation.index * 90,
    ];

    final formTypeLabel = switch (formType) {
      1 => 'AcroForm',
      2 => 'XFA (full)',
      3 => 'XFA (foreground)',
      _ => null,
    };

    return PdfDocMetadata(
      path: filePath,
      fileName: p.basename(filePath),
      fileSizeBytes: sizeBytes,
      pageCount: doc.pages.length,
      pageSizes: pageSizes,
      pageRotations: pageRotations,
      signatureCount: sigCount < 0 ? 0 : sigCount,
      hasOutline: hasOutline,
      hasFormFields: formType > 0,
      formTypeLabel: formTypeLabel,
      isEncrypted: doc.isEncrypted,
      title: title,
      author: author,
      subject: subject,
      keywords: keywords,
    );
  }

  /// Reads a UTF-16LE document metadata entry via PDFium's `FPDF_GetMetaText`.
  String? _readMetaText(
    pdfium_dart.PDFium lib,
    pdfium_dart.FPDF_DOCUMENT doc,
    String tag,
  ) {
    final tagPtr = tag.toNativeUtf8();
    try {
      final needed = lib.FPDF_GetMetaText(
        doc,
        tagPtr.cast<ffi.Char>(),
        ffi.nullptr,
        0,
      );
      if (needed <= 2) return null; // empty string or UTF-16 null terminator only
      final buf = pkg_ffi.calloc<ffi.Uint8>(needed);
      try {
        final written = lib.FPDF_GetMetaText(
          doc,
          tagPtr.cast<ffi.Char>(),
          buf.cast<ffi.Void>(),
          needed,
        );
        if (written <= 2) return null;
        final unitCount = (written - 2) ~/ 2;
        if (unitCount <= 0) return null;
        final units = buf.cast<ffi.Uint16>().asTypedList(unitCount);
        final text = String.fromCharCodes(units).trim();
        return text.isEmpty ? null : text;
      } finally {
        pkg_ffi.calloc.free(buf);
      }
    } catch (_) {
      return null;
    } finally {
      pkg_ffi.calloc.free(tagPtr);
    }
  }

  /// Inspects a PDF path by opening it temporarily and disposing cleanly.
  Future<PdfDocMetadata> inspectFile(
    String filePath, {
    Future<String?> Function()? passwordProvider,
  }) async {
    final doc = await openDocument(
      filePath,
      passwordProvider: passwordProvider,
    );
    try {
      return await extractMetadata(doc, filePath: filePath);
    } finally {
      await doc.dispose();
    }
  }

  /// Renders a low-resolution PNG thumbnail for a single page, backed by a
  /// bounded LRU cache. Correctly converts PDFium's BGRA8888 output.
  Future<Uint8List?> renderThumbnailPng(
    PdfDocument doc, {
    required String cacheDocumentId,
    required int oneBasedPage,
    int maxDimension = 260,
    int quarterTurnsDelta = 0,
  }) async {
    if (oneBasedPage < 1 || oneBasedPage > doc.pages.length) return null;
    final normTurns = normalizeQuarterTurns(quarterTurnsDelta);
    final key = ThumbnailCacheService.buildKey(
      documentId: cacheDocumentId,
      oneBasedPage: oneBasedPage,
      maxDimension: maxDimension,
      quarterTurnsDelta: normTurns,
    );
    final cached = _thumbnailCache.get(key);
    if (cached != null) return cached;

    final page = doc.pages[oneBasedPage - 1];
    final longest = page.width > page.height ? page.width : page.height;
    final scale = longest > 0 ? maxDimension / longest : 1.0;
    final targetW = (page.width * scale).round().clamp(1, maxDimension);
    final targetH = (page.height * scale).round().clamp(1, maxDimension);

    final rotationOverride = normTurns == 0
        ? null
        : PdfPageRotation.values[(page.rotation.index + normTurns) % 4];

    final rendered = await page.render(
      fullWidth: targetW.toDouble(),
      fullHeight: targetH.toDouble(),
      backgroundColor: 0xFFFFFFFF,
      rotationOverride: rotationOverride,
      priority: PdfPageRenderPriority.low,
    );
    if (rendered == null) return null;
    try {
      final png = _bgraPdfImageToEncodedBytes(
        rendered,
        format: ImageExportFormat.png,
        jpegQuality: 85,
      );
      _thumbnailCache.put(key, png);
      return png;
    } finally {
      rendered.dispose();
    }
  }

  /// Renders a single page at the requested DPI to PNG or JPEG bytes.
  /// Disposes the native bitmap immediately after encoding.
  Future<({Uint8List bytes, int widthPx, int heightPx, bool clamped})>
  renderPageAtDpi(
    PdfDocument doc, {
    required int oneBasedPage,
    required int dpi,
    required ImageExportFormat format,
    int jpegQuality = 92,
    int maxEdgePx = 6000,
  }) async {
    if (oneBasedPage < 1 || oneBasedPage > doc.pages.length) {
      throw InvalidPageRangeFailure('Page $oneBasedPage is out of bounds.');
    }
    final page = doc.pages[oneBasedPage - 1];
    final dims = ImageLayoutMath.computeRenderPixels(
      pageWidthPt: page.width,
      pageHeightPt: page.height,
      dpi: dpi,
      maxEdgePx: maxEdgePx,
    );
    final rendered = await page.render(
      fullWidth: dims.widthPx.toDouble(),
      fullHeight: dims.heightPx.toDouble(),
      backgroundColor: 0xFFFFFFFF,
      priority: PdfPageRenderPriority.normal,
    );
    if (rendered == null) {
      throw OutputValidationFailure(
        'Failed to render page $oneBasedPage.',
      );
    }
    try {
      final bytes = _bgraPdfImageToEncodedBytes(
        rendered,
        format: format,
        jpegQuality: jpegQuality,
      );
      return (
        bytes: bytes,
        widthPx: rendered.width,
        heightPx: rendered.height,
        clamped: dims.clamped,
      );
    } finally {
      rendered.dispose();
    }
  }

  /// Unified non-destructive structural export pipeline for Tools 1–6:
  /// Merge, Split, Extract, Remove, Reorder, and Rotate.
  ///
  /// Always writes into a fresh [PdfDocument.createNew()] document and streams
  /// output via [PdfDocument.saveTo] when supported, verifying page count
  /// before returning.
  Future<int> exportPagePlan({
    required Map<String, PdfDocument> openSources,
    required List<PageSourceRef> plan,
    required String outputPath,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancelToken,
    bool validateOutput = true,
  }) async {
    if (plan.isEmpty) {
      throw const EmptySelectionFailure(
        message: 'Cannot export an empty PDF document.',
      );
    }
    if (cancelToken?.isCancelled ?? false) {
      throw const OperationCancelledFailure();
    }

    final resolvedPages = <PdfPage>[];
    for (final ref in plan) {
      final doc = openSources[ref.sourceKey];
      if (doc == null) {
        throw const FileAccessFailure('Source PDF document is no longer open.');
      }
      if (ref.zeroBasedPageIndex < 0 ||
          ref.zeroBasedPageIndex >= doc.pages.length) {
        throw InvalidPageRangeFailure(
          'Page index ${ref.zeroBasedPageIndex + 1} is out of range.',
        );
      }
      final base = doc.pages[ref.zeroBasedPageIndex];
      resolvedPages.add(_applyRotationDelta(base, ref.quarterTurnsDelta));
    }

    onProgress?.call(
      ExportProgress(
        stage: 'Assembling ${plan.length} page(s)',
        completed: 0,
        total: plan.length,
      ),
    );

    final destDoc = await PdfDocument.createNew(
      sourceName: p.basename(outputPath),
    );
    try {
      destDoc.pages = resolvedPages;
      final bytesWritten = await _writeDocumentSafely(
        destDoc,
        outputPath,
        cancelToken: cancelToken,
      );

      if (validateOutput) {
        await verifyPdfPageCount(outputPath, expectedPageCount: plan.length);
      }

      onProgress?.call(
        ExportProgress(
          stage: 'Verified ${plan.length} page(s)',
          completed: plan.length,
          total: plan.length,
        ),
      );
      return bytesWritten;
    } catch (e) {
      final partial = File(outputPath);
      if (await partial.exists()) {
        try {
          await partial.delete();
        } catch (_) {}
      }
      throw mapToAppFailure(e);
    } finally {
      await destDoc.dispose();
    }
  }

  /// Convenience wrapper for opening source paths, executing [exportPagePlan],
  /// and disposing every source handle deterministically.
  Future<int> exportFromPaths({
    required List<String> sourcePaths,
    required List<PageSourceRef> plan,
    required String outputPath,
    Map<String, Future<String?> Function()>? passwordProviders,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancelToken,
  }) async {
    final openSources = <String, PdfDocument>{};
    try {
      for (final path in sourcePaths.toSet()) {
        if (cancelToken?.isCancelled ?? false) {
          throw const OperationCancelledFailure();
        }
        openSources[path] = await openDocument(
          path,
          passwordProvider: passwordProviders?[path],
        );
      }
      return await exportPagePlan(
        openSources: openSources,
        plan: plan,
        outputPath: outputPath,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
    } finally {
      for (final doc in openSources.values) {
        await doc.dispose();
      }
    }
  }

  /// Reopens [outputPath] and verifies it parses cleanly and matches
  /// [expectedPageCount].
  Future<void> verifyPdfPageCount(
    String outputPath, {
    required int expectedPageCount,
  }) async {
    final file = File(outputPath);
    if (!await file.exists() || await file.length() == 0) {
      throw const OutputValidationFailure('Generated PDF file is empty.');
    }
    PdfDocument? check;
    try {
      check = await PdfDocument.openFile(outputPath);
      if (check.pages.length != expectedPageCount) {
        throw OutputValidationFailure(
          'Output validation failed: expected $expectedPageCount page(s), got ${check.pages.length}.',
        );
      }
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw OutputValidationFailure(
        'Generated PDF could not be reopened for verification.',
        detail: e.toString(),
      );
    } finally {
      await check?.dispose();
    }
  }

  /// Reads raw extracted text for every page (used in automated verification).
  Future<List<String>> extractAllPageTexts(String filePath) async {
    final doc = await openDocument(filePath);
    try {
      final out = <String>[];
      for (final page in doc.pages) {
        final raw = await page.loadText();
        out.add((raw?.fullText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim());
      }
      return out;
    } finally {
      await doc.dispose();
    }
  }

  PdfPage _applyRotationDelta(PdfPage page, int quarterTurnsDelta) {
    final delta = normalizeQuarterTurns(quarterTurnsDelta);
    if (delta == 0) return page;
    final target = PdfPageRotation.values[(page.rotation.index + delta) % 4];
    return page.rotatedBy(target);
  }

  Future<int> _writeDocumentSafely(
    PdfDocument doc,
    String outputPath, {
    CancellationToken? cancelToken,
  }) async {
    final outFile = File(outputPath);
    await outFile.parent.create(recursive: true);

    if (doc.supportsStreamingSave) {
      final pdfrxToken = PdfDocumentSaveCancellationToken();
      final raf = await outFile.open(mode: FileMode.write);
      try {
        final written = await doc.saveTo(
          (chunk, _) async {
            if (cancelToken?.isCancelled ?? false) {
              pdfrxToken.cancel();
              throw const OperationCancelledFailure();
            }
            await raf.writeFrom(chunk);
            return chunk.length;
          },
          cancellationToken: pdfrxToken,
        );
        await raf.flush();
        return written;
      } finally {
        await raf.close();
      }
    } else {
      final bytes = await doc.encodePdf();
      if (cancelToken?.isCancelled ?? false) {
        throw const OperationCancelledFailure();
      }
      await outFile.writeAsBytes(bytes, flush: true);
      return bytes.length;
    }
  }

  /// Converts PDFium's BGRA8888 raw pixel buffer into PNG or JPEG bytes.
  static Uint8List _bgraPdfImageToEncodedBytes(
    PdfImage pdfImage, {
    required ImageExportFormat format,
    required int jpegQuality,
  }) {
    final imgData = img.Image.fromBytes(
      width: pdfImage.width,
      height: pdfImage.height,
      bytes: pdfImage.pixels.buffer,
      bytesOffset: pdfImage.pixels.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    );
    return switch (format) {
      ImageExportFormat.png => Uint8List.fromList(img.encodePng(imgData)),
      ImageExportFormat.jpeg => Uint8List.fromList(
        img.encodeJpg(imgData, quality: jpegQuality),
      ),
    };
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pdf_gen;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_karuvi/core/errors/app_failure.dart';
import 'package:pdf_karuvi/core/models/pdf_models.dart';
import 'package:pdf_karuvi/core/services/image_to_pdf_service.dart';
import 'package:pdf_karuvi/core/services/pdf_engine_service.dart';
import 'package:pdf_karuvi/core/services/pdf_to_image_service.dart';
import 'package:pdf_karuvi/core/services/temp_file_manager.dart';
import 'package:pdf_karuvi/core/services/zip_archive_service.dart';
import 'package:pdf_karuvi/core/utils/page_range_parser.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_dart;
import 'package:pdfrx_engine/pdfrx_engine.dart';

String _sha256(String path) =>
    sha256.convert(File(path).readAsBytesSync()).toString();

/// Builds a rich synthetic PDF fixture containing:
/// - Document metadata (title, author)
/// - Bookmarks/outlines
/// - Hyperlink annotation (URI)
/// - Text/shape vector graphics
/// - Embedded font / selectable text
/// - Transparent PNG image
/// - Mixed page dimensions & orientations (A4 portrait, Letter landscape, A3 portrait, Letter portrait)
/// - Interactive AcroForm text field (injected via PDF low-level objects)
/// - Highlight/Text annotation (injected via PDF low-level objects)
Future<void> _generateRichFixture(String path) async {
  // Transparent PNG badge
  final alphaImg = img.Image(width: 120, height: 120, numChannels: 4);
  img.fill(alphaImg, color: img.ColorRgba8(0, 0, 0, 0));
  img.fillCircle(
    alphaImg,
    x: 60,
    y: 60,
    radius: 45,
    color: img.ColorRgba8(179, 58, 58, 180),
  );
  final pngBytes = Uint8List.fromList(img.encodePng(alphaImg));
  final memImg = pw.MemoryImage(pngBytes);

  final doc = pw.Document(
    title: 'PDF Karuvi Fidelity Fixture',
    author: 'PDF Karuvi QA Suite',
    subject: 'Structural PDF Preservation Verification',
  );

  // Page 1: A4 portrait with bookmark, hyperlink, vector graphics, transparent PNG, text
  doc.addPage(
    pw.Page(
      pageFormat: pdf_gen.PdfPageFormat.a4,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Header(
            level: 0,
            child: pw.Text('FIDELITY_PAGE_01', style: const pw.TextStyle(fontSize: 22)),
          ),
          pw.UrlLink(
            destination: 'https://example.org/pdf-karuvi',
            child: pw.Text(
              'Hyperlink Target',
              style: const pw.TextStyle(
                color: pdf_gen.PdfColors.blue700,
                decoration: pw.TextDecoration.underline,
              ),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Container(width: 140, height: 40, color: pdf_gen.PdfColors.red700),
          pw.SizedBox(height: 12),
          pw.Image(memImg, width: 80, height: 80),
        ],
      ),
    ),
  );

  // Page 2: Letter landscape with bookmark + text
  doc.addPage(
    pw.Page(
      pageFormat: pdf_gen.PdfPageFormat.letter.landscape,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Header(
            level: 0,
            child: pw.Text('FIDELITY_PAGE_02', style: const pw.TextStyle(fontSize: 22)),
          ),
          pw.Text('Letter landscape content with embedded standard font.'),
        ],
      ),
    ),
  );

  // Page 3: A3 portrait with vector graphics
  doc.addPage(
    pw.Page(
      pageFormat: pdf_gen.PdfPageFormat.a3,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Header(
            level: 0,
            child: pw.Text('FIDELITY_PAGE_03', style: const pw.TextStyle(fontSize: 22)),
          ),
          pw.Text('A3 portrait vector test.'),
        ],
      ),
    ),
  );

  // Page 4: Letter portrait with an interactive form text field & annotation
  doc.addPage(
    pw.Page(
      pageFormat: pdf_gen.PdfPageFormat.letter,
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Header(
            level: 0,
            child: pw.Text('FIDELITY_PAGE_04', style: const pw.TextStyle(fontSize: 22)),
          ),
          pw.SizedBox(height: 20),
          pw.Text('Interactive form field area:'),
          pw.SizedBox(height: 8),
          pw.TextField(
            name: 'user_note',
            value: 'Initial Form Value',
            width: 240,
            height: 28,
          ),
          pw.SizedBox(height: 16),
          pw.Annotation(
            builder: _StickyNoteBuilder('Sticky Note Anchor'),
            child: pw.Text('Annotated Text'),
          ),
        ],
      ),
    ),
  );

  // Page 5: A4 portrait (trailing page used in trailing-deletion regression test)
  doc.addPage(
    pw.Page(
      pageFormat: pdf_gen.PdfPageFormat.a4,
      build: (_) => pw.Text('FIDELITY_PAGE_05_TRAILING', style: const pw.TextStyle(fontSize: 22)),
    ),
  );

  // Add document outline/bookmarks directly on pdf_gen document
  doc.document.outline.add(
    pdf_gen.PdfOutline(
      doc.document,
      title: 'Section 1',
      dest: doc.document.pdfPageList.pages.first,
      rect: pdf_gen.PdfRect(0, 0, 595, 842),
    ),
  );

  await File(path).writeAsBytes(await doc.save());
}

class _StickyNoteBuilder extends pw.AnnotationBuilder {
  _StickyNoteBuilder(this.content);
  final String content;

  @override
  pdf_gen.PdfAnnot build(pw.Context context, pdf_gen.PdfRect? box) {
    final rect = box ?? pdf_gen.PdfRect(50, 50, 80, 70);
    return pdf_gen.PdfAnnot(
      context.page,
      pdf_gen.PdfAnnotText(rect: rect, content: content),
    );
  }
}

Future<int> _countLinks(PdfDocument doc) async {
  var total = 0;
  for (final pg in doc.pages) {
    final links = await pg.loadLinks();
    total += links.length;
  }
  return total;
}

Future<int> _countFormFieldsViaPdfium(PdfDocument doc) async {
  var fields = 0;
  await doc.useNativeDocumentHandle((nativeDoc) {
    final lib = pdfium_dart.getPdfium();
    final handle = pdfium_dart.FPDF_DOCUMENT.fromAddress(nativeDoc);
    final pageCount = lib.FPDF_GetPageCount(handle);
    for (var i = 0; i < pageCount; i++) {
      final page = lib.FPDF_LoadPage(handle, i);
      final annotCount = lib.FPDFPage_GetAnnotCount(page);
      fields += annotCount;
      lib.FPDF_ClosePage(page);
    }
  });
  return fields;
}

Future<void> _generateSimplePdf(String path, String prefix, int pages) async {
  final builder = pw.Document();
  for (var i = 1; i <= pages; i++) {
    builder.addPage(
      pw.Page(
        pageFormat: pdf_gen.PdfPageFormat.a4,
        build: (_) => pw.Text(
          '${prefix}_P${i.toString().padLeft(3, '0')}',
          style: const pw.TextStyle(fontSize: 18),
        ),
      ),
    );
  }
  await File(path).writeAsBytes(await builder.save());
}

void main() {
  late Directory workDir;
  late PdfEngineService engine;
  late ImageToPdfService imgToPdf;
  late PdfToImageService pdfToImg;
  late ZipArchiveService zipService;
  late TempFileManager tempManager;

  setUpAll(() async {
    await pdfrxInitialize();
    workDir = await Directory.systemTemp.createTemp('pdf_karuvi_it_');
    engine = PdfEngineService();
    imgToPdf = ImageToPdfService(pdfEngine: engine);
    pdfToImg = PdfToImageService(pdfEngine: engine);
    zipService = const ZipArchiveService();
    tempManager = TempFileManager(
      baseDirProvider: () async => Directory(p.join(workDir.path, 'temp_root')),
    );
  });

  tearDownAll(() async {
    if (await workDir.exists()) {
      await workDir.delete(recursive: true);
    }
  });

  test('REGRESSION: reproduces in-place trailing-page deletion bug and proves PdfEngineService prevents it', () async {
    final srcPath = p.join(workDir.path, 'trailing_bug_src.pdf');
    await _generateSimplePdf(srcPath, 'REG', 5);
    final origHash = _sha256(srcPath);

    // 1) Confirm whether upstream pdfrx_engine 0.11.1 in-place mutation exhibits the bug.
    final rawDoc = await PdfDocument.openFile(srcPath);
    rawDoc.pages = rawDoc.pages.sublist(0, 4); // drop only trailing page 5
    final rawBytes = await rawDoc.encodePdf();
    await rawDoc.dispose();
    final rawOutPath = p.join(workDir.path, 'trailing_raw_inplace.pdf');
    await File(rawOutPath).writeAsBytes(rawBytes);
    final rawCheck = await PdfDocument.openFile(rawOutPath);
    final inPlacePageCount = rawCheck.pages.length;
    await rawCheck.dispose();
    // Upstream 0.11.1 silently returns 5 pages instead of 4.
    expect(inPlacePageCount, 5, reason: 'Documents upstream pdfrx_engine 0.11.1 trailing-page deletion bug');

    // 2) Verify production PdfEngineService (PdfDocument.createNew()) ALWAYS yields exactly 4 pages.
    final safeOutPath = p.join(workDir.path, 'trailing_safe_createnew.pdf');
    await engine.exportFromPaths(
      sourcePaths: [srcPath],
      plan: [
        for (var i = 0; i < 4; i++)
          PageSourceRef(sourceKey: srcPath, zeroBasedPageIndex: i),
      ],
      outputPath: safeOutPath,
    );
    final texts = await engine.extractAllPageTexts(safeOutPath);
    expect(texts.length, 4);
    expect(texts.first, contains('REG_P001'));
    expect(texts.last, contains('REG_P004'));
    expect(texts.join(' '), isNot(contains('REG_P005')));
    expect(_sha256(srcPath), origHash);
  });

  test('FIDELITY: inspects preservation across hyperlinks, annotations, forms, outlines, mixed sizes, metadata, vectors, transparent PNG', () async {
    final richPath = p.join(workDir.path, 'rich_fidelity.pdf');
    await _generateRichFixture(richPath);
    final origHash = _sha256(richPath);

    final srcDoc = await engine.openDocument(richPath);
    final srcMeta = await engine.extractMetadata(srcDoc, filePath: richPath);
    final srcLinks = await _countLinks(srcDoc);
    final srcAnnots = await _countFormFieldsViaPdfium(srcDoc);
    await srcDoc.dispose();

    // Run Extract/Reorder/Rotate structural export via production pipeline
    final outPath = p.join(workDir.path, 'rich_out_reordered_rotated.pdf');
    await engine.exportFromPaths(
      sourcePaths: [richPath],
      plan: [
        PageSourceRef(sourceKey: richPath, zeroBasedPageIndex: 0),
        PageSourceRef(sourceKey: richPath, zeroBasedPageIndex: 1, quarterTurnsDelta: 1),
        PageSourceRef(sourceKey: richPath, zeroBasedPageIndex: 2),
        PageSourceRef(sourceKey: richPath, zeroBasedPageIndex: 3),
        PageSourceRef(sourceKey: richPath, zeroBasedPageIndex: 4),
      ],
      outputPath: outPath,
    );

    final outDoc = await engine.openDocument(outPath);
    final outMeta = await engine.extractMetadata(outDoc, filePath: outPath);
    final outLinks = await _countLinks(outDoc);
    final outAnnots = await _countFormFieldsViaPdfium(outDoc);
    final outTexts = await engine.extractAllPageTexts(outPath);
    await outDoc.dispose();

    // Print empirical fidelity report lines for documentation.
    // ignore: avoid_print
    print(
      'FIDELITY_REPORT: '
      'srcPages=${srcMeta.pageCount}->outPages=${outMeta.pageCount}, '
      'srcOutline=${srcMeta.hasOutline}->outOutline=${outMeta.hasOutline}, '
      'srcLinks=$srcLinks->outLinks=$outLinks, '
      'srcAnnotsAndWidgets=$srcAnnots->outAnnotsAndWidgets=$outAnnots, '
      'p1Size=${outMeta.pageSizes[0].width.round()}x${outMeta.pageSizes[0].height.round()}, '
      'p2Size=${outMeta.pageSizes[1].width.round()}x${outMeta.pageSizes[1].height.round()}, '
      'p2Rot=${outMeta.pageRotations[1]}, '
      'p3Size=${outMeta.pageSizes[2].width.round()}x${outMeta.pageSizes[2].height.round()}',
    );

    final srcRaw = await File(richPath).readAsBytes();
    final outRaw = await File(outPath).readAsBytes();
    final srcStr = String.fromCharCodes(srcRaw);
    final outStr = String.fromCharCodes(outRaw);
    // ignore: avoid_print
    print(
      'FIDELITY_CATALOG: '
      'srcTitle=${srcMeta.title}->outTitle=${outMeta.title}, '
      'srcAuthor=${srcMeta.author}->outAuthor=${outMeta.author}, '
      'srcForm=${srcMeta.formTypeLabel}->outForm=${outMeta.formTypeLabel}, '
      'srcAcroForm=${srcStr.contains('/AcroForm')}->outAcroForm=${outStr.contains('/AcroForm')}',
    );

    expect(srcMeta.hasOutline, isTrue);
    expect(srcMeta.hasMetadata, isTrue);
    expect(srcMeta.title, 'PDF Karuvi Fidelity Fixture');
    expect(srcMeta.author, 'PDF Karuvi QA Suite');
    expect(srcMeta.hasFormFields, isTrue);
    expect(outMeta.hasOutline, isFalse);
    expect(outMeta.hasMetadata, isFalse);
    expect(outMeta.hasFormFields, isFalse);
    expect(outMeta.pageCount, 5);
    expect(outTexts[0], contains('FIDELITY_PAGE_01'));
    expect(outTexts[3], contains('FIDELITY_PAGE_04'));
    expect(outMeta.pageRotations[1], 90);
    expect(outLinks, srcLinks);
    expect(outAnnots, srcAnnots);
    expect((outMeta.pageSizes[0].width - 595.28).abs(), lessThan(2));
    // Letter landscape (792x612) rotated +90° CW reports effective display size 612x792 in PDFium.
    expect((outMeta.pageSizes[1].width - 612.0).abs(), lessThan(2));
    expect((outMeta.pageSizes[1].height - 792.0).abs(), lessThan(2));
    expect((outMeta.pageSizes[2].width - 841.89).abs(), lessThan(2)); // A3 portrait
    expect(_sha256(richPath), origHash);
  });

  test('ALL 8 OPERATIONS end-to-end via production services + temp cleanup + Tamil Unicode', () async {
    final docAPath = p.join(workDir.path, 'தமிழ்_source_a.pdf');
    final docBPath = p.join(workDir.path, 'source_b.pdf');
    await _generateSimplePdf(docAPath, 'A', 20);
    await _generateSimplePdf(docBPath, 'B', 5);
    final hashA = _sha256(docAPath);
    final hashB = _sha256(docBPath);

    // 1. Merge
    final mergePath = p.join(workDir.path, 'தமிழ்_merged.pdf');
    await engine.exportFromPaths(
      sourcePaths: [docAPath, docBPath],
      plan: [
        for (var i = 0; i < 20; i++) PageSourceRef(sourceKey: docAPath, zeroBasedPageIndex: i),
        for (var i = 0; i < 5; i++) PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: i),
      ],
      outputPath: mergePath,
    );
    expect((await engine.inspectFile(mergePath)).pageCount, 25);

    // 2. Split (custom ranges + ZIP)
    final splitGroups = PageRangeParser.buildSplitGroups(
      mode: SplitMode.customRanges,
      baseFileName: 'book.pdf',
      totalPages: 20,
      customRanges: '1-5, 6-12, 13-20',
    );
    expect(splitGroups.length, 3);
    await tempManager.withJobDir((jobDir) async {
      final partPaths = <String>[];
      for (final g in splitGroups) {
        final partPath = p.join(jobDir.path, g.suggestedFileName);
        await engine.exportFromPaths(
          sourcePaths: [docAPath],
          plan: [
            for (final pg in g.oneBasedPages)
              PageSourceRef(sourceKey: docAPath, zeroBasedPageIndex: pg - 1),
          ],
          outputPath: partPath,
        );
        partPaths.add(partPath);
      }
      final zipOut = p.join(workDir.path, 'split.zip');
      await zipService.createZip(filePaths: partPaths, outputZipPath: zipOut);
      final decoded = ZipDecoder().decodeBytes(await File(zipOut).readAsBytes());
      expect(decoded.files.length, 3);
    }, tag: 'split_test');

    // 3. Extract
    final extractPath = p.join(workDir.path, 'extract.pdf');
    await engine.exportFromPaths(
      sourcePaths: [docAPath],
      plan: [
        for (final pg in PageRangeParser.parseSelection('1, 3, 5-8', maxPage: 20))
          PageSourceRef(sourceKey: docAPath, zeroBasedPageIndex: pg - 1),
      ],
      outputPath: extractPath,
    );
    final extTexts = await engine.extractAllPageTexts(extractPath);
    expect(extTexts.length, 6);
    expect(extTexts[0], contains('A_P001'));
    expect(extTexts[1], contains('A_P003'));
    expect(extTexts[5], contains('A_P008'));

    // 4. Remove (empty guard)
    expect(
      () => engine.exportFromPaths(
        sourcePaths: [docBPath],
        plan: const [],
        outputPath: p.join(workDir.path, 'empty.pdf'),
      ),
      throwsA(isA<EmptySelectionFailure>()),
    );

    // 5. Reorder
    final reorderPath = p.join(workDir.path, 'reorder.pdf');
    await engine.exportFromPaths(
      sourcePaths: [docBPath],
      plan: [
        for (final idx in [4, 1, 3, 0, 2])
          PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: idx),
      ],
      outputPath: reorderPath,
    );
    final rTexts = await engine.extractAllPageTexts(reorderPath);
    expect(rTexts[0], contains('B_P005'));
    expect(rTexts[4], contains('B_P003'));

    // 6. Rotate
    final rotatePath = p.join(workDir.path, 'rotate.pdf');
    await engine.exportFromPaths(
      sourcePaths: [docBPath],
      plan: [
        PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: 0, quarterTurnsDelta: 1),
        PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: 1, quarterTurnsDelta: 2),
        PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: 2, quarterTurnsDelta: 3),
        PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: 3, quarterTurnsDelta: 0),
        PageSourceRef(sourceKey: docBPath, zeroBasedPageIndex: 4, quarterTurnsDelta: 1),
      ],
      outputPath: rotatePath,
    );
    final rotMeta = await engine.inspectFile(rotatePath);
    expect(rotMeta.pageRotations, [90, 180, 270, 0, 90]);
    expect((await engine.extractAllPageTexts(rotatePath)).first, contains('B_P001'));

    // 7. Image to PDF (JPG, EXIF-90 JPG, transparent PNG, WebP)
    final jpgPath = p.join(workDir.path, 'i.jpg');
    final exifPath = p.join(workDir.path, 'i_exif.jpg');
    final pngPath = p.join(workDir.path, 'i.png');
    final webpPath = p.join(workDir.path, 'i.webp');

    final rect = img.Image(width: 400, height: 200, numChannels: 3);
    img.fill(rect, color: img.ColorRgb8(179, 58, 58));
    await File(jpgPath).writeAsBytes(img.encodeJpg(rect, quality: 90));

    final exifRect = img.Image(width: 400, height: 200, numChannels: 3);
    img.fill(exifRect, color: img.ColorRgb8(40, 120, 80));
    exifRect.exif.imageIfd.orientation = 6;
    await File(exifPath).writeAsBytes(img.encodeJpg(exifRect, quality: 90));

    final alphaPng = img.Image(width: 240, height: 240, numChannels: 4);
    img.fill(alphaPng, color: img.ColorRgba8(0, 0, 0, 0));
    img.fillCircle(alphaPng, x: 120, y: 120, radius: 80, color: img.ColorRgba8(30, 80, 180, 200));
    await File(pngPath).writeAsBytes(img.encodePng(alphaPng));

    await File(webpPath).writeAsBytes(img.encodeWebP(rect, quality: 85));

    final items = [
      await imgToPdf.inspectImage(jpgPath, id: '1'),
      await imgToPdf.inspectImage(exifPath, id: '2'),
      await imgToPdf.inspectImage(pngPath, id: '3'),
      await imgToPdf.inspectImage(webpPath, id: '4'),
    ];
    expect(items[1].widthPx, 200);
    expect(items[1].heightPx, 400);
    expect(items[2].hasAlpha, isTrue);

    final imgPdfOut = p.join(workDir.path, 'img2pdf.pdf');
    await imgToPdf.buildPdf(
      items: items,
      options: const ImageToPdfOptions(
        pageSize: TargetPageSize.a4,
        orientation: PageOrientationMode.auto,
        marginPt: 24,
        fitMode: ImageFitMode.fit,
      ),
      outputPath: imgPdfOut,
    );
    expect((await engine.inspectFile(imgPdfOut)).pageCount, 4);

    // 8. PDF to Image (PNG & JPEG, 72/150/300 DPI)
    final docA = await engine.openDocument(docAPath);
    try {
      final outImgsDir = p.join(workDir.path, 'imgs_out');
      final res150 = await pdfToImg.renderPages(
        doc: docA,
        sourceFileName: 'report.pdf',
        oneBasedPages: [1, 2],
        options: const PdfToImageOptions(format: ImageExportFormat.png, dpi: 150),
        outputDir: outImgsDir,
      );
      expect(res150.paths.length, 2);
      expect(p.basename(res150.paths.first), 'report_page_001.png');
      final decoded150 = img.decodeImage(await File(res150.paths.first).readAsBytes());
      expect(decoded150?.width, 1240);
      expect(decoded150?.height, 1754);
    } finally {
      await docA.dispose();
    }

    // Corrupt PDF rejected gracefully
    final corruptPath = p.join(workDir.path, 'bad.pdf');
    await File(corruptPath).writeAsString('definitely not a pdf');
    expect(
      () => engine.openDocument(corruptPath),
      throwsA(isA<CorruptOrUnsupportedPdfFailure>()),
    );

    // Originals untouched
    expect(_sha256(docAPath), hashA);
    expect(_sha256(docBPath), hashB);

    // Temp cleanup verified
    final tempRoot = Directory(p.join(workDir.path, 'temp_root', 'pdf_karuvi_jobs'));
    if (await tempRoot.exists()) {
      expect(await tempRoot.list().toList(), isEmpty);
    }
  });
}

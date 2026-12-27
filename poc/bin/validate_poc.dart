import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pdf_gen;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium_dart;
import 'package:pdfrx_engine/pdfrx_engine.dart';

/// Phase 0A isolated validation harness for PDF Karuvi.
/// Exercises all 8 required operations plus edge cases, SHA-256 input
/// immutability, trailing-page deletion, signature API, streaming save,
/// Unicode filenames, and real timing/RSS observations.
Future<void> main() async {
  final swTotal = Stopwatch()..start();
  await pdfrxInitialize();

  final workDir = await Directory.systemTemp.createTemp('pdf_karuvi_poc_');
  final inputDir = Directory(p.join(workDir.path, 'inputs'))..createSync();
  final outputDir = Directory(p.join(workDir.path, 'outputs'))..createSync();

  final results = <String>[];
  void record(String name, bool pass, String detail) {
    final tag = pass ? 'PASS' : 'FAIL';
    final line = '[$tag] $name — $detail';
    results.add(line);
    stdout.writeln(line);
  }

  double rssMb() => ProcessInfo.maxRss / (1024 * 1024);

  String sha256Of(String filePath) {
    return sha256.convert(File(filePath).readAsBytesSync()).toString();
  }

  Future<List<String>> readAllPageTexts(PdfDocument doc) async {
    final out = <String>[];
    for (final page in doc.pages) {
      final raw = await page.loadText();
      out.add((raw?.fullText ?? '').replaceAll(RegExp(r'\s+'), ' ').trim());
    }
    return out;
  }

  Future<int> saveStreaming(PdfDocument doc, String path) async {
    final file = File(path);
    final raf = await file.open(mode: FileMode.write);
    try {
      final written = await doc.saveTo((chunk, _) async {
        await raf.writeFrom(chunk);
        return chunk.length;
      });
      await raf.flush();
      return written;
    } finally {
      await raf.close();
    }
  }

  Future<void> generateSyntheticPdf(
    String path, {
    required String prefix,
    required int pages,
    pdf_gen.PdfPageFormat Function(int pageNum)? formatForPage,
  }) async {
    final builder = pw.Document();
    for (var i = 1; i <= pages; i++) {
      final fmt = formatForPage?.call(i) ?? pdf_gen.PdfPageFormat.a4;
      final token = '${prefix}_PAGE_${i.toString().padLeft(2, '0')}';
      builder.addPage(
        pw.Page(
          pageFormat: fmt,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(token, style: const pw.TextStyle(fontSize: 22)),
              pw.SizedBox(height: 12),
              pw.Text(
                'Size: ${fmt.width.round()}x${fmt.height.round()} pt',
                style: const pw.TextStyle(fontSize: 12),
              ),
              pw.SizedBox(height: 12),
              pw.Container(
                width: 120,
                height: 60,
                color: pdf_gen.PdfColors.red700,
              ),
            ],
          ),
        ),
      );
    }
    await File(path).writeAsBytes(await builder.save());
  }

  try {
    stdout.writeln('=== PDF Karuvi Phase 0A PoC ===');
    stdout.writeln('OS: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    stdout.writeln('Dart: ${Platform.version}');
    stdout.writeln('Initial RSS: ${rssMb().toStringAsFixed(1)} MB');
    stdout.writeln('Temp dir: ${workDir.path}\n');

    // Generate synthetic fixtures.
    final docAPath = p.join(inputDir.path, 'doc_a.pdf');
    final docBPath = p.join(inputDir.path, 'doc_b.pdf');
    final docTamilPath = p.join(inputDir.path, 'தமிழ்_ஆவணம்.pdf');
    final doc10Path = p.join(inputDir.path, 'bench_10.pdf');
    final doc100Path = p.join(inputDir.path, 'bench_100.pdf');
    final doc500Path = p.join(inputDir.path, 'bench_500.pdf');
    final corruptPath = p.join(inputDir.path, 'corrupt.pdf');

    // doc_a: 20 pages, mixed sizes (A4, Letter landscape, A3 portrait, A4 landscape).
    await generateSyntheticPdf(
      docAPath,
      prefix: 'DOC_A',
      pages: 20,
      formatForPage: (n) {
        if (n % 4 == 2) return pdf_gen.PdfPageFormat.letter.landscape;
        if (n % 4 == 3) return pdf_gen.PdfPageFormat.a3;
        if (n % 4 == 0) return pdf_gen.PdfPageFormat.a4.landscape;
        return pdf_gen.PdfPageFormat.a4;
      },
    );
    await generateSyntheticPdf(
      docBPath,
      prefix: 'DOC_B',
      pages: 5,
      formatForPage: (_) => pdf_gen.PdfPageFormat.letter,
    );
    await generateSyntheticPdf(docTamilPath, prefix: 'TAMIL', pages: 2);
    await generateSyntheticPdf(doc10Path, prefix: 'B10', pages: 10);
    await generateSyntheticPdf(doc100Path, prefix: 'B100', pages: 100);
    await generateSyntheticPdf(doc500Path, prefix: 'B500', pages: 500);
    await File(corruptPath).writeAsString('NOT A VALID PDF FILE %%corrupt');

    // Record original input checksums.
    final originalHashes = <String, String>{
      for (final f in [docAPath, docBPath, docTamilPath]) f: sha256Of(f),
    };

    // Synthetic images: JPG, EXIF-rotated JPG (orientation=6 / 90° CW), PNG (alpha), WebP.
    final landscapeImg = img.Image(width: 400, height: 200, numChannels: 4);
    img.fill(landscapeImg, color: img.ColorRgba8(179, 58, 58, 255));
    img.fillRect(
      landscapeImg,
      x1: 0,
      y1: 0,
      x2: 100,
      y2: 200,
      color: img.ColorRgba8(30, 80, 180, 255),
    );
    final jpgPath = p.join(inputDir.path, 'sample.jpg');
    await File(jpgPath).writeAsBytes(img.encodeJpg(landscapeImg, quality: 90));

    final exifSource = img.Image(width: 400, height: 200, numChannels: 3);
    img.fill(exifSource, color: img.ColorRgb8(40, 140, 80));
    exifSource.exif.imageIfd.orientation = 6; // 90° CW -> should bake to 200x400
    final exifJpgPath = p.join(inputDir.path, 'sample_exif90.jpg');
    await File(exifJpgPath).writeAsBytes(img.encodeJpg(exifSource, quality: 90));

    final pngImg = img.Image(width: 300, height: 300, numChannels: 4);
    img.fill(pngImg, color: img.ColorRgba8(0, 0, 0, 0));
    img.fillCircle(pngImg, x: 150, y: 150, radius: 100, color: img.ColorRgba8(179, 58, 58, 220));
    final pngPath = p.join(inputDir.path, 'sample_alpha.png');
    await File(pngPath).writeAsBytes(img.encodePng(pngImg));

    final webpPath = p.join(inputDir.path, 'sample.webp');
    await File(webpPath).writeAsBytes(img.encodeWebP(landscapeImg, quality: 85));

    // Open base docs for ops 1–6.
    final docA = await PdfDocument.openFile(docAPath);
    final docB = await PdfDocument.openFile(docBPath);

    record(
      'Fixture Load & Streaming Support',
      docA.pages.length == 20 && docB.pages.length == 5 && docA.supportsStreamingSave,
      'docA=${docA.pages.length}p, docB=${docB.pages.length}p, supportsStreamingSave=${docA.supportsStreamingSave}',
    );

    // ------------------------------------------------------------------
    // Signature count check via low-level PDFium bindings
    // ------------------------------------------------------------------
    int? sigCount;
    await docA.useNativeDocumentHandle((nativeDoc) {
      final lib = pdfium_dart.getPdfium();
      sigCount = lib.FPDF_GetSignatureCount(
        pdfium_dart.FPDF_DOCUMENT.fromAddress(nativeDoc),
      );
    });
    record(
      'Digital Signature Detection (FPDF_GetSignatureCount)',
      sigCount == 0,
      'sigCount=$sigCount on unsigned synthetic PDF',
    );

    // ------------------------------------------------------------------
    // 1. MERGE PDF (docA 20p + docB 5p -> 25p, mixed sizes, text intact)
    // ------------------------------------------------------------------
    final mergeOut = p.join(outputDir.path, '01_merged.pdf');
    final mergeDoc = await PdfDocument.createNew(sourceName: 'merged.pdf');
    mergeDoc.pages = [...docA.pages, ...docB.pages];
    final mergeBytesWritten = await saveStreaming(mergeDoc, mergeOut);
    await mergeDoc.dispose();

    final verifyMerge = await PdfDocument.openFile(mergeOut);
    final mergeTexts = await readAllPageTexts(verifyMerge);
    final mergeDimsOk =
        (verifyMerge.pages[0].width - 595.28).abs() < 2 &&
        (verifyMerge.pages[1].width - 792.0).abs() < 2 && // Letter landscape
        (verifyMerge.pages[2].width - 841.89).abs() < 2 && // A3 portrait
        (verifyMerge.pages[20].width - 612.0).abs() < 2; // Letter portrait from docB
    final mergePass =
        verifyMerge.pages.length == 25 &&
        mergeTexts[0].contains('DOC_A_PAGE_01') &&
        mergeTexts[19].contains('DOC_A_PAGE_20') &&
        mergeTexts[20].contains('DOC_B_PAGE_01') &&
        mergeTexts[24].contains('DOC_B_PAGE_05') &&
        mergeDimsOk;
    await verifyMerge.dispose();
    record(
      'Op 1: Merge PDF (streaming saveTo)',
      mergePass,
      '25p, mixed sizes preserved=$mergeDimsOk, bytes=$mergeBytesWritten',
    );

    // ------------------------------------------------------------------
    // 2. SPLIT PDF (every page, custom ranges "1-5,6-12,13-20", fixed=6, ZIP)
    // ------------------------------------------------------------------
    // 2a. Every page of docB (5 files)
    var splitEveryOk = true;
    for (var i = 0; i < docB.pages.length; i++) {
      final outPath = p.join(outputDir.path, '02a_split_p${i + 1}.pdf');
      final part = await PdfDocument.createNew(sourceName: 'part_${i + 1}.pdf');
      part.pages = [docB.pages[i]];
      await saveStreaming(part, outPath);
      await part.dispose();
      final check = await PdfDocument.openFile(outPath);
      final texts = await readAllPageTexts(check);
      if (check.pages.length != 1 || !texts[0].contains('DOC_B_PAGE_0${i + 1}')) {
        splitEveryOk = false;
      }
      await check.dispose();
    }

    // 2b. Custom ranges "1-5, 6-12, 13-20" on 20-page docA -> 3 PDFs + ZIP
    final ranges = [
      (start: 1, end: 5),
      (start: 6, end: 12),
      (start: 13, end: 20),
    ];
    final zipArchive = Archive();
    var splitRangeOk = true;
    final splitSizes = <int>[];
    for (var g = 0; g < ranges.length; g++) {
      final r = ranges[g];
      final partPath = p.join(outputDir.path, '02b_range_${r.start}-${r.end}.pdf');
      final part = await PdfDocument.createNew(sourceName: 'range_${g + 1}.pdf');
      part.pages = docA.pages.sublist(r.start - 1, r.end);
      await saveStreaming(part, partPath);
      await part.dispose();
      final check = await PdfDocument.openFile(partPath);
      splitSizes.add(check.pages.length);
      final texts = await readAllPageTexts(check);
      final expectedCount = r.end - r.start + 1;
      if (check.pages.length != expectedCount ||
          !texts.first.contains('DOC_A_PAGE_${r.start.toString().padLeft(2, '0')}') ||
          !texts.last.contains('DOC_A_PAGE_${r.end.toString().padLeft(2, '0')}')) {
        splitRangeOk = false;
      }
      await check.dispose();
      final partBytes = await File(partPath).readAsBytes();
      zipArchive.addFile(ArchiveFile(p.basename(partPath), partBytes.length, partBytes));
    }
    final zipBytes = ZipEncoder().encode(zipArchive);
    final decodedZip = ZipDecoder().decodeBytes(zipBytes);
    final splitZipOk = decodedZip.files.length == 3;

    // 2c. Fixed groups of 6 on 20-page docA -> [6, 6, 6, 2]
    final groupCounts = <int>[];
    for (var start = 0; start < docA.pages.length; start += 6) {
      final end = (start + 6).clamp(0, docA.pages.length);
      final partPath = p.join(outputDir.path, '02c_group_${start + 1}-$end.pdf');
      final part = await PdfDocument.createNew(sourceName: 'group.pdf');
      part.pages = docA.pages.sublist(start, end);
      await saveStreaming(part, partPath);
      await part.dispose();
      final check = await PdfDocument.openFile(partPath);
      groupCounts.add(check.pages.length);
      await check.dispose();
    }
    final splitFixedOk = groupCounts.join(',') == '6,6,6,2';
    record(
      'Op 2: Split PDF (all / ranges / fixed / ZIP)',
      splitEveryOk && splitRangeOk && splitZipOk && splitFixedOk,
      'every=$splitEveryOk, ranges=$splitSizes, fixed=$groupCounts, zipFiles=${decodedZip.files.length}',
    );

    // ------------------------------------------------------------------
    // 3. EXTRACT PAGES ("1, 3, 5-8" from docA -> 6 pages in order)
    // ------------------------------------------------------------------
    final extractIndices = [0, 2, 4, 5, 6, 7];
    final extractOut = p.join(outputDir.path, '03_extracted.pdf');
    final extractDoc = await PdfDocument.createNew(sourceName: 'extracted.pdf');
    extractDoc.pages = [for (final i in extractIndices) docA.pages[i]];
    await saveStreaming(extractDoc, extractOut);
    await extractDoc.dispose();
    final verifyExtract = await PdfDocument.openFile(extractOut);
    final extractTexts = await readAllPageTexts(verifyExtract);
    final extractPass =
        verifyExtract.pages.length == 6 &&
        extractTexts[0].contains('DOC_A_PAGE_01') &&
        extractTexts[1].contains('DOC_A_PAGE_03') &&
        extractTexts[2].contains('DOC_A_PAGE_05') &&
        extractTexts[5].contains('DOC_A_PAGE_08');
    await verifyExtract.dispose();
    record(
      'Op 3: Extract Pages ("1, 3, 5-8")',
      extractPass,
      '6 pages extracted in original ascending order with text intact',
    );

    // ------------------------------------------------------------------
    // 4. REMOVE PAGES (createNew AND in-place trailing page removal check!)
    // ------------------------------------------------------------------
    // 4a. Via createNew (remove pages 2 and 5 from docB -> keep [0, 2, 3])
    final removeOut = p.join(outputDir.path, '04a_removed_createnew.pdf');
    final removeDoc = await PdfDocument.createNew(sourceName: 'removed.pdf');
    removeDoc.pages = [docB.pages[0], docB.pages[2], docB.pages[3]];
    await saveStreaming(removeDoc, removeOut);
    await removeDoc.dispose();
    final verifyRemove = await PdfDocument.openFile(removeOut);
    final removeTexts = await readAllPageTexts(verifyRemove);
    final removeCreateNewOk =
        verifyRemove.pages.length == 3 &&
        removeTexts[0].contains('DOC_B_PAGE_01') &&
        removeTexts[1].contains('DOC_B_PAGE_03') &&
        removeTexts[2].contains('DOC_B_PAGE_04');
    await verifyRemove.dispose();

    // 4b. Test in-place trailing-page removal on a fresh copy of docB!
    final inplaceDoc = await PdfDocument.openFile(docBPath);
    inplaceDoc.pages = inplaceDoc.pages.sublist(0, 4); // drop ONLY last page (page 5)
    final inplaceOut = p.join(outputDir.path, '04b_removed_inplace_trailing.pdf');
    await saveStreaming(inplaceDoc, inplaceOut);
    await inplaceDoc.dispose();
    final verifyInplace = await PdfDocument.openFile(inplaceOut);
    final inplaceCount = verifyInplace.pages.length;
    await verifyInplace.dispose();
    record(
      'Op 4: Remove Pages (createNew)',
      removeCreateNewOk,
      '3 retained pages verified (in-place trailing-delete returned $inplaceCount/4 pages — ${inplaceCount == 4 ? "OK" : "BUG CONFIRMED: use createNew()"})',
    );

    // ------------------------------------------------------------------
    // 5. REORDER PAGES ([1,2,3,4,5] -> [5,2,4,1,3])
    // ------------------------------------------------------------------
    final perm = [4, 1, 3, 0, 2];
    final reorderOut = p.join(outputDir.path, '05_reordered.pdf');
    final reorderDoc = await PdfDocument.createNew(sourceName: 'reordered.pdf');
    reorderDoc.pages = [for (final idx in perm) docB.pages[idx]];
    await saveStreaming(reorderDoc, reorderOut);
    await reorderDoc.dispose();
    final verifyReorder = await PdfDocument.openFile(reorderOut);
    final reorderTexts = await readAllPageTexts(verifyReorder);
    final expectedOrder = ['05', '02', '04', '01', '03'];
    var reorderOk = verifyReorder.pages.length == 5;
    for (var i = 0; i < 5 && reorderOk; i++) {
      if (!reorderTexts[i].contains('DOC_B_PAGE_${expectedOrder[i]}')) reorderOk = false;
    }
    await verifyReorder.dispose();
    record(
      'Op 5: Reorder Pages',
      reorderOk,
      'order verified [5, 2, 4, 1, 3] with text intact',
    );

    // ------------------------------------------------------------------
    // 6. ROTATE PAGES (lossless, non-rasterized: 90, 180, 270, 0, 90)
    // ------------------------------------------------------------------
    final rotateOut = p.join(outputDir.path, '06_rotated.pdf');
    final rotateDoc = await PdfDocument.createNew(sourceName: 'rotated.pdf');
    rotateDoc.pages = [
      docB.pages[0].rotatedCW90(),
      docB.pages[1].rotatedBy(PdfPageRotation.clockwise180),
      docB.pages[2].rotatedBy(PdfPageRotation.clockwise270),
      docB.pages[3],
      docB.pages[4].rotatedCW90(),
    ];
    await saveStreaming(rotateDoc, rotateOut);
    await rotateDoc.dispose();
    final verifyRotate = await PdfDocument.openFile(rotateOut);
    final rotValues = verifyRotate.pages.map((pg) => pg.rotation.index * 90).toList();
    final rotTexts = await readAllPageTexts(verifyRotate);
    final rotOk =
        rotValues.join(',') == '90,180,270,0,90' &&
        rotTexts[0].contains('DOC_B_PAGE_01') &&
        rotTexts[1].contains('DOC_B_PAGE_02') &&
        rotTexts[2].contains('DOC_B_PAGE_03');
    await verifyRotate.dispose();
    record(
      'Op 6: Rotate Pages (non-destructive, NO rasterization)',
      rotOk,
      'rotations=$rotValues deg, extractable text preserved=true',
    );

    // ------------------------------------------------------------------
    // 7. IMAGE TO PDF (JPG, EXIF-90 JPG, PNG alpha, WebP; A4/A3/Letter/Orig, Fit/Fill)
    // ------------------------------------------------------------------
    final imgPdfDoc = pw.Document();
    final imgSpecs = [
      (path: jpgPath, fmt: pdf_gen.PdfPageFormat.a4, fit: pw.BoxFit.contain),
      (path: exifJpgPath, fmt: pdf_gen.PdfPageFormat.a3, fit: pw.BoxFit.cover),
      (path: pngPath, fmt: pdf_gen.PdfPageFormat.letter.landscape, fit: pw.BoxFit.contain),
      (path: webpPath, fmt: pdf_gen.PdfPageFormat.a4.landscape, fit: pw.BoxFit.contain),
    ];

    int? exifBakedW;
    int? exifBakedH;
    for (final spec in imgSpecs) {
      final rawBytes = await File(spec.path).readAsBytes();
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) throw StateError('Failed to decode ${spec.path}');
      final baked = img.bakeOrientation(decoded);
      if (spec.path == exifJpgPath) {
        exifBakedW = baked.width;
        exifBakedH = baked.height;
      }
      final pngBytes = img.encodePng(baked);
      final memImage = pw.MemoryImage(Uint8List.fromList(pngBytes));
      imgPdfDoc.addPage(
        pw.Page(
          pageFormat: spec.fmt,
          margin: const pw.EdgeInsets.all(24),
          build: (_) => pw.Center(
            child: pw.Image(memImage, fit: spec.fit),
          ),
        ),
      );
    }
    // Original-image-based page size (assumed 150 DPI for landscapeImg 400x200).
    final origW = landscapeImg.width * 72.0 / 150.0;
    final origH = landscapeImg.height * 72.0 / 150.0;
    final origMem = pw.MemoryImage(await File(jpgPath).readAsBytes());
    imgPdfDoc.addPage(
      pw.Page(
        pageFormat: pdf_gen.PdfPageFormat(origW, origH),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(origMem, fit: pw.BoxFit.fill),
      ),
    );
    final imgPdfOut = p.join(outputDir.path, '07_images_to_pdf.pdf');
    await File(imgPdfOut).writeAsBytes(await imgPdfDoc.save());

    final verifyImgPdf = await PdfDocument.openFile(imgPdfOut);
    final imgPdfOk =
        verifyImgPdf.pages.length == 5 &&
        (verifyImgPdf.pages[0].width - 595.28).abs() < 2 &&
        (verifyImgPdf.pages[1].width - 841.89).abs() < 2 &&
        (verifyImgPdf.pages[2].width - 792.0).abs() < 2 &&
        (verifyImgPdf.pages[3].width - 841.89).abs() < 2 &&
        (verifyImgPdf.pages[4].width - origW).abs() < 1 &&
        (verifyImgPdf.pages[4].height - origH).abs() < 1 &&
        exifBakedW == 200 &&
        exifBakedH == 400;
    await verifyImgPdf.dispose();
    record(
      'Op 7: Image to PDF (JPG/EXIF/PNG/WebP, A4/A3/Letter/Orig, Fit/Fill)',
      imgPdfOk,
      '5p generated, EXIF-90 baked=${exifBakedW}x$exifBakedH, orig=${origW.round()}x${origH.round()}pt',
    );

    // ------------------------------------------------------------------
    // 8. PDF TO IMAGE (72, 150, 300 DPI, PNG & JPEG, ZIP)
    // ------------------------------------------------------------------
    final dpiChecks = <String>[];
    var pdf2ImgOk = true;
    final imgZip = Archive();
    final page0 = docA.pages[0]; // A4 portrait: 595.28 x 841.89 pt
    for (final dpi in [72, 150, 300]) {
      final targetW = (page0.width * dpi / 72.0).round();
      final targetH = (page0.height * dpi / 72.0).round();
      final rendered = await page0.render(
        fullWidth: targetW.toDouble(),
        fullHeight: targetH.toDouble(),
        backgroundColor: 0xFFFFFFFF,
      );
      if (rendered == null) {
        pdf2ImgOk = false;
        continue;
      }
      final converted = img.Image.fromBytes(
        width: rendered.width,
        height: rendered.height,
        bytes: rendered.pixels.buffer,
        bytesOffset: rendered.pixels.offsetInBytes,
        numChannels: 4,
        order: img.ChannelOrder.bgra,
      );
      final isPng = dpi != 150;
      final ext = isPng ? 'png' : 'jpg';
      final encoded = isPng
          ? img.encodePng(converted)
          : img.encodeJpg(converted, quality: 92);
      final fname = 'doc_a_page_001_${dpi}dpi.$ext';
      final outPath = p.join(outputDir.path, fname);
      await File(outPath).writeAsBytes(encoded);
      rendered.dispose();

      final checkDecoded = img.decodeImage(encoded);
      if (checkDecoded == null ||
          (checkDecoded.width - targetW).abs() > 2 ||
          (checkDecoded.height - targetH).abs() > 2) {
        pdf2ImgOk = false;
      }
      dpiChecks.add('${dpi}dpi=${checkDecoded?.width}x${checkDecoded?.height} ($ext, ${encoded.length}B)');
      imgZip.addFile(ArchiveFile(fname, encoded.length, encoded));
    }
    final imgZipBytes = ZipEncoder().encode(imgZip);
    final imgZipOk = ZipDecoder().decodeBytes(imgZipBytes).files.length == 3;
    record(
      'Op 8: PDF to Image (72/150/300 DPI, PNG/JPEG, ZIP)',
      pdf2ImgOk && imgZipOk,
      dpiChecks.join('; '),
    );

    // ------------------------------------------------------------------
    // Edge Cases: Tamil filename & corrupt PDF
    // ------------------------------------------------------------------
    final tamilDoc = await PdfDocument.openFile(docTamilPath);
    final tamilOut = p.join(outputDir.path, 'தமிழ்_வெளியீடு.pdf');
    final tamilCopy = await PdfDocument.createNew(sourceName: 'தமிழ்.pdf');
    tamilCopy.pages = [...tamilDoc.pages];
    await saveStreaming(tamilCopy, tamilOut);
    await tamilCopy.dispose();
    await tamilDoc.dispose();
    final tamilVerify = await PdfDocument.openFile(tamilOut);
    final tamilOk = tamilVerify.pages.length == 2;
    await tamilVerify.dispose();
    record('Edge Case: Unicode Tamil Filename', tamilOk, 'open & save தமிழ்_வெளியீடு.pdf -> 2p');

    var corruptCaught = false;
    try {
      await PdfDocument.openFile(corruptPath);
    } catch (_) {
      corruptCaught = true;
    }
    record('Edge Case: Corrupt PDF Rejected Gracefully', corruptCaught, 'exception caught=$corruptCaught');

    // ------------------------------------------------------------------
    // Close base docs & verify original SHA-256 unchanged
    // ------------------------------------------------------------------
    await docA.dispose();
    await docB.dispose();

    var hashesUnchanged = true;
    for (final entry in originalHashes.entries) {
      if (sha256Of(entry.key) != entry.value) {
        hashesUnchanged = false;
      }
    }
    record(
      'Safety: Original Input Files Unchanged (SHA-256)',
      hashesUnchanged,
      '${originalHashes.length} input files verified identical',
    );

    // ------------------------------------------------------------------
    // Real Benchmark Observations (10 / 100 / 500 pages, debug/JIT Dart VM)
    // ------------------------------------------------------------------
    stdout.writeln('\n=== Synthetic Benchmark (Dart VM JIT, Linux x64) ===');
    for (final entry in [
      (label: '10p', path: doc10Path, expected: 10),
      (label: '100p', path: doc100Path, expected: 100),
      (label: '500p', path: doc500Path, expected: 500),
    ]) {
      final swOpen = Stopwatch()..start();
      final d = await PdfDocument.openFile(entry.path);
      swOpen.stop();

      final swOp = Stopwatch()..start();
      final out = await PdfDocument.createNew(sourceName: 'bench_out.pdf');
      // Reverse order + rotate page 0 by 90° CW
      final rev = d.pages.reversed.toList();
      rev[0] = rev[0].rotatedCW90();
      out.pages = rev;
      final benchOutPath = p.join(outputDir.path, 'bench_out_${entry.label}.pdf');
      final bytes = await saveStreaming(out, benchOutPath);
      swOp.stop();

      await out.dispose();
      await d.dispose();

      final check = await PdfDocument.openFile(benchOutPath);
      final ok = check.pages.length == entry.expected;
      await check.dispose();
      stdout.writeln(
        '  ${entry.label}: open=${swOpen.elapsedMilliseconds}ms, reverse+rotate+save=${swOp.elapsedMilliseconds}ms, outBytes=$bytes, verified=$ok, maxRSS=${rssMb().toStringAsFixed(1)}MB',
      );
    }

    swTotal.stop();
    stdout.writeln('\nTotal PoC runtime: ${swTotal.elapsedMilliseconds} ms');
    stdout.writeln('Peak RSS: ${rssMb().toStringAsFixed(1)} MB');

    final failed = results.where((r) => r.startsWith('[FAIL]')).length;
    stdout.writeln('Summary: ${results.length - failed}/${results.length} checks PASSED');
    if (failed > 0) exitCode = 1;
  } finally {
    if (await workDir.exists()) {
      await workDir.delete(recursive: true);
    }
    stdout.writeln('Temp cleanup verified (exists=${await workDir.exists()})');
  }
}

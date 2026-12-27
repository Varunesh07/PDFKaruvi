import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart' as pdf_gen;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx_engine/pdfrx_engine.dart';

/// Measures real wall-clock timings for 10, 100, and 500-page synthetic PDFs
/// plus a 50-page image-heavy PDF on the host Dart VM.
/// NOTE: These are Dart VM JIT timings on Linux x64, NOT AOT Windows/Android benchmarks.
Future<void> main() async {
  await pdfrxInitialize();
  final dir = await Directory.systemTemp.createTemp('pdf_karuvi_bench_');
  try {
    stdout.writeln('OS: ${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
    stdout.writeln('Dart: ${Platform.version}');
    stdout.writeln('Mode: Dart VM JIT (NOT Windows/Android release AOT)\n');

    Future<void> makeTextPdf(String path, int pages) async {
      final d = pw.Document();
      for (var i = 1; i <= pages; i++) {
        d.addPage(
          pw.Page(
            pageFormat: pdf_gen.PdfPageFormat.a4,
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('PAGE $i / $pages', style: const pw.TextStyle(fontSize: 20)),
                pw.SizedBox(height: 8),
                pw.Text('Synthetic benchmark text line for structural preservation testing.'),
                pw.SizedBox(height: 12),
                pw.Container(width: 180, height: 32, color: pdf_gen.PdfColors.red700),
              ],
            ),
          ),
        );
      }
      await File(path).writeAsBytes(await d.save());
    }

    Future<void> makeImageHeavyPdf(String path, int pages) async {
      final photo = img.Image(width: 640, height: 480, numChannels: 3);
      for (var y = 0; y < 480; y++) {
        for (var x = 0; x < 640; x++) {
          photo.setPixelRgb(x, y, (x * 255) ~/ 640, (y * 255) ~/ 480, ((x ^ y) * 255) ~/ 640);
        }
      }
      final jpg = img.encodeJpg(photo, quality: 82);
      final mem = pw.MemoryImage(jpg);
      final d = pw.Document();
      for (var i = 1; i <= pages; i++) {
        d.addPage(
          pw.Page(
            pageFormat: pdf_gen.PdfPageFormat.a4,
            build: (_) => pw.Center(child: pw.Image(mem, fit: pw.BoxFit.contain)),
          ),
        );
      }
      await File(path).writeAsBytes(await d.save());
    }

    final cases = [
      (label: '10p text+vector', path: p.join(dir.path, 't10.pdf'), pages: 10, imageHeavy: false),
      (label: '100p text+vector', path: p.join(dir.path, 't100.pdf'), pages: 100, imageHeavy: false),
      (label: '500p text+vector', path: p.join(dir.path, 't500.pdf'), pages: 500, imageHeavy: false),
      (label: '50p image-heavy (640x480 JPG)', path: p.join(dir.path, 'img50.pdf'), pages: 50, imageHeavy: true),
    ];

    for (final c in cases) {
      if (c.imageHeavy) {
        await makeImageHeavyPdf(c.path, c.pages);
      } else {
        await makeTextPdf(c.path, c.pages);
      }
      final inBytes = await File(c.path).length();

      final swOpen = Stopwatch()..start();
      final src = await PdfDocument.openFile(c.path);
      swOpen.stop();

      // Structural reorder (reverse) + rotate page 0 by 90° CW via createNew()
      final swExport = Stopwatch()..start();
      final dest = await PdfDocument.createNew(sourceName: 'out.pdf');
      final rev = src.pages.reversed.toList();
      rev[0] = rev[0].rotatedCW90();
      dest.pages = rev;
      final outPath = '${c.path}.out.pdf';
      final raf = await File(outPath).open(mode: FileMode.write);
      int outBytes;
      try {
        outBytes = await dest.saveTo((chunk, _) async {
          await raf.writeFrom(chunk);
          return chunk.length;
        });
        await raf.flush();
      } finally {
        await raf.close();
      }
      swExport.stop();
      await dest.dispose();

      // Verify output page count
      final verify = await PdfDocument.openFile(outPath);
      final ok = verify.pages.length == c.pages;
      await verify.dispose();

      // Render 1 page at 150 DPI to measure render time
      final swRender = Stopwatch()..start();
      final pg = src.pages.first;
      final rendered = await pg.render(
        fullWidth: (pg.width * 150 / 72).roundToDouble(),
        fullHeight: (pg.height * 150 / 72).roundToDouble(),
        backgroundColor: 0xFFFFFFFF,
      );
      rendered?.dispose();
      swRender.stop();
      await src.dispose();

      stdout.writeln(
        '${c.label}: in=${inBytes}B, out=${outBytes}B, open=${swOpen.elapsedMilliseconds}ms, '
        'createNew+rev+rot+save=${swExport.elapsedMilliseconds}ms, render1p@150dpi=${swRender.elapsedMilliseconds}ms, '
        'verified=$ok',
      );
    }
  } finally {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

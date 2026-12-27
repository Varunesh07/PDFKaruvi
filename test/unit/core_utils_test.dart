import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_karuvi/core/errors/app_failure.dart';
import 'package:pdf_karuvi/core/models/pdf_models.dart';
import 'package:pdf_karuvi/core/services/thumbnail_cache_service.dart';
import 'package:pdf_karuvi/core/utils/formatters.dart';
import 'package:pdf_karuvi/core/utils/image_layout_math.dart';
import 'package:pdf_karuvi/core/utils/output_naming_service.dart';
import 'package:pdf_karuvi/core/utils/page_range_parser.dart';

void main() {
  group('PageRangeParser', () {
    test('parses single, range, and mixed selections preserving order', () {
      expect(PageRangeParser.parseSelection('1, 3, 5-8', maxPage: 10), [
        1,
        3,
        5,
        6,
        7,
        8,
      ]);
      expect(PageRangeParser.parseSelection('8, 2-4, 3, 1', maxPage: 10), [
        1,
        2,
        3,
        4,
        8,
      ]);
    });

    test('parses custom split ranges preserving user order', () {
      final ranges = PageRangeParser.parseRanges(
        '1-5, 6-12, 13-20',
        maxPage: 20,
      );
      expect(ranges, [
        const PageRange(1, 5),
        const PageRange(6, 12),
        const PageRange(13, 20),
      ]);
      expect(ranges.map((r) => r.count).toList(), [5, 7, 8]);
    });

    test('rejects invalid page ranges', () {
      for (final bad in ['', '   ', '0', '-2', '5-2', '11', '1, , 3', '1,', 'abc']) {
        expect(
          () => PageRangeParser.parseRanges(bad, maxPage: 10),
          throwsA(isA<InvalidPageRangeFailure>()),
          reason: 'Expected "$bad" to fail validation',
        );
      }
      expect(PageRangeParser.validate('1-5', maxPage: 10), isNull);
      expect(PageRangeParser.validate('1-11', maxPage: 10), isNotNull);
    });

    test('formats sorted page lists back to compact syntax', () {
      expect(PageRangeParser.formatPages([1, 2, 3, 5, 7, 8, 10]), '1-3, 5, 7-8, 10');
      expect(PageRangeParser.formatPages(const []), '');
    });

    test('builds split groups for all three modes', () {
      final every = PageRangeParser.buildSplitGroups(
        mode: SplitMode.everyPage,
        baseFileName: 'notes.pdf',
        totalPages: 3,
      );
      expect(every.length, 3);
      expect(every.first.suggestedFileName, 'notes_page_001.pdf');

      final custom = PageRangeParser.buildSplitGroups(
        mode: SplitMode.customRanges,
        baseFileName: 'book.pdf',
        totalPages: 20,
        customRanges: '1-5, 6-12, 13-20',
      );
      expect(custom.length, 3);
      expect(custom.map((g) => g.oneBasedPages.length).toList(), [5, 7, 8]);

      final fixed = PageRangeParser.buildSplitGroups(
        mode: SplitMode.fixedGroups,
        baseFileName: 'deck.pdf',
        totalPages: 10,
        groupSize: 3,
      );
      expect(fixed.map((g) => g.oneBasedPages.length).toList(), [3, 3, 3, 1]);
    });
  });

  group('OutputNamingService', () {
    test('preserves Tamil Unicode and sanitizes illegal Windows chars', () {
      expect(
        OutputNamingService.mergeOutputName('தமிழ்_ஆவணம்.pdf'),
        'தமிழ்_ஆவணம்_merged.pdf',
      );
      expect(
        OutputNamingService.sanitizeFileName('bad:name*?<>|.pdf'),
        'bad_name_____.pdf',
      );
      expect(
        OutputNamingService.sanitizeBaseName('CON'),
        'CON_file',
      );
    });

    test('generates predictable image names and deduplicates collisions', () {
      expect(
        OutputNamingService.renderedImageName(
          baseFileName: 'document.pdf',
          oneBasedPage: 1,
          totalPages: 12,
          extension: 'png',
        ),
        'document_page_001.png',
      );
      expect(
        OutputNamingService.renderedImageName(
          baseFileName: 'big.pdf',
          oneBasedPage: 4,
          totalPages: 1200,
          extension: 'jpg',
        ),
        'big_page_0004.jpg',
      );
      expect(
        OutputNamingService.deduplicateNames(['a.pdf', 'a.pdf', 'A.pdf']),
        ['a.pdf', 'a_2.pdf', 'A_3.pdf'],
      );
    });
  });

  group('ImageLayoutMath', () {
    test('resolves page sizes and orientations accurately', () {
      final a4AutoLand = ImageLayoutMath.resolvePageSize(
        imageWidthPx: 1200,
        imageHeightPx: 600,
        pageSize: TargetPageSize.a4,
        orientation: PageOrientationMode.auto,
      );
      expect(a4AutoLand.widthPt > a4AutoLand.heightPt, isTrue);

      final orig = ImageLayoutMath.resolvePageSize(
        imageWidthPx: 600,
        imageHeightPx: 300,
        pageSize: TargetPageSize.original,
        orientation: PageOrientationMode.auto,
        assumedDpi: 150,
      );
      expect(orig.widthPt, closeTo(288, 0.1));
      expect(orig.heightPt, closeTo(144, 0.1));
    });

    test('preserves aspect ratio for fit and fill modes', () {
      final fit = ImageLayoutMath.computePlacement(
        imageWidth: 400,
        imageHeight: 200,
        boxWidth: 200,
        boxHeight: 200,
        fitMode: ImageFitMode.fit,
      );
      expect(fit.width, closeTo(200, 0.01));
      expect(fit.height, closeTo(100, 0.01));
      expect(fit.y, closeTo(50, 0.01));

      final fill = ImageLayoutMath.computePlacement(
        imageWidth: 400,
        imageHeight: 200,
        boxWidth: 200,
        boxHeight: 200,
        fitMode: ImageFitMode.fill,
      );
      expect(fill.width, closeTo(400, 0.01));
      expect(fill.height, closeTo(200, 0.01));
      expect(fill.x, closeTo(-100, 0.01));
    });

    test('computes DPI pixel dimensions and clamps extreme edges', () {
      final normal = ImageLayoutMath.computeRenderPixels(
        pageWidthPt: 595.28,
        pageHeightPt: 841.89,
        dpi: 150,
      );
      expect(normal.widthPx, 1240);
      expect(normal.heightPx, 1754);
      expect(normal.clamped, isFalse);

      final huge = ImageLayoutMath.computeRenderPixels(
        pageWidthPt: 5000,
        pageHeightPt: 3000,
        dpi: 300,
        maxEdgePx: 4000,
      );
      expect(huge.clamped, isTrue);
      expect(huge.widthPx, 4000);
    });
  });

  group('ThumbnailCacheService', () {
    test('evicts least-recently-used entries when entry or byte cap hit', () {
      final cache = ThumbnailCacheService(maxEntries: 2, maxBytes: 100);
      cache.put('a', Uint8List(30));
      cache.put('b', Uint8List(30));
      // Touch 'a' so 'b' becomes LRU
      expect(cache.get('a'), isNotNull);
      cache.put('c', Uint8List(30));
      expect(cache.get('b'), isNull);
      expect(cache.get('a'), isNotNull);
      expect(cache.get('c'), isNotNull);
      cache.evictDocument('missing');
      cache.clear();
      expect(cache.entryCount, 0);
      expect(cache.totalBytes, 0);
    });
  });

  group('Rotation & Formatters', () {
    test('normalizes negative and wrapped quarter turns', () {
      expect(normalizeQuarterTurns(-1), 3);
      expect(normalizeQuarterTurns(4), 0);
      expect(normalizeQuarterTurns(5), 1);
      expect(normalizeQuarterTurns(-2), 2);
    });

    test('formats sizes and durations cleanly', () {
      expect(formatFileSize(512), '512 B');
      expect(formatFileSize(2048), '2.0 KB');
      expect(formatFileSize(5 * 1024 * 1024), '5.0 MB');
      expect(formatElapsed(const Duration(milliseconds: 420)), '420 ms');
      expect(formatElapsed(const Duration(milliseconds: 2450)), '2.5 s');
    });

    test('maps generic exceptions to typed AppFailure', () {
      expect(
        mapToAppFailure(Exception('No space left on device')),
        isA<InsufficientStorageFailure>(),
      );
      expect(
        mapToAppFailure(Exception('Operation cancelled')),
        isA<OperationCancelledFailure>(),
      );
    });
  });
}

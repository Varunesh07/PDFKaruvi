import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import 'output_naming_service.dart';

/// Parsed contiguous 1-based inclusive page range.
final class PageRange {
  const PageRange(this.start, this.end);

  final int start;
  final int end;

  int get count => end - start + 1;

  List<int> expand() => [for (var i = start; i <= end; i++) i];

  @override
  String toString() => start == end ? '$start' : '$start-$end';

  @override
  bool operator ==(Object other) =>
      other is PageRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// Parses and validates user-supplied page range strings such as:
/// - Extract selection: `"1, 3, 5-8"`
/// - Split groups: `"1-5, 6-12, 13-20"`
class PageRangeParser {
  const PageRangeParser._();

  static final RegExp _tokenPattern = RegExp(r'^(\d+)(?:\s*-\s*(\d+))?$');

  /// Parses raw comma-separated ranges into contiguous [PageRange] entries.
  /// Throws [InvalidPageRangeFailure] with a clear message on invalid input.
  static List<PageRange> parseRanges(String input, {required int maxPage}) {
    if (maxPage < 1) {
      throw const InvalidPageRangeFailure('The document has no pages.');
    }
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const InvalidPageRangeFailure('Enter a page range such as 1-3, 5.');
    }
    final parts = trimmed.split(',');
    final ranges = <PageRange>[];
    for (final rawPart in parts) {
      final part = rawPart.trim();
      if (part.isEmpty) {
        throw const InvalidPageRangeFailure(
          'Remove empty items or trailing commas from the page range.',
        );
      }
      final match = _tokenPattern.firstMatch(part);
      if (match == null) {
        throw InvalidPageRangeFailure('Invalid page range entry: "$part".');
      }
      final start = int.tryParse(match.group(1)!);
      final endText = match.group(2);
      final end = endText == null ? start : int.tryParse(endText);
      if (start == null || end == null) {
        throw InvalidPageRangeFailure('Page number is too large: "$part".');
      }
      if (start < 1 || end < 1) {
        throw InvalidPageRangeFailure(
          'Page numbers must start at 1 (got "$part").',
        );
      }
      if (start > maxPage || end > maxPage) {
        throw InvalidPageRangeFailure(
          'Page number in "$part" exceeds total page count ($maxPage).',
        );
      }
      if (start > end) {
        throw InvalidPageRangeFailure(
          'Start page cannot be greater than end page in "$part".',
        );
      }
      ranges.add(PageRange(start, end));
    }
    return ranges;
  }

  /// Parses selection input such as `"1, 3, 5-8"` into sorted, deduplicated
  /// 1-based page numbers preserving original document order.
  static List<int> parseSelection(String input, {required int maxPage}) {
    final ranges = parseRanges(input, maxPage: maxPage);
    final set = <int>{};
    for (final r in ranges) {
      for (var p = r.start; p <= r.end; p++) {
        set.add(p);
      }
    }
    final list = set.toList()..sort();
    return list;
  }

  /// Non-throwing validation helper returning an error string or `null`.
  static String? validate(String input, {required int maxPage}) {
    try {
      parseRanges(input, maxPage: maxPage);
      return null;
    } on InvalidPageRangeFailure catch (e) {
      return e.message;
    }
  }

  /// Formats sorted 1-based page numbers back into compact range syntax.
  static String formatPages(Iterable<int> oneBasedPages) {
    final sorted = oneBasedPages.toSet().toList()..sort();
    if (sorted.isEmpty) return '';
    final tokens = <String>[];
    var start = sorted.first;
    var prev = start;
    for (final p in sorted.skip(1)) {
      if (p == prev + 1) {
        prev = p;
      } else {
        tokens.add(start == prev ? '$start' : '$start-$prev');
        start = prev = p;
      }
    }
    tokens.add(start == prev ? '$start' : '$start-$prev');
    return tokens.join(', ');
  }

  /// Builds [SplitGroup] definitions for all three Split PDF modes.
  static List<SplitGroup> buildSplitGroups({
    required SplitMode mode,
    required String baseFileName,
    required int totalPages,
    String customRanges = '',
    int groupSize = 1,
  }) {
    if (totalPages < 1) {
      throw const InvalidPageRangeFailure('The document has no pages.');
    }
    final base = OutputNamingService.stripExtension(baseFileName);
    switch (mode) {
      case SplitMode.everyPage:
        final width = OutputNamingService.padWidth(totalPages);
        return [
          for (var i = 1; i <= totalPages; i++)
            SplitGroup(
              label: 'Page $i',
              oneBasedPages: [i],
              suggestedFileName:
                  OutputNamingService.sanitizeFileName(
                    '${base}_page_${i.toString().padLeft(width, '0')}.pdf',
                  ),
            ),
        ];
      case SplitMode.customRanges:
        final ranges = parseRanges(customRanges, maxPage: totalPages);
        final width = OutputNamingService.padWidth(ranges.length, minDigits: 2);
        return [
          for (var i = 0; i < ranges.length; i++)
            SplitGroup(
              label: 'Part ${i + 1} (${ranges[i]})',
              oneBasedPages: ranges[i].expand(),
              suggestedFileName:
                  OutputNamingService.sanitizeFileName(
                    '${base}_part_${(i + 1).toString().padLeft(width, '0')}_pages_${ranges[i]}.pdf',
                  ),
            ),
        ];
      case SplitMode.fixedGroups:
        if (groupSize < 1) {
          throw const InvalidPageRangeFailure(
            'Group size must be at least 1 page.',
          );
        }
        final groups = <SplitGroup>[];
        final totalGroups = (totalPages + groupSize - 1) ~/ groupSize;
        final width = OutputNamingService.padWidth(totalGroups, minDigits: 2);
        var idx = 1;
        for (var start = 1; start <= totalPages; start += groupSize) {
          final end = (start + groupSize - 1).clamp(1, totalPages);
          final rangeLabel = start == end ? '$start' : '$start-$end';
          groups.add(
            SplitGroup(
              label: 'Group $idx ($rangeLabel)',
              oneBasedPages: [for (var p = start; p <= end; p++) p],
              suggestedFileName:
                  OutputNamingService.sanitizeFileName(
                    '${base}_group_${idx.toString().padLeft(width, '0')}_pages_$rangeLabel.pdf',
                  ),
            ),
          );
          idx++;
        }
        return groups;
    }
  }
}

import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';

/// Packages multiple generated files into a ZIP archive without keeping all
/// outputs duplicated in RAM simultaneously.
class ZipArchiveService {
  const ZipArchiveService();

  Future<int> createZip({
    required List<String> filePaths,
    required String outputZipPath,
    void Function(ExportProgress progress)? onProgress,
    CancellationToken? cancelToken,
  }) async {
    final encoder = ZipFileEncoder();
    try {
      encoder.create(outputZipPath);
      final total = filePaths.length;
      for (var i = 0; i < total; i++) {
        if (cancelToken?.isCancelled ?? false) {
          throw const OperationCancelledFailure();
        }
        final file = File(filePaths[i]);
        final name = p.basename(file.path);
        await encoder.addFile(file, name);
        onProgress?.call(
          ExportProgress(
            stage: 'Adding $name to ZIP',
            completed: i + 1,
            total: total,
          ),
        );
      }
      await encoder.close();
      final outFile = File(outputZipPath);
      if (!await outFile.exists()) {
        throw const OutputValidationFailure('ZIP archive was not created.');
      }
      return await outFile.length();
    } catch (e) {
      try {
        await encoder.close();
      } catch (_) {}
      final partial = File(outputZipPath);
      if (await partial.exists()) {
        try {
          await partial.delete();
        } catch (_) {}
      }
      throw mapToAppFailure(e);
    }
  }
}

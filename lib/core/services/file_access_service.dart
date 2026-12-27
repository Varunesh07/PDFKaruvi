import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../errors/app_failure.dart';
import '../utils/output_naming_service.dart';
import 'temp_file_manager.dart';

/// Handles platform-agnostic file picking (including streaming Android
/// `content://` URIs into temp files), safe staging writes, input overwrite
/// protection, opening output files, Windows Explorer reveal, and Android
/// share-sheet integration.
class FileAccessService {
  FileAccessService({TempFileManager? tempFileManager})
    : _temp = tempFileManager ?? TempFileManager();

  final TempFileManager _temp;

  /// Picks one or more PDF files using the native Windows dialog or Android SAF.
  /// On Android when a `content://` URI has no direct disk path, the file is
  /// streamed into a job-scoped temp directory so PDFium FFI can access it.
  Future<List<String>> pickPdfFiles({bool allowMultiple = true}) async {
    return _pickWithExtensions(
      extensions: const ['pdf'],
      allowMultiple: allowMultiple,
    );
  }

  /// Picks one or more supported image files (JPG, JPEG, PNG, WebP).
  Future<List<String>> pickImageFiles({bool allowMultiple = true}) async {
    return _pickWithExtensions(
      extensions: const ['jpg', 'jpeg', 'png', 'webp'],
      allowMultiple: allowMultiple,
    );
  }

  Future<List<String>> _pickWithExtensions({
    required List<String> extensions,
    required bool allowMultiple,
  }) async {
    final List<PlatformFile> files;
    if (allowMultiple) {
      files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
      );
    } else {
      final single = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: extensions,
      );
      files = single == null ? const [] : [single];
    }
    if (files.isEmpty) return const [];

    final resolvedPaths = <String>[];
    Directory? contentCacheDir;
    for (final pf in files) {
      final localPath = pf.path;
      if (localPath != null && localPath.isNotEmpty) {
        resolvedPaths.add(localPath);
        continue;
      }
      // Android SAF content:// URI — stream-copy into scoped temp file.
      contentCacheDir ??= await _temp.createJobDir(tag: 'input');
      final safeName = OutputNamingService.sanitizeFileName(pf.name);
      final target = File(p.join(contentCacheDir.path, safeName));
      final sink = target.openWrite();
      try {
        await for (final chunk in pf.readAsByteStream()) {
          sink.add(chunk);
        }
        await sink.flush();
        resolvedPaths.add(target.path);
      } catch (e) {
        if (await target.exists()) {
          try {
            await target.delete();
          } catch (_) {}
        }
        throw mapToAppFailure(e);
      } finally {
        await sink.close();
      }
    }
    return resolvedPaths;
  }

  /// Picks a target output directory path when supported (Windows/desktop),
  /// or returns a safe app-owned export folder on Android when SAF returns a
  /// content tree URI. Returns null if the user cancels.
  Future<String?> pickOutputDirectory() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Select output folder',
    );
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      return uri.toFilePath();
    }
    // Android SAF tree URI: export batch files to app-scoped external storage
    // so users can immediately open or share them via share_plus (or choose ZIP).
    final fallback = await getDefaultExportDirectory();
    return fallback.path;
  }

  /// Streams a validated [stagingPath] to a user-selected save location via
  /// `FilePicker.saveFileFromStream` (works on both Windows and Android SAF),
  /// or writes directly into [preferredDirectory] if provided.
  /// Returns the saved path/URI string, or `null` if cancelled.
  Future<String?> saveStagedViaPicker({
    required String stagingPath,
    required String suggestedName,
    required String extension,
    required String mimeType,
    String? initialDirectory,
  }) async {
    final stagingFile = File(stagingPath);
    if (!await stagingFile.exists() || await stagingFile.length() == 0) {
      throw const OutputValidationFailure('Staging output file is missing or empty.');
    }
    final cleanExt = extension.startsWith('.') ? extension.substring(1) : extension;
    final safeName = suggestedName.toLowerCase().endsWith('.$cleanExt'.toLowerCase())
        ? suggestedName
        : '$suggestedName.$cleanExt';

    if (FilePicker.supportsSaveFileFromStream) {
      final stream = stagingFile.openRead().map(
        (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
      );
      final uri = await FilePicker.saveFileFromStream(
        fileName: safeName,
        data: stream,
        mimeType: mimeType,
        dialogTitle: 'Save output file',
        initialDirectory: initialDirectory,
        windowsOptions: WindowsOptions(saveExtensions: [cleanExt]),
        linuxOptions: LinuxOptions(saveExtensions: [cleanExt]),
      );
      if (uri == null) return null;
      return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
    }

    final bytes = await stagingFile.readAsBytes();
    final uri = await FilePicker.saveFile(
      fileName: safeName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: 'Save output file',
      initialDirectory: initialDirectory,
      windowsOptions: WindowsOptions(saveExtensions: [cleanExt]),
      linuxOptions: LinuxOptions(saveExtensions: [cleanExt]),
    );
    if (uri == null) return null;
    return uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
  }

  /// Returns a sensible default output directory when none is configured.
  Future<Directory> getDefaultExportDirectory() async {
    if (!kIsWeb && Platform.isWindows) {
      final downloads = await getDownloadsDirectory();
      if (downloads != null && await downloads.exists()) {
        return downloads;
      }
      return getApplicationDocumentsDirectory();
    }
    if (!kIsWeb && Platform.isAndroid) {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final out = Directory(p.join(ext.path, 'PDFKaruvi'));
        if (!await out.exists()) await out.create(recursive: true);
        return out;
      }
    }
    return getApplicationDocumentsDirectory();
  }

  /// Verifies [targetPath] does not collide with any currently open input path.
  void ensureNotOverwritingInput({
    required String targetPath,
    required Iterable<String> inputPaths,
  }) {
    final normalizedTarget = _canonical(targetPath);
    for (final input in inputPaths) {
      if (_canonical(input) == normalizedTarget) {
        throw const OverwriteInputBlockedFailure();
      }
    }
  }

  /// Writes output via a same-directory staging file before replacing [targetPath].
  Future<void> publishStagedFile({
    required String stagingPath,
    required String targetPath,
    required Iterable<String> openInputPaths,
  }) async {
    ensureNotOverwritingInput(
      targetPath: targetPath,
      inputPaths: openInputPaths,
    );
    final staging = File(stagingPath);
    if (!await staging.exists() || await staging.length() == 0) {
      throw const OutputValidationFailure('Staging output file is missing or empty.');
    }

    final target = File(targetPath);
    await target.parent.create(recursive: true);
    final sameDirStaging = File(
      p.join(
        target.parent.path,
        '.pdf_karuvi_tmp_${DateTime.now().microsecondsSinceEpoch}${p.extension(targetPath)}',
      ),
    );
    try {
      await staging.copy(sameDirStaging.path);
      if (await target.exists()) {
        await target.delete();
      }
      await sameDirStaging.rename(target.path);
    } catch (e) {
      if (await sameDirStaging.exists()) {
        try {
          await sameDirStaging.delete();
        } catch (_) {}
      }
      throw mapToAppFailure(e);
    }
  }

  /// Checks whether a file already exists at [targetPath].
  Future<bool> fileExists(String targetPath) => File(targetPath).exists();

  /// Returns paths from [targets] that already exist on disk.
  Future<List<String>> findExistingFiles(Iterable<String> targets) async {
    final existing = <String>[];
    for (final path in targets) {
      if (await File(path).exists()) {
        existing.add(path);
      }
    }
    return existing;
  }

  /// Opens an exported file using the system default handler.
  Future<bool> openFile(String path) async {
    try {
      final result = await OpenFilex.open(path);
      return result.type == ResultType.done;
    } catch (_) {
      return false;
    }
  }

  /// Reveals an exported file inside Windows File Explorer (no-op elsewhere).
  Future<bool> openContainingFolder(String filePath) async {
    try {
      if (Platform.isWindows) {
        await Process.run('explorer.exe', ['/select,', filePath]);
        return true;
      }
      if (Platform.isLinux) {
        await Process.run('xdg-open', [p.dirname(filePath)]);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the native share sheet (used on Android for generated PDFs/images/ZIPs).
  Future<void> shareFiles(List<String> paths, {String? subject}) async {
    if (paths.isEmpty) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final path in paths) XFile(path)],
        subject: subject,
      ),
    );
  }

  TempFileManager get temp => _temp;

  String _canonical(String raw) {
    final normalized = p.normalize(p.absolute(raw));
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }
}

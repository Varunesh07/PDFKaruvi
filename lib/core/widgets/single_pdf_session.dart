import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import '../services/export_coordinator.dart';
import '../../features/settings/settings_provider.dart';
import 'shared_widgets.dart';

/// Loaded single-PDF session shared by Split, Extract, Remove, Reorder,
/// Rotate, and PDF-to-Image screens.
class SinglePdfSession {
  SinglePdfSession({
    required this.document,
    required this.metadata,
    required this.cacheId,
  });

  final PdfDocument document;
  final PdfDocMetadata metadata;
  final String cacheId;

  Future<void> dispose(WidgetRef ref) async {
    ref.read(pdfEngineServiceProvider).thumbnailCache.evictDocument(cacheId);
    await document.dispose();
  }
}

/// Picks a single PDF file, handles encrypted PDF password prompts without
/// persisting passwords, extracts metadata, and opens the document.
Future<SinglePdfSession?> pickAndOpenSinglePdf(
  BuildContext context,
  WidgetRef ref, {
  String? explicitPath,
}) async {
  final fileAccess = ref.read(fileAccessServiceProvider);
  final engine = ref.read(pdfEngineServiceProvider);

  String? path = explicitPath;
  if (path == null) {
    final picked = await fileAccess.pickPdfFiles(allowMultiple: false);
    if (picked.isEmpty) return null;
    path = picked.first;
  }

  final fileName = p.basename(path);
  try {
    final doc = await engine.openDocument(
      path,
      passwordProvider: () async {
        if (!context.mounted) return null;
        return promptPdfPasswordDialog(context, fileName: fileName);
      },
    );
    final meta = await engine.extractMetadata(doc, filePath: path);
    final cacheId = '${path}_${DateTime.now().microsecondsSinceEpoch}';
    return SinglePdfSession(document: doc, metadata: meta, cacheId: cacheId);
  } on AppFailure catch (e) {
    if (context.mounted) showErrorSnackBar(context, e.message);
    return null;
  } catch (e) {
    if (context.mounted) showErrorSnackBar(context, mapToAppFailure(e).message);
    return null;
  }
}

/// Resolves a single output save file path, honoring default output directory
/// when configured and always confirming before overwriting an existing file.
Future<String?> resolveSingleSavePath(
  BuildContext context,
  WidgetRef ref, {
  required String suggestedName,
  required String extension,
  required Iterable<String> openInputPaths,
}) async {
  final fileAccess = ref.read(fileAccessServiceProvider);
  final defaultDir = ref.read(settingsProvider).defaultOutputDir;

  final dir = (defaultDir != null && await Directory(defaultDir).exists())
      ? Directory(defaultDir)
      : await fileAccess.getDefaultExportDirectory();
  await dir.create(recursive: true);

  final cleanExt = extension.startsWith('.') ? extension.substring(1) : extension;
  final fileName = suggestedName.toLowerCase().endsWith('.$cleanExt'.toLowerCase())
      ? suggestedName
      : '$suggestedName.$cleanExt';
  final chosen = p.join(dir.path, fileName);

  try {
    fileAccess.ensureNotOverwritingInput(
      targetPath: chosen,
      inputPaths: openInputPaths,
    );
  } on AppFailure catch (e) {
    if (context.mounted) showErrorSnackBar(context, e.message);
    return null;
  }

  if (await fileAccess.fileExists(chosen)) {
    if (!context.mounted) return null;
    final ok = await confirmOverwriteDialog(context, chosen);
    if (!ok) return null;
  }
  return chosen;
}

/// Resolves a target output folder (or prompts user).
Future<String?> resolveOutputDirectory(
  BuildContext context,
  WidgetRef ref,
) async {
  final defaultDir = ref.read(settingsProvider).defaultOutputDir;
  if (defaultDir != null && await Directory(defaultDir).exists()) {
    return defaultDir;
  }
  return ref.read(fileAccessServiceProvider).pickOutputDirectory();
}

/// Navigates to the shared [ExportSuccessScreen] on completion.
Future<void> showExportSuccess(
  BuildContext context,
  WidgetRef ref,
  ExportResult result,
) async {
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => ExportSuccessScreen(
        result: result,
        fileAccess: ref.read(fileAccessServiceProvider),
      ),
    ),
  );
}

/// Computes responsive grid column count for page thumbnail grids.
int responsiveThumbnailColumns(double width) {
  if (width >= 1100) return 5;
  if (width >= 820) return 4;
  if (width >= 520) return 3;
  return 2;
}

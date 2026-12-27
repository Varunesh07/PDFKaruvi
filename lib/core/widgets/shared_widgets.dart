import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx_engine/pdfrx_engine.dart';

import '../models/pdf_models.dart';
import '../services/file_access_service.dart';
import '../services/pdf_engine_service.dart';
import '../utils/formatters.dart';

/// Desktop drag-and-drop wrapper (no-op on Android, active on Windows/desktop).
class FileDropZone extends StatefulWidget {
  const FileDropZone({
    super.key,
    required this.child,
    required this.onFilesDropped,
    required this.allowedExtensions,
    this.enabled = true,
  });

  final Widget child;
  final ValueChanged<List<String>> onFilesDropped;
  final Set<String> allowedExtensions;
  final bool enabled;

  @override
  State<FileDropZone> createState() => _FileDropZoneState();
}

class _FileDropZoneState extends State<FileDropZone> {
  bool _dragging = false;

  bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  Widget build(BuildContext context) {
    if (!_isDesktop || !widget.enabled) return widget.child;
    final primary = Theme.of(context).colorScheme.primary;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (details) {
        setState(() => _dragging = false);
        final paths = details.files
            .map((f) => f.path)
            .where((path) {
              final dot = path.lastIndexOf('.');
              if (dot < 0) return false;
              return widget.allowedExtensions.contains(
                path.substring(dot + 1).toLowerCase(),
              );
            })
            .toList();
        if (paths.isNotEmpty) {
          widget.onFilesDropped(paths);
        }
      },
      child: Stack(
        children: [
          widget.child,
          if (_dragging)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.08),
                    border: Border.all(color: primary, width: 2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.file_download_outlined, color: primary),
                            const SizedBox(width: 8),
                            const Text(
                              'Drop files to add',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Crisp empty state inviting file selection (and drag-drop on desktop).
class ToolEmptyState extends StatelessWidget {
  const ToolEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPick,
    this.allowedExtensions = const {'pdf'},
    this.onFilesDropped,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPick;
  final Set<String> allowedExtensions;
  final ValueChanged<List<String>>? onFilesDropped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

    final body = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.colorScheme.outline),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 28, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  isDesktop
                      ? '$subtitle\nYou can also drag and drop files here.'
                      : subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: onPick,
                  icon: const Icon(Icons.folder_open_outlined, size: 18),
                  label: Text(buttonLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (onFilesDropped == null) return body;
    return FileDropZone(
      allowedExtensions: allowedExtensions,
      onFilesDropped: onFilesDropped!,
      child: body,
    );
  }
}

/// Adaptive desktop split pane (workspace + right inspector) vs mobile layout.
class ToolWorkspaceLayout extends StatelessWidget {
  const ToolWorkspaceLayout({
    super.key,
    required this.content,
    required this.inspector,
    this.mobileBottomBar,
    this.banners = const [],
  });

  final Widget content;
  final Widget inspector;
  final Widget? mobileBottomBar;
  final List<Widget> banners;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 900;

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              children: [
                ...banners,
                Expanded(child: content),
              ],
            ),
          ),
          Container(
            width: 320,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(
                left: BorderSide(color: Theme.of(context).colorScheme.outline),
              ),
            ),
            child: inspector,
          ),
        ],
      );
    }

    return Column(
      children: [
        ...banners,
        Expanded(child: content),
        ?mobileBottomBar,
      ],
    );
  }
}

/// Non-blocking warning banner shown when a PDF carries digital signatures.
class SignatureWarningBanner extends StatelessWidget {
  const SignatureWarningBanner({super.key, required this.signatureCount});

  final int signatureCount;

  @override
  Widget build(BuildContext context) {
    if (signatureCount <= 0) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.14),
        border: Border(
          bottom: BorderSide(color: Colors.amber.shade700.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_user_outlined, size: 18, color: Colors.amber.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This document contains $signatureCount digital signature(s). '
              'Exporting a modified copy will invalidate existing signatures. '
              'Your original file remains untouched.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified non-blocking notice summarizing PDF features that may be lost,
/// flattened, or invalidated when writing a fresh restructured PDF.
class DocumentFidelityNoticeBanner extends StatelessWidget {
  const DocumentFidelityNoticeBanner({
    super.key,
    required this.signatureCount,
    required this.hasFormFields,
    required this.hasOutline,
    required this.hasMetadata,
  });

  final int signatureCount;
  final bool hasFormFields;
  final bool hasOutline;
  final bool hasMetadata;

  factory DocumentFidelityNoticeBanner.fromMetadata(PdfDocMetadata meta) =>
      DocumentFidelityNoticeBanner(
        signatureCount: meta.signatureCount,
        hasFormFields: meta.hasFormFields,
        hasOutline: meta.hasOutline,
        hasMetadata: meta.hasMetadata,
      );

  factory DocumentFidelityNoticeBanner.fromMany(
    Iterable<PdfDocMetadata> metas,
  ) {
    var sigs = 0;
    var forms = false;
    var outline = false;
    var metadata = false;
    for (final m in metas) {
      sigs += m.signatureCount;
      if (m.hasFormFields) forms = true;
      if (m.hasOutline) outline = true;
      if (m.hasMetadata) metadata = true;
    }
    return DocumentFidelityNoticeBanner(
      signatureCount: sigs,
      hasFormFields: forms,
      hasOutline: outline,
      hasMetadata: metadata,
    );
  }

  @override
  Widget build(BuildContext context) {
    final warnings = <String>[
      if (hasFormFields) 'interactive forms may not remain editable',
      if (hasOutline) 'bookmarks/outlines are not copied',
      if (hasMetadata) 'document metadata (title/author/subject) is not copied',
    ];
    if (signatureCount <= 0 && warnings.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (signatureCount > 0)
          SignatureWarningBanner(signatureCount: signatureCount),
        if (warnings.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              border: Border(bottom: BorderSide(color: scheme.outline)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Notice: ${warnings.join('; ')}. Original file stays intact.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Subtle info notice when bookmarks/outlines are present on a PDF whose
/// structural export creates a fresh PDF document.
class OutlineNoticeBanner extends StatelessWidget {
  const OutlineNoticeBanner({super.key, required this.hasOutline});

  final bool hasOutline;

  @override
  Widget build(BuildContext context) {
    if (!hasOutline) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        border: Border(bottom: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Icon(Icons.bookmarks_outlined, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Bookmarks/outlines are not copied into restructured output PDFs. Original file stays intact.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lazy, LRU-cached thumbnail tile rendered via [PdfEngineService].
class PdfThumbnailTile extends StatefulWidget {
  const PdfThumbnailTile({
    super.key,
    required this.engine,
    required this.document,
    required this.cacheDocumentId,
    required this.oneBasedPage,
    this.quarterTurnsDelta = 0,
    this.maxDimension = 260,
  });

  final PdfEngineService engine;
  final PdfDocument document;
  final String cacheDocumentId;
  final int oneBasedPage;
  final int quarterTurnsDelta;
  final int maxDimension;

  @override
  State<PdfThumbnailTile> createState() => _PdfThumbnailTileState();
}

class _PdfThumbnailTileState extends State<PdfThumbnailTile> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PdfThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheDocumentId != widget.cacheDocumentId ||
        oldWidget.oneBasedPage != widget.oneBasedPage ||
        oldWidget.quarterTurnsDelta != widget.quarterTurnsDelta) {
      _load();
    }
  }

  Future<void> _load() async {
    final key =
        '${widget.cacheDocumentId}:${widget.oneBasedPage}:${widget.maxDimension}:${widget.quarterTurnsDelta % 4}';
    final cached = widget.engine.thumbnailCache.get(key);
    if (cached != null) {
      if (mounted) {
        setState(() {
          _bytes = cached;
          _failed = false;
        });
      }
      return;
    }
    try {
      final png = await widget.engine.renderThumbnailPng(
        widget.document,
        cacheDocumentId: widget.cacheDocumentId,
        oneBasedPage: widget.oneBasedPage,
        maxDimension: widget.maxDimension,
        quarterTurnsDelta: widget.quarterTurnsDelta,
      );
      if (!mounted) return;
      setState(() {
        _bytes = png;
        _failed = png == null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
      );
    }
    if (_failed) {
      return Center(
        child: Icon(Icons.broken_image_outlined, color: scheme.onSurfaceVariant),
      );
    }
    return Container(
      color: scheme.surfaceContainer,
      alignment: Alignment.center,
      child: const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    );
  }
}

/// Interactive single-page preview dialog for Merge PDF, PDF to Image, etc.
Future<void> showPdfPagePreviewDialog({
  required BuildContext context,
  required PdfEngineService engine,
  required String filePath,
  required String title,
  int initialPage = 1,
}) async {
  PdfDocument? doc;
  try {
    doc = await engine.openDocument(filePath);
  } catch (e) {
    if (context.mounted) {
      showErrorSnackBar(context, e.toString());
    }
    return;
  }
  if (!context.mounted) {
    await doc.dispose();
    return;
  }

  var page = initialPage.clamp(1, doc.pages.length);
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final total = doc!.pages.length;
          return Dialog(
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760, maxHeight: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text('Page $page of $total'),
                        IconButton(
                          tooltip: 'Close preview',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: PdfThumbnailTile(
                        engine: engine,
                        document: doc,
                        cacheDocumentId: 'preview_$filePath',
                        oneBasedPage: page,
                        maxDimension: 1000,
                      ),
                    ),
                  ),
                  if (total > 1) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            tooltip: 'Previous page',
                            onPressed: page > 1
                                ? () => setState(() => page--)
                                : null,
                            icon: const Icon(Icons.chevron_left),
                          ),
                          const SizedBox(width: 8),
                          Text('$page / $total'),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Next page',
                            onPressed: page < total
                                ? () => setState(() => page++)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    await doc.dispose();
  }
}

/// Prompts user before overwriting an existing file.
Future<bool> confirmOverwriteDialog(BuildContext context, String path) async {
  final file = File(path);
  final size = await file.exists() ? formatFileSize(await file.length()) : '';
  if (!context.mounted) return false;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Overwrite existing file?'),
      content: Text(
        'A file already exists at:\n$path'
        '${size.isNotEmpty ? '\n\nCurrent size: $size' : ''}\n\nReplace it?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Overwrite'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Prompts user for an encrypted PDF password. Never persists the password.
Future<String?> promptPdfPasswordDialog(
  BuildContext context, {
  required String fileName,
}) async {
  final controller = TextEditingController();
  try {
    return await showDialog<String?>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Password required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '"$fileName" is encrypted. Enter its password to open it. '
              'Passwords are never saved.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'PDF password'),
              onSubmitted: (val) => Navigator.of(ctx).pop(val),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: const Text('Open'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

/// Compact progress banner/overlay shown while an export is active.
class ExportProgressBanner extends StatelessWidget {
  const ExportProgressBanner({
    super.key,
    required this.progress,
    required this.onCancel,
  });

  final ExportProgress progress;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        border: Border(bottom: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  progress.stage,
                  style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: progress.fraction),
              ],
            ),
          ),
          const SizedBox(width: 12),
          TextButton(onPressed: onCancel, child: const Text('Cancel')),
        ],
      ),
    );
  }
}

/// Shared export success screen with platform-appropriate post-export actions.
class ExportSuccessScreen extends StatelessWidget {
  const ExportSuccessScreen({
    super.key,
    required this.result,
    required this.fileAccess,
  });

  final ExportResult result;
  final FileAccessService fileAccess;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWindows = !kIsWeb && Platform.isWindows;
    final isAndroid = !kIsWeb && Platform.isAndroid;

    return Scaffold(
      appBar: AppBar(title: Text('${result.toolName} — Complete')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 30,
                        color: Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Export Complete',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${result.itemCount} ${result.itemLabel}  •  '
                      '${formatFileSize(result.totalBytes)}  •  '
                      '${formatElapsed(result.elapsed)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: theme.colorScheme.outline),
                      ),
                      child: SelectableText(
                        result.outputPaths.length == 1
                            ? result.primaryPath
                            : '${result.primaryDirectory ?? ''}\n(${result.outputPaths.length} files saved)',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (result.notes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.amber.shade700.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          result.notes.join('\n'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        if (result.outputPaths.length == 1)
                          FilledButton.icon(
                            onPressed: () =>
                                fileAccess.openFile(result.primaryPath),
                            icon: const Icon(Icons.open_in_new, size: 18),
                            label: const Text('Open File'),
                          ),
                        if (result.outputPaths.length == 1)
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ext = result.isZip
                                  ? 'zip'
                                  : result.primaryPath
                                      .split('.')
                                      .last
                                      .toLowerCase();
                              final mime = switch (ext) {
                                'zip' => 'application/zip',
                                'png' => 'image/png',
                                'jpg' || 'jpeg' => 'image/jpeg',
                                _ => 'application/pdf',
                              };
                              final saved = await fileAccess.saveStagedViaPicker(
                                stagingPath: result.primaryPath,
                                suggestedName: result.primaryPath
                                    .split(Platform.pathSeparator)
                                    .last,
                                extension: ext,
                                mimeType: mime,
                              );
                              if (saved != null && context.mounted) {
                                showInfoSnackBar(context, 'Saved copy to $saved');
                              }
                            },
                            icon: const Icon(Icons.save_alt_outlined, size: 18),
                            label: const Text('Save As…'),
                          ),
                        if (isWindows)
                          OutlinedButton.icon(
                            onPressed: () => fileAccess.openContainingFolder(
                              result.primaryPath,
                            ),
                            icon: const Icon(Icons.folder_open, size: 18),
                            label: const Text('Open Folder'),
                          ),
                        if (isAndroid)
                          OutlinedButton.icon(
                            onPressed: () => fileAccess.shareFiles(
                              result.outputPaths,
                              subject: result.toolName,
                            ),
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: const Text('Share'),
                          ),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void showInfoSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

void showErrorSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: Theme.of(context).colorScheme.error,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

void showFailureOrCancelSnackBar(BuildContext context, Object failure) {
  final text = failure.toString();
  if (text.toLowerCase().contains('cancelled')) {
    showInfoSnackBar(context, text);
  } else {
    showErrorSnackBar(context, text);
  }
}

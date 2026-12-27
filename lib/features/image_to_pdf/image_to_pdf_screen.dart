import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';
import '../settings/settings_provider.dart';

class ImageToPdfScreen extends ConsumerStatefulWidget {
  const ImageToPdfScreen({super.key});

  @override
  ConsumerState<ImageToPdfScreen> createState() => _ImageToPdfScreenState();
}

class _ImageToPdfScreenState extends ConsumerState<ImageToPdfScreen> {
  final List<ImageQueueItem> _items = [];
  late TargetPageSize _pageSize;
  PageOrientationMode _orientation = PageOrientationMode.auto;
  ImageFitMode _fitMode = ImageFitMode.fit;
  double _marginPt = 24;
  bool _loading = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _pageSize = ref.read(settingsProvider).defaultPageSize;
  }

  Future<void> _addImages({List<String>? explicitPaths}) async {
    final fileAccess = ref.read(fileAccessServiceProvider);
    final imgService = ref.read(imageToPdfServiceProvider);
    final paths =
        explicitPaths ?? await fileAccess.pickImageFiles(allowMultiple: true);
    if (paths.isEmpty) return;

    setState(() => _loading = true);
    try {
      for (final path in paths) {
        try {
          final meta = await imgService.inspectImage(
            path,
            id: 'img_${++_seq}',
          );
          _items.add(meta);
        } on AppFailure catch (e) {
          if (mounted) {
            showErrorSnackBar(context, '${p.basename(path)}: ${e.message}');
          }
        }
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export() async {
    if (_items.isEmpty) {
      showErrorSnackBar(context, 'Add at least one image to convert.');
      return;
    }
    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: OutputNamingService.imageToPdfName(),
      extension: 'pdf',
      openInputPaths: const [],
    );
    if (targetPath == null || !mounted) return;

    final snapshot = List<ImageQueueItem>.from(_items);
    final options = ImageToPdfOptions(
      pageSize: _pageSize,
      orientation: _orientation,
      marginPt: _marginPt,
      fitMode: _fitMode,
    );
    final imgService = ref.read(imageToPdfServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Image to PDF',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'images.pdf');
          final written = await imgService.buildPdf(
            items: snapshot,
            options: options,
            outputPath: staging,
            onProgress: report,
            cancelToken: token,
          );
          await fileAccess.publishStagedFile(
            stagingPath: staging,
            targetPath: targetPath,
            openInputPaths: const [],
          );
          sw.stop();
          return ExportResult(
            toolName: 'Image to PDF',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: snapshot.length,
            itemLabel: 'pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'img2pdf');
      },
    );

    if (!mounted) return;
    if (result != null) {
      await showExportSuccess(context, ref, result);
    } else {
      final err = ref.read(exportCoordinatorProvider).lastFailure;
      if (err != null) showFailureOrCancelSnackBar(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(exportCoordinatorProvider);
    final canExport = _items.isNotEmpty && !job.isRunning && !_loading;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _addImages,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Image to PDF'),
            actions: [
              if (_items.isNotEmpty)
                IconButton(
                  tooltip: 'Add images (Ctrl+O)',
                  onPressed: job.isRunning ? null : _addImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                if (job.isRunning && job.progress != null)
                  ExportProgressBanner(
                    progress: job.progress!,
                    onCancel: () =>
                        ref.read(exportCoordinatorProvider.notifier).cancel(),
                  ),
                if (_loading) const LinearProgressIndicator(),
                Expanded(
                  child: _items.isEmpty
                      ? ToolEmptyState(
                          icon: Icons.picture_as_pdf_outlined,
                          title: 'Select images to convert to PDF',
                          subtitle: 'Supports JPG, JPEG, PNG (with transparency), and WebP. EXIF orientation is applied automatically.',
                          buttonLabel: 'Add Images',
                          onPick: _addImages,
                          allowedExtensions: const {'jpg', 'jpeg', 'png', 'webp'},
                          onFilesDropped: (paths) =>
                              _addImages(explicitPaths: paths),
                        )
                      : ToolWorkspaceLayout(
                          content: FileDropZone(
                            allowedExtensions: const {'jpg', 'jpeg', 'png', 'webp'},
                            onFilesDropped: (paths) =>
                                _addImages(explicitPaths: paths),
                            child: ReorderableListView.builder(
                              padding: const EdgeInsets.all(14),
                              buildDefaultDragHandles: false,
                              itemCount: _items.length,
                              onReorderItem: (oldIdx, newIdx) {
                                setState(() {
                                  final moved = _items.removeAt(oldIdx);
                                  _items.insert(newIdx, moved);
                                });
                              },
                              itemBuilder: (context, index) {
                                final item = _items[index];
                                return Padding(
                                  key: ValueKey(item.id),
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Card(
                                    child: ListTile(
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      leading: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          ReorderableDragStartListener(
                                            index: index,
                                            child: const Padding(
                                              padding: EdgeInsets.all(4),
                                              child: Icon(Icons.drag_indicator),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(4),
                                            child: Image.file(
                                              File(item.path),
                                              width: 44,
                                              height: 44,
                                              fit: BoxFit.cover,
                                              cacheWidth: 120,
                                            ),
                                          ),
                                        ],
                                      ),
                                      title: Text(
                                        item.fileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${item.widthPx}×${item.heightPx} px  •  ${formatFileSize(item.fileSizeBytes)}'
                                        '${item.hasAlpha ? '  •  Alpha' : ''}',
                                      ),
                                      trailing: IconButton(
                                        tooltip: 'Remove image',
                                        icon: const Icon(Icons.close),
                                        onPressed: job.isRunning
                                            ? null
                                            : () => setState(
                                                () => _items.removeAt(index),
                                              ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          inspector: _buildControls(canExport, isMobile: false),
                          mobileBottomBar: _buildMobileBottom(canExport),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildControls(bool canExport, {required bool isMobile}) {
    return ListView(
      padding: const EdgeInsets.all(16),
      shrinkWrap: isMobile,
      children: [
        Text(
          '${_items.length} image(s) queued',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<TargetPageSize>(
          initialValue: _pageSize,
          decoration: const InputDecoration(labelText: 'Page size'),
          items: [
            for (final s in TargetPageSize.values)
              DropdownMenuItem(value: s, child: Text(s.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _pageSize = v);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<PageOrientationMode>(
          initialValue: _orientation,
          decoration: const InputDecoration(labelText: 'Orientation'),
          items: [
            for (final o in PageOrientationMode.values)
              DropdownMenuItem(value: o, child: Text(o.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _orientation = v);
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<ImageFitMode>(
          initialValue: _fitMode,
          decoration: const InputDecoration(labelText: 'Fit mode'),
          items: [
            for (final f in ImageFitMode.values)
              DropdownMenuItem(value: f, child: Text(f.label)),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _fitMode = v);
          },
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Margin', style: TextStyle(fontSize: 13)),
            Text('${_marginPt.round()} pt', style: const TextStyle(fontSize: 13)),
          ],
        ),
        Slider(
          value: _marginPt,
          min: 0,
          max: 72,
          divisions: 6,
          onChanged: (v) => setState(() => _marginPt = v),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _addImages,
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: const Text('Add More Images'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: canExport ? _export : null,
          icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
          label: Text('Create PDF (${_items.length}p)'),
        ),
      ],
    );
  }

  Widget _buildMobileBottom(bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          OutlinedButton(
            onPressed: _addImages,
            child: const Text('Add'),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _buildControls(canExport, isMobile: true),
              );
            },
            child: Text('${_pageSize.label.split(' ').first} • Options'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: canExport ? _export : null,
            child: Text('Export (${_items.length})'),
          ),
        ],
      ),
    );
  }
}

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

class _MergeQueueItem {
  const _MergeQueueItem({required this.id, required this.meta});
  final String id;
  final PdfDocMetadata meta;
}

class MergePdfScreen extends ConsumerStatefulWidget {
  const MergePdfScreen({super.key});

  @override
  ConsumerState<MergePdfScreen> createState() => _MergePdfScreenState();
}

class _MergePdfScreenState extends ConsumerState<MergePdfScreen> {
  final List<_MergeQueueItem> _items = [];
  final TextEditingController _nameController = TextEditingController();
  bool _loading = false;
  int _seq = 0;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  int get _totalPages => _items.fold(0, (sum, i) => sum + i.meta.pageCount);
  int get _totalBytes => _items.fold(0, (sum, i) => sum + i.meta.fileSizeBytes);
  int get _signedDocs => _items.where((i) => i.meta.isDigitallySigned).length;
  bool get _anyOutline => _items.any((i) => i.meta.hasOutline);

  Future<void> _addFiles({List<String>? explicitPaths}) async {
    final fileAccess = ref.read(fileAccessServiceProvider);
    final engine = ref.read(pdfEngineServiceProvider);
    final paths = explicitPaths ?? await fileAccess.pickPdfFiles(allowMultiple: true);
    if (paths.isEmpty) return;

    setState(() => _loading = true);
    try {
      for (final path in paths) {
        try {
          final meta = await engine.inspectFile(
            path,
            passwordProvider: () async {
              if (!mounted) return null;
              return promptPdfPasswordDialog(
                context,
                fileName: p.basename(path),
              );
            },
          );
          _items.add(_MergeQueueItem(id: 'm_${++_seq}', meta: meta));
        } on AppFailure catch (e) {
          if (mounted) showErrorSnackBar(context, '${p.basename(path)}: ${e.message}');
        }
      }
      if (_nameController.text.trim().isEmpty && _items.isNotEmpty) {
        _nameController.text = OutputNamingService.mergeOutputName(
          _items.first.meta.fileName,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export() async {
    if (_items.length < 2) {
      showErrorSnackBar(context, 'Add at least two PDF files to merge.');
      return;
    }
    final rawName = _nameController.text.trim().isEmpty
        ? OutputNamingService.mergeOutputName(_items.first.meta.fileName)
        : _nameController.text.trim();
    final suggested = OutputNamingService.sanitizeFileName(
      rawName.toLowerCase().endsWith('.pdf') ? rawName : '$rawName.pdf',
    );
    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: suggested,
      extension: 'pdf',
      openInputPaths: _items.map((e) => e.meta.path),
    );
    if (targetPath == null || !mounted) return;

    final itemsSnapshot = List<_MergeQueueItem>.from(_items);
    final engine = ref.read(pdfEngineServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Merge PDF',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'merged.pdf');
          final plan = <PageSourceRef>[
            for (final item in itemsSnapshot)
              for (var i = 0; i < item.meta.pageCount; i++)
                PageSourceRef(sourceKey: item.meta.path, zeroBasedPageIndex: i),
          ];
          final written = await engine.exportFromPaths(
            sourcePaths: itemsSnapshot.map((e) => e.meta.path).toList(),
            plan: plan,
            outputPath: staging,
            onProgress: report,
            cancelToken: token,
          );
          await fileAccess.publishStagedFile(
            stagingPath: staging,
            targetPath: targetPath,
            openInputPaths: itemsSnapshot.map((e) => e.meta.path),
          );
          sw.stop();
          return ExportResult(
            toolName: 'Merge PDF',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: plan.length,
            itemLabel: 'pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'merge');
      },
    );

    if (!mounted) return;
    if (result != null) {
      await showExportSuccess(context, ref, result);
    } else {
      final err = ref.read(exportCoordinatorProvider).lastFailure;
      if (err != null) showErrorSnackBar(context, err.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(exportCoordinatorProvider);
    final canExport = _items.length >= 2 && !job.isRunning && !_loading;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _addFiles,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Merge PDF'),
            actions: [
              if (_items.isNotEmpty)
                IconButton(
                  tooltip: 'Add PDFs (Ctrl+O)',
                  onPressed: job.isRunning ? null : _addFiles,
                  icon: const Icon(Icons.add),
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
                          icon: Icons.merge_type_rounded,
                          title: 'Select PDF files to merge',
                          subtitle: 'Choose two or more PDF documents and drag to arrange their order.',
                          buttonLabel: 'Add PDF Files',
                          onPick: _addFiles,
                          allowedExtensions: const {'pdf'},
                          onFilesDropped: (paths) => _addFiles(explicitPaths: paths),
                        )
                      : ToolWorkspaceLayout(
                          banners: [
                            if (_signedDocs > 0)
                              SignatureWarningBanner(signatureCount: _signedDocs),
                            OutlineNoticeBanner(hasOutline: _anyOutline),
                          ],
                          content: FileDropZone(
                            allowedExtensions: const {'pdf'},
                            onFilesDropped: (paths) =>
                                _addFiles(explicitPaths: paths),
                            child: ReorderableListView.builder(
                              padding: const EdgeInsets.all(16),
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
                                          CircleAvatar(
                                            radius: 13,
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .primaryContainer,
                                            child: Text(
                                              '${index + 1}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      title: Text(
                                        item.meta.fileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '${item.meta.pageCount} page(s)  •  ${formatFileSize(item.meta.fileSizeBytes)}'
                                        '${item.meta.isDigitallySigned ? '  •  Signed' : ''}',
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Preview',
                                            icon: const Icon(Icons.visibility_outlined),
                                            onPressed: () =>
                                                showPdfPagePreviewDialog(
                                              context: context,
                                              engine: ref.read(
                                                pdfEngineServiceProvider,
                                              ),
                                              filePath: item.meta.path,
                                              title: item.meta.fileName,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Remove from queue',
                                            icon: const Icon(Icons.close),
                                            onPressed: job.isRunning
                                                ? null
                                                : () => setState(
                                                    () => _items.removeAt(index),
                                                  ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          inspector: _buildInspector(canExport),
                          mobileBottomBar: _buildMobileBar(canExport),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInspector(bool canExport) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Merge Summary',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Text('${_items.length} file(s) queued'),
          Text('$_totalPages total page(s)'),
          Text('Input size: ${formatFileSize(_totalBytes)}'),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Output filename',
              hintText: 'merged.pdf',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _addFiles,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add More PDFs'),
          ),
          const Spacer(),
          Text(
            'Original page sizes, orientations, text, and vectors are preserved without rasterization.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: canExport ? _export : null,
            icon: const Icon(Icons.merge_type_rounded, size: 18),
            label: Text('Merge $_totalPages Pages'),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBar(bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Output filename'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _addFiles,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: canExport ? _export : null,
                  icon: const Icon(Icons.merge_type_rounded, size: 18),
                  label: Text('Merge (${_items.length})'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

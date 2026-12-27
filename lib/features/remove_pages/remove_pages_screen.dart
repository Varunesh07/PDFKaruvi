import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';

class RemovePagesScreen extends ConsumerStatefulWidget {
  const RemovePagesScreen({super.key});

  @override
  ConsumerState<RemovePagesScreen> createState() => _RemovePagesScreenState();
}

class _RemovePagesScreenState extends ConsumerState<RemovePagesScreen> {
  SinglePdfSession? _session;
  final Set<int> _markedForRemoval = {}; // 1-based page numbers
  final List<Set<int>> _undoStack = [];

  @override
  void dispose() {
    _session?.document.dispose();
    super.dispose();
  }

  Future<void> _openPdf({String? explicitPath}) async {
    final opened = await pickAndOpenSinglePdf(
      context,
      ref,
      explicitPath: explicitPath,
    );
    if (opened == null || !mounted) return;
    if (_session != null) await _session!.dispose(ref);
    setState(() {
      _session = opened;
      _markedForRemoval.clear();
      _undoStack.clear();
    });
  }

  void _togglePage(int pageNum) {
    setState(() {
      _undoStack.add(Set<int>.from(_markedForRemoval));
      if (_markedForRemoval.contains(pageNum)) {
        _markedForRemoval.remove(pageNum);
      } else {
        _markedForRemoval.add(pageNum);
      }
    });
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _markedForRemoval
        ..clear()
        ..addAll(_undoStack.removeLast());
    });
  }

  void _clearAll() {
    if (_markedForRemoval.isEmpty) return;
    setState(() {
      _undoStack.add(Set<int>.from(_markedForRemoval));
      _markedForRemoval.clear();
    });
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null) return;
    final retained = [
      for (var i = 1; i <= s.metadata.pageCount; i++)
        if (!_markedForRemoval.contains(i)) i,
    ];
    if (retained.isEmpty) {
      showErrorSnackBar(
        context,
        'Cannot export an empty PDF. Keep at least one page.',
      );
      return;
    }

    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: OutputNamingService.removeOutputName(s.metadata.fileName),
      extension: 'pdf',
      openInputPaths: [s.metadata.path],
    );
    if (targetPath == null || !mounted) return;

    final engine = ref.read(pdfEngineServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Remove Pages',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'removed.pdf');
          final plan = [
            for (final pg in retained)
              PageSourceRef(
                sourceKey: s.metadata.path,
                zeroBasedPageIndex: pg - 1,
              ),
          ];
          final written = await engine.exportPagePlan(
            openSources: {s.metadata.path: s.document},
            plan: plan,
            outputPath: staging,
            onProgress: report,
            cancelToken: token,
          );
          await fileAccess.publishStagedFile(
            stagingPath: staging,
            targetPath: targetPath,
            openInputPaths: [s.metadata.path],
          );
          sw.stop();
          return ExportResult(
            toolName: 'Remove Pages',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: retained.length,
            itemLabel: 'retained pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'remove');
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
    final s = _session;
    final job = ref.watch(exportCoordinatorProvider);
    final remaining = s == null ? 0 : s.metadata.pageCount - _markedForRemoval.length;
    final canExport =
        s != null && _markedForRemoval.isNotEmpty && remaining > 0 && !job.isRunning;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openPdf,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Remove Pages'),
            actions: [
              if (s != null) ...[
                IconButton(
                  tooltip: 'Undo (Ctrl+Z)',
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  tooltip: 'Open another PDF',
                  onPressed: job.isRunning ? null : _openPdf,
                  icon: const Icon(Icons.folder_open_outlined),
                ),
              ],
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
                Expanded(
                  child: s == null
                      ? ToolEmptyState(
                          icon: Icons.delete_sweep_outlined,
                          title: 'Select a PDF to remove pages',
                          subtitle: 'Tap pages to mark them for removal. Your original file is never modified.',
                          buttonLabel: 'Select PDF',
                          onPick: _openPdf,
                          onFilesDropped: (paths) =>
                              _openPdf(explicitPath: paths.first),
                        )
                      : ToolWorkspaceLayout(
                          banners: [
                            SignatureWarningBanner(
                              signatureCount: s.metadata.signatureCount,
                            ),
                            OutlineNoticeBanner(
                              hasOutline: s.metadata.hasOutline,
                            ),
                          ],
                          content: _buildGrid(s),
                          inspector: _buildInspector(s, remaining, canExport),
                          mobileBottomBar: _buildMobileBar(remaining, canExport),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGrid(SinglePdfSession s) {
    final engine = ref.read(pdfEngineServiceProvider);
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = responsiveThumbnailColumns(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: s.metadata.pageCount,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.72,
          ),
          itemBuilder: (context, index) {
            final pageNum = index + 1;
            final marked = _markedForRemoval.contains(pageNum);
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _togglePage(pageNum),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: marked ? scheme.error : scheme.outline,
                    width: marked ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Opacity(
                            opacity: marked ? 0.28 : 1.0,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: PdfThumbnailTile(
                                engine: engine,
                                document: s.document,
                                cacheDocumentId: s.cacheId,
                                oneBasedPage: pageNum,
                              ),
                            ),
                          ),
                          if (marked)
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: scheme.error,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: scheme.onError,
                                  size: 22,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      color: marked
                          ? scheme.error.withValues(alpha: 0.14)
                          : scheme.surfaceContainer,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Page $pageNum',
                            style: TextStyle(
                              fontSize: 12,
                              decoration: marked ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          Text(
                            marked ? 'Remove' : 'Keep',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: marked
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildInspector(SinglePdfSession s, int remaining, bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_markedForRemoval.length} marked for removal',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$remaining of ${s.metadata.pageCount} page(s) will remain',
            style: TextStyle(
              color: remaining == 0 ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
          if (remaining == 0) ...[
            const SizedBox(height: 10),
            Text(
              'You cannot remove every page. Keep at least one page to export.',
              style: TextStyle(color: scheme.error, fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo, size: 16),
                  label: const Text('Undo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _markedForRemoval.isEmpty ? null : _clearAll,
                  child: const Text('Clear'),
                ),
              ),
            ],
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: canExport ? _export : null,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text('Export $remaining Remaining'),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBar(int remaining, bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Keep $remaining',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: remaining == 0 ? scheme.error : scheme.onSurface,
                ),
              ),
              Text(
                'Remove ${_markedForRemoval.length}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const Spacer(),
          if (_markedForRemoval.isNotEmpty)
            TextButton(onPressed: _clearAll, child: const Text('Clear')),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: canExport ? _export : null,
            child: const Text('Export'),
          ),
        ],
      ),
    );
  }
}

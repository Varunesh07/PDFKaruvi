import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';

class ReorderPagesScreen extends ConsumerStatefulWidget {
  const ReorderPagesScreen({super.key});

  @override
  ConsumerState<ReorderPagesScreen> createState() => _ReorderPagesScreenState();
}

class _ReorderPagesScreenState extends ConsumerState<ReorderPagesScreen> {
  SinglePdfSession? _session;
  List<int> _order = []; // 1-based original page numbers in new sequence
  int? _focusedOriginalPage;
  final List<List<int>> _undoStack = [];
  final List<List<int>> _redoStack = [];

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
      _order = [for (var i = 1; i <= opened.metadata.pageCount; i++) i];
      _focusedOriginalPage = null;
      _undoStack.clear();
      _redoStack.clear();
    });
  }

  bool get _hasChanges {
    for (var i = 0; i < _order.length; i++) {
      if (_order[i] != i + 1) return true;
    }
    return false;
  }

  void _commitOrder(List<int> next) {
    if (next.length != _order.length) return;
    var changed = false;
    for (var i = 0; i < next.length; i++) {
      if (next[i] != _order[i]) {
        changed = true;
        break;
      }
    }
    if (!changed) return;
    setState(() {
      _undoStack.add(List<int>.from(_order));
      _redoStack.clear();
      _order = next;
    });
  }

  void _moveItem(int fromIndex, int toIndex) {
    if (fromIndex == toIndex ||
        fromIndex < 0 ||
        toIndex < 0 ||
        fromIndex >= _order.length ||
        toIndex >= _order.length) {
      return;
    }
    final next = List<int>.from(_order);
    final moved = next.removeAt(fromIndex);
    next.insert(toIndex, moved);
    _commitOrder(next);
  }

  void _moveToStart(int index) => _moveItem(index, 0);
  void _moveToEnd(int index) => _moveItem(index, _order.length - 1);

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(List<int>.from(_order));
      _order = _undoStack.removeLast();
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(List<int>.from(_order));
      _order = _redoStack.removeLast();
    });
  }

  void _reset() {
    final s = _session;
    if (s == null || !_hasChanges) return;
    _commitOrder([for (var i = 1; i <= s.metadata.pageCount; i++) i]);
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null || _order.isEmpty) return;
    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: OutputNamingService.reorderOutputName(s.metadata.fileName),
      extension: 'pdf',
      openInputPaths: [s.metadata.path],
    );
    if (targetPath == null || !mounted) return;

    final orderSnapshot = List<int>.from(_order);
    final engine = ref.read(pdfEngineServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Reorder Pages',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'reordered.pdf');
          final plan = [
            for (final pg in orderSnapshot)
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
            toolName: 'Reorder Pages',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: orderSnapshot.length,
            itemLabel: 'pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'reorder');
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
    final canExport = s != null && _order.isNotEmpty && !job.isRunning;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openPdf,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Reorder Pages'),
            actions: [
              if (s != null) ...[
                IconButton(
                  tooltip: 'Undo (Ctrl+Z)',
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  tooltip: 'Redo (Ctrl+Y)',
                  onPressed: _redoStack.isEmpty ? null : _redo,
                  icon: const Icon(Icons.redo),
                ),
                IconButton(
                  tooltip: 'Reset order',
                  onPressed: _hasChanges ? _reset : null,
                  icon: const Icon(Icons.restart_alt),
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
                          icon: Icons.swap_vert_rounded,
                          title: 'Select a PDF to reorder pages',
                          subtitle: 'Drag pages (or use quick move actions) to rearrange the sequence.',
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
                          content: _buildDragGrid(s),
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

  Widget _buildDragGrid(SinglePdfSession s) {
    final engine = ref.read(pdfEngineServiceProvider);
    final scheme = Theme.of(context).colorScheme;
    final isTouch =
        Theme.of(context).platform == TargetPlatform.android ||
        Theme.of(context).platform == TargetPlatform.iOS;

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = responsiveThumbnailColumns(constraints.maxWidth);
        return GridView.builder(
          padding: const EdgeInsets.all(14),
          itemCount: _order.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 0.68,
          ),
          itemBuilder: (context, index) {
            final originalPage = _order[index];
            final moved = originalPage != index + 1;
            final focused = _focusedOriginalPage == originalPage;

            final cardBody = DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: focused
                      ? scheme.primary
                      : moved
                          ? scheme.primary.withValues(alpha: 0.6)
                          : scheme.outline,
                  width: focused ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: PdfThumbnailTile(
                        engine: engine,
                        document: s.document,
                        cacheDocumentId: s.cacheId,
                        oneBasedPage: originalPage,
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    color: moved
                        ? scheme.primaryContainer.withValues(alpha: 0.6)
                        : scheme.surfaceContainer,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            moved
                                ? '#${index + 1} (was $originalPage)'
                                : '#${index + 1}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Move to start',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          iconSize: 16,
                          onPressed: index == 0 ? null : () => _moveToStart(index),
                          icon: const Icon(Icons.first_page),
                        ),
                        IconButton(
                          tooltip: 'Move to end',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          iconSize: 16,
                          onPressed: index == _order.length - 1
                              ? null
                              : () => _moveToEnd(index),
                          icon: const Icon(Icons.last_page),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            return DragTarget<int>(
              onAcceptWithDetails: (details) => _moveItem(details.data, index),
              builder: (context, candidateData, _) {
                final hovering = candidateData.isNotEmpty;
                final child = InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(
                    () => _focusedOriginalPage =
                        focused ? null : originalPage,
                  ),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 100),
                    opacity: hovering ? 0.55 : 1.0,
                    child: cardBody,
                  ),
                );
                if (isTouch) {
                  return LongPressDraggable<int>(
                    data: index,
                    feedback: Material(
                      elevation: 6,
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(width: 110, height: 150, child: cardBody),
                    ),
                    childWhenDragging: Opacity(opacity: 0.3, child: cardBody),
                    child: child,
                  );
                }
                return Draggable<int>(
                  data: index,
                  feedback: Material(
                    elevation: 6,
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(width: 110, height: 150, child: cardBody),
                  ),
                  childWhenDragging: Opacity(opacity: 0.3, child: cardBody),
                  child: child,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildInspector(bool canExport) {
    final focusedIdx = _focusedOriginalPage == null
        ? -1
        : _order.indexOf(_focusedOriginalPage!);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_order.length} page(s)',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _hasChanges ? 'Order modified' : 'Original order',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          if (focusedIdx >= 0) ...[
            Text(
              'Selected: Page $_focusedOriginalPage (pos #${focusedIdx + 1})',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: focusedIdx == 0 ? null : () => _moveToStart(focusedIdx),
                  child: const Text('Start'),
                ),
                OutlinedButton(
                  onPressed: focusedIdx == 0
                      ? null
                      : () => _moveItem(focusedIdx, focusedIdx - 1),
                  child: const Text('Earlier'),
                ),
                OutlinedButton(
                  onPressed: focusedIdx == _order.length - 1
                      ? null
                      : () => _moveItem(focusedIdx, focusedIdx + 1),
                  child: const Text('Later'),
                ),
                OutlinedButton(
                  onPressed: focusedIdx == _order.length - 1
                      ? null
                      : () => _moveToEnd(focusedIdx),
                  child: const Text('End'),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  child: const Text('Undo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _redoStack.isEmpty ? null : _redo,
                  child: const Text('Redo'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _hasChanges ? _reset : null,
            icon: const Icon(Icons.restart_alt, size: 16),
            label: const Text('Reset Order'),
          ),
          const Spacer(),
          Text(
            'Desktop: drag any thumbnail.\nAndroid: press and hold to drag.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: canExport ? _export : null,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Export Reordered PDF'),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBar(bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    final focusedIdx = _focusedOriginalPage == null
        ? -1
        : _order.indexOf(_focusedOriginalPage!);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          if (focusedIdx >= 0) ...[
            IconButton(
              tooltip: 'Move to start',
              onPressed: focusedIdx == 0 ? null : () => _moveToStart(focusedIdx),
              icon: const Icon(Icons.first_page),
            ),
            IconButton(
              tooltip: 'Move to end',
              onPressed: focusedIdx == _order.length - 1
                  ? null
                  : () => _moveToEnd(focusedIdx),
              icon: const Icon(Icons.last_page),
            ),
          ] else
            Text(
              _hasChanges ? 'Modified' : 'Hold to drag',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          const Spacer(),
          FilledButton(
            onPressed: canExport ? _export : null,
            child: const Text('Export'),
          ),
        ],
      ),
    );
  }
}

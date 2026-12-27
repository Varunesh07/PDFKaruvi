import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';

class RotatePagesScreen extends ConsumerStatefulWidget {
  const RotatePagesScreen({super.key});

  @override
  ConsumerState<RotatePagesScreen> createState() => _RotatePagesScreenState();
}

class _RotatePagesScreenState extends ConsumerState<RotatePagesScreen> {
  SinglePdfSession? _session;
  final Set<int> _selected = {}; // 1-based pages
  Map<int, int> _deltas = {}; // 1-based page -> quarterTurnsDelta [0..3]
  final List<Map<int, int>> _undoStack = [];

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
      _selected.clear();
      _deltas = {};
      _undoStack.clear();
    });
  }

  void _rotateTargets(Iterable<int> targets, int quarterTurnsDelta) {
    final list = targets.toList();
    if (list.isEmpty) return;
    setState(() {
      _undoStack.add(Map<int, int>.from(_deltas));
      for (final pg in list) {
        final next = normalizeQuarterTurns((_deltas[pg] ?? 0) + quarterTurnsDelta);
        if (next == 0) {
          _deltas.remove(pg);
        } else {
          _deltas[pg] = next;
        }
      }
    });
  }

  void _rotateAll(int quarterTurnsDelta) {
    final s = _session;
    if (s == null) return;
    _rotateTargets([for (var i = 1; i <= s.metadata.pageCount; i++) i], quarterTurnsDelta);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _deltas = _undoStack.removeLast();
    });
  }

  void _reset() {
    if (_deltas.isEmpty) return;
    setState(() {
      _undoStack.add(Map<int, int>.from(_deltas));
      _deltas.clear();
    });
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null) return;
    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: OutputNamingService.rotateOutputName(s.metadata.fileName),
      extension: 'pdf',
      openInputPaths: [s.metadata.path],
    );
    if (targetPath == null || !mounted) return;

    final deltasSnapshot = Map<int, int>.from(_deltas);
    final engine = ref.read(pdfEngineServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Rotate Pages',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'rotated.pdf');
          final plan = [
            for (var i = 1; i <= s.metadata.pageCount; i++)
              PageSourceRef(
                sourceKey: s.metadata.path,
                zeroBasedPageIndex: i - 1,
                quarterTurnsDelta: deltasSnapshot[i] ?? 0,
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
            toolName: 'Rotate Pages',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: s.metadata.pageCount,
            itemLabel: 'pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'rotate');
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
    final canExport = s != null && _deltas.isNotEmpty && !job.isRunning;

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
            title: const Text('Rotate Pages'),
            actions: [
              if (s != null) ...[
                IconButton(
                  tooltip: 'Undo (Ctrl+Z)',
                  onPressed: _undoStack.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  tooltip: 'Reset rotations',
                  onPressed: _deltas.isEmpty ? null : _reset,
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
                          icon: Icons.rotate_right_rounded,
                          title: 'Select a PDF to rotate pages',
                          subtitle: 'Rotate individual, selected, or all pages losslessly (90°, 180°, 270°).',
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
                          inspector: _buildInspector(s, canExport),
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
            final delta = _deltas[pageNum] ?? 0;
            final selected = _selected.contains(pageNum);
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                if (selected) {
                  _selected.remove(pageNum);
                } else {
                  _selected.add(pageNum);
                }
              }),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected ? scheme.primary : scheme.outline,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: RotatedBox(
                          quarterTurns: delta,
                          child: PdfThumbnailTile(
                            engine: engine,
                            document: s.document,
                            cacheDocumentId: s.cacheId,
                            oneBasedPage: pageNum,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      color: delta != 0
                          ? scheme.primaryContainer.withValues(alpha: 0.65)
                          : scheme.surfaceContainer,
                      child: Row(
                        children: [
                          Text(
                            delta == 0 ? 'p.$pageNum' : 'p.$pageNum (${delta * 90}°)',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Rotate 90° left',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            iconSize: 16,
                            onPressed: () => _rotateTargets([pageNum], -1),
                            icon: const Icon(Icons.rotate_left),
                          ),
                          IconButton(
                            tooltip: 'Rotate 90° right',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            iconSize: 16,
                            onPressed: () => _rotateTargets([pageNum], 1),
                            icon: const Icon(Icons.rotate_right),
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

  Widget _buildInspector(SinglePdfSession s, bool canExport) {
    final hasSel = _selected.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hasSel
                ? '${_selected.length} selected page(s)'
                : '${_deltas.length} page(s) rotated',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Rotate selected',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: hasSel ? () => _rotateTargets(_selected, -1) : null,
                icon: const Icon(Icons.rotate_left, size: 16),
                label: const Text('90° CCW'),
              ),
              OutlinedButton.icon(
                onPressed: hasSel ? () => _rotateTargets(_selected, 1) : null,
                icon: const Icon(Icons.rotate_right, size: 16),
                label: const Text('90° CW'),
              ),
              OutlinedButton(
                onPressed: hasSel ? () => _rotateTargets(_selected, 2) : null,
                child: const Text('180°'),
              ),
              OutlinedButton(
                onPressed: hasSel ? () => _rotateTargets(_selected, 3) : null,
                child: const Text('270° CW'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Rotate all pages',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _rotateAll(-1),
                icon: const Icon(Icons.rotate_left, size: 16),
                label: const Text('All CCW'),
              ),
              OutlinedButton.icon(
                onPressed: () => _rotateAll(1),
                icon: const Icon(Icons.rotate_right, size: 16),
                label: const Text('All CW'),
              ),
              OutlinedButton(
                onPressed: () => _rotateAll(2),
                child: const Text('All 180°'),
              ),
              OutlinedButton(
                onPressed: () => _rotateAll(3),
                child: const Text('All 270°'),
              ),
            ],
          ),
          const SizedBox(height: 16),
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
                  onPressed: _deltas.isEmpty ? null : _reset,
                  child: const Text('Reset'),
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            'Lossless rotation updates PDF page metadata without rasterizing text or vector content.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: canExport ? _export : null,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Export Rotated PDF'),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBar(bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    final hasSel = _selected.isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: hasSel ? 'Rotate selected left' : 'Rotate all left',
            onPressed: () => hasSel
                ? _rotateTargets(_selected, -1)
                : _rotateAll(-1),
            icon: const Icon(Icons.rotate_left),
          ),
          IconButton(
            tooltip: hasSel ? 'Rotate selected right' : 'Rotate all right',
            onPressed: () => hasSel
                ? _rotateTargets(_selected, 1)
                : _rotateAll(1),
            icon: const Icon(Icons.rotate_right),
          ),
          TextButton(
            onPressed: () => hasSel
                ? _rotateTargets(_selected, 2)
                : _rotateAll(2),
            child: const Text('180°'),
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

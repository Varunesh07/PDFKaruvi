import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/utils/page_range_parser.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';

class ExtractPagesScreen extends ConsumerStatefulWidget {
  const ExtractPagesScreen({super.key});

  @override
  ConsumerState<ExtractPagesScreen> createState() => _ExtractPagesScreenState();
}

class _ExtractPagesScreenState extends ConsumerState<ExtractPagesScreen> {
  SinglePdfSession? _session;
  final Set<int> _selected = {}; // 1-based page numbers
  final TextEditingController _rangeController = TextEditingController();
  String? _rangeError;

  @override
  void dispose() {
    _rangeController.dispose();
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
      _rangeController.clear();
      _rangeError = null;
    });
  }

  void _syncRangeText() {
    _rangeController.text = PageRangeParser.formatPages(_selected);
    _rangeError = null;
  }

  void _applyRangeText(String value) {
    final s = _session;
    if (s == null) return;
    if (value.trim().isEmpty) {
      setState(() {
        _selected.clear();
        _rangeError = null;
      });
      return;
    }
    try {
      final parsed = PageRangeParser.parseSelection(
        value,
        maxPage: s.metadata.pageCount,
      );
      setState(() {
        _selected
          ..clear()
          ..addAll(parsed);
        _rangeError = null;
      });
    } on InvalidPageRangeFailure catch (e) {
      setState(() => _rangeError = e.message);
    }
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null || _selected.isEmpty) {
      showErrorSnackBar(context, 'Select at least one page to extract.');
      return;
    }
    final ordered = _selected.toList()..sort();
    final targetPath = await resolveSingleSavePath(
      context,
      ref,
      suggestedName: OutputNamingService.extractOutputName(s.metadata.fileName),
      extension: 'pdf',
      openInputPaths: [s.metadata.path],
    );
    if (targetPath == null || !mounted) return;

    final engine = ref.read(pdfEngineServiceProvider);
    final fileAccess = ref.read(fileAccessServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'Extract Pages',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final staging = p.join(jobDir.path, 'extracted.pdf');
          final plan = [
            for (final pg in ordered)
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
            toolName: 'Extract Pages',
            outputPaths: [targetPath],
            totalBytes: written,
            itemCount: ordered.length,
            itemLabel: 'pages',
            elapsed: sw.elapsed,
            primaryDirectory: p.dirname(targetPath),
          );
        }, tag: 'extract');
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
    final canExport = s != null && _selected.isNotEmpty && !job.isRunning;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openPdf,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
        const SingleActivator(LogicalKeyboardKey.keyA, control: true): () {
          if (s != null) {
            setState(() {
              _selected.addAll([for (var i = 1; i <= s.metadata.pageCount; i++) i]);
              _syncRangeText();
            });
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Extract Pages'),
            actions: [
              if (s != null)
                IconButton(
                  tooltip: 'Open another PDF',
                  onPressed: job.isRunning ? null : _openPdf,
                  icon: const Icon(Icons.folder_open_outlined),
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
                Expanded(
                  child: s == null
                      ? ToolEmptyState(
                          icon: Icons.file_copy_outlined,
                          title: 'Select a PDF to extract pages',
                          subtitle: 'Pick pages by thumbnail or range (e.g. 1, 3, 5-8).',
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
                          mobileBottomBar: _buildMobileBar(s, canExport),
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
            final isSelected = _selected.contains(pageNum);
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                if (isSelected) {
                  _selected.remove(pageNum);
                } else {
                  _selected.add(pageNum);
                }
                _syncRangeText();
              }),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? scheme.primary : scheme.outline,
                    width: isSelected ? 2 : 1,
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
                          oneBasedPage: pageNum,
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      color: isSelected
                          ? scheme.primaryContainer
                          : scheme.surfaceContainer,
                      child: Row(
                        children: [
                          Checkbox(
                            value: isSelected,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: (v) => setState(() {
                              if (v ?? false) {
                                _selected.add(pageNum);
                              } else {
                                _selected.remove(pageNum);
                              }
                              _syncRangeText();
                            }),
                          ),
                          Text(
                            'Page $pageNum',
                            style: const TextStyle(fontSize: 12),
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${_selected.length} of ${s.metadata.pageCount} selected',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rangeController,
            decoration: InputDecoration(
              labelText: 'Page range',
              hintText: 'e.g. 1, 3, 5-8',
              errorText: _rangeError,
            ),
            onChanged: _applyRangeText,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => setState(() {
                  _selected.addAll([
                    for (var i = 1; i <= s.metadata.pageCount; i++) i,
                  ]);
                  _syncRangeText();
                }),
                child: const Text('Select All'),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  _selected.clear();
                  _syncRangeText();
                }),
                child: const Text('Deselect All'),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  final next = <int>{};
                  for (var i = 1; i <= s.metadata.pageCount; i++) {
                    if (!_selected.contains(i)) next.add(i);
                  }
                  _selected
                    ..clear()
                    ..addAll(next);
                  _syncRangeText();
                }),
                child: const Text('Invert'),
              ),
            ],
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: canExport ? _export : null,
            icon: const Icon(Icons.file_copy_outlined, size: 18),
            label: Text('Extract ${_selected.length} Page(s)'),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileBar(SinglePdfSession s, bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _rangeController,
            decoration: InputDecoration(
              labelText: 'Range (e.g. 1, 3, 5-8)',
              errorText: _rangeError,
            ),
            onChanged: _applyRangeText,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() {
                  if (_selected.length == s.metadata.pageCount) {
                    _selected.clear();
                  } else {
                    _selected.addAll([
                      for (var i = 1; i <= s.metadata.pageCount; i++) i,
                    ]);
                  }
                  _syncRangeText();
                }),
                child: Text(
                  _selected.length == s.metadata.pageCount ? 'None' : 'All',
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  final next = <int>{};
                  for (var i = 1; i <= s.metadata.pageCount; i++) {
                    if (!_selected.contains(i)) next.add(i);
                  }
                  _selected
                    ..clear()
                    ..addAll(next);
                  _syncRangeText();
                }),
                child: const Text('Invert'),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FilledButton(
                  onPressed: canExport ? _export : null,
                  child: Text('Extract (${_selected.length})'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

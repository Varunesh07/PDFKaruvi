import 'dart:io';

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

class SplitPdfScreen extends ConsumerStatefulWidget {
  const SplitPdfScreen({super.key});

  @override
  ConsumerState<SplitPdfScreen> createState() => _SplitPdfScreenState();
}

class _SplitPdfScreenState extends ConsumerState<SplitPdfScreen> {
  SinglePdfSession? _session;
  SplitMode _mode = SplitMode.customRanges;
  final TextEditingController _rangeController = TextEditingController();
  final TextEditingController _groupSizeController = TextEditingController(text: '2');
  bool _exportAsZip = false;
  String? _validationError;
  List<SplitGroup> _previewGroups = const [];

  @override
  void dispose() {
    _rangeController.dispose();
    _groupSizeController.dispose();
    _disposeSession();
    super.dispose();
  }

  void _disposeSession() {
    final s = _session;
    _session = null;
    if (s != null) {
      s.document.dispose();
    }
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
      final total = opened.metadata.pageCount;
      if (total >= 2) {
        final mid = (total / 2).ceil();
        _rangeController.text = '1-$mid, ${mid + 1}-$total';
      } else {
        _rangeController.text = '1';
      }
    });
    _recomputeGroups();
  }

  void _recomputeGroups() {
    final s = _session;
    if (s == null) return;
    try {
      final groupSize = int.tryParse(_groupSizeController.text.trim()) ?? 0;
      final groups = PageRangeParser.buildSplitGroups(
        mode: _mode,
        baseFileName: s.metadata.fileName,
        totalPages: s.metadata.pageCount,
        customRanges: _rangeController.text,
        groupSize: groupSize,
      );
      setState(() {
        _previewGroups = groups;
        _validationError = null;
      });
    } on InvalidPageRangeFailure catch (e) {
      setState(() {
        _previewGroups = const [];
        _validationError = e.message;
      });
    }
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null || _previewGroups.isEmpty) return;

    final fileAccess = ref.read(fileAccessServiceProvider);
    final engine = ref.read(pdfEngineServiceProvider);
    final zipService = ref.read(zipArchiveServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    String? zipTargetPath;
    String? folderTargetPath;

    if (_exportAsZip) {
      zipTargetPath = await resolveSingleSavePath(
        context,
        ref,
        suggestedName: OutputNamingService.splitZipName(s.metadata.fileName),
        extension: 'zip',
        openInputPaths: [s.metadata.path],
      );
      if (zipTargetPath == null || !mounted) return;
    } else {
      folderTargetPath = await resolveOutputDirectory(context, ref);
      if (folderTargetPath == null || !mounted) return;
    }

    final groups = List<SplitGroup>.from(_previewGroups);
    final uniqueNames = OutputNamingService.deduplicateNames(
      groups.map((g) => g.suggestedFileName).toList(),
    );

    if (!_exportAsZip && folderTargetPath != null) {
      final collisions = await fileAccess.findExistingFiles([
        for (final name in uniqueNames) p.join(folderTargetPath, name),
      ]);
      if (collisions.isNotEmpty && mounted) {
        final ok = await confirmOverwriteDialog(context, collisions.first);
        if (!ok) return;
      }
    }

    final result = await coordinator.run(
      toolName: 'Split PDF',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final partPaths = <String>[];
          var totalBytes = 0;

          for (var i = 0; i < groups.length; i++) {
            if (token.isCancelled) throw const OperationCancelledFailure();
            final group = groups[i];
            report(
              ExportProgress(
                stage: 'Creating ${uniqueNames[i]} (${i + 1}/${groups.length})',
                completed: i,
                total: groups.length,
              ),
            );
            final partPath = p.join(jobDir.path, uniqueNames[i]);
            final plan = [
              for (final oneBased in group.oneBasedPages)
                PageSourceRef(
                  sourceKey: s.metadata.path,
                  zeroBasedPageIndex: oneBased - 1,
                ),
            ];
            final written = await engine.exportPagePlan(
              openSources: {s.metadata.path: s.document},
              plan: plan,
              outputPath: partPath,
              cancelToken: token,
            );
            partPaths.add(partPath);
            totalBytes += written;
          }

          if (_exportAsZip && zipTargetPath != null) {
            final zipOut = zipTargetPath;
            final stagingZip = p.join(jobDir.path, 'split_bundle.zip');
            final zipSize = await zipService.createZip(
              filePaths: partPaths,
              outputZipPath: stagingZip,
              onProgress: report,
              cancelToken: token,
            );
            await fileAccess.publishStagedFile(
              stagingPath: stagingZip,
              targetPath: zipOut,
              openInputPaths: [s.metadata.path],
            );
            sw.stop();
            return ExportResult(
              toolName: 'Split PDF',
              outputPaths: [zipOut],
              totalBytes: zipSize,
              itemCount: groups.length,
              itemLabel: 'PDF files in ZIP',
              elapsed: sw.elapsed,
              primaryDirectory: p.dirname(zipOut),
              isZip: true,
            );
          }

          final destDir = Directory(folderTargetPath!);
          await destDir.create(recursive: true);
          final finalPaths = <String>[];
          for (var i = 0; i < partPaths.length; i++) {
            final target = p.join(destDir.path, uniqueNames[i]);
            await fileAccess.publishStagedFile(
              stagingPath: partPaths[i],
              targetPath: target,
              openInputPaths: [s.metadata.path],
            );
            finalPaths.add(target);
          }
          sw.stop();
          return ExportResult(
            toolName: 'Split PDF',
            outputPaths: finalPaths,
            totalBytes: totalBytes,
            itemCount: finalPaths.length,
            itemLabel: 'PDF files',
            elapsed: sw.elapsed,
            primaryDirectory: destDir.path,
          );
        }, tag: 'split');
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
    final s = _session;
    final job = ref.watch(exportCoordinatorProvider);
    final canExport = s != null && _previewGroups.isNotEmpty && !job.isRunning;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _openPdf,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (canExport) _export();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Split PDF'),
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
                          icon: Icons.call_split_rounded,
                          title: 'Select a PDF to split',
                          subtitle: 'Split every page, by custom ranges (e.g. 1-5, 6-12), or into fixed groups.',
                          buttonLabel: 'Select PDF',
                          onPick: _openPdf,
                          onFilesDropped: (paths) =>
                              _openPdf(explicitPath: paths.first),
                        )
                      : ToolWorkspaceLayout(
                          banners: [
                            DocumentFidelityNoticeBanner.fromMetadata(s.metadata),
                          ],
                          content: _buildThumbnails(s),
                          inspector: _buildControls(s, canExport, isMobile: false),
                          mobileBottomBar: _buildMobileBottom(s, canExport),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnails(SinglePdfSession s) {
    final engine = ref.read(pdfEngineServiceProvider);
    final groupForPage = <int, int>{};
    for (var g = 0; g < _previewGroups.length; g++) {
      for (final pg in _previewGroups[g].oneBasedPages) {
        groupForPage.putIfAbsent(pg, () => g + 1);
      }
    }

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
            final partNo = groupForPage[pageNum];
            final scheme = Theme.of(context).colorScheme;
            return Card(
              clipBehavior: Clip.antiAlias,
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
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    color: scheme.surfaceContainer,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('p. $pageNum', style: const TextStyle(fontSize: 12)),
                        if (partNo != null)
                          Text(
                            'Part $partNo',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: scheme.primary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildControls(
    SinglePdfSession s,
    bool canExport, {
    required bool isMobile,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      shrinkWrap: isMobile,
      children: [
        Text(
          s.metadata.fileName,
          style: const TextStyle(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          '${s.metadata.pageCount} page(s)',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        SegmentedButton<SplitMode>(
          segments: const [
            ButtonSegment(value: SplitMode.everyPage, label: Text('All')),
            ButtonSegment(value: SplitMode.customRanges, label: Text('Ranges')),
            ButtonSegment(value: SplitMode.fixedGroups, label: Text('Groups')),
          ],
          selected: {_mode},
          onSelectionChanged: (sel) {
            _mode = sel.first;
            _recomputeGroups();
          },
        ),
        const SizedBox(height: 12),
        if (_mode == SplitMode.customRanges)
          TextField(
            controller: _rangeController,
            decoration: InputDecoration(
              labelText: 'Custom ranges',
              hintText: 'e.g. 1-5, 6-12, 13-20',
              errorText: _validationError,
            ),
            onChanged: (_) => _recomputeGroups(),
          ),
        if (_mode == SplitMode.fixedGroups)
          TextField(
            controller: _groupSizeController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Pages per PDF',
              errorText: _validationError,
            ),
            onChanged: (_) => _recomputeGroups(),
          ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Export as ZIP archive'),
          value: _exportAsZip,
          onChanged: (v) => setState(() => _exportAsZip = v),
        ),
        if (_previewGroups.isNotEmpty) ...[
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Output preview (${_previewGroups.length} PDFs)',
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 6),
          for (final g in _previewGroups.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                '• ${g.suggestedFileName} (${g.oneBasedPages.length}p)',
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (_previewGroups.length > 8)
            Text(
              '… and ${_previewGroups.length - 8} more file(s)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: canExport ? _export : null,
          icon: const Icon(Icons.call_split_rounded, size: 18),
          label: Text(
            _exportAsZip
                ? 'Export ${_previewGroups.length} PDFs as ZIP'
                : 'Export ${_previewGroups.length} PDFs',
          ),
        ),
      ],
    );
  }

  Widget _buildMobileBottom(SinglePdfSession s, bool canExport) {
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
          Row(
            children: [
              Expanded(
                child: Text(
                  _validationError ?? '${_previewGroups.length} output PDF(s)',
                  style: TextStyle(
                    fontSize: 12,
                    color: _validationError != null
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => Padding(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: _buildControls(s, canExport, isMobile: true),
                    ),
                  );
                },
                child: const Text('Options'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: canExport ? _export : null,
              icon: const Icon(Icons.call_split_rounded, size: 18),
              label: Text(
                _exportAsZip
                    ? 'Export ZIP (${_previewGroups.length})'
                    : 'Split into ${_previewGroups.length} PDFs',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_failure.dart';
import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import '../../core/utils/output_naming_service.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../core/widgets/single_pdf_session.dart';
import '../settings/settings_provider.dart';

class PdfToImageScreen extends ConsumerStatefulWidget {
  const PdfToImageScreen({super.key});

  @override
  ConsumerState<PdfToImageScreen> createState() => _PdfToImageScreenState();
}

class _PdfToImageScreenState extends ConsumerState<PdfToImageScreen> {
  SinglePdfSession? _session;
  final Set<int> _selected = {};
  bool _allPages = true;
  late ImageExportFormat _format;
  late int _dpi;
  bool _exportAsZip = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _format = settings.defaultImageFormat;
    _dpi = settings.defaultImageDpi;
  }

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
      _allPages = true;
      _selected.clear();
    });
  }

  List<int> _targetPages(SinglePdfSession s) {
    if (_allPages) {
      return [for (var i = 1; i <= s.metadata.pageCount; i++) i];
    }
    return _selected.toList()..sort();
  }

  Future<void> _export() async {
    final s = _session;
    if (s == null) return;
    final pages = _targetPages(s);
    if (pages.isEmpty) {
      showErrorSnackBar(context, 'Select at least one page to convert.');
      return;
    }

    String? zipTargetPath;
    String? folderTargetPath;
    if (_exportAsZip) {
      zipTargetPath = await resolveSingleSavePath(
        context,
        ref,
        suggestedName: OutputNamingService.imagesZipName(s.metadata.fileName),
        extension: 'zip',
        openInputPaths: [s.metadata.path],
      );
      if (zipTargetPath == null || !mounted) return;
    } else {
      folderTargetPath = await resolveOutputDirectory(context, ref);
      if (folderTargetPath == null || !mounted) return;
    }

    final fileAccess = ref.read(fileAccessServiceProvider);

    if (!_exportAsZip && folderTargetPath != null) {
      final expectedNames = OutputNamingService.deduplicateNames([
        for (final pg in pages)
          OutputNamingService.renderedImageName(
            baseFileName: s.metadata.fileName,
            oneBasedPage: pg,
            totalPages: s.metadata.pageCount,
            extension: _format.extension,
          ),
      ]);
      final collisions = await fileAccess.findExistingFiles([
        for (final name in expectedNames) p.join(folderTargetPath, name),
      ]);
      if (collisions.isNotEmpty && mounted) {
        final ok = await confirmOverwriteDialog(context, collisions.first);
        if (!ok) return;
      }
    }

    final options = PdfToImageOptions(
      format: _format,
      dpi: _dpi,
      exportAsZip: _exportAsZip,
    );
    final service = ref.read(pdfToImageServiceProvider);
    final zipService = ref.read(zipArchiveServiceProvider);
    final temp = ref.read(tempFileManagerProvider);
    final coordinator = ref.read(exportCoordinatorProvider.notifier);

    final result = await coordinator.run(
      toolName: 'PDF to Image',
      task: (report, token) async {
        final sw = Stopwatch()..start();
        return temp.withJobDir((jobDir) async {
          final rendered = await service.renderPages(
            doc: s.document,
            sourceFileName: s.metadata.fileName,
            oneBasedPages: pages,
            options: options,
            outputDir: jobDir.path,
            onProgress: report,
            cancelToken: token,
          );
          if (token.isCancelled) throw const OperationCancelledFailure();

          final notes = rendered.anyClamped
              ? const [
                  'One or more oversized pages were capped to 6000 px on the longest edge to keep memory safe.',
                ]
              : const <String>[];

          if (_exportAsZip && zipTargetPath != null) {
            final zipOut = zipTargetPath;
            final stagingZip = p.join(jobDir.path, 'images.zip');
            final zipBytes = await zipService.createZip(
              filePaths: rendered.paths,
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
              toolName: 'PDF to Image',
              outputPaths: [zipOut],
              totalBytes: zipBytes,
              itemCount: rendered.paths.length,
              itemLabel: '${_format.label} images in ZIP',
              elapsed: sw.elapsed,
              primaryDirectory: p.dirname(zipOut),
              isZip: true,
              notes: notes,
            );
          }

          final destDir = Directory(folderTargetPath!);
          await destDir.create(recursive: true);
          final finalPaths = <String>[];
          for (final imgPath in rendered.paths) {
            final target = p.join(destDir.path, p.basename(imgPath));
            await fileAccess.publishStagedFile(
              stagingPath: imgPath,
              targetPath: target,
              openInputPaths: [s.metadata.path],
            );
            finalPaths.add(target);
          }
          sw.stop();
          return ExportResult(
            toolName: 'PDF to Image',
            outputPaths: finalPaths,
            totalBytes: rendered.totalBytes,
            itemCount: finalPaths.length,
            itemLabel: '${_format.label} images',
            elapsed: sw.elapsed,
            primaryDirectory: destDir.path,
            notes: notes,
          );
        }, tag: 'pdf2img');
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
    final count = s == null ? 0 : (_allPages ? s.metadata.pageCount : _selected.length);
    final canExport = s != null && count > 0 && !job.isRunning;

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
            title: const Text('PDF to Image'),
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
                          icon: Icons.photo_library_outlined,
                          title: 'Select a PDF to convert to images',
                          subtitle: 'Export all or selected pages as PNG or JPEG at 72, 150, or 300 DPI.',
                          buttonLabel: 'Select PDF',
                          onPick: _openPdf,
                          onFilesDropped: (paths) =>
                              _openPdf(explicitPath: paths.first),
                        )
                      : ToolWorkspaceLayout(
                          content: _buildGrid(s),
                          inspector: _buildControls(s, count, canExport, isMobile: false),
                          mobileBottomBar: _buildMobileBottom(s, count, canExport),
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
            final isSelected = _allPages || _selected.contains(pageNum);
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() {
                if (_allPages) {
                  _allPages = false;
                  _selected
                    ..clear()
                    ..add(pageNum);
                } else if (_selected.contains(pageNum)) {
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
                          ? scheme.primaryContainer.withValues(alpha: 0.5)
                          : scheme.surfaceContainer,
                      child: Row(
                        children: [
                          Text(
                            'Page $pageNum',
                            style: const TextStyle(fontSize: 12),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'Preview page',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            iconSize: 16,
                            onPressed: () => showPdfPagePreviewDialog(
                              context: context,
                              engine: engine,
                              filePath: s.metadata.path,
                              title: s.metadata.fileName,
                              initialPage: pageNum,
                            ),
                            icon: const Icon(Icons.visibility_outlined),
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

  Widget _buildControls(
    SinglePdfSession s,
    int count,
    bool canExport, {
    required bool isMobile,
  }) {
    final previewName = OutputNamingService.renderedImageName(
      baseFileName: s.metadata.fileName,
      oneBasedPage: 1,
      totalPages: s.metadata.pageCount,
      extension: _format.extension,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      shrinkWrap: isMobile,
      children: [
        Text(
          '$count of ${s.metadata.pageCount} page(s)',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('All pages')),
            ButtonSegment(value: false, label: Text('Selected')),
          ],
          selected: {_allPages},
          onSelectionChanged: (sel) => setState(() => _allPages = sel.first),
        ),
        const SizedBox(height: 14),
        const Text('Output format', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SegmentedButton<ImageExportFormat>(
          segments: const [
            ButtonSegment(value: ImageExportFormat.png, label: Text('PNG')),
            ButtonSegment(value: ImageExportFormat.jpeg, label: Text('JPEG')),
          ],
          selected: {_format},
          onSelectionChanged: (sel) => setState(() => _format = sel.first),
        ),
        const SizedBox(height: 14),
        const Text('Resolution', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 72, label: Text('72 DPI')),
            ButtonSegment(value: 150, label: Text('150 DPI')),
            ButtonSegment(value: 300, label: Text('300 DPI')),
          ],
          selected: {_dpi},
          onSelectionChanged: (sel) => setState(() => _dpi = sel.first),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Export as ZIP archive'),
          value: _exportAsZip,
          onChanged: (v) => setState(() => _exportAsZip = v),
        ),
        Text(
          'Example: $previewName',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: canExport ? _export : null,
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: Text(
            _exportAsZip ? 'Export $count Images (ZIP)' : 'Export $count Images',
          ),
        ),
      ],
    );
  }

  Widget _buildMobileBottom(SinglePdfSession s, int count, bool canExport) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outline)),
      ),
      child: Row(
        children: [
          TextButton(
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => _buildControls(s, count, canExport, isMobile: true),
              );
            },
            child: Text('${_format.label} · $_dpi DPI'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: canExport ? _export : null,
            child: Text('Export ($count)'),
          ),
        ],
      ),
    );
  }
}

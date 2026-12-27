import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/app_failure.dart';
import '../models/pdf_models.dart';
import 'file_access_service.dart';
import 'image_to_pdf_service.dart';
import 'pdf_engine_service.dart';
import 'pdf_to_image_service.dart';
import 'temp_file_manager.dart';
import 'thumbnail_cache_service.dart';
import 'zip_archive_service.dart';

/// Application-wide singleton service providers.
final tempFileManagerProvider = Provider<TempFileManager>(
  (ref) => TempFileManager(),
);

final thumbnailCacheProvider = Provider<ThumbnailCacheService>((ref) {
  final cache = ThumbnailCacheService();
  ref.onDispose(cache.clear);
  return cache;
});

final pdfEngineServiceProvider = Provider<PdfEngineService>(
  (ref) => PdfEngineService(thumbnailCache: ref.watch(thumbnailCacheProvider)),
);

final imageToPdfServiceProvider = Provider<ImageToPdfService>(
  (ref) => ImageToPdfService(pdfEngine: ref.watch(pdfEngineServiceProvider)),
);

final pdfToImageServiceProvider = Provider<PdfToImageService>(
  (ref) => PdfToImageService(pdfEngine: ref.watch(pdfEngineServiceProvider)),
);

final zipArchiveServiceProvider = Provider<ZipArchiveService>(
  (ref) => const ZipArchiveService(),
);

final fileAccessServiceProvider = Provider<FileAccessService>(
  (ref) => FileAccessService(tempFileManager: ref.watch(tempFileManagerProvider)),
);

/// Global export state enforcing a single concurrent export operation.
class ExportJobState {
  const ExportJobState({
    this.isRunning = false,
    this.progress,
    this.toolName,
    this.lastResult,
    this.lastFailure,
  });

  final bool isRunning;
  final ExportProgress? progress;
  final String? toolName;
  final ExportResult? lastResult;
  final AppFailure? lastFailure;

  ExportJobState copyWith({
    bool? isRunning,
    ExportProgress? progress,
    String? toolName,
    ExportResult? lastResult,
    AppFailure? lastFailure,
    bool clearError = false,
  }) => ExportJobState(
    isRunning: isRunning ?? this.isRunning,
    progress: progress ?? this.progress,
    toolName: toolName ?? this.toolName,
    lastResult: lastResult ?? this.lastResult,
    lastFailure: clearError ? null : (lastFailure ?? this.lastFailure),
  );
}

class ExportCoordinator extends Notifier<ExportJobState> {
  CancellationToken? _activeToken;

  @override
  ExportJobState build() => const ExportJobState();

  /// Runs an export task exclusively. Rejects duplicate concurrent requests.
  Future<ExportResult?> run({
    required String toolName,
    required Future<ExportResult> Function(
      void Function(ExportProgress progress) reportProgress,
      CancellationToken token,
    ) task,
  }) async {
    if (state.isRunning) {
      throw const ExportAlreadyRunningFailure();
    }
    final token = CancellationToken();
    _activeToken = token;
    state = ExportJobState(
      isRunning: true,
      toolName: toolName,
      progress: const ExportProgress(stage: 'Preparing...', completed: 0, total: 1),
    );
    try {
      final result = await task((progress) {
        if (!token.isCancelled) {
          state = state.copyWith(progress: progress);
        }
      }, token);
      state = ExportJobState(
        isRunning: false,
        toolName: toolName,
        lastResult: result,
      );
      return result;
    } catch (e) {
      final failure = mapToAppFailure(e);
      state = ExportJobState(
        isRunning: false,
        toolName: toolName,
        lastFailure: failure,
      );
      return null;
    } finally {
      _activeToken = null;
    }
  }

  void cancel() {
    _activeToken?.cancel();
  }

  void clear() {
    if (!state.isRunning) {
      state = const ExportJobState();
    }
  }
}

final exportCoordinatorProvider =
    NotifierProvider<ExportCoordinator, ExportJobState>(ExportCoordinator.new);

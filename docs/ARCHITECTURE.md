# System Architecture — PDF Karuvi

**Pattern:** Feature-oriented layered architecture (UI → Riverpod Controllers → Core Services → PDF/Image Engines & Platform Adapters).  
**No backend, no database, no REST API.** All interfaces documented below are internal Dart service contracts.

---

## 1. High-Level Architecture Diagram

```mermaid
flowchart TB
    subgraph UI["Presentation Layer (Flutter Material 3)"]
        Home["Home Screen\n(Organize / Convert)"]
        Tools["8 Tool Screens\n(Merge, Split, Extract, Remove,\nReorder, Rotate, Img2PDF, PDF2Img)"]
        Settings["Settings Screen\n(Theme, Defaults, About)"]
        SharedUI["Shared Widgets\n(ThumbnailGrid, DropZone,\nRangeInput, ExportSheet, SuccessView)"]
    end

    subgraph State["State Layer (Riverpod)"]
        Controllers["Tool Notifiers\n(Selection, Order, Rotations,\nUndo/Redo, Progress, Cancel)"]
        PrefsState["Settings Notifier"]
    end

    subgraph Services["Core Services Layer (Pure Dart / Platform-Agnostic)"]
        PdfSvc["PdfEngineService\n(load, metadata, render, merge,\nsplit, extract, remove, reorder, rotate)"]
        ImgPdfSvc["ImageToPdfService\n(EXIF, resize, layout, PDF gen)"]
        PdfImgSvc["PdfToImageService\n(batched render, PNG/JPEG encode)"]
        RangeSvc["PageRangeParser\n(parse, validate, normalize)"]
        FileSvc["FileAccessService\n(import, stage, safe write, overwrite check)"]
        ZipSvc["ZipArchiveService\n(streaming ZIP builder)"]
        NameSvc["OutputNamingService\n(predictable filenames, Tamil/Unicode safe)"]
        TempSvc["TempFileManager\n(scoped dirs, guaranteed cleanup)"]
        CacheSvc["ThumbnailCacheService\n(bounded LRU memory cache)"]
        JobSvc["ExportCoordinator\n(mutex, progress stream, cancellation)"]
    end

    subgraph Engines["Native & Dart Engines"]
        Pdfrx["pdfrx / pdfrx_engine\n(PDFium FFI)"]
        DartPdf["pdf + image\n(pure Dart)"]
        Archive["archive"]
    end

    subgraph Platform["Platform Adapters"]
        Win["Windows Adapter\n(desktop_drop, native save,\nopen folder, shortcuts)"]
        And["Android Adapter\n(SAF / content URIs, share_plus,\nback navigation, safe areas)"]
    end

    UI --> State
    State --> Services
    PdfSvc --> Pdfrx
    PdfImgSvc --> Pdfrx
    PdfImgSvc --> DartPdf
    ImgPdfSvc --> DartPdf
    ZipSvc --> Archive
    FileSvc --> Platform
    TempSvc --> FileSvc
```

---

## 2. Project Directory Layout

```text
pdf_karuvi/
├── android/                  # Android app config (com.varunesh.pdfkaruvi, API 24+, arm64-v8a)
├── windows/                  # Windows x64 runner config & icon
├── assets/
│   ├── icons/                # App icon source (PDF page + subtle tool motif)
│   └── branding/             # Monochrome mark & wordmark assets
├── lib/
│   ├── main.dart             # Entry point, pdfrxFlutterInitialize(), ProviderScope
│   ├── app/
│   │   ├── app.dart          # MaterialApp, theme mode, localization
│   │   ├── router.dart       # Lightweight declarative route map (10 routes)
│   │   └── theme/            # Muted PDF red palette, light/dark ColorScheme, typography
│   ├── core/
│   │   ├── errors/           # AppFailure sealed class & user-facing error mapper
│   │   ├── models/           # PdfDocInfo, PageSpec, ExportResult, ImageItem, Settings
│   │   ├── services/         # All core services listed in Section 3
│   │   ├── utils/            # PageRangeParser, OutputNamingService, FileSizeFormatter
│   │   └── widgets/          # FileDropZone, ThumbnailTile, RangeTextField, ProgressDialog
│   ├── features/
│   │   ├── home/
│   │   ├── merge_pdf/
│   │   ├── split_pdf/
│   │   ├── extract_pages/
│   │   ├── remove_pages/
│   │   ├── reorder_pages/
│   │   ├── rotate_pages/
│   │   ├── image_to_pdf/
│   │   ├── pdf_to_image/
│   │   └── settings/
│   └── platform/
│       ├── platform_file_adapter.dart
│       ├── windows/          # Explorer reveal, keyboard bindings, desktop drop
│       └── android/          # Share-sheet, content URI copy-to-temp lifecycle
├── test/                     # Unit & widget tests
├── integration_test/         # End-to-end tests across all 8 operations
├── docs/                     # Phase 0 & 0A design/validation docs
├── scripts/                  # Build, checksum, Inno Setup packaging scripts
├── .github/workflows/        # CI check, Windows/Android release workflows
├── pubspec.yaml
├── README.md
└── LICENSE
```

---

## 3. Internal Service Interfaces

### 3.1 `PdfEngineService`
Single gateway for all PDFium-backed operations. Prevents any duplicated PDF logic across tools.
- `Future<PdfDocumentHandle> openDocument(String path, {Future<String?> Function()? passwordProvider})`
- `Future<PdfMetadata> extractMetadata(PdfDocumentHandle doc)` (page count, per-page size/rotation, encrypted flag, signature count, outline count, form/annotation presence)
- `Future<Uint8List?> renderThumbnail(PdfDocumentHandle doc, int pageNumber, {required int maxDimension, int quarterTurnsOverride = 0})`
- `Future<ExportArtifact> exportPagePlan({required List<PageSourceRef> plan, required String outputPath, required ProgressSink progress, CancelToken? cancelToken})`
  - Unifies **Merge**, **Split** (called per group), **Extract**, **Remove**, **Reorder**, and **Rotate** into a single deterministic pipeline!
  - Every `PageSourceRef` contains: `(sourceDocumentHandle, zeroBasedPageIndex, additionalQuarterTurns)`.
- `Future<bool> validateOutputPdf(String path, {required int expectedPageCount})`

### 3.2 `ImageToPdfService`
- `Future<ImageItemMeta> inspectImage(String path)` (format check, decoded dimensions after EXIF orientation, file size)
- `Future<ExportArtifact> buildPdf({required List<ImageExportItem> items, required ImageToPdfOptions options, required String outputPath, required ProgressSink progress, CancelToken? cancelToken})`

### 3.3 `PdfToImageService`
- `Future<List<ExportArtifact>> renderPages({required PdfDocumentHandle doc, required List<int> oneBasedPages, required PdfToImageOptions options, required String outputDir, required ProgressSink progress, CancelToken? cancelToken})`
  - Renders sequentially / in bounded batches (max 1–2 pages in flight at target DPI) to prevent OOM.

### 3.4 `FileAccessService` & `PlatformFileAdapter`
- `pickPdfFiles({bool allowMultiple})`
- `pickImageFiles({bool allowMultiple})`
- `pickOutputDirectory()`
- `pickSaveFile({required String suggestedName, required String extension})`
- `writeSafely({required String targetPath, required Future<void> Function(String stagingPath) producer, required bool allowOverwrite})`
- `openFile(String path)`
- `openContainingFolder(String path)` (Windows)
- `shareFiles(List<String> paths, {String? mimeType})` (Android)

### 3.5 `TempFileManager`
- Allocates unique session subdirectory under `getTemporaryDirectory()/pdf_karuvi/<jobId>/`.
- Cleans up session directory in `finally` blocks after success, error, or cancellation.
- Runs stale-temp sweep on application startup to recover from prior crashes.

### 3.6 `ThumbnailCacheService`
- Bounded LRU memory cache keyed by `(docId, pageNumber, quarterTurns, bucketSize)`.
- Default budget: capped entry count (e.g., 80 thumbnails desktop / 40 thumbnails mobile) or ~32 MiB byte ceiling.
- Automatically evicted when switching documents or receiving OS memory pressure warnings.

### 3.7 `ExportCoordinator`
- Enforces single active export operation at a time (mutex preventing duplicate concurrent exports).
- Exposes `AsyncValue<ExportState>` with phase label, `completed / total` counts, cancel action, and structured `AppFailure`.

---

## 4. Platform-Specific Differences

| Concern | Windows (x64) | Android (ARM64) |
|---------|---------------|-----------------|
| File Import | Native file dialog + `desktop_drop` drag-and-drop | System SAF document picker (`file_picker`); no broad storage permissions |
| Input URI Handling | Direct filesystem paths | Content URIs copied lazily into job-scoped temp file only when needed for PDFium FFI random access; deleted on close |
| File Export | Native save-as dialog or configured default directory | SAF save / folder export or app-owned export dir + `share_plus` share-sheet |
| Post-Export | Open file, Open folder in Explorer | Open file (system viewer), Share via Android share sheet |
| Navigation | Optional compact sidebar + workspace pane | Bottom action bar, back-button handling, 2-column grid |
| Keyboard Shortcuts | `Ctrl+O` open, `Ctrl+S` export, `Ctrl+Z` / `Ctrl+Y` undo/redo, `Delete` remove selection | N/A (touch gestures & toolbar actions) |

---

## 5. Error Handling Strategy

All service failures map into a sealed `AppFailure` hierarchy:
- `CorruptOrUnsupportedPdfFailure`
- `EncryptedPasswordRequiredFailure` / `InvalidPasswordFailure`
- `EmptySelectionFailure` / `InvalidPageRangeFailure`
- `InsufficientStorageFailure`
- `PermissionDeniedFailure` / `FileAccessFailure`
- `UnsupportedImageFormatFailure`
- `OutputValidationFailure`
- `OperationCancelledFailure`
- `ExportAlreadyRunningFailure`

No raw stack traces or document content are ever logged or shown as primary UI messages. Errors present a clear explanation and actionable recovery option.

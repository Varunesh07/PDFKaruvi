# Implementation Progress — PDF Karuvi (PDF கருவி)

**Updated:** 2026-12-27  
**Status:** Official stable release **`v1.0.0` PUBLISHED** on public repository `https://github.com/Varunesh07/PDFKaruvi` (`release` run `52069756406`, `publish` run `52070903078`). All live links, checksums, production Android signature (`RSA 4096-bit`, `v2`), offline permissions, and Windows PDFium DLLs verified.

---

## Phase 1 — Application Foundation
- **Completed:**
  - Scaffolded Flutter project (`com.varunesh.pdfkaruvi`, targets: `android`, `windows`) preserving `docs/` and `poc/`.
  - Installed Android NDK **`28.2.13676358`** (default required by Flutter `3.50.0` + `native_toolchain_c` for `pdfrx_pdfium_gate.c`).
  - Pinned validated dependencies (`pdfrx 3.9.1`, `pdfrx_engine 0.11.1`, `pdfium_dart 0.4.5`, `pdf 3.14.0`, `image 4.15.1`, `file_picker 13.6.3`, `desktop_drop 0.8.4`, `share_plus 13.3.1`, `archive 4.8.3`, `flutter_riverpod 3.5.0`, `shared_preferences 2.5.6`, `open_filex 4.7.0`).
  - Generated original PDF Karuvi app icons & branding (`scripts/generate_icons.dart` → `assets/`, Android mipmaps `mdpi`–`xxxhdpi`, Windows multi-size `app_icon.ico`).
  - Built muted PDF-red Material 3 light/dark/system themes (`lib/app/theme/app_theme.dart`).
  - Built responsive `HomeScreen` (exact 8 tools: 6 Organize PDF, 2 Convert PDF) and minimal local `SettingsScreen`.
  - Built core services: `PdfEngineService` (unified `createNew()` structural export pipeline, streaming `saveTo()`, LRU thumbnails, `FPDF_GetSignatureCount`, BGRA8888 handling), `ImageToPdfService`, `PdfToImageService`, `FileAccessService` (streaming Android `content://` URI support via `file_picker 13.6.3`), `TempFileManager`, `ZipArchiveService`, `ExportCoordinator`, `PageRangeParser`, `OutputNamingService`, `ImageLayoutMath`.
  - Built reusable shared UI components & `single_pdf_session.dart`.
  - Created GitHub Actions CI (`.github/workflows/ci.yml`) and draft release (`.github/workflows/release.yml`) workflows early.
- **Tests executed:** `flutter analyze --no-fatal-infos` (exit `0`, 0 errors, 0 warnings); `test/unit/core_utils_test.dart` (`14/14` passed); `test/widget_test.dart` (`3/3` passed).
- **Bugs discovered & fixed:**
  - `file_picker 13.6.3` breaking API changes (`pickFile()`/`pickFiles()` returning `List<PlatformFile>` with `readAsByteStream()`, `saveFileFromStream()`, `pickDirectory()` returning `Uri?`). Updated `FileAccessService` and `resolveSingleSavePath`.
  - Mobile `390×844` `HomeScreen` AppBar title `70 px` overflow. Fixed with `Expanded` + ellipsis.
  - `repo.maven.apache.org` HTTP `429` rate limit during initial Android build; verified build using Google's official Maven Central GCS mirror via temporary init script (not committed to repo).
  - First APK inspection caught transitive `READ_MEDIA_IMAGES`/`VIDEO`/`AUDIO` + `READ_EXTERNAL_STORAGE` permissions and orphan `armeabi-v7a`/`x86_64` plugin `.so` files. Hardened `AndroidManifest.xml` (`tools:node="remove"`) and added `abiFilters = ["arm64-v8a"]`.
- **Pending:** Remote GitHub Actions Windows x64 execution (no Windows host in sandbox); physical device testing.

## Phase 2 — PDF Organization Tools
- **Completed:** Implemented all 6 tools (`MergePdfScreen`, `SplitPdfScreen`, `ExtractPagesScreen`, `RemovePagesScreen`, `ReorderPagesScreen`, `RotatePagesScreen`) using the shared `PdfEngineService.exportPagePlan()` (`PdfDocument.createNew()`) pipeline.
- **Tests executed:** End-to-end integration tests verifying page counts, ordering, rotations, text preservation, dimensions, empty-PDF guard, and permanent regression test reproducing upstream `pdfrx_engine 0.11.1` trailing-page deletion bug (`5/4` pages) and proving `PdfEngineService` returns `4`.
- **Bugs discovered & fixed:**
  - Null-promotion compiler errors for `zipTargetPath` inside async closures in `SplitPdfScreen`. Fixed by binding non-null local `zipOut`.
  - Deprecated `onReorder` replaced with `onReorderItem` in `MergePdfScreen`.

## Phase 3 — Conversion Tools
- **Completed:** Implemented `ImageToPdfScreen` (JPG/JPEG/PNG/WebP, previews, drag-drop reorder, EXIF orientation, A4/A3/Letter/Original, orientation, margins, fit/fill, lossless PNG alpha) and `PdfToImageScreen` (all/selected, PNG/JPEG, 72/150/300 DPI, preview, predictable filenames, folder or ZIP, Android share-sheet).
- **Tests executed:** Verified in `test/integration/pdf_fidelity_and_regression_test.dart` (EXIF-90 `400×200` → baked `200×400`, transparent PNG alpha detected & preserved, WebP & JPG decoded, `150 DPI` A4 rendered to exact `1240×1754` px).
- **Bugs discovered & fixed:** Null-promotion error for `zipTargetPath` in `PdfToImageScreen`; replaced `onReorder` with `onReorderItem` in `ImageToPdfScreen`.

## Phase 4 — Cross-Platform Refinement
- **Completed:**
  - Adaptive desktop split workspace (inspector panel + drag-and-drop drop zone + keyboard shortcuts `Ctrl+O`/`S`/`Z`/`Y`/`A`) vs. mobile touch layout (2-col home grid, long-press drag reorder, bottom action bars, modal options sheets, safe areas).
  - Streaming Android `content://` URI import (`readAsByteStream()`) & `share_plus` post-export sharing; Windows Explorer reveal (`explorer.exe /select,`).
  - Digital signature warning & bookmark/outline notice banners; cooperative export cancellation; single-flight export mutex; startup temp sweep.
- **Pending:** Live interactive verification on Windows 10/11 desktop and physical Android ARM64 device.

## Phase 5 — Quality Assurance
- **Completed:**
  - Unit tests (`14/14` PASS), Widget tests (`3/3` PASS), Fidelity + Regression + 8-Op integration tests (`3/3` PASS), `flutter analyze --no-fatal-infos` (0 errors, 0 warnings).
  - Rich PDF fidelity check across hyperlinks, annotations, AcroForm widgets, bookmarks/outlines, metadata, mixed sizes/orientations, embedded fonts, vector graphics, and transparent PNGs.
  - Large-document & image-heavy synthetic timing checks (`10p`, `100p`, `500p` text+vector, `50p` image-heavy) via `poc/bin/large_doc_check.dart`.
- **Key findings documented:**
  - `desktop_drop 0.8.4` emits a Flutter KGP deprecation warning (planned future Flutter breaking change; pinned due to `cross_file ^0.4.0` conflict with `file_picker 13.6.3` & `share_plus 13.3.1`).
  - Shared XObject image streams duplicate per page during `FPDF_ImportPages` (`50p` image-heavy fixture grew `40 KB` → `1.18 MB`).
- **Pending:** Physical Android ARM64 & Windows x64 runtime testing, AOT release performance benchmarks on target devices, signed PDF positive test (`sigCount > 0`), password-protected PDF interactive test.

## Phase 6 — Packaging & Documentation
- **Completed:** `README.md`, `LICENSE` (MIT), `THIRD_PARTY_NOTICES.md`, `CHANGELOG.md`, `scripts/pdf_karuvi.iss` (Inno Setup), `.github/workflows/ci.yml`, `.github/workflows/release.yml`, updated `docs/RISKS_AND_LIMITATIONS.md`.
- **Pending:** Windows `.exe` installer & portable ZIP artifacts (require Windows runner), final screenshots from live device/desktop, explicit approval before publishing GitHub Release.

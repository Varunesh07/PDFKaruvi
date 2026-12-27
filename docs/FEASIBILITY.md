# Feasibility Study & Environment Audit — PDF Karuvi

**Audit Date:** 2026-12-26  
**Workspace:** `/home/antigravity/Varunesh07/PDFKaruvi` (empty git repository, `main` branch, no commits yet)

---

## 1. Development Environment Audit

| Component | Status | Observed Details |
|-----------|--------|------------------|
| **Host OS** | Linux | Ubuntu 24.04.5 LTS (`x86_64`, kernel `6.18.65`), 15 GiB RAM, 85 GiB free disk |
| **Flutter SDK** | Available | `Flutter 3.50.0` (stable, rev `ab2912035e`, 2026-11-09) at `/opt/flutter` |
| **Dart SDK** | Available | `Dart 3.14.0`, DevTools `2.61.0` |
| **Java / JDK** | Available | OpenJDK `21.0.13.0.3` at `/usr/lib/jvm/java-21-openjdk-amd64` |
| **Android SDK** | Available | `/opt/android-sdk` — Platforms: `android-34`, `android-35`, `android-36`; Build Tools: `33.0.2`, `34.0.0`, `35.0.0`; licenses accepted |
| **Android NDK** | **Missing** | No `ndk/` directory under `/opt/android-sdk` (required by `pdfium_dart` native build hook to compile `pdfrx_pdfium_gate.c` for Android) |
| **Android Devices / Emulators** | **Unavailable** | `adb devices -l` empty; no AVDs in `~/.android/avd` |
| **Linux Desktop Toolchain** | Incomplete | `clang 18.1.3`, `cmake 3.28.3`, `ninja 1.11.1`, `pkg-config 1.8.1` present; **missing `libgtk-3-dev`** (required for `flutter build linux`) |
| **Windows Desktop Toolchain** | **Unavailable** | Linux host — no Windows SDK, MSVC / Visual Studio C++ Build Tools, or Inno Setup (`iscc.exe`) |
| **Git** | Available | `git 2.56.1` |
| **PDF CLI Inspection Tools** | Absent | No `pdfinfo`, `pdftotext`, `qpdf`, `mutool`, or `gs` installed |

> **Impact on Validation:** On this host, pure Dart VM PoC validation using `pdfrx_engine` + `pdfium_dart` (`linux-x64` PDFium binary) can run natively and programmatically. **Windows x64 builds/tests and Android ARM64 runtime/device tests cannot execute directly in this Linux sandbox**; Windows and Android CI builds will rely on GitHub Actions (`windows-latest` and `ubuntu-latest` with Android NDK).

---

## 2. Core PDF Engine Feasibility Assessment

The proposed engine (`pdfrx` / `pdfrx_engine` + `pdfium_dart` backed by PDFium) was inspected against official source code and pub.dev metadata (`pdfrx 3.9.1`, `pdfrx_engine 0.11.1`, `pdfium_dart 0.4.5`, published December 2026).

### Key Findings

1. **Structural PDF manipulation is genuinely supported (no rasterization):**
   - `pdfrx_engine` (`lib/src/native/pdfrx_pdfium.dart`) wraps real PDFium C APIs inside `_DocumentPageArranger`:
     - Cross-document page import (`FPDF_ImportPagesByIndex` / `FPDF_ImportPages`)
     - Page reordering (`FPDF_MovePages`)
     - Page deletion (`FPDFPage_Delete`)
     - Non-destructive page rotation (`FPDFPage_SetRotation`)
     - Incremental/full save (`FPDF_SaveAsCopy` via `encodePdf()` and chunked streaming `saveTo()` with 64 KiB Dart buffer bound and cancellation token)
2. **Prebuilt PDFium binaries & integrity verification:**
   - `pdfium_dart 0.4.5` build hook (`hook/build.dart`) downloads `bblanchon/pdfium-binaries` release `chromium%2F8125` and **verifies pinned SHA-256 checksums** (`pdfium-android-arm64.tgz`, `pdfium-win-x64.tgz`, `pdfium-linux-x64.tgz`, etc.).
   - Bundled automatically via Dart **Native Assets** (no manual DLL/`.so` copying).
3. **Important build requirement discovered (`pdfrx_pdfium_gate`):**
   - `pdfium_dart` compiles a tiny C library (`src/pdfrx_pdfium_gate.c`) via `native_toolchain_c` on **every** native target to prevent concurrent multi-engine PDFium access.
   - Requires: **MSVC / Visual Studio C++ Build Tools + Windows SDK + Windows Developer Mode (symlinks)** on Windows; **Android NDK** on Android.
4. **Important SDK / dependency findings:**
   - `pdfrx 3.9.1` requires **Dart `^3.14.0`** and **Flutter `>=3.50.0`**, matching the installed environment.
   - `pdfrx 3.9.1` uses Flutter's decoupled `material_ui` package (`^1.11.1`) for built-in viewer menus. App-level theme/localizations must be verified for coexistence with Flutter Material widgets.
   - **`cross_file` version conflict detected:** `desktop_drop 0.9.2` requires `cross_file: ^0.4.0`, whereas `file_picker 13.6.3` (`^0.3.5+4`) and `share_plus 13.3.1` (`^0.3.5+2`) require `cross_file ^0.3.x`. Mitigation: pin `desktop_drop: 0.8.4` (`cross_file: ^0.3.4+2`) or evaluate `super_drag_and_drop: 0.9.1` as fallback.
5. **Hybrid Image-to-PDF recommendation:**
   - `pdfrx_engine.createFromJpegData()` only embeds JPEG bytes on a page of specified `width × height` with no built-in margin, fit/fill, or lossless PNG support.
   - Using `pdf 3.14.0` (`package:pdf/widgets.dart` or `pdf` low-level `PdfImage`) alongside `image 4.15.1` enables **EXIF orientation baking** (`bakeOrientation`), **WebP/PNG/JPEG decoding**, **lossless PNG embedding** (no forced JPEG re-encoding), **exact margins**, **fit/fill framing**, and **A4/A3/Letter/original page sizing** cleanly.
6. **Edge case to test in PoC:**
   - Inspecting `_DocumentPageArranger.doShufflePagesInPlace()` revealed it tracks `modifiedCount` by checking if each retained page's index or rotation changed or came from another document. Removing **trailing** pages (e.g., `[0,1,2,3]` from a 5-page doc) must be explicitly verified in Phase 0A PoC to ensure deletion is not skipped!
7. **Alternative evaluated (`pdf_manipulator 6.0.9`):**
   - MIT-licensed Rust-backed PDF manipulation plugin exists on pub.dev, claiming merge/split/render/rotate/extract. However, it requires a Rust native toolchain/prebuilt binaries outside PDFium and duplicates rendering infrastructure already provided by `pdfrx`. Retaining `pdfrx`/`pdfrx_engine` + `pdf` keeps the stack strictly within the proposed Dart + PDFium architecture unless the PoC exposes a blocker.

---

## 3. Eight-Operation Feasibility Matrix (Pre-PoC)

| # | Operation | Proposed Engine | Structural (No Raster)? | Feasibility | Key Validation Target in PoC |
|---|-----------|-----------------|-------------------------|-------------|------------------------------|
| 1 | Merge PDF | `pdfrx_engine` (`pages = [...]`, `assemble()`, `saveTo()`) | Yes | High | Multi-doc merge, mixed sizes, text extraction intact |
| 2 | Split PDF | `pdfrx_engine` (`createNew`, page subsets, `encodePdf`/`saveTo`) + `archive` | Yes | High | Every page, custom ranges, fixed groups, ZIP output |
| 3 | Extract Pages | `pdfrx_engine` (`createNew` + selected pages) | Yes | High | Preserve page order, text, dimensions |
| 4 | Remove Pages | `pdfrx_engine` (`PdfDocument.createNew()` + retained pages) | Yes | **Confirmed (use `createNew()`)** | PoC confirmed in-place trailing-page delete bug (`5/4` pages); `createNew()` passed cleanly |
| 5 | Reorder Pages | `pdfrx_engine` (`doc.pages = reordered`) | Yes | High | Arbitrary permutation, undo/redo index mapping |
| 6 | Rotate Pages | `pdfrx_engine` (`PdfPageRotated` / `rotatedCW90()` etc.) | Yes (`FPDFPage_SetRotation`) | High | Verify rotation metadata updated & text preserved |
| 7 | Image to PDF | `image` (EXIF + WebP/PNG/JPG) + `pdf` (`PdfDocument` / `PdfImage`) | N/A (image input) | High | JPG/PNG/WebP, EXIF bake, margins, fit/fill, A4/A3/Letter/orig |
| 8 | PDF to Image | `pdfrx_engine` (`page.render(...)`) + `image` (PNG/JPEG encode) | Raster (expected) | High | 72/150/300 DPI pixel dimensions, bounded batching |

---

## 4. Platform Feasibility Summary

- **Windows 10/11 (x64):** Fully supported by `pdfrx 3.9.1`, `pdfium_dart 0.4.5` (`pdfium-win-x64.tgz`), `file_picker`, `desktop_drop` (0.8.4), `path_provider`, `shared_preferences`. Release builds require Windows Developer Mode, Visual Studio C++ Build Tools, and Inno Setup (automated via GitHub Actions `windows-latest` runner if local Windows PC is not used).
- **Android (ARM64, API 24+):** Fully supported by `pdfrx 3.9.1`, `pdfium_dart 0.4.5` (`pdfium-android-arm64.tgz`), `file_picker` (SAF), `share_plus`, `path_provider`, `shared_preferences`. Release builds require Android NDK installed on the build machine/CI runner. **Physical device/emulator testing remains pending** until performed outside this headless Linux sandbox.

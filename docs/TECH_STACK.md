# Technology Stack & Dependency Matrix — PDF Karuvi

**Validation Date:** 2026-12-26  
**Target SDK:** Flutter `3.50.0` (stable) / Dart `3.14.0`

---

## 1. Proposed & Validated Stack

| Component | Package | Latest Checked Version | Recommended Pin | License | Role |
|-----------|---------|------------------------|-----------------|---------|------|
| Framework | `flutter` | `3.50.0` | `>=3.50.0` | BSD-3-Clause | Cross-platform UI (Windows & Android) |
| Language | `dart` | `3.14.0` | `^3.14.0` | BSD-3-Clause | Application & service logic |
| PDF UI & Viewer | `pdfrx` | `3.9.1` | `3.9.1` | MIT | Viewer widget, page thumbnails, PDFium Flutter packaging |
| PDF Engine | `pdfrx_engine` | `0.11.1` | `0.11.1` | MIT | Structural PDF manipulation, rendering, text/metadata extraction, streaming save |
| PDFium FFI | `pdfium_dart` | `0.4.5` | `0.4.5` (transitive) | MIT | Native PDFium C bindings + build hook (`bblanchon/pdfium-binaries` MIT, PDFium BSD-3-Clause/Apache-2.0) |
| PDF Generation | `pdf` | `3.14.0` | `3.14.0` | Apache-2.0 | Image-to-PDF layout engine (A4/A3/Letter/original, margins, fit/fill, PNG/JPEG embedding) |
| Image Processing | `image` | `4.15.1` | `4.15.1` | MIT | Decoding JPG/PNG/WebP, EXIF `bakeOrientation`, resizing, PNG/JPEG encoding |
| File Selection | `file_picker` | `13.6.3` | `13.6.3` | MIT | Native Windows dialog & Android SAF document picker |
| App Directories | `path_provider` | `2.1.7` | `2.1.7` | BSD-3-Clause | Temp/cache/support directories |
| Desktop Drag & Drop | `desktop_drop` | `0.9.2` (conflict!) | **`0.8.4`** | MIT | Windows drag-and-drop file import (avoids `cross_file ^0.4.0` conflict; fallback: `super_drag_and_drop 0.9.1`) |
| State Management | `flutter_riverpod` / `riverpod` | `3.5.0` | `3.5.0` | MIT | Tool state, settings, undo/redo, async export state |
| Preferences | `shared_preferences` | `2.5.6` | `2.5.6` | BSD-3-Clause | Local-only settings storage |
| Android Sharing | `share_plus` | `13.3.1` | `13.3.1` | BSD-3-Clause | Android share-sheet integration |
| ZIP Generation | `archive` | `4.8.3` | `4.8.3` | MIT | ZIP export for Split PDF and PDF to Image |
| Path utilities | `path` | `^1.9.1` | transitive / direct | BSD-3-Clause | Safe cross-platform path joining |
| Testing | `flutter_test`, `integration_test` | SDK bundled | SDK | BSD-3-Clause | Unit, widget, and integration testing |
| Windows Installer | Inno Setup | 6.x | CI / Windows host | Inno Setup License | Standalone `setup.exe` generation |
| CI/CD | GitHub Actions | — | — | — | Automated build, test, and tagged releases |

**Explicitly excluded:** Python, Node.js, FastAPI, Docker, Firebase, SQLite, cloud SDKs, analytics/telemetry packages, copyleft (GPL/AGPL) packages, commercial PDF SDKs.

---

## 2. Dependency Compatibility Findings

### 2.1 `cross_file` Conflict (Critical Finding)
- `file_picker 13.6.3` depends on `cross_file: ^0.3.5+4`
- `share_plus 13.3.1` depends on `cross_file: ^0.3.5+2`
- `desktop_drop 0.9.2` depends on `cross_file: ^0.4.0` (**incompatible**)
- **Resolution:** Pin `desktop_drop: 0.8.4` (depends on `cross_file: ^0.3.4+2`). Verify compilation on Flutter 3.50.0 / Windows in Phase 1; fallback is `super_drag_and_drop: 0.9.1` (no `cross_file` dependency, MIT/BSD).

### 2.2 Flutter 3.50 `material_ui` Decoupling
- `pdfrx 3.9.1` and `flutter_riverpod 3.5.0` both depend on `material_ui`.
- `pdfrx`'s default viewer context menus read localizations and theming from `material_ui`. For PDF Karuvi's custom UI (we primarily use `PdfPageView`, `PdfDocument`, and `PdfViewer` preview), provide `material_ui` compatibility theme/localization delegates if any `pdfrx` menu widgets are used.

### 2.3 `pdf` vs `pdfrx_engine` Transitive Alignment
- `pdfrx_engine 0.11.1` requires `image: ^4.13.1` and `archive: ^4.7.1`.
- `pdf 3.14.0` requires `image: >=4.1.0 <=5.0.0` and `archive: >=3.4.0 <5.0.0`.
- `image 4.15.1` requires `archive: ^4.8.3`.
- All three resolve cleanly to `image 4.15.1` and `archive 4.8.3`.

### 2.4 Native Assets & PDFium Packaging
- `pdfium_dart 0.4.5` pins `bblanchon/pdfium-binaries` release **`chromium%2F8125`** with SHA-256 verification.
- Verified target archives present in integrity map:
  - `pdfium-android-arm64.tgz` (Android ARM64)
  - `pdfium-win-x64.tgz` (Windows x64)
  - `pdfium-linux-x64.tgz` (Linux dev/CI PoC)
- Requires **online download at build time only** (cached by Flutter/Dart hooks); zero runtime network calls.
- Requires compiling `pdfrx_pdfium_gate.c` (Android NDK on Android; Visual Studio C++ Build Tools + Windows SDK + Developer Mode on Windows).

---

## 3. Platform Minimum Versions

| Platform | Minimum Version | Notes |
|----------|----------------|-------|
| **Windows** | Windows 10 (64-bit) / Windows 11 | x64 only; native assets bundle `pdfium.dll` + `pdfrx_pdfium_gate.dll`. |
| **Android** | API 24 (Android 7.0 Nougat) | Flutter 3.50.0 default `FlutterExtension.minSdkVersion = 24`. Primary ABI: `arm64-v8a`. |

---

## 4. Open-Source License Compliance

All runtime dependencies use permissive OSI-approved licenses:
- **MIT:** `pdfrx`, `pdfrx_engine`, `pdfium_dart`, `pdfium_flutter`, `image`, `file_picker`, `desktop_drop`, `flutter_riverpod`, `riverpod`, `archive`, `bblanchon/pdfium-binaries` packaging
- **Apache-2.0:** `pdf` (and parts of PDFium)
- **BSD-3-Clause:** Flutter SDK, Dart SDK, `path_provider`, `shared_preferences`, `share_plus`, PDFium core

Notice files for PDFium and all Dart/Flutter packages must be surfaced via Flutter's `LicensePage` / Settings → Open-source licenses and bundled in `THIRD_PARTY_NOTICES.md` during Phase 6 packaging.

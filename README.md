# PDF Karuvi (PDF கருவி)

Organize. Convert. Done.

PDF Karuvi is a lightweight, fully offline cross-platform PDF toolkit for Windows desktop and Android mobile devices. It provides eight focused PDF utilities built on a single shared Flutter and Dart codebase, processing every document locally on your device without servers, accounts, advertisements, telemetry, or AI features.

## Download (v1.0.0)

Official release assets are published under [GitHub Releases](https://github.com/Varunesh07/PDFKaruvi/releases/tag/v1.0.0):

- Android (ARM64, Android 7.0+): [PDFKaruvi-v1.0.0-Android-arm64.apk](https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Android-arm64.apk)
- Windows 10/11 (x64 Installer): [PDFKaruvi-v1.0.0-Windows-x64-Setup.exe](https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Windows-x64-Setup.exe)
- Windows 10/11 (x64 Portable ZIP): [PDFKaruvi-v1.0.0-Windows-x64-Portable.zip](https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Windows-x64-Portable.zip)
- Integrity Checksums: [SHA256SUMS.txt](https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/SHA256SUMS.txt)

## Supported Tools

### Organize PDF

1. **Merge PDF** — Combine multiple PDFs in custom order with previews, drag-and-drop reordering, and add/remove controls.
2. **Split PDF** — Split every page into its own PDF, split by custom page ranges (such as `1-5, 6-12, 13-20`), or split into fixed-size groups. Export to a folder or ZIP archive.
3. **Extract Pages** — Select pages visually or by range input (such as `1, 3, 5-8`) with select all, deselect all, and invert selection.
4. **Remove Pages** — Mark pages for removal with clear visual distinction, undo support, remaining page count, and empty-PDF prevention.
5. **Reorder Pages** — Rearrange page order via drag-and-drop (mouse on desktop, long-press touch on Android), move-to-start/end actions, undo, redo, and reset.
6. **Rotate Pages** — Rotate individual, selected, or all pages by 90°, 180°, or 270° clockwise or anticlockwise without rasterization.

### Convert PDF

7. **Image to PDF** — Convert JPG, JPEG, PNG (preserving alpha transparency), and WebP images into a single PDF with EXIF orientation handling, A4/A3/Letter/original page sizes, portrait/landscape/auto orientation, configurable margins, and fit/fill modes.
8. **PDF to Image** — Convert all or selected pages to PNG or JPEG at 72, 150, or 300 DPI with page preview, predictable filenames (such as `document_page_001.png`), folder or ZIP export, and Android share-sheet integration.

## Platform Support

- **Windows 10 and Windows 11 (x64):** Resizable desktop window, native file dialogs, drag-and-drop file import, keyboard shortcuts (`Ctrl+O`, `Ctrl+S`, `Ctrl+Z`, `Ctrl+Y`, `Ctrl+A`), Explorer reveal after export, standalone installer, and portable ZIP. No Flutter, Dart, or development tools need to be installed by end users.
- **Android (ARM64 / `arm64-v8a`, Android 7.0 API 24+):** Touch-friendly responsive layouts, Storage Access Framework (SAF) document picker, streaming `content://` URI handling, native back navigation, safe-area support, and Android share-sheet integration.

## Offline Privacy & File Safety

- **Zero network access:** The Android APK declares no `INTERNET`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`, or `READ_MEDIA_*` permissions.
- **Originals preserved:** Exports always write to validated staging files and block overwriting an open input file. Overwriting any existing target file requires confirmation.
- **No persisted passwords:** Password-protected PDFs prompt interactively in memory and are never stored or logged.
- **Document warnings:** Non-blocking notices alert users when a PDF contains digital signatures, interactive forms, bookmarks/outlines, or document metadata that may be affected by restructuring.
- **Automatic cleanup:** Job-scoped temporary directories are removed after success, failure, and cancellation, and orphaned directories are swept at startup.

## Installation

### Android

1. Download `PDFKaruvi-v1.0.0-Android-arm64.apk`.
2. Open the downloaded file on your ARM64 Android device (Android 7.0 or newer).
3. Allow installation from your browser or file manager if prompted.

### Windows

- **Installer:** Download and run `PDFKaruvi-v1.0.0-Windows-x64-Setup.exe`. Because the installer is not signed with a commercial Authenticode certificate, Windows SmartScreen may show a warning; choose **More info** and then **Run anyway** if you downloaded it from this repository's official release and verified its SHA-256 checksum.
- **Portable:** Download and extract `PDFKaruvi-v1.0.0-Windows-x64-Portable.zip`, then run `pdf_karuvi.exe`.

If a clean Windows 10 installation reports a missing `vcruntime140.dll`, install the official Microsoft Visual C++ Redistributable (x64).

### Verifying Checksums

Windows (PowerShell):

```powershell
Get-FileHash .\PDFKaruvi-v1.0.0-Windows-x64-Setup.exe -Algorithm SHA256
```

Linux / macOS:

```bash
sha256sum -c SHA256SUMS.txt
```

## Technology Stack

- **Framework & Language:** Flutter `3.50.0` / Dart `3.14.0`
- **UI & State:** Material 3, Riverpod (`flutter_riverpod 3.5.0`), `shared_preferences 2.5.6`
- **PDF Engine & Rendering:** `pdfrx 3.9.1`, `pdfrx_engine 0.11.1`, `pdfium_dart 0.4.5` (PDFium `chromium/8125`)
- **PDF Generation & Images:** `pdf 3.14.0`, `image 4.15.1`
- **Files, Drag-and-Drop, Sharing & Archives:** `file_picker 13.6.3`, `path_provider 2.1.7`, `desktop_drop 0.8.4`, `share_plus 13.3.1`, `open_filex 4.7.0`, `archive 4.8.3`
- **Packaging & CI/CD:** Inno Setup 6, GitHub Actions

## Known PDF Fidelity Limitations

All structural PDF operations build into a fresh PDF document (`PdfDocument.createNew()`) to avoid an upstream `pdfrx_engine 0.11.1` trailing-page deletion bug. Consequently:

- **Preserved:** Page count, page order, mixed page dimensions and orientations, lossless rotations, selectable text, embedded fonts, vector graphics, transparent PNG images, URI hyperlinks, and page-level annotation/widget dictionaries.
- **Not preserved across restructuring:** Document bookmarks/outlines (`/Outlines`), document metadata (`Title`, `Author`, `Subject`, `Keywords`), and the catalog-level interactive form tree (`/AcroForm`). PDFium exposes read-only `FPDF_GetMetaText` with no metadata writer C API. The application warns users before export when these features are detected.
- **Digital signatures:** Any modification or re-save invalidates cryptographic digital signatures on the exported copy. Original files remain untouched.
- **Repeated image streams:** Because pages are imported individually via `FPDF_ImportPagesByIndex`, PDFs that reuse a single shared image XObject across many pages may grow in file size after structural export.

## Build From Source

Prerequisites:

- Flutter `3.50.0` (stable) / Dart `3.14.0`
- **Android:** OpenJDK 21, Android SDK (`android-36`, build-tools `35.0.0`+), Android NDK `28.2.13676358`
- **Windows:** Visual Studio 2022+ (*Desktop development with C++* and Windows SDK), Windows Developer Mode enabled (required by `pdfrx` symlinks), Inno Setup 6 (optional, for building the installer)

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release --target-platform android-arm64
flutter build windows --release   # run on Windows
```

For Android release signing, create an untracked `android/key.properties` file pointing to your keystore (never commit keystores or passwords). See `.github/workflows/release.yml` for the automated CI secret names.

## Documentation

Design, feasibility, proof-of-concept, progress, and validation documentation live under [`docs/`](docs/):

- [Requirements](docs/REQUIREMENTS.md)
- [Architecture](docs/ARCHITECTURE.md)
- [PDF Engine Design](docs/PDF_ENGINE_DESIGN.md)
- [Technology Stack](docs/TECH_STACK.md)
- [Proof of Concept Report](docs/POC_VALIDATION_REPORT.md)
- [Final Validation Report](docs/FINAL_VALIDATION_REPORT.md)

## License & Third-Party Notices

Licensed under the [MIT License](LICENSE). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and **Settings → Open-source licenses** inside the application for all bundled dependency licenses, including PDFium.

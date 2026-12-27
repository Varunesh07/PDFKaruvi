Initial stable release of **PDF Karuvi (PDF கருவி)** — Organize. Convert. Done.

A lightweight, completely offline PDF toolkit for **Windows 10/11 (x64)** and **Android (ARM64, Android 7.0+)**. All documents are processed locally with no servers, accounts, advertisements, telemetry, or AI features.

### Included Tools

**Organize PDF**
- **Merge PDF** — Combine multiple PDFs in custom order with previews and drag-and-drop reordering.
- **Split PDF** — Split every page, custom page ranges (e.g., `1-5, 6-12, 13-20`), or fixed-size groups to a folder or ZIP archive.
- **Extract Pages** — Select pages visually or by range (`1, 3, 5-8`), with select all, deselect all, and invert selection.
- **Remove Pages** — Mark pages for removal with undo support, remaining page count, and empty-PDF prevention.
- **Reorder Pages** — Drag-and-drop reordering (mouse on desktop, long-press on Android), move-to-start/end actions, undo, redo, and reset.
- **Rotate Pages** — Lossless 90°, 180°, and 270° clockwise/anticlockwise rotation without rasterization.

**Convert PDF**
- **Image to PDF** — Convert JPG, JPEG, PNG (preserving alpha transparency), and WebP images with EXIF orientation handling, A4/A3/Letter/original page sizes, portrait/landscape/auto orientation, configurable margins, and fit/fill modes.
- **PDF to Image** — Convert all or selected pages to PNG or JPEG at 72, 150, or 300 DPI with preview, predictable filenames, folder or ZIP export, and Android share-sheet integration.

### Offline Privacy & Safety
- Zero `INTERNET`, broad storage, or media permissions in the Android APK.
- Staging writes, overwrite confirmation, input-file overwrite protection, and automatic temporary file cleanup.
- Non-blocking warnings when documents contain digital signatures, interactive forms, bookmarks/outlines, or metadata.

### Downloads & Verification
- **Android (ARM64, API 24+):** `PDFKaruvi-v1.0.0-Android-arm64.apk` (production-signed)
- **Windows 10/11 x64 Installer:** `PDFKaruvi-v1.0.0-Windows-x64-Setup.exe` *(unsigned; Windows SmartScreen may show a warning on first run)*
- **Windows 10/11 x64 Portable:** `PDFKaruvi-v1.0.0-Windows-x64-Portable.zip`
- **Checksums:** `SHA256SUMS.txt`

### Known Limitations
- Bookmarks/outlines, document metadata (`Title`, `Author`, `Subject`, `Keywords`), and the catalog-level `/AcroForm` tree are not copied into restructured outputs (the app warns before export; hyperlinks, page-level annotations, text, vectors, and transparent PNGs are preserved).
- Modifying a digitally signed PDF invalidates cryptographic signatures on the exported copy (original files remain untouched).
- Shared image XObjects duplicate per imported page during `FPDF_ImportPagesByIndex`, which may increase output file size for PDFs reusing one image across many pages.
- No Flutter, Dart, or development tools are required by end users. If a clean Windows 10 install reports a missing `vcruntime140.dll`, install the Microsoft Visual C++ Redistributable (x64).

### Verification
- Production-signed Android APK (`APK Signature Scheme v2`, verified with `apksigner`).
- Personally tested on Vivo V40 (Android) and Windows 10 (x64).

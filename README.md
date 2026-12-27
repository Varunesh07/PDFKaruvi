# PDF Karuvi (PDF கருவி)

**Organize. Convert. Done.**

A lightweight, **100% offline** cross-platform PDF toolkit built with Flutter, Dart, and PDFium for **Windows 10/11 (x64)** and **Android (ARM64, API 24+)**.

No cloud uploads. No backend. No accounts. No ads. No tracking. No AI.

---

## Included Tools (Exactly 8)

### Organize PDF
1. **Merge PDF** — Combine multiple PDFs in custom order with preview, drag-and-drop reordering, and add/remove controls.
2. **Split PDF** — Split every page into its own PDF, by custom page ranges (e.g., `1-5, 6-12, 13-20`), or into fixed-size groups; export to a folder or ZIP archive.
3. **Extract Pages** — Select pages visually or via range input (e.g., `1, 3, 5-8`) with select all, deselect all, and invert selection.
4. **Remove Pages** — Mark pages for removal with clear visual distinction, undo support, remaining page count, and empty-PDF prevention.
5. **Reorder Pages** — Rearrange pages via drag-and-drop (mouse on desktop, long-press touch on Android), move-to-start/end actions, undo, redo, and reset.
6. **Rotate Pages** — Rotate individual, selected, or all pages by 90°, 180°, or 270° (CW/CCW) **losslessly without rasterization**.

### Convert PDF
7. **Image to PDF** — Convert JPG, JPEG, PNG (preserving transparency), and WebP images into a single PDF with EXIF orientation handling, A4/A3/Letter/original page sizes, portrait/landscape/auto orientation, configurable margins, and fit/fill modes.
8. **PDF to Image** — Convert all or selected pages to PNG or JPEG at 72, 150, or 300 DPI with preview, predictable filenames (`document_page_001.png`), folder or ZIP export, and Android share-sheet integration.

---

## Privacy & File Safety

- **100% offline runtime:** Zero `INTERNET` permission on Android and zero network calls at runtime.
- **Originals never modified:** Every export writes to a validated staging file before publishing and blocks overwriting an open input file.
- **No broad storage permissions:** Uses native Windows dialogs / drag-and-drop and Android Storage Access Framework (SAF).
- **Digital signature awareness:** Detects signed PDFs and warns before modifying a copy.
- **No persisted passwords:** Password-protected PDFs prompt interactively and never save passwords.
- **Guaranteed cleanup:** Job-scoped temporary directories are deleted on success, failure, and cancellation, with an orphan sweep on startup.

---

## Installation

> Release artifacts are planned under GitHub Releases (`v1.0.0`):
> - `PDF-Karuvi-v1.0.0-android.apk` (Android ARM64, Android 7.0+)
> - `PDF-Karuvi-v1.0.0-windows-x64-setup.exe` (Windows 10/11 x64 installer)
> - `PDF-Karuvi-v1.0.0-windows-x64-portable.zip` (Windows 10/11 x64 portable)
> - `SHA256SUMS.txt` (verify integrity with `sha256sum` / `Get-FileHash`)

- **Windows (Portable):** Extract the ZIP and run `pdf_karuvi.exe`. No external runtimes required.
- **Windows (Installer):** Run `PDF-Karuvi-v1.0.0-windows-x64-setup.exe`. Note: unsigned personal builds may display a Windows SmartScreen prompt.
- **Android:** Sideload `PDF-Karuvi-v1.0.0-android.apk` on an `arm64-v8a` device running Android 7.0 or newer.

---

## Building From Source

Prerequisites:
- Flutter `3.50.0` (stable) / Dart `3.14.0`
- **Android:** OpenJDK 21, Android SDK (`android-36`, build-tools `35.0.0`), Android NDK `28.2.13676358`
- **Windows:** Visual Studio 2022+ (*Desktop development with C++* & Windows SDK), Windows Developer Mode enabled, Inno Setup 6 (for installer)

```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release --target-platform android-arm64
flutter build windows --release   # run on Windows
```

---

## Known Limitations (`v1.0.0`)

- Structural PDF exports build into a fresh PDF document (`PdfDocument.createNew()`) to guarantee reliable page removal (avoiding an upstream `pdfrx_engine 0.11.1` trailing-page deletion bug). Consequently:
  - **Preserved:** Selectable text, vector graphics, embedded images, mixed page dimensions/orientations, hyperlinks, page-level annotations, and lossless rotations.
  - **Not preserved across restructuring:** Document bookmarks/outlines (`/Outlines`), catalog-level metadata (`/Title`, `/Author`), and catalog-level interactive form tree (`/AcroForm`). The UI warns when bookmarks or digital signatures are detected.
  - **Digital signatures:** Any structural modification invalidates cryptographic signatures on the exported copy (original stays untouched).
- Primary targets: Windows x64 and Android `arm64-v8a` (API 24+).

---

## Documentation

See `docs/` for full design, feasibility, PoC, fidelity, and validation documentation:
- [REQUIREMENTS.md](docs/REQUIREMENTS.md)
- [ARCHITECTURE.md](docs/ARCHITECTURE.md)
- [PDF_ENGINE_DESIGN.md](docs/PDF_ENGINE_DESIGN.md)
- [TECH_STACK.md](docs/TECH_STACK.md)
- [POC_VALIDATION_REPORT.md](docs/POC_VALIDATION_REPORT.md)
- [PROGRESS.md](docs/PROGRESS.md)
- [FINAL_VALIDATION_REPORT.md](docs/FINAL_VALIDATION_REPORT.md)

## License

MIT License — see [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

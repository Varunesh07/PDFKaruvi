# Changelog

## v1.0.0 — 2026-12-27

Initial public release of PDF Karuvi (PDF கருவி) for Windows 10/11 (x64) and Android (ARM64, API 24+).

### Organize PDF
- **Merge PDF** — Combine multiple PDFs in custom order with previews, drag-and-drop reordering, and add/remove controls.
- **Split PDF** — Split every page, custom page ranges (such as `1-5, 6-12, 13-20`), or fixed-size groups to a folder or ZIP archive.
- **Extract Pages** — Select pages visually or with range input (`1, 3, 5-8`), plus select all, deselect all, and invert selection.
- **Remove Pages** — Mark unwanted pages with clear visual distinction, undo support, remaining page count, and empty-PDF prevention.
- **Reorder Pages** — Drag-and-drop reordering (mouse on desktop, long-press touch on Android), move-to-start/end actions, undo, redo, and reset.
- **Rotate Pages** — Lossless 90°, 180°, and 270° clockwise/anticlockwise rotation for individual, selected, or all pages without rasterization.

### Convert PDF
- **Image to PDF** — Convert JPG, JPEG, PNG (preserving transparency), and WebP images with EXIF orientation handling, A4/A3/Letter/original page sizes, portrait/landscape/auto orientation, configurable margins, and fit/fill modes.
- **PDF to Image** — Render all or selected pages to PNG or JPEG at 72, 150, or 300 DPI with preview, predictable filenames, folder or ZIP export, and Android share-sheet integration.

### Privacy, Safety & Platform Support
- 100% offline processing with zero `INTERNET`, broad storage, or media permissions on Android.
- Safe staging writes, overwrite confirmations, input-file overwrite blocking, and automatic temp directory cleanup.
- Non-blocking warnings for digitally signed PDFs, interactive forms, bookmarks/outlines, and document metadata.
- Light, dark, and system themes with muted PDF-red accent and minimal local preferences.
- Windows keyboard shortcuts (`Ctrl+O`, `Ctrl+S`, `Ctrl+Z`, `Ctrl+Y`, `Ctrl+A`), drag-and-drop import, Explorer reveal, Inno Setup installer, and portable ZIP.
- Manually tested on Vivo V40 (Android) and Windows 10 (x64) prior to release.
- Includes regression test guarding against upstream `pdfrx_engine 0.11.1` trailing-page deletion bug.

### Known Limitations
- Document bookmarks/outlines, catalog metadata (`Title`, `Author`, `Subject`, `Keywords`), and catalog-level `/AcroForm` tree are not copied into restructured outputs (UI displays a notice banner).
- Digital signatures are invalidated when exporting a modified copy (UI warns; original file remains untouched).
- Shared image XObjects duplicate per imported page during `FPDF_ImportPagesByIndex`.
- Windows installer is unsigned; SmartScreen may show a warning on first run.

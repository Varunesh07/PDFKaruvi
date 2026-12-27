# Changelog

## v1.0.0 — Initial Release Preparation

- **Organize PDF (6 tools):**
  - Merge PDF (multi-file queue, preview, drag-and-drop reorder, add/remove, streaming export)
  - Split PDF (every page, custom ranges, fixed-size groups, folder or ZIP export)
  - Extract Pages (thumbnail selection, select all/deselect/invert, manual range input)
  - Remove Pages (visual distinction, undo stack, empty-PDF guard, safe fresh-document export)
  - Reorder Pages (mouse & long-press touch drag-and-drop, move to start/end, undo/redo/reset)
  - Rotate Pages (CW/CCW 90°/180°/270°, rotate all, instant preview, lossless non-rasterized export)
- **Convert PDF (2 tools):**
  - Image to PDF (JPG/JPEG/PNG/WebP, EXIF baking, transparent PNG preservation, A4/A3/Letter/Original, portrait/landscape/auto, margins, fit/fill)
  - PDF to Image (all or selected pages, PNG/JPEG, 72/150/300 DPI, preview, predictable filenames, folder or ZIP, Android share-sheet)
- **Safety & UX:**
  - 100% offline processing (zero `INTERNET` permission, zero telemetry)
  - Light, dark, and system themes with muted PDF-red accent
  - Original input overwrite guard, staging writes, post-write validation, startup temp sweep
  - Digital signature warning & bookmark/outline notice banners
  - Permanent regression test guarding against upstream `pdfrx_engine 0.11.1` trailing-page deletion bug
  - GitHub Actions CI & draft release workflows + Inno Setup installer script

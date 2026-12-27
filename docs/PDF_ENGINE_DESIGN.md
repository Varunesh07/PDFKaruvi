# PDF Engine Design — PDF Karuvi

This document specifies the exact algorithm, engine API, preservation guarantees, and memory profile for all eight PDF Karuvi tools.

---

## 1. Engine Selection Summary

| Responsibility | Engine | Rationale |
|----------------|--------|-----------|
| PDF opening, metadata, text check, rendering | `pdfrx` / `pdfrx_engine` (PDFium) | Fast native rendering, incremental/streaming save, full C API access via `pdfium_dart` |
| Structural PDF ops (Merge, Split, Extract, Remove, Reorder, Rotate) | `pdfrx_engine` (`PdfDocument.pages`, `assemble()`, `saveTo()`) | Real PDFium `FPDF_ImportPages`, `FPDF_MovePages`, `FPDFPage_Delete`, `FPDFPage_SetRotation` — **zero rasterization** |
| Digital signature detection | `pdfium_dart` low-level `FPDF_GetSignatureCount` via `useNativeDocumentHandle` | Allows warning users before modifying signed PDFs (verified in PoC) |
| Image-to-PDF generation | `image` + `pdf` | EXIF `bakeOrientation`, WebP/PNG/JPG decoding, lossless PNG embedding, exact margins, fit/fill, A4/A3/Letter/original sizes |
| PDF-to-Image encoding | `pdfrx_engine` (`page.render`) + `image` | Configurable DPI (72/150/300), bounded batching, PNG & JPEG encoding |

---

## 2. Unified Page-Plan Pipeline (Tools 1–6)

Six of the eight tools share a single internal abstraction: a **`List<PageSourceRef>`** representing the desired output PDF page sequence.

```dart
final class PageSourceRef {
  const PageSourceRef({
    required this.sourceId,         // Key to open source PdfDocument
    required this.sourcePageIndex,  // 0-based index in source document
    this.quarterTurnsDelta = 0,     // 0, 1 (90° CW), 2 (180°), 3 (270° CW)
  });
}
```

### Per-Tool Mapping

1. **Merge PDF:**
   - Open all source PDFs (kept alive until `assemble()` completes).
   - Build `plan` concatenating all pages from `[doc1, doc2, ...]` in queue order.
   - Construct destination via `PdfDocument.createNew()` (does not inherit a single input's encryption/metadata arbitrarily; clean output).
   - Assign `dest.pages = mappedPages`, call `saveTo()` (streaming spool) to staging path, verify page count, atomic rename.
   - *Memory safeguard for very large merges:* Keep source handles open, release via `assemble()` before final disposal; stream save uses 64 KiB Dart write chunks.

2. **Split PDF:**
   - Parse mode into `List<SplitGroup>` where each group has `(outputFilename, List<int> oneBasedPages)`:
     - Every page: `[1], [2], ..., [N]`
     - Custom ranges: e.g., `1-5, 6-12, 13-20` → 3 groups (validated non-empty, in bounds; overlaps allowed with explicit warning or documented behavior)
     - Fixed groups of size `K`: chunk `1..N` by `K`
   - For each group sequentially, create `PdfDocument.createNew()`, assign subset pages from the single open source `PdfDocument`, save to staging file, validate, dispose destination **immediately** before starting the next group.
   - If ZIP output is chosen, stream each generated file into the archive and delete temporary PDFs once archived.

3. **Extract Pages:**
   - Single `SplitGroup` with selected pages sorted in **original ascending page order** (deduplicated).
   - Use `PdfDocument.createNew()` (or source clone when full metadata preservation is desired — validated in PoC).

4. **Remove Pages:**
   - Retain complement of marked pages in original order.
   - Reject export if `retained.isEmpty` (`EmptySelectionFailure`).
   - Prefer `PdfDocument.createNew()` importing retained pages to avoid any potential `_DocumentPageArranger` trailing-deletion bug (see Section 5 / PoC verification!). Also avoids mutating the opened viewer handle directly.

5. **Reorder Pages:**
   - Apply user's permutation list `[p_i0, p_i1, ...]`.
   - Maintain immutable history stacks (`undoStack`, `redoStack`) of `List<int>` page-order indices — zero PDF memory copied per drag!
   - On export, build `plan` in final sequence and write via `createNew()` / `saveTo()`.

6. **Rotate Pages:**
   - Maintain per-page `quarterTurnsDelta` map (`0..3`) with undo stack.
   - UI thumbnails apply CSS/Flutter `Transform.rotate` (or `PdfPage.render` rotation override) immediately with zero PDF rewrites.
   - On export, wrap each modified page using `page.rotatedCW90()` / `rotated180()` / `rotatedCCW90()` (which sets `PdfPageRotation` so `assemble()` executes `FPDFPage_SetRotation` without rasterizing page content).

---

## 3. Image to PDF Pipeline (Tool 7)

1. For each image item in queue order:
   - Read bytes from file/staged temp path.
   - Decode via `image.decodeImage(bytes)` (supports JPG, JPEG, PNG, WebP).
   - Call `img.bakeOrientation(decoded)` so EXIF rotation tags (1–8) are baked into pixel orientation accurately.
   - Compute target page size in PDF points (`1 in = 72 pt`):
     - `A4`: `595.28 × 841.89 pt`
     - `A3`: `841.89 × 1190.55 pt`
     - `Letter`: `612.0 × 792.0 pt`
     - `Original`: `(pixelWidth * 72 / assumedDpi) × (pixelHeight * 72 / assumedDpi)` (default assumed DPI: 150 or 300, configurable)
     - Apply user orientation (Portrait / Landscape / Auto-match image).
   - Compute printable rect after subtracting configurable margins (e.g., 0, 12, 24, 36, 48 pt).
   - Apply framing mode preserving aspect ratio:
     - **Fit (Contain):** Scale uniformly to fit entirely inside printable rect; center image.
     - **Fill (Cover):** Scale uniformly to cover printable rect; clip excess symmetrically.
   - Embed into `pdf` (`pw.Document` / `PdfDocument`):
     - Original valid JPEG (no EXIF rotation needed) → embed JPEG bytes directly (`PdfImage.jpeg`) without lossy re-encoding!
     - Re-oriented JPEG or WebP → encode high-quality JPEG (or PNG if alpha channel present).
     - PNG → embed losslessly via `PdfImage.fromImage` (FlateDecode, preserving transparency).
   - Release decoded image buffers immediately after adding each page to the PDF builder to minimize peak RAM.
2. Save generated PDF bytes to staging path, validate with `pdfrx_engine` (reopen & check page count), then finalize.

---

## 4. PDF to Image Pipeline (Tool 8)

1. Determine target 1-based page list (all or user selection).
2. For each page **one at a time** (never keeping all rendered bitmaps in RAM):
   - Check cancellation token before starting page.
   - Compute pixel dimensions from PDF point size and selected DPI (`72`, `150`, or `300`):
     - `pixelWidth = (page.width * dpi / 72).round()`
     - `pixelHeight = (page.height * dpi / 72).round()`
   - Cap pathological canvas dimensions (e.g., guard against extreme poster-size PDF pages exceeding safe bitmap RAM, warning user clearly if clamped).
   - Call `page.render(fullWidth: ..., fullHeight: ..., backgroundColor: 0xFFFFFFFF, priority: PdfPageRenderPriority.normal)`.
   - Convert RGBA/BGRA pixels to `img.Image`.
   - Encode to PNG (`img.encodePng`) or JPEG (`img.encodeJpg(quality: 92)`).
   - Immediately call `pdfImage.dispose()`!
   - Write to `<baseName>_page_<001>.<ext>` (zero-padded to at least 3 digits, or `totalPages.toString().length`).
   - Emit progress update.
3. If ZIP mode is selected, add each written image to the ZIP archive and remove temporary image files.

---

## 5. PDF Feature Preservation Matrix (Expected Behavior)

| PDF Feature | Single-Doc Ops (Extract/Remove/Reorder/Rotate) | Multi-Doc Ops (Merge) | Image to PDF | PDF to Image |
|-------------|------------------------------------------------|-----------------------|--------------|--------------|
| Selectable text & fonts | **Preserved** (PDFium vector/text streams) | **Preserved** | N/A | Rasterized (expected) |
| Vector graphics & paths | **Preserved** | **Preserved** | N/A | Rasterized (expected) |
| Embedded images | **Preserved** | **Preserved** | Embedded (PNG lossless / JPEG direct where possible) | Rasterized (expected) |
| Page dimensions & mixed orientation | **Preserved** | **Preserved** | Configured per options | Rendered proportionally |
| Page rotation flag | **Preserved / updated losslessly** | **Preserved** | Normalized via EXIF | Applied in rendered image |
| Annotations & links | Generally preserved on imported pages *(verify in PoC)* | Generally preserved per page *(verify in PoC)* | None | Visualized if rendered |
| Interactive AcroForms | May flatten/lose catalog-level AcroForm links when importing via `createNew` *(verify & document)* | May conflict on duplicate field names across docs | None | Visualized only |
| Bookmarks / Outline tree | **Not preserved** when constructing via `createNew()` / `FPDF_ImportPages` (PDFium does not automatically rewrite outlines across page subsets) | **Not preserved** across merged docs | None | N/A |
| Document metadata (Title/Author) | Clean when using `createNew()`; inherited when mutating opened doc | Not automatically merged | Set minimal producer/title | N/A |
| **Digital signatures** | **Invalidated** upon any modification/re-save | **Invalidated** | None | Read-only (original safe) |

> **Mandatory UX rule:** If `FPDF_GetSignatureCount(doc) > 0`, show a non-blocking warning banner before export explaining that saving a modified copy will invalidate existing digital signatures.

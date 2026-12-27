# Implementation Roadmap — PDF Karuvi

> **SDLC Gate:** Implementation begins ONLY after explicit user approval of Phase 0 documentation and Phase 0A Proof of Concept validation.

---

## Milestones Overview

```mermaid
flowchart LR
    P0["Phase 0\nDocs & Feasibility"] --> P0A["Phase 0A\nPDF Engine PoC"]
    P0A --> GATE{"Approval Gate\n(STOP)"}
    GATE --> P1["Phase 1\nApp Foundation"]
    P1 --> P2["Phase 2\n6 Organize Tools"]
    P2 --> P3["Phase 3\n2 Convert Tools"]
    P3 --> P4["Phase 4\nCross-Platform\nRefinement"]
    P4 --> P5["Phase 5\nQA & Benchmarks"]
    P5 --> P6["Phase 6\nPackaging &\nRelease Prep"]
```

---

## Phase Breakdown & Deliverables

### Phase 0 — Requirements, Feasibility & Design *(Current)*
- Workspace & toolchain audit
- Dependency & license verification
- 11 design & planning documents in `docs/`

### Phase 0A — Technical Proof of Concept *(Current)*
- Isolated Dart/PDFium PoC exercising all 8 operations on synthetic documents
- Verify structural preservation (text, dimensions, rotations without rasterization)
- Verify trailing page removal, EXIF orientation, WebP/PNG/JPG, 72/150/300 DPI rendering, signature detection
- Document exact versions, outputs, timings, and caveats in `docs/POC_VALIDATION_REPORT.md`

### **Approval Gate — STOP & Review**
- Present summary, compatibility matrix, blockers, deviations, final architecture, and roadmap.
- Await explicit user go-ahead.

### Phase 1 — Application Foundation
- Initialize Flutter project (`com.varunesh.pdfkaruvi`) targeting Windows x64 and Android ARM64 (`minSdk` 24)
- Pin dependencies (including `desktop_drop: 0.8.4` resolution for `cross_file`)
- App icon, branding assets, Light/Dark/System themes (muted PDF red)
- Router, Home Screen (Organize PDF / Convert PDF), Settings Screen
- Core services: `PdfEngineService`, `FileAccessService`, `TempFileManager`, `OutputNamingService`, `PageRangeParser`, `ThumbnailCacheService`, `ExportCoordinator`
- Shared widgets: `FileDropZone`, `ThumbnailGrid`, `ExportProgressSheet`, `ExportSuccessView`, overwrite & password dialogs
- Unit tests for all pure utilities

### Phase 2 — PDF Organization Tools (6 Tools)
1. **Merge PDF** (document queue, preview, drag-drop reorder, add/remove, export)
2. **Split PDF** (every page, custom ranges, fixed groups, folder & ZIP export)
3. **Extract Pages** (thumbnail selection, select all/none/invert, manual range, export)
4. **Remove Pages** (mark/unmark, undo, prevent empty export, retained count)
5. **Reorder Pages** (drag-drop mouse + touch, move to start/end, undo/redo/reset)
6. **Rotate Pages** (individual/multi/all, CW/CCW 90°/180°/270°, live preview, undo/reset)
- Integration test for each tool before advancing to Phase 3

### Phase 3 — Conversion Tools (2 Tools)
7. **Image to PDF** (JPG/JPEG/PNG/WebP, previews, drag-drop reorder, EXIF, A4/A3/Letter/Original, portrait/landscape, margins, fit/fill)
8. **PDF to Image** (all/selected, PNG/JPEG, 72/150/300 DPI, preview, predictable names, folder/ZIP, Android share sheet, bounded batch rendering)
- Integration tests for both conversion tools

### Phase 4 — Cross-Platform Refinement
- Windows: keyboard shortcuts, Explorer reveal, desktop drop polish, resize ergonomics
- Android: SAF content URI lifecycle, touch targets, safe areas, back navigation, share-sheet testing
- Memory tuning for 100/500-page PDFs, temp cleanup sweep on startup, cancellation responsiveness
- Signature warning banner & encrypted PDF UX verification

### Phase 5 — Quality Assurance
- Run `flutter analyze`, unit tests, widget tests, integration tests
- Benchmark 10, 100, and 500-page PDFs (including image-heavy) — record actual numbers
- Verify offline operation (zero network calls)
- Test Windows x64 and Android ARM64 release builds
- Fix all defects and explicitly document any remaining untested hardware checks

### Phase 6 — Packaging & Documentation
- Windows installer (`Inno Setup`) + portable ZIP
- Android release APK (`arm64-v8a`)
- `SHA256SUMS.txt` and `THIRD_PARTY_NOTICES.md`
- GitHub Actions CI & tag-triggered release workflows
- Final `README.md` with actual app screenshots, installation guide, and release notes
- Final validation report (no GitHub publish/release without explicit user approval)

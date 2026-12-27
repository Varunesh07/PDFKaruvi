# Test Plan & Acceptance Criteria — PDF Karuvi

## 1. Test Categories & Transparency Policy

Every test result reported in this project must clearly specify its execution tier:
- **Automated Unit / Widget Tests** (`flutter test` / `dart test`)
- **Automated Engine / Integration Tests** (synthetic PDF fixtures on Linux Dart VM / Windows / Android)
- **Emulator Tests** (Android AVD — only when actually run)
- **Physical Device Tests** (real Windows 10/11 PC & real ARM64 Android phone — only when actually run)
- **Build Verification** (CI release artifact compilation)
- **Pending** (not yet executed in current environment)

No test result may ever be fabricated or implied.

---

## 2. Unit Tests

| Area | Test Cases |
|------|------------|
| `PageRangeParser` | Single page (`3`), range (`2-5`), mixed (`1, 3, 5-8`), whitespace, duplicates, out-of-bounds (`99`), reversed (`8-3`), zero/negative (`0`, `-1`), empty input, non-numeric garbage, trailing comma |
| Split Range Builder | Every page (`1..N`), custom ranges (`1-5, 6-12, 13-20` on 20 pages → 3 files), fixed group size (`K=1`, `K=3` on 10 pages → 4 groups, `K>N`) |
| Selection Logic | Toggle, select all, deselect all, invert selection, preserve original order on extract, block empty result on remove |
| Reorder Logic | Drag index forward/backward, move-to-start, move-to-end, multi-select move, undo/redo stacks, reset to identity |
| Rotation Math | CW 90°/180°/270°, CCW 90°/180°/270°, wrap-around (`270 + 90 = 0`), rotate-all, undo, reset |
| `OutputNamingService` | All 8 tool naming patterns, zero-padding width (3 digits vs 4 digits for 1000+ pages), Tamil Unicode preservation (`ஆவணம்.pdf`), Windows illegal chars stripped, reserved names (`CON`, `NUL`), collision suffixing |
| Image Layout Math | Aspect ratio preservation for fit vs fill, portrait/landscape swap, margin subtraction, A4/A3/Letter/original point calculations, EXIF orientations 1–8 |
| File Validation | Non-PDF bytes rejected, empty file rejected, overwrite target equals input rejected |
| Error Mapping | Engine exceptions map to expected `AppFailure` types with actionable messages |

---

## 3. Integration Tests (All 8 Operations)

Run against **synthetic PDFs** generated programmatically with known unique text tokens (e.g., `"PAGE_ALPHA_1"`), explicit page sizes (e.g., A4, Letter, landscape), and known rotations:

| # | Tool | Verification Assertions |
|---|------|-------------------------|
| 1 | Merge PDF | Output page count = sum of inputs; page order matches queue; dimensions preserved (mixed sizes); extractable text matches each source page; original file SHA-256 unchanged |
| 2 | Split PDF | Every-page produces `N` valid 1-page PDFs; custom ranges `1-5, 6-12, 13-20` produce 3 PDFs (5, 7, 8 pages); fixed groups match expected sizes; ZIP archive extracts cleanly with exact PDFs |
| 3 | Extract Pages | Output contains only selected pages in ascending original order; extractable text & dimensions match; original unchanged |
| 4 | Remove Pages | Output omits marked pages (including **first page**, **middle page**, **last/trailing page**, and **all-but-one**); rejecting all-pages removal works; original unchanged |
| 5 | Reorder Pages | Output pages match target permutation; extractable text verifies exact order; original unchanged |
| 6 | Rotate Pages | Output page `rotation` equals expected `0°/90°/180°/270°`; extractable text still present (**not rasterized**); original unchanged |
| 7 | Image to PDF | Inputs: JPG (including EXIF-rotated), PNG (with transparency), WebP; output page count matches; page dimensions match A4/A3/Letter/original ±1 pt; orientation applied; fit/fill rendered without distortion |
| 8 | PDF to Image | Output PNG and JPEG decode cleanly; pixel width/height match `pagePt * dpi / 72` (±2 px) for 72, 150, 300 DPI; predictable filenames; ZIP export valid; original unchanged |

**Global assertions:** Output PDFs reopen cleanly without errors; temporary job directory is empty/deleted after completion (including forced failure/cancellation).

---

## 4. Edge Case Matrix

- Single-page PDF (all applicable tools)
- Large PDFs: **10**, **100**, and **500** pages (including image-heavy PDFs) — record real elapsed ms and RSS memory
- Mixed page dimensions (A4 + A3 + Letter + custom) and mixed orientations (portrait + landscape)
- Image-only scanned PDF
- PDF with selectable text & vector shapes
- Password-protected PDF (correct password, wrong password, cancelled prompt, password not persisted)
- Corrupted / truncated / non-PDF renamed as `.pdf`
- Empty selections and invalid page ranges
- Duplicate output filenames and overwrite confirmation decline/accept
- Unicode filenames including Tamil (`தமிழ்_சோதனை_2026.pdf`)
- Cancelled file picker dialog
- Interrupted / cancelled long export (verify temp cleanup)
- Insufficient disk space (simulated failure handling)
- Android content URI (`content://`) import & share-sheet export
- Digitally signed PDF warning detection

---

## 5. Performance Benchmarks (Targets Only — No Fabricated Numbers)

During Phase 5 (and preliminary sampling in Phase 0A PoC), record:
- Actual hardware/OS spec
- Build mode (debug vs AOT/release)
- Operation elapsed time (wall clock ms)
- Peak RSS memory (MB)
- Output file size (bytes)

Tests cover 10-page, 100-page, and 500-page synthetic PDFs.

---

## 6. Release Acceptance Criteria (v1.0.0)

- Zero `flutter analyze` errors
- All unit and integration tests passing on CI
- All 8 tools verified on **Windows 10/11 x64** release build (manual checklist signed off)
- All 8 tools verified on **Android ARM64** physical device (manual checklist signed off)
- Verified offline behavior (airplane mode / disconnected network)
- Original input SHA-256 checksums unchanged across all tests
- Zero leftover temp files after success, failure, and cancellation
- SHA-256 checksums match final release assets

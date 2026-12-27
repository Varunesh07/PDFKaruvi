# Proof of Concept Validation Report (Phase 0A) — PDF Karuvi

**Validation Date:** 2026-12-26  
**Execution Environment:** Linux `6.18.65` (`x86_64`), Ubuntu 24.04.5 LTS, Dart `3.14.0` (stable, JIT), Flutter `3.50.0` (installed; PoC ran via pure Dart VM + Native Assets).  
**Validation Tier:** Automated Engine Proof of Concept (Linux x64 Dart VM).  
**PoC Source:** [poc/bin/validate_poc.dart](file:///home/antigravity/Varunesh07/PDFKaruvi/poc/bin/validate_poc.dart) ([poc/pubspec.yaml](file:///home/antigravity/Varunesh07/PDFKaruvi/poc/pubspec.yaml))

---

## 1. Exact Dependency Versions Tested

| Package | Version | Purpose |
|---------|---------|---------|
| `pdfrx_engine` | `0.11.1` | Structural PDF manipulation, rendering, text extraction, streaming save |
| `pdfium_dart` | `0.4.5` | Native PDFium FFI bindings (`chromium%2F8125`, SHA-256 verified) + `FPDF_GetSignatureCount` |
| `pdf` | `3.14.0` | Synthetic fixture generation & Image-to-PDF layout engine |
| `image` | `4.15.1` | JPG/PNG/WebP decode & encode, EXIF `bakeOrientation`, BGRA→PNG/JPEG conversion |
| `archive` | `4.8.3` | ZIP encoding & decoding verification |
| `crypto` | `3.0.8` | Input SHA-256 immutability verification |
| `path` | `1.9.1` | Cross-platform path handling |
| `ffi` | `2.2.0` | Low-level FFI support |

Additionally, a separate `flutter pub get` resolution test verified plugin compatibility:
- `file_picker: 13.6.3` + `share_plus: 13.3.1` + `desktop_drop: 0.9.2` → **FAIL** (`desktop_drop >=0.9.0` requires `cross_file ^0.4.0`; `share_plus >=13.0.0` requires `cross_file ^0.3.5+2`; `file_picker 13.6.3` requires `cross_file ^0.3.5+4`).
- `file_picker: 13.6.3` + `share_plus: 13.3.1` + `desktop_drop: 0.8.4` → **PASS** (resolved 63 dependencies cleanly).

---

## 2. Eight-Operation Validation Matrix

**Overall PoC Result:** `13/13` checks **PASSED** (exit code `0`, total runtime `3382 ms`, temp dir cleaned up `exists=false`).

| # | Operation / Check | Status | Tested API(s) | Observed Result |
|---|-------------------|--------|---------------|-----------------|
| — | Fixture load & streaming | **PASS** | `PdfDocument.openFile`, `supportsStreamingSave` | `docA=20p`, `docB=5p`, `supportsStreamingSave=true` |
| — | Digital signature detection | **PASS** | `useNativeDocumentHandle` → `FPDF_GetSignatureCount` | Returned `0` on unsigned synthetic PDF (API binding works) |
| 1 | **Merge PDF** | **PASS** | `PdfDocument.createNew()`, `pages = [...]`, `saveTo()` | Merged 20p + 5p = `25p`, mixed sizes (A4, Letter landscape, A3, Letter portrait) preserved, extractable text verified, `48,069 B` |
| 2 | **Split PDF** | **PASS** | `PdfDocument.createNew()`, `saveTo()`, `ZipEncoder` | Every page: 5/5 valid; Custom ranges `"1-5, 6-12, 13-20"`: `[5, 7, 8]` pages + valid 3-file ZIP; Fixed groups of 6: `[6, 6, 6, 2]` |
| 3 | **Extract Pages** | **PASS** | `PdfDocument.createNew()`, `pages = [...]`, `saveTo()` | `"1, 3, 5-8"` extracted 6 pages in exact ascending order with text intact |
| 4 | **Remove Pages** | **PASS** *(caveat!)* | `PdfDocument.createNew()` (safe) vs in-place `doc.pages = ...` (bug!) | `createNew()` correctly retained 3 pages (`1, 3, 4`). **In-place trailing-page deletion returned `5/4` pages — CONFIRMED BUG in `pdfrx_engine 0.11.1`!** |
| 5 | **Reorder Pages** | **PASS** | `PdfDocument.createNew()`, `pages = [...]`, `saveTo()` | Reordered `[1,2,3,4,5]` → `[5,2,4,1,3]`; text verified in exact order |
| 6 | **Rotate Pages** | **PASS** | `rotatedCW90()`, `rotatedBy(clockwise180/270)`, `saveTo()` | Rotations `[90, 180, 270, 0, 90]°` verified; extractable text intact (**zero rasterization**) |
| 7 | **Image to PDF** | **PASS** | `image.decodeImage`, `bakeOrientation`, `pw.Document` | 5p output from JPG, EXIF-90 JPG (`400×200` → baked `200×400`), PNG (alpha), WebP; A4/A3/Letter/Original (`192×96 pt`); Fit/Fill verified |
| 8 | **PDF to Image** | **PASS** | `PdfPage.render()`, `img.Image.fromBytes(ChannelOrder.bgra)` | `72 dpi = 595×842 (png, 9,894 B)`; `150 dpi = 1240×1754 (jpg, 72,061 B)`; `300 dpi = 2480×3508 (png, 69,624 B)`; valid 3-file ZIP |
| — | Unicode Tamil filename | **PASS** | `openFile` / `saveTo` with `தமிழ்_ஆவணம்.pdf` | Opened & saved `தமிழ்_வெளியீடு.pdf` (`2p`) cleanly |
| — | Corrupt PDF handling | **PASS** | `PdfDocument.openFile` | Exception thrown & caught gracefully |
| — | Input immutability | **PASS** | `crypto` SHA-256 | All 3 original input PDFs bit-for-bit identical after all operations |

---

## 3. Critical Discoveries & Required Architectural Decisions

### 3.1 Confirmed Bug in `pdfrx_engine 0.11.1` In-Place Trailing Page Deletion
In `pdfrx_engine`'s `_DocumentPageArranger.doShufflePagesInPlace`, `modifiedCount` only increments when a retained page's index changes, its rotation changes, or it originates from another document. Deleting **only trailing page(s)** (e.g., retaining `[0, 1, 2, 3]` from a 5-page PDF) leaves `modifiedCount == 0`, so `assemble()` skips deletion and outputs all 5 pages unchanged!

- **Confirmed fix / mandatory rule:** PDF Karuvi must **always** execute structural exports (Merge, Split, Extract, Remove, Reorder, Rotate) into a fresh **`PdfDocument.createNew()`** destination rather than mutating an opened source document in place. In addition, post-write validation must always assert `outputPageCount == expectedPageCount`.

### 3.2 `saveTo()` Callback Signature
In `pdfrx_engine 0.11.1`, `saveTo` takes a 2-argument callback `(Uint8List chunk, int offset) => FutureOr<int>`. (Verified and compiled cleanly.)

### 3.3 `useNativeDocumentHandle` Signature
In `pdfrx_engine 0.11.1`, `useNativeDocumentHandle` passes the native document address as an **`int`**, which converts directly via `pdfium_dart.FPDF_DOCUMENT.fromAddress(nativeDoc)`.

### 3.4 `PdfImage.pixels` Channel Order
`PdfPage.render()` returns **BGRA8888** pixel bytes. When passing raw pixels into `package:image`, specifying `order: img.ChannelOrder.bgra` prevents red/blue channel swapping.

### 3.5 `desktop_drop` Version Conflict
Verified via `flutter pub get`: pin **`desktop_drop: 0.8.4`** alongside `file_picker: 13.6.3` and `share_plus: 13.3.1` until `file_picker` / `share_plus` migrate to `cross_file ^0.4.0`.

### 3.6 Native Assets Build-Time Note
On first run, `pdfium_dart 0.4.5` automatically downloaded `pdfium-linux-x64.tgz` (`chromium%2F8125`), verified its SHA-256 digest, and compiled `pdfrx_pdfium_gate` using system C tooling. Subsequent runs reused the cached native asset.

---

## 4. Preliminary Timing & Memory Observations (Linux x64, Dart VM JIT)

> **Caveat:** These numbers were measured in **Dart VM JIT mode** on Linux x64 (`dart run`), NOT in an AOT-compiled Flutter release app on Windows or Android. Process `maxRSS` includes the Dart JIT compiler baseline (`551.3 MB` at `main()` entry before loading any fixtures). Treat only relative scaling as indicative; real AOT/release benchmarks remain **Pending** for Phase 5.

Synthetic text+vector PDFs (reverse entire page order + rotate page 0 by 90° CW + streaming `saveTo()`):

| Fixture | Open Time | Reverse + Rotate + Save | Output Size | Verified | Process `maxRSS` (JIT) |
|---------|-----------|-------------------------|-------------|----------|------------------------|
| 10 pages | `2 ms` | `16 ms` | `19,508 B` | `true` | `749.8 MB` |
| 100 pages | `4 ms` | `53 ms` | `192,043 B` | `true` | `749.8 MB` |
| 500 pages | `18 ms` | `232 ms` | `961,524 B` | `true` | `754.1 MB` |

Note the near-zero RSS growth (`+4.3 MB`) between 100-page and 500-page operations.

---

## 5. Validation Coverage & Pending Items

| Validation Category | Status | Notes |
|---------------------|--------|-------|
| Linux x64 Dart VM PDF Engine PoC (all 8 ops) | **PASSED** | `13/13` automated checks passed |
| `desktop_drop` / `file_picker` / `share_plus` resolution | **VERIFIED** | `desktop_drop: 0.8.4` required |
| Signed PDF positive test (`sigCount > 0`) | **Pending** | API binding verified (`sigCount == 0`); test with a genuinely signed sample PDF in Phase 5 |
| Password-protected PDF open test | **Pending** | `passwordProvider` API documented in `pdfrx`; verify with encrypted fixture in Phase 5 |
| Windows x64 build & runtime test | **Pending** | Unavailable in Linux sandbox (requires Windows + MSVC + Developer Mode / GitHub Actions `windows-latest`) |
| Android ARM64 APK build | **Pending** | Android NDK not installed in current sandbox (will be enabled in CI / local build) |
| Android emulator / physical device runtime test | **Pending** | No AVD or physical Android device attached |
| Image-heavy 500-page PDF benchmark (AOT release) | **Pending** | Scheduled for Phase 5 |

---

## 6. Recommendation for Approval Gate

**Go / No-Go:** **GO** — Proceed to Phase 1 once approved, using the validated hybrid stack (`pdfrx 3.9.1` / `pdfrx_engine 0.11.1` + `pdf 3.14.0` + `image 4.15.1` + `archive 4.8.3` + pinned `desktop_drop 0.8.4`), enforcing `PdfDocument.createNew()` for all structural exports, and running Windows/Android builds via GitHub Actions (plus manual device verification prior to `v1.0.0` release).

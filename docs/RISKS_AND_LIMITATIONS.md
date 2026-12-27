# Risks, Limitations & Mitigations — PDF Karuvi

| ID | Risk / Limitation | Severity | Likelihood | Impact | Mitigation / Fallback |
|----|-------------------|----------|------------|--------|-----------------------|
| **R-1** | `cross_file` dependency conflict (`desktop_drop 0.9.2` requires `^0.4.0` vs `file_picker 13.6.3` & `share_plus 13.3.1` on `^0.3.x`) | **High** | **Confirmed** (`flutter pub get`) | `flutter pub get` fails if latest versions are combined blindly | Pin `desktop_drop: 0.8.4` (`cross_file: ^0.3.4+2`, verified resolving 63 packages). Fallback: `super_drag_and_drop: 0.9.1`. |
| **R-2** | Trailing page deletion bug in `pdfrx_engine 0.11.1` `_DocumentPageArranger.doShufflePagesInPlace` | **High** | **Confirmed** (PoC returned `5/4` pages) | Mutating `doc.pages` in place skips deletion when only trailing page(s) are dropped | Always construct output via `PdfDocument.createNew()` for Remove/Extract/Split/Reorder/Merge, and validate exact output page count before finalizing. |
| **R-3** | Android NDK & Windows MSVC + Developer Mode required to compile `pdfrx_pdfium_gate.c` | **Medium** | Confirmed | Builds fail on machines lacking C toolchain, NDK, or Windows symlinks | Explicitly install/pin NDK in GitHub Actions and document exact Windows setup steps. |
| **R-4** | Loss of catalog-level bookmarks (`/Outlines`), metadata (`/Title`, `/Author`), and `/AcroForm` tree on `PdfDocument.createNew()` | **Medium** | **Confirmed** (fidelity test) | Restructured outputs lose outlines, `/Info` metadata, and catalog-level AcroForm tree; **hyperlinks, text annotations, page-level widgets, text, vectors, and transparent PNGs are preserved** | Document clearly in UI/README/release notes; show `OutlineNoticeBanner` whenever `hasOutline == true`. |
| **R-15** | Shared XObject image stream duplication during `FPDF_ImportPages` into `createNew()` | **Low-Medium** | **Confirmed** (50p image-heavy test: `40 KB` → `1.18 MB`) | PDFs reusing a single large image across many pages (e.g., repeated watermarks/backgrounds) may increase in file size after structural export | Document accurately in known limitations; do not rasterize or introduce out-of-scope compression. |
| **R-5** | Digital signature invalidation | **Medium** | Certain on modify | Any edit/save breaks cryptographic PDF signatures | Detect `FPDF_GetSignatureCount > 0` via PDFium FFI and display warning banner before export; never modify original input. |
| **R-6** | Large PDF memory pressure (500+ pages, high-DPI rasterization, image-heavy PDFs) | **Medium** | Medium | OOM crashes on mobile devices during batch rendering or large Image-to-PDF builds | Use `saveTo()` streaming save, sequential 1-page-at-a-time PDF-to-Image rendering with immediate `dispose()`, bounded LRU thumbnail cache, and per-image buffer release in Image-to-PDF. |
| **R-7** | Current sandbox lacks Windows host, Android NDK, Android emulator, and physical Android device | **High** | Confirmed | Windows desktop runtime and Android device runtime cannot be executed inside this Linux VM | Run pure Dart/PDFium PoC on Linux x64 now; validate Android/Windows builds via GitHub Actions and clearly mark device/manual tests **Pending** until executed. |
| **R-8** | Flutter 3.50 `material_ui` decoupling with `pdfrx 3.9.1` | **Low-Medium** | Confirmed | Default `pdfrx` viewer context menu labels/theming may fall back or warn without `material_ui` setup | Keep custom tool UIs built directly on `PdfPageView` / `PdfDocument`; wire `material_ui` theme/localizations where `PdfViewer` is embedded. |
| **R-9** | Large APK / Windows binary size due to bundled PDFium (`libpdfium.so` / `pdfium.dll`) | **Low** | Certain | APK likely ~20–35 MB per ABI | Ship Android ARM64 (`--target-platform android-arm64`) as primary APK instead of fat multi-ABI APK. |
| **R-10** | Encrypted PDFs (user/owner passwords) & unsupported exotic PDF features (XFA forms, corrupted xref) | **Medium** | Medium | Operations fail or prompt repeatedly | Use `passwordProvider` interactively (never persist passwords), never bypass encryption, and surface clear `AppFailure` error messages. |
| **R-11** | `pdfium_dart` build-time download of `bblanchon/pdfium-binaries` | **Low** | Low | First build on a fresh machine needs internet access; offline build fails without cache | Cache `.dart_tool` / native assets in CI; integrity is protected by pinned SHA-256 checksums. Runtime remains 100% offline. |
| **R-12** | Windows SmartScreen warning on unsigned personal installer `.exe` | **Low** | High | First-run warning dialog for public downloaders | Provide SHA-256 checksums and transparent installation docs; code signing can be added later if desired. |
| **R-13** | WebP edge cases (animated WebP, unusual color spaces) in pure Dart `image` package | **Low** | Low | Rare animated WebP only embeds first frame or fails decoding | Decode gracefully, reject unreadable files with `UnsupportedImageFormatFailure`, document static WebP support. |
| **R-14** | Build artifacts / temp files orphaned on crash or power loss | **Low** | Low | Disk usage creeps over time | Startup sweep removes orphaned `pdf_karuvi_job_*` directories; `try/finally` cleans up on success, cancel, and error. |

---

## Known Limitations Accepted for v1.0.0

- Windows x64 only (no ARM64 Windows installer initially).
- Android ARM64 (`arm64-v8a`, API 24+) primary target (32-bit `armeabi-v7a` omitted unless requested).
- Bookmarks/outlines are not automatically rebuilt across Split/Extract/Merge operations.
- Interactive AcroForm fields may not preserve full interactivity across multi-document merges.
- No OCR, compression, annotation, editing, or signing (strictly outside the 8-tool scope).

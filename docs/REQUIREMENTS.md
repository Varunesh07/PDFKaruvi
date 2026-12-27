# Requirements — PDF Karuvi (PDF கருவி)

**Version:** 1.0 (Phase 0 Baseline)  
**App Name:** PDF Karuvi (`PDF கருவி`)  
**Tagline:** Organize. Convert. Done.  
**Initial Release Target:** `v1.0.0`  
**Android Application ID:** `com.varunesh.pdfkaruvi`  
**Target Platforms:** Windows 10/11 (x64) and Android (ARM64 `arm64-v8a`, `minSdk` 24 / Android 7.0+)

---

## 1. Core Principles

1. **100% offline processing:** No runtime network access, uploads, external APIs, or cloud storage.
2. **Single shared codebase:** Flutter + Dart targeting Windows desktop and Android mobile.
3. **Zero backend / zero tracking:** No server, database, authentication, telemetry, analytics, ads, subscriptions, paid APIs, or AI features.
4. **Input preservation:** Original input files are never modified; all writes go through safe staging/temporary files.
5. **Quality preservation:** Structural PDF operations (merge, split, extract, remove, reorder, rotate) preserve text, vector graphics, page dimensions, and orientation without rasterization.
6. **Lightweight & reliable:** Responsive UI with bounded memory usage and explicit resource disposal.
7. **Minimal, professional UX:** Neutral surfaces, muted PDF red accent, light/dark/system themes, no decorative clutter.
8. **Feature parity:** All eight tools operate on both Windows and Android.

---

## 2. In-Scope Functional Requirements (Exactly 8 Tools)

No additional PDF utilities may be added without explicit approval.

### 2.1 Organize PDF

| ID | Tool | Functional Requirements |
|----|------|-------------------------|
| **FR-1** | **Merge PDF** | Select multiple PDFs; display filename, page count, file size; preview individual documents; drag-and-drop reorder; remove items; add more files before export; merge in specified order; choose output filename & location; preserve dimensions, orientation, text, and vectors. |
| **FR-2** | **Split PDF** | Modes: (a) every page into its own PDF, (b) custom page ranges (e.g., `1-5, 6-12, 13-20` -> 3 files), (c) fixed-size page groups. Show page thumbnails, validate ranges, generate predictable filenames, export to selected folder or ZIP archive. |
| **FR-3** | **Extract Pages** | Display page thumbnails; individual selection via checkbox or direct tap/click; select all, deselect all, invert selection; manual range input (e.g., `1, 3, 5-8`); export selected pages as a single new PDF preserving original page order; show selected page count. |
| **FR-4** | **Remove Pages** | Display selectable page thumbnails; mark pages for removal with clear visual distinction from retained pages; display remaining page count; undo selection changes before export; block exporting an empty PDF; export new PDF containing only retained pages without modifying original. |
| **FR-5** | **Reorder Pages** | Responsive thumbnail grid; drag-and-drop reorder working naturally for desktop mouse and mobile touch; move selected pages; move-to-start and move-to-end actions; display original and updated positions; undo, redo, reset to original order; export using final sequence. |
| **FR-6** | **Rotate Pages** | Rotate individual or multiple selected pages; clockwise and anticlockwise; 90°, 180°, 270°; rotate-all; immediate thumbnail update; reset and undo; non-destructive rotation without rasterization. |

### 2.2 Convert PDF

| ID | Tool | Functional Requirements |
|----|------|-------------------------|
| **FR-7** | **Image to PDF** | Select multiple images (JPG, JPEG, PNG, WebP); preview images; drag-and-drop reorder; remove images; portrait/landscape orientation; A4, A3, Letter, and original-image-based page sizes; configurable margins; fit and fill modes; honor EXIF orientation; preserve aspect ratio; export single PDF. |
| **FR-8** | **PDF to Image** | Display page thumbnails; convert all or selected pages; PNG and JPEG output; configurable resolution (72, 150, 300 DPI); preview selected pages before conversion; predictable filenames (e.g., `document_page_001.png`); export to folder or ZIP archive; Android share-sheet integration; bounded-batch rendering to cap memory. |

### 2.3 Cross-Cutting Functional Requirements

| ID | Requirement |
|----|-------------|
| **FR-9** | **Settings (Minimal):** Theme (Light / Dark / System), default output directory (where supported), default image export format, default image export DPI, default PDF page size, About, app version, open-source licenses, GitHub link when published. Stored locally only. |
| **FR-10** | **Export Success & Post-Actions:** Summary screen with open output file, open output folder (Windows), and share generated file(s) (Android). |
| **FR-11** | **Overwrite Safety:** Prompt for confirmation before overwriting any existing output file. |
| **FR-12** | **Encrypted & Signed PDF Handling:** Detect password-protected PDFs and prompt interactively (never persist passwords, never bypass encryption). Detect digitally signed PDFs and warn users that modifications may invalidate signatures. |
| **FR-13** | **Progress & Cancellation:** Progress indicators for long-running exports; cancellation where technically supported by the engine; prevent duplicate concurrent exports. |

---

## 3. Out-of-Scope Features (Explicitly Excluded)

- Separate image compression tool or PDF compression/optimization tool
- OCR, text editing, PDF annotation/drawing, watermarking, form filling, redaction
- Digital signing or certificate management
- Encryption / password removal tool (only interactive opening of already-encrypted inputs)
- PDF-to-Word / Office / HTML conversions or Office-to-PDF
- Accounts, authentication, cloud sync, backend server, database
- Document library / recent files database / analytics / telemetry / ads / AI features

---

## 4. Non-Functional Requirements

| ID | Category | Requirement |
|----|----------|-------------|
| **NFR-1** | **Privacy & Security** | Zero network calls at runtime; no logging of document contents; no persisted PDF passwords; temp files deleted on success, failure, and cancel. |
| **NFR-2** | **Reliability & File Safety** | Atomic staging writes where filesystem supports rename; validate generated PDFs before finalizing; graceful errors for corrupt, unsupported, encrypted, or out-of-space conditions. |
| **NFR-3** | **Performance & Memory** | Lazy thumbnail generation for visible/nearby pages; bounded thumbnail cache; streaming PDF save (`saveTo`) when available; bounded-batch page-to-image rendering; explicit native PDF resource disposal; heavy work off UI thread. Test target sizes: 10, 100, and 500 pages (including image-heavy PDFs). |
| **NFR-4** | **Usability & Accessibility** | Material 3 with keyboard shortcuts and mouse ergonomics on Windows; touch-friendly targets, safe areas, and native back navigation on Android; Unicode filename support including Tamil. |
| **NFR-5** | **Distribution** | Self-contained release artifacts requiring no end-user SDKs (Flutter, Python, Java): Windows x64 installer + portable ZIP, Android ARM64 APK, SHA-256 checksums. |
| **NFR-6** | **Licensing** | Permissively licensed dependencies only (MIT, Apache-2.0, BSD-3-Clause); no copyleft (GPL/AGPL) or commercial SDK lock-in. |
| **NFR-7** | **Maintainability** | Shared core services separated from UI widgets; no duplicated PDF logic across tools; pinned validated dependency versions; automated unit & integration tests. |

# Data & File Flow — PDF Karuvi

Because PDF Karuvi is 100% offline with no backend, database, or REST API, this document describes **local file lifecycle, safe staging, temporary cleanup, Android content URI handling, and ZIP streaming**.

---

## 1. Safe Export Workflow (All Tools)

```mermaid
flowchart LR
    A["User selects input\n(Dialog / Drop / SAF)"] --> B["Validate & inspect\n(magic bytes, encrypted,\nsignatures, page count)"]
    B --> C["User configures operation\n(order, ranges, rotations,\nDPI, margins)"]
    C --> D{"Overwrite check\n(exists at target?)"}
    D -- "Yes & declined" --> C
    D -- "Yes (confirmed) / No" --> E["Acquire export mutex\nCreate job temp dir"]
    E --> F["Process & write to\nstaging file(s)"]
    F --> G{"Cancelled or\nError?"}
    G -- "Yes" --> H["Delete staging/temp\nRelease handles\nShow error/cancelled"]
    G -- "No" --> I["Validate output\n(non-empty, re-open PDF\n& verify page count)"]
    I --> J["Move/rename staging\nto final destination"]
    J --> K["Delete job temp dir\nRelease handles\nShow success screen"]
```

### Non-Negotiable Safety Rules
1. **Input immutability:** The target path is compared (normalized canonical path) against all open input paths. Overwriting an open input file directly is **blocked**.
2. **Staging-before-publish:** Write to `<destDir>/.pdf_karuvi_tmp_<id>` (same filesystem for atomic `rename`) where writable, or job temp dir followed by copy+verify+delete when crossing filesystems / Android SAF destinations.
3. **Post-write validation:** Every generated PDF is reopened with `pdfrx_engine` to verify it parses cleanly and matches the expected page count before renaming to the final path.
4. **Guaranteed cleanup:** Job temp directories are deleted inside `try/finally` blocks on success, failure, and user cancellation. Startup runs a safe sweep of orphaned `pdf_karuvi_job_*` directories older than the current session.

---

## 2. Platform File Access Flows

### 2.1 Windows (x64)
1. **Import:** `file_picker` returns direct NTFS/filesystem paths, or `desktop_drop` provides dropped `XFile.path`.
2. **Processing:** PDFium reads directly from the original file path (read-only) — zero unnecessary copying of large input PDFs.
3. **Export:** User picks folder/file path (or uses default output directory from Settings). Staging file is placed alongside destination for atomic rename.
4. **Post-export:** `Open File` invokes OS shell launch; `Open Folder` invokes `explorer.exe /select,"<path>"` safely.

### 2.2 Android (ARM64, API 24+)
1. **Import:** `file_picker` invokes Android Storage Access Framework (`ACTION_OPEN_DOCUMENT`), avoiding broad `MANAGE_EXTERNAL_STORAGE` permissions.
2. **Content URI handling:** Because PDFium native FFI requires seekable local file access (or byte streams), content URIs (`content://...`) are copied into `<appCache>/pdf_karuvi_inputs/<sessionId>/<sanitizedName>` with exact stream copying and cleaned up when the tool session closes.
3. **Export:**
   - Single output file: `file_picker` save dialog / SAF URI writer (streams bytes from validated staging file).
   - Multiple outputs (Split PDF / PDF to Image): export as **ZIP archive** (recommended default for easy sharing/saving on Android) OR user-selected SAF directory tree.
4. **Post-export:** `share_plus` shares generated file(s) via Android `FileProvider` `ACTION_SEND` / `ACTION_SEND_MULTIPLE` intents.

---

## 3. Output Filename Generation (`OutputNamingService`)

Rules:
- Preserve Unicode characters including **Tamil** (`தமிழ்_ஆவணம்.pdf`).
- Strip illegal filesystem characters (`< > : " / \ | ? *` and control chars `\x00-\x1F`) and trailing dots/spaces (Windows compatibility).
- Trim Windows reserved device names (`CON`, `PRN`, `AUX`, `NUL`, `COM1–9`, `LPT1–9`).
- Limit base name length safely while preserving extension (e.g., max 180 UTF-16 code units).

| Tool | Default Output Naming Pattern | Example |
|------|-------------------------------|---------|
| Merge PDF | `<firstName>_merged.pdf` (editable) | `report_merged.pdf` |
| Split — Every page | `<baseName>_page_<NNN>.pdf` | `notes_page_001.pdf` |
| Split — Custom ranges | `<baseName>_part_<NN>_pages_<start>-<end>.pdf` | `book_part_01_pages_1-5.pdf` |
| Split — Groups of K | `<baseName>_group_<NN>_pages_<start>-<end>.pdf` | `book_group_01_pages_1-4.pdf` |
| Split — ZIP | `<baseName>_split.zip` | `book_split.zip` |
| Extract Pages | `<baseName>_extracted.pdf` | `slides_extracted.pdf` |
| Remove Pages | `<baseName>_removed.pdf` | `draft_removed.pdf` |
| Reorder Pages | `<baseName>_reordered.pdf` | `scan_reordered.pdf` |
| Rotate Pages | `<baseName>_rotated.pdf` | `scan_rotated.pdf` |
| Image to PDF | `images_to_pdf_<YYYYMMDD_HHMM>.pdf` (editable) | `images_to_pdf_20261226_1200.pdf` |
| PDF to Image | `<baseName>_page_<NNN>.<png\|jpg>` | `document_page_001.png` |
| PDF to Image — ZIP | `<baseName>_images.zip` | `document_images.zip` |

Duplicate collision avoidance (for batch outputs inside a folder/ZIP): append `_2`, `_3`, etc. before extension.

---

## 4. Password & Privacy Data Handling

- Passwords entered for encrypted PDFs live strictly in transient local memory during `PdfDocument.openFile(..., passwordProvider: ...)` and are **never** written to disk, `SharedPreferences`, logs, or Riverpod global state.
- Application logs (debug only) record operation type, duration, page count, and error class — **never** document filenames containing sensitive text in crash dumps, document contents, or extracted text.

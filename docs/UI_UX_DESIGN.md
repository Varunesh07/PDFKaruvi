# UI/UX Design Specification — PDF Karuvi

**Visual Identity:** Clean, utilitarian desktop & mobile PDF toolkit — neutral surfaces, muted PDF red accent, zero decorative clutter.

---

## 1. Brand & Visual System

- **Application Name:** PDF Karuvi (`PDF கருவி`)
- **Tagline:** Organize. Convert. Done.
- **Icon Concept:** Geometric folded-corner PDF document silhouette paired with a minimal precision tool mark (subtle wrench/gear/slice notch) in muted PDF red on a crisp neutral tile.
- **Theme Support:** Light, Dark, and System (follows OS setting by default).

### Color Palette (Muted PDF Red + Neutral Surfaces)

| Token | Light Mode | Dark Mode | Usage |
|-------|------------|-----------|-------|
| Primary Accent | `#B33A3A` | `#D96B6B` | Primary export CTA, active selection borders, tool category highlight |
| Primary Container | `#F6E3E3` | `#4A2323` | Active nav indicator, selected badge tint |
| Background | `#F7F7F8` | `#121315` | Main window canvas |
| Surface | `#FFFFFF` | `#1B1D21` | Tool cards, side panels, toolbar, dialogs |
| Surface Variant | `#EFEFF1` | `#24272C` | Thumbnail well, input fields, preview backdrop |
| Border / Divider | `#DCDCE0` | `#32363D` | Crisp 1 px hairline separation (avoid heavy shadows) |
| Text Primary | `#1A1C1E` | `#ECEDEE` | Headings, labels |
| Text Secondary | `#5C6066` | `#A0A6AE` | Descriptions, metadata |
| Destructive / Remove | `#B3261E` | `#F2B8B5` | Pages marked for removal, error banners |

### Design Guardrails
- No heavy gradients, glassmorphism, neon glows, oversized rounded cards, or decorative KPI dashboards.
- Standard border radius: `8 px` for cards/buttons/inputs, `4 px` for page thumbnails.
- Spacing grid: `4 / 8 / 12 / 16 / 24 px`.
- Typography: Clean sans-serif system font with proper Tamil glyph fallback (Noto Sans Tamil on Android / Nirmala UI on Windows).

---

## 2. Navigation & Screen Map

```mermaid
flowchart LR
    Home["Home Screen"] --> Merge["Merge PDF"]
    Home --> Split["Split PDF"]
    Home --> Extract["Extract Pages"]
    Home --> Remove["Remove Pages"]
    Home --> Reorder["Reorder Pages"]
    Home --> Rotate["Rotate Pages"]
    Home --> Img2Pdf["Image to PDF"]
    Home --> Pdf2Img["PDF to Image"]
    Home --> Settings["Settings"]
    Merge & Split & Extract & Remove & Reorder & Rotate & Img2Pdf & Pdf2Img --> Success["Export Success View"]
```

### Home Screen Layout
- Compact header showing app mark, **PDF Karuvi** (`PDF கருவி`), tagline (*Organize. Convert. Done.*), and Settings icon button.
- Two clear category sections:
  1. **Organize PDF** (6 tools): Merge PDF, Split PDF, Extract Pages, Remove Pages, Reorder Pages, Rotate Pages
  2. **Convert PDF** (2 tools): Image to PDF, PDF to Image
- Each tool card shows: crisp icon, short title, and 1-line description (e.g., *"Combine multiple PDFs into one file"*).

---

## 3. Adaptive Desktop vs. Mobile Layouts

### Windows Desktop (≥ 900 px width)
- Resizable window (min `960 × 640`, default `1200 × 760`).
- Compact top app bar (`48–52 px`) with back navigation, current tool title, document summary badge, and quick action icons.
- Optional collapsible left navigation rail/sidebar (`200–220 px`) for instant switching between the 8 tools + Settings.
- Tool workspace split horizontally:
  - **Left/Center (flexible):** Large thumbnail grid or document preview area with native mouse wheel scroll, drag-and-drop drop zone, and hover preview icon.
  - **Right Inspector Panel (`300–340 px`):** Operation controls (split modes, range field, DPI/format, page size/margins, output filename/folder) and prominent primary **Export** button anchored at the bottom.
- Keyboard shortcuts: `Ctrl+O` (Add/Open), `Ctrl+S` (Export), `Ctrl+Z` (Undo), `Ctrl+Y` (Redo), `Ctrl+A` (Select all), `Esc` (Clear/Close preview), `Delete` (Remove selected item in queues).

### Android Mobile (< 600 px width)
- Compact `AppBar` with native back navigation and overflow menu; respects safe areas & system gesture bars.
- Home screen: **2-column tool grid** on standard phones (collapses to 1-column only on ultra-narrow widths `< 320 px` or large font scale).
- Tool screens:
  - Full-width responsive thumbnail grid (2–3 columns depending on width) with **48×48 dp** touch targets.
  - **Reorder Pages:** Long-press drag-and-drop (haptic feedback) plus quick toolbar buttons (*Move to start*, *Move to end*) for effortless one-handed reordering.
  - Operation options presented in a compact expandable bottom sheet or segmented control above the pinned bottom primary action bar.
  - Proper keyboard avoidance when entering custom page ranges or output filenames.

---

## 4. Shared Tool UX Patterns

1. **Empty State:** Crisp bordered drop/pick zone with tool icon, concise instructions (*"Drop PDF files here or browse"* on Windows; *"Select a PDF document"* on Android), and a single primary pick button.
2. **Digital Signature Warning:** Non-blocking amber banner whenever `signatureCount > 0`.
3. **Loading & Processing States:**
   - Thumbnail placeholders appear immediately with lazy rendering as items scroll into view.
   - Export modal/bar shows current step, `X / Y pages`, determinate progress bar when countable, and a **Cancel** button.
4. **Error State:** Inline validation (e.g., invalid range `5-2` or out-of-bounds page) disables Export until resolved; runtime failures show an actionable dialog explaining what went wrong.
5. **Overwrite Confirmation:** Clear Yes/No dialog displaying the existing target filename and size before overwriting.
6. **Export Success Screen:** Displays output file name(s), total size, page/image count, and elapsed time, with platform-appropriate actions:
   - Windows: **Open File**, **Open Folder**, **Done / New Task**
   - Android: **Open File**, **Share**, **Done / New Task**

---

## 5. Per-Tool Control Highlights

| Tool | Primary Visual Surface | Key Controls |
|------|------------------------|--------------|
| Merge PDF | Vertical reorderable document list (filename, pages, size, preview, drag handle, delete) | Add PDFs, output filename/dir, Merge |
| Split PDF | Page thumbnail strip/grid with group color tags | Mode selector (All / Ranges / Fixed N), range input + validation, Folder or ZIP |
| Extract Pages | Multi-select thumbnail grid with checkboxes | Select All / Deselect / Invert, range input, selected count badge |
| Remove Pages | Thumbnail grid with dimmed/strikethrough overlay on marked pages | Remaining count badge, Undo, block export when 0 pages remain |
| Reorder Pages | Responsive drag-and-drop thumbnail grid showing `orig → new` position badge | Move to Start / End, Undo / Redo / Reset |
| Rotate Pages | Thumbnail grid with live visual rotation preview & degree badge | Rotate Selected CW/CCW (90°/180°/270°), Rotate All, Undo, Reset |
| Image to PDF | Reorderable image preview grid with orientation badge | Orientation, Page Size (A4/A3/Letter/Original), Margins, Fit/Fill |
| PDF to Image | Selectable page thumbnail grid + preview modal | All / Selected, Format (PNG/JPEG), DPI (72/150/300), Folder or ZIP |

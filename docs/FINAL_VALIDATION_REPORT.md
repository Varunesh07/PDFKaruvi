# Final Implementation & Validation Report — PDF Karuvi (PDF கருவி)

**Version:** `v1.0.0` (**Published Official Stable Release**)  
**Application Name:** PDF Karuvi (`PDF கருவி`)  
**Tagline:** Organize. Convert. Done.  
**Android Application ID:** `com.varunesh.pdfkaruvi`  
**Public Repository:** https://github.com/Varunesh07/PDFKaruvi  
**Official Release:** https://github.com/Varunesh07/PDFKaruvi/releases/tag/v1.0.0  
**Signed Release Workflow:** https://github.com/Varunesh07/PDFKaruvi/actions/runs/52069756406  
**Publish Workflow:** https://github.com/Varunesh07/PDFKaruvi/actions/runs/52070903078  
**Report Date:** 2026-12-27

---

## 1. Official Release Assets (Post-Publication Verified)

All URLs returned unauthenticated **HTTP 200** and passed `sha256sum -c SHA256SUMS.txt`.

| Asset | Size | SHA-256 | Direct Download |
|-------|------|---------|-----------------|
| `PDFKaruvi-v1.0.0-Android-arm64.apk` | `32,079,584 B` | `0a35127443cb181636d0f7bd1f07e44091f3807b7e9de758b4b1655398c86084` | https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Android-arm64.apk |
| `PDFKaruvi-v1.0.0-Windows-x64-Setup.exe` | `14,689,411 B` | `a6ae669fff9147bf6a57e346433ecfda8459651a403311512c27ff6a7e32815b` | https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Windows-x64-Setup.exe |
| `PDFKaruvi-v1.0.0-Windows-x64-Portable.zip` | `17,941,366 B` | `edc7219a8d775a21cf16c9a7a86cb8b5aed8af78a5d59e2f00a811cd7ca389e0` | https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/PDFKaruvi-v1.0.0-Windows-x64-Portable.zip |
| `SHA256SUMS.txt` | `314 B` | `cd039241e52ada9608321cd7e4aaca9cc835ed93ee3bda1c1eced48b5fa6c479` | https://github.com/Varunesh07/PDFKaruvi/releases/download/v1.0.0/SHA256SUMS.txt |

---

## 2. Production Android Signing Verification

Verified both in CI and independently after downloading the public release APK using Android Build-Tools `36.0.0` `apksigner verify --verbose --print-certs`:

- **Result:** `Verifies` (`APK Signature Scheme v2: true`, 1 signer)
- **Key algorithm / size:** `RSA 4096-bit`
- **Signer DN:** `CN=Varunesh, OU=None, O=Nonr, L=Salem, ST=TN, C=IN`
- **Certificate SHA-256:** `3d2949d174919ccdbda10ef6de3bd5b2394171fb8366faa6e2956c06ad56f6fc`
- **Certificate SHA-1:** `c23b8664e5beea9861e45fc955b3cde13b5320f7`
- **Permissions (`aapt2 dump permissions`):** Only `com.varunesh.pdfkaruvi.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` — zero `INTERNET`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `MANAGE_EXTERNAL_STORAGE`, or `READ_MEDIA_*` permissions.
- **Native libraries (`lib/arm64-v8a/`):** `libpdfium.so` (`6,598,376 B`), `libpdfrx_pdfium_gate.so` (`8,968 B`), `libflutter.so` (`11,346,352 B`), `libapp.so` (`8,913,880 B`).

No keystore or passwords exist in Git history or CI logs; temporary decoded signing files were removed via `if: always()` in `.github/workflows/release.yml`.

---

## 3. Windows x64 Release Bundle Verification

Verified inside the live downloaded `PDFKaruvi-v1.0.0-Windows-x64-Portable.zip` and Inno Setup 6 installer build log:

- `pdf_karuvi.exe` (`74,240 B`)
- `flutter_windows.dll` (`21,332,480 B`)
- `pdfium.dll` (`7,586,816 B`)
- `pdfrx_pdfium_gate.dll` (`107,008 B`)
- `data/app.so` (`10,404,824 B`), `data/icudtl.dat` (`864,880 B`)
- Plugin DLLs: `desktop_drop_plugin.dll`, `share_plus_plugin.dll`, `url_launcher_windows_plugin.dll`, `dartjni.dll`
- No Flutter, Dart, or dev tools required by end users. Installer is unsigned (Windows SmartScreen may prompt on first run).

---

## 4. Full Validation Summary

| Check | Tier | Status | Details |
|-------|------|--------|---------|
| `flutter analyze --no-fatal-infos` | Static Analysis | **PASS** | `0` errors, `0` warnings, `22` info hints |
| `test/unit/core_utils_test.dart` | Automated Unit | **PASS (`14/14`)** | Range parsing, Tamil/Windows naming, layout math, LRU cache, rotation, formatters, error mapping |
| `test/widget_test.dart` | Automated Widget | **PASS (`3/3`)** | Desktop `1280×800`, mobile `390×844` (0 overflow), Settings dark theme |
| `test/integration/pdf_fidelity_and_regression_test.dart` | Automated Integration & Regression | **PASS (`3/3`)** | Trailing-page deletion regression (`5` vs `4`), rich fidelity test, all 8 ops end-to-end + Tamil Unicode + corrupt PDF + SHA-256 + temp cleanup |
| Android ARM64 signed release build | CI Release Build | **PASS** | Run `52069756406` (`7m11s`) |
| Windows x64 release, portable ZIP & installer | CI Release Build | **PASS** | Run `52069756406` (`5m12s`) |
| Vivo V40 (Android) manual test | Physical Device | **PASS** | Confirmed by repository owner (`Varunesh07`) |
| Windows 10 laptop manual test | Physical Device | **PASS** | Confirmed by repository owner (`Varunesh07`) |
| Post-publication HTTP 200, `sha256sum -c`, `apksigner`, ZIP check | Live Verification | **PASS** | All 6 public URLs returned HTTP 200; all 3 checksums `OK` |
| Git history secret & binary scan | Security Check | **PASS** | Zero keystores, passwords, `.env`, or binary artifacts |

---

## 5. Known Limitations

- Bookmarks/outlines (`/Outlines`), document metadata (`Title`, `Author`, `Subject`, `Keywords`), and catalog-level `/AcroForm` tree are not copied into restructured PDFs (PDFium exposes read-only `FPDF_GetMetaText`; UI shows non-blocking notices). Hyperlinks, page-level annotations, text, embedded fonts, vector graphics, transparent PNGs, mixed page sizes/orientations, and lossless rotations are preserved.
- Modifying a digitally signed PDF invalidates cryptographic signatures on the exported copy (UI warns; original remains untouched).
- Shared image XObjects duplicate per imported page during `FPDF_ImportPagesByIndex`, which may increase file size for PDFs reusing one large image across many pages.
- Windows installer is unsigned; Windows SmartScreen may show a warning on first run.
- If a clean Windows 10 installation reports a missing `vcruntime140.dll`, install the official Microsoft Visual C++ Redistributable (x64).

---

## 6. Future Release Procedure

1. Update version in `pubspec.yaml` (e.g., `1.0.1+2`), `windows/runner/Runner.rc`, `scripts/pdf_karuvi.iss`, `lib/features/settings/settings_screen.dart`, `README.md`, and `CHANGELOG.md`.
2. Add release notes in `docs/RELEASE_NOTES_vX.Y.Z.md`.
3. Commit with a simple English one-liner and push to `main`.
4. Tag and push `vX.Y.Z` (`git tag -a vX.Y.Z -m "PDF Karuvi vX.Y.Z"` and `git push origin vX.Y.Z`) — the existing GitHub Actions secrets reuse the exact same permanent Android signing key (`CN=Varunesh`, `SHA-256: 3d2949d1...`).
5. Once `.github/workflows/release.yml` passes and stages the draft, run `.github/workflows/publish-release.yml` (inputs `tag=vX.Y.Z`, `title="PDF Karuvi vX.Y.Z"`).

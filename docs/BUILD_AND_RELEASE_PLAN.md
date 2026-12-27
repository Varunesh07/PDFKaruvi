# Build & Release Plan — PDF Karuvi

**Initial Release:** `v1.0.0`  
**Application Name:** PDF Karuvi  
**Android Application ID:** `com.varunesh.pdfkaruvi`  
**Suggested GitHub Repository:** `PDF-Karuvi` *(do not publish or cut releases without explicit approval)*

---

## 1. Release Artifacts & Naming

```text
PDFKaruvi-v1.0.0-Android-arm64.apk
PDFKaruvi-v1.0.0-Windows-x64-Setup.exe
PDFKaruvi-v1.0.0-Windows-x64-Portable.zip
SHA256SUMS.txt
```

Plus repository release documentation:
- Release notes (`CHANGELOG.md` / GitHub Release body)
- Installation instructions (including Windows SmartScreen / Android sideloading note for unsigned/self-signed personal builds)
- `THIRD_PARTY_NOTICES.md` (PDFium + MIT/Apache-2.0/BSD-3-Clause notices)

---

## 2. Build Requirements per Target

### Windows x64
- Host: Windows 10/11 (or GitHub Actions `windows-latest`)
- Prerequisites:
  - Flutter `3.50.0` / Dart `3.14.0`
  - Visual Studio 2022+ with **Desktop development with C++** & Windows SDK (needed by `native_toolchain_c` for `pdfrx_pdfium_gate.dll`)
  - **Windows Developer Mode enabled** (required by `pdfrx` build symlinks)
  - Inno Setup 6 (`iscc.exe`) for installer packaging
- Build command:
  ```powershell
  flutter build windows --release
  ```
- Output directory: `build\windows\x64\runner\Release\` (contains `pdf_karuvi.exe`, `flutter_windows.dll`, `pdfium.dll`, `pdfrx_pdfium_gate.dll`, `data\`)
- **Portable ZIP:** Compress `Release\` contents into `PDF-Karuvi-v1.0.0-windows-x64-portable.zip`.
- **Installer:** Compile `scripts/pdf_karuvi.iss` with Inno Setup (`iscc`) to produce `PDF-Karuvi-v1.0.0-windows-x64-setup.exe`.

### Android ARM64
- Host: Ubuntu Linux / Windows / macOS (or GitHub Actions `ubuntu-latest`)
- Prerequisites:
  - Flutter `3.50.0` / Dart `3.14.0`
  - OpenJDK 21 (or 17)
  - Android SDK (`android-36`, build-tools `35.0.0`)
  - **Android NDK** (required by `pdfium_dart` native hook to compile `libpdfrx_pdfium_gate.so`)
- Build command:
  ```bash
  flutter build apk --release --target-platform android-arm64
  ```
- Output: `build/app/outputs/flutter-apk/app-release.apk` → renamed to `PDF-Karuvi-v1.0.0-android.apk`.
- **ABI scoping:** Building `--target-platform android-arm64` keeps APK lean while matching the `arm64-v8a` requirement (native PDFium `libpdfium.so` is large per ABI).

---

## 3. Signing & Security Rules

- **Never commit** keystores (`.jks`/`.keystore`), `key.properties`, certificates, passwords, or generated binaries to Git.
- Store Android release signing credentials exclusively in GitHub Actions Secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`) or local untracked files.
- Ensure `.gitignore` excludes `build/`, `*.jks`, `*.keystore`, `key.properties`, `*.apk`, `*.exe`, `*.zip`, `SHA256SUMS.txt`.
- Generate checksums from final artifacts:
  ```bash
  sha256sum PDF-Karuvi-v1.0.0-* > SHA256SUMS.txt
  ```

---

## 4. Planned GitHub Actions Workflows

1. **`.github/workflows/ci.yml`** (on push / PR):
   - Run `flutter analyze` and `flutter test`
   - Matrix verification: build Windows x64 debug/release check (`windows-latest`) & Android ARM64 APK check (`ubuntu-latest` with NDK)
2. **`.github/workflows/release.yml`** (on tag `v*.*.*`, manual/gated):
   - Build & sign Android ARM64 APK
   - Build Windows x64 release, package portable ZIP & Inno Setup `.exe`
   - Generate `SHA256SUMS.txt`
   - Create draft GitHub Release attaching artifacts (never auto-publish without user approval)

---

## 5. Rollout Note

- **v1.0.0** ships unsigned on Windows unless a code-signing certificate is later configured (document SmartScreen prompt honestly).
- **Build-time network note:** `pdfium_dart` downloads pinned `bblanchon/pdfium-binaries` archives (`chromium/8125`) with SHA-256 verification during CI/developer builds only. End-user binaries bundle PDFium locally and require **zero network access**.

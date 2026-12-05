# Piglix Shaders — Complete Code Audit, Fixes, Findings & Command Guide

**Project:** Shader Generator for MCPE (`piglix_shader_builder`)  
**Scope:** Flutter app (`lib/`, `test/`, `assets/`), Android (`android/`), iOS (`ios/`), Web (`web/`), Privacy Policy (`privacy_policy_web/`), GitHub CI (`.github/workflows/ci.yml`)  
**Status after Round 2:**
- `dart format --output=none --set-exit-if-changed lib test` -> **0 changes across 36 files**
- `flutter analyze` -> **No issues found! (97.0s)**
- `flutter test --coverage` -> **76 / 76 tests passed (100% pass rate)**
- Total LCOV Line Coverage -> **`9,179 / 13,463` lines (`68.18%`)**

> **Labels used in this document:**
> - `VERIFIED` = Proven directly by reading source files or running commands in this repo.
> - `SUSPECTED` = Likely issue or platform behavior that requires verification on a real device or release AAB/IPA build.

---

## 1. Simple Summary: What Was Broken vs What Was Fixed

### Security & Stability Bugs Fixed (Round 1 + Round 2)
1. **Zip Bomb & Symlink Bypass (`VERIFIED` -> FIXED)**
   - **What was wrong:**
     - Round 1 added `decodeAndValidateZipBytes`, which checked size limits *after* calling `ZipDecoder().decodeBytes(bytes)` and trusted header-declared `file.size`.
     - Inspecting `archive-4.3.0` (`zip_decoder.dart`) showed two bypasses: (a) UNIX symlink entries trigger `f.readBytes()` *during* `ZipDecoder().decodeBytes()`, decompressing before size checks run; and (b) forged ZIP headers claiming `uncompressedSize = 4` bytes while deflate streams inflate to tens/hundreds of MB bypassed header sums.
     - `FilePicker` callers read entire selected files into memory (`f.readAsBytes()`) before size checking.
   - **What was fixed:**
     - Pre-scanned the ZIP Central Directory (`ZipDirectory`) in [`vv_import.dart`](piglix_shader_builder/lib/vv_import.dart) to reject path traversal, bad entry counts (`> 3000`), symlink entries, and oversized headers *before* `ZipDecoder` runs.
     - Added `_BoundedOutputStream` to enforce cumulative decompressed limits (`150 MB`) **live during decompression**, stopping forged-header zip bombs mid-stream.
     - Added `readStreamWithLimit` using `f.lengthSync()` + `f.readAsByteStream()` (`50 MB` packs / `10 MB` icons) in [`my_shaders_screen.dart`](piglix_shader_builder/lib/my_shaders_screen.dart), [`new_ui.dart`](piglix_shader_builder/lib/new_ui.dart), and [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart).

2. **Path Traversal in File Names & Temp File Cleanup (`VERIFIED` -> FIXED)**
   - Added `sanitizeMcpackFileName` in [`vv_import.dart`](piglix_shader_builder/lib/vv_import.dart) to strip `../`, `\`, `/`, and illegal filename characters before saving/sharing `.mcpack` files.
   - Switched [`io_real.dart`](piglix_shader_builder/lib/io_real.dart) (`writeNativeFile`, `writeNativeString`) to atomic write-to-temp + rename, plus cleanup of orphaned `.tmp.*` files if disk writes fail (e.g., low storage `ENOSPC`).
   - Scoped Android [`provider_paths.xml`](piglix_shader_builder/android/app/src/main/res/xml/provider_paths.xml) strictly to `cache-path` `piglix_share/` instead of sharing all cache/internal storage, and added `cleanupStaleShareTempFiles()`.

3. **JSONC & Generator Logic Bugs (`VERIFIED` -> FIXED)**
   - Fixed broken regex replacement (`r'$1'`) in `stripJsonc` (`vv_import.dart`).
   - Fixed `generateLighting` in `vv_generator.dart` clamping `orbital_offset_degrees` to `[-90, 90]` instead of `[0.0, 359.98]`.

4. **UI Freeze / ANR & Concurrency Race (`VERIFIED` -> FIXED)**
   - Moved pack compilation & ZIP compression into background isolate `compute(_compileAndValidateWorker, ...)` with duplicate-tap lock (`_isCompiling`) and `PopScope(canPop: false)` on `VVCompileProgressDialog` in [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart).
   - Fixed race condition in `UserShaderStore.init()` ([`my_shaders_screen.dart`](piglix_shader_builder/lib/my_shaders_screen.dart)) where `_initialized = true` was set before async disk/asset loading finished and `_seedDefaultShaders` called `shaders.clear()`, which could wipe concurrently imported shaders. Deduplicated in-flight init (`_inFlightInit`) and guarded seeding.
   - Cached `_validationReport`, guarded `_tabController.addListener` index checks, stopped keeping `.mcpack` bytes cached in memory on native disk gallery items, and enforced `kMaxSavedShaders = 40` eviction.

5. **Small-Screen Layout Overflows (`VERIFIED` -> FIXED)**
   - Narrow-screen tests (`420px`) caught 3 real `RenderFlex` overflows:
     - `27px` overflow on `OPEN WITH MINECRAFT` bottom button in [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart) -> wrapped text in `Flexible(child: FittedBox(...))`.
     - `0.75px` overflow on `Advisories (non-blocking)` / `Fix errors before exporting` headers in [`vv_tabs_world.dart`](piglix_shader_builder/lib/vv_tabs_world.dart) -> wrapped in `Expanded`.
     - `9.4px` overflow on gallery card size/date row in [`my_shaders_screen.dart`](piglix_shader_builder/lib/my_shaders_screen.dart) -> wrapped in `Expanded` with ellipsis.

6. **Assets, Memory, Orientation, Signing & CI (`VERIFIED` -> FIXED in Round 1)**
   - Deleted unused screenshots (~13 MB), `hero_sunset_bytes.dart`, `mojang_vanilla_biomes.json`, and dead `AppDrawer`; converted 5 `assets/guide/*.png` files (~5.16 MB) to `.webp` (~0.40 MB).
   - Added `WidgetsBindingObserver` ticker pause when backgrounded (`piglix_scenes.dart`), reduced-motion support (`vv_tab_previews.dart`), enlarged nudge button hit area (`vv_editor_widgets.dart`), and removed release debug-signing fallback in [`build.gradle.kts`](piglix_shader_builder/android/app/build.gradle.kts).
   - Disabled `android:allowBackup="false"` and removed manifest portrait lock (`AndroidManifest.xml`), keeping portrait lock only on `<600dp` phones in `main.dart`.
   - Enabled `avoid_print`, `unawaited_futures`, `use_build_context_synchronously` in `analysis_options.yaml`, gated logs behind `kDebugMode`, added `.github/dependabot.yml`, and tightened CI permissions (`contents: read`).

---

## 2. Commands Run & How to Understand Every Output

Every command below was executed inside `c:\Users\tejas\Downloads\piglix-shaders\piglix_shader_builder` (unless noted) so you can re-run or verify any check yourself.

### A. Code Formatting Check
```powershell
cd piglix_shader_builder
dart format --output=none --set-exit-if-changed lib test
```
- **What it does:** Checks whether every `.dart` file in `lib/` and `test/` follows standard Dart formatting without modifying files; fails CI if anyone commits unformatted code.
- **Actual output observed:** `Formatted 36 files (0 changed) in 1.82 seconds.` (Exit code `0` — clean).

### B. Static Analyzer & Lint Rules
```powershell
cd piglix_shader_builder
flutter analyze
```
- **What it does:** Compiles types and checks all lint rules enabled in `analysis_options.yaml` (`flutter_lints`, `avoid_print`, `unawaited_futures`, `use_build_context_synchronously`) across `lib/` and `test/`.
- **Actual output observed:** `Analyzing piglix_shader_builder... No issues found! (ran in 97.0s)` (Exit code `0` — clean).

### C. Automated Test Suite + Line Coverage
```powershell
cd piglix_shader_builder
flutter test --coverage
```
- **What it does:** Runs all unit and widget/integration-flow tests and generates `coverage/lcov.info` showing which lines of `lib/` actually ran during tests.
- **Actual output observed:** `00:53 +76: All tests passed!` (Exit code `0` — all **76** tests pass).
- **LCOV Coverage Totals (from `coverage/lcov.info`):** **`9,179 / 13,463 lines (68.18%)`**
  - **Highest coverage:** `piglix_logo_data.dart` (`100%`), `vv_vanilla_biomes_templates.dart` (`100%`), `performance_tiers.dart` (`98.6%`), `piglix_scenes.dart` (`94.7%`), `vv_config.dart` (`89.6%`), `vv_shader_editor.dart` (`87.7%`), `vv_generator.dart` (`86.5%`), `vv_import.dart` (`84.9%`).
  - **Improved by Round 2 tests:** `io_real.dart` (`27.5% -> 59.8%`), `my_shaders_screen.dart` (`49.5% -> 69.2%`), `vv_shader_editor.dart` (`72.9% -> 87.7%`).
  - **Still low coverage:** `legal_screens.dart` (`1.0%`), `analytics_service.dart` (`11.1%`), `minecraft_icons.dart` (`25.5%`), `theme_controller.dart` (`30.4%`), `main.dart` (`40.0%`).

### D. Outdated Dependency Check
```powershell
cd piglix_shader_builder
dart pub outdated
```
- **What it does:** Compares locked versions in `pubspec.lock` against the latest versions allowed by `pubspec.yaml` and latest published on `pub.dev`.
- **Actual output observed:**
  - Direct dependencies behind latest: `archive` (`*4.3.0 -> 4.7.1`), `cupertino_icons` (`*1.0.9 -> 2.0.0`), `file_picker` (`*13.1.0 -> 13.4.1`).
  - Summary: `"25 upgradable dependencies are locked (in pubspec.lock) to older versions. ... 1 dependency is constrained to a version that is older than a resolvable version."`

### E. Unused Packages, Unused Files & Secret History Checks (Manual PowerShell Scans)
Because external scanners were not installed on this machine, PowerShell `Select-String` and `git log` were used directly:

1. **Tool availability check:**
   - `gitleaks`: **NOT FOUND**
   - `osv-scanner`: **NOT FOUND**
   - `dart_code_linter`: **NOT FOUND** (`dart pub global list` empty)
   - `dependency_validator`: **NOT FOUND**
2. **Git secret history grep:**
   ```powershell
   git log --all -S "AIzaSy" --oneline
   git log --all -G "(BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|ghp_[A-Za-z0-9]{20,}|xox[baprs]-)" --oneline
   ```
   - **Output observed:**
     - `9edf7ad feat(analytics): integrate Firebase Analytics with custom event logging and google-services configuration` (`android/app/google-services.json` contains Firebase project `shader-generator-for-mcpe` client API key)
     - `595b83f feat(perf): elevate code quality & performance scores above 9.5...`
     - No private keys, GitHub PATs, or Slack tokens found.
3. **Unused package & unreferenced Dart file scan:**
   - Every dependency in `pubspec.yaml` except **`cupertino_icons`** is imported in Dart (`cupertino_icons : 0 dart imports`).
   - Every file in `lib/` except **`lib/tab_art_data.dart`** (`69,117` bytes, `0 refs`) is referenced across the project.
4. **References to deleted Round 1 files:**
   - `0` live code/asset references remain to `hero_sunset_bytes`, `mojang_vanilla_biomes.json`, `assets/guide/*.png`, `AppDrawer`, or `MinecraftColorTile` (only a stale example string inside a doc comment at `lib/shader_presets.dart:70`).

### F. Commands You Should Run in CI / Workstation Before Release
Because those 4 CLI tools and a physical Android/iOS build environment weren't present here:
```bash
# 1. Full git history secret scan
gitleaks detect --source . --log-opts="--all" --verbose

# 2. Known CVE vulnerability scan on locked Dart/Flutter packages
osv-scanner --lockfile=piglix_shader_builder/pubspec.lock

# 3. Dead code & dependency checks (optional dev tools)
dart pub global activate dependency_validator && dependency_validator

# 4. Obfuscated production Android App Bundle + symbol backup (Play Store artifact)
cd piglix_shader_builder
flutter build appbundle --release --obfuscate --split-debug-info=build/symbols

# 5. Verify 16 KB ELF page alignment inside built AAB/APK (Play Store requirement for Android 15+)
# Unzip native libs from the APK/AAB and check p_align == 0x4000 (16384):
llvm-objdump -p libapp.so | grep -E "LOAD|align"
```

---

## 3. Remaining Open Findings (Prioritized)

### Priority 1 — High (Play Store & Production Reliability)
1. **No Crash Reporting (`VERIFIED`)**
   - **Where:** [`pubspec.yaml`](piglix_shader_builder/pubspec.yaml), [`main.dart`](piglix_shader_builder/lib/main.dart#L14-L29), [`analytics_service.dart`](piglix_shader_builder/lib/analytics_service.dart)
   - **Why it matters:** Uncaught errors on user phones only hit `debugPrint` in debug builds and vanish silently in release builds; Play Store vitals won't include Dart stack traces or symbolicated errors.
   - **Fix:** Integrate `firebase_crashlytics` (since `firebase_core` is already configured) or Sentry, wired inside `FlutterError.onError` and `PlatformDispatcher.instance.onError` (only after Play Data Safety disclosure).

2. **Privacy Policy `<meta>` Tag Contradicts Firebase Analytics (`VERIFIED`)**
   - **Where:** [`privacy_policy_web/index.html`](privacy_policy_web/index.html#L7)
   - **Why it matters:** Line 7 `<meta name="description">` still says `"100% offline, zero-data collection"`, while Section 4 and [`legal_screens.dart`](piglix_shader_builder/lib/legal_screens.dart#L246) disclose Firebase Analytics. Google Play Data Safety reviewers check policy wording against active SDKs (`App interactions`, `Device or other IDs`, `App info and performance`).
   - **Minimal Diff:**
     ```diff
     -  <meta name="description" content="Official Privacy Policy and Terms for Shader Generator for MCPE by Piglix Labs. 100% offline, zero-data collection, family friendly.">
     +  <meta name="description" content="Official Privacy Policy and Terms for Shader Generator for MCPE by Piglix Labs. Local on-device shader compilation with anonymous Firebase usage analytics.">
     ```

### Priority 2 — Medium (CI, Edge Cases, Lifecycle & Legal Visibility)
3. **GitHub Actions Not SHA-Pinned & No Release/Obfuscation Build Check (`VERIFIED`)**
   - **Where:** [`.github/workflows/ci.yml`](.github/workflows/ci.yml#L18-L49)
   - **Why it matters:** Mutable version tags (`@v4`, `@v2`) are weaker against supply-chain tag hijacking than full commit SHAs; CI also only builds `apk --debug`, so R8/ProGuard (`proguard-rules.pro` + `--obfuscate --split-debug-info`) is untested in CI.
   - **Fix:** Pin action `uses:` to release commit SHAs and add an obfuscated release bundle verification step when signing secrets are available.

4. **Low Storage (`ENOSPC`) Silent Failure & Misleading Fallback Download Path (`VERIFIED`)**
   - **Where:** [`my_shaders_screen.dart`](piglix_shader_builder/lib/my_shaders_screen.dart#L231-L253) (`addShader`), [`my_shaders_screen.dart`](piglix_shader_builder/lib/my_shaders_screen.dart#L371-L378), [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart#L510-L515)
   - **Why it matters:** If writing the `.mcpack` fails (disk full), `addShader` catches the error, keeps all raw pack bytes in RAM (`bytes: localPath == null ? bytes : null`), and lets export claim success—then loses the shader when the app restarts. Also, if `FileSaver` throws on Android, fallback writes to `getNativeTempPath()` (`cache/`, hidden from Downloads) and displays `"Saved to: ..."`.
   - **Fix:** Rethrow disk write error from `addShader` (so UI warns *"Storage full — free up space"*) and surface clearer messaging if SAF save fails instead of silently storing in app cache.

5. **Process Death / Activity Kill Drops Editor State (`VERIFIED`)**
   - **Where:** [`main.dart`](piglix_shader_builder/lib/main.dart#L107), [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart)
   - **Why it matters:** On 2 GB RAM Android phones, switching out to Minecraft or opening Android's document picker (`FilePicker`) can cause Android to kill the background app process. Because `MaterialApp` has no `restorationScopeId` and the editor has no `RestorationMixin` or draft autosave, unsaved slider tweaks disappear.

6. **Mojang Disclaimer Only Inside Legal Drawer (`VERIFIED`)**
   - **Where:** [`legal_screens.dart`](piglix_shader_builder/lib/legal_screens.dart#L204)
   - **Why it matters:** `"NOT AN OFFICIAL MINECRAFT PRODUCT..."` appears inside the Trademark screen, not visibly on the Home footer or onboarding. Adding a short footer notice on the Home screen reduces Mojang/Play review risk.

7. **Intent & Package Visibility Nuances on Android (`SUSPECTED`)**
   - **Where:** [`MainActivity.kt`](piglix_shader_builder/android/app/src/main/kotlin/com/piglixlabs/shadermakerformcpe/MainActivity.kt#L29-L52), [`AndroidManifest.xml`](piglix_shader_builder/android/app/src/main/AndroidManifest.xml#L48-L58)
   - **Why it needs device check:** Direct intent targets `com.mojang.minecraftpe` with `application/mcpack`, whereas fallback chooser uses `application/octet-stream`. Behavior with Android's package visibility / Minecraft Trial / SAF file managers must be confirmed on real phones.

8. **2 GB RAM Worst-Case Export Memory (`SUSPECTED`)**
   - **Where:** [`vv_shader_editor.dart`](piglix_shader_builder/lib/vv_shader_editor.dart#L434-L440), [`vv_generator.dart`](piglix_shader_builder/lib/vv_generator.dart#L1565-L1650)
   - **Why it needs device profiling:** Exporting with `exportAllTiers: true` (generating all 4 tier subpacks + root tier) + `styleIntensityLite: true` from an imported `40–50 MB` base pack duplicates JSON/byte buffers between UI isolate and `compute` worker isolate.

### Priority 3 — Low (Code Hygiene & Bundle Trim)
9. **Dead Source File (`VERIFIED`)**: [`lib/tab_art_data.dart`](piglix_shader_builder/lib/tab_art_data.dart) (`69,117` bytes) is never imported anywhere. Deleting it reduces codebase bloat.
10. **Unused Dependency (`VERIFIED`)**: `cupertino_icons: ^1.0.8` in [`pubspec.yaml`](piglix_shader_builder/pubspec.yaml#L36) has `0` Dart imports (`legal_screens.dart:309` should also drop its license bullet if removed).

---

## 4. What the New Tests Cover ([`import_export_share_flow_test.dart`](piglix_shader_builder/test/import_export_share_flow_test.dart))

Added **7 end-to-end & security unit/widget tests** that verify real user flows with mocked `FilePickerPlatform`, `path_provider`, and `com.piglix.shader/launcher` channels:
1. Forged ZIP headers (`uncompressedSize = 4` in headers while compressed payload inflates past limit) abort mid-decompression.
2. UNIX symlink entries inside `.zip`/`.mcpack` are rejected before `ZipDecoder` decompresses payloads.
3. `readStreamWithLimit` checks `knownLength` before reading stream bytes and aborts oversized chunk streams.
4. `writeNativeFile` removes leftover `.tmp.*` files when atomic rename fails.
5. `MyShadersScreen`: Imports valid `.mcpack` -> renders card -> taps `OPEN IN MINECRAFT` -> verifies file under `piglix_share/` + platform call -> downloads -> confirms Delete -> verifies disk cleanup.
6. `MyShadersScreen`: Rejects oversized archives before streaming AND rejects `../` path-traversal ZIPs without saving.
7. `ShaderEditorScreen`: Jumps to Export tab (`vv_tab_8`) -> taps `GENERATE .MCPACK` -> verifies `VVCompileProgressDialog` (`PopScope`) -> waits for background isolate -> taps `OPEN WITH MINECRAFT`, `Share .mcpack`, and `Download .mcpack`.

---

## 5. Final Pre-Release Device Checklist (Must Run Before Play Store Upload)

- [ ] **Signed Release Build:** Run `flutter build appbundle --release --obfuscate --split-debug-info=build/symbols` using your real upload keystore and keep `build/symbols` for de-obfuscating stack traces.
- [ ] **16 KB Page-Size Check:** Verify `.so` ELF `LOAD` alignment (`16384` / `0x4000`) inside the built release AAB/APK (NDK `28.2.13676358` + AGP `9.0.1` configured) and test booting on an Android 15+ 16 KB emulator/device.
- [ ] **2 GB RAM Low-End Device Profiling:** Export a full multi-tier (`exportAllTiers: true` + Lite) shader pack on a 2 GB RAM phone while watching Android Studio Profiler / Flutter DevTools Memory & Frame raster times (`< 16 ms`).
- [ ] **Minecraft Launch & Share on Real Devices:** Test `OPEN IN MINECRAFT`, `Download .mcpack`, and `Share .mcpack` on Android 11–16 (Samsung / Xiaomi / Pixel) and iPhone/iPad (`UIActivityViewController` popover & "Copy to Minecraft").
- [ ] **Offline, Low Disk & "Don't Keep Activities" Test:** Verify behavior with airplane mode, nearly full storage, denied/canceled file picker, and Android background process kill.
- [ ] **Play Console Data Safety Alignment:** Ensure Play Console Data Safety declares Firebase Analytics (`Device or other IDs`, `App interactions`, `Diagnostics`) and deploy the updated `privacy_policy_web/index.html` to `https://mcpe-shader-privacy.vercel.app`.
- [ ] **Run External Scanners in CI/Local:** Run `gitleaks detect --source . --log-opts="--all"` and `osv-scanner --lockfile=piglix_shader_builder/pubspec.lock`.

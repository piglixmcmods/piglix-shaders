# 16 KB ELF Page-Size Alignment Verification

Google Play requires all 64-bit native `.so` shared libraries (`arm64-v8a`, `x86_64`) targeting Android 15+ to align every `PT_LOAD` ELF program header to at least **16,384 bytes (`0x4000`)**.

## Usage

### Linux / macOS / GitHub Actions CI
```bash
# Check a built App Bundle (.aab) or APK (.apk):
bash scripts/check_elf_alignment.sh piglix_shader_builder/build/app/outputs/bundle/release/app-release.aab
bash scripts/check_elf_alignment.sh piglix_shader_builder/build/app/outputs/flutter-apk/app-release.apk
```

### Windows (PowerShell)
```powershell
pwsh -File scripts/check_elf_alignment.ps1 piglix_shader_builder/build/app/outputs/bundle/release/app-release.aab
# Or with Windows PowerShell 5.1:
powershell -ExecutionPolicy Bypass -File scripts\check_elf_alignment.ps1 piglix_shader_builder\build\app\outputs\flutter-apk\app-release.apk
```

## What It Verifies
1. Inspects **every** `.so` file packaged inside the `.apk` or `.aab` (not just `libapp.so`).
2. Reads the ELF program headers (`PT_LOAD` segments) and verifies `p_align >= 16384` for all 64-bit libraries.
3. For `.apk` files with uncompressed (`STORED`) native libraries, warns if ZIP entry data offsets are not 16 KB aligned (`zipalign -P 16`).
4. Exits non-zero if any 64-bit binary fails alignment or if zero `.so` binaries are present.

#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <path-to-apk-or-aab>" >&2
  exit 2
fi

ARCHIVE_PATH="$1"
if [ ! -f "$ARCHIVE_PATH" ]; then
  echo "Error: Archive not found: $ARCHIVE_PATH" >&2
  exit 2
fi

PYTHON_BIN=""
if command -v python3 >/dev/null 2>&1; then
  PYTHON_BIN="python3"
elif command -v python >/dev/null 2>&1; then
  PYTHON_BIN="python"
else
  echo "Error: python3 or python is required to inspect ELF headers." >&2
  exit 2
fi

"$PYTHON_BIN" - "$ARCHIVE_PATH" <<'PY'
import struct
import sys
import zipfile

MIN_ALIGN = 16384
PT_LOAD = 1
THIRTY_TWO_BIT_ABIS = ("/armeabi-v7a/", "/armeabi/", "/x86/")

archive_path = sys.argv[1]
is_aab = archive_path.lower().endswith(".aab")

failures = []
checked = 0

with zipfile.ZipFile(archive_path, "r") as zf:
    so_entries = [i for i in zf.infolist() if i.filename.endswith(".so")]
    if not so_entries:
        print(f"Error: No .so native libraries found in {archive_path}", file=sys.stderr)
        sys.exit(2)

    for info in sorted(so_entries, key=lambda x: x.filename):
        data = zf.read(info.filename)
        if len(data) < 64 or data[:4] != b"\x7fELF":
            failures.append(f"{info.filename}: invalid ELF header")
            continue

        ei_class = data[4]
        ei_data = data[5]
        endian = "<" if ei_data == 1 else ">"

        load_aligns = []
        if ei_class == 2:  # ELF64
            e_phoff = struct.unpack_from(f"{endian}Q", data, 32)[0]
            e_phentsize, e_phnum = struct.unpack_from(f"{endian}HH", data, 54)
            for idx in range(e_phnum):
                off = e_phoff + idx * e_phentsize
                p_type = struct.unpack_from(f"{endian}I", data, off)[0]
                if p_type == PT_LOAD:
                    p_align = struct.unpack_from(f"{endian}Q", data, off + 48)[0]
                    load_aligns.append(p_align)
        elif ei_class == 1:  # ELF32
            e_phoff = struct.unpack_from(f"{endian}I", data, 28)[0]
            e_phentsize, e_phnum = struct.unpack_from(f"{endian}HH", data, 42)
            for idx in range(e_phnum):
                off = e_phoff + idx * e_phentsize
                p_type = struct.unpack_from(f"{endian}I", data, off)[0]
                if p_type == PT_LOAD:
                    p_align = struct.unpack_from(f"{endian}I", data, off + 28)[0]
                    load_aligns.append(p_align)
        else:
            failures.append(f"{info.filename}: unknown ELF class {ei_class}")
            continue

        checked += 1
        min_seg_align = min(load_aligns) if load_aligns else 0
        is_32bit_abi = any(abi in f"/{info.filename}" for abi in THIRTY_TWO_BIT_ABIS)

        if is_32bit_abi:
            print(f"[INFO-32BIT] {info.filename}: PT_LOAD min align={min_seg_align} bytes")
            continue

        status = "PASS" if load_aligns and min_seg_align >= MIN_ALIGN else "FAIL"
        print(f"[{status}] {info.filename}: PT_LOAD min align={min_seg_align} bytes")
        if status == "FAIL":
            failures.append(
                f"{info.filename}: PT_LOAD p_align {min_seg_align} < {MIN_ALIGN}"
            )

        # In APKs, uncompressed stored .so entries should also be 16 KB aligned in ZIP data.
        if not is_aab and info.compress_type == zipfile.ZIP_STORED:
            with zf.open(info, "r"):
                # Calculate ZIP data offset from Local File Header
                raw_header = open(archive_path, "rb")
                try:
                    raw_header.seek(info.header_offset + 26)
                    fn_len, ex_len = struct.unpack("<HH", raw_header.read(4))
                    data_offset = info.header_offset + 30 + fn_len + ex_len
                finally:
                    raw_header.close()
                if data_offset % MIN_ALIGN != 0:
                    print(
                        f"[WARN-ZIPALIGN] {info.filename}: stored APK offset {data_offset} not 16KB aligned (use zipalign -P 16)"
                    )

print(f"\nChecked {checked} native ELF binaries in {archive_path}.")
if failures:
    print("FAILED 16 KB alignment check:", file=sys.stderr)
    for err in failures:
        print(f"  - {err}", file=sys.stderr)
    sys.exit(1)

print("ALL 64-BIT NATIVE .so LIBRARIES ARE >= 16 KB (16384) ALIGNED.")
PY

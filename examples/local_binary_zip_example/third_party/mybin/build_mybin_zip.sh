#!/usr/bin/env bash

# Rebuilds MyBin.zip from the sources in framework_src. The zip holds
# MyBin.xcframework with a single static macOS (arm64 + x86_64) slice.
#
# Usage: ./build_mybin_zip.sh

set -o errexit -o nounset -o pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null && pwd)"
src_dir="${script_dir}/framework_src"
out_zip="${script_dir}/MyBin.zip"
min_macos="11.0"

work_dir="$(mktemp -d)"
cleanup() { rm -rf "${work_dir}"; }
trap cleanup EXIT

# Keep the ar archive free of timestamps so that rebuilds are reproducible.
export ZERO_AR_DATE=1

fw_dir="${work_dir}/macos/MyBin.framework"
mkdir -p "${fw_dir}/Headers" "${fw_dir}/Modules"

clang -c -Os \
  -arch arm64 -arch x86_64 \
  -mmacosx-version-min="${min_macos}" \
  -o "${work_dir}/MyBin.o" \
  "${src_dir}/MyBin.c"
libtool -static -o "${fw_dir}/MyBin" "${work_dir}/MyBin.o"

cp "${src_dir}/MyBin.h" "${fw_dir}/Headers/"
cp "${src_dir}/module.modulemap" "${fw_dir}/Modules/"
cp "${src_dir}/Info.plist" "${fw_dir}/"

xcodebuild -create-xcframework \
  -framework "${fw_dir}" \
  -output "${work_dir}/MyBin.xcframework" \
  >/dev/null

# Pin timestamps and skip extra attributes so the zip is stable across runs.
find "${work_dir}/MyBin.xcframework" -exec touch -h -t 202601010000 {} +
rm -f "${out_zip}"
(
  cd "${work_dir}"
  find MyBin.xcframework -print | LC_ALL=C sort \
    | zip -q -X -D "${out_zip}" -@
)

echo "Wrote ${out_zip}"

#!/usr/bin/env bash
# Builds the Windows application and puts its files, and nothing else, in the
# given folder. More options go to Flutter.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
target="$1"; shift
built="$root/app/build/windows/x64/runner/Release"

bash "$root/scripts/flutter.sh" build windows --release "${defines[@]}" "$@"

# The libraries of Visual C++, that a new computer may not have.
studio="$("/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe" -latest -products '*' -property installationPath | tr -d '\r')"
runtime="$(ls -d "$(cygpath -u "$studio")"/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT | tail -1)"
mkdir -p "$target"
rm -rf "$target/data"
cp -r "$built/data" "$target/"
cp "$built"/*.dll "$built/alpha.exe" "$target/"
cp "$runtime"/{msvcp140,vcruntime140,vcruntime140_1}.dll "$target/"

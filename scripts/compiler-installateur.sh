#!/usr/bin/env bash
# Makes alpha-windows-<version>.exe out of the files of the application, with
# Inno Setup 6: the one of outils/innosetup if there is one, else the one that
# is installed. An older one is written over.
#   scripts/compiler-installateur.sh application output version [trial folder]
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
compiler="$root/outils/innosetup/ISCC.exe"
[ -f "$compiler" ] || compiler="/c/Program Files (x86)/Inno Setup 6/ISCC.exe"
options=("/DSource=$(cygpath -w "$1")" "/DOutput=$(cygpath -w "$2")" "/DVersion=$3")
[ $# -lt 4 ] || options+=("/DTrial=$(cygpath -w "$4")")
MSYS2_ARG_CONV_EXCL='*' "$compiler" /Qp "${options[@]}" \
  "$(cygpath -w "$root/installateur/alpha.iss")"

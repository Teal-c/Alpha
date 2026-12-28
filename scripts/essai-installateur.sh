#!/usr/bin/env bash
# The installer with made-up files, all in one new folder: a first installation,
# then an update while Alpha is still open. Nothing goes in Windows and the
# Alpha of this PC is not touched. About twenty seconds.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
place="$(mktemp -d)"
# The last program may take a moment to let go of its folder.
trap 'cd /; sleep 2; rm -rf -- "${place:?}"' EXIT
installed="$place/programme"
data="$place/local/Alpha/donnees"

# A program of Windows plays Alpha: it stays open for a while.
mkdir -p "$place/app/data" "$data"
cp /c/Windows/System32/ping.exe "$place/app/alpha.exe"; echo neuf > "$place/app/data/app.so"
bash "$root/scripts/compiler-installateur.sh" "$place/app" "$place/sortie" 1.0.0 "$place" || exit 1
setup="$place/sortie/alpha-windows-1.0.0.exe"

failed=0
check() { [ "$2" = "$3" ] && echo "OK      $1" || { echo "ÉCHEC   $1 : « $2 » au lieu de « $3 »"; failed=1; }; }

MSYS2_ARG_CONV_EXCL='*' "$setup" /SILENT
check "installée" "$(cat "$installed/data/app.so" 2>/dev/null)" neuf

echo "à moi" > "$data/repere.txt"; echo "à remplacer" > "$installed/data/app.so"
"$installed/alpha.exe" -n 9 127.0.0.1 > /dev/null & closing=$!
MSYS2_ARG_CONV_EXCL='*' "$setup" /SILENT /MISEAJOUR & update=$!
sleep 5
check "attend que l'ancienne se ferme" "$(cat "$installed/data/app.so")" "à remplacer"
wait $closing $update
check "mise à jour en place" "$(cat "$installed/data/app.so")" neuf
check "données intactes" "$(cat "$data/repere.txt")" "à moi"
exit $failed

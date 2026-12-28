#!/usr/bin/env bash
# Makes the Flatpak of the current version, its signed sheet (outils/publication)
# and its signed repository (~/alpha/distribution). Sends nothing. On Linux, or
# from Git Bash with Ubuntu in Windows (WSL). It takes flatpak, flatpak-builder,
# Node, and Flutter for Linux in ~/alpha/flutter.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
[ -f "$root/cles/publication.pem" ] || { echo "Pas de clé : lancer d'abord scripts/creer-cles.sh" >&2; exit 1; }
[ -n "$SITE" ] || { echo "SITE est à écrire dans publication.conf : Flatpak y cherche ses mises à jour." >&2; exit 1; }
if command -v wsl.exe > /dev/null && command -v cygpath > /dev/null; then
  MSYS2_ARG_CONV_EXCL='*' WSL_UTF8=1 wsl.exe -d Ubuntu -- \
    bash "/mnt$root/scripts/construire-flatpak.sh" "$SITE" "${defines[@]}"
else
  bash "$root/scripts/construire-flatpak.sh" "$SITE" "${defines[@]}"
fi
cd "$root"
node scripts/signer.mjs linux "outils/publication/alpha-linux-$version.flatpak" "$version" "$build" docs/versions.md

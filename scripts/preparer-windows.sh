#!/usr/bin/env bash
# Makes the installer of the current version and its signed sheet, from a clean
# folder that never saw anyone's data, in outils/publication. Sends nothing.
# Another folder can be given for a trial, then options for Flutter.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
[ -f "$root/cles/publication.pem" ] || { echo "Pas de clé : lancer d'abord scripts/creer-cles.sh" >&2; exit 1; }
out="${1:-$root/outils/publication}"; shift || true
work="$(mktemp -d)"
trap 'rm -rf -- "${work:?}"' EXIT

bash "$root/scripts/construire-windows.sh" "$work/app" "$@"
names="$(cd "$work/app" && find . -type f)"
if grep -iE 'donnees|(sources|compte|chaines)\.dat|\.(json|gz)$' <<< "$names" \
  | grep -vE '^\./data/flutter_assets/'; then
  echo "Des données personnelles dans le paquet : arrêt." >&2; exit 1
fi
mkdir -p "$out"
bash "$root/scripts/compiler-installateur.sh" "$work/app" "$out" "$version"
cd "$root"
node scripts/signer.mjs windows "$(native "$out/alpha-windows-$version.exe")" "$version" "$build" docs/versions.md

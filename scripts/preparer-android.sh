#!/usr/bin/env bash
# Makes the signed package of the current version for Android and its signed
# sheet, in outils/publication. Sends nothing. Another folder can be given for a
# trial, then options for Flutter.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
for key in publication.pem android.jks android.properties; do
  [ -f "$root/cles/$key" ] || { echo "Pas de cles/$key : lancer d'abord scripts/creer-cles.sh" >&2; exit 1; }
done
[ -n "${ANDROID_HOME:-}" ] && [ -n "${JAVA_HOME:-}" ] || { echo "ANDROID_HOME et JAVA_HOME sont à donner." >&2; exit 1; }
out="${1:-$root/outils/publication}"; shift || true
package="$out/alpha-android-$version.apk"
bash "$root/scripts/construire-android.sh" "$package" "$@"

# Android refuses an update signed with another key than the installed one.
tools="$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)"
signer="$tools/apksigner"; [ -f "$signer" ] || signer="$signer.bat"
export ALPHA_MOT="$(sed -n 's/^password=//p' "$root/cles/android.properties" | tr -d '\r')"
wanted="$("$JAVA_HOME/bin/keytool" -exportcert -keystore "$(native "$root/cles/android.jks")" -alias alpha -storepass:env ALPHA_MOT 2> /dev/null |
  sha256sum | cut -d' ' -f1)"
signed="$("$signer" verify --print-certs "$(native "$package")" |
  sed -n 's/.*SHA-256 digest: *//p' | head -1 | tr -d '\r')"
[ "$wanted" = "$signed" ] || { echo "Paquet non signé, ou avec une autre clé." >&2; rm -f "$package"; exit 1; }
cd "$root"
node scripts/signer.mjs android "$(native "$package")" "$version" "$build" docs/versions.md

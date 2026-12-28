#!/usr/bin/env bash
# Makes your own keys in cles/, out of git, once and for all: the one that signs
# the updates, and the one that signs the Android packages. Back them up: without
# them, nobody can update an Alpha that you gave them. Never replaces a key.
# The one for Linux comes from cle-flatpak.sh.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
umask 077
mkdir -p "$root/cles"
cd "$root/cles"

if [ -e publication.pem ]; then echo "Déjà là : cles/publication.pem"; else
  node -e 'const { privateKey } = require("crypto").generateKeyPairSync("ed25519")
    require("fs").writeFileSync("publication.pem", privateKey.export({ type: "pkcs8", format: "pem" }), { flag: "wx", mode: 0o600 })'
  echo "Créée : cles/publication.pem"
fi

keytool="${JAVA_HOME:+$JAVA_HOME/bin/}keytool"
if [ -e android.jks ]; then echo "Déjà là : cles/android.jks"
elif ! command -v "$keytool" > /dev/null; then echo "Android : il faut un JDK (keytool) pour créer sa clé."
else
  export ALPHA_MOT="$(node -p 'require("crypto").randomBytes(24).toString("hex")')"
  "$keytool" -genkeypair -keystore android.jks -alias alpha -keyalg RSA -keysize 4096 \
    -validity 36500 -dname 'CN=Alpha' -storepass:env ALPHA_MOT 2> /dev/null
  echo "password=$ALPHA_MOT" > android.properties
  echo "Créée : cles/android.jks, avec cles/android.properties"
fi

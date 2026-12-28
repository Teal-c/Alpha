#!/usr/bin/env bash
# Builds the APK and copies it to the given file. By default for the boxes and
# phones in use (ARM, 32 and 64 bits). More options go to Flutter.
#   PLATEFORMES=android-x64 scripts/construire-android.sh essai.apk
# Without cles/android.jks, it is signed for a trial only: see creer-cles.sh.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
target="$1"; shift
bash "$root/scripts/flutter.sh" build apk --release \
  --target-platform "${PLATEFORMES:-android-arm,android-arm64}" "${defines[@]}" "$@"
mkdir -p "$(dirname "$target")"
cp "$root/app/build/app/outputs/flutter-apk/app-release.apk" "$target"

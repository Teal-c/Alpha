#!/usr/bin/env bash
# The part of scripts/preparer-linux.sh that runs on Linux. No administrator:
# the runtimes are installed for this account only.
#   construire-flatpak.sh site options-for-Flutter...
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
site="$1"; shift
tools="$HOME/alpha"
flutter="$tools/flutter/bin/flutter"
[ -x "$flutter" ] || { echo "Flutter pour Linux est à mettre dans $tools/flutter" >&2; exit 1; }
source="$tools/source"
llvm=llvm22
number="$(sed -n 's/^version: *//p' "$root/app/pubspec.yaml" | tr -d '\r')"
version="${number%+*}"

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak install --user --noninteractive --or-update flathub \
  org.freedesktop.Platform//26.08 org.freedesktop.Sdk//26.08 \
  "org.freedesktop.Sdk.Extension.$llvm//26.08"

# A clean copy: the disk of Windows is slow from here, and its build files are
# not those of Linux.
rm -rf -- "${source:?}"
mkdir -p "$source/flatpak"
tar -C "$root/app" -cf - lib linux pubspec.yaml pubspec.lock analysis_options.yaml | tar -C "$source" -xf -
cp "$root"/flatpak/*.{desktop,xml} "$source/flatpak/"
cp "$root/ressources/logo/icone.svg" "$source/flatpak/"
find "$source" -type f \( -name '*.txt' -o -name '*.cc' -o -name '*.h' -o -name '*.yaml' -o -name '*.lock' -o -name '*.desktop' -o -name '*.xml' \) -exec sed -i 's/\r$//' {} +

# The video plugin, corrected for Linux: see the head of the patch.
plugin="$(sed -n '/^  media_kit_video:/,/version:/s/ *version: "\(.*\)"/\1/p' "$source/pubspec.lock")"
export PUB_CACHE="$tools/pub-cache"
(cd "$source" && "$flutter" pub get)
cp -r "$PUB_CACHE/hosted/pub.dev/media_kit_video-$plugin" "$source/media_kit_video"
(cd "$source/media_kit_video" && tr -d '\r' < "$root/flatpak/patches/media_kit_video.patch" | patch -p1)
printf 'dependency_overrides:\n  media_kit_video:\n    path: media_kit_video\n' > "$source/pubspec_overrides.yaml"

fill() {
  sed -i 's/\r$//' "$1"
  sed -i "s#@TOOLS@#$tools#g; s#@SOURCE@#$source#g; s#@LLVM@#$llvm#g; s#@VERSION@#$version#g; s#@DEFINES@#$*#g; s#@DATE@#$(date +%F)#g" "$1"
}
fill "$source/flatpak/local.alpha.tv.metainfo.xml"
cp "$root/flatpak/local.alpha.tv.yml" "$tools/local.alpha.tv.yml"
fill "$tools/local.alpha.tv.yml"

cd "$tools"
flatpak-builder --user --force-clean --disable-rofiles-fuse --repo=depot --state-dir=etat \
  construction local.alpha.tv.yml
bash "$root/scripts/signer-depot.sh" "$version" "$site"

#!/usr/bin/env bash
# The part of scripts/preparer-linux.sh that signs, on Linux: puts the version
# just built in the repository that people install from (~/alpha/distribution),
# and makes the single file of the same version. Sends nothing.
#   signer-depot.sh version site
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
address="$2/flatpak/"
runtimes=https://dl.flathub.org/repo/flathub.flatpakrepo
app=local.alpha.tv
public="$root/cles/flatpak.gpg"
cd "$HOME/alpha"

# The key only stays in memory, for as long as it takes.
export GNUPGHOME="$(mktemp -d /dev/shm/alpha.XXXXXX)"
trap 'gpgconf --kill all; rm -rf -- "${GNUPGHOME:?}"' EXIT
gpg --batch --quiet --import "$root/cles/flatpak.asc"
key="$(gpg --batch --list-secret-keys --with-colons | sed -n 's/^fpr:*\([0-9A-F]*\):$/\1/p' | head -1)"
signed=(--gpg-sign="$key" --gpg-homedir="$GNUPGHOME")

[ -d distribution ] || ostree init --repo=distribution --mode=archive-z2
flatpak build-commit-from "${signed[@]}" --no-update-summary --src-repo=depot \
  --src-ref="app/$app/x86_64/master" distribution "app/$app/x86_64/stable"
# This version and the one before, each in one piece rather than file by file.
flatpak build-update-repo "${signed[@]}" --title=Alpha --default-branch=stable \
  --generate-static-deltas --prune --prune-depth=1 distribution

cat > "distribution/alpha.flatpakref" <<REF
[Flatpak Ref]
Title=Alpha
Name=$app
Branch=stable
Url=$address
SuggestRemoteName=alpha
Homepage=$2
RuntimeRepo=$runtimes
IsRuntime=false
GPGKey=$(base64 -w0 "$public")
REF

flatpak build-bundle --repo-url="$address" --runtime-repo="$runtimes" --gpg-keys="$public" \
  distribution "alpha-linux-$1.flatpak" "$app" stable
mkdir -p "$root/outils/publication"
cp "alpha-linux-$1.flatpak" "$root/outils/publication/"

#!/usr/bin/env bash
# Makes the key that signs the Linux repository, once and for all, in
# cles/flatpak.asc (private, to be backed up) and cles/flatpak.gpg (public,
# given to everyone). Runs on Linux, or in Ubuntu inside Windows. Never replaces a key: the installed
# Alphas only trust the first one.
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
private="$root/cles/flatpak.asc"
[ -e "$private" ] && { echo "La clé existe déjà : $private" >&2; exit 1; }
mkdir -p "$root/cles"
export GNUPGHOME="$(mktemp -d /dev/shm/alpha.XXXXXX)"
trap 'gpgconf --kill all; rm -rf -- "${GNUPGHOME:?}"' EXIT
gpg --batch --quiet --passphrase '' --quick-generate-key 'Alpha pour Linux' rsa4096 sign never
umask 077
gpg --batch --armor --export-secret-keys > "$private"
gpg --batch --export > "$root/cles/flatpak.gpg"
echo "Clé créée"

#!/usr/bin/env bash
# Puts the prepared version on your site: every installed Alpha that uses it
# will propose it. Your server and your site are in publication.conf.
#   scripts/publier.sh windows|android|linux
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
platform="${1:-}"
[ -n "$SITE" ] && [ -n "$SERVEUR" ] && [ -n "$DOSSIER" ] ||
  { echo "SITE, SERVEUR et DOSSIER sont à écrire dans publication.conf" >&2; exit 1; }
folder="$DOSSIER/versions"
repository="$DOSSIER/flatpak"

publish() {
  local sheet="$root/outils/publication/$1.json" file sum served
  read -r file sum < <(node -e '
    const { file, sha256 } = JSON.parse(JSON.parse(require("fs").readFileSync(process.argv[1])).payload)
    console.log(file, sha256)' "$(native "$sheet")")

  # The package first, whole and checked; the sheet that announces it last.
  ssh "$SERVEUR" "mkdir -p '$folder' && cd '$folder' && cat > $file.part && echo '$sum  $file.part' | sha256sum -c --quiet && mv $file.part $file" \
    < "$root/outils/publication/$file"
  ssh "$SERVEUR" "cd '$folder' && cat > $1.json.part && mv $1.json.part $1.json" < "$sheet"

  served="$(curl -sf "$SITE/versions/$file" | sha256sum | cut -d' ' -f1)"
  [ "$served" = "$sum" ] && echo "En ligne : $SITE/versions/$file" || { echo "Le fichier servi n'est pas le bon." >&2; exit 1; }
  curl -sf "$SITE/versions/$1.json" | cmp - "$sheet" && echo "Annoncée aux applications"
}

# The repository that Flatpak reads, made by preparer-linux.sh. What it holds
# first, then the lists that name it: nobody ever sees half a version.
publish_repository() {
  local lists="config summary summary.sig summary.idx summary.idx.sig alpha.flatpakref"
  local content="objects deltas delta-indexes summaries"
  pack() {
    if command -v wsl.exe > /dev/null && command -v cygpath > /dev/null; then
      MSYS2_ARG_CONV_EXCL='*' wsl.exe -d Ubuntu -- bash -c "cd ~/alpha/distribution && $1"
    else
      bash -c "cd ~/alpha/distribution && $1"
    fi
  }

  pack "tar -cf - $content" | ssh "$SERVEUR" "mkdir -p '$repository' && tar -C '$repository' -xf -"
  pack "tar -cf - $lists" | ssh "$SERVEUR" "cd '$repository' && rm -rf .new && mkdir .new && tar -C .new -xf - && cd .new && mv -f $lists .. && cd .. && rmdir .new"

  [ "$(curl -sf "$SITE/flatpak/summary" | sha256sum)" = "$(pack "cat summary" | sha256sum)" ] \
    && [ "$(curl -sf "$SITE/linux" | sha256sum)" = "$(pack "cat alpha.flatpakref" | sha256sum)" ] \
    || { echo "Le dépôt servi n'est pas le bon." >&2; exit 1; }
  # Only this version and the one before are left in what was sent.
  pack "find $content -type f | LC_ALL=C sort" | ssh "$SERVEUR" "export LC_ALL=C; cd '$repository' && cat > .kept && [ -s .kept ] && find $content -type f | sort | comm -23 - .kept | xargs -r rm -f --; rm -f .kept"
  echo "Dépôt en ligne : $SITE/linux"
}

case "$platform" in
  windows) publish windows; kind=exe ;;
  android) publish android; kind=apk ;;
  linux) publish_repository; publish linux; kind=flatpak ;;
  *) echo "windows, android ou linux" >&2; exit 2 ;;
esac
# This version and the one before: no pile of old packages.
ssh "$SERVEUR" "cd '$folder' && ls -t alpha-$platform-*.$kind | tail -n +3 | xargs -r rm -f -- && ls -la"

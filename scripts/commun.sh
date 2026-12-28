# Read by the other scripts: where things are, the version, your settings.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
number="$(sed -n 's/^version: *//p' "$root/app/pubspec.yaml" | tr -d '\r')"
version="${number%+*}"
build="${number#*+}"

# Your site and your server: see publication.conf.example. Nothing there is
# needed to build and to try.
SITE= SERVEUR= DOSSIER=
[ ! -f "$root/publication.conf" ] || . <(tr -d '\r' < "$root/publication.conf")
SITE="${SITE%/}"

# A path as the programs of this system write it.
native() { cygpath -m "$1" 2>/dev/null || echo "$1"; }

# The tools of outils/, when there are some, then those of the system.
export FLUTTER_SUPPRESS_ANALYTICS=true
flutter="$root/outils/flutter/bin/flutter"
if [ -x "$flutter" ]; then
  export PUB_CACHE="$(native "$root/outils/pub-cache")"
else
  flutter=flutter
fi
if [ -d "$root/outils/android/sdk" ]; then
  export ANDROID_HOME="$(native "$root/outils/android/sdk")" JAVA_HOME="$(native "$root/outils/android/jdk")"
  export GRADLE_USER_HOME="$(native "$root/outils/android/gradle")"
  export ANDROID_USER_HOME="$(native "$root/outils/android/reglages")"
fi

# What the application is told when it is built. Without a key, it follows no
# version; without a site, it proposes none.
defines=("--dart-define=ALPHA_VERSION=$version" "--dart-define=ALPHA_BUILD=$build" "--dart-define=ALPHA_SITE=$SITE")
if [ -f "$root/cles/publication.pem" ]; then
  defines+=("--dart-define=ALPHA_CLE=$(node "$(native "$root/scripts/cle-publique.mjs")")")
fi

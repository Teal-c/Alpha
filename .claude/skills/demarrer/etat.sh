#!/usr/bin/env bash
# Says what this computer has and what is already done here. Reads only, and
# never prints a value of a setting nor anything of a key.
set -u
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"

yes() { printf '  oui  %s\n' "$1"; }
no() { printf '  non  %s\n' "$1"; }
has() { command -v "$1" > /dev/null 2>&1; }
# tell <test result> <what is there> <what is missing>
tell() { [ "$1" = 0 ] && yes "$2" || no "$3"; }
# filled <file> <setting>: something else than the example is written there
filled() { grep -E "^$2=[^[:space:]]" "$1" 2> /dev/null | grep -qv "exemple\.org"; }

windows=1; [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]] && windows=0

echo "Outils"
has git; tell $? "Git" "Git"
node="$(node --version 2> /dev/null)"; major="${node#v}"; major="${major%%.*}"
[ "${major:-0}" -ge 24 ]; tell $? "Node $node" "Node 24 ou plus récent${node:+ (ici $node)}"
flutter="$root/outils/flutter/bin/flutter"; [ -x "$flutter" ] || flutter="$(command -v flutter 2> /dev/null)"
if [ -n "$flutter" ]; then
  found="$(sed -n 's/.*"frameworkVersion": *"\([^"]*\)".*/\1/p' "$(dirname "$flutter")/cache/flutter.version.json" 2> /dev/null)"
  if [ -z "$found" ]; then yes "Flutter (version à vérifier : 3.50.4 ou plus récent)"
  else [ "$(printf '3.50.4\n%s\n' "$found" | sort -V | head -1)" = 3.50.4 ]; tell $? "Flutter $found" "Flutter 3.50.4 ou plus récent (ici $found)"; fi
else no "Flutter 3.50.4 ou plus récent"; fi
has docker; tell $? "Docker" "Docker (seulement là où tournera le site)"
has ffmpeg; tell $? "ffmpeg" "ffmpeg (seulement pour le faux serveur d'essai)"

if [ $windows = 0 ]; then
  echo "Pour Windows"
  where="/c/Program Files (x86)/Microsoft Visual Studio/Installer/vswhere.exe"
  [ -f "$where" ] && [ -n "$("$where" -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)" ]
  tell $? "Visual Studio avec C++" "Visual Studio avec « Développement Desktop en C++ »"
  MSYS2_ARG_CONV_EXCL='*' reg query 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' /v AllowDevelopmentWithoutDevLicense 2> /dev/null | grep -q 0x1
  tell $? "Mode développeur" "Mode développeur de Windows"
  [ -f "$root/outils/innosetup/ISCC.exe" ] || [ -f "/c/Program Files (x86)/Inno Setup 6/ISCC.exe" ]
  tell $? "Inno Setup" "Inno Setup 6 (pour l'installateur)"
else
  echo "Pour Linux"
  for tool in flatpak flatpak-builder ostree gpg; do has $tool; tell $? $tool $tool; done
  [ -x "$HOME/alpha/flutter/bin/flutter" ]; tell $? "Flutter dans ~/alpha/flutter" "Flutter dans ~/alpha/flutter"
fi

echo "Pour Android"
[ -d "$root/outils/android/sdk" ] || [ -d "${ANDROID_HOME:-/none}" ]; tell $? "SDK Android" "SDK Android (ANDROID_HOME)"
[ -d "$root/outils/android/jdk" ] || [ -d "${JAVA_HOME:-/none}" ]; tell $? "JDK" "JDK (JAVA_HOME)"

echo "Déjà fait ici"
[ -d "$root/outils/site-essai" ]; tell $? "Site d'essai sur cet ordinateur" "Site d'essai sur cet ordinateur"
filled "$root/site/.env" ADMIN_EMAIL; tell $? "Réglages du site (site/.env)" "Réglages du site (site/.env), s'il n'est pas déjà sur un serveur"
filled "$root/publication.conf" SITE; tell $? "Adresse du site (publication.conf)" "Adresse du site (publication.conf)"
[ -f "$root/cles/publication.pem" ]; tell $? "Clé des mises à jour" "Clé des mises à jour"
[ -f "$root/cles/android.jks" ]; tell $? "Clé Android" "Clé Android"
[ -f "$root/cles/flatpak.asc" ]; tell $? "Clé Linux" "Clé Linux"
packages="$(cd "$root/outils/publication" 2> /dev/null && ls alpha-* 2> /dev/null | tr '\n' ' ')"
[ -n "$packages" ]; tell $? "Paquets : $packages" "Paquets à donner"

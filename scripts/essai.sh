#!/usr/bin/env bash
# Every check at once: analysis, unit tests, and the real application with the
# local test server. Screens are saved in outils/captures.
# With words of the name of a journey, runs this one alone: essai.sh profile
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
logs="$root/outils/journaux"
shots="$root/outils/captures"
mkdir -p "$logs" "$shots"
only=()
[[ -n "${1:-}" ]] && only=(--name "$1")

node "$root/scripts/faux-serveur.mjs" > "$logs/serveur.log" 2>&1 &
server=$!
accounts="$(mktemp -d)"
PORT=8096 ALPHA_DATA_PATH="$(cygpath -m "$accounts")" \
  node "$root/site/src/main.ts" > "$logs/compte.log" 2>&1 &
account=$!
trap 'kill $server $account 2>/dev/null; wait 2>/dev/null; rm -rf -- "${accounts:?}"' EXIT
sleep 1
node "$root/scripts/creer-compte.mjs" http://127.0.0.1:8096 tv@exemple.fr 'mot de passe tv' "$(cygpath -m "$accounts")" \
  '[["source","web1",{"name":"Compte","kind":"xtream","location":"http://127.0.0.1:8090","username":"demo","password":"demo","guideUrl":""}],["favourite","web1/1",true]]'
node "$root/scripts/creer-compte.mjs" http://127.0.0.1:8096 profils@exemple.fr 'mot de passe tv' "$(cygpath -m "$accounts")" \
  '[["source","a",{"name":"Maison","kind":"xtream","location":"http://127.0.0.1:8090","username":"demo","password":"demo","guideUrl":""}],["source","b",{"name":"Chalet","kind":"xtream","location":"http://127.0.0.1:8090","username":"demo","password":"demo","guideUrl":""}],["favourite","b/xtream:2",true]]'
# Alpha only opens with an account: an empty one for each other journey.
for who in parcours accueil telephone sources ferme; do
  node "$root/scripts/creer-compte.mjs" http://127.0.0.1:8096 "$who@exemple.fr" 'mot de passe tv' "$(cygpath -m "$accounts")"
done

if [[ ${#only[@]} -eq 0 ]]; then
  bash "$root/scripts/flutter.sh" analyze --no-pub > "$logs/analyze.log" 2>&1 & a=$!
  bash "$root/scripts/flutter.sh" test --no-pub test > "$logs/test.log" 2>&1 & t=$!
fi
timeout 560 bash "$root/scripts/flutter.sh" test --no-pub integration_test -d windows "${only[@]}" \
  --dart-define=CAPTURES="$(cygpath -m "$shots")" > "$logs/essai.log" 2>&1 & e=$!

failed=0
if [[ ${#only[@]} -eq 0 ]]; then
wait $a && echo "analyse : OK" || { failed=1; echo "analyse : ÉCHEC"; tail -30 "$logs/analyze.log"; }
wait $t && echo "tests : OK" || { failed=1; echo "tests : ÉCHEC"; tr '\r' '\n' < "$logs/test.log" | grep -E -A6 '\[E\]|Expected|Error' | head -40; }
fi
wait $e && echo "application : OK" || { failed=1; echo "application : ÉCHEC"; }
tr '\r' '\n' < "$logs/essai.log" | grep -E -A7 'ESSAI|Not reached|Expected|EXCEPTION|overflowed' \
  | grep -vE '^(#|--|<asyn)|VideoOutput|handle:|NativeVideo|media_kit:' | head -70
exit $failed

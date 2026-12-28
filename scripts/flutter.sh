#!/usr/bin/env bash
# Runs Flutter from app/: the one of outils/ if there is one, else yours.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/commun.sh"
cd "$root/app"
exec "$flutter" "$@"

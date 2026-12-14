#!/usr/bin/env bash
# Records the Ask box's fallback answers (see record_answers.mjs). The .env is sourced here, inside the
# script, so the key never reaches the command line or the terminal.
#   tools/live-proxy/record_answers.sh /path/to/.env [slug ...]
set -euo pipefail
env_file="${1:?usage: record_answers.sh /path/to/.env [slug ...]}"
shift
set -a
. "$env_file"
set +a
exec node "$(dirname "$0")/record_answers.mjs" "$@"

#!/usr/bin/env bash
# Keep the existing shell entry point. All paths and options are passed as data.
set -euo pipefail
exec node "$(cd "$(dirname "$0")" && pwd)/detect-clones.mjs" "$@"

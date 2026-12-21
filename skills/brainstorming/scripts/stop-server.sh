#!/usr/bin/env bash
# Stop only the preview that owns this session. No arbitrary signals or project deletion.
set -eu
umask 077
session=${1:-}
if [[ -z "$session" || -L "$session" || -L "$session/state" || ! -O "$session" || ! -O "$session/state" ]]; then
  echo '{"error":"Expected the original session directory"}' >&2
  exit 1
fi
dir=$(cd -- "$session" && pwd -P)
if [[ ! "${dir##*/}" =~ ^brainstorm-[A-Za-z0-9]{8}$ ]]; then
  echo '{"error":"Invalid preview directory"}' >&2
  exit 1
fi
state="$dir/state"
if [[ ! -f "$state/server.pid" ]]; then
  echo '{"status":"not_running"}'
  exit 0
fi
# mkdir never follows a pre-existing link.
if ! mkdir "$state/stop-request" 2>/dev/null && [[ ! -d "$state/stop-request" ]]; then exit 1; fi
for _ in {1..30}; do
  if [[ ! -e "$state/server.pid" && -f "$state/server-stopped" ]]; then
    # Only the private, randomly named session directly under /tmp is disposable.
    if [[ "${dir%/*}" == "$(cd /tmp && pwd -P)" ]]; then rm -rf -- "$dir"; fi
    echo '{"status":"stopped"}'
    exit 0
  fi
  sleep 0.1
done
echo '{"error":"No stop acknowledgement. Session retained."}' >&2
exit 1

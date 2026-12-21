#!/usr/bin/env bash
# Start the brainstorm server and output connection info
# Usage: start-server.sh [--project-dir <path>] [--host <bind-host>] [--allow-nonlocal] [--url-host <display-host>] [--foreground] [--background]
#
# Starts server on a random high port, outputs JSON with URL.
# Each session gets its own directory to avoid conflicts.
#
# Options:
#   --project-dir <path>  Store session files under <path>/.superpowers/brainstorm/
#                         instead of /tmp. Files persist after server stops.
#   --host <bind-host>    Host/interface to bind (default: 127.0.0.1).
#                         Non-loopback addresses require explicit --allow-nonlocal.
#   --url-host <host>     Hostname shown in returned URL JSON.
#   --foreground          Run server in the current terminal (no backgrounding).
#   --background          Force background mode (overrides Codex auto-foreground).

umask 077
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# Parse arguments
PROJECT_DIR=""
FOREGROUND="false"
FORCE_BACKGROUND="false"
BIND_HOST="127.0.0.1"
ALLOW_NONLOCAL=0
URL_HOST=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --allow-nonlocal)
      ALLOW_NONLOCAL=1
      shift
      ;;
    --project-dir|--host|--url-host)
      if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
        echo '{"error":"Option requires a value"}' >&2
        exit 1
      fi
      case "$1" in
        --host) BIND_HOST="$2" ;;
        --url-host) URL_HOST="$2" ;;
        --project-dir) PROJECT_DIR="$2" ;;
      esac
      shift 2
      ;;
    --foreground|--no-daemon)
      FOREGROUND="true"
      shift
      ;;
    --background|--daemon)
      FORCE_BACKGROUND="true"
      shift
      ;;
    *)
      echo "{\"error\": \"Unknown argument: $1\"}"
      exit 1
      ;;
  esac
done

case "$BIND_HOST" in
  127.0.0.1|localhost|::1) ;;
  *) if [[ "$ALLOW_NONLOCAL" != 1 ]]; then
       echo '{"error":"Non-loopback preview requires --allow-nonlocal"}' >&2
       exit 1
     fi ;;
esac
export BRAINSTORM_ALLOW_NONLOCAL="$ALLOW_NONLOCAL"

if [[ -z "$URL_HOST" ]]; then
  if [[ "$BIND_HOST" == "127.0.0.1" || "$BIND_HOST" == "localhost" ]]; then
    URL_HOST="localhost"
  else
    URL_HOST="$BIND_HOST"
    if [[ "$BIND_HOST" == "::1" ]]; then URL_HOST="[::1]"; fi
  fi
fi

# Some environments reap detached/background processes. Auto-foreground when detected.
if [[ -n "${CODEX_CI:-}" && "$FOREGROUND" != "true" && "$FORCE_BACKGROUND" != "true" ]]; then
  FOREGROUND="true"
fi

# Windows/Git Bash reaps nohup background processes. Auto-foreground when detected.
if [[ "$FOREGROUND" != "true" && "$FORCE_BACKGROUND" != "true" ]]; then
  case "${OSTYPE:-}" in
    msys*|cygwin*|mingw*) FOREGROUND="true" ;;
  esac
  if [[ -n "${MSYSTEM:-}" ]]; then
    FOREGROUND="true"
  fi
fi

# Only create a new private session. Never act on a pre-existing PID.
if [[ -n "$PROJECT_DIR" ]]; then
  PROJECT_DIR="$(cd -- "$PROJECT_DIR" && pwd -P)" || exit 1
  BASE="$PROJECT_DIR/.superpowers/brainstorm"
  if [[ -L "$PROJECT_DIR/.superpowers" || -L "$BASE" ]]; then
    echo '{"error":"Linked session parent"}' >&2
    exit 1
  fi
  mkdir -p "$BASE" || exit 1
  SESSION_DIR="$(mktemp -d "$BASE/brainstorm-XXXXXXXX")" || exit 1
else
  SESSION_DIR="$(mktemp -d /tmp/brainstorm-XXXXXXXX)" || exit 1
fi

STATE_DIR="$SESSION_DIR/state"
LOG_FILE="$STATE_DIR/server.log"
mkdir "$SESSION_DIR/content" "$STATE_DIR" || exit 1

cd "$SCRIPT_DIR" || exit 1

# Resolve the harness PID (grandparent of this script).
# $PPID is the ephemeral shell the harness spawned to run us — it dies
# when this script exits. The harness itself is $PPID's parent.
OWNER_PID="$(ps -o ppid= -p "$PPID" 2>/dev/null | tr -d ' ')"
if [[ -z "$OWNER_PID" || "$OWNER_PID" == "1" ]]; then
  OWNER_PID="$PPID"
fi

# Foreground mode for environments that reap detached/background processes.
if [[ "$FOREGROUND" == "true" ]]; then
  exec env BRAINSTORM_DIR="$SESSION_DIR" BRAINSTORM_HOST="$BIND_HOST" BRAINSTORM_URL_HOST="$URL_HOST" BRAINSTORM_OWNER_PID="$OWNER_PID" node server.cjs
fi

# Start server, capturing output to log file
# Use nohup to survive shell exit; disown to remove from job table
nohup env BRAINSTORM_DIR="$SESSION_DIR" BRAINSTORM_HOST="$BIND_HOST" BRAINSTORM_URL_HOST="$URL_HOST" BRAINSTORM_OWNER_PID="$OWNER_PID" node server.cjs > "$LOG_FILE" 2>&1 &
SERVER_PID=$!
disown "$SERVER_PID" 2>/dev/null

# Wait for server-started message (check log file)
for i in {1..50}; do
  if grep -q "server-started" "$LOG_FILE" 2>/dev/null; then
    # Verify server is still alive after a short window (catches process reapers)
    alive="true"
    for _ in {1..20}; do
      if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        alive="false"
        break
      fi
      sleep 0.1
    done
    if [[ "$alive" != "true" ]]; then
      echo "{\"error\": \"Server started but was killed. Retry in a persistent terminal with: $SCRIPT_DIR/start-server.sh${PROJECT_DIR:+ --project-dir $PROJECT_DIR} --host $BIND_HOST --url-host $URL_HOST --foreground\"}"
      exit 1
    fi
    grep "server-started" "$LOG_FILE" | head -1
    exit 0
  fi
  sleep 0.1
done

# Timeout - server didn't start
echo '{"error": "Server failed to start within 5 seconds"}'
exit 1

#!/usr/bin/env bash
# Start the Rerun live viewer that record.sh streams to (port 9876), unless one is already running.
#   viewer.sh               run in the foreground
#   viewer.sh --background  start detached (used by record.sh); log in data/rerun_viewer.log
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RERUN="$ROOT/collection/.venv/bin/rerun"
PORT=9876
if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then
  echo "Rerun viewer already running on port $PORT"
  exit 0
fi
[[ -x "$RERUN" ]] || { echo "rerun not installed: run ./setup.sh first" >&2; exit 1; }
if [[ "${1:-}" == --background ]]; then
  mkdir -p "$ROOT/data"
  nohup "$RERUN" --port "$PORT" >"$ROOT/data/rerun_viewer.log" 2>&1 &
  for _ in $(seq 20); do
    (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null && { echo "Rerun viewer started on port $PORT"; exit 0; }
    sleep 0.5
  done
  echo "warning: Rerun viewer did not come up (see data/rerun_viewer.log); recording continues without it" >&2
else
  exec "$RERUN" --port "$PORT"
fi

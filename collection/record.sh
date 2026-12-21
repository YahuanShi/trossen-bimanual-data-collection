#!/usr/bin/env bash
# Record bimanual teleop episodes (2 leaders -> 2 followers, 4 RealSense cameras) to TrossenMCAP.
#
#   record.sh -n NAME [-e EPISODES] [-d SECONDS] [-r RESET_SECONDS] [--no-viewer] [--set key=value ...]
#
#   -n NAME        dataset name; episodes go to data/NAME/ (re-running with the same name appends)
#                  default: stationary_YYYYmmdd_HHMMSS
#   -e EPISODES    episodes in this session            (default from config: 10)
#   -d SECONDS     max length of one episode           (default from config: 60)
#   -r SECONDS     reset pause between episodes, 0 = none (default from config: 15)
#   --no-viewer    do not start / stream to the Rerun live viewer
#   --set k=v      any other config override, e.g. --set hardware.arms.follower_left.ip_address=192.168.1.6
#
# Keys while recording:  ->  end the episode early     <-  discard and re-record     Ctrl+C  end the session
# Config: collection/config/stationary.json. A log is written next to the episodes (data/NAME.log).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$ROOT/collection/config/stationary.json"
BIN="$ROOT/build/examples/trossen_stationary_ai"
NAME="stationary_$(date +%Y%m%d_%H%M%S)"
VIEWER=1
ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -n) NAME="$2"; shift ;;
    -e) ARGS+=(--set "session.max_episodes=$2"); shift ;;
    -d) ARGS+=(--set "session.max_duration=$2"); shift ;;
    -r) ARGS+=(--set "session.reset_duration=$2"); shift ;;
    --no-viewer) VIEWER=0 ;;
    --set) ARGS+=(--set "$2"); shift ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 1 ;;
  esac
  shift
done
[[ -x "$BIN" ]] || { echo "recorder not built: run ./setup.sh first" >&2; exit 1; }
mkdir -p "$ROOT/data"

if [[ $VIEWER == 1 ]]; then
  "$ROOT/collection/viewer.sh" --background
else
  # the live viewer is the only observer in the config: drop it
  tmp="$(mktemp --suffix=.json)"; trap 'rm -f "$tmp"' EXIT
  python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); c["observers"]=[]; json.dump(c,open(sys.argv[2],"w"))' "$CONFIG" "$tmp"
  CONFIG="$tmp"
fi

echo "dataset: $ROOT/data/$NAME"
"$BIN" --config "$CONFIG" \
  --set "backend.root=$ROOT/data" --set "backend.dataset_id=$NAME" \
  "${ARGS[@]}" 2>&1 | tee -a "$ROOT/data/$NAME.log"

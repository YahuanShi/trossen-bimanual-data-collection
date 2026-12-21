#!/usr/bin/env bash
# Convert a recorded dataset (data/NAME/*.mcap) to LeRobot v2.1 (Parquet + AV1 MP4).
#
#   convert.sh NAME "task prompt" [--set key=value ...]
#
# Output: data/lerobot/local/NAME/. Episodes already converted are skipped, so re-run after
# recording more. Episode order = recording start time. Config: collection/config/convert.json.
# For LeRobot >= 0.4 (v3 datasets) convert afterwards with:
#   python -m lerobot.scripts.convert_dataset_v21_to_v30 --repo-id local/NAME \
#       --root data/lerobot/local/NAME --push-to-hub false
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/build/scripts/trossen_mcap_to_lerobot_v2"
[[ $# -ge 2 ]] || { sed -n '2,10p' "$0"; exit 1; }
NAME="$1"; TASK="$2"; shift 2
[[ -x "$BIN" ]] || { echo "converter not built: run ./setup.sh first" >&2; exit 1; }
[[ -d "$ROOT/data/$NAME" ]] || { echo "no recording at data/$NAME" >&2; exit 1; }
"$BIN" "$ROOT/data/$NAME" --config "$ROOT/collection/config/convert.json" \
  --set "lerobot_v2_backend.root=$ROOT/data/lerobot" \
  --set "lerobot_v2_backend.dataset_id=$NAME" \
  --set "lerobot_v2_backend.task_name=$TASK" "$@"

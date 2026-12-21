#!/usr/bin/env bash
# Read-only hardware check: are the 4 arms reachable and the 4 cameras connected?
# IPs and camera serials come from collection/config/stationary.json. Nothing is moved or changed.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG="$ROOT/collection/config/stationary.json"
ok=0

echo "Arms:"
while read -r name ip; do
  dev="$(ip -o route get "$ip" 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p')"
  if [[ -n "$dev" && -d "/sys/class/net/$dev/wireless" ]]; then
    # the arms are wired; an answer over Wi-Fi is some other device with the same address
    printf '  %-15s %-14s NOT ON A WIRED PORT (route via Wi-Fi %s: give the arm NIC a 192.168.1.x address)\n' "$name" "$ip" "$dev"; ok=1
  elif ping -c1 -W1 "$ip" >/dev/null 2>&1; then
    printf '  %-15s %-14s ok   (via %s)\n' "$name" "$ip" "$dev"
  else
    printf '  %-15s %-14s NOT REACHABLE\n' "$name" "$ip"; ok=1
  fi
done < <(python3 -c 'import json,sys; [print(k,v["ip_address"]) for k,v in json.load(open(sys.argv[1]))["hardware"]["arms"].items()]' "$CONFIG")

echo "Cameras:"
if command -v rs-enumerate-devices >/dev/null; then
  present="$(rs-enumerate-devices -s 2>/dev/null)"
  while read -r id serial; do
    if grep -q "$serial" <<<"$present"; then printf '  %-20s %s ok\n' "$id" "$serial"
    else printf '  %-20s %s NOT FOUND\n' "$id" "$serial"; ok=1; fi
  done < <(python3 -c 'import json,sys; [print(c["id"],c["serial_number"]) for c in json.load(open(sys.argv[1]))["hardware"]["cameras"]]' "$CONFIG")
else
  echo "  rs-enumerate-devices missing (apt install librealsense2-utils)"; ok=1
fi

[[ $ok == 0 ]] && echo "All hardware found." || echo "Fix the items above (README: Network) before recording."
exit $ok

# Trossen bimanual data collection

Teleoperated data collection on a Trossen **Stationary AI** setup: two WidowX AI leader arms drive
two follower arms (left→left, right→right, 1 kHz joint-space teleop), recorded together with four
RealSense D405 cameras (high, low, left wrist, right wrist) to TrossenMCAP, then converted to LeRobot.

Built on [TrossenRobotics/trossen_sdk](https://github.com/TrossenRobotics/trossen_sdk) (C++, history
kept, a few local fixes on top) with the arm driver
[trossen_arm](https://github.com/TrossenRobotics/trossen_arm) **v1.10.0** pinned as a submodule. The
driver version must match the arm controller firmware (v1.10).

## Layout

```
setup.sh                     one-step setup (apt packages, driver, recorder build, direnv)
.envrc                       direnv: activates collection/.venv inside this folder only
collection/
  config/stationary.json     arms (IPs), cameras (serials), teleop pairs, live viewer, session defaults
  config/convert.json        MCAP -> LeRobot conversion settings
  record.sh                  record episodes          (data/<name>/*.mcap)
  convert.sh                 convert to LeRobot v2.1  (data/lerobot/local/<name>/)
  viewer.sh                  Rerun live viewer (record.sh starts it)
  check_hw.sh                read-only check: arms reachable, cameras present
  pyproject.toml             tools venv: cmake, rerun-sdk 0.32.0, trossen-arm CLI 1.10.0
third_party/trossen_arm      arm driver source (submodule, v1.10.0)
docs/TROSSEN_SDK_README.md   upstream SDK documentation (config reference, keys, architecture)
```

Generated and git-ignored: `build/` (recorder), `.deps/` (installed driver), `collection/.venv/`, `data/`.

## Setup on a new machine (Ubuntu 24.04, x86_64 or aarch64)

```bash
git clone git@github.com:YahuanShi/trossen-bimanual-data-collection.git
# or: git clone https://github.com/YahuanShi/trossen-bimanual-data-collection.git
cd trossen-bimanual-data-collection
./setup.sh                  # asks for sudo once for apt; first build takes ~10-20 min
source ~/.bashrc            # or open a new terminal
cd .                        # direnv: prompt now shows (trossen-bimanual)
```

`setup.sh` installs the apt packages (build tools, OpenCV, Protobuf, Fast-DDS, ffmpeg, RealSense SDK,
Apache Arrow/Parquet, direnv), installs `uv` if missing, creates `collection/.venv`, builds the arm
driver into `.deps/` and the recorder into `build/`, hooks direnv into `~/.bashrc` and runs
`direnv allow`. Re-running it is safe. `./setup.sh --no-apt` skips the sudo part.

**Environment:** entering the folder (or any subfolder) activates the venv and puts `record.sh`,
`convert.sh`, `viewer.sh`, `check_hw.sh` and the built binaries on `PATH`; leaving the folder
deactivates it again. Nothing is activated anywhere else.

## Network

Each arm controller has a fixed IP on `192.168.1.x` (set in `collection/config/stationary.json`):

| arm | IP |
|---|---|
| leader_left | 192.168.1.3 |
| leader_right | 192.168.1.2 |
| follower_left | 192.168.1.5 |
| follower_right | 192.168.1.4 |

Connect them through a switch (or one NIC each) and give the host a manual address in the same subnet,
e.g. `192.168.1.10/24` (NetworkManager: IPv4 → Manual). The arms run no DHCP server, so a port left on
"Automatic (DHCP)" never gets an address, and `192.168.1.x` traffic then leaves via Wi-Fi (symptom:
`Failed to connect to the arm controller's TCP server ... within 20 seconds`). Fix, for the wired
connection the switch is on (`nmcli device` shows it):

```bash
nmcli connection modify "Wired connection 4" ipv4.method manual ipv4.addresses 192.168.1.22/24 ipv4.never-default yes
nmcli connection up "Wired connection 4"
``` If the arms were re-addressed, find them with
`trossen-arm discover --start 2 --end 10` and update the config. Camera serials are in the same file
(`realsense-viewer` / `rs-enumerate-devices -s` shows them).

```bash
check_hw.sh                 # all 4 arms ping, all 4 cameras present?
```

The arms may be shared: this project only reads their IPs, it never changes controller settings.

## Record

```bash
record.sh -n fold_towel -e 20 -d 60 -r 15
```

- `-n` dataset name (episodes in `data/fold_towel/`, re-running with the same name appends)
- `-e` episodes, `-d` max seconds per episode, `-r` reset pause between episodes (0 = none)
- `--no-viewer` records without the Rerun live view; `--set key=value` overrides any config entry

| while | key | action |
|---|---|---|
| recording | → | end the episode early |
| recording | ← | discard and re-record this episode |
| reset | → | start the next episode now |
| reset | ← | discard the last episode and re-record it |
| any | Ctrl+C | end the session (arms return to rest) |

Each episode ends with a sanity check of the recorded sample count (`Status: PASS`). The full log is
appended to `data/<name>.log`. Spoken announcements use `spd-say` (installed by setup).

## Convert to LeRobot

```bash
convert.sh fold_towel "Fold the towel in half."
# -> data/lerobot/local/fold_towel/  (LeRobot v2.1, AV1 video, per-episode stats)
```

Already converted episodes are skipped, so run it again after recording more. For LeRobot >= 0.4
(dataset v3.0) convert in a LeRobot environment:

```bash
python -m lerobot.scripts.convert_dataset_v21_to_v30 --repo-id local/fold_towel \
    --root data/lerobot/local/fold_towel --push-to-hub false
```

## Updating the SDK

```bash
git remote add upstream https://github.com/TrossenRobotics/trossen_sdk.git   # once
git fetch upstream && git merge upstream/main && cmake --build build -j
```

Local changes on top of upstream (see `git log upstream/main..`): protoc lookup in CMake, Arrow
`FileReaderBuilder` API, task name passed through to the LeRobot converter, teleop stopped before
the live-viewer observer on shutdown.

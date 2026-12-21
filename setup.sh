#!/usr/bin/env bash
# One-step setup for the Trossen bimanual (Stationary AI) data collection on Ubuntu 24.04 (x86_64 / aarch64).
#
#   ./setup.sh               everything: apt packages, tools venv, arm driver v1.10.0, recorder build, direnv
#   ./setup.sh --no-apt      skip the apt / sudo part (packages already installed)
#   ./setup.sh --jobs 4      parallel build jobs (default: nproc)
#
# Re-running is safe: finished steps are skipped or rebuilt incrementally.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"
APT=1
JOBS="$(nproc)"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-apt) APT=0 ;;
    --jobs) JOBS="$2"; shift ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
DEPS="$ROOT/.deps"
ARM_INSTALL="$DEPS/trossen_arm"

# --------------------------------------------------------------------------------------------
if [[ $APT == 1 ]]; then
  . /etc/os-release
  [[ "${VERSION_CODENAME:-}" == noble ]] || echo "warning: tested on Ubuntu 24.04 (noble), this is ${PRETTY_NAME:-unknown}"
  CODENAME="$VERSION_CODENAME"

  step "apt: build tools and libraries"
  sudo apt-get update
  sudo apt-get install -y build-essential pkg-config git curl wget gpg ca-certificates lsb-release \
    libopencv-dev libprotobuf-dev protobuf-compiler libfastcdr-dev libfastrtps-dev \
    libbz2-dev ffmpeg direnv speech-dispatcher iputils-ping

  if ! dpkg -s librealsense2-dev >/dev/null 2>&1; then
    step "apt: RealSense SDK (librealsense2)"
    sudo install -d -m 0755 /etc/apt/keyrings
    curl -fsSL https://librealsense.realsenseai.com/Debian/librealsenseai.asc \
      | gpg --dearmor | sudo tee /etc/apt/keyrings/librealsenseai.gpg >/dev/null
    echo "deb [signed-by=/etc/apt/keyrings/librealsenseai.gpg] https://librealsense.realsenseai.com/Debian/apt-repo $CODENAME main" \
      | sudo tee /etc/apt/sources.list.d/librealsense.list >/dev/null
    sudo apt-get update
    sudo apt-get install -y librealsense2-dev librealsense2-utils
  fi

  if ! dpkg -s libparquet-dev >/dev/null 2>&1; then
    step "apt: Apache Arrow / Parquet"
    deb="/tmp/apache-arrow-apt-source-latest-$CODENAME.deb"
    wget -q -O "$deb" "https://packages.apache.org/artifactory/arrow/$(lsb_release --id --short | tr 'A-Z' 'a-z')/apache-arrow-apt-source-latest-$CODENAME.deb"
    sudo apt-get install -y "$deb"
    rm -f "$deb"
    sudo apt-get update
    sudo apt-get install -y libarrow-dev libparquet-dev
  fi
fi

# --------------------------------------------------------------------------------------------
step "tools venv (collection/.venv): cmake, rerun viewer, trossen-arm CLI"
if ! command -v uv >/dev/null 2>&1; then
  curl -LsSf https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.local/bin:$PATH"
fi
uv sync --project collection
export PATH="$ROOT/collection/.venv/bin:$PATH"
CMAKE_COMMON=(-DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5)

# --------------------------------------------------------------------------------------------
step "arm driver: trossen_arm v1.10.0 (third_party/trossen_arm -> .deps/trossen_arm)"
git submodule update --init --depth 1 third_party/trossen_arm
cmake -S third_party/trossen_arm -B "$DEPS/trossen_arm-build" "${CMAKE_COMMON[@]}" \
  -DCMAKE_INSTALL_PREFIX="$ARM_INSTALL"
cmake --build "$DEPS/trossen_arm-build" --target install -j "$JOBS"
ARM_VERSION="$(sed -n 's/^set(PACKAGE_VERSION "\([0-9.]*\)")/\1/p' "$ARM_INSTALL/lib/cmake/libtrossen_arm/libtrossen_armConfigVersion.cmake")"
[[ "$ARM_VERSION" == 1.10.0 ]] || { echo "error: built trossen_arm $ARM_VERSION, expected 1.10.0 (firmware v1.10)" >&2; exit 1; }

# --------------------------------------------------------------------------------------------
step "recorder: trossen_stationary_ai + trossen_mcap_to_lerobot_v2 (build/)"
cmake -S . -B build "${CMAKE_COMMON[@]}" \
  -DCMAKE_PREFIX_PATH="$ARM_INSTALL" \
  -DTROSSEN_ENABLE_REALSENSE=ON \
  -DTROSSEN_ENABLE_RERUN_OBSERVER=ON
cmake --build build --target trossen_stationary_ai trossen_mcap_to_lerobot_v2 -j "$JOBS"

# --------------------------------------------------------------------------------------------
step "direnv: auto-activate inside this folder"
BASHRC="$HOME/.bashrc"
if ! grep -q 'direnv hook bash' "$BASHRC" 2>/dev/null; then
  printf '\n# direnv: per-project environments (.envrc)\neval "$(direnv hook bash)"\n' >> "$BASHRC"
  echo "added the direnv hook to $BASHRC"
fi
if ! grep -q 'VIRTUAL_ENV_PROMPT' "$BASHRC" 2>/dev/null; then
  cat >> "$BASHRC" <<'EOF'
# show the direnv-activated venv name, e.g. "(trossen-bimanual) ", in the prompt
export VIRTUAL_ENV_DISABLE_PROMPT=1
PS1='${VIRTUAL_ENV_PROMPT:+($VIRTUAL_ENV_PROMPT) }'"$PS1"
EOF
  echo "added the venv prompt label to $BASHRC"
fi
command -v direnv >/dev/null && direnv allow "$ROOT"

step "done"
cat <<EOF
Open a new terminal (or: source ~/.bashrc), then:
  cd $ROOT            # prompt shows (trossen-bimanual)
  check_hw.sh         # arms reachable? cameras present?
  record.sh -n my_task -e 20 -d 60
EOF

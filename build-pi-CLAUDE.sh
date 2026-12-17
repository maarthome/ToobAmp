#!/usr/bin/env bash
# Build ToobAmp on a Raspberry Pi with limited RAM.
#
#   ./build-pi-CLAUDE.sh             build, with a temporary swap file
#
# Then run ./deploy-CLAUDE.sh to install the result on a pi-Stomp.
#
# Environment overrides:
#   JOBS       parallel compile jobs (default 1: a few ToobAmp sources need over 1 GB each,
#              and on a 4 GB Pi more jobs make it swap to the SD card and crawl)
#   ARCH_PROFILE  A76 (Pi 5, default), A72 (Pi 4), NATIVE or DEFAULT
#   SWAP_GB    size of the temporary swap file (default 4)

set -euo pipefail

cd "$(dirname "$0")"

JOBS="${JOBS:-1}"
SWAP_GB="${SWAP_GB:-4}"
SWAPFILE=/swapfile-build

created_swap=0

cleanup() {
    if [ "$created_swap" = 1 ]; then
        echo "Removing temporary swap file"
        sudo swapoff "$SWAPFILE" || true
        sudo rm -f "$SWAPFILE"
    fi
}
trap cleanup EXIT

# --- swap -----------------------------------------------------------------
if ! swapon --show=NAME --noheadings | grep -qx "$SWAPFILE"; then
    avail_gb=$(df --output=avail -BG / | tail -1 | tr -dc '0-9')
    if [ "$avail_gb" -le "$((SWAP_GB + 2))" ]; then
        echo "Only ${avail_gb} GB free on / - not enough for a ${SWAP_GB} GB swap file." >&2
        echo "Free some space or lower SWAP_GB." >&2
        exit 1
    fi
    echo "Creating ${SWAP_GB} GB swap file"
    sudo fallocate -l "${SWAP_GB}G" "$SWAPFILE"
    sudo chmod 600 "$SWAPFILE"
    sudo mkswap "$SWAPFILE" >/dev/null
    sudo swapon "$SWAPFILE"
    created_swap=1
fi
free -h

# --- build ----------------------------------------------------------------
git submodule update --init --recursive

# A76 = Cortex-A76 (Raspberry Pi 5) code generation. The project default is A72 (Pi 4).
# Configure every time so an old build directory picks the profile up; the first run after a
# change recompiles everything.
cmake -S . -B build -D CMAKE_BUILD_TYPE=RelWithDebInfo -D TOOB_AARCH_OPTIMIZATIONS="${ARCH_PROFILE:-A76}"

echo "Building with $JOBS job(s)"
cmake --build build -j"$JOBS"

echo "Done"

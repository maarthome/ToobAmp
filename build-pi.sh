#!/usr/bin/env bash
# Build ToobAmp on a Raspberry Pi with limited RAM, and optionally deploy it to a pi-Stomp.
#
#   ./build-pi.sh             build only
#   ./build-pi.sh deploy      build, then stage an install and rsync it to the pi-Stomp
#   DRY=1 ./build-pi.sh deploy   same, but rsync only lists what it would change
#
# Environment overrides:
#   JOBS       parallel compile jobs (default 1: a few ToobAmp sources need over 1 GB each,
#              and on a 4 GB Pi more jobs make it swap to the SD card and crawl)
#   SWAP_GB    size of the temporary swap file (default 4)
#   TARGET     pi-Stomp ssh target (default pistomp@pistomp.local)

set -euo pipefail

cd "$(dirname "$0")"

JOBS="${JOBS:-1}"
SWAP_GB="${SWAP_GB:-4}"
TARGET="${TARGET:-pistomp@pistomp.local}"
SWAPFILE=/swapfile-build
STAGE=/tmp/toob-stage
BUNDLE="$STAGE/usr/lib/lv2/ToobAmp.lv2"
MODE="${1:-build}"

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

if [ ! -d build ]; then
    cmake -S . -B build -D CMAKE_BUILD_TYPE=RelWithDebInfo
fi

echo "Building with $JOBS job(s)"
cmake --build build -j"$JOBS"

# --- deploy ---------------------------------------------------------------
if [ "$MODE" = deploy ]; then
    # The complete bundle is only assembled by the install step: the preset TTLs,
    # impulse files, resources, models and MOD GUIs are copied from the source tree.
    rm -rf "$STAGE"
    DESTDIR="$STAGE" cmake --install build

    RSYNC_FLAGS=(-a --delete)
    if [ "${DRY:-0}" = 1 ]; then
        RSYNC_FLAGS+=(-n -v)
    fi

    rsync "${RSYNC_FLAGS[@]}" "$BUNDLE"/ "$TARGET":/home/pistomp/.lv2/ToobAmp.lv2/

    # The factory ToobML models live inside the bundle, where mod-ui does not look.
    rsync "${RSYNC_FLAGS[@]%--delete}" "$BUNDLE"/models/tones/ \
        "$TARGET":"/home/pistomp/data/user-files/Aida DSP Models/ToobML/"

    if [ "${DRY:-0}" != 1 ]; then
        ssh "$TARGET" 'sudo systemctl restart mod-ui'
    fi
fi

echo "Done"

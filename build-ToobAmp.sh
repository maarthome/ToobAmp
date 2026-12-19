#!/usr/bin/env bash
#
# Build ToobAmp for the Raspberry Pi devices. Build only - nothing is copied to a
# device here; deploy-ToobAmp.sh does that.
#
# The build ends with a staged install, because the complete LV2 bundle is only
# assembled by the install step: the preset TTLs, impulse files, resources, models and
# MOD GUIs are copied out of the source tree, so the build folder alone is not a
# complete bundle. The staged bundle is what deploy-ToobAmp.sh copies.
#
# Usage:
#   ./build-ToobAmp.sh               build for the Pi 5 (A76)
#   ./build-ToobAmp.sh --pi4         build for the Pi 4 (A72) - the PiPedal
#   ./build-ToobAmp.sh --pi5 --pi4   build both in one run
#   ./build-ToobAmp.sh -?            this help
#
# Options:
#   --pi5             build for the Pi 5 (A76): pi-Stomp, Zynthian, dev Pi. The default.
#   --pi4             build for the Pi 4 (A72): the PiPedal. Not built unless asked for.
#   --generic         build with the project's DEFAULT profile, no CPU tuning
#   --clean           remove this tuning's build folder first
#   --no-submodules   skip git submodule update
#   --no-swap         don't create the temporary swap file
#   -?, -h, --help    this help
#
# Environment:
#   JOBS=4            parallel compile jobs. Default 1: a few ToobAmp sources need over
#                     1 GB each, and on a 4 GB Pi more jobs make it swap to the SD card
#                     and crawl. With the swap file below, 4 is usually fine.
#   SWAP_GB=4         size of the temporary swap file (default 4)
#
# Build and staging folders, one per tuning:
#   Pi 5      build-a76      stage-a76/usr/lib/lv2/ToobAmp.lv2
#   Pi 4      build-a72      stage-a72/usr/lib/lv2/ToobAmp.lv2
#   generic   build-generic  stage-generic/usr/lib/lv2/ToobAmp.lv2
#
# Upstream's own build.sh, config.sh, build-a76.sh and the rest are left alone; this
# script does not call them.

set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
ROOT="$PWD"

JOBS="${JOBS:-1}"
SWAP_GB="${SWAP_GB:-4}"
SWAPFILE=/swapfile-build
created_swap=0
DO_CLEAN=0
DO_SUBMODULES=1
DO_SWAP=1
TUNINGS=()

usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --pi5)           TUNINGS+=(a76) ;;
        --pi4)           TUNINGS+=(a72) ;;
        --generic)       TUNINGS+=(generic) ;;
        --clean)         DO_CLEAN=1 ;;
        --no-submodules) DO_SUBMODULES=0 ;;
        --no-swap)       DO_SWAP=0 ;;
        '-?'|-h|--help)  usage; exit 0 ;;
        *) echo "Unknown option: $1 (see -?)" >&2; exit 1 ;;
    esac
    shift
done

# No tuning asked for means the Pi 5 one. The Pi 4 build is never implied: it is only
# for the PiPedal, and building both by default would double every build.
[ ${#TUNINGS[@]} -gt 0 ] || TUNINGS=(a76)

profile_of()  { case "$1" in a76) echo A76 ;; a72) echo A72 ;; *) echo DEFAULT ;; esac; }
builddir_of() { echo "$ROOT/build-$1"; }
stagedir_of() { echo "$ROOT/stage-$1"; }
device_of()   { case "$1" in a76) echo "pi-Stomp, Zynthian, dev Pi" ;; a72) echo "PiPedal" ;; *) echo "any 64-bit Pi" ;; esac; }

cleanup() {
    if [ "$created_swap" = 1 ]; then
        echo "Removing temporary swap file"
        sudo swapoff "$SWAPFILE" || true
        sudo rm -f "$SWAPFILE"
        created_swap=0
    fi
}
trap cleanup EXIT

add_swap() {
    if ! grep -qx "$SWAPFILE" < <(swapon --show=NAME --noheadings); then
        local avail_gb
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
}

drop_stale_cache() {
    # CMake records the source and binary paths in CMakeCache.txt. Moving the checkout
    # (as ~/git -> ~/git/maarthome did) makes every later configure fail until it is gone.
    local build_dir="$1" cached
    [ -f "$build_dir/CMakeCache.txt" ] || return 0
    cached="$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$build_dir/CMakeCache.txt" | head -1)"
    if [ -n "$cached" ] && [ "$cached" != "$ROOT" ]; then
        echo "==> Build folder was configured for $cached, now $ROOT - removing it"
        rm -rf "$build_dir"
    fi
}

build_one() {
    local tuning="$1" build_dir stage profile
    build_dir="$(builddir_of "$tuning")"
    stage="$(stagedir_of "$tuning")"
    profile="$(profile_of "$tuning")"

    echo
    echo "############ $tuning build  (TOOB_AARCH_OPTIMIZATIONS=$profile, $(device_of "$tuning")) ############"

    [ "$DO_CLEAN" = "0" ] || { echo "==> Removing $build_dir"; rm -rf "$build_dir"; }
    drop_stale_cache "$build_dir"

    # Configure every time so an old build directory picks the profile up; the first run
    # after a change recompiles everything.
    cmake -S "$ROOT" -B "$build_dir" -D CMAKE_BUILD_TYPE=RelWithDebInfo \
        -D TOOB_AARCH_OPTIMIZATIONS="$profile"

    echo "==> Building with $JOBS job(s)"
    cmake --build "$build_dir" -j"$JOBS"

    # The install step needs files that only the finished build produces (for instance
    # build/debian/copyright, made by the CopyrightBuild target).
    [ -f "$build_dir/debian/copyright" ] || {
        echo "The build did not finish (debian/copyright is missing in $build_dir)." >&2
        echo "Run this script again; it resumes where it stopped." >&2
        exit 1
    }

    echo "==> Staging the complete bundle in $stage"
    rm -rf "$stage"
    DESTDIR="$stage" cmake --install "$build_dir"
    [ -d "$stage/usr/lib/lv2/ToobAmp.lv2" ] || {
        echo "Install produced no $stage/usr/lib/lv2/ToobAmp.lv2" >&2
        exit 1
    }
    du -sh "$stage/usr/lib/lv2/ToobAmp.lv2"
}

[ "$DO_SUBMODULES" = "0" ] || { echo "==> Updating submodules"; git submodule update --init --recursive; }
[ "$DO_SWAP" = "0" ] || add_swap

for tuning in "${TUNINGS[@]}"; do
    build_one "$tuning"
done

cleanup

echo
echo "==> Done"
for tuning in "${TUNINGS[@]}"; do
    echo "    $tuning -> $(stagedir_of "$tuning")/usr/lib/lv2/ToobAmp.lv2   ($(device_of "$tuning"))"
done
echo "    Nothing was copied to a device. Run ./deploy-ToobAmp.sh for that."

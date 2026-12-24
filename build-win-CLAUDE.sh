#!/usr/bin/env bash
# Build ToobAmp for Windows (MOD Desktop) from an MSYS2 UCRT64 shell.
#
#   ./build-win-CLAUDE.sh            install packages (first run), build, make the bundle
#   ./build-win-CLAUDE.sh --install  also copy the bundle to MOD Desktop's plugin folder
#
# Result: build-win/ToobAmp.lv2/  (copy this folder to C:\Program Files\MOD Desktop\plugins)
#
# Environment overrides:
#   JOBS   parallel compile jobs (default: number of CPU cores)

set -euo pipefail
cd "$(dirname "$0")"

JOBS="${JOBS:-$(nproc)}"
BUILD=build-win
MOD_PLUGINS="/c/Program Files/MOD Desktop/plugins"

if [ "${MSYSTEM:-}" != "UCRT64" ]; then
    echo "Run this from the 'MSYS2 UCRT64' shell (not MSYS or MINGW64)." >&2
    exit 1
fi

step() { echo; echo "=== $* ==="; }

step "1/4  Updating MSYS2 and installing build tools and libraries (pacman)"
pacman -Syu --noconfirm
pacman -S --needed --noconfirm \
    mingw-w64-ucrt-x86_64-gcc mingw-w64-ucrt-x86_64-cmake mingw-w64-ucrt-x86_64-ninja \
    mingw-w64-ucrt-x86_64-pkgconf mingw-w64-ucrt-x86_64-boost mingw-w64-ucrt-x86_64-flac \
    mingw-w64-ucrt-x86_64-libogg mingw-w64-ucrt-x86_64-lv2 git

step "2/4  Fetching submodules"
git submodule update --init --recursive --force

step "3/4  Configuring"
cmake -S windows -B "$BUILD" -G Ninja -DCMAKE_BUILD_TYPE=Release

step "4/4  Compiling with $JOBS jobs (a long step: several minutes)"
progress() {
    local line total=0 pct bar done_n
    while IFS= read -r line; do
        if [[ "$line" =~ ^\[([0-9]+)/([0-9]+)\]\ (.*)$ ]]; then
            done_n=${BASH_REMATCH[1]}; total=${BASH_REMATCH[2]}
            pct=$(( done_n * 100 / total ))
            bar=$(printf '%*s' $(( pct / 2 )) '' | tr ' ' '#')
            printf '\r[%-50s] %3d%%  (%d/%d)  %.40s\033[K' "$bar" "$pct" "$done_n" "$total" "${BASH_REMATCH[3]##*/}"
        else
            printf '\n%s\n' "$line"
        fi
    done
    printf '\n'
}
cmake --build "$BUILD" -j "$JOBS" 2>&1 | progress
test -f "$BUILD/ToobAmp.lv2/ToobAmp.dll"

step "Checking the DLL has no extra dependencies"
extra=$(objdump -p "$BUILD/ToobAmp.lv2/ToobAmp.dll" | awk '/DLL Name/{print $3}' | grep -viE '^(kernel32|api-ms-win-.*|msvcrt|ucrtbase|user32|advapi32|shell32|ole32|ws2_32|bcrypt)\.dll$' || true)
if [ -n "$extra" ]; then
    echo "WARNING: ToobAmp.dll still needs these DLLs, MOD Desktop will fail to load it:" >&2
    echo "$extra" >&2
else
    echo "OK: only Windows system DLLs are needed."
fi

echo
echo "Done: $PWD/$BUILD/ToobAmp.lv2"

if [ "${1:-}" = "--install" ]; then
    echo "Copying the bundle to: $MOD_PLUGINS"
    mkdir -p "$MOD_PLUGINS"
    rm -rf "$MOD_PLUGINS/ToobAmp.lv2"
    cp -r "$BUILD/ToobAmp.lv2" "$MOD_PLUGINS/"
    echo "Installed. Restart MOD Desktop."
fi

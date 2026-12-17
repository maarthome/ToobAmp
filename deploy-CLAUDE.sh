#!/usr/bin/env bash
# Deploy the built ToobAmp bundle to a pi-Stomp.
#
#   ./deploy-CLAUDE.sh           stage an install and rsync it to the pi-Stomp
#   DRY=1 ./deploy-CLAUDE.sh    same, but only list what rsync would copy or delete
#
# Run ./build-pi-CLAUDE.sh first. Environment overrides:
#   TARGET     pi-Stomp ssh target (default pistomp@pistomp.local)
#   LV2_DIR    LV2 directory on the pi-Stomp (default /home/pistomp/.lv2)
#   USER_FILES user-files directory on the pi-Stomp (default /home/pistomp/data/user-files)

set -euo pipefail

cd "$(dirname "$0")"

TARGET="${TARGET:-pistomp@pistomp.local}"
LV2_DIR="${LV2_DIR:-/home/pistomp/.lv2}"
USER_FILES="${USER_FILES:-/home/pistomp/data/user-files}"
STAGE=/tmp/toob-stage
BUNDLE="$STAGE/usr/lib/lv2/ToobAmp.lv2"

if [ ! -d build ]; then
    echo "No build directory - run ./build-pi-CLAUDE.sh first." >&2
    exit 1
fi

# The install step needs files that only the finished build produces (for instance
# build/debian/copyright, made by the CopyrightBuild target). An unfinished build
# makes cmake --install fail with a confusing "cannot find" error.
if [ ! -f build/debian/copyright ]; then
    echo "The build has not finished (build/debian/copyright is missing)." >&2
    echo "Run ./build-pi-CLAUDE.sh again; it resumes where it stopped." >&2
    exit 1
fi

# The complete bundle is only assembled by the install step: the preset TTLs,
# impulse files, resources, models and MOD GUIs are copied from the source tree,
# so the build directory alone is not a complete bundle.
rm -rf "$STAGE"
DESTDIR="$STAGE" cmake --install build

FLAGS=(-a)
if [ "${DRY:-0}" = 1 ]; then
    FLAGS+=(-n -v)
fi

# --delete makes the pi-Stomp's ToobAmp.lv2 an exact mirror, removing stale files
# from older versions. It only applies inside that one folder.
rsync "${FLAGS[@]}" --delete "$BUNDLE"/ "$TARGET:$LV2_DIR/ToobAmp.lv2/"

# The factory ToobML models live inside the bundle, where mod-ui does not look.
rsync "${FLAGS[@]}" "$BUNDLE"/models/tones/ "$TARGET:$USER_FILES/Aida DSP Models/ToobML/"

if [ "${DRY:-0}" = 1 ]; then
    echo "Dry run - nothing changed on $TARGET"
else
    ssh "$TARGET" 'sudo systemctl restart mod-ui'
    echo "Deployed to $TARGET"
fi

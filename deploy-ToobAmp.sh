#!/usr/bin/env bash
#
# Install the built ToobAmp bundle on the devices. Deploy only - nothing is compiled
# here; build-ToobAmp.sh does that, and leaves a complete staged bundle behind.
#
# Usage:
#   ./deploy-ToobAmp.sh              deploy to every device below
#   ./deploy-ToobAmp.sh --pistomp    one device only (flags can be combined)
#   ./deploy-ToobAmp.sh --dry-run    show what would be copied where, change nothing
#   ./deploy-ToobAmp.sh -?           this help
#
# Devices (no flag = all of them):
#   --pistomp     pi-Stomp          pistomp@pistomp.local   needs the Pi 5 build
#   --zynthian    Zynthian          root@zynthian.local     needs the Pi 5 build
#   --pipedal     PiPedal           pipedal@pipedal.local   needs the Pi 4 build
#   --local       this dev Pi 5     no ssh                  needs the Pi 5 build
#
# Where things go:
#   pi-Stomp      plugins   /home/pistomp/.lv2/ToobAmp.lv2              (PISTOMP_LV2_DIR)
#                 models    /home/pistomp/data/user-files/Aida DSP Models/ToobML
#                           (PISTOMP_USER_FILES) - the factory ToobML models live inside
#                           the bundle, where mod-ui does not look for them
#   Zynthian      plugins   /usr/local/lib/lv2/ToobAmp.lv2              (ZYN_LV2_DIR)
#                           not /usr/lib/lv2: a bundle there shows up twice and
#                           Zynthian warns about duplicates
#   PiPedal       plugins   /usr/lib/lv2/ToobAmp.lv2                    (PIPEDAL_LV2_DIR, sudo)
#                           NOTE: PiPedal ships its own ToobAmp in that exact folder, so
#                           this replaces the packaged one with your build
#   dev Pi 5      plugins   ~/.lv2/ToobAmp.lv2                          (LOCAL_LV2_DIR)
#
# The bundle folder is mirrored with rsync --delete, so stale files from an older
# version are removed. That applies inside ToobAmp.lv2 only.
#
# Options:
#   --no-models     skip the ToobML model copy (pi-Stomp only)
#   --no-restart    don't restart the host's services after copying
#   --dry-run       list what would happen, copy nothing
#   -?, -h, --help  this help
#
# Environment:
#   PISTOMP=pistomp@pistomp.local    ssh target, this is the default
#   ZYNTHIAN=root@zynthian.local     ssh target, this is the default
#   PIPEDAL=pipedal@pipedal.local    ssh target, this is the default
#   SSH_TIMEOUT=8                    seconds to wait for a device before skipping it
#
# A device that cannot be reached, or has no build for its CPU, is skipped; the others
# still get their copy. What was skipped is listed at the end and the exit code is 1.

set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
ROOT="$PWD"

PISTOMP="${PISTOMP:-pistomp@pistomp.local}"
ZYNTHIAN="${ZYNTHIAN:-root@zynthian.local}"
PIPEDAL="${PIPEDAL:-pipedal@pipedal.local}"
SSH_TIMEOUT="${SSH_TIMEOUT:-8}"

PISTOMP_LV2_DIR="${PISTOMP_LV2_DIR:-/home/pistomp/.lv2}"
PISTOMP_USER_FILES="${PISTOMP_USER_FILES:-/home/pistomp/data/user-files}"
# Not /usr/lib/lv2: a bundle there shows up twice in Zynthian and it warns about duplicates
ZYN_LV2_DIR="${ZYN_LV2_DIR:-/usr/local/lib/lv2}"
PIPEDAL_LV2_DIR="${PIPEDAL_LV2_DIR:-/usr/lib/lv2}"
LOCAL_LV2_DIR="${LOCAL_LV2_DIR:-$HOME/.lv2}"

DO_MODELS=1
DO_RESTART=1
DRY_RUN=0
TARGETS=()
SKIPPED=()
DONE=()

usage() { sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --pistomp)      TARGETS+=(pistomp) ;;
        --zynthian)     TARGETS+=(zynthian) ;;
        --pipedal)      TARGETS+=(pipedal) ;;
        --local)        TARGETS+=(local) ;;
        --no-models)    DO_MODELS=0 ;;
        --no-restart)   DO_RESTART=0 ;;
        --dry-run)      DRY_RUN=1 ;;
        '-?'|-h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1 (see -?)" >&2; exit 1 ;;
    esac
    shift
done

[ ${#TARGETS[@]} -gt 0 ] || TARGETS=(pistomp zynthian pipedal local)

log()  { printf '\n==> %s\n' "$*"; }
run()  { if [ "$DRY_RUN" = "1" ]; then echo "    would run: $*"; else "$@"; fi; }
skip() { SKIPPED+=("$1: $2"); echo "    SKIPPED - $2"; }

# Which staged bundle a device needs: the Pi 4 cannot run A76 code, and the untuned
# build runs anywhere, so it stands in for either.
bundle_for() {
    local target="$1" t
    local -a order
    case "$target" in
        pipedal) order=(a72 generic) ;;
        *)       order=(a76 generic) ;;
    esac
    for t in "${order[@]}"; do
        if [ -d "$ROOT/stage-$t/usr/lib/lv2/ToobAmp.lv2" ]; then
            echo "$ROOT/stage-$t/usr/lib/lv2/ToobAmp.lv2"
            return 0
        fi
    done
    return 1
}

missing_build_hint() {
    case "$1" in
        pipedal) echo "no Pi 4 build staged - run ./build-ToobAmp.sh --pi4" ;;
        *)       echo "no Pi 5 build staged - run ./build-ToobAmp.sh" ;;
    esac
}

reachable() {
    [ "$DRY_RUN" = "1" ] && return 0
    ssh -o BatchMode=yes -o ConnectTimeout="$SSH_TIMEOUT" -o StrictHostKeyChecking=accept-new \
        "$1" true 2>/dev/null
}

using_line() { echo "    using $(basename "$(dirname "$(dirname "$(dirname "$(dirname "$1")")")")")"; }

deploy_pistomp() {
    local bundle="$1"
    log "pi-Stomp ($PISTOMP)"
    using_line "$bundle"
    echo "    plugins -> $PISTOMP_LV2_DIR/ToobAmp.lv2"
    run ssh "$PISTOMP" "mkdir -p '$PISTOMP_LV2_DIR'"
    run rsync -a --delete "$bundle/" "$PISTOMP:$PISTOMP_LV2_DIR/ToobAmp.lv2/"
    if [ "$DO_MODELS" = "1" ] && [ -d "$bundle/models/tones" ]; then
        echo "    ToobML models -> $PISTOMP_USER_FILES/Aida DSP Models/ToobML"
        run rsync -a "$bundle/models/tones/" "$PISTOMP:$PISTOMP_USER_FILES/Aida DSP Models/ToobML/"
    fi
    if [ "$DO_RESTART" = "1" ]; then
        echo "    restarting mod-ui"
        run ssh -t "$PISTOMP" 'sudo systemctl restart mod-ui'
    fi
}

deploy_zynthian() {
    local bundle="$1"
    log "Zynthian ($ZYNTHIAN)"
    using_line "$bundle"
    echo "    plugins -> $ZYN_LV2_DIR/ToobAmp.lv2"
    run ssh "$ZYNTHIAN" "mkdir -p '$ZYN_LV2_DIR'"
    run rsync -a --delete "$bundle/" "$ZYNTHIAN:$ZYN_LV2_DIR/ToobAmp.lv2/"
    if [ "$DO_RESTART" = "1" ]; then
        echo "    restarting Zynthian"
        run ssh "$ZYNTHIAN" 'systemctl restart zynthian'
    fi
}

deploy_pipedal() {
    local bundle="$1"
    log "PiPedal ($PIPEDAL)"
    using_line "$bundle"
    echo "    plugins -> $PIPEDAL_LV2_DIR/ToobAmp.lv2 (written as root)"
    echo "    this replaces the ToobAmp that PiPedal ships in that folder"
    run ssh "$PIPEDAL" "sudo mkdir -p '$PIPEDAL_LV2_DIR'"
    run rsync -a --delete --rsync-path="sudo rsync" "$bundle/" "$PIPEDAL:$PIPEDAL_LV2_DIR/ToobAmp.lv2/"
    if [ "$DO_RESTART" = "1" ]; then
        echo "    restarting pipedald so it rescans the plugins"
        run ssh -t "$PIPEDAL" 'sudo systemctl restart pipedald'
    fi
}

deploy_local() {
    local bundle="$1" sudo_cmd=""
    log "this dev Pi 5 (no ssh)"
    using_line "$bundle"
    if [ -d "$LOCAL_LV2_DIR" ]; then
        [ -w "$LOCAL_LV2_DIR" ] || sudo_cmd="sudo"
    else
        [ -w "$(dirname "$LOCAL_LV2_DIR")" ] || sudo_cmd="sudo"
    fi
    [ -z "$sudo_cmd" ] || echo "    (needs sudo to write to $LOCAL_LV2_DIR)"
    echo "    plugins -> $LOCAL_LV2_DIR/ToobAmp.lv2"
    # shellcheck disable=SC2086  # $sudo_cmd is empty or the single word "sudo", by design
    run $sudo_cmd mkdir -p "$LOCAL_LV2_DIR/ToobAmp.lv2"
    # shellcheck disable=SC2086
    run $sudo_cmd rsync -a --delete "$bundle/" "$LOCAL_LV2_DIR/ToobAmp.lv2/"
    echo "    note: a PiPedal or MOD host running here rescans only after its own restart"
}

for target in "${TARGETS[@]}"; do
    if ! bundle="$(bundle_for "$target")"; then
        log "$target"
        skip "$target" "$(missing_build_hint "$target")"
        continue
    fi
    case "$target" in
        pistomp)  ssh_target="$PISTOMP" ;;
        zynthian) ssh_target="$ZYNTHIAN" ;;
        pipedal)  ssh_target="$PIPEDAL" ;;
        local)    ssh_target="" ;;
    esac
    if [ -n "$ssh_target" ] && ! reachable "$ssh_target"; then
        log "$target ($ssh_target)"
        skip "$target" "cannot reach $ssh_target (powered off, or no ssh key?)"
        continue
    fi
    case "$target" in
        pistomp)  deploy_pistomp  "$bundle" ;;
        zynthian) deploy_zynthian "$bundle" ;;
        pipedal)  deploy_pipedal  "$bundle" ;;
        local)    deploy_local    "$bundle" ;;
    esac
    DONE+=("$target")
done

log "Summary"
[ ${#DONE[@]} -eq 0 ] || printf '    deployed: %s\n' "${DONE[*]}"
if [ ${#SKIPPED[@]} -gt 0 ]; then
    echo "    skipped:"
    printf '      %s\n' "${SKIPPED[@]}"
    exit 1
fi
echo "    nothing skipped"

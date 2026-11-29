#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

log "Mapping Caps Lock to Ctrl"

KXKB="$HOME/.config/kxkbrc"
backup_file "$KXKB"

opts="$(kread --file "$KXKB" --group Layout --key Options 2>/dev/null || true)"
added=0
case ",$opts," in
    *,ctrl:nocaps,*) ;;
    *) opts="${opts:+$opts,}ctrl:nocaps"; added=1 ;;
esac
# Record that this installer added the option. The uninstaller removes it even
# when the only backup was taken after a re-run and already contains it.
if [[ $added == 1 ]]; then
    mkdir -p "$STATE_DIR/manifests"
    printf 'CAPSLOCK_ADDED=true\n' > "$STATE_DIR/manifests/capslock.manifest"
fi

# ResetOldOptions is the part everyone misses: KWin ignores Options= otherwise.
kwrite --file "$KXKB" --group Layout --key Options "$opts"
kwrite --file "$KXKB" --group Layout --key ResetOldOptions true
kwrite --file "$KXKB" --group Layout --key Use true

if [[ -z "$(kread --file "$KXKB" --group Layout --key LayoutList 2>/dev/null || true)" ]]; then
    kwrite --file "$KXKB" --group Layout --key LayoutList us
    warn "No keyboard layout was configured; defaulted LayoutList to 'us'."
fi

ok "Caps Lock -> Ctrl written to $KXKB (takes effect on the next KWin start / login)"

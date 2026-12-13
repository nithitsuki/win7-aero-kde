#!/usr/bin/env bash
# Desktop helpers: power profiles and the light/dark theme switch.
set -euo pipefail
source "$ROOT/lib/common.sh"

MANIFEST="$STATE_DIR/manifests/desktop-extras.manifest"
mkdir -p "$(dirname "$MANIFEST")"
: > "$MANIFEST"

log "Adding the performance and theme desktop icons"

if [[ ${DRY_RUN:-0} == 1 ]]; then
    log "DRY-RUN: would install win7-perf, win7-theme-toggle and four desktop icons"
    exit 0
fi

install -Dm755 "$ROOT/assets/win7-perf" "$HOME/.local/bin/win7-perf"
install -Dm755 "$ROOT/assets/win7-theme-toggle" "$HOME/.local/bin/win7-theme-toggle"
{
    printf 'HELPER=%s\n' "$HOME/.local/bin/win7-perf"
    printf 'HELPER=%s\n' "$HOME/.local/bin/win7-theme-toggle"
} >> "$MANIFEST"

DESKTOP_DIR="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[[ -n "$DESKTOP_DIR" ]] || DESKTOP_DIR="$HOME/Desktop"
mkdir -p "$DESKTOP_DIR"

install_icon() {
    local name="$1" template="$2"
    local target="$DESKTOP_DIR/$name.desktop"
    if [[ -e "$target" || -L "$target" ]] \
        && ! grep -qx 'X-Win7Aero-Installer=true' "$target" 2>/dev/null; then
        backup_file "$target"
        warn "Replaced $target; the previous file is in $BACKUP_DIR"
    fi
    rm -f "$target"
    sed "s|@HOME@|$HOME|g" "$ROOT/assets/$template" > "$target"
    chmod 755 "$target"
    printf 'DESKTOP_ICON=%s\n' "$target" >> "$MANIFEST"
    log "Desktop icon: $name"
}

install_icon "Ultra Low Performance" "win7-perf-ultra.desktop.in"
install_icon "Medium Performance" "win7-perf-medium.desktop.in"
install_icon "Performance" "win7-perf-performance.desktop.in"
install_icon "Switch Theme" "win7-theme-switch.desktop.in"

ok "Performance profiles and Switch Theme are on $DESKTOP_DIR"
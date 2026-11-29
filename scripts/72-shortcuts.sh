#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

log "Configuring the Windows 7 keyboard shortcuts"

# 1. Run, Task Manager and System properties are launchers with an
#    X-KDE-Shortcuts key. KGlobalAccel reads that key when it indexes desktop
#    files, so no config write is needed and the binding survives a new login.
for entry in win7-run.desktop win7-task-manager.desktop win7-system-properties.desktop; do
    install -Dm644 "$ROOT/assets/$entry" "$HOME/.local/share/applications/$entry"
done
refresh_ksycoca

# 2. Meta -> SevenStart. This has to happen in a live session: the stock
#    launcher action owns Meta in KGlobalAccel's memory until the helper moves
#    it to Alt+F1. Without a session, leave a working config for the next login.
install -Dm755 "$ROOT/assets/win7-shortcuts" "$HOME/.local/bin/win7-shortcuts"
mkdir -p "$HOME/.config/autostart"
sed "s|@HOME@|$HOME|g" "$ROOT/assets/win7-shortcuts.desktop.in" \
    > "$HOME/.config/autostart/win7-shortcuts.desktop"
chmod 644 "$HOME/.config/autostart/win7-shortcuts.desktop"

if has_plasma_session; then
    "$HOME/.local/bin/win7-shortcuts" || warn "The shortcut helper reported a problem"
    # KGlobalAccel writes kglobalshortcutsrc shortly after a change; the first
    # field is the active shortcut. Wait for it, then confirm.
    launcher=""
    for _ in 1 2 3 4 5; do
        sleep 1
        launcher="$(kread --file kglobalshortcutsrc --group plasmashell \
            --key 'activate application launcher' 2>/dev/null || true)"
        launcher="${launcher%%,*}"
        [[ "$launcher" == Alt+F1 ]] && break
    done
    if [[ "$launcher" == Alt+F1 ]]; then
        ok "Meta -> SevenStart; the stock launcher moved to Alt+F1"
    else
        warn "The stock launcher still owns Meta (active: ${launcher:-unknown}); the next login applies Alt+F1"
    fi
else
    warn "No running Plasma session; the shortcut helper will run at the next login"
    kwrite --file kglobalshortcutsrc --group plasmashell \
        --key 'activate application launcher' \
        'Alt+F1,Alt+F1,Activate Application Launcher'
fi

# Spectacle's desktop file ships X-KDE-Shortcuts=Print and registers itself
# with KGlobalAccel. Installing it is the whole PrintScreen setup.
if ! have spectacle; then
    warn "spectacle is not installed; PrintScreen will not work."
fi

refresh_ksycoca
ok "Windows 7 shortcuts ready: Win, Win+E, Win+R, Win+I, Win+D, Win+L, Win+Pause, Ctrl+Shift+Esc, Win+Tab, Win+Up/Down/Left/Right, Print"

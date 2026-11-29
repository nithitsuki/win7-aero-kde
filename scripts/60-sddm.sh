#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

log "Configuring SDDM"

if [[ ! -f /usr/share/sddm/themes/sddm-theme-mod/Main.qml ]]; then
    warn "sddm-theme-mod is not installed; skipping SDDM configuration."
    exit 0
fi
if [[ ! -f /usr/share/wayland-sessions/aerothemeplasma.desktop ]]; then
    warn "The AeroThemePlasma session file is missing; skipping SDDM session selection."
    exit 0
fi

# The SDDM KCM writes root-only files (0600) into this directory, so the
# backup must run as root; a plain cp fails and aborts the step.
backup_root_file /etc/sddm.conf.d
mkdir -p "$STATE_DIR/manifests"
if [[ ! -e /etc/sddm.conf.d/kde_settings.conf ]]; then
    printf '%s\n' /etc/sddm.conf.d/kde_settings.conf \
        >> "$STATE_DIR/manifests/created-paths.txt"
fi
if [[ ! -e /var/lib/sddm/state.conf ]]; then
    printf '%s\n' /var/lib/sddm/state.conf \
        >> "$STATE_DIR/manifests/created-paths.txt"
fi

as_root kwriteconfig6 --file /etc/sddm.conf.d/kde_settings.conf \
    --group Theme --key Current sddm-theme-mod
as_root kwriteconfig6 --file /etc/sddm.conf.d/kde_settings.conf \
    --group Theme --key CursorTheme aero-drop
as_root kwriteconfig6 --file /etc/sddm.conf.d/kde_settings.conf \
    --group Theme --key Font "Segoe UI,9,-1,5,50,0,0,0,0,0"

if getent passwd sddm >/dev/null 2>&1; then
    if [[ -f /var/lib/sddm/state.conf ]]; then
        set_backup_dir
        as_root mkdir -p "$BACKUP_DIR/var/lib/sddm"
        as_root cp -a /var/lib/sddm/state.conf "$BACKUP_DIR/var/lib/sddm/state.conf"
    fi
    as_root kwriteconfig6 --file /var/lib/sddm/state.conf \
        --group Last --key User "$USER"
    as_root kwriteconfig6 --file /var/lib/sddm/state.conf \
        --group Last --key Session /usr/share/wayland-sessions/aerothemeplasma.desktop
else
    warn "The sddm user does not exist; not touching /var/lib/sddm/state.conf."
fi

ok "SDDM set to sddm-theme-mod; AeroThemePlasma preselected (backup: ${BACKUP_DIR:-none})"

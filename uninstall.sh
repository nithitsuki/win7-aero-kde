#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export ROOT
export STATE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/win7-aero"
export CACHE_DIR="$STATE_DIR/cache"
export BACKUP_ROOT="$STATE_DIR/backups"
export LOG_FILE="$STATE_DIR/install.log"

PURGE=0
YES=0
for arg in "$@"; do
    case "$arg" in
        --purge) PURGE=1 ;;
        --yes|-y) YES=1 ;;
        -h|--help)
            echo "Usage: ./uninstall.sh [--yes] [--purge]"
            echo "  --yes    Do not ask for confirmation"
            echo "  --purge  Also delete $STATE_DIR (source, logs, backups, extracted assets)"
            exit 0
            ;;
        *) echo "Unknown option: $arg" >&2; exit 2 ;;
    esac
done

source "$ROOT/lib/common.sh"

[[ $EUID -ne 0 ]] || die "Do not run this as root. Run it as your normal desktop user."

running_plasma_shell() {
    local pid
    pid="$(pgrep -n -x plasmashell 2>/dev/null || true)"
    [[ -n "$pid" ]] || return 0
    tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null \
        | sed -n 's/^PLASMA_DEFAULT_SHELL=//p'
}

aero_shell_running=0
if [[ "$(running_plasma_shell)" == io.gitgud.wackyideas.desktop ]]; then
    aero_shell_running=1
    warn "The running desktop uses the AeroThemePlasma shell, which this uninstaller removes."
fi

cat <<'EOF'
This will:
  - run AeroThemePlasma's uninstaller
  - remove the AeroShell desktop gadgets
  - remove the Picture Puzzle, Calendar and Currency widgets
  - remove the desktop Recycle Bin icon and its icon updater
  - remove the Windows 7 Better GTK theme and LinVer
  - reinstall the distro libplasma package
  - remove Windows 7 fonts, CMD launcher, wallpaper autostart and original sound theme
  - restore the most recent config backup
EOF

if [[ $YES != 1 ]]; then
    read -r -p "Continue? [y/N] " answer
    [[ "$answer" =~ ^[Yy]$ ]] || exit 0
fi

if [[ -f "$STATE_DIR/src/aerothemeplasma/uninstall.sh" ]]; then
    log "Running AeroThemePlasma uninstaller"
    ( cd "$STATE_DIR/src/aerothemeplasma" && bash uninstall.sh ) || warn "ATP uninstaller returned an error"
    # ATP's uninstaller writes kwriteconfig6 --file "~/.config/aerothemeplasmarc";
    # the quotes stop tilde expansion, so it creates a literal "~" directory in
    # its working directory and never clears the first-run wizard flag.
    rm -rf "$STATE_DIR/src/aerothemeplasma/~"

    # ATP's uninstaller calls "ninja uninstall" for components that have no
    # uninstall target. That target does not exist in those build trees, so
    # parts of the theme stay behind (look-and-feel, shell, Plasma style, SDDM
    # theme, Kvantum). Its install.sh saved an install manifest for every
    # component: remove those files directly. Run this before the libplasma
    # reinstall, so the distro package restores its own files afterwards.
    log "Removing files listed in the AeroThemePlasma install manifests"
    # The icon manifest alone has thousands of files. Send them to sudo in
    # batches: one sudo call per file takes many minutes.
    atp_batch=()
    for manifest_file in "$STATE_DIR/src/aerothemeplasma/manifest/"*_install_manifest.txt; do
        [[ -f "$manifest_file" ]] || continue
        while IFS= read -r installed; do
            [[ -n "$installed" ]] || continue
            case "$installed" in
                /usr/lib/libplasma*|/usr/include/Plasma*|/usr/lib/cmake/Plasma*|/usr/share/plasma/plasmoids/org.kde.*)
                    # Distro libplasma files are restored by pacman below.
                    continue
                    ;;
            esac
            if [[ -d "$installed" ]]; then
                # plasma_install_package and QML modules are installed as
                # directories, so the manifest names the directory itself.
                as_root rm -rf -- "$installed"
                continue
            fi
            atp_batch+=("$installed")
            if (( ${#atp_batch[@]} >= 200 )); then
                as_root rm -f -- "${atp_batch[@]}"
                atp_batch=()
            fi
        done < "$manifest_file"
    done
    if (( ${#atp_batch[@]} > 0 )); then
        as_root rm -f -- "${atp_batch[@]}"
    fi

    # Remove the now-empty theme directories. Skip anything a package owns.
    remove_atp_path() {
        local path="$1"
        [[ -e "$path" || -L "$path" ]] || return 0
        if pacman -Qo "$path" >/dev/null 2>&1; then
            return 0
        fi
        as_root rm -rf -- "$path"
    }
    for path in \
        /usr/share/plasma/look-and-feel/authui7 \
        /usr/share/plasma/shells/io.gitgud.wackyideas.desktop \
        /usr/share/plasma/desktoptheme/Seven-Black \
        /usr/share/plasma/layout-templates/io.gitgud.wackyideas.taskbar \
        /usr/share/sddm/themes/sddm-theme-mod \
        /usr/share/Kvantum/Windows7Aero \
        /usr/share/aeroshell \
        "/usr/share/sounds/Windows 7" \
        "/usr/share/sounds/Windows 7 Heritage" \
        "/usr/share/sounds/Windows 7 Landscape" \
        "/usr/share/sounds/Windows 7 Quirky" \
        "/usr/share/sounds/Windows 7 Raga" \
        "/usr/share/sounds/Windows 7 Savanna" \
        "/usr/share/sounds/Windows 7 Sonata" \
        "/usr/share/icons/Windows 7 Aero" \
        /usr/share/kwin/scripts/smodpeekscript \
        /usr/share/kwin/tabbox/thumbnail_aero \
        /usr/share/kwin/tabbox/flip3d \
        /usr/share/kwin/effects/aeroshell-thumbnails \
        /usr/share/kwin/effects/dimscreenaero \
        /usr/share/kwin/effects/fadingpopupsaero \
        /usr/share/kwin/effects/loginaero \
        /usr/share/kwin/effects/smodpeekeffect \
        /usr/share/kwin/effects/squashaero \
        /usr/lib/qt6/qml/aeroshell \
        /usr/lib/qt6/qml/io/gitgud; do
        remove_atp_path "$path"
    done
    for path in /usr/share/plasma/plasmoids/io.gitgud.wackyideas.*; do
        remove_atp_path "$path"
    done
else
    warn "ATP source tree not found; skipping its uninstaller."
fi
rm -f "$HOME/.config/aerothemeplasmarc"

log "Reinstalling the distro libplasma package"
as_root pacman -S --noconfirm libplasma || warn "Could not reinstall libplasma; do it manually."

log "Removing AeroShell desktop gadgets"
manifest="$STATE_DIR/manifests/aeroshell-gadgets.manifest"
if [[ -f "$manifest" ]]; then
    as_root xargs -a "$manifest" rm -f
fi
as_root rm -rf /usr/share/plasma/plasmoids/io.gitgud.catpswin56.gadgets.*
as_root ldconfig

# The official sidebar gadgets are per-user packages. The extracted art stays in
# STATE_DIR so a later install can reuse it.
log "Removing the Picture Puzzle, Calendar and Currency widgets"
rm -rf \
    "$HOME/.local/share/plasma/plasmoids/io.github.win7aero.picturepuzzle" \
    "$HOME/.local/share/plasma/plasmoids/io.github.win7aero.calendar" \
    "$HOME/.local/share/plasma/plasmoids/io.github.win7aero.currency"
rm -f "$HOME/.local/share/icons/hicolor/scalable/apps/io.github.win7aero.picturepuzzle.svg"
if have gtk-update-icon-cache; then
    gtk-update-icon-cache -f -t "$HOME/.local/share/icons/hicolor" >/dev/null 2>&1 || true
fi
refresh_ksycoca

# The Recycle Bin is a desktop icon plus a systemd user updater. The unit names
# belong to this repo, so remove them even when the manifest is missing. Use the
# fixed paths: the manifest only shows that the installer ran.
log "Removing the desktop Recycle Bin icon"
trash_manifest="$STATE_DIR/manifests/desktop-recycle-bin.manifest"
desktop_file="$HOME/Desktop/Recycle Bin.desktop"
icon_left=0

if have systemctl; then
    systemctl --user disable --now win7-recycle-bin.path 2>>"$LOG_FILE" \
        || warn "Could not stop win7-recycle-bin.path; do it by hand."
    systemctl --user disable win7-recycle-bin.service 2>>"$LOG_FILE" \
        || warn "Could not disable win7-recycle-bin.service; do it by hand."
else
    warn "systemctl not found; disable the Recycle Bin units by hand."
fi
rm -f "$HOME/.config/systemd/user/win7-recycle-bin.service" \
    "$HOME/.config/systemd/user/win7-recycle-bin.path" \
    "$HOME/.config/systemd/user/default.target.wants/win7-recycle-bin.service" \
    "$HOME/.config/systemd/user/default.target.wants/win7-recycle-bin.path"
if have systemctl; then
    systemctl --user daemon-reload 2>>"$LOG_FILE" \
        || warn "Could not reload the user systemd manager."
fi
rm -f "$HOME/.local/bin/win7-recycle-bin"
ok "Removed the Recycle Bin icon updater"

# Remove the desktop file only when this installer wrote it: the name and the
# marker must both match.
if [[ -e "$desktop_file" || -L "$desktop_file" ]]; then
    if grep -qx 'Name=Recycle Bin' "$desktop_file" 2>/dev/null \
        && grep -qx 'X-Win7Aero-Installer=true' "$desktop_file" 2>/dev/null; then
        rm -f "$desktop_file"
        ok "Removed the Recycle Bin desktop icon"
    else
        warn "$desktop_file is not the icon this installer created; leaving it alone."
        icon_left=1
    fi
fi

if [[ $icon_left == 0 ]]; then
    rm -f "$trash_manifest"
elif [[ -f "$trash_manifest" ]]; then
    warn "Keeping $trash_manifest; the desktop file is still in place."
fi

log "Removing the performance and theme desktop icons"
extras_manifest="$STATE_DIR/manifests/desktop-extras.manifest"
if [[ -f "$extras_manifest" ]]; then
    while IFS= read -r line; do
        case "$line" in
            DESKTOP_ICON=*)
                icon_file="${line#DESKTOP_ICON=}"
                if [[ -e "$icon_file" || -L "$icon_file" ]]; then
                    if grep -qx 'X-Win7Aero-Installer=true' "$icon_file" 2>/dev/null; then
                        rm -f "$icon_file"
                    else
                        warn "Leaving $icon_file in place; it is not the icon this installer created."
                    fi
                fi
                ;;
        esac
    done < "$extras_manifest"
    rm -f "$extras_manifest"
fi
rm -f "$HOME/.local/bin/win7-perf" "$HOME/.local/bin/win7-theme-toggle"
rm -f "$HOME/.config/environment.d/51-win7-theme.conf" \
    "$HOME/.config/plasma-workspace/env/51-win7-theme.sh"

log "Removing Windows 7 Better GTK theme"
rm -rf "$HOME/.themes/Windows-7-Better"

log "Removing LinVer"
for pkg in linver-debug linver linver-bin linver-git; do
    if pacman -Q "$pkg" >/dev/null 2>&1; then
        as_root pacman -R --noconfirm "$pkg" || warn "Could not remove $pkg; do it manually."
    fi
done

log "Removing Windows 7 fonts"
as_root rm -rf /usr/share/fonts/win7
as_root fc-cache -f >/dev/null 2>&1 || true

log "Removing Command Prompt and wallpaper autostart"
rm -f \
    "$HOME/.local/bin/cmd" \
    "$HOME/.local/bin/win7-cmd-shell" \
    "$HOME/.local/bin/win7-shortcuts" \
    "$HOME/.local/share/konsole/Win7CMD.colorscheme" \
    "$HOME/.local/share/applications/cmd.desktop" \
    "$HOME/.local/share/icons/hicolor/scalable/apps/win7-cmd.svg" \
    "$HOME/.local/share/applications/win7-run.desktop" \
    "$HOME/.local/share/applications/win7-task-manager.desktop" \
    "$HOME/.local/share/applications/win7-system-properties.desktop" \
    "$HOME/.config/autostart/atp-wallpaper.desktop" \
    "$HOME/.config/autostart/win7-shortcuts.desktop" \
    "$HOME/.config/plasma-workspace/env/50-win7-aero.sh"
rm -rf "$HOME/.config/win7-cmd"
rm -rf "$HOME/.local/share/sounds/Windows 7 Original"

log "Restoring the configuration files this installer changed"

# Find the oldest backup directory that contains a given path. backup_file
# keeps the first copy of each path, so the oldest directory holds the
# pre-install state. A later run (or a single step run by hand) only adds
# files that did not exist before, and restoring those is wrong.
original_backup_with() {
    local rel="$1" candidate
    while IFS= read -r candidate; do
        if [[ -e "$candidate$rel" || -L "$candidate$rel" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' 2>/dev/null | sort)
    return 1
}

restore_path() {
    local src="$1" f="$2"
    if [[ -d "$src$f" ]]; then
        rm -rf "$f"
        mkdir -p "$(dirname "$f")"
        cp -a "$src$f" "$f"
    else
        mkdir -p "$(dirname "$f")"
        cp -a "$src$f" "$f"
    fi
}

restore_one() {
    local f="$1" src
    if src="$(original_backup_with "$f")"; then
        restore_path "$src" "$f"
        ok "Restored $f"
        return 0
    fi
    return 1
}

kdedefaults_restored=0
for f in \
    "$HOME/.config/kxkbrc" \
    "$HOME/.config/kdeglobals" \
    "$HOME/.config/kwinrc" \
    "$HOME/.config/plasmarc" \
    "$HOME/.config/kcminputrc" \
    "$HOME/.config/ksplashrc" \
    "$HOME/.config/kglobalshortcutsrc" \
    "$HOME/.config/plasmashellrc" \
    "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
    "$HOME/.config/mimeapps.list" \
    "$HOME/.config/user-dirs.dirs" \
    "$HOME/Desktop/Recycle Bin.desktop" \
    "$HOME/.config/Kvantum/kvantum.kvconfig" \
    "$HOME/.config/gtk-3.0/settings.ini" \
    "$HOME/.config/gtk-3.0/gtk.css" \
    "$HOME/.config/gtk-4.0" \
    "$HOME/.gtkrc-2.0"; do
    restore_one "$f" || true
done

# Plasma's look-and-feel engine keeps the icon theme, Plasma style, widget
# style and decoration in ~/.config/kdedefaults, a separate layer that wins over
# the user's kdeglobals. Without putting that back, the desktop keeps Windows 7
# icons and Seven-Black after uninstall and points at a deleted theme.
if restore_one "$HOME/.config/kdedefaults"; then
    # An older install (or a run before this backup existed) can only have a
    # copy of the already-converted layer. Do not restore that.
    if [[ "$(cat "$HOME/.config/kdedefaults/package" 2>/dev/null)" == authui7 ]]; then
        warn "The kdedefaults backup is already the Windows 7 layer; applying a clean theme instead."
        rm -rf "$HOME/.config/kdedefaults"
    else
        kdedefaults_restored=1
    fi
fi

# SDDM files are root-owned.
if src="$(original_backup_with /etc/sddm.conf.d)"; then
    # The installer creates kde_settings.conf. If the backup does not contain
    # it, SDDM did not have that file before the install: remove it, or the
    # greeter keeps selecting the theme that ATP just deleted.
    if [[ ! -e "$src/etc/sddm.conf.d/kde_settings.conf" ]]; then
        as_root rm -f /etc/sddm.conf.d/kde_settings.conf
    fi
    as_root mkdir -p /etc/sddm.conf.d
    as_root cp -a "$src/etc/sddm.conf.d/." /etc/sddm.conf.d/
    ok "Restored /etc/sddm.conf.d"
fi
if src="$(original_backup_with /var/lib/sddm/state.conf)"; then
    as_root cp -a "$src/var/lib/sddm/state.conf" /var/lib/sddm/state.conf
    # A backup taken after an older install can still point at the session
    # that this run removes. Drop it so SDDM falls back to its default.
    if as_root grep -q 'aerothemeplasma.desktop' /var/lib/sddm/state.conf 2>/dev/null; then
        as_root rm -f /var/lib/sddm/state.conf
        warn "Removed the SDDM last-session record (it selected the removed session)."
    else
        ok "Restored /var/lib/sddm/state.conf"
    fi
elif [[ -e /var/lib/sddm/state.conf ]]; then
    # No backup: the file did not exist before the install.
    as_root rm -f /var/lib/sddm/state.conf
fi

# Files that did not exist before the install were recorded by backup_file.
# Remove exactly those, so a config the user already had is never touched.
if [[ -f "$STATE_DIR/manifests/created-paths.txt" ]]; then
    while IFS= read -r created; do
        [[ -n "$created" ]] || continue
        case "$created" in
            "$HOME"/*|/etc/sddm.conf.d/*|/var/lib/sddm/state.conf)
                if [[ -e "$created" || -L "$created" ]]; then
                    rm -f -- "$created" 2>/dev/null || true
                fi
                ;;
        esac
    done < <(sort -u "$STATE_DIR/manifests/created-paths.txt")
    ok "Removed configuration files that did not exist before the install"
fi

# GTK: when no backup exists the installer created the file. Remove it only if
# it still selects this theme; the marker proves the step ran.
if [[ -f "$STATE_DIR/manifests/gtk-config.recorded" ]]; then
    if ! original_backup_with "$HOME/.config/gtk-4.0" >/dev/null; then
        gtk4_src="$STATE_DIR/src/Windows-7-Better/gtk-4.0"
        if [[ -d "$gtk4_src" ]]; then
            log "Removing the GTK4 override files added by the installer"
            while IFS= read -r -d '' entry; do
                rm -rf -- "${HOME:?}/.config/gtk-4.0/${entry#"$gtk4_src"/}"
            done < <(find "$gtk4_src" -mindepth 1 -maxdepth 1 -print0)
            rm -f "$HOME/.config/gtk-4.0/settings.ini"
            rmdir "$HOME/.config/gtk-4.0" 2>/dev/null || true
        elif [[ -d "$HOME/.config/gtk-4.0" ]]; then
            warn "GTK theme source not found; remove the Windows 7 Better files from ~/.config/gtk-4.0 by hand."
        fi
    fi
    if ! original_backup_with "$HOME/.config/gtk-3.0/settings.ini" >/dev/null \
        && grep -qx 'gtk-theme-name=Windows-7-Better' "$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null; then
        rm -f "$HOME/.config/gtk-3.0/settings.ini"
    fi
    if ! original_backup_with "$HOME/.gtkrc-2.0" >/dev/null \
        && grep -qx 'gtk-theme-name="Windows-7-Better"' "$HOME/.gtkrc-2.0" 2>/dev/null \
        && [[ -z "$(grep -v -e '^gtk-theme-name="Windows-7-Better"$' -e '^$' -e '^gtk-font-name=' "$HOME/.gtkrc-2.0")" ]]; then
        rm -f "$HOME/.gtkrc-2.0"
    fi
fi

# Put the previous GTK theme back in GSettings when it was recorded.
if have gsettings && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.desktop.interface; then
    previous_gtk="$(cat "$STATE_DIR/manifests/gtk-previous-theme.txt" 2>/dev/null || true)"
    if [[ -n "$previous_gtk" ]]; then
        gsettings set org.gnome.desktop.interface gtk-theme "$previous_gtk" 2>/dev/null \
            && ok "Restored the GSettings GTK theme ($previous_gtk)" || true
    fi
fi

# Caps Lock: with a backup, restore_one() already put the old kxkbrc back.
# The marker records that this installer added ctrl:nocaps, which also covers a
# re-run whose only backup already contains the option. Without a backup, the
# installer created the file.
capslock_file="$HOME/.config/kxkbrc"
if [[ -f "$capslock_file" ]] \
    && { [[ -f "$STATE_DIR/manifests/capslock.manifest" ]] \
        || ! original_backup_with "$capslock_file" >/dev/null; }; then
    options="$(kread --file kxkbrc --group Layout --key Options 2>/dev/null || true)"
    case ",$options," in
        *,ctrl:nocaps,*)
            rest="$(printf '%s' "$options" | tr ',' '\n' | grep -vx 'ctrl:nocaps' | paste -sd, - || true)"
            if [[ -z "$rest" ]]; then
                rm -f "$capslock_file"
                ok "Removed the installer-created keyboard config (Caps Lock is Caps Lock again)"
            else
                kwrite --file kxkbrc --group Layout --key Options "$rest"
                ok "Removed ctrl:nocaps from the keyboard options"
            fi
            ;;
    esac
fi

# Re-apply the previous look-and-feel only when kdedefaults had no backup.
if [[ $kdedefaults_restored == 0 ]]; then
    prev_lnf="$(awk -F= '$1 == "PREVIOUS_LOOKANDFEEL" { print $2; exit }' \
        "$STATE_DIR/manifests/lnf.manifest" 2>/dev/null || true)"
    if [[ -n "$prev_lnf" && "$prev_lnf" != authui7 \
        && ( -f "/usr/share/plasma/look-and-feel/$prev_lnf/metadata.json" \
            || -f "$HOME/.local/share/plasma/look-and-feel/$prev_lnf/metadata.json" ) ]]; then
        if plasma-apply-lookandfeel -a "$prev_lnf" >>"$LOG_FILE" 2>&1; then
            ok "Re-applied the previous look-and-feel ($prev_lnf)"
        else
            warn "Could not re-apply $prev_lnf; choose a theme in System Settings."
        fi
    elif [[ -f /usr/share/plasma/look-and-feel/org.kde.breeze.desktop/metadata.json ]]; then
        plasma-apply-lookandfeel -a org.kde.breeze.desktop >>"$LOG_FILE" 2>&1 \
            && ok "Applied the Breeze look-and-feel" \
            || warn "Choose a global theme in System Settings to replace the Windows 7 one."
    fi
fi

if [[ -x "$ROOT/games/uninstall-games.sh" ]]; then
    log "Removing the Windows 7 games"
    bash "$ROOT/games/uninstall-games.sh" || warn "Could not remove the games"
fi

log "Restoring the boot loader and removing the Windows 7 boot layer"
boot_manifest="$STATE_DIR/manifests/boot.manifest"
if [[ -f "$boot_manifest" ]]; then
    boot_value() {
        sed -n "s/^$1=//p" "$boot_manifest" | head -1
    }
    restore_root_one() {
        local f="$1" src
        if src="$(original_backup_with "$f")"; then
            if [[ -d "$src$f" ]]; then
                as_root rm -rf "$f"
                as_root mkdir -p "$(dirname "$f")"
                as_root cp -a "$src$f" "$f"
            else
                as_root mkdir -p "$(dirname "$f")"
                as_root cp -a "$src$f" "$f"
            fi
            ok "Restored $f"
            return 0
        fi
        return 1
    }

    plymouth_dir="$(boot_value PLYMOUTH_DIR)"
    fontconf="$(boot_value FONTCONF)"
    grub_theme_dir="$(boot_value GRUB_THEME_DIR)"
    grub_theme_script="$(boot_value GRUB_THEME_SCRIPT)"
    [[ -n "$plymouth_dir" ]] && as_root rm -rf "$plymouth_dir"
    [[ -n "$fontconf" ]] && as_root rm -f "$fontconf"
    [[ -n "$grub_theme_dir" ]] && as_root rm -rf "$grub_theme_dir"
    [[ -n "$grub_theme_script" ]] && as_root rm -f "$grub_theme_script"
    as_root rm -f /usr/local/bin/win7-grub-postprocess \
        /etc/pacman.d/hooks/99-win7-grub.hook

    restore_root_one /etc/plymouth/plymouthd.conf || true
    if restore_root_one /etc/mkinitcpio.conf; then
        log "Rebuilding the initramfs without Plymouth"
        as_root mkinitcpio -P >>"$LOG_FILE" 2>&1 \
            || warn "Could not rebuild the initramfs; run mkinitcpio -P by hand."
    else
        warn "No mkinitcpio.conf backup; remove the plymouth hook by hand."
    fi
    restore_root_one /etc/default/grub || true
    restore_root_one /etc/grub.d/40_custom || true
    # 30_uefi-firmware is executable in the stock package. Restore that mode
    # unconditionally; a re-run no longer records the old bit.
    as_root chmod +x /etc/grub.d/30_uefi-firmware 2>/dev/null || true

    grub_efi_dir="$(boot_value GRUB_EFI_DIR)"
    [[ -n "$grub_efi_dir" ]] && as_root rm -rf "$grub_efi_dir"

    grub_entry="$(boot_value GRUB_ENTRY)"
    if [[ -n "$grub_entry" ]]; then
        as_root efibootmgr -b "$grub_entry" -B >/dev/null 2>&1 || true
    fi
    efi_order_before="$(boot_value EFI_ORDER_BEFORE)"
    if [[ -n "$efi_order_before" ]]; then
        clean_order=""
        IFS=, read -ra order_parts <<< "$efi_order_before"
        for part in "${order_parts[@]}"; do
            [[ -n "$part" && "$part" != "$grub_entry" ]] || continue
            [[ -n "$clean_order" ]] && clean_order+=","
            clean_order+="$part"
        done
        [[ -n "$clean_order" ]] && as_root efibootmgr -o "$clean_order" >/dev/null 2>&1 || true
    fi

    if [[ -f "$STATE_DIR/manifests/boot-grub-created" ]]; then
        as_root rm -rf /boot/grub
        rm -f "$STATE_DIR/manifests/boot-grub-created"
    fi
    rm -f "$boot_manifest" "$STATE_DIR/manifests/efi-boot-before.txt"
    ok "Restored the previous boot configuration"
else
    log "No boot layer manifest; skipping the boot restore"
fi
refresh_ksycoca

# The running session cannot restart plasmashell once its shell package is
# gone: plasmashell exits with "starting invalid corona". Switch the user
# manager to the stock shell and restart it, so the desktop returns to the
# restored theme now instead of after a logout.
if [[ $aero_shell_running == 1 ]] && have systemctl; then
    log "Restarting the desktop with the stock Plasma shell"
    systemctl --user reset-failed plasma-plasmashell.service 2>/dev/null || true
    systemctl --user set-environment PLASMA_DEFAULT_SHELL=org.kde.plasma.desktop 2>/dev/null || true
    if systemctl --user restart plasma-plasmashell.service 2>>"$LOG_FILE"; then
        ok "The desktop is back on the stock Plasma shell"
    else
        warn "Could not restart the desktop. Log out and back in."
    fi
fi

# Start a new backup cycle: a later install must back up the restored state,
# not the copies from before this uninstall.
mkdir -p "$STATE_DIR/manifests"
date +%Y%m%d-%H%M%S > "$STATE_DIR/manifests/backup-epoch"

if [[ $PURGE == 1 ]]; then
    warn "Deleting $STATE_DIR"
    rm -rf "$STATE_DIR"
    rm -rf "${XDG_STATE_HOME:-$HOME/.local/state}/win7-aero"
fi

ok "Uninstall complete. Log out and back in."

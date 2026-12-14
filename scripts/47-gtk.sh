#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

if [[ -f "$ROOT/versions.lock" ]]; then
    # shellcheck disable=SC1091
    source "$ROOT/versions.lock"
fi

SRC="$STATE_DIR/src/Windows-7-Better"
DEST="$HOME/.themes/Windows-7-Better"
THEME="Windows-7-Better"
REINSTALL_GTK="${REINSTALL_GTK:-0}"

# Follow the KDE font so GTK windows match the Windows 7 look. KDE stores the
# font as "Segoe UI,9,-1,5,50,0,0,0,0,0"; GTK wants "Segoe UI 9".
kde_font="$(kread --file kdeglobals --group General --key font 2>/dev/null || true)"
font_family="${kde_font%%,*}"
font_size=""
if [[ -n "$kde_font" ]]; then
    font_size="$(printf '%s' "$kde_font" | cut -d, -f2)"
fi
font_family="${font_family:-Segoe UI}"
font_size="${font_size:-9}"
GTK_FONT="$font_family $font_size"

gtk2_selected=0
grep -q '^gtk-theme-name="Windows-7-Better"' "$HOME/.gtkrc-2.0" 2>/dev/null && gtk2_selected=1

gsettings_selected=1
if have gsettings && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.desktop.interface; then
    [[ "$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null | tr -d "'")" == "$THEME" ]] \
        || gsettings_selected=0
fi

# The theme ships aero-csd.css (semitransparent Aero glass) and
# basic-csd.css (opaque window and headerbar). The Windows 7 desktop uses the
# opaque variant: a transparent GTK window lets the wallpaper show through,
# which looks broken in apps that do not draw their own background.
csd_is_basic() {
    local f
    for f in "$DEST/gtk-3.0/gtk.css" "$DEST/gtk-4.0/gtk.css" \
             "$DEST/gtk-4.0/gtk-dark.css" \
             "$HOME/.config/gtk-4.0/gtk.css" "$HOME/.config/gtk-4.0/gtk-dark.css"; do
        [[ -f "$f" ]] || continue
        grep -q 'shared/aero-csd.css' "$f" && return 1
    done
    return 0
}

if [[ -f "$DEST/gtk-3.0/gtk.css" \
    && -f "$HOME/.config/gtk-4.0/gtk.css" \
    && ! -L "$HOME/.config/gtk-4.0/gtk.css" \
    && $gtk2_selected -eq 1 \
    && $gsettings_selected -eq 1 \
    && "$(kread --file gtk-3.0/settings.ini --group Settings --key gtk-theme-name 2>/dev/null || true)" == "$THEME" \
    && "$(kread --file gtk-4.0/settings.ini --group Settings --key gtk-theme-name 2>/dev/null || true)" == "$THEME" \
    && "$(kread --file gtk-3.0/settings.ini --group Settings --key gtk-font-name 2>/dev/null || true)" == "$GTK_FONT" \
    && $REINSTALL_GTK -ne 1 ]] \
    && csd_is_basic \
    && grep -q 'win7-csd-opaque' "$HOME/.config/gtk-4.0/gtk.css" \
    && [[ ! -e "$HOME/.config/gtk-3.0/gtk.css" ]]; then
    ok "Windows 7 Better GTK theme is already selected; skipping (use --reinstall-gtk to force)"
    exit 0
fi

log "Cloning/updating Windows 7 Better GTK theme"
mkdir -p "$(dirname "$SRC")"
if [[ ! -d "$SRC/.git" ]]; then
    git clone https://gitgud.io/Gamer95875/Windows-7-Better.git "$SRC" \
        2>&1 | tee -a "$LOG_FILE"
else
    git -C "$SRC" fetch --all --prune >/dev/null 2>&1 || true
    git -C "$SRC" pull --ff-only >/dev/null 2>&1 \
        || warn "Could not fast-forward Windows 7 Better; using the existing checkout"
fi

if [[ -n "${WINDOWS7_BETTER_COMMIT:-}" ]]; then
    current="$(git -C "$SRC" rev-parse HEAD)"
    if [[ "$current" != "$WINDOWS7_BETTER_COMMIT" ]]; then
        warn "Windows 7 Better HEAD is $current; tested commit was $WINDOWS7_BETTER_COMMIT. Continuing."
    fi
fi

backup_gtk_config() {
    # Only record the pre-Windows-7 state once. A reinstall would otherwise
    # overwrite the backup with the already-themed state.
    local candidate marker="$STATE_DIR/manifests/gtk-config.recorded"
    [[ -f "$marker" ]] && return 0
    if [[ -d "$BACKUP_ROOT" ]]; then
        while IFS= read -r candidate; do
            if [[ -e "$candidate$HOME/.config/gtk-3.0/settings.ini" \
                || -e "$candidate$HOME/.config/gtk-4.0" \
                || -e "$candidate$HOME/.gtkrc-2.0" ]]; then
                # Skip backups taken after a previous install; they already
                # select this theme and are not the pre-install state.
                if grep -qx 'gtk-theme-name=Windows-7-Better' \
                    "$candidate$HOME/.config/gtk-3.0/settings.ini" 2>/dev/null; then
                    continue
                fi
                mkdir -p "$(dirname "$marker")"
                : > "$marker"
                return 0
            fi
        done < <(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -r)
    fi
    backup_file \
        "$HOME/.config/gtk-3.0/settings.ini" \
        "$HOME/.config/gtk-4.0" \
        "$HOME/.gtkrc-2.0"
    mkdir -p "$(dirname "$marker")"
    : > "$marker"
}

backup_gtk_config

# A wallpaper theming tool (iNiR and similar) can leave a full GTK3 colour
# override at ~/.config/gtk-3.0/gtk.css. It wins over the selected theme and
# makes GTK3 apps dark or transparent. Back it up and remove it; the theme
# itself lives in ~/.themes.
if [[ -f "$HOME/.config/gtk-3.0/gtk.css" ]]; then
    backup_file "$HOME/.config/gtk-3.0/gtk.css"
    rm -f "$HOME/.config/gtk-3.0/gtk.css"
    log "Removed the foreign GTK3 override (~/.config/gtk-3.0/gtk.css)"
fi

log "Installing Windows 7 Better GTK2/GTK3/GTK4 themes"
mkdir -p "$HOME/.themes" "$HOME/.config/gtk-4.0"
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a "$SRC/index.theme" "$SRC/gtk-2.0" "$SRC/gtk-3.0" "$SRC/gtk-4.0" "$DEST/"
# The libadwaita override recipe commonly symlinks gtk.css, gtk-dark.css or
# assets into another theme. Remove the top-level links first: cp refuses to
# replace a symlink-to-directory, and copying through a file link would corrupt
# the other theme.
find "$HOME/.config/gtk-4.0" -mindepth 1 -maxdepth 1 -type l -delete
cp -a --remove-destination "$SRC/gtk-4.0/." "$HOME/.config/gtk-4.0/"

# Replace the semitransparent Aero CSD import with the theme's opaque CSD.
patch_csd() {
    local root="$1" file
    while IFS= read -r -d '' file; do
        sed -i 's|shared/aero-csd.css|shared/basic-csd.css|g' "$file"
    done < <(find "$root" -maxdepth 2 -type f -name 'gtk*.css' -print0 2>/dev/null)
}
patch_csd "$DEST"
patch_csd "$HOME/.config/gtk-4.0"

# The basic CSD still leaves the window background transparent for apps that
# do not paint their own background (Proton VPN is the known case). Force an
# opaque window and headerbar from the theme's own colours.
csd_override() {
    local file="$1"
    [[ -f "$file" ]] || return 0
    grep -q 'win7-csd-opaque' "$file" && return 0
    cat >> "$file" <<'EOF'
# win7-csd-opaque: Windows 7 uses opaque client-side decorations. Some apps
# (Proton VPN) do not paint their own window background, so the theme's CSD
# glass lets the desktop show through the titlebar and rows.
window#main-window,
window.csd,
window.csd.background,
window.csd > .background {
  background-color: @theme_bg_color;
  background-image: none;
  color: @theme_fg_color;
}
window#main-window headerbar,
window#main-window headerbar.titlebar,
window.csd headerbar,
window.csd headerbar.titlebar,
window.csd .titlebar {
  background-color: @theme_selected_bg_color;
  background-image: linear-gradient(to bottom,
      shade(@theme_selected_bg_color, 0.82),
      @theme_selected_bg_color);
  color: @theme_fg_color;
}
EOF
}
csd_override "$HOME/.config/gtk-4.0/gtk.css"
csd_override "$HOME/.config/gtk-4.0/gtk-dark.css"

kwrite --file gtk-3.0/settings.ini --group Settings --key gtk-theme-name "$THEME"
kwrite --file gtk-4.0/settings.ini --group Settings --key gtk-theme-name "$THEME"
kwrite --file gtk-3.0/settings.ini --group Settings --key gtk-font-name "$GTK_FONT"
kwrite --file gtk-4.0/settings.ini --group Settings --key gtk-font-name "$GTK_FONT"
kwrite --file gtk-3.0/settings.ini --group Settings --key gtk-application-prefer-dark-theme false
kwrite --file gtk-4.0/settings.ini --group Settings --key gtk-application-prefer-dark-theme false
kwrite --file gtk-3.0/settings.ini --group Settings --key gtk-decoration-layout "menu:minimize,maximize,close"
kwrite --file gtk-4.0/settings.ini --group Settings --key gtk-decoration-layout "menu:minimize,maximize,close"

# GTK2 reads ~/.gtkrc-2.0, which is not an INI file. Set the font as well:
# Plasma's GTK sync writes its own font there, and a Segoe UI font is part of
# the Windows 7 look.
gtk2_set() {
    local key="$1" value="$2"
    if grep -q "^$key=" "$HOME/.gtkrc-2.0" 2>/dev/null; then
        sed -i "s|^$key=.*|$key=\"$value\"|" "$HOME/.gtkrc-2.0"
    else
        printf '%s="%s"\n' "$key" "$value" >> "$HOME/.gtkrc-2.0"
    fi
}
touch "$HOME/.gtkrc-2.0"
gtk2_set gtk-theme-name "$THEME"
gtk2_set gtk-font-name "$GTK_FONT"

# GNOME/GTK4 applications read GSettings first. Without this the previous
# GNOME theme (for example adw-gtk3-dark) survives every settings.ini write.
if have gsettings && gsettings list-schemas 2>/dev/null | grep -qx org.gnome.desktop.interface; then
    # Remember the pre-install value once so uninstall can restore it.
    mkdir -p "$STATE_DIR/manifests"
    if [[ ! -f "$STATE_DIR/manifests/gtk-previous-theme.txt" ]]; then
        previous_gtk="$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null | tr -d "'")"
        if [[ -n "$previous_gtk" && "$previous_gtk" != "$THEME" ]]; then
            printf '%s\n' "$previous_gtk" > "$STATE_DIR/manifests/gtk-previous-theme.txt"
        fi
    fi
    gsettings set org.gnome.desktop.interface gtk-theme "$THEME" 2>/dev/null \
        || warn "Could not set the GSettings GTK theme"
    gsettings set org.gnome.desktop.interface font-name "$GTK_FONT" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface icon-theme "Windows 7 Aero" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface cursor-theme "aero-drop" 2>/dev/null || true
    gsettings set org.gnome.desktop.interface color-scheme "prefer-light" 2>/dev/null || true
fi

refresh_ksycoca
ok "Windows 7 Better GTK theme installed (theme and font: $GTK_FONT). Restart GTK apps to apply it."

#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

[[ -f /usr/share/plasma/look-and-feel/authui7/metadata.json ]] \
    || die "AeroThemePlasma is not installed. Run the ATP step first (or remove --skip-atp)."

log "Applying AeroThemePlasma look-and-feel and KDE settings"
apply_xauthority

backup_file \
    "$HOME/.config/kdeglobals" \
    "$HOME/.config/kwinrc" \
    "$HOME/.config/plasmarc" \
    "$HOME/.config/kcminputrc" \
    "$HOME/.config/ksplashrc" \
    "$HOME/.config/kglobalshortcutsrc" \
    "$HOME/.config/plasmashellrc" \
    "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
# Plasma's look-and-feel writes a separate defaults layer (icon theme, Plasma
# style, widget style, decoration) that overrides kdeglobals. Without a backup
# the desktop keeps Seven-Black and Windows 7 icons after uninstall.
backup_file "$HOME/.config/kdedefaults" "$HOME/.config/Kvantum/kvantum.kvconfig"
mkdir -p "$STATE_DIR/manifests"
if [[ ! -f "$STATE_DIR/manifests/lnf.manifest" ]]; then
    previous_lnf="$(kread --file kdeglobals --group KDE --key LookAndFeelPackage 2>/dev/null || true)"
    printf 'PREVIOUS_LOOKANDFEEL=%s\n' "$previous_lnf" \
        > "$STATE_DIR/manifests/lnf.manifest"
fi

# AeroThemePlasma's colour scheme inherits Breeze's dark complementary palette.
# Kirigami side bars (System Settings, Discover) use it, so the Windows 7
# Control Panel would be dark. Patch the scheme file to the light Windows 7
# values before it is applied.
patch_aero_scheme() {
    local scheme=/usr/share/color-schemes/Aero.colors
    [[ -f "$scheme" ]] || return 0
    as_root python3 - "$scheme" <<'PY_PATCH'
import sys

path = sys.argv[1]
values = {
    "BackgroundNormal": "240,240,240",
    "BackgroundAlternate": "227,227,227",
    "ForegroundNormal": "0,0,0",
    "ForegroundActive": "0,0,0",
    "ForegroundInactive": "140,140,140",
    "ForegroundLink": "0,0,255",
    "ForegroundVisited": "128,0,128",
    "ForegroundNegative": "218,68,83",
    "ForegroundNeutral": "198,92,0",
    "ForegroundPositive": "39,174,96",
    "DecorationFocus": "185,217,255",
    "DecorationHover": "153,204,255",
}
lines = open(path).read().splitlines()
out = []
inside = False
seen = set()
for line in lines:
    if line.strip() == "[Colors:Complementary]":
        inside = True
        out.append(line)
        continue
    if inside and line.startswith("["):
        for key, value in values.items():
            if key not in seen:
                out.append(f"{key}={value}")
        inside = False
    if inside and "=" in line:
        key = line.split("=", 1)[0]
        if key in values:
            out.append(f"{key}={values[key]}")
            seen.add(key)
            continue
    out.append(line)
if inside:
    for key, value in values.items():
        if key not in seen:
            out.append(f"{key}={value}")
open(path, "w").write("\n".join(out) + "\n")
PY_PATCH
}

if has_plasma_session; then
    plasma-apply-lookandfeel -a authui7 >>"$LOG_FILE" 2>&1 \
        || warn "plasma-apply-lookandfeel failed; falling back to direct config writes"
    if patch_aero_scheme; then
        # Switch away and back so Plasma reloads the patched scheme file.
        plasma-apply-colorscheme BreezeLight >>"$LOG_FILE" 2>&1 || true
        plasma-apply-colorscheme Aero >>"$LOG_FILE" 2>&1 || true
    fi
    kvantummanager --set Windows7Aero >>"$LOG_FILE" 2>&1 \
        || warn "Could not set the Kvantum Windows7Aero theme"
    plasma-apply-desktoptheme Seven-Black >>"$LOG_FILE" 2>&1 || true
    plasma-apply-cursortheme aero-drop --size 32 >>"$LOG_FILE" 2>&1 || true
else
    warn "No running Plasma session detected; config files will be written, but live apply is skipped."
    patch_aero_scheme || true
fi

# Use Plasma's own platform theme. A global QT_QPA_PLATFORMTHEME=qt6ct (common
# on machines that also use a macOS-style theme) replaces the KDE palette and
# fonts in Qt applications, which makes System Settings dark and its text
# rough. The file is sourced by startplasma-wayland and startatp-wayland.
mkdir -p "$HOME/.config/plasma-workspace/env"
cat > "$HOME/.config/plasma-workspace/env/50-win7-aero.sh" <<'ENV'
# Windows 7 conversion: let Plasma provide the Qt platform theme so that Qt
# applications use the KDE colours, fonts and anti-aliasing settings.
export QT_QPA_PLATFORMTHEME=kde
ENV

kwrite --file kdeglobals --group General --key SoundTheme "Windows 7 Original"
kwrite --file kdeglobals --group General --key EnableEventSounds true

FONT="Segoe UI,9,-1,5,50,0,0,0,0,0"
SMALL="Segoe UI,8,-1,5,50,0,0,0,0,0"

# Windows 7 ClearType-like rendering: anti-aliased, light hinting, RGB
# subpixel order. The default full hinting on the copied fonts looks rough.
kwrite --file kdeglobals --group General --key XftAntialias true
kwrite --file kdeglobals --group General --key XftHintStyle hintslight
kwrite --file kdeglobals --group General --key XftSubPixel rgb
kwrite --file kdeglobals --group General --key XftRGBA rgb

# Fonts and global style
kwrite --file kdeglobals --group General --key font "$FONT"
kwrite --file kdeglobals --group General --key smallestReadableFont "$SMALL"
kwrite --file kdeglobals --group General --key toolBarFont "$FONT"
kwrite --file kdeglobals --group General --key menuFont "$FONT"
kwrite --file kdeglobals --group WM --key activeFont "$FONT"
kwrite --file kdeglobals --group Icons --key Theme "Windows 7 Aero"
kwrite --file kdeglobals --group KDE --key widgetStyle kvantum

# Plasma and input
kwrite --file plasmarc --group Theme --key name Seven-Black
kwrite --file kcminputrc --group Mouse --key cursorTheme aero-drop
kwrite --file kcminputrc --group Mouse --key cursorSize 32
kwrite --file ksplashrc --group KSplash --key Theme authui7

# Window decoration / switcher
kwrite --file kwinrc --group org.kde.kdecoration2 --key library org.smod.smod
kwrite --file kwinrc --group org.kde.kdecoration2 --key theme SMOD
kwrite --file kwinrc --group WindowSwitcher --key LayoutName thumbnail_aero
kwrite --file kwinrc --group TabBox --key LayoutName thumbnail_aero
kwrite --file kwinrc --group TabBoxAlternative --key LayoutName flip3d

# Aero effects. These are the IDs used by ATP's own OOTB wizard.
ENABLE_EFFECTS=(
    aeroglassblur aeroglide smodglow smodpeekeffect
    libkwin_effect_smodsnap launchfeedback fadingpopupsaero
    squashaero dimscreenaero aeroshell-thumbnails
)
DISABLE_EFFECTS=(
    blur login logout maximize scale squash slide fade
    slidingpopups slidingnotifications dialogparent
    fadingpopups windowaperture
    wobblywindows cube windowview frozenapp overview dimscreen
    # Leftovers from a previous theme (for example a macOS look) that fight
    # Aero Glass Blur or paint a second translucent background.
    forceblur blurplus translucency
)

for e in "${ENABLE_EFFECTS[@]}"; do
    kwrite --file kwinrc --group Plugins --key "${e}Enabled" true
done
for e in "${DISABLE_EFFECTS[@]}"; do
    kwrite --file kwinrc --group Plugins --key "${e}Enabled" false
done
kwrite --file kwinrc --group Plugins --key smodpeekscriptEnabled true
kwrite --file kwinrc --group Plugins --key minimizeallEnabled true

# Emacs on Wayland (pgtk) does not give KWin a blur region for its transparent
# background. Add Emacs to the list of window classes that Aero Glass Blur
# blurs.
if have emacs; then
    log "Enabling targeted blur for Emacs"
    emacs_classes="$(kread --file kwinrc --group Effect-aeroglassblur \
        --key WindowClasses 2>/dev/null || true)"
    case $'\n'"$emacs_classes"$'\n' in
        *$'\n'emacs$'\n'*) ;;
        *)
            if [[ -n "$emacs_classes" ]]; then
                emacs_classes="$emacs_classes"$'\n'"emacs"
            else
                emacs_classes="emacs"
            fi
            kwrite --file kwinrc --group Effect-aeroglassblur --key WindowClasses "$emacs_classes"
            ;;
    esac
    kwrite --file kwinrc --group Effect-aeroglassblur --key BlurMatching true
    kwrite --file kwinrc --group Effect-aeroglassblur --key BlurNonMatching false
    # A stronger frost reads as Aero glass under a half-transparent frame.
    kwrite --file kwinrc --group Effect-aeroglassblur --key BlurStrength 8
    ok "Aero Glass Blur covers Emacs windows"
fi

if has_plasma_session; then
    for e in "${ENABLE_EFFECTS[@]}"; do
        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect "$e" >/dev/null 2>&1 || true
    done
    for e in "${DISABLE_EFFECTS[@]}"; do
        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect "$e" >/dev/null 2>&1 || true
    done

    if [[ -f /usr/share/kwin/scripts/smodpeekscript/contents/ui/main.qml ]]; then
        qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadDeclarativeScript \
            /usr/share/kwin/scripts/smodpeekscript/contents/ui/main.qml smodpeekscript >/dev/null 2>&1 || true
    fi
    if [[ -f /usr/share/kwin/scripts/minimizeall/contents/code/main.js ]]; then
        qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript \
            /usr/share/kwin/scripts/minimizeall/contents/code/main.js minimizeall >/dev/null 2>&1 || true
    fi
    qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null 2>&1 || true
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
fi

refresh_ksycoca
ok "KDE theme settings applied"

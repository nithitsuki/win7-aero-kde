# Debugging guide

This page is for the questions that come after an install: where the logs are,
which file holds a setting, how to run one step again, and how to recover a
layer. The linear guide is in [INSTALL-LINEAR.md](INSTALL-LINEAR.md).

## Logs

| What | Where |
|---|---|
| Installer output | `~/.local/share/win7-aero/install.log` |
| AeroThemePlasma build | The same log, from "Building AeroThemePlasma" |
| KWin, effects, shortcuts | `journalctl --user -u plasma-kwin_wayland -b` |
| Plasma shell, applets | `journalctl --user -u plasma-plasmashell -b` |
| Login screen | `journalctl -u sddm -b` |
| Recycle Bin updater | `systemctl --user status win7-recycle-bin.path` |
| Games and applications | `WINEDEBUG=err+all` on the launcher |
| Boot menu | `/boot/grub/grub.cfg`, `efibootmgr` |
| Splash | `plymouth-set-default-theme`, `lsinitcpio` |
| A single step | `ROOT="$PWD" bash scripts/NN.sh` writes to the same log |

The state directory has this layout:

```
~/.local/share/win7-aero/
  install.log              the full run
  backups/<timestamp>/     pre-install copies, one tree per run
  cache/                   ISO and WIM work tree (deleted after the asset step)
  extracted/               fonts source, sounds, cursors, icons, games, gadget art
  manifests/               created paths, gadget list, look-and-feel, GTK markers,
                           boot.manifest and the boot-grub-created marker
  src/                     AeroThemePlasma, gadgets, GTK theme, AUR checkout
  wallpapers/              the Harmony source and the rendered image
```

## Check that you are in the session

The KDE and shortcut steps need a Plasma session on the same bus. Check it
before a manual step:

```bash
qdbus6 org.kde.KWin /KWin >/dev/null && echo "session ok"
echo "$WAYLAND_DISPLAY $DISPLAY"
```

For a shell that has no session environment, copy it from the running
plasmashell:

```bash
pid=$(pgrep -n -x plasmashell)
export $(tr '\0' '\n' < "/proc/$pid/environ" \
  | grep -E '^(WAYLAND_DISPLAY|DISPLAY|XAUTHORITY|DBUS_SESSION_BUS_ADDRESS|XDG_RUNTIME_DIR)=' \
  | xargs -d '\n')
```

## Run one step

```bash
cd ~/Projects/win7-aero-kde
ROOT="$PWD" bash scripts/50-kde.sh
```

`ROOT` is required. The script sources `lib/common.sh` from it.

Useful environment variables:

| Variable | Effect |
|---|---|
| `WIN7_ISO` | Use a local image instead of the download |
| `WALLPAPER_SRC` | Use a local Harmony source |
| `WIN7_GAMES_DIR` | Use an extracted games folder |
| `WIN7_PREFIX` | Use a different Wine prefix |
| `PROTON_DIR` | Use a specific Proton runtime |
| `REINSTALL_ATP`, `REINSTALL_GADGETS`, `REINSTALL_SIDEBAR_GADGETS`, `REINSTALL_GTK`, `REINSTALL_LINVER` | Force a step to run again |

## Probes for each layer

### KDE settings

```bash
kreadconfig6 --file kdeglobals --group General --key font
kreadconfig6 --file kdeglobals --group Icons --key Theme
kreadconfig6 --file plasmarc --group Theme --key name
kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key library
kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme
```

Remember the defaults layer. `~/.config/kdedefaults` overrides `kdeglobals`
for some keys. A read can return a value that is not in `kdeglobals`:

```bash
cat ~/.config/kdedefaults/package
cat ~/.config/kdedefaults/kdeglobals
cat ~/.config/kdedefaults/kwinrc
```

### Window decoration and effects

```bash
qdbus6 org.kde.KWin /KWin supportInformation | grep -A3 -i decoration
qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadedEffects
```

### Global shortcuts

KGlobalAccel lives inside `kwin_wayland` in Plasma 6.8 and owns
`kglobalshortcutsrc`. Read the live state:

```bash
qdbus6 --literal org.kde.kglobalaccel /component/plasmashell \
  org.kde.kglobalaccel.Component.allShortcutInfos | tr ']' ']\n' \
  | grep -iE 'launcher|seven'
```

A change through D-Bus needs two details. The action id has **four** fields,
and the flags must include `NoAutoloading` (4), or the call is a no-op:

```bash
gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
  --method org.kde.KGlobalAccel.setShortcut \
  "['plasmashell','activate application launcher','plasmashell','Activate Application Launcher']" \
  "[150994992]" 4
```

### Plasma applets and panels

```bash
qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript '
var ps = panels();
for (var i = 0; i < ps.length; i++) {
  var ws = ps[i].widgets();
  for (var j = 0; j < ws.length; j++) print(ws[j].id + " " + ws[j].type);
}
'
```

### Fonts and anti-aliasing

```bash
fc-match "Segoe UI"
fc-match -v "Segoe UI" | grep -E 'family|file|antialias|hintstyle|rgba'
grep -i xft ~/.config/kdeglobals
```

### GTK

```bash
gsettings get org.gnome.desktop.interface gtk-theme
kreadconfig6 --file gtk-3.0/settings.ini --group Settings --key gtk-theme-name
kreadconfig6 --file gtk-3.0/settings.ini --group Settings --key gtk-font-name
grep -E '^gtk-(theme|font)-name' ~/.gtkrc-2.0
grep -n 'csd.css' ~/.themes/Windows-7-Better/gtk-3.0/gtk.css \
  ~/.themes/Windows-7-Better/gtk-4.0/gtk.css ~/.config/gtk-4.0/gtk.css 2>/dev/null
test ! -e ~/.config/gtk-3.0/gtk.css && echo "no foreign GTK3 override"
```

### SDDM

```bash
sudo kreadconfig6 --file /etc/sddm.conf.d/kde_settings.conf --group Theme --key Current
sudo cat /var/lib/sddm/state.conf
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-theme-mod
```

Use the Qt6 greeter for a preview. The Qt5 greeter rejects this theme.

### libplasma and packages

```bash
pacman -Qkk libplasma
pacman -Q linver gst-plugins-ugly gst-plugins-bad
```

`0 altered files` means the distro library is intact. During the conversion it
reports many altered files, which is expected.

### Wine

```bash
WINEPREFIX=~/.win7games-proton/pfx \
  ~/.local/share/Steam/steamapps/common/'Proton - Experimental'/files/bin/wine \
  reg query 'HKCU\Software\Microsoft\Notepad'
```

Notepad's default font is `lfFaceName=Lucida Console` and `iPointSize=100`.

To reset the prefix, stop it first. Use the wineserver binary, not
`wine wineserver`:

```bash
PROTON=~/.local/share/Steam/steamapps/common/'Proton - Experimental'
"$PROTON/files/bin/wineserver" -k
```

The Wine folder links are easy to check:

```bash
ls -l ~/.win7games-proton/pfx/drive_c/users/*/Pictures
```

### Desktop tools

```bash
~/.local/bin/win7-perf status
~/.local/bin/win7-theme-toggle --status
cat ~/.local/state/win7-aero/perf ~/.local/state/win7-aero/theme 2>/dev/null
kreadconfig6 --file kdeglobals --group General --key ColorScheme
kreadconfig6 --file Kvantum/kvantum.kvconfig --group General --key theme
kreadconfig6 --file gtk-3.0/settings.ini --group Settings --key gtk-application-prefer-dark-theme
gsettings get org.gnome.desktop.interface color-scheme
cat ~/.config/environment.d/51-win7-theme.conf 2>/dev/null
```

Expected light: `Aero`, `Windows7Aero`, `false`, `'prefer-light'`.
Expected dark: `KvDark`, `KvDark`, `true`, `'prefer-dark'`.

### Boot layer

Check the loader and the generated menu:

```bash
efibootmgr
sudo grep -E '^menuentry|^submenu' /boot/grub/grub.cfg
sudo grub-script-check /boot/grub/grub.cfg
```

Check the menu post-processor and the splash:

```bash
ls -l /usr/local/bin/win7-grub-postprocess /etc/pacman.d/hooks/99-win7-grub.hook
sudo /usr/local/bin/win7-grub-postprocess
plymouth-set-default-theme
sudo lsinitcpio /boot/initramfs-linux-zen.img | grep PlymouthVista
```

`win7-grub-postprocess` keeps only the running kernel's Linux entry, renames
it to `Windows 7` and drops the other kernels. The pacman hook runs it after
kernel and GRUB updates. The boot step copies the existing
`/etc/grub.d/40_custom` and only appends the Windows and other-Arch entries
that are missing, so SystemRescue or other custom entries survive a re-run.

If GRUB fails, boot rEFInd from the firmware menu. It stays in the EFI order
after GRUB. Restore the pre-boot-layer files from the oldest backup and
regenerate the menu:

```bash
sudo cp -a ~/.local/share/win7-aero/backups/<timestamp>/etc/default/grub /etc/default/grub
sudo cp -a ~/.local/share/win7-aero/backups/<timestamp>/etc/grub.d/40_custom /etc/grub.d/40_custom
sudo grub-mkconfig -o /boot/grub/grub.cfg
```

To make rEFInd first again, use the numbers from `efibootmgr`:

```bash
sudo efibootmgr -o 0000,0002,0001,0003,0005
```

The order above is the one on the test machine. To rebuild the splash after a
theme change:

```bash
sudo plymouth-set-default-theme PlymouthVista
sudo mkinitcpio -P
```

The uninstaller removes the boot layer from `boot.manifest` and restores the
previous EFI order.

## Backups, manifests and recovery

Every step records what it changes under `~/.local/share/win7-aero`.

| File | Contents |
|---|---|
| `backups/<ts>/home/...` | Pre-install copies of config files |
| `manifests/created-paths.txt` | Paths that did not exist before the install |
| `manifests/aeroshell-gadgets.manifest` | Installed gadget files |
| `manifests/lnf.manifest` | Previous look-and-feel package |
| `manifests/gtk-previous-theme.txt` | Previous GSettings GTK theme |
| `manifests/capslock.manifest` | The installer added `ctrl:nocaps` |
| `manifests/backup-epoch` | Start of the current backup cycle |

Restore one file by hand:

```bash
bk=~/.local/share/win7-aero/backups/20261129-141124
cp -a "$bk/home/nithilan/.config/kdeglobals" ~/.config/kdeglobals
```

Restore one layer by re-running its step. The step skips work that is already
done, so use the matching `--reinstall-*` flag or delete the layer first:

```bash
ROOT="$PWD" REINSTALL_GTK=1 bash scripts/47-gtk.sh
```

## Common signatures

| Symptom | Probe | Cause and fix |
|---|---|---|
| System Settings dark, rough text | `grep QT_QPA_PLATFORMTHEME ~/.config/plasma-workspace/env/50-win7-aero.sh` | `qt6ct` platform theme. Log out and in |
| Windows key does nothing | `qdbus6 ... allShortcutInfos` (see above) | The helper did not run. `"$HOME/.local/bin/win7-shortcuts"` |
| Windows key opens the stock launcher | The launcher still owns Meta | Run the helper, then check the first field of `kglobalshortcutsrc` is `Alt+F1` |
| Login screen error | `sddm-greeter-qt6 --test-mode` | You used the Qt5 greeter, or the theme is missing |
| Recycle Bin icon stale | `systemctl --user status win7-recycle-bin.path` | Units not enabled. Re-run the step after login |
| Games exit at once | `gst-inspect-1.0 asfdemux` | Missing GStreamer plugin. Install `gst-plugins-ugly` |
| Game window tiny | Wine `LogPixels` | Re-run `wine/install-apps.sh`, it sets the DPI |
| Paint save not in `~/Pictures` | `ls -l .../users/*/Pictures` | Folder is not a symlink. Re-run `wine/install-apps.sh` |
| WordPad Font group empty | none | Wine limit. The native RichEdit DLLs do not fix it |
| GTK check fails | `grep gtk-theme ~/.gtkrc-2.0` | Run `scripts/47-gtk.sh` after KDE |
| `plasma-apply-lookandfeel failed` | `qdbus6 org.kde.KWin /KWin` | No session. Log in and re-run `scripts/50-kde.sh` |

## Collect a report

For a bug report, include:

```bash
grep -E '^(ID|BUILD_ID)=' /etc/os-release
plasmashell --version
kwin_wayland --version
pacman -Q sddm konsole spectacle
git -C ~/Projects/win7-aero-kde rev-parse --short HEAD
tail -50 ~/.local/share/win7-aero/install.log
journalctl --user -u plasma-kwin_wayland -b --no-pager | tail -50
```

Remove personal information from screenshots and logs before you share them.

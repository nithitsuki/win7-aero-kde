# Linear install guide

Follow these steps in order. Each step gives the command, the expected result,
and the pitfalls. Run every command as your normal user, from the repository
directory, in a terminal **inside the Plasma session**.

Why inside the session: the KDE and shortcut steps apply settings to the
running Plasma session. From a TTY, an SSH connection or a background service
they still write the files, but the live apply fails. The desktop then looks
correct only after the next login.

## 0. Check the machine

```bash
grep -E '^(ID|BUILD_ID)=' /etc/os-release
plasmashell --version
echo "$XDG_SESSION_TYPE"
sudo -v
df -h / "$HOME"
```

Expected: `ID=arch`, Plasma 6.8, `wayland`, sudo accepted, at least 5 GB free
on `/` and 8 GB on the filesystem that holds `~/.local/share`.

Pitfalls:

- An X11 session is not supported. Log in to a Wayland Plasma session.
- The installer checks both filesystems. The packages go to `/`, the 3.3 GB
  ISO and the extracted WIM go to the home filesystem.
- Do not run the installer with `sudo`. It calls sudo itself.

## 1. Get the files

```bash
git clone https://github.com/nithitsuki/win7-aero-kde.git
cd win7-aero-kde
```

The one-line bootstrap does the same and caches the checkout in
`~/.cache/win7-aero/repo`:

```bash
curl -fsSL https://raw.githubusercontent.com/nithitsuki/win7-aero-kde/main/get.sh | bash
```

Pitfall: from a checkout, run `./install.sh` directly. `get.sh` uses its own
location, not the current directory, so a stray `install.sh` in the working
directory is never executed.

## 2. See the plan

```bash
./install.sh --help
./install.sh --dry-run
```

Expected: the help text, then 18 DRY-RUN lines and the closing summary.
With `--boot` the plan has one more line, for the boot step.

Pitfall: `--dry-run` is not completely dry. It creates
`~/.local/share/win7-aero` and its log before it skips the steps.

## 3. Run the installer

```bash
./install.sh
```

Duration: 20 to 40 minutes on a fast connection. The AeroThemePlasma build is
the long part. The installer asks for sudo once.

Expected: steps from "Checking your system" to "Finishing up", then
**Setup complete.**

Pitfalls:

- Do not interrupt the AeroThemePlasma build. A second run rebuilds only what
  is missing, but the first build cannot resume halfway.
- If the log says `plasma-apply-lookandfeel failed` or `Could not set the
  Kvantum Windows7Aero theme`, the shell has no Plasma session (SSH or a
  background service). The config files are written. Log in and re-run the
  step:
  `ROOT="$PWD" bash scripts/50-kde.sh`
- If `QT_QPA_PLATFORMTHEME=qt6ct` is set in your environment, Qt applications
  ignore the KDE palette and fonts. The installer writes
  `~/.config/plasma-workspace/env/50-win7-aero.sh` to override it at login.
  A terminal that exports `qt6ct` in `.zshrc` can still start wrong-looking
  applications. Remove that export for full consistency.
- Warnings about a different AeroThemePlasma commit are normal. The project
  tracks the `Plasma/6.8` branch.

## 4. The long steps and their pitfalls

### Dependencies

Runs `pacman -S --needed`. Most packages are usually present.

Pitfall: a partial upgrade error. Update first, then run the installer again:

```bash
sudo pacman -Syu
```

### Caps Lock to Ctrl

Writes `~/.config/kxkbrc`. The change applies when KWin starts, so at the next
login. The uninstaller removes it again.

### Windows 7 assets

Downloads the Ultimate SP1 x64 ISO (3.3 GB) from archive.org and verifies the
SHA1. It extracts fonts, sounds, cursors, icons, sidebar gadget art and the
games.

Pitfalls:

- A SHA1 mismatch stops the install. Delete the cached file and retry:
  `rm -f ~/.local/share/win7-aero/cache/win7-ultimate-x64.iso`
- A local image: `WIN7_ISO=/path/to/Win7.iso ./install.sh`. The hash check
  only warns for a local image.
- A 32-bit image warns. The card games need the x64 image.
- By default the installer deletes the ISO and the WIM tree at the end of the
  step. A re-run downloads the ISO again. Use `--keep-iso` to avoid that.

### AeroThemePlasma

Clones six components, builds them and installs them system-wide. This is the
15 to 30 minute step.

Expected: `[ok] Patched libplasma detected` and `[ok] AeroThemePlasma
installed`.

Pitfall: the build needs the sudo timestamp to stay valid. The graphical
installer keeps it alive. In a terminal, keep the terminal open until the build
ends.

### Desktop and Sidebar gadgets

Installs the AeroShell gadgets system-wide and the three QML Sidebar gadgets
per user. The Sidebar art comes from the ISO.

Pitfall: "Official gadget art is missing". The asset step was skipped or
failed. Run `./install.sh` without `--skip-assets`.

### LinVer

Builds the `linver` AUR package with `makepkg`. Needs `base-devel` and
network access.

### Games

Creates the Proton Wine prefix, copies the games from the ISO, merges the MUI
resources and writes the launchers.

Pitfalls:

- No Proton: the step warns and continues. Install Proton in Steam, then run
  `ROOT="$PWD" bash scripts/49-games.sh`.
- No display: the prefix keeps its previous Windows version. Run the step again
  after login.
- The prefix is `~/.win7games-proton/pfx`. Set `WIN7_PREFIX` to move it.

### KDE settings

Applies the look-and-feel, the Aero colours, Kvantum, the SMOD frame, the
effects, the fonts and the Xft anti-aliasing settings.

Pitfall: this step needs the running session for the live apply. The files
alone are complete, but the current desktop does not change until the next
login.

### GTK

Installs Windows 7 Better and selects it for GTK2, GTK3, GTK4 and GSettings.
This step runs **after** the KDE step on purpose. Plasma's GTK synchroniser
overwrites the GTK files when the icon or font settings change.

Pitfall: if GTK applications still look wrong, restart them. Firefox keeps the
old theme until it restarts.

### Recycle Bin

Creates the desktop icon, the systemd path unit and the Folder View URL.

Pitfall: from a TTY the systemd units cannot be enabled. Log in and run
`ROOT="$PWD" bash scripts/55-desktop-trash.sh`.

### SDDM

Writes `/etc/sddm.conf.d/kde_settings.conf`, sets `sddm-theme-mod` and
preselects the AeroThemePlasma session for your user.

Pitfall: the theme needs the Qt6 greeter. Arch ships both `sddm-greeter`
(Qt5) and `sddm-greeter-qt6`. SDDM picks the greeter from the theme metadata,
so the login screen works. To preview the theme, use the Qt6 binary:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-theme-mod
```

The Qt5 greeter rejects the theme with "Library import requires a version".
That is a test-harness problem, not a broken login screen.

### Command Prompt and shortcuts

Installs `cmd`, the Windows 7 shortcut helper and the Run, Task Manager and
System launchers.

Pitfall: the Meta key binding needs a running session. When the step prints a
warning about the stock launcher, log in and run:

```bash
"$HOME/.local/bin/win7-shortcuts"
```

### Wallpaper

Renders Harmony at the size of the largest active output and applies it.

Pitfall: the download can fail. Set a local image:
`WALLPAPER_SRC=/path/harmony.jpg`.

### Boot screen (optional)

The base install leaves the boot loader alone. To replace the splash and menu:

```bash
./install.sh --boot
```

This step:

- installs PlymouthVista, the re-created Windows 7 boot screen, and selects it;
- adds the `plymouth` hook and rebuilds the initramfs;
- installs GRUB with the Windows Boot Manager theme;
- writes entries for Windows 7 (this system, default), Windows 10,
  Arch Linux (ARCH_MAIN) and Arch Linux (ARCH_ALT_1);
- sets the kernel options `quiet loglevel=3 splash`;
- puts GRUB first in the EFI boot order and keeps rEFInd after it.

Pitfalls:

- This step edits the boot loader. Keep the rEFInd entry and
  `/efi/EFI/refind`; they are the fallback if GRUB fails.
- `plymouth` is in the CachyOS repository. On plain Arch the step builds the
  AUR package, which needs `base-devel`.
- The Windows 10 entry chainloads `bootmgfw.efi`. Secure Boot must be off, as
  it already is for rEFInd.
- The other Linux entries use the kernel names on those roots. Re-run
  `./install.sh --boot` after a kernel change on another root.
- The menu is drawn at 1280x720, which scales cleanly on a 2560x1440 panel. The
  kernel and Plymouth then use the panel's native mode.
- If the firmware still starts rEFInd, choose GRUB in the firmware boot menu.
  `sudo efibootmgr` shows the order.

### Desktop tools

The default run also puts four icons on the desktop:

- **Ultra Low Performance** — `power-saver`
- **Medium Performance** — `balanced`
- **Performance** — `performance`
- **Switch Theme** — toggles the Aero light theme and the dark KvDark theme

The power icons call `powerprofilesctl`; no root prompt. The theme switch
changes the KDE color scheme, Kvantum, GTK3/4, the GTK/COLORFGBG environment
files and the wallpaper. The dark wallpaper is generated from the light
Harmony render, so both variants stay the same picture.

Pitfalls:

- If `power-profiles-daemon` is not installed, the power icons only show a
  notification. Install it with `pacman -S power-profiles-daemon`.
- The theme switch keeps the Windows 7 panel style (`Seven-Black`) and the
  SMOD Aero frame. It changes the palette, GTK, Kvantum, wallpaper and
  environment; it is not a second window-decoration theme.
- Running applications keep their old palette until they restart. The
  wallpaper and KDE colours change immediately.
- The SDDM login screen and the `cmd` terminal keep their Windows 7 look.
- Use `./install.sh --skip-extras` to leave the desktop unchanged.

## 5. Verify

```bash
./install.sh --verify-only
```

Expected: each check prints `[ok]`, then **All checks passed** and exit code
0.

Pitfall: the SDDM checks need cached sudo credentials. Run the command in a
terminal where you entered your password. When sudo is not cached, the step
skips those two checks with a warning.

The same command checks the performance helpers, the four desktop icons and,
when the boot layer is installed, the GRUB entries, the EFI order, the
Plymouth theme and the initramfs.

If a check fails, the check name names the layer. Use
[DEBUGGING.md](DEBUGGING.md) for the probes and
[STATE.md](STATE.md) for the files.

## 6. First login

1. Reboot. With the boot layer, GRUB shows Windows 7 (default), Windows 10,
   Arch Linux (ARCH_MAIN) and Arch Linux (ARCH_ALT_1). Choose Windows 7.
2. Log out.
3. Select **AeroThemePlasma**. SDDM preselects it.
4. Log in and complete the AeroThemePlasma first-run wizard.

Pitfalls:

- If the login screen shows a theme error, you are looking at the Qt5 greeter
  or the theme is not installed. Check
  `test -f /usr/share/sddm/themes/sddm-theme-mod/Main.qml`.
- If the desktop is a plain Plasma panel, the session is not AeroThemePlasma.
  Log out and pick it again.
- If you skip the wizard, the installer settings are still applied. You can
  run `ROOT="$PWD" bash scripts/50-kde.sh` again.

## 7. Smoke test

Do this after the first login. Each line has an expected result.

| Check | Expected |
|---|---|
| Press the Windows key | SevenStart opens |
| Type `notepad` in the search | The result appears |
| Press Win+E | Dolphin opens |
| Press Win+Left or drag a window to the edge | The window snaps |
| Hold Alt and press Tab | The thumbnail switcher appears |
| Press Win+Tab | The Flip3D switcher appears |
| Hover a taskbar button | A window thumbnail appears |
| Double-click the Recycle Bin | The Trash opens |
| Run `cmd` | Command Prompt with `C:\Users\...` |
| Run `linver` | The About Windows dialog |
| Run `pkexec /bin/true` | The Windows 7 UAC prompt |
| Open System Settings | Light sidebar, Segoe UI, smooth text |
| Reboot | The Windows Boot Manager menu, then the "Starting Windows" splash |
| Double-click Ultra Low Performance | `powerprofilesctl get` reports `power-saver` |
| Double-click Medium Performance | `powerprofilesctl get` reports `balanced` |
| Double-click Performance | `powerprofilesctl get` reports `performance` |
| Double-click Switch Theme | KDE, GTK, Kvantum and the wallpaper switch; a second click returns to light |
| Right-click the desktop, Add Widgets | Clock, CPU, Notes, RSS, Slideshow, Picture Puzzle, Calendar, Currency |

## 8. Optional Windows applications

The applications are not part of the base install. Use the same ISO:

```bash
bash wine/install-apps.sh /path/to/Win7.iso
```

Notepad, WordPad and Paint get launchers. The On-Screen Keyboard is installed
without a launcher because it does not start under Wine 11.

Pitfall: save and open dialogs use the real home folders. The installer links
the prefix folders to `~/Documents` and `~/Pictures`.

## 9. Re-runs and single steps

The installer is safe to run again. Completed steps skip themselves.

```bash
./install.sh --reinstall-atp          # rebuild AeroThemePlasma
./install.sh --reinstall-gtk          # reinstall the GTK theme
./install.sh --skip-games --skip-atp  # skip the slow steps
ROOT="$PWD" bash scripts/50-kde.sh    # one step
```

A single step needs `ROOT` so the script finds `lib/common.sh`. The state
directory and the backups are the same as for a full run.

## 10. Uninstall

```bash
./uninstall.sh          # asks for confirmation
./uninstall.sh --yes    # no prompt
./uninstall.sh --purge  # also remove ~/.local/share/win7-aero
```

From the AeroThemePlasma session the uninstaller removes the shell and then
restarts the desktop with the stock Plasma shell. Log out and back in when it
ends.

When the boot layer is installed, the uninstaller removes the Plymouth theme,
the GRUB theme and the GRUB EFI entry, restores the previous boot files, and
puts the original EFI order back (rEFInd first). It also removes the
performance and Switch Theme desktop icons.

## 11. Pitfall summary

| Symptom | Cause | Fix |
|---|---|---|
| "`This installer targets Arch Linux`" | Not Arch | Use Arch, or `--force` if you know the dependencies |
| "`At least ... free space`" | Disk on `/` or the home filesystem | Free space, or move `XDG_DATA_HOME` |
| ISO download fails or hash mismatch | Network or a modified image | Delete `~/.local/share/win7-aero/cache/win7-ultimate-x64.iso` and retry |
| A re-run downloads the ISO again | The first run deleted it | Use `--keep-iso` |
| Look-and-feel or Kvantum warning | No running session | Log in, run `ROOT="$PWD" bash scripts/50-kde.sh` |
| System Settings is dark with rough text | `QT_QPA_PLATFORMTHEME=qt6ct` | Log out and in, or remove the export from `.zshrc` |
| Windows key does nothing | The shortcut helper did not run | Run `"$HOME/.local/bin/win7-shortcuts"` |
| Login screen shows "Library import requires a version" | You started the Qt5 greeter by hand | Use `sddm-greeter-qt6 --test-mode` |
| Recycle Bin icon does not open | No systemd user units | Re-run `scripts/55-desktop-trash.sh` after login |
| Games exit after two seconds | Missing GStreamer codec | Install `gst-plugins-ugly gst-plugins-bad`, re-run the games step |
| GTK2 check fails | GTK step ran before KDE | Re-run `scripts/47-gtk.sh` after login |
| GTK titlebar or content shows the wallpaper | `aero-csd.css` is glass; iNiR left a GTK3 override | Run `scripts/47-gtk.sh`, then restart the app |
| Paint saves cannot be found | The prefix folder was not linked | Re-run `bash wine/install-apps.sh <iso>` |
| GRUB does not start | The firmware still starts rEFInd | Choose GRUB in the firmware boot menu, or check `sudo efibootmgr` |
| Plymouth shows the text splash | The theme is not in the initramfs | `sudo plymouth-set-default-theme PlymouthVista`, then `sudo mkinitcpio -P` |
| GRUB rescue prompt | A broken `grub.cfg` | Boot rEFInd, restore the boot files from the oldest backup, then run `sudo grub-mkconfig -o /boot/grub/grub.cfg` |
| Power icon does nothing | `power-profiles-daemon` is missing or stopped | `sudo pacman -S power-profiles-daemon`, then `systemctl status power-profiles-daemon` |
| Theme switch does nothing | No Plasma session, or `plasma-apply-*` is missing | Run it from the Plasma session; check `command -v plasma-apply-colorscheme` |
| GRUB shows "Windows 7 Linux" or extra kernels | A kernel update regenerated `grub.cfg` | `sudo /usr/local/bin/win7-grub-postprocess`, or re-run `./install.sh --boot` |
| Dark wallpaper is missing | The Harmony render was not created | Run `ROOT="$PWD" bash scripts/80-wallpaper.sh`, then toggle again |

## 12. Next

- [DEBUGGING.md](DEBUGGING.md) - logs, probes, single steps, recovery
- [STATE.md](STATE.md) - where every setting lives
- [TROUBLESHOOTING.md](TROUBLESHOOTING.md) - the longer symptom catalogue
- [AGENTS.md](../AGENTS.md) - instructions for AI agents

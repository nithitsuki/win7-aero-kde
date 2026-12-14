# AGENTS.md

Instructions for AI agents that install, verify or modify this project. The
project converts an Arch + KDE Plasma 6.8 Wayland desktop into a Windows 7
desktop. It is not a theme pack: numbered scripts install each layer and
record what they change.

## Read first

1. `README.md` for the overview.
2. `docs/INSTALL-LINEAR.md` for the step order and the pitfalls.
3. `docs/DEBUGGING.md` for the logs and probes.
4. `docs/STATE.md` for the files each layer writes.

## Hard rules

- Run the installer as the **desktop user**, never with `sudo`. The scripts
  call sudo for the steps that need root.
- Run it from a terminal **inside the Plasma session**, not from SSH, a TTY or
  a background service. Otherwise the live KDE steps fail and the desktop only
  changes at the next login. If you must run it without a session, copy the
  environment from the running plasmashell first (see DEBUGGING.md).
- Never push. Work on a branch. Commit only after the verification gates pass.
- Never delete or overwrite user data. The installer backs up every file it
  changes under `~/.local/share/win7-aero/backups`. Use `backup_file` for new
  steps.
- Do not remove packages that other software needs. The uninstaller restores
  `libplasma` and leaves the dependency packages in place.
- Do not edit the files in `~/.local/share/win7-aero/src/aerothemeplasma` to
  fix a bug. Fix this repository or report the issue upstream.
- Do not hardcode a moving upstream commit. The branch pins are warnings, not
  locks.
- Change the boot loader only with `scripts/84-boot.sh` and `--boot`. Keep
  `/efi/EFI/refind` and the rEFInd EFI entry; they are the fallback. Do not
  delete another OS's EFI directory.
- Do not draw boot logos or themes. The boot assets are vendored upstream
  themes; see `assets/plymouth/plymouthvista/SOURCE.md` and
  `assets/grub/windows-boot-manager/SOURCE.md`.

## Preconditions

```bash
grep -E '^(ID|BUILD_ID)=' /etc/os-release   # ID=arch
plasmashell --version                        # 6.8.x
echo "$XDG_SESSION_TYPE"                     # wayland
sudo -n true && echo "sudo ok"
df -h / "$HOME"                              # 5 GB on /, 8 GB on home
qdbus6 org.kde.KWin /KWin >/dev/null && echo "session ok"
```

Stop if a check fails. Do not use `--force` on another distribution.

## Install

```bash
cd /path/to/win7-aero-kde
./install.sh --dry-run     # 18 lines, no changes (19 with --boot)
./install.sh               # 20 to 40 minutes on the first run
./install.sh --boot        # optional: PlymouthVista, GRUB and the boot menu
```

Expected final line: **Setup complete.** with exit code 0.

The long steps are the AeroThemePlasma build (15 to 30 minutes), the ISO
download (3.3 GB) and the games. Do not interrupt the build.

## Verification gates

All of these must pass before you report success.

1. `./install.sh --verify-only` exits 0 and prints **All checks passed**.
2. Run the layer probes:

```bash
qdbus6 org.kde.KWin /KWin supportInformation | grep -A2 -i decoration   # org.smod.smod
qdbus6 --literal org.kde.kglobalaccel /component/plasmashell \
  org.kde.kglobalaccel.Component.allShortcutInfos | tr ']' ']\n' \
  | grep 'activate application launcher'                              # active Alt+F1
test -f ~/.config/plasma-workspace/env/50-win7-aero.sh                 # platform theme
ls -l ~/.win7games-proton/pfx/drive_c/users/*/Pictures                 # symlink
efibootmgr | sed -n 's/^BootOrder: //p'                                # GRUB first (boot layer)
grub-script-check /boot/grub/grub.cfg                                 # syntax ok (boot layer)
```

3. Desktop tools:

```bash
test -x ~/.local/bin/win7-perf
test -x ~/.local/bin/win7-theme-toggle
ls ~/Desktop/"Ultra Low Performance.desktop" ~/Desktop/"Switch Theme.desktop"
```

4. Manual probes after the first login:

| Probe | Expected |
|---|---|
| Windows key | SevenStart opens |
| Win+E | Dolphin opens |
| Win+Left | The window snaps |
| Alt+Tab | Thumbnail switcher |
| Win+Tab | Flip3D |
| Recycle Bin | Trash opens |
| `cmd` | The Windows 7 prompt |
| `linver` | About Windows |
| `pkexec /bin/true` | The UAC prompt |
| System Settings | Light sidebar, Segoe UI, smooth text |
| Ultra Low Performance icon | `powerprofilesctl get` prints `power-saver` |
| Performance icon | `powerprofilesctl get` prints `performance` |
| Switch Theme icon | KDE, GTK, Kvantum and wallpaper switch; click again to return |
| `sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-theme-mod` | The Windows 7 login screen |

The Qt5 greeter rejects the theme. Use the Qt6 binary for a preview.

## Pitfalls that bite agents

| Pitfall | Detection | Fix |
|---|---|---|
| Installer run as root | `id -u` is 0 | Run as the desktop user |
| Run without a session | `qdbus6 org.kde.KWin` fails, log says lookandfeel failed | Log in, run `ROOT="$PWD" bash scripts/50-kde.sh` |
| `QT_QPA_PLATFORMTHEME=qt6ct` | `echo $QT_QPA_PLATFORMTHEME` | The installer writes the env file. Log out and in. A `.zshrc` export still affects terminals |
| Dark System Settings | Sidebar white? | Check the env file and the effective platform theme |
| Meta does nothing | Shortcut probe | `"$HOME/.local/bin/win7-shortcuts"` |
| KGlobalAccel D-Bus call does nothing | No change in `allShortcutInfos` | Four-field action id and flags 4 (`NoAutoloading`) |
| `kdedefaults` overrides a config | `kreadconfig6` differs from the file | Edit `~/.config/kdedefaults` or re-apply the look-and-feel |
| Dark GTK theme | `gsettings get org.gnome.desktop.interface gtk-theme` | Run `scripts/47-gtk.sh` after KDE |
| GTK window is transparent | `grep aero-csd` or `~/.config/gtk-3.0/gtk.css` exists | Run `scripts/47-gtk.sh`; it selects basic-csd and removes the override |
| ISO hash mismatch | Log says SHA1 mismatch | Delete the cached ISO |
| Re-run downloads the ISO | Cache empty after a run | Use `--keep-iso` |
| Games exit in two seconds | `gst-inspect-1.0 asfdemux` | Install `gst-plugins-ugly gst-plugins-bad` |
| Paint saves not in `~/Pictures` | Folder is not a symlink | Re-run `wine/install-apps.sh` |
| Wine process will not die | `kill -9` leaves it | Use `"$PROTON/files/bin/wineserver" -k` |
| `winepath` missing | `files/bin/winepath` does not exist | Use `wine winepath -w` |
| WordPad Font group empty | Ribbon combo empty | Wine limit. Native RichEdit DLLs do not fix it |
| OSK does not start | "Could not start On-Screen Keyboard" | Wine limit. No launcher is installed |
| Uninstall leaves a black desktop | `starting invalid corona` | Run from the AeroThemePlasma session. The uninstaller restarts the stock shell |
| Boot step runs by accident | `/etc/default/grub` has `GRUB_DISTRIBUTOR="Windows 7"` | Only run `84-boot.sh` with `WIN7_BOOT=1` |
| GRUB rescue prompt | `grub-script-check` fails or a theme file is missing | Boot rEFInd, restore the boot files, run `grub-mkconfig` |
| Plymouth shows the text splash | `lsinitcpio` has no `PlymouthVista` | Select the theme and run `mkinitcpio -P` |
| `boot.manifest` is lost on a re-run | Uninstall leaves `/boot/grub` or the EFI order | Keep the `boot-grub-created` marker; the manifest is regenerated |
| Boot menu text is wrong | `10_linux` uses `GRUB_DISTRIBUTOR` | `win7-grub-postprocess` renames the running-kernel entry; the pacman hook repeats it |
| Extra kernel entry in GRUB | A kernel update regenerated `grub.cfg` | Run `/usr/local/bin/win7-grub-postprocess`; check `99-win7-grub.hook` |
| Power icons do nothing | `power-profiles-daemon` is missing | Install it; the icons call `powerprofilesctl` |
| Switch Theme does nothing | No Plasma session or `plasma-apply-*` missing | Run from Plasma; check the commands exist |

## Change a layer

Edit the script that owns the layer, then run only that step:

```bash
cd /path/to/win7-aero-kde
ROOT="$PWD" bash scripts/50-kde.sh
ROOT="$PWD" REINSTALL_GTK=1 bash scripts/47-gtk.sh
ROOT="$PWD" WIN7_BOOT=1 bash scripts/84-boot.sh
ROOT="$PWD" bash scripts/85-desktop-extras.sh
```

The owner map is in `docs/STATE.md`. Keep every step idempotent and back up
what you change with `backup_file` or `backup_root_file`.

## Test protocol for changes

1. Back up the current user config (the installer also does this).
2. Run the changed step, then `./install.sh --verify-only`.
3. Test the manual probes for the changed layer.
4. Test `./uninstall.sh --yes` and confirm that the layer is gone.
5. Reinstall to leave the machine in the requested state, or restore it.
6. Remove your test files. Keep the state directory when the user may want a
   reinstall.

## Definition of done

- `./install.sh --verify-only` exits 0.
- The changed layer works after a fresh login.
- `uninstall.sh` reverses it.
- `docs/TESTING.md` records any new pitfall and fix.
- If the boot layer changed, `--verify-only` still passes and the EFI order
  still lists rEFInd after GRUB.
- The commit is on a branch and is not pushed.

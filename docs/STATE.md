# State and configuration map

This page lists every file the installer writes, the script that owns it, and
how the uninstaller reverses it. Use it when you need to change one layer by
hand or explain a setting that does not match a config file.

## State directory

Default `~/.local/share/win7-aero` (`XDG_DATA_HOME`).

| Entry | Contents | Removed by | Notes |
|---|---|---|---|
| `install.log` | Full output of every run | `--purge` | Append, not truncated |
| `backups/<ts>/` | Pre-install copies, in filesystem layout | `--purge` | One directory per run, oldest copy wins |
| `cache/` | ISO and WIM work tree | `--purge` | Deleted by the asset step unless `--keep-iso` |
| `extracted/` | Sounds, cursors, icons, games, gadget art, wallpaper source | `--purge` | Reused by a re-run |
| `manifests/` | Installer records | `--purge` | See below |
| `src/` | AeroThemePlasma, gadgets, GTK theme, AUR checkout | `--purge` | Kept for a faster rebuild |
| `wallpapers/` | Harmony source and rendered image | `--purge` | Used by the autostart entry |

The desktop helpers keep their current state in
`~/.local/state/win7-aero/{theme,perf}` (`XDG_STATE_HOME`).

Manifests:

| File | Meaning |
|---|---|
| `created-paths.txt` | Paths that did not exist before the install. Uninstall removes them |
| `aeroshell-gadgets.manifest` | Files installed by the gadget build |
| `lnf.manifest` | Look-and-feel package before the install |
| `gtk-previous-theme.txt` | GSettings GTK theme before the install |
| `gtk-config.recorded` | The GTK step ran and recorded a backup |
| `capslock.manifest` | The installer added `ctrl:nocaps` |
| `backup-epoch` | The start of the current backup cycle |
| `desktop-extras.manifest` | Desktop icons and helpers installed by step 85 |
| `boot.manifest` | Plymouth and GRUB paths, EFI order before and after, GRUB entry |
| `boot-grub-created` | `/boot/grub` did not exist before the boot step |
| `efi-boot-before.txt` | `efibootmgr` output before GRUB was installed |

## Configuration map

| Layer | Path | Content | Script | Uninstall |
|---|---|---|---|---|
| Keyboard | `~/.config/kxkbrc` | `Options=ctrl:nocaps`, `ResetOldOptions`, `Use` | 20 | Restore, or remove if created |
| Global KDE | `~/.config/kdeglobals` | Fonts, `[Icons] Theme`, `[KDE] widgetStyle`, sound theme, Xft keys | 50 | Restore oldest backup |
| Look-and-feel defaults | `~/.config/kdedefaults/` | `package`, `kdeglobals`, `kwinrc`, `plasmarc`, `ksplashrc`, `kcminputrc` | 50 (LNF) | Restore, or apply the previous package |
| Window manager | `~/.config/kwinrc` | Decoration, effects, switcher layout, scripts | 50 | Restore |
| Plasma style | `~/.config/plasmarc` | `[Theme] name=Seven-Black` | 50 | Restore |
| Plasma shell | `~/.config/plasmashellrc` | Panel thickness and shell id | 50 | Restore |
| Cursor | `~/.config/kcminputrc` | `[Mouse] cursorTheme=aero-drop` | 50 | Restore |
| Splash | `~/.config/ksplashrc` | `Theme=authui7` | 50 | Restore |
| Shortcuts (file) | `~/.config/kglobalshortcutsrc` | Active and default keys | 72 | Restore |
| Shortcuts (live) | `kwin_wayland` KGlobalAccel | Live registry, rewritten to the file | 72 | Log out and in |
| Desktop | `~/.config/plasma-org.kde.plasma.desktop-appletsrc` | Folder View URL, applets | 55 | Restore |
| Desktop folders | `~/.config/user-dirs.dirs` | `XDG_DESKTOP_DIR` | 55 | Restore |
| MIME | `~/.config/mimeapps.list` | `x-scheme-handler/file` entries | 55 | Restore |
| Kvantum | `~/.config/Kvantum/kvantum.kvconfig` | `theme=Windows7Aero` | 50 | Restore |
| GTK3 and GTK4 | `~/.themes/Windows-7-Better`, `~/.config/gtk-3.0/settings.ini`, `~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-4.0/` | Theme, font, cursor, opaque CSD, `win7-csd-opaque` window/headerbar rule; a foreign GTK3 override is backed up and removed | 47 | Restore |
| GTK2 | `~/.gtkrc-2.0` | Theme and font | 47 | Restore |
| GSettings | `org.gnome.desktop.interface` | GTK theme, font, icon, cursor | 47 | Set previous value |
| SDDM theme | `/etc/sddm.conf.d/kde_settings.conf` | Theme, cursor, font | 60 | Remove if created, else restore |
| SDDM last session | `/var/lib/sddm/state.conf` | User and session | 60 | Remove if it selects the removed session |
| Recycle Bin | `~/Desktop/Recycle Bin.desktop` | `Type=Link`, `URL=trash:/` | 55 | Remove when marked |
| Recycle Bin updater | `~/.local/bin/win7-recycle-bin` | Icon state writer | 55 | Remove |
| Recycle Bin units | `~/.config/systemd/user/win7-recycle-bin.{service,path}` | Path unit on the Trash | 55 | Disable and remove |
| Command Prompt | `~/.local/bin/cmd`, `win7-cmd-shell`, `~/.config/win7-cmd/bashrc`, Konsole scheme, `.desktop`, icon | Launcher and shell | 70 | Remove |
| Shortcuts | `~/.local/bin/win7-shortcuts`, `~/.local/share/applications/win7-{run,task-manager,system-properties}.desktop`, `~/.config/autostart/win7-shortcuts.desktop` | Meta helper and launchers | 72 | Remove |
| Session environment | `~/.config/plasma-workspace/env/50-win7-aero.sh` | `QT_QPA_PLATFORMTHEME=kde` | 50 | Remove |
| GRUB defaults | `/etc/default/grub` | Timeout, `Windows 7` label, theme, quiet splash, GFX modes | 84 | Restore |
| GRUB custom entries | `/etc/grub.d/40_custom` | Windows 10 and the other Arch roots; existing entries (for example SystemRescue) are preserved | 84 | Restore |
| GRUB theme | `/boot/grub/themes/windows-boot-manager/` | Windows Boot Manager theme | 84 | Remove if created |
| Plymouth theme | `/usr/share/plymouth/themes/PlymouthVista/` | Windows 7 boot and shutdown screens | 84 | Remove |
| Plymouth default | `/etc/plymouth/plymouthd.conf` | `Theme=PlymouthVista` | 84 | Restore |
| initramfs hooks | `/etc/mkinitcpio.conf` | `plymouth` after `systemd` | 84 | Restore and rebuild |
| Lucida Console AA | `/etc/fonts/conf.d/10-lucon_disable_anti_aliasing.conf` | Antialiasing off for Lucida Console | 84 | Remove |
| EFI boot order | Firmware NVRAM | GRUB first, rEFInd second | 84 | Remove the GRUB entry, restore the order |
| GRUB postprocess | `/usr/local/bin/win7-grub-postprocess`, `/etc/pacman.d/hooks/99-win7-grub.hook` | Keeps the running kernel as "Windows 7" after updates | 84 | Remove |
| Performance profiles | `~/.local/bin/win7-perf`, `~/.local/state/win7-aero/perf` | `power-profiles-daemon` mode | 85 | Remove helper; state stays until `--purge` |
| Theme switch | `~/.local/bin/win7-theme-toggle`, `~/.local/state/win7-aero/theme` | Light or dark | 85 | Remove helper; state stays until `--purge` |
| Theme environment | `~/.config/environment.d/51-win7-theme.conf`, `~/.config/plasma-workspace/env/51-win7-theme.sh` | `GTK_THEME`, `COLORFGBG` | 85 | Remove |
| Desktop tools | `~/Desktop/{Ultra Low Performance,Medium Performance,Performance,Switch Theme}.desktop` | Launchers for the profiles and theme switch | 85 | Remove when marked |
| Wallpaper | `~/.config/autostart/atp-wallpaper.desktop`, `plasma-org.kde...appletsrc` `Image=` | Image path | 80 | Remove autostart, config restored |
| Fonts | `/usr/share/fonts/win7` | Windows fonts | 30 | Remove |
| Sounds (ISO) | `~/.local/share/sounds/Windows 7 Original` | WAVs and theme index | 30 | Remove |
| Sounds (ATP) | `/usr/share/sounds/Windows 7*` | ATP sound schemes | 40 | ATP uninstaller and manifests |
| System theme | ATP paths (look-and-feel, shell, Plasma style, layout template, SMOD, SDDM theme, Kvantum skin, icons) | Theme files | 40 | ATP uninstaller plus its install manifests |
| LinVer | Package `linver` | `winver` clone | 48 | `pacman -R` |
| Games | `~/.win7games-proton/pfx`, `~/.local/bin/win7games-run`, launchers, icons | Games and launchers | 49 | Launchers removed, prefix and saves kept |
| Applications | Prefix `Program Files/Windows 7 Apps`, launchers, icons | Notepad, WordPad, Paint | `wine/` | Files and launchers removed, prefix kept |
| Packages | pacman | Plasma, Qt, GStreamer, tools | 10 | Not removed |

## Effective settings

Some layers override others. Check the effective source before you edit a
file:

1. `~/.config/kdedefaults` is a **defaults** layer. A key read from
   `kdeglobals` can come from this layer when `kdeglobals` has no value.
   The icon theme, Plasma style and widget style are normally here.
2. The KDE colour scheme is applied to `kdeglobals` and read by applications
   through KColorScheme. The `[Colors:Header]` group is used by Kirigami side
   bars, such as System Settings.
3. Global shortcuts live in `kwin_wayland` while the session runs. The file
   `kglobalshortcutsrc` can be behind the live state. The panel
   **System Settings > Shortcuts** page shows the live state.
4. GTK applications read `settings.ini` and `~/.gtkrc-2.0`. GNOME-style
   applications read GSettings first. Plasma's GTK synchroniser writes all of
   them when the icon or font settings change.
5. SDDM reads `/etc/sddm.conf.d`. The greeter binary comes from the theme
   metadata: `QtVersion=6` selects `sddm-greeter-qt6`.
6. Wine reads its own registry inside the prefix. The Linux home folders are
   symlinked into the prefix for `Pictures`, `Documents` and the other user
   folders.

## Ownership

| Owner | Paths |
|---|---|
| Your user | `~/.config`, `~/.local`, `~/Desktop`, the state directory, the Wine prefix |
| root | `/usr/share` theme files, `/usr/share/fonts/win7`, `/etc/sddm.conf.d`, `/var/lib/sddm`, the patched `libplasma` |
| root | `/boot/grub`, `/etc/default/grub`, `/etc/grub.d`, `/etc/mkinitcpio.conf`, `/etc/plymouth`, `/usr/share/plymouth`, the EFI system partition and the firmware boot order |

## What uninstall restores

Restored or removed:

- The KDE, GTK, Kvantum, SDDM and desktop files that were backed up.
- `kdedefaults`, or the previous look-and-feel package.
- Files the installer created, from `created-paths.txt`.
- The Caps Lock mapping and the shortcut helper.
- The theme files from ATP's install manifests.
- The boot layer: the Plymouth theme and hook, the GRUB theme and entries,
  the GRUB postprocess hook, and the previous EFI boot order (rEFInd first).
- The performance and Switch Theme desktop icons and their helpers.

Kept:

- The state directory, unless you use `--purge`.
- The Wine prefix and the saved games.
- The packages the dependency step installed.
- Everything in your home folder that the installer did not touch.

The restore uses the **oldest** backup of each path, which is the state before
the first install. Changes that you made to those files after the install are
replaced.

## Find the owner script

| Change | Script |
|---|---|
| Packages, build tools | `scripts/10-deps.sh` |
| ISO assets, fonts, sounds, icons | `scripts/30-assets.sh` |
| AeroThemePlasma build | `scripts/40-atp.sh` |
| Desktop gadgets | `scripts/45-gadgets.sh` |
| Sidebar gadgets | `scripts/46-sidebar-gadgets.sh` |
| GTK theme | `scripts/47-gtk.sh` |
| LinVer | `scripts/48-linver.sh` |
| Games | `scripts/49-games.sh` |
| KDE theme, fonts, effects, env file | `scripts/50-kde.sh` |
| Recycle Bin | `scripts/55-desktop-trash.sh` |
| SDDM | `scripts/60-sddm.sh` |
| Command Prompt | `scripts/70-konsole.sh` |
| Shortcuts | `scripts/72-shortcuts.sh` |
| Wallpaper | `scripts/80-wallpaper.sh` |
| Boot menu and splash (opt-in) | `scripts/84-boot.sh` |
| Performance and theme desktop tools | `scripts/85-desktop-extras.sh` |
| Verify | `scripts/90-verify.sh` |
| Windows applications | `wine/install-apps.sh` |

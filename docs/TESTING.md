# Testing

This document records the end-to-end test of this project. It shows the test
rig, the layers that were exercised, the defects that were found and corrected,
and the known limits.

## Test rig

| Item | Value |
|---|---|
| Distribution | Arch Linux (rolling) |
| Plasma | 6.8.3 |
| KDE Frameworks | 6.32.0 |
| Qt | 6.12.1 |
| KWin | 6.8.3, Wayland |
| SDDM | 0.21.0, Qt6 greeter |
| Konsole | 26.08.3 |
| Monitor | 2560×1440 at 1.5 scale (logical 1707×960) |
| GPU | AMD Navi 23 |
| Date | 2026-11-29 |

The test ran on physical hardware. The desktop was the reference machine, not a
virtual machine.

## Test flow

1. Run `./install.sh` from a clean checkout.
2. Log out.
3. Log in to the **AeroThemePlasma** session.
4. Complete the first-run wizard.
5. Examine each layer in the table below.
6. Run `./install.sh --verify-only`.
7. Run `./install.sh` again on the converted desktop.
8. Run `./uninstall.sh`.
9. Log out and log in to the previous Plasma session.

## Layers exercised

| Layer | Check | Result |
|---|---|---|
| Installer | Full run, exit code, log | Pass after the fixes below |
| Login screen | SDDM theme, preselected session, user tile | Pass |
| Session | SevenStart, SevenTasks, SMOD frame, Aero Glass blur | Pass |
| Start menu | Windows key, search, All Programs, shutdown menu | Pass |
| Taskbar | Pinned tasks, running tasks, tray, clock | Pass |
| Task switcher | Alt+Tab thumbnail switcher, Win+Tab Flip3D | Pass |
| Window keys | Win+E, Win+I, Win+D, Win+L, Win+R, Win+Pause, Ctrl+Shift+Esc, Win+Up/Down, Win+Left/Right | Pass after the fixes below |
| Aero Snap | Drag and keyboard snap to the left and right half | Pass |
| Desktop gadgets | Clock, CPU, Notes, RSS, Slideshow | Pass |
| Sidebar gadgets | Picture Puzzle, Calendar, Currency | Pass after the fixes below |
| Recycle Bin | Icon, trash window, empty and full icon, path unit | Pass |
| Command Prompt | Banner, prompt, paths, aliases, palette, title | Pass |
| `winver` | LinVer dialog | Pass |
| UAC | AeroShell polkit agent on `pkexec` | Pass |
| GTK | GTK2, GTK3 and GTK4 theme and font | Pass after the fixes below |
| Games | Solitaire from the ISO under Proton | Pass after the fixes below |
| Windows applications | Notepad, WordPad, Paint, On-Screen Keyboard from the ISO | Pass except the On-Screen Keyboard |
| Sounds | Windows 7 scheme selected, WAV assets present | Pass |
| Wallpaper | Harmony at the native monitor mode | Pass |
| Verify | `./install.sh --verify-only` | Exit 0, all checks passed |
| Re-run | Second full run on the converted desktop | Pass |
| Uninstall | Files, packages, configs and login screen restored | Pass after the fixes below |

## Defects found and corrected

### The installer exited with code 1

**Symptom:** `install.sh` stopped after the verification step with
`FAIL: GTK2 theme selected`. GTK applications also used the old font.

**Cause:** `47-gtk.sh` ran before `50-kde.sh`. The look-and-feel step changed
the icon theme, cursor and font. Plasma's GTK synchronizer then rewrote
`~/.gtkrc-2.0` and the GTK `settings.ini` files. The GTK theme name changed
back to the old value and the font stayed at the old family.

**Fix:** The GTK step now runs after the KDE step. It also sets the GSettings
theme, icon theme, cursor theme and font. GNOME and GTK4 applications read
those keys first. The step follows the KDE font, so GTK windows use Segoe UI.

### The Windows key did not open SevenStart

**Symptom:** A press of the Windows key did nothing. Alt+F1 opened the stock
launcher.

**Cause:** The stock `activate application launcher` action owned Meta inside
KGlobalAccel. In Plasma 6.8 KGlobalAccel runs in `kwin_wayland` and rewrites
`kglobalshortcutsrc` from memory. A config write lost this race at each login.

**Fix:** `assets/win7-shortcuts` moves the stock action to Alt+F1 through the
KGlobalAccel D-Bus interface. The call needs a four-field action ID and the
`NoAutoloading` flag. The helper then binds Meta to the SevenStart widget.

### The Windows 7 games exited immediately

**Symptom:** Solitaire, FreeCell and the other games opened no window.
Wine returned code 1 after two seconds.

**Cause:** The retail games play an ASF intro movie. Wine uses GStreamer for
this movie. The `asfdemux` element is in `gst-plugins-ugly`, and the
dependency list did not install it. Wine stopped when the decoder was missing.

**Fix:** `10-deps.sh` now installs `gst-plugins-ugly` and
`gst-plugins-bad`. The games start after this change.

### A second run stopped at the login screen step

**Symptom:** `cp: cannot open /etc/sddm.conf.d/kde_settings.conf for reading:
Permission denied`. The installer stopped.

**Cause:** `kwriteconfig6` writes the SDDM config as root with mode 0600. The
backup helper copied the directory as the user.

**Fix:** A new `backup_root_file` helper copies root-only paths through sudo.

### Uninstall left the desktop in a broken state

**Symptom:** After `uninstall.sh`, Plasma kept the Windows 7 icons, the
Seven-Black style, the SMOD frame and the Kvantum widget style. The login
screen still selected the removed SDDM theme. The Caps Lock mapping and some
desktop files stayed.

**Cause:** The look-and-feel step writes a second config layer in
`~/.config/kdedefaults`. That layer is not in `kdeglobals`. The uninstaller
restored only one backup directory and did not know which files the installer
created.

**Fix:** The installer backs up `kdedefaults` and the Kvantum config. It
records each path that did not exist before the install. The uninstaller now
restores each path from its own oldest backup, removes the recorded paths,
removes the SDDM file when the installer created it, and applies the previous
look-and-feel when no backup exists.

Three more defects appeared in the uninstall test:

- AeroThemePlasma's own uninstaller calls `ninja uninstall` for some
  components. Those build trees have no `uninstall` target, so the shell, the
  look-and-feel, the Plasma style, the SDDM theme and Kvantum stayed behind.
  The uninstaller now removes the files from the install manifests that ATP
  saves, handles manifest entries that are directories, and removes the empty
  theme directories.
- The SDDM last-session record still selected the removed session. The
  uninstaller now drops a record that points at `aerothemeplasma.desktop`.
- The running session cannot restart plasmashell after its shell package is
  deleted (`starting invalid corona`). The uninstaller now switches the user
  manager to the stock shell and restarts the desktop.

### Qt applications used the qt6ct platform theme

**Symptom:** System Settings had a dark sidebar under a light content area, and
its text looked rough. The rest of the desktop was correct.

**Cause:** the machine exported `QT_QPA_PLATFORMTHEME=qt6ct` for its previous
desktop theme. That platform theme replaces the KDE palette and font settings
in Qt applications, so the KDE colour scheme and the Xft anti-aliasing settings
never reached them.

**Fix:** the KDE step writes `~/.config/plasma-workspace/env/50-win7-aero.sh`
with `export QT_QPA_PLATFORMTHEME=kde`. Plasma sources this file at login and
Qt applications then use the KDE colours and fonts. The uninstaller removes the
file.

### Windows applications

The optional Wine layer was installed from the same ISO and each program was
opened:

- **Notepad** works. It now uses Lucida Console 10, the Windows 7 default.
- **WordPad** works with its native ribbon. The Font group is empty, which is a
  Wine limitation.
- **Paint** works with its native ribbon. The Text tool defect in the
  documentation was not re-tested.
- **On-Screen Keyboard** starts its native DirectUI libraries and then reports
  **Could not start On-Screen Keyboard**. The launcher was removed. The files
  stay in the prefix.

The Wine steps now map Tahoma to Segoe UI for menus and dialogs, set the
Notepad default font, and set the Wine DPI from the session scale. Before this,
the applications rendered at 96 DPI on a 1.5x desktop, so their text was small
and aliased.

### Paint saved into the Wine prefix

**Symptom:** Paint saved a picture successfully, but the file did not appear in
`~/Pictures`.

**Cause:** Wine creates `Pictures`, `Documents` and the other user folders in
the prefix. The installer linked them to the real folders only when the prefix
folder was empty. The prefix already had a `Pictures` folder, so the step
skipped it and the Save As dialog wrote there.

**Fix:** The installer now moves the contents of each prefix folder into the
real home folder, removes entries that collide or are empty, and replaces the
folder with a symlink. Paint saves to `~/Pictures` and reopens the file.

The launcher also called `files/bin/winepath`, which Proton does not ship, so
a path passed from Dolphin stayed in Unix form. It now uses Wine's builtin
`winepath`.

### WordPad's Font group

The Font group stays empty. WordPad creates its font dialog and the ribbon font
control through the RichEdit OLE class
`{d3e34b21-9d75-101a-8c3d-00aa001a1652}`, which Wine's builtin `riched20`
and `msftedit` do not register.

The Windows 7 DLLs from the ISO were tried. `msftedit`, `riched20`,
`riched32`, `msls31` and `oleacc` were copied to the prefix and forced to
native, and the class was registered by hand and with `regsvr32`. That removed
the crashes (`LssbFDonePresSubline`, then
`CreateStdAccessibleProxyW`), but the Font group stayed empty. The cause is
the ribbon font control itself, not only the missing DLLs. The native DLLs were
reverted to the tested Wine defaults.

The default font and the document text render correctly, so this stays a Wine
limit.

### Smaller corrections

- `00-preflight.sh` now checks free space on the state directory, not only on
  `/`.
- `30-assets.sh` verifies the extracted WIM file. 7-Zip returns zero when no
  member matches.
- `49-games.sh` rejects an empty Proton path. It no longer skips the Windows 7
  prefix when no display is present.
- `80-wallpaper.sh` uses the largest active output on a multimonitor desktop.
- `get.sh` finds its own checkout, not the current directory.
- The graphical installer keeps the sudo timestamp active and forwards the
  options that are given with `--gui`.
- The calendar picked today with a clipped page image. It now paints the blue
  pill of the original gadget.
- The calendar settings dialog did not save its three settings. It now exposes
  them as `cfg_*` properties.
- The currency rows used a 54-pixel pitch and the art uses 55 pixels.
- `./install.sh --verify-only` no longer asks for install disk space or for
  sudo at the SDDM checks.
- The uninstaller removed `ctrl:nocaps` only when no backup existed. It now
  records that the installer added the option, which also covers a re-run
  whose backup already contains it.
- `backup_file` keeps the first copy of each path, and uninstall reads the
  oldest backup. A second run can no longer make the uninstaller restore the
  converted configuration.
- The Caps Lock revert used a pipeline that returns 1 when every option is
  removed. The script stopped there under `pipefail`. It now handles the
  empty result.

### Boot menu and splash

The boot layer was tested in two stages.

**QEMU, GRUB.** A standalone GRUB EFI image with the vendored
`windows-boot-manager` theme was booted under OVMF at 1280x720. That mode is
16:9, so it fills a 2560x1440 panel at an exact 2x scale; the theme keeps its
pixel layout. The menu
rendered the Windows Boot Manager header, the four entries, the timeout line
and the ENTER/C command-line footer. The theme loads `bg.tga`, so the
`tga` module is required. The first test failed with "theme.txt not found"
because the test configuration used `$root` without `set root=(memdisk)`; the
real configuration uses `($root)/boot/grub/...` and is correct.

**QEMU, Plymouth.** The real initramfs hook and the PlymouthVista theme were
tested with a kernel and a test initramfs without `autodetect`, on virtio-gpu.
The screen showed the real Windows 7 flag animation, the Segoe UI "Starting
Windows" text and the copyright line. Two capture problems were test-harness
issues, not theme issues:

- `console=ttyS0` makes Plymouth force the details/text splash. Use
  `plymouth.ignore-serial-consoles` when a serial console is attached.
- `-display none` with a KMS driver does not always produce a usable
  `screendump`; virtio-gpu with a VGA client did.

Plymouth warns that `label-pango.so` is missing and falls back to
`label-freetype`. The text still renders in Segoe UI because the initramfs
hook copies the font declared in `PlymouthVista.plymouth`.

**Live install.** On the test machine the boot step installed GRUB as
`Boot0004` and moved it to the front of `BootOrder`; rEFInd stayed at `0000`
in the second position. The generated menu contains exactly:

- `Windows 7` (the current CachyOS root, default)
- `Windows 10` (chainloads `bootmgfw.efi` from the Windows ESP)
- `Arch Linux (ARCH_MAIN)` (`/dev/nvme0n1p3`)
- `Arch Linux (ARCH_ALT_1)` (`/dev/nvme1n1p2`)

`grub-script-check` passes. The initramfs contains the PlymouthVista script,
its images and `Plymouth.ttf` (Segoe UI). The previous `Ubuntu` EFI entry is
stale (its root UUID does not exist) and is not added to the menu.

The first live reboot test passed: the Windows Boot Manager menu appeared and
Windows 7 booted. A later kernel update regenerated the menu and exposed the
regression described below; the postprocess hook fixes it. rEFInd remains in
the EFI order as the fallback.

Corrections made during this test:

- The first boot script scanned every ext4 and vfat partition, including the
  mounted root and ESP. `mount -o ro` then warned "would change RO state" and
  skipped those devices. Skip anything that is already mounted.
- `grub-mkconfig` writes `grub.cfg` with mode 0600. The step now changes it to
  0644 so the verification checks can read it.
- `grub-script-check` must run as root (or after the chmod), not as the user.
- The © glyph in PlymouthVista's copyright line rendered as a box in the
  initramfs. The vendored script uses the ASCII `(C)` instead.
- The PlymouthVista configuration is Windows 7 mode (`UseLegacyBootScreen=0`,
  `UseShadow=1`, `AuthuiStyle=7`), with the systemd fade helpers disabled
  (`Pref=3`) and no boot slowdown. The generated text and blur images are
  committed, so the install does not need ImageMagick.
- The theme selection and initramfs rebuild are idempotent; a second run
  skips the hook and rebuilds the image.
- The theme was designed for a small canvas. At 1920x1080 the text was tiny
  and the block sat in the top-left corner. GRUB now runs at 1280x720, which
  maps 2x to the 2560x1440 panel; the kernel and Plymouth still use the native
  mode. The menu is still top-left, as the Windows Boot Manager is.
### Desktop tools and the kernel-update GRUB regression

The performance icons were tested by running the helper directly:

- `win7-perf ultra-low` → `powerprofilesctl get` = `power-saver`
- `win7-perf medium` → `balanced`
- `win7-perf performance` → `performance`
- the original `performance` profile was restored at the end

The theme switch was tested both ways. Dark mode changed the KDE colour scheme
to `KvDark`, the Kvantum theme to `KvDark`, the GTK 3/4 preference to dark,
GSettings to `prefer-dark`, the environment to `GTK_THEME=Windows-7-Better:dark`
and `COLORFGBG=15;0`, generated `harmony-dark-2560x1440.jpg`, and updated the
wallpaper autostart. Light mode restored `Aero`, `Windows7Aero`,
`prefer-light`, the light Harmony render and `COLORFGBG=0;15`. Four desktop
icons and both helpers are present, and `--verify-only` passes.

A kernel update exposed a boot regression. The new `linux-cachyos-eac` kernel
ran `grub-mkconfig`, which reverted the title to
`Windows 7 Linux, with Linux ...` and added a second Linux entry. The old
post-processing sed also matched both entries and would have produced two
identical "Windows 7" titles. The fix:

- `win7-grub-postprocess` keeps only the entry for the running kernel
  (`/usr/lib/modules/$(uname -r)/pkgbase`), renames it to `Windows 7`, and
  removes the other kernel entries.
- `/etc/pacman.d/hooks/99-win7-grub.hook` runs it after kernel/grub updates.
- The Python matcher reads only the real `linux <kernel>` line; the previous
  regex also matched `echo 'Loading Linux ...'`, which made it choose the
  wrong kernel.
- The root scan now uses `lsblk -no UUID/LABEL` instead of `blkid`; `blkid`
  returned an empty UUID for the unmounted `ARCH_ALT_1` root, so that entry
  disappeared.
- A mounted partition is inspected at its existing mountpoint instead of
  being skipped.

The menu is back to Windows 7 (the running kernel), Windows 10, Arch Linux
(ARCH_MAIN), Arch Linux (ARCH_ALT_1), with the user's SystemRescue entries
preserved. `84-boot.sh` now copies the existing `40_custom` and only appends
missing entries, instead of overwriting user customisations.

### GTK transparency (Proton VPN)

Proton VPN 4.20 is GTK4. Its titlebar and country list showed the wallpaper
through the window. Two causes:

- `Windows-7-Better` imports `shared/aero-csd.css`, which is intentionally
  semitransparent Aero glass. The theme documents `shared/basic-csd.css` as
  the opaque alternative.
- `~/.config/gtk-3.0/gtk.css` had been written by iNiR (Tokyo Night palette)
  and overrode the Windows 7 theme for GTK3 apps.

Fix: `47-gtk.sh` now copies the theme, swaps `aero-csd.css` for
`basic-csd.css` in GTK3 and GTK4 (including `~/.config/gtk-4.0`), and backs
up/removes a foreign `~/.config/gtk-3.0/gtk.css`. `90-verify.sh` asserts that
no `aero-csd` import and no foreign GTK3 override remain. The Windows 7
colours, font, buttons and window frame are unchanged; only the client-side
decoration glass is made opaque. Restart the application to load the new CSS.

A second check showed Proton VPN's titlebar still transparent. The app forces
`gtk_interface_color_scheme=DARK` and the packaged version never adds the
`proton-app` class its own `.proton-app` stylesheet expects, so the dark CSD
glass was used. `47-gtk.sh` now appends an opaque `window.csd` and
`#main-window` rule to both `gtk.css` and `gtk-dark.css` in
`~/.config/gtk-4.0`, using the theme's `@theme_bg_color` and
`@theme_selected_bg_color`. The rule is idempotent and verified by
`win7-csd-opaque`.

## Known limits

These items come from AeroThemePlasma or from KDE. This repository does not
change them.

- SevenStart lists some applications two times. The recent list and the pinned
  list can contain the same entry.
- The System Settings sidebar is dark. The Seven-Black Plasma style paints it
  that way. The Windows 7 Control Panel is light.
- The RSS gadget shows a dark panel when no feed is configured.
- The calendar title uses the short form `Nov 26` for November 2026.
- The wallpaper is one image for all screens.

## Repeat the test

Run these commands on a test machine:

```bash
git clone https://github.com/nithitsuki/win7-aero-kde.git
cd win7-aero-kde
./install.sh
./install.sh --verify-only
./install.sh --boot
./install.sh --verify-only
./uninstall.sh
```

Use `--dry-run` to print the steps. Use `--keep-iso` to keep the Windows 7
image for a second run. After `--boot`, reboot and confirm that GRUB appears,
that Windows 7 is the default, and that rEFInd is still selectable from the
firmware boot menu.

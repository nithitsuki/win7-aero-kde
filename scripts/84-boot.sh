#!/usr/bin/env bash
# Windows 7 boot layer: Plymouth splash, quiet kernel, GRUB menu and theme.
#
# This step edits the boot loader. It is opt-in: run ./install.sh --boot, or
# set WIN7_BOOT=1. Every file it changes is backed up under $BACKUP_DIR and the
# uninstaller restores the previous boot setup from the boot manifest.
set -euo pipefail
source "$ROOT/lib/common.sh"

if [[ "${WIN7_BOOT:-0}" != 1 ]]; then
    log "Boot layer skipped (use --boot to install Plymouth, GRUB and the Windows 7 boot menu)"
    exit 0
fi

if [[ "${DRY_RUN:-0}" == 1 ]]; then
    log "DRY-RUN: would install PlymouthVista, GRUB and the Windows Boot Manager theme"
    exit 0
fi

MANIFEST="$STATE_DIR/manifests/boot.manifest"
mkdir -p "$(dirname "$MANIFEST")"
: > "$MANIFEST"

KERNEL_OPTS="quiet loglevel=3 splash"
PLYMOUTH_THEME="PlymouthVista"
PLYMOUTH_DIR="/usr/share/plymouth/themes/$PLYMOUTH_THEME"
GRUB_THEME_NAME="windows-boot-manager"
GRUB_THEME_DIR="/boot/grub/themes/$GRUB_THEME_NAME"

find_esp() {
    local d
    for d in /efi /boot/efi; do
        if [[ -d "$d/EFI" ]]; then
            printf '%s\n' "$d"
            return 0
        fi
    done
    return 1
}

ESP="$(find_esp || true)"
[[ -n "$ESP" ]] || die "No EFI system partition found at /efi or /boot/efi."
[[ -d "$ROOT/assets/plymouth/plymouthvista" ]] || die "The PlymouthVista assets are missing."
[[ -f "$ROOT/assets/grub/windows-boot-manager/theme.txt" ]] || die "The GRUB theme assets are missing."

log "Boot layer: Plymouth splash and the Windows Boot Manager menu"

# ---------------------------------------------------------------- packages

pkg_available() { pacman -Si "$1" >/dev/null 2>&1; }

install_repo_pkg() {
    local pkg="$1"
    pacman -Q "$pkg" >/dev/null 2>&1 && return 0
    pkg_available "$pkg" || return 1
    as_root pacman -S --needed --noconfirm "$pkg"
}

for pkg in grub efibootmgr; do
    install_repo_pkg "$pkg" || die "Package $pkg is not available."
done

if ! install_repo_pkg plymouth; then
    log "plymouth is not in the repositories; building it from the AUR"
    aur_dir="$STATE_DIR/src/aur-plymouth"
    if [[ ! -d "$aur_dir/.git" ]]; then
        git clone https://aur.archlinux.org/plymouth.git "$aur_dir" 2>&1 | tee -a "$LOG_FILE"
    else
        git -C "$aur_dir" pull --ff-only >/dev/null 2>&1 || warn "Could not update the Plymouth AUR checkout"
    fi
    ( cd "$aur_dir" && makepkg -si --noconfirm ) 2>&1 | tee -a "$LOG_FILE"
    pacman -Q plymouth >/dev/null 2>&1 || die "Plymouth did not install"
fi

# ---------------------------------------------------------------- plymouth

log "Installing the PlymouthVista Windows 7 boot screen"
printf 'PLYMOUTH_DIR=%s\n' "$PLYMOUTH_DIR" >> "$MANIFEST"

if [[ -d "$PLYMOUTH_DIR" ]]; then
    as_root rm -rf "$PLYMOUTH_DIR"
fi
as_root install -d -m 755 "$PLYMOUTH_DIR"
as_root cp -a "$ROOT/assets/plymouth/plymouthvista/." "$PLYMOUTH_DIR/"
[[ -f "$PLYMOUTH_DIR/$PLYMOUTH_THEME.plymouth" ]] || die "The Plymouth theme file is missing after the copy."

backup_root_file /etc/fonts/conf.d/10-lucon_disable_anti_aliasing.conf
as_root install -D -m 644 "$ROOT/assets/plymouth/plymouthvista/lucon_disable_anti_aliasing.conf" \
    /etc/fonts/conf.d/10-lucon_disable_anti_aliasing.conf
printf 'FONTCONF=/etc/fonts/conf.d/10-lucon_disable_anti_aliasing.conf\n' >> "$MANIFEST"

backup_root_file /etc/plymouth/plymouthd.conf
as_root plymouth-set-default-theme "$PLYMOUTH_THEME" >/dev/null 2>&1 \
    || die "Could not select the Plymouth theme"
grep -q "Theme=$PLYMOUTH_THEME" /etc/plymouth/plymouthd.conf \
    || die "Plymouth did not record the selected theme"

# Add the plymouth hook once, after systemd or udev, before block.
MKINITCPIO=/etc/mkinitcpio.conf
backup_root_file "$MKINITCPIO"
if ! grep -qE '^HOOKS=.*\bplymouth\b' "$MKINITCPIO"; then
    as_root python3 - "$MKINITCPIO" <<'PY'
import re
import sys

path = sys.argv[1]
text = open(path).read()
match = re.search(r'^HOOKS=\((.*)\)\s*$', text, re.M)
if not match:
    print("no HOOKS line", file=sys.stderr)
    sys.exit(1)
hooks = match.group(1).split()
if "plymouth" not in hooks:
    for anchor in ("systemd", "udev"):
        if anchor in hooks:
            hooks.insert(hooks.index(anchor) + 1, "plymouth")
            break
    else:
        hooks.insert(1, "plymouth")
text = text[:match.start(1)] + " ".join(hooks) + text[match.end(1):]
open(path, "w").write(text)
PY
    ok "Added the plymouth hook to $MKINITCPIO"
else
    ok "The plymouth hook is already present"
fi

log "Rebuilding the initramfs with Plymouth"
as_root mkinitcpio -P 2>&1 | tee -a "$LOG_FILE"
if ! as_root lsinitcpio /boot/initramfs-linux-zen.img 2>/dev/null | grep -q "$PLYMOUTH_THEME"; then
    if ! as_root lsinitcpio /boot/initramfs-linux.img 2>/dev/null | grep -q "$PLYMOUTH_THEME"; then
        die "The Plymouth theme is not in the initramfs"
    fi
fi
ok "Plymouth is in the initramfs"

printf 'PLYMOUTH=%s\n' "$PLYMOUTH_THEME" >> "$MANIFEST"

# ---------------------------------------------------------------- grub

command -v grub-mkconfig >/dev/null 2>&1 || die "grub-mkconfig is missing after the install."
command -v grub-install >/dev/null 2>&1 || die "grub-install is missing after the install."

log "Installing GRUB with the Windows Boot Manager theme"
backup_root_file /etc/default/grub /etc/grub.d/40_custom /etc/grub.d/30_uefi-firmware /boot/grub
# Keep this marker across re-runs: the manifest is regenerated, but the
# uninstaller still needs to know whether /boot/grub existed before us.
if [[ ! -e /boot/grub ]]; then
    touch "$STATE_DIR/manifests/boot-grub-created"
fi
efi_order_before="$(efibootmgr | sed -n 's/^BootOrder: *//p' | head -1)"
efibootmgr > "$STATE_DIR/manifests/efi-boot-before.txt" 2>/dev/null || true

# The firmware already lists the old loaders. Keep the custom list instead of
# letting os-prober and the CachyOS BootNext helper add duplicates.
if [[ -x /etc/grub.d/30_uefi-firmware ]]; then
    as_root chmod -x /etc/grub.d/30_uefi-firmware
    printf 'UEFI_FIRMWARE_WAS_EXEC=1\n' >> "$MANIFEST"
fi

as_root mkdir -p /etc/default
cat <<EOF | as_root tee /etc/default/grub >/dev/null
GRUB_DEFAULT=0
GRUB_TIMEOUT=5
GRUB_TIMEOUT_STYLE=menu
GRUB_DISTRIBUTOR="Windows 7"
GRUB_CMDLINE_LINUX_DEFAULT="$KERNEL_OPTS"
GRUB_CMDLINE_LINUX=""
GRUB_DISABLE_OS_PROBER=true
GRUB_DISABLE_BOOTNEXT=true
GRUB_DISABLE_SUBMENU=true
GRUB_DISABLE_RECOVERY=true
GRUB_THEME="$GRUB_THEME_DIR/theme.txt"
GRUB_GFXMODE=1280x720,1024x768,auto
GRUB_GFXPAYLOAD_LINUX=auto
GRUB_PRELOAD_MODULES="part_gpt part_msdos ext2"
EOF

as_root mkdir -p "$GRUB_THEME_DIR"
as_root cp -a "$ROOT/assets/grub/windows-boot-manager/." "$GRUB_THEME_DIR/"
printf 'GRUB_THEME_DIR=%s\n' "$GRUB_THEME_DIR" >> "$MANIFEST"

# The theme is a TGA background with TGA selection pixmaps.
as_root tee /etc/grub.d/01_win7_theme >/dev/null <<'EOF'
#!/bin/sh
set -e
echo "insmod tga"
echo "insmod png"
EOF
as_root chmod 755 /etc/grub.d/01_win7_theme
printf 'GRUB_THEME_SCRIPT=/etc/grub.d/01_win7_theme\n' >> "$MANIFEST"

custom_tmp="$(mktemp)"
if [[ -f /etc/grub.d/40_custom ]]; then
    # Keep the user's own entries (for example SystemRescue). We only add the
    # Windows and other-Arch entries that are missing.
    cp /etc/grub.d/40_custom "$custom_tmp"
else
    cat > "$custom_tmp" <<'EOF'
#!/bin/sh
exec tail -n +3 "$0"
EOF
fi

# Windows: chainload the Microsoft boot manager from whichever ESP has it.
windows_found=0
while IFS= read -r part; do
    [[ -n "$part" ]] || continue
    did_mount=0
    if mounted_mp="$(findmnt -rn -o TARGET -S "/dev/$part" | head -1)" && [[ -n "$mounted_mp" ]]; then
        mnt="$mounted_mp"
    else
        mnt="$(mktemp -d)"
        if ! as_root mount -o ro "/dev/$part" "$mnt" 2>/dev/null; then
            rmdir "$mnt" 2>/dev/null || true
            continue
        fi
        did_mount=1
    fi
    if [[ $windows_found == 0 && -f "$mnt/EFI/Microsoft/Boot/bootmgfw.efi" ]] \
        && ! grep -q 'menuentry "Windows 10"' "$custom_tmp"; then
        cat >> "$custom_tmp" <<'EOF'
menuentry "Windows 10" --class windows {
    insmod part_gpt
    insmod fat
    insmod chain
    search --no-floppy --file --set=root /EFI/Microsoft/Boot/bootmgfw.efi
    chainloader /EFI/Microsoft/Boot/bootmgfw.efi
}
EOF
        windows_found=1
    fi
    if [[ $did_mount == 1 ]]; then
        as_root umount "$mnt"
        rmdir "$mnt" 2>/dev/null || true
    fi
done < <(lsblk -rno NAME,FSTYPE | awk '$2 == "vfat" { print $1 }')

# Other Linux roots: direct kernel entries with the labels the user asked for.
current_uuid="$(findmnt -n -o UUID / 2>/dev/null || true)"
while IFS= read -r part; do
    [[ -n "$part" ]] || continue
    did_mount=0
    if mounted_mp="$(findmnt -rn -o TARGET -S "/dev/$part" | head -1)" && [[ -n "$mounted_mp" ]]; then
        mnt="$mounted_mp"
    else
        mnt="$(mktemp -d)"
        if ! as_root mount -o ro "/dev/$part" "$mnt" 2>/dev/null; then
            rmdir "$mnt" 2>/dev/null || true
            continue
        fi
        did_mount=1
    fi
    if [[ -f "$mnt/etc/os-release" ]]; then
        uuid="$(lsblk -no UUID "/dev/$part" 2>/dev/null | head -1)"
        label="$(lsblk -no LABEL "/dev/$part" 2>/dev/null | head -1)"
        if [[ -n "$uuid" && "$uuid" != "$current_uuid" ]]; then
            kernel="$(find "$mnt/boot" -maxdepth 1 -type f -name 'vmlinuz-*' 2>/dev/null | sort -V | tail -1)"
            if [[ -n "$kernel" ]]; then
                kname="${kernel##*/vmlinuz-}"
                initrd="$mnt/boot/initramfs-$kname.img"
                [[ -f "$initrd" ]] || initrd="$(find "$mnt/boot" -maxdepth 1 -type f -name 'initramfs-*.img' 2>/dev/null | sort -V | tail -1)"
                if [[ -f "$initrd" ]]; then
                    krel="${kernel#"$mnt"}"
                    irel="${initrd#"$mnt"}"
                    ucode=""
                    for u in "$mnt/boot/amd-ucode.img" "$mnt/boot/intel-ucode.img"; do
                        [[ -f "$u" ]] && { ucode="${u#"$mnt"} "; break; }
                    done
                    title="Arch Linux (${label:-$part})"
                    if ! grep -Fq "menuentry \"$title\"" "$custom_tmp"; then
                        cat >> "$custom_tmp" <<EOF
menuentry "$title" --class arch {
    insmod part_gpt
    insmod ext2
    insmod gzio
    search --no-floppy --fs-uuid --set=root $uuid
    linux $krel root=UUID=$uuid rw $KERNEL_OPTS
    initrd ${ucode}$irel
}
EOF
                    fi
                fi
            fi
        fi
    fi
    if [[ $did_mount == 1 ]]; then
        as_root umount "$mnt"
        rmdir "$mnt" 2>/dev/null || true
    fi
done < <(lsblk -rno NAME,FSTYPE | awk '$2 == "ext4" { print $1 }' | sort)

as_root install -m 755 "$custom_tmp" /etc/grub.d/40_custom
rm -f "$custom_tmp"
printf 'GRUB_CUSTOM=/etc/grub.d/40_custom\n' >> "$MANIFEST"

as_root grub-install --target=x86_64-efi --efi-directory="$ESP" \
    --bootloader-id=GRUB --recheck 2>&1 | tee -a "$LOG_FILE"
as_root grub-mkconfig -o /boot/grub/grub.cfg 2>&1 | tee -a "$LOG_FILE"

# 10_linux names the current system "<distributor> Linux" and emits one entry
# per installed kernel. Keep the running kernel as "Windows 7" and drop the
# extra kernel entries. The hook repeats this after a kernel update, because
# the kernel package regenerates grub.cfg without the rename.
as_root install -m 755 "$ROOT/assets/win7-grub-postprocess" /usr/local/bin/win7-grub-postprocess
as_root install -Dm644 "$ROOT/assets/win7-grub.hook" /etc/pacman.d/hooks/99-win7-grub.hook
printf 'GRUB_POSTPROCESS=/usr/local/bin/win7-grub-postprocess\nGRUB_HOOK=/etc/pacman.d/hooks/99-win7-grub.hook\n' >> "$MANIFEST"
as_root /usr/local/bin/win7-grub-postprocess || die "Could not rewrite the GRUB menu"
as_root chmod 644 /boot/grub/grub.cfg
as_root grub-script-check /boot/grub/grub.cfg || die "The generated GRUB configuration has a syntax error"

grep -q 'menuentry .Windows 10' /boot/grub/grub.cfg || warn "The Windows 10 menu entry was not generated"
grep -q 'Arch Linux (ARCH_MAIN)' /boot/grub/grub.cfg || warn "The ARCH_MAIN menu entry was not generated"
grep -q 'Arch Linux (ARCH_ALT_1)' /boot/grub/grub.cfg || warn "The ARCH_ALT_1 menu entry was not generated"

# GRUB first, the previous order after it.
grub_entry="$(efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*[[:space:]]*GRUB.*/\1/p' | head -1)"
if [[ -n "$grub_entry" ]]; then
    new_order="$grub_entry"
    IFS=, read -ra parts <<< "$efi_order_before"
    for p in "${parts[@]}"; do
        [[ -n "$p" && "$p" != "$grub_entry" ]] && new_order+=",$p"
    done
    printf 'EFI_ORDER_BEFORE=%s\nEFI_ORDER_AFTER=%s\nGRUB_ENTRY=%s\nGRUB_EFI_DIR=%s/EFI/GRUB\n' \
        "$efi_order_before" "$new_order" "$grub_entry" "$ESP" >> "$MANIFEST"
    as_root efibootmgr -o "$new_order" >/dev/null
    ok "GRUB is the first EFI boot entry; the previous order is kept after it"
else
    warn "Could not find the GRUB EFI entry; set the boot order by hand"
fi

printf 'GRUB=1\nESP=%s\n' "$ESP" >> "$MANIFEST"

ok "Boot layer ready: PlymouthVista, quiet kernel options and the Windows Boot Manager menu"
#!/usr/bin/env bash
set -euo pipefail
source "$ROOT/lib/common.sh"

log "Preflight checks"

[[ $EUID -ne 0 ]] || die "Do not run this as root. Run it as your normal desktop user."
[[ -f /etc/arch-release ]] || {
    if [[ ${FORCE:-0} == 1 ]]; then
        warn "Non-Arch system detected; continuing because --force was passed."
    else
        die "This installer targets Arch Linux. Use --force only if you know the dependencies are present."
    fi
}

# The packages and ATP build go to /, while the ISO, the WIM and the extracted
# assets go to the state directory. Checking only / passes on a machine with a
# full /home and then fails in the middle of the 3.3 GB download. A verify-only
# run installs nothing, so it must not demand room for the download.
if [[ "${WIN7_VERIFY_ONLY:-0}" != 1 ]]; then
    if ! df -Pk / | awk 'NR==2 { exit ($4 < 5*1024*1024) }'; then
        die "At least 5 GB free space is required on / for packages and AeroThemePlasma."
    fi
    state_fs="${XDG_DATA_HOME:-$HOME/.local/share}"
    if ! df -Pk "$state_fs" | awk 'NR==2 { exit ($4 < 8*1024*1024) }'; then
        die "At least 8 GB free space is required on $state_fs for the Windows 7 ISO and extracted assets."
    fi
fi

if ! sudo -n true 2>/dev/null; then
    log "Requesting sudo once for the system-level steps"
    sudo -v || die "sudo is required to install packages, ATP and fonts."
fi

if ! curl -fsI --max-time 8 https://github.com >/dev/null 2>&1; then
    warn "Could not reach github.com. Package/ISO downloads may fail."
fi

for cmd in git cmake ninja pacman kwriteconfig6 kreadconfig6; do
    have "$cmd" || warn "Missing command: $cmd (the dependency step will install it if available)"
done

apply_xauthority

ok "Preflight complete"

#!/usr/bin/env bash
# Fetch and run the Windows 7 conversion installer.
#
#   curl -fsSL https://raw.githubusercontent.com/nithitsuki/win7-aero-kde/main/get.sh | bash
#   curl -fsSL .../get.sh | bash -s -- --gui
set -euo pipefail

REPO_URL="${WIN7_AERO_REPO:-https://github.com/nithitsuki/win7-aero-kde.git}"
DEST="${WIN7_AERO_SRC:-${XDG_CACHE_HOME:-$HOME/.cache}/win7-aero/repo}"

# Running from a checkout: use it directly. Anchor this to the script's own
# location, not the current directory: "curl ... | bash" from a directory that
# happens to contain an unrelated install.sh must still clone this repo.
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -f "$here/install.sh" && -d "$here/scripts" ]]; then
        exec "$here/install.sh" "$@"
    fi
fi

command -v git >/dev/null || {
    echo "git is required to fetch the installer." >&2
    echo "Install it with: sudo pacman -S git" >&2
    exit 1
}

if [[ -d "$DEST/.git" ]]; then
    echo "Updating $DEST"
    # The clone is shallow; a force-push upstream would leave --ff-only with
    # nothing to fast-forward to. Re-fetch the branch and reset in that case.
    if ! git -C "$DEST" pull --ff-only; then
        branch="$(git -C "$DEST" rev-parse --abbrev-ref HEAD)"
        git -C "$DEST" fetch --depth 1 origin "$branch" \
            && git -C "$DEST" reset --hard FETCH_HEAD
    fi
elif [[ -e "$DEST" ]]; then
    echo "$DEST exists but is not a git checkout." >&2
    echo "Remove it or set WIN7_AERO_SRC to another directory." >&2
    exit 1
else
    echo "Fetching the installer into $DEST"
    mkdir -p "$(dirname "$DEST")"
    git clone --depth 1 "$REPO_URL" "$DEST"
fi

exec "$DEST/install.sh" "$@"

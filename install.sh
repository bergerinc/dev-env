#!/usr/bin/env bash
# dev-env one-line installer for macOS (works on a brand-new machine):
# Paste this (it asks for the GitHub user, nothing to edit):
#   printf 'GitHub user: '; read u; DEVENV_REPO="$u/dev-env" bash -c "$(curl -fsSL https://raw.githubusercontent.com/$u/dev-env/main/install.sh)"
#
# Asks for the GitHub user if DEVENV_REPO isn't set. A different repo name: answer user/repo.
# Asks where to put it (default ~/source/repos/dev-env). Skip with DEVENV_DIR=~/somewhere/dev-env.
set -euo pipefail

REPO="${DEVENV_REPO:-}"
DEST="${DEVENV_DIR:-}"

if [[ -z $REPO ]]; then
  if { : </dev/tty; } 2>/dev/null; then
    read -r -p "GitHub user name (or user/repo): " REPO </dev/tty
  fi
  [[ -z $REPO ]] && { echo "No repo given. Re-run, or set DEVENV_REPO=owner/dev-env."; exit 1; }
fi
[[ $REPO == */* ]] || REPO="$REPO/dev-env"

# Where should dev-env live?
DEFAULT_DEST="$HOME/source/repos/${REPO##*/}"
if [[ -z $DEST ]]; then
  if { : </dev/tty; } 2>/dev/null; then
    read -r -p "Install folder [$DEFAULT_DEST]: " DEST </dev/tty
  fi
  DEST="${DEST:-$DEFAULT_DEST}"
fi
DEST="${DEST/#\~/$HOME}"
case "$DEST" in
  *"/Library/CloudStorage/"*|*"/Library/Mobile Documents/"*|*OneDrive*|*Dropbox*|*"Google Drive"*)
    echo "WARNING: $DEST is inside a cloud-synced folder. Git repos there can lock or corrupt during sync."
    if { : </dev/tty; } 2>/dev/null; then
      read -r -p "Use it anyway? [y/N] " yn </dev/tty; [[ $yn =~ ^[Yy] ]] || { echo "Re-run and choose a local folder."; exit 1; }
    fi ;;
esac

echo "==> dev-env: $REPO -> $DEST"

# git on a fresh Mac comes from the Xcode command-line tools
if [[ "$(uname -s)" == Darwin ]] && ! xcode-select -p >/dev/null 2>&1; then
  echo "==> Installing Xcode command-line tools (provides git). Click Install in the popup."
  xcode-select --install >/dev/null 2>&1 || true
  until xcode-select -p >/dev/null 2>&1; do sleep 10; done
fi

mkdir -p "$(dirname "$DEST")"
if [[ -d "$DEST/.git" ]]; then
  echo "==> Already cloned; pulling latest"
  git -C "$DEST" pull --ff-only
else
  git clone "https://github.com/$REPO.git" "$DEST"
fi

# Re-attach the keyboard so the bootstrap can ask questions (stdin is this script when piped)
if { : </dev/tty; } 2>/dev/null; then
  exec bash "$DEST/bootstrap.sh" "$@" </dev/tty
else
  exec bash "$DEST/bootstrap.sh" "$@"
fi

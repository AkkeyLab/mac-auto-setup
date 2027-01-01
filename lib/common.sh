#!/bin/bash
# Shared helpers. Must stay compatible with the bash 3.2 that ships with macOS.

# shellcheck disable=SC2034 # used by the scripts that source this file
REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
MARKER='mac-auto-setup:managed'
BACKUP_DIR="$HOME/.mac-auto-setup-backup/$(date +%Y%m%d-%H%M%S)"
NON_INTERACTIVE=${NON_INTERACTIVE:-}

section() { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

command_exists() { command -v "$1" >/dev/null 2>&1; }

# ask "question": true only for an explicit yes. Always no when non-interactive.
ask() {
  local answer
  [ -z "$NON_INTERACTIVE" ] || return 1
  read -r -p "$1 [y/N] " answer || return 1
  case $answer in [Yy]*) return 0 ;; *) return 1 ;; esac
}

load_brew() {
  local brew
  if ! command_exists brew; then
    for brew in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      if [ -x "$brew" ]; then
        eval "$("$brew" shellenv bash)"
        break
      fi
    done
  fi
  command_exists brew || die "Homebrew not found. Run download.sh first."
}

# Installs what is missing without upgrading anything; upgrades are update.sh's job.
install_bundle() {
  brew bundle install --no-upgrade --file="$REPO_DIR/$1"
}

# backup PATH: move a file or symlink out of the way, keeping its name.
backup() {
  mkdir -p "$BACKUP_DIR"
  mv "$1" "$BACKUP_DIR/"
  info "moved $1 to $BACKUP_DIR/"
}

# install_stub FILE LINE: make LINE (which contains MARKER) the first line of
# FILE and keep everything else, so personal settings below it win.
install_stub() {
  local file=$1 line=$2 tmp
  if [ -f "$file" ] && [ "$(head -n 1 "$file")" = "$line" ]; then
    return 0
  fi
  tmp=$(mktemp)
  printf '%s\n' "$line" >"$tmp"
  if [ -f "$file" ]; then
    mkdir -p "$BACKUP_DIR"
    # An earlier backup can be a link into ~/.yadr, and cp would write through it.
    if [ ! -e "$BACKUP_DIR/${file##*/}" ] && [ ! -L "$BACKUP_DIR/${file##*/}" ]; then
      cp -p "$file" "$BACKUP_DIR/"
    fi
    grep -vF "$MARKER" "$file" >>"$tmp" || true
  fi
  cat "$tmp" >"$file"
  rm -f "$tmp"
  info "updated $file"
}

# link SOURCE TARGET: symlink, backing up whatever else is at TARGET.
link() {
  if [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]; then
    return 0
  fi
  mkdir -p "$(dirname "$2")"
  if [ -e "$2" ] || [ -L "$2" ]; then
    backup "$2"
  fi
  ln -s "$1" "$2"
  info "linked $2"
}

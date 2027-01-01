#!/bin/bash
# Updates this repository, Homebrew packages, App Store apps and runtimes.
set -euo pipefail
# shellcheck source=lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

section "mac-auto-setup"
if [ "$(git -C "$REPO_DIR" branch --show-current)" = master ]; then
  git -C "$REPO_DIR" pull --ff-only origin master
else
  info "not on master, skipping git pull"
fi

section "Homebrew"
load_brew
brew update
brew upgrade

if command_exists mas; then
  section "App Store"
  mas upgrade
fi

section "Runtimes"
(cd "$HOME" && mise upgrade --yes)

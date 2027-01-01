#!/bin/bash
# Installs Homebrew and downloads this repository to ~/mac-auto-setup.
# This file is piped into sh, so everything lives in main(): a truncated
# download then does nothing instead of running halfway.

# Pinned copy of the official installer. To update, review the new install.sh at
# https://github.com/Homebrew/install and change both values.
HOMEBREW_INSTALL_COMMIT=d76ed6a2cee071ed104b97d56dd728fb42db1aef
HOMEBREW_INSTALL_SHA256=1a3e980f037257256f665a6dd3a67091d6f760e62459ea73c1bbd2e454c6530b

install_homebrew() {
  installer=$(mktemp) || return 1
  curl -fsSL -o "$installer" \
    "https://raw.githubusercontent.com/Homebrew/install/$HOMEBREW_INSTALL_COMMIT/install.sh" || return 1
  if ! echo "$HOMEBREW_INSTALL_SHA256  $installer" | shasum -a 256 -c - >/dev/null; then
    echo "error: checksum mismatch for the Homebrew installer, not running it" >&2
    return 1
  fi
  /bin/bash "$installer" || return 1
  rm -f "$installer"
}

main() {
  set -eu
  if [ ! -x /opt/homebrew/bin/brew ] && [ ! -x /usr/local/bin/brew ]; then
    echo "==> Homebrew"
    install_homebrew # also installs the Command Line Tools, which include git
  fi
  if [ ! -e "$HOME/mac-auto-setup" ]; then
    echo "==> mac-auto-setup"
    git clone https://github.com/AkkeyLab/mac-auto-setup.git "$HOME/mac-auto-setup"
  fi
  echo "Next: ~/mac-auto-setup/setup.sh"
}

main

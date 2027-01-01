#!/bin/bash
# Installs the App Store apps listed in Brewfile.appstore.
set -euo pipefail
# shellcheck source=lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

section "App Store apps"
load_brew
install_bundle Brewfile.appstore

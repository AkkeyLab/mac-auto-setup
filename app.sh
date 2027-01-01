#!/bin/bash
# Installs the GUI apps listed in Brewfile.apps.
set -euo pipefail
# shellcheck source=lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

section "GUI apps"
load_brew
install_bundle Brewfile.apps

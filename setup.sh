#!/bin/bash
# Sets up the command line environment. Safe to run again at any time.
set -euo pipefail

usage() {
  cat <<'EOS'
Usage: setup.sh [--non-interactive] [--accept-unported]

  --non-interactive  Never ask; skip every optional step (used by CI and the VM test)
  --accept-unported  Move away from YADR even if some customizations stay behind
EOS
}

ACCEPT_UNPORTED=
while [ $# -gt 0 ]; do
  case $1 in
  --non-interactive) NON_INTERACTIVE=1 ;;
  --accept-unported) ACCEPT_UNPORTED=1 ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    usage >&2
    exit 2
    ;;
  esac
  shift
done

# shellcheck source=lib/common.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
# shellcheck source=inventory.sh
source "$REPO_DIR/inventory.sh"

install_packages() {
  section "Command line tools"
  load_brew
  install_bundle Brewfile
  # zsh refuses completions from group-writable directories.
  chmod go-w "$(brew --prefix)/share"
}

# Runs before anything is changed.
check_migration() {
  local items
  items=$(unported)
  [ -n "$items" ] || return 0
  section "These customizations will not be carried over"
  sed 's/^/    /' <<<"$items"
  info "Nothing is deleted: the files stay in ~/.yadr. Run inventory.sh for the full picture."
  [ -n "$ACCEPT_UNPORTED" ] || ask "Continue without them?" ||
    die "Stopped before changing anything. Use --accept-unported to continue anyway."
}

# append FILE TEXT: add carried over lines, readable by the owner only.
append() {
  [ -n "$2" ] || return 0
  printf '# Carried over from YADR by mac-auto-setup\n%s\n' "$2" >>"$1"
  chmod 600 "$1"
  info "carried over $(wc -l <<<"$2" | tr -d ' ') lines to $1"
}

# Earlier versions installed skwp/dotfiles (YADR), which symlinks itself over
# most dotfiles. Move those links away and carry the customizations over.
# ~/.yadr itself is left untouched.
retire_yadr() {
  local path entry value zshrc='' zprofile='' zshenv='' git_entries
  yadr_in_use || return 0
  section "Retiring YADR"

  # Collect everything first: it is found by following the links.
  if links_to_yadr "$HOME/.zshrc"; then zshrc=$(custom_zsh | without_secrets); fi
  if links_to_yadr "$HOME/.zprofile"; then zprofile=$(zprofile_additions | without_secrets); fi
  if links_to_yadr "$HOME/.zshenv"; then zshenv=$(zshenv_additions | without_secrets); fi
  git_entries=$(mktemp)
  git_additions >"$git_entries"

  for path in "$HOME"/.[!.]*; do
    if links_to_yadr "$path"; then backup "$path"; fi
  done

  append "$HOME/.zshrc" "$zshrc"
  append "$HOME/.zprofile" "$zprofile"
  append "$HOME/.zshenv" "$zshenv"
  while IFS= read -r -d '' entry; do
    git_entry_portable "$entry" || continue
    value=true # a key without a value
    case $entry in *$'\n'*) value=${entry#*$'\n'} ;; esac
    git config --file "$HOME/.gitconfig" --add "${entry%%$'\n'*}" "$value"
  done <"$git_entries"
  rm -f "$git_entries"
  if [ -f "$HOME/.gitconfig.user" ]; then
    # shellcheck disable=SC2088 # Git expands the tilde itself
    git config --file "$HOME/.gitconfig" --add include.path "~/.gitconfig.user"
  fi
}

# mise reads ~/.tool-versions, but our shared config would win over it for the
# tools listed there. Keep the versions chosen on this Mac.
keep_runtime_versions() {
  local config="$HOME/.config/mise/config.toml" lines
  [ ! -e "$config" ] || return 0
  lines=$(asdf_tools | awk '
    $1 == "ruby" || $1 == "golang" {
      list = ""
      for (i = 2; i <= NF && $i !~ /^#/; i++) list = list (i > 2 ? ", " : "") "\"" $i "\""
      print ($1 == "golang" ? "go" : $1) " = [" list "]"
    }')
  [ -n "$lines" ] || return 0
  mkdir -p "$(dirname "$config")"
  printf '# Carried over from ~/.tool-versions by mac-auto-setup\n[tools]\n%s\n' "$lines" >"$config"
  info "kept the Ruby / Go versions from ~/.tool-versions in $config"
}

install_dotfiles() {
  section "Dotfiles"
  install_stub "$HOME/.zprofile" "source ${REPO_DIR// /\\ }/settings/zsh/zprofile # $MARKER"
  install_stub "$HOME/.zshrc" "source ${REPO_DIR// /\\ }/settings/zsh/zshrc # $MARKER"
  install_stub "$HOME/.gitconfig" "[include] path = \"$REPO_DIR/settings/git/gitconfig\" # $MARKER"
  install_stub "$HOME/.vimrc" "execute 'source' fnameescape('$REPO_DIR/settings/vim/vimrc') | let g:managed_by = '$MARKER'"
  link "$REPO_DIR/settings/git/ignore" "$HOME/.config/git/ignore"
  link "$REPO_DIR/settings/mise/config.toml" "$HOME/.config/mise/conf.d/mac-auto-setup.toml"
}

install_runtimes() {
  section "Ruby and Go (mise)"
  # Run from $HOME so that a project's own mise config is never picked up.
  (cd "$HOME" && mise install --yes)
}

setup_ssh() {
  section "SSH"
  mkdir -p "$HOME/.ssh"
  chmod 700 "$HOME/.ssh"
  if ! grep -qsE '^[[:space:]]*Host[[:space:]].*github\.com' "$HOME/.ssh/config"; then
    cat "$REPO_DIR/settings/ssh/config" >>"$HOME/.ssh/config"
    chmod 600 "$HOME/.ssh/config"
    info "added github.com to ~/.ssh/config"
  fi
  if [ ! -e "$HOME/.ssh/id_ed25519" ] && [ ! -e "$HOME/.ssh/id_rsa" ] &&
    ask "Create an SSH key for GitHub?"; then
    ssh-keygen -t ed25519 -f "$HOME/.ssh/id_ed25519"
    /usr/bin/ssh-add --apple-use-keychain "$HOME/.ssh/id_ed25519"
    info "Register ~/.ssh/id_ed25519.pub on GitHub, then check with: ssh -T git@github.com"
  fi
}

setup_git_identity() {
  local key value
  section "Git identity"
  for key in user.name user.email; do
    if git config --global "$key" >/dev/null; then
      info "$key is already set"
    elif ask "Set git $key?"; then
      read -r -p "$key: " value
      git config --global "$key" "$value"
    fi
  done
}

setup_optional() {
  section "Optional steps"
  if ! gh auth status >/dev/null 2>&1 && ask "Sign in to GitHub with gh?"; then
    gh auth login
  fi
  if ! command_exists gcloud && ask "Install Google Cloud CLI?"; then
    brew install --cask gcloud-cli
  fi
  if ! compgen -G "/Applications/Xcode*.app" >/dev/null && ask "Install the latest Xcode?"; then
    xcodes install --latest --select
  fi
  if ask "Install App Store apps?"; then "$REPO_DIR/appstore.sh"; fi
  if ask "Install GUI apps?"; then "$REPO_DIR/app.sh"; fi
  if [ ! -d "$HOME/Development" ] && ask "Create ~/Development?"; then
    mkdir "$HOME/Development"
  fi
}

check_migration
install_packages
retire_yadr
install_dotfiles
keep_runtime_versions
install_runtimes
setup_ssh
setup_git_identity
setup_optional

section "Done"
info "Open a new terminal window to load the new settings."

#!/bin/bash
# Checks the result of setup.sh on a real machine, CI runner or VM.
set -uo pipefail
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
# shellcheck source=lib/common.sh
source "$REPO_DIR/lib/common.sh"
load_brew

exec 3>&2 # lets a check explain itself although check() hides its output
failed=0
check() {
  local name=$1
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok   $name"
  else
    echo "FAIL $name"
    failed=1
  fi
}

# A new terminal window: login + interactive, starting from a clean environment.
# script(1) provides the terminal, which the prompt needs and CI does not have.
new_terminal() {
  env -i HOME="$HOME" USER="$(id -un)" TERM=xterm-256color PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    /usr/bin/script -q /dev/null /bin/zsh -lic "$1" </dev/null
}
starts_silently() {
  local output
  output=$(new_terminal 'print READY' | tr -d '\r\b' | sed 's/^^D//')
  [ "$output" = READY ] || {
    printf 'expected only READY, got:\n%s\n' "$output" >&3
    return 1
  }
}
mise_provides() { [[ $(new_terminal "whence -p $1") == *"/mise/installs/"* ]]; }

check "all Brewfile packages are installed" brew bundle check --no-upgrade --file="$REPO_DIR/Brewfile"
check "zsh starts without errors" starts_silently
check "prompt is loaded" new_terminal '(( $+functions[p10k] && $+functions[prompt_mise] ))'
check "prompt git helper runs" "$(brew --prefix)/share/powerlevel10k/gitstatus/usrbin/gitstatusd-darwin-$(uname -m)" --version
check "completion works" new_terminal '(( $+functions[compdef] ))'
check "autosuggestions are loaded" new_terminal '(( $+functions[_zsh_autosuggest_start] ))'
check "syntax highlighting is loaded" new_terminal '(( $+functions[_zsh_highlight] ))'
check "ruby comes from mise" mise_provides ruby
check "ruby runs with openssl and yaml" new_terminal 'ruby -ropenssl -ryaml -e "exit 0"'
check "go comes from mise" mise_provides go
check "go runs" new_terminal 'go version'
check "git config is loaded" test "$(git config --global --includes rerere.enabled)" = true
check "global gitignore is loaded" test "$(cd "$REPO_DIR" && git check-ignore -q --no-index .probe.swp && echo yes)" = yes
check "vim starts without errors" vim -es -u "$HOME/.vimrc" -c 'if !exists("g:managed_by") | cquit | endif' -c 'qall!'
check "ssh config is valid" /usr/bin/ssh -G github.com
check "nothing links into YADR" test -z "$(find "$HOME" -maxdepth 1 -lname "$HOME/.yadr/*")"

exit "$failed"

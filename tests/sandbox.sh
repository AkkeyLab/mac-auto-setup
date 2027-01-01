#!/bin/bash
# Runs setup.sh in throwaway home directories with brew, mise and gh stubbed out,
# so it takes seconds and never touches this machine.
# shellcheck disable=SC2016,SC2030,SC2031 # literal stubs; each scenario has its own HOME
set -euo pipefail
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin" "$WORK/brew/share"
printf '#!/bin/bash\n[ "$1" != --prefix ] || echo "%s"\n' "$WORK/brew" >"$WORK/bin/brew"
printf '#!/bin/bash\n[ "$*" != "registry unknown-tool" ]\n' >"$WORK/bin/mise"
printf '#!/bin/bash\nexit 0\n' >"$WORK/bin/gh"
chmod +x "$WORK"/bin/*

fail() {
  echo "FAIL $scenario: $*"
  exit 1
}
in_sandbox() {
  env -i HOME="$HOME" PATH="$WORK/bin:/usr/bin:/bin:/usr/sbin:/sbin" TERM=dumb /bin/bash "$@" >"$HOME/log" 2>&1
}
run_setup() {
  in_sandbox "$REPO_DIR/setup.sh" --non-interactive "$@" || {
    cat "$HOME/log"
    fail "setup.sh failed"
  }
}
new_home() {
  scenario=$1
  export HOME="$WORK/$scenario"
  mkdir -p "$HOME"
}
git_global() { env -u GIT_CONFIG_GLOBAL git config --global --includes "$1"; }
# Contents of every file and link in HOME, to prove a second run changes nothing.
snapshot() {
  (cd "$HOME" && find . ! -name log \( -type f -exec shasum {} + -o -type l -exec readlink {} + \) | sort)
}

( # A new Mac, then a second run.
  new_home "fresh home" # the space checks quoting
  run_setup
  [ "$(git_global rerere.enabled)" = true ] || fail "git config not included"
  zsh -f -c 'source ~/.zshrc; (( $+functions[compdef] )) && [[ -n $PROMPT ]]' || fail "zshrc does not load"
  vim -es -u "$HOME/.vimrc" -c 'if !&expandtab | cquit | endif' -c 'qall!' || fail "vimrc does not load"
  before=$(snapshot)
  run_setup
  [ "$before" = "$(snapshot)" ] || fail "second run changed files"
  echo "ok   $scenario"
)

( # Existing personal settings survive and win over ours.
  new_home existing
  echo 'export MINE=1' >"$HOME/.zshrc"
  printf '[user]\n\tname = Someone\n[push]\n\tdefault = current\n' >"$HOME/.gitconfig"
  mkdir "$HOME/.ssh"
  printf 'Host github.com\n\tIdentityFile ~/.ssh/mine\n' >"$HOME/.ssh/config"
  ssh_before=$(cat "$HOME/.ssh/config")
  run_setup
  grep -qx 'export MINE=1' "$HOME/.zshrc" || fail ".zshrc content lost"
  [ "$(git_global user.name)" = Someone ] || fail "git identity lost"
  [ "$(git_global push.default)" = current ] || fail "personal git setting overridden"
  [ "$ssh_before" = "$(cat "$HOME/.ssh/config")" ] || fail "ssh config changed"
  ls "$HOME"/.mac-auto-setup-backup/*/.zshrc >/dev/null || fail "no backup"
  echo "ok   $scenario"
)

# A home directory as the previous version of this repository left it.
fake_yadr() {
  local repo
  mkdir -p "$HOME"/.yadr/{git,vim,zsh/prezto/runcoms,zsh/prezto-override}
  echo 'echo YADR' >"$HOME/.yadr/zsh/prezto-override/zshrc"
  echo 'export PAGER=less' >"$HOME/.yadr/zsh/prezto/runcoms/zprofile"
  echo '# zshenv' >"$HOME/.yadr/zsh/prezto/runcoms/zshenv"
  printf '[push]\n\tdefault = upstream\n[include]\n\tpath = .gitconfig.user\n' >"$HOME/.yadr/git/gitconfig"
  echo '.DS_Store' >"$HOME/.yadr/git/gitignore"
  echo 'set number' >"$HOME/.yadr/vimrc"
  echo 'zsh/prezto' >"$HOME/.yadr/.gitignore"
  for repo in "$HOME/.yadr" "$HOME/.yadr/zsh/prezto"; do
    git -C "$repo" init -q
    git -C "$repo" add .
    git -C "$repo" -c user.name=x -c user.email=x@example.com commit -qm x
  done
  ln -s "$HOME/.yadr/zsh/prezto-override/zshrc" "$HOME/.zshrc"
  ln -s "$HOME/.yadr/zsh/prezto/runcoms/zprofile" "$HOME/.zprofile"
  ln -s "$HOME/.yadr/zsh/prezto/runcoms/zshenv" "$HOME/.zshenv"
  ln -s "$HOME/.yadr/git/gitconfig" "$HOME/.gitconfig"
  ln -s "$HOME/.yadr/vimrc" "$HOME/.vimrc"
  ln -s "$HOME/.yadr/vim" "$HOME/.vim"
  git config --global user.name "Some One" # writes through the link, as setup.sh did
  git config --global user.email me@example.com
  # The lines setup.sh used to write to private.zsh.
  cat >"$HOME/.yadr/zsh/private.zsh" <<'EOS'
export HOMEBREW_CASK_OPTS="--appdir=/Applications"
export LANG=en_US.UTF-8
export PATH="/usr/local/bin:$PATH" # docker

setopt print_eight_bit

# If you get a warning, do the following
# compaudit | xargs sudo chmod g-w
if type brew &>/dev/null; then
  FPATH=$(brew --prefix)/share/zsh-completions:$FPATH

  autoload -Uz compinit
  compinit
fi
typeset -U path PATH
path=(
  /opt/homebrew/bin(N-/)
  /opt/homebrew/sbin(N-/)
  /usr/bin
  /usr/sbin
  /bin
  /sbin
  /Library/Apple/usr/bin
)

eval "$(/opt/homebrew/bin/brew shellenv)"
source /opt/homebrew/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
export ZSH_HIGHLIGHT_HIGHLIGHTERS_DIR=/opt/homebrew/share/zsh-syntax-highlighting/highlighters
source /opt/homebrew/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source /opt/homebrew/share/powerlevel10k/powerlevel10k.zsh-theme

. /opt/homebrew/opt/asdf/libexec/asdf.sh
export RUBY_CONFIGURE_OPTS="--with-openssl-dir=/opt/homebrew/opt/openssl@3"
EOS
}
yadr_snapshot() { (cd "$HOME/.yadr" && find . -type f ! -path '*/.git/*' -exec shasum {} + | sort); }

( # Set up by the previous version, never customized.
  new_home yadr
  fake_yadr
  before=$(yadr_snapshot)
  run_setup
  [ -z "$(find "$HOME" -maxdepth 1 -type l)" ] || fail "links into YADR remain"
  [ "$(git_global user.name)" = "Some One" ] || fail "git name lost"
  [ "$(git_global user.email)" = me@example.com ] || fail "git email lost"
  [ "$(git_global push.default)" = simple ] || fail "YADR git defaults carried over"
  [ "$(wc -l <"$HOME/.zshrc")" -eq 1 ] || fail "generated lines carried over: $(cat "$HOME/.zshrc")"
  [ "$before" = "$(yadr_snapshot)" ] || fail ".yadr was modified"
  echo "ok   $scenario"
)

( # Customizations that can be carried over.
  new_home customized
  fake_yadr
  cat >>"$HOME/.yadr/zsh/private.zsh" <<'EOS'
alias work='cd ~/Work'
greet() {
  if [ -n "$1" ]; then
    echo "hi $1"
  fi
}
export FROM_COMMAND_TOKEN=$(echo from-command)
EOS
  sed -i '' 's|^  /usr/bin$|  /opt/mine/bin\
  /usr/bin|' "$HOME/.yadr/zsh/private.zsh"
  echo 'export FROM_ZSHRC=1' >>"$HOME/.zshrc"       # through the links, as installers do
  echo 'export FROM_ZPROFILE=1' >>"$HOME/.zprofile"
  echo 'export FROM_ZSHENV=1' >>"$HOME/.zshenv"
  mkdir "$HOME/.zsh.after"
  echo 'export FROM_AFTER=1' >"$HOME/.zsh.after/mine.zsh"
  echo 'export FROM_SECRETS=1' >"$HOME/.secrets"
  git config --global commit.gpgsign true
  git config --global alias.mine '!f() { echo "a = b"; }; f'
  git config --file "$HOME/.gitconfig.user" push.default current
  printf 'ruby 3.3.0\ngolang 1.22.1 1.21.0\nnodejs 18.20.4\n' >"$HOME/.tool-versions"

  before=$(snapshot)
  in_sandbox "$REPO_DIR/inventory.sh" || fail "inventory.sh failed"
  grep -q "alias work=" "$HOME/log" || fail "inventory.sh misses private.zsh"
  [ "$before" = "$(snapshot)" ] || fail "inventory.sh changed files"

  run_setup
  result=$(env -i HOME="$HOME" PATH="$WORK/bin:/usr/bin:/bin" /bin/zsh -lic \
    'print $FROM_ZSHRC$FROM_ZPROFILE$FROM_ZSHENV$FROM_AFTER$FROM_SECRETS $FROM_COMMAND_TOKEN $(greet you) $+aliases[work] ${path[(r)/opt/mine/bin]}' \
    </dev/null 2>/dev/null)
  [ "$result" = "11111 from-command hi you 1 /opt/mine/bin" ] || fail "zsh settings lost: $result"
  [ "$(git_global commit.gpgsign)" = true ] || fail "git signing lost"
  [ "$(git mine)" = "a = b" ] || fail "git alias lost"
  [ "$(git_global push.default)" = current ] || fail ".gitconfig.user lost"
  grep -qx 'ruby = \["3.3.0"\]' "$HOME/.config/mise/config.toml" || fail "ruby version lost"
  grep -qx 'go = \["1.22.1", "1.21.0"\]' "$HOME/.config/mise/config.toml" || fail "go versions lost"
  before=$(snapshot)
  run_setup
  [ "$before" = "$(snapshot)" ] || fail "second run changed files"
  echo "ok   $scenario"
)

( # Customizations that need a decision: stop first, and never print credentials.
  new_home unported
  fake_yadr
  printf 'export GITHUB_ACCESS_TOKEN=dummy-value\nexport KEEP=1\n' >>"$HOME/.yadr/zsh/private.zsh"
  echo 'export OTHER_SECRET="dummy-value"' >>"$HOME/.zprofile"
  git config --global url.https://me:dummy-value@example.com/.insteadOf https://example.com/
  echo 'echo mine' >"$HOME/.yadr/zsh/mine.zsh"
  echo '# mine' >"$HOME/.yadr/zsh/p10k.zsh"
  echo 'set mouse=a' >"$HOME/.vimrc.after"
  echo 'unknown-tool 1.0' >"$HOME/.tool-versions"

  in_sandbox "$REPO_DIR/inventory.sh" || fail "inventory.sh failed"
  ! grep -q dummy-value "$HOME/log" || fail "inventory.sh printed a credential"

  before=$(snapshot)
  ! in_sandbox "$REPO_DIR/setup.sh" --non-interactive || fail "setup.sh did not stop"
  [ "$before" = "$(snapshot)" ] || fail "files changed before stopping"
  for item in GITHUB_ACCESS_TOKEN OTHER_SECRET gitconfig zsh/mine.zsh p10k.zsh .vimrc.after unknown-tool; do
    grep -q "$item" "$HOME/log" || fail "$item is not reported"
  done

  run_setup --accept-unported
  ! grep -q dummy-value "$HOME/log" || fail "setup.sh printed a credential"
  ! grep -qs dummy-value "$HOME"/.zshrc "$HOME"/.zprofile "$HOME"/.gitconfig || fail "credential copied"
  grep -qx 'export KEEP=1' "$HOME/.zshrc" || fail "portable line lost"
  echo "ok   $scenario"
)

echo "sandbox tests passed"

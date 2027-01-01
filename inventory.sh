#!/bin/bash
# Lists what is customized on a Mac that was set up by the YADR version of this
# repository, to decide what to keep before moving to the new setup.
#
# Read-only: changes nothing and sends nothing. Values that look like credentials
# are hidden, but read the output before sharing it. Works as a single file:
#   bash inventory.sh > ~/Desktop/inventory.txt
#
# setup.sh sources this file, so the report and the migration always agree.
#
# "~/..." in quotes is text for the reader here, never a path to open.
# shellcheck disable=SC2088

YADR="$HOME/.yadr"

# What the new setup provides. tests/static.sh keeps these in sync with settings/.
KEPT_ALIASES="ls ll df gs gd gl gb ... ...."
KEPT_GIT_ALIASES="s st b co nb ci amend d dc l unstage uncommit recent-branches"

# The only p10k.zsh that past versions installed.
P10K_SHA256=2ea12794ae4827f807e42fe404e375dd4b61bbde83611bd25f0d82e41daeac01

# --- Credentials ---------------------------------------------------------------

# A variable with a credential-like name and a literal value. Paths and $(...) are
# fine: they only point at the credential.
_secret_name='[A-Za-z0-9_]*(TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|ACCESS_?KEY|PRIVATE_?KEY|CREDENTIALS?)[A-Za-z0-9_]*'
SECRET_RE="$_secret_name=[\"']?[^]\$/~\"' ]"
SECRET_RE="$SECRET_RE|(gh[pousr]_|github_pat_|glpat-|xox[abeprs]-|AKIA)[A-Za-z0-9_-]{10}"
SECRET_RE="$SECRET_RE|(^|[^A-Za-z])sk-[A-Za-z0-9_-]{16}|://[^/ :]+:[^@/ ]+@|(Bearer|Basic|AUTHORIZATION:) +[A-Za-z0-9]"

only_secrets() { LC_ALL=C grep -iE "$SECRET_RE" || true; }
without_secrets() { LC_ALL=C grep -ivE "$SECRET_RE" || true; }
# Keeps the variable name only.
hide_secrets() {
  LC_ALL=C sed -E 's/^[[:space:]]*(export[[:space:]]+|alias[[:space:]]+)?([A-Za-z_][A-Za-z0-9_.-]*)=.*/\2=<hidden>/
    /=<hidden>$/!s/.*/<line containing a credential>/'
}
# For lines that are shown as they are: mask long random-looking strings as well.
mask() { LC_ALL=C sed -E 's/[A-Za-z0-9+_=-]{32,}/<hidden>/g'; }

# --- What was customized -------------------------------------------------------

# links_to_yadr FILE
links_to_yadr() {
  [ -L "$1" ] && case $(readlink "$1") in "$YADR"/*) return 0 ;; *) return 1 ;; esac
}

yadr_in_use() {
  local path
  for path in "$HOME"/.[!.]*; do
    if links_to_yadr "$path"; then return 0; fi
  done
  return 1
}

# added_lines REPO FILE: lines added since the version that was checked out.
added_lines() {
  [ -f "$1/$2" ] || return 0
  git -C "$1" show "HEAD:$2" 2>/dev/null | diff - "$1/$2" | sed -n 's/^> //p'
  return 0
}

# private.zsh without the lines that past versions of setup.sh wrote to it.
private_additions() {
  [ -f "$YADR/zsh/private.zsh" ] || return 0
  awk '
    # Blocks written by setup.sh. User entries in the path list are kept.
    /^if type brew &>\/dev\/null; then$/ { block = "brew"; text = $0; custom = 0; next }
    block == "brew" {
      text = text "\n" $0
      if ($0 == "fi") { if (custom) print text; block = "" }
      else if ($0 !~ /^ *(FPATH=\$\(brew --prefix\)\/share\/zsh-completions:\$FPATH|autoload -Uz compinit|compinit)?$/) custom = 1
      next
    }
    /^typeset -U path PATH$/ { next }
    /^ *path=\($/ { block = "path"; next }
    block == "path" {
      if ($0 ~ /^ *\)$/) { block = ""; next }
      if ($0 !~ /^ *((\/opt\/homebrew|\/usr\/local)?\/s?bin|\/usr\/s?bin|\/Library\/Apple\/usr\/bin)(\(N-\/\))?$/ && NF) {
        sub(/^ +/, ""); print "path=(" $0 " $path)"
      }
      next
    }
    { print }
    END { if (block == "brew") print text }
  ' "$YADR/zsh/private.zsh" | grep -vE '^[[:space:]]*$' | grep -vxE \
    -e 'export HOMEBREW_CASK_OPTS="--appdir=/Applications"' \
    -e 'export LANG=en_US.UTF-8' \
    -e 'export PATH="?/usr/local/s?bin:\$PATH"?( # docker)?' \
    -e 'setopt print_eight_bit' \
    -e '# If you get a warning, do the following' \
    -e '# compaudit \| xargs sudo chmod g-w' \
    -e 'eval "\$\(/[a-z/]+/bin/brew shellenv\)"' \
    -e 'eval "\$\(rbenv init - zsh\)"' \
    -e 'export PATH="\$HOME/\.rbenv/bin:\$PATH" ?' \
    -e 'fpath=\(/usr/local/share/zsh-completions \$fpath\)' \
    -e 'source .*/zsh-(syntax-highlighting|autosuggestions)\.zsh' \
    -e 'source .*/powerlevel(9k|10k)\.zsh-theme' \
    -e 'source .*/google-cloud-sdk/(path|completion)\.zsh\.inc' \
    -e 'export ZSH_HIGHLIGHT_HIGHLIGHTERS_DIR=.*/highlighters' \
    -e '\. .*/libexec/asdf\.sh' \
    -e 'export RUBY_CONFIGURE_OPTS="--with-openssl-dir=.*"' || true
}

# Installers append to ~/.zprofile and friends, which are links into YADR.
zprofile_additions() {
  added_lines "$YADR/zsh/prezto" runcoms/zprofile |
    grep -vE 'brew shellenv|^# Set PATH, MANPATH, etc., for Homebrew|^[[:space:]]*$' || true
}
zshenv_additions() { added_lines "$YADR/zsh/prezto" runcoms/zshenv; }
zshrc_additions() { added_lines "$YADR" zsh/prezto-override/zshrc; }

# hook_files DIR: personal scripts that YADR loads from ~/DIR.
hook_files() {
  local file
  for file in "$HOME/$1"/*.zsh; do
    [ ! -f "$file" ] || printf 'source "$HOME/%s/%s"\n' "$1" "${file##*/}"
  done
}

# Everything YADR would have loaded into an interactive shell, in the same order.
custom_zsh() {
  hook_files .zsh.before
  zshrc_additions
  private_additions
  [ ! -f "$HOME/.secrets" ] || echo 'source "$HOME/.secrets"'
  hook_files .zsh.after
}

# Git settings added to ~/.gitconfig, as NUL separated "key<newline>value".
git_additions() {
  local base entry known
  links_to_yadr "$HOME/.gitconfig" || return 0
  base=$(mktemp)
  git -C "$YADR" show HEAD:git/gitconfig >"$base" 2>/dev/null || true
  git config --file "$YADR/git/gitconfig" --no-includes --list -z | while IFS= read -r -d '' entry; do
    while IFS= read -r -d '' known; do
      [ "$known" != "$entry" ] || continue 2
    done < <(git config --file "$base" --no-includes --list -z)
    printf '%s\0' "$entry"
  done
  rm -f "$base"
}
# git_entry_portable ENTRY: false for credentials and for paths into YADR.
git_entry_portable() {
  [[ $1 != *"/.yadr/"* ]] && ! LC_ALL=C grep -qiE "$SECRET_RE|extraheader" <<<"$1"
}

# The part of the key that is safe to show: url.https://user:pass@host/.insteadof -> url
git_section() {
  local key=${1%%$'\n'*}
  echo "${key%%.*}.${key##*.}"
}

asdf_tools() { [ ! -f "$HOME/.tool-versions" ] || awk '!/^#/ && NF > 1' "$HOME/.tool-versions"; }

# mise_has TOOL: 0 yes, 1 no, 2 unknown because mise is not installed yet.
mise_has() {
  case $1 in
  golang | nodejs | bun | deno | elixir | erlang | go | java | node | python | ruby | rust | swift | zig) return 0 ;;
  esac
  command -v mise >/dev/null || return 2
  mise registry "$1" >/dev/null 2>&1
}

# --- What setup.sh cannot move by itself ---------------------------------------

# One line per item. Empty when everything can be carried over.
unported() {
  local file entry tool status
  yadr_in_use || return 0

  { custom_zsh && zprofile_additions && zshenv_additions; } | only_secrets | hide_secrets |
    sed 's/$/: credential in a dotfile. Move it to the keychain or a password manager/'
  if ! custom_zsh | without_secrets | zsh -n 2>/dev/null; then
    echo "$HOME/.yadr/zsh/private.zsh: the added lines are not valid on their own. Move them by hand"
  fi
  while IFS= read -r -d '' entry; do
    git_entry_portable "$entry" ||
      echo "~/.gitconfig: $(git_section "$entry") holds a credential or points into ~/.yadr"
  done < <(git_additions)

  if [ -f "$YADR/zsh/p10k.zsh" ] &&
    [ "$(shasum -a 256 <"$YADR/zsh/p10k.zsh" | cut -d' ' -f1)" != "$P10K_SHA256" ]; then
    echo "~/.yadr/zsh/p10k.zsh: customized prompt. Compare it with settings/zsh/p10k.zsh"
  fi
  # Other files added to or changed in YADR itself.
  git -C "$YADR" status --porcelain --untracked-files=all --ignore-submodules=all 2>/dev/null | cut -c4- |
    grep -vxE 'git/gitconfig|git/gitignore|zsh/(private|p10k)\.zsh|zsh/prezto-override/zshrc' |
    sed 's|^|~/.yadr/|; s|$|: changed or added by hand|' || true
  git -C "$YADR/zsh/prezto" status --porcelain --ignore-submodules=all 2>/dev/null | cut -c4- |
    grep -vxE 'runcoms/(zprofile|zshenv)' | sed 's|^|~/.yadr/zsh/prezto/|; s|$|: changed or added by hand|' || true
  git -C "$YADR" rev-parse HEAD >/dev/null 2>&1 ||
    echo "~/.yadr: not a Git repository, so changes to it cannot be detected"
  added_lines "$YADR" git/gitignore | grep -vE '^#|^[[:space:]]*$|^\*\*/\.claude/settings\.local\.json$' |
    sed 's/^/global gitignore: /' || true

  for file in .vimrc.before .vimrc.after .yadr/vim/.vundles.local .tmux.conf.user; do
    [ ! -s "$HOME/$file" ] || echo "~/$file: written for the YADR plugins and settings"
  done
  # Dotfiles that were replaced by hand but still load YADR.
  for file in .zshrc .zprofile .zshenv .zlogin .gitconfig .vimrc; do
    if [ -f "$HOME/$file" ] && ! links_to_yadr "$HOME/$file" && grep -qE '\.yadr|\.zprezto' "$HOME/$file"; then
      echo "~/$file: not installed by YADR but loads it"
    fi
  done

  while read -r tool _; do
    status=0
    mise_has "$tool" || status=$?
    case $status in
    1) echo "~/.tool-versions: mise does not know $tool" ;;
    2) echo "~/.tool-versions: check that mise supports $tool (https://mise.jdx.dev/registry.html)" ;;
    esac
  done < <(asdf_tools)
}

# --- Report --------------------------------------------------------------------

heading() { printf '\n## %s\n' "$*"; }
# Indents stdin, or says that there is nothing.
list() {
  local text
  text=$(cat)
  if [ -n "$text" ]; then sed 's/^/  /' <<<"$text"; else echo "  (none)"; fi
}

# The first word of every command in the shell history, one per line; "git x" for Git.
history_commands() {
  cat "$HOME/.zhistory" "$HOME/.zsh_history" 2>/dev/null |
    LC_ALL=C sed -E 's/^: [0-9]+:[0-9]+;//; s/\$\(/|/g' | LC_ALL=C tr '|;&' '\n\n\n' |
    LC_ALL=C awk '{ i = 1; while ($i == "sudo" || $i == "noglob" || $i ~ /^[A-Z_]+=/) i++
      if ($i == "git") print "git " $(i + 1); else if ($i != "") print $i }'
}

# Aliases from YADR and the prezto modules it loads, as "name<tab>definition".
yadr_aliases() {
  local file
  for file in "$YADR"/zsh/prezto/modules/{directory,utility,git,osx,ruby}/{init,alias}.zsh "$YADR"/zsh/*.zsh; do
    case $file in */private.zsh | */p10k.zsh) continue ;; esac
    [ ! -f "$file" ] || sed -nE "s/^[[:space:]]*alias (-g )?'?([^=' ]+)'?=(.*)/\2	\3/p" "$file"
  done
  git config --file "$YADR/git/gitconfig" --get-regexp '^alias\.' 2>/dev/null |
    sed -E 's/^alias\.([^ ]+) (.*)/git \1	\2/'
}

used_aliases() {
  awk -F'\t' -v kept=" $KEPT_ALIASES " -v git=" $KEPT_GIT_ALIASES " '
    NR == FNR { definition[$1] = $2; next }
    $0 in definition { used[$0]++ }
    END { for (name in used) {
      short = name; sub(/^git /, "", short)
      if (index(name == short ? kept : git, " " short " ")) continue
      printf "%5d  %-12s %s\n", used[name], name, definition[name]
    } }' <(yadr_aliases) <(history_commands) | sort -rn
}

# Packages that the old setup or YADR installed and the new one does not use.
OLD_PACKAGES="asdf bat colordiff ctags fasd ghi git gitmoji hub libyaml macvim rbenv reattach-to-user-namespace ruby-build the_silver_searcher tmux universal-ctags vim zsh zsh-completions"

package_report() {
  local dir brewfile package
  dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  brewfile=$(cat "$dir"/Brewfile* 2>/dev/null)
  while read -r package; do
    case " $OLD_PACKAGES " in
    *" $package "*) echo "old  $package" ;;
    *) grep -q "\"$package\"" <<<"$brewfile" || echo "own  $package" ;;
    esac
  done < <(HOMEBREW_NO_AUTO_UPDATE=1 brew leaves 2>/dev/null; HOMEBREW_NO_AUTO_UPDATE=1 brew list --cask 2>/dev/null)
}

report() {
  local packages entry
  echo "# mac-auto-setup inventory"
  echo "macOS $(sw_vers -productVersion), login shell $(dscl . -read "/Users/$(id -un)" UserShell 2>/dev/null | awk '{ print $2 }')"
  yadr_in_use || echo "YADR is not in use here."

  heading "Needs a decision: setup.sh stops and shows this list"
  unported | list

  heading "Carried over to ~/.zshrc"
  custom_zsh | without_secrets | mask | list
  heading "Carried over to ~/.zprofile and ~/.zshenv"
  { zprofile_additions && zshenv_additions; } | without_secrets | mask | list
  heading "Carried over to ~/.gitconfig"
  {
    while IFS= read -r -d '' entry; do
      ! git_entry_portable "$entry" || echo "${entry/$'\n'/ = }"
    done < <(git_additions)
    [ ! -f "$HOME/.gitconfig.user" ] || echo "include ~/.gitconfig.user"
  } | mask | list
  heading "Language versions in ~/.tool-versions (mise reads them too)"
  asdf_tools | list

  heading "Aliases you use that the new setup does not have"
  echo "  Copy the ones you want to keep into ~/.zshrc (times used, name, definition)."
  used_aliases | list

  packages=$(package_report)
  heading "Packages only the old setup needed (nothing is uninstalled)"
  sed -n 's/^old  //p' <<<"$packages" | list
  heading "Your own packages that are not in any Brewfile"
  sed -n 's/^own  //p' <<<"$packages" | list

  heading "Basis"
  echo "  $(history_commands | wc -l | tr -d ' ') commands in the shell history. Keys used inside Vim cannot be seen from here."
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  set -uo pipefail
  report
fi

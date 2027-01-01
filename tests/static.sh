#!/bin/bash
# Fast checks that need no installation: syntax, lint and supply chain rules.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

failed=0
fail() {
  printf 'FAIL %s\n' "$*"
  failed=1
}

scripts=(*.sh lib/*.sh tests/*.sh)
for f in "${scripts[@]}"; do /bin/bash -n "$f" || fail "bash syntax: $f"; done
for f in settings/zsh/*; do zsh -n "$f" || fail "zsh syntax: $f"; done

if command -v shellcheck >/dev/null; then
  shellcheck -x --severity=warning "${scripts[@]}" || fail "shellcheck"
elif [ -n "${CI:-}" ]; then
  fail "shellcheck is missing"
else
  echo "SKIP shellcheck (not installed)"
fi

# Setup scripts must not run remote code that nobody reviewed.
setup_scripts=(*.sh lib/*.sh settings/zsh/*)
grep -nE '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh|(ba|z)?sh -c "?\$\((curl|wget)' \
  "${setup_scripts[@]}" && fail "remote code piped into a shell"
grep -nE 'sudo -S|read -[a-z]*s' "${setup_scripts[@]}" && fail "script handles a password"
grep -nE '^[[:space:]]*tap ' Brewfile* && fail "third-party Homebrew tap"
grep -nE 'uses:' .github/workflows/*.yml | grep -vE '@[0-9a-f]{40}( |$)' &&
  fail "GitHub Action not pinned to a commit"

# inventory.sh must work as a single file, so it repeats what settings/ provides.
kept() { bash -c "source ./inventory.sh; printf '%s\n' \$$1" | sort; }
[ "$(kept KEPT_ALIASES)" = "$(sed -nE "s/^alias (-g )?([^=]+)=.*/\2/p" settings/zsh/zshrc | sort)" ] ||
  fail "KEPT_ALIASES in inventory.sh is out of date"
[ "$(kept KEPT_GIT_ALIASES)" = "$(git config --file settings/git/gitconfig --name-only --get-regexp '^alias\.' | sed 's/^alias\.//' | sort)" ] ||
  fail "KEPT_GIT_ALIASES in inventory.sh is out of date"
[ "$(bash -c 'source ./inventory.sh; echo "$P10K_SHA256"')" = "$(git show c73f660:settings/zsh/p10k.zsh 2>/dev/null | shasum -a 256 | cut -d' ' -f1)" ] ||
  ! git cat-file -e c73f660 2>/dev/null || fail "P10K_SHA256 in inventory.sh is wrong"

[ "$failed" -eq 0 ] && echo "static checks passed"
exit "$failed"

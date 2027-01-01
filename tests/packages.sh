#!/bin/bash
# Checks that every package still exists under the name we use. Installs nothing.
# Catches renamed or discontinued packages before the next clean install does.
set -euo pipefail
cd "$(dirname "$0")/.."

failed=0
fail() {
  printf 'FAIL %s\n' "$*"
  failed=1
}

# check_brew TYPE JQ_LIST JQ_NAME
check_brew() {
  local type=$1 list=$2 name=$3 file token json
  for file in Brewfile Brewfile.apps Brewfile.appstore; do
    for token in $(sed -nE "s/^$type \"([^\"]+)\".*/\1/p" "$file"); do
      if ! json=$(brew info --json=v2 "--${type/brew/formula}" "$token" 2>/dev/null); then
        fail "$file: $token does not exist"
      elif [ "$(jq -r "${list}[0].$name" <<<"$json")" != "$token" ]; then
        fail "$file: $token was renamed to $(jq -r "${list}[0].$name" <<<"$json")"
      elif [ "$(jq -r "${list}[0] | .deprecated or .disabled" <<<"$json")" = true ]; then
        fail "$file: $token is deprecated or disabled"
      else
        echo "ok   $token"
      fi
    done
  done
}

check_brew brew .formulae name
check_brew cask .casks token

while read -r id; do
  json=$(curl -fsS --retry 3 "https://itunes.apple.com/lookup?id=$id&country=jp")
  if [ "$(jq .resultCount <<<"$json")" -eq 0 ]; then
    fail "Brewfile.appstore: $id is not on the App Store"
  else
    echo "ok   $id $(jq -r '.results[0].trackName' <<<"$json")"
  fi
done < <(sed -nE 's/^mas .*id: ([0-9]+).*/\1/p' Brewfile.appstore)

exit "$failed"

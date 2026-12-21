#!/usr/bin/env bash
# Links the rules, skills and reviewer into ~/.claude (or $CLAUDE_CONFIG_DIR),
# for every project on this machine. Safe to run again. Never replaces
# something that is already there and isn't its own link.
set -euo pipefail
shopt -s nullglob
repo=$(cd "$(dirname "$0")" && pwd)
dest=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
status=0
link() {
    local from=$repo/$1 to=$dest/$1
    mkdir -p "$(dirname "$to")"
    if [[ -L $to && $(readlink "$to") == "$from" ]]; then
        echo "ok      $to"
    elif [[ -e $to || -L $to ]]; then
        echo "EXISTS  $to: not replaced; move it away and run this again" >&2
        status=1
    else
        ln -s "$from" "$to"
        echo "linked  $to"
    fi
}
cd "$repo"
for item in rules/*.md agents/*.md skills/*/; do link "${item%/}"; done
exit $status

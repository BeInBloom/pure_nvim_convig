#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
export NVIM_LOG_FILE="$tmp/nvim.log"
for suite in tests/*_test.lua; do
    echo "$suite"
    nvim --headless -i NONE -n -u NONE -l tests/run.lua "$suite"
done

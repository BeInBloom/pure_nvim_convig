#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache"
export NVIM_LOG_FILE="$tmp/nvim.log"
passed=0
failed=0
for suite in tests/*_test.lua; do
    echo "$suite"
    if timeout -k 5s 120s nvim --headless -i NONE -n -u NONE -l tests/run.lua "$suite"; then
        passed=$((passed + 1))
    else
        status=$?
        echo "FAILED $suite (exit $status)" >&2
        failed=$((failed + 1))
    fi
done
printf 'Summary: %d passed, %d failed\n' "$passed" "$failed"
if [ "$failed" -gt 0 ]; then
    exit 1
fi

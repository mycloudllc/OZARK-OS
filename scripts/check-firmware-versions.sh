#!/bin/sh
# Fails if a module's firmware changed since its version number last did.
#
# The radio offers a module an update only when the bundled firmware's
# version is newer than the one the module reports, so firmware changed
# without a new FW_VERSION never reaches the boards (Candy Cane, in 3.1.0).
# For each firmware (a folder with a platformio.ini that sets FW_VERSION):
# its files now against the commit that last changed FW_VERSION.
set -eu
cd "$(git rev-parse --show-toplevel)"
status=0
for ini in $(git ls-files '*platformio.ini'); do
    grep -q 'FW_VERSION' "$ini" || continue
    dir=$(dirname "$ini")
    version=$(sed -n 's/.*FW_VERSION=\\"\([^\\]*\)\\".*/\1/p' "$ini" | head -n 1)
    since=$(git log -1 --format=%H -G 'FW_VERSION' -- "$ini")
    [ -n "$since" ] || continue
    # The firmware's own files (not docs); the ini itself counts, but only
    # when something other than the version changed in it
    changed=$(git diff --name-only "$since" HEAD -- "$dir" | grep -v -E '\.md$' || true)
    if [ -n "$changed" ]; then
        echo "::error file=$ini::$dir changed since FW_VERSION $version was set ($(git log -1 --format=%h "$since")): raise FW_VERSION so the radio offers the update." >&2
        echo "$changed" | sed 's/^/    /' >&2
        status=1
    else
        echo "$dir: FW_VERSION $version covers its files"
    fi
done
exit $status

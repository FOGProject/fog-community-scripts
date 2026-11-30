#!/bin/bash
#
# Pins that copybacktrunk.sh drops FOG's cached class file lists on deploy.
#
# Why this exists
# ---------------
# FOG maps each class name to its file and caches that map for 300 seconds in
# <FOG_BASE_DIR>/cache (srcmap.*.json, pluginsrc.*.json, and the older
# filelist.*.json). installfog.sh deletes all three on every install.
# copybacktrunk.sh did not. So a deploy that added a class within 300 seconds
# of the last rebuild was served the old map, and the new class "did not
# exist": on 2026-11-29 a Boot PIN branch answered DELETE /bootpin/{id} with a
# 500, "Class \"BootPin\" does not exist", on a second deploy minutes after the
# first. The branch was fine.
#
# The function is extracted from the shipped script and run against a temp
# tree with sudo stubbed out. No webroot, no /opt/fog, no real sudo.
#
# Usage: bash test-class-file-lists-cleared.sh
# Exit 0 = pass, 1 = fail.

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/CopyBackTrunk/copybacktrunk.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

pass=0
fail=0
ok() { echo "  ok    $*"; pass=$((pass + 1)); }
no() { echo "  FAIL  $*"; fail=$((fail + 1)); }

# Anchored on its own opening and on a closing brace in column 1, which is how
# the file writes it.
fn="$(awk '/^clearClassFileLists\(\) \{$/,/^\}$/' "$script")"
if [[ -z $fn ]]; then
    echo "FAIL: clearClassFileLists() not found in copybacktrunk.sh." >&2
    echo "      The deploy no longer clears the class file lists, or it was" >&2
    echo "      renamed and this test now proves nothing." >&2
    exit 1
fi

# The function existing proves nothing if the deploy never runs it. Column 1,
# so the definition line and a commented-out call do not count.
if [[ $(grep -c '^clearClassFileLists$' "$script") -eq 1 ]]; then
    ok "copybacktrunk.sh calls clearClassFileLists exactly once"
else
    no "copybacktrunk.sh calls clearClassFileLists exactly once"
fi

# It must run before the web services restart, or the first request after the
# restart can still be served the old map.
call=$(grep -n '^clearClassFileLists$' "$script" | head -n 1 | cut -d: -f1)
reload=$(grep -n 'systemctl restart "\$svc"' "$script" | head -n 1 | cut -d: -f1)
if [[ -n $call && -n $reload && $call -lt $reload ]]; then
    ok "the lists are cleared before the web services restart"
else
    no "the lists are cleared before the web services restart"
fi

# Build a fake install: a webroot whose fogpaths.php names a base dir, and a
# cache dir holding the three lists plus a file that must survive.
setup() {
    local base="$1"
    webroot="$work/web"
    rm -rf "$webroot" "$work/base" "$work/opt"
    mkdir -p "$webroot/commons" "$base/cache"
    touch "$base/cache/srcmap.abc.json" "$base/cache/pluginsrc.def.json" \
        "$base/cache/filelist.ghi.json" "$base/cache/settings.flush"
}

# sudo is stubbed to run the command as this user.
# sudo is stubbed. Anything but rm runs as this user (the function's sed only
# reads). rm is the dangerous call: the function's fallback names the REAL
# /opt/fog, and a broken parse would reach it in every case below. So every
# rm is recorded, and its arguments are deleted only when they sit inside
# $work. A path outside $work is never deleted, whatever the function does.
calls="$work/calls"
sudo() {
    if [[ $1 != rm ]]; then
        "$@"
        return
    fi
    echo "$*" >> "$calls"
    shift
    local arg
    for arg in "$@"; do
        [[ $arg == "$work"/* ]] && command rm -f -- "$arg"
    done
    return 0
}

eval "$fn"

# 1. fogpaths.php names a base dir: that dir's lists go, the flush signal stays.
setup "$work/base"
printf "<?php\n/**\n * header\n */\ndefine('FOG_BASE_DIR', '%s');\n" \
    "$work/base" > "$webroot/commons/fogpaths.php"
clearClassFileLists
left=$(ls "$work/base/cache")
if [[ $left == settings.flush ]]; then
    ok "the three lists are removed from the FOG_BASE_DIR cache"
else
    no "the three lists are removed from the FOG_BASE_DIR cache (left: $left)"
fi

# 2. No fogpaths.php: the function falls back to /opt/fog, and the deploy does
# not abort, even under set -e and pipefail. The stub above records the rm
# and deletes nothing outside $work, so the real /opt/fog is never touched.
setup "$work/base"
rm -f "$webroot/commons/fogpaths.php"
: > "$calls"
# Run OUTSIDE an if: bash ignores set -e inside an if condition, so
# `if (set -e; f)` would pass whether or not f aborts.
(set -e; clearClassFileLists) 2>/dev/null
rc=$?
if [[ $rc -eq 0 ]]; then
    ok "a missing fogpaths.php does not fail the deploy"
else
    no "a missing fogpaths.php does not fail the deploy"
fi
# The shell expands each glob before sudo sees it, so on a box that has the
# files the record holds real names. Match the path prefixes, not the globs.
if grep -q '^rm -f ' "$calls" \
    && grep -q ' /opt/fog/cache/srcmap\.' "$calls" \
    && grep -q ' /opt/fog/cache/pluginsrc\.' "$calls" \
    && grep -q ' /opt/fog/cache/filelist\.' "$calls"; then
    ok "with no fogpaths.php the lists are cleared under /opt/fog"
else
    no "with no fogpaths.php the lists are cleared under /opt/fog (got: $(cat "$calls"))"
fi

echo
echo "$pass passed, $fail failed"
[[ $fail -eq 0 ]]

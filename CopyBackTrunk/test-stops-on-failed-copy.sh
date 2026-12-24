#!/bin/bash
#
# A failed rsync stops the deploy before it replaces the config or restarts a
# service, and a webroot that is a symlink deploys to the folder behind it.
# Every privileged command goes to a stub, so this test changes nothing.
#
cd "$(dirname "$0")" || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/real" "$tmp/repo/packages/web/src" "$tmp/home"
ln -s "$tmp/real" "$tmp/link"
echo '<?php' > "$tmp/template.php"
cat > "$tmp/bin/sudo" <<'STUB'
#!/bin/bash
echo "$*" >> "$CALLS"
[[ $1 == rsync ]] && exit "$RSYNC_STATUS"
exit 1
STUB
printf '#!/bin/bash\nexit 1\n' | tee "$tmp/bin/curl" "$tmp/bin/systemctl" > "$tmp/bin/mysql"
chmod +x "$tmp"/bin/*
fail=0
check() { if [[ $2 == "$3" ]]; then echo "ok   $1"; else echo "FAIL $1 (got $2, want $3)"; fail=1; fi; }
run() {
    : > "$tmp/calls"
    env -i HOME="$tmp/home" PATH="$tmp/bin:$PATH" CALLS="$tmp/calls" RSYNC_STATUS="$1" \
        webroot="$tmp/link" webuser="$(id -un)" fogsettings="$tmp/none" schemaupdate=0 \
        timeout 60 bash ./copybacktrunk.sh "$tmp/repo" "$tmp/template.php" "" > "$tmp/out" 2>&1 < /dev/null
    status=$?
    after=$(awk 'seen {n++} /^rsync /{seen=1} END {print n+0}' "$tmp/calls")
    target=$(awk '/^rsync /{print $NF}' "$tmp/calls")
}
run 23
check 'a failed copy exits 1' "$status" 1
check 'a failed copy runs no privileged command after it' "$after" 0
check 'a failed copy says so' "$(grep -c 'rsync failed (exit 23)' "$tmp/out")" 1
check 'a webroot link deploys to the real folder' "$target" "$(readlink -f "$tmp/real")"
run 24
check 'a vanished source file does not stop the deploy' "$([[ $after -gt 0 ]] && echo yes)" yes
run 0
check 'a good copy goes on' "$([[ $after -gt 0 ]] && echo yes)" yes
for f in service/ipxe/arm_dtbs.tar.gz client/FOGService.msi client/SmartInstaller.exe; do
    check "the deploy keeps $f" "$(grep -c -- "--exclude=$f " "$tmp/calls")" 1
done
exit $fail

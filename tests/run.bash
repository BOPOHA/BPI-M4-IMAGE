#!/usr/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -Eeuo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$repo"
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
count=0
pass() { count=$((count+1)); printf 'ok %s - %s\n' "$count" "$1"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
reject() { if ( "$@" ) >"$scratch/rejected.log" 2>&1; then fail "unexpected success: $*"; fi; }
lock=$scratch/lock.json
cp inputs.image.lock.json "$lock"
scripts/validate-release-lock.bash "$lock"
pass 'valid signed release lock shape'
for mutation in \
 '.copr.key_url="http://example.org/key"' \
 '.copr.key_sha256="bad"' \
 '.project_packages[0].origin="copr:other/bpi-m4"' \
 '.packages[0].filename="../escape.rpm"' \
 '.project_packages[0].name="bpi-m4-spi"' \
 '.project_packages += [.project_packages[0]]' \
 '.packages[1].filename=.packages[0].filename'; do
    jq "$mutation" "$lock" >"$scratch/bad-lock.json"
    reject scripts/validate-release-lock.bash "$scratch/bad-lock.json"
    pass "reject release mutation: $mutation"
done
request=$scratch/request.json
scripts/prepare-image-request.bash --lock inputs.image.lock.json --write-request "$request"
# Frozen historical UUIDv5 vector: the input lock seed hash used for the saved image.
# Compare both layout/config and UUID against the previously validated artifact.
jq -e --slurpfile baseline docs/validation.json \
  ' .config == ($baseline[0].config | del(.jobs)) and .lock_sha256 == $baseline[0].input_lock_sha256' "$request" >/dev/null
pass 'provisioning and UUIDv5 match the validated image exactly'
for mutation in '.uart_root_autologin="false"' '.username="bad user"' \
 '.ssh_authorized_keys=["ssh-ed25519 bad\nkey"]' '.root_size_mib=512' '.extra=true' '.root_uuid="invalid"'; do
    jq "$mutation" config/example.json >"$scratch/bad-config.json"
    reject scripts/prepare-image-request.bash --config "$scratch/bad-config.json" --lock "$lock" --write-request "$request"
    pass "reject provisioning mutation: $mutation"
done
printf 'ssh-ed25519 AAAA example\n' >"$scratch/key.pub"
scripts/prepare-image-request.bash --lock "$lock" --ssh-key "$scratch/key.pub" --write-request "$request"
jq -e '.config.ssh_authorized_keys == ["ssh-ed25519 AAAA example"]' "$request" >/dev/null
pass 'public key file provisioning'
# Failed/running/foreign builds must leave the input lock untouched, with no network.
mkdir "$scratch/bin"
cat >"$scratch/bin/curl" <<'STUB'
#!/usr/bin/bash
set -euo pipefail
output=
while (( $# )); do
    if [[ $1 == -o ]]; then output=$2; shift 2; else shift; fi
done
jq -n --arg state "$BPI_TEST_STATE" --arg owner "$BPI_TEST_OWNER" \
 '{state:$state,ownername:$owner,projectname:"bpi-m4"}' >"$output"
STUB
chmod +x "$scratch/bin/curl"
cp "$lock" "$scratch/original.json"
for state in failed running succeeded; do
    owner=vorona
    [[ $state != succeeded ]] || owner=other
    reject env PATH="$scratch/bin:$PATH" BPI_TEST_STATE="$state" BPI_TEST_OWNER="$owner" \
        scripts/refresh-copr-lock.bash --lock "$lock" 1
    cmp "$lock" "$scratch/original.json"
    pass "COPR $state/$owner cannot replace lock"
done
# The lock no longer requires package byte hashes; identity and key pins remain.
jq 'del(.packages[].sha256, .project_packages[].sha256)' "$lock" >"$scratch/signature-lock.json"
scripts/validate-release-lock.bash "$scratch/signature-lock.json"
pass 'signed RPM lock does not require per-package hashes'
reject ./build-image --boot-mode sd
reject ./build-image --profile media
reject scripts/prepare-image-request.bash --jobs 8
reject scripts/prepare-image-request.bash --preset media
pass 'removed legacy and unused options are rejected'
# Exercise real signature checks when the normal signed build cache is available.
package=$(jq -r '.packages[] | select(.filename | startswith("filesystem-")) | .filename' "$lock")
if [[ -f cache/rpms/$package && -f cache/keys/fedora-45.asc && -f cache/keys/copr.asc ]]; then
    source scripts/lib/release.bash
    mkdir "$scratch/fedora-db" "$scratch/copr-db"
    rpm --dbpath "$scratch/fedora-db" --import cache/keys/fedora-45.asc
    rpm --dbpath "$scratch/copr-db" --import cache/keys/copr.asc
    verify_rpm "$scratch/fedora-db" "cache/rpms/$package"
    reject verify_rpm "$scratch/copr-db" "cache/rpms/$package"
    cp "cache/rpms/$package" "$scratch/corrupt.rpm"
    truncate -s -1 "$scratch/corrupt.rpm"
    reject verify_rpm "$scratch/fedora-db" "$scratch/corrupt.rpm"
    pass 'RPM signatures reject wrong signers and damaged payloads'
fi
# All flash tests use ordinary files and fabricated device metadata.
source scripts/flash-sd.bash
image="$scratch/SD image.raw"
truncate -s $((4194304+512)) "$image"
digest=$(sha256sum "$image" | cut -d ' ' -f1)
printf '%s  %s\n' "$digest" "${image##*/}" >"$image.sha256"
check_image "$image" >/dev/null
cp "$image" "$scratch/readback"
printf 'unused tail' >>"$scratch/readback"
verify_readback "$scratch/readback" "$(stat -c %s "$image")" "$digest" >/dev/null 2>&1
pass 'direct readback ignores bytes beyond the image, including partial final block'
printf X | dd of="$scratch/readback" bs=1 conv=notrunc status=none
reject verify_readback "$scratch/readback" "$(stat -c %s "$image")" "$digest"
truncate -s 512 "$scratch/readback"
reject verify_readback "$scratch/readback" "$(stat -c %s "$image")" "$digest"
pass 'corrupt and short reads fail'
cp "$image" "$scratch/readback"
reject bash -c 'source "$1"; dd() { command dd "$@"; return 1; }; verify_readback "$2" "$3" "$4"' \
    test "$repo/scripts/flash-sd.bash" "$scratch/readback" "$(stat -c %s "$image")" "$digest"
pass 'read errors fail even if emitted bytes match'
printf X | dd of="$image" bs=1 conv=notrunc status=none
reject check_image "$image"
printf '%s  another.raw\n' "$digest" >"$image.sha256"
reject check_image "$image"
pass 'tampered source and wrong checksum filename fail'
disk='{"blockdevices":[{"name":"/dev/flash-test","type":"disk","size":8192,"ro":false,"mountpoints":[null]}]}'
check_device_info /dev/flash-test 8192 "$disk"
for mutation in '.blockdevices[0].type="part"' '.blockdevices[0].size=4096' \
 '.blockdevices[0].ro=true' '.blockdevices[0].mountpoints=["/"]' \
 '.blockdevices[0].children=[{name:"/dev/flash-test1",mountpoints:["[SWAP]"]}]'; do
    reject check_device_info /dev/flash-test 8192 "$(jq "$mutation" <<<"$disk")"
done
pass 'partitions, mounted disks, swap, readonly and undersized targets fail'
truncate -s 8192 "$image"
digest=$(sha256sum "$image" | cut -d ' ' -f1)
printf '%s  %s\n' "$digest" "${image##*/}" >"$image.sha256"
printf keep >"$scratch/target"
reject scripts/flash-sd.bash "$image" "$scratch/target"
[[ $(cat "$scratch/target") == keep ]] || fail 'ordinary target changed'
pass 'regular files are never flash targets'
printf '%s Bash regression checks passed.\n' "$count"

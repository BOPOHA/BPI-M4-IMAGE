#!/usr/bin/bash
# Operator-only whole-SD write followed by an uncached SHA256 read-back.
set -Eeuo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C

die() { echo "$*" >&2; exit 1; }

check_image() {
    local image=$1 checksum
    [[ -f $image && -r $image ]] || die "Missing readable image: $image; build it first."
    [[ -f $image.sha256 ]] || die "Missing checksum: $image.sha256"
    checksum=$(cat -- "$image.sha256")
    expected_digest=${checksum:0:64}
    [[ $expected_digest =~ ^[0-9a-f]{64}$ && $checksum == "$expected_digest  ${image##*/}" ]] ||
        die 'Checksum sidecar must name this image and contain one SHA256.'
    (cd -- "$(dirname -- "$image")"; sha256sum --check --strict -- "${image##*/}.sha256") ||
        die 'Source image checksum failed; nothing written.'
    image_bytes=$(stat -c %s -- "$image")
    (( image_bytes > 0 && image_bytes % 512 == 0 )) || die 'Image size must be a positive multiple of 512 bytes.'
}

check_device_info() {
    local device=$1 bytes=$2 info=$3
    jq -e --arg device "$device" --argjson bytes "$bytes" '
        (.blockdevices | length) == 1 and
        (.blockdevices[0] | .name == $device and .type == "disk" and
            .ro == false and .size >= $bytes) and
        all(.blockdevices[] | recurse(.children[]?) | .mountpoints[]?; . == null)
    ' <<<"$info" >/dev/null ||
        die 'Target must be a writable whole disk, large enough for the image, with no mounted filesystems or swap.'
    local node
    while IFS= read -r node; do
        compgen -G "/sys/class/block/${node##*/}/holders/*" >/dev/null &&
            die "Target is in use by another block device: $node"
    done < <(jq -r '.blockdevices[] | recurse(.children[]?) | .name' <<<"$info")
    return 0
}

verify_readback() {
    local device=$1 bytes=$2 expected=$3 actual
    echo "Reading back $bytes bytes directly from $device..."
    if ! actual=$(dd if="$device" bs=4M count="$bytes" iflag=direct,fullblock,count_bytes status=progress | sha256sum); then
        die 'SD read-back failed; verification did not pass.'
    fi
    actual=${actual%% *}
    [[ $actual == "$expected" ]] ||
        die "SD checksum mismatch: expected $expected, read $actual. Do not use this flash."
    echo "VERIFIED: $device matches the image SHA256 ($expected)."
}

main() {
    (( $# == 2 )) || die 'Usage: flash-sd.bash IMAGE DEVICE (or make flash-media DEVICE=/dev/SD)'
    local image=$1 device=$2 info access=${FLASH_SUDO:-auto}
    [[ -n $device ]] || die 'Set DEVICE to the whole SD disk, for example: make flash-media DEVICE=/dev/sdb'
    [[ $access == auto || $access == never ]] || die 'FLASH_SUDO must be auto or never.'
    image=$(realpath -m -- "$image")
    check_image "$image"
    [[ -b $device ]] || die "Not a block device: $device"
    device=$(realpath -- "$device")
    info=$(lsblk --json --bytes --paths --output NAME,TYPE,SIZE,RO,MOUNTPOINTS -- "$device")
    check_device_info "$device" "$image_bytes" "$info"
    if [[ ! -r $device || ! -w $device ]]; then
        die "No device access. Operator must run sudo manually in a dedicated terminal."
    fi
    # Coordinate with other flash jobs and udev while rechecking mount state.
    local device_fd
    exec {device_fd}<>"$device"
    flock --exclusive --nonblock "$device_fd" || die 'Device is locked by another process.'
    info=$(lsblk --json --bytes --paths --output NAME,TYPE,SIZE,RO,MOUNTPOINTS -- "$device")
    check_device_info "$device" "$image_bytes" "$info"
    lsblk --bytes --output NAME,SIZE,MODEL,SERIAL,MOUNTPOINTS -- "$device"
    echo "Overwriting $device with $image ($image_bytes bytes)..."
    # No noerror/sync padding: every write or fsync failure aborts verification.
    dd if="$image" of="$device" bs=4M oflag=direct conv=fsync,notrunc status=progress ||
        die 'SD write or fsync failed; verification did not pass.'
    verify_readback "$device" "$image_bytes" "$expected_digest"
    echo 'Remove the card, insert it into the powered-off board and cold boot with SW2=0.'
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi

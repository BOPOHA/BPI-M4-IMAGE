#!/usr/bin/env bash
set -euo pipefail

# SPDX-License-Identifier: GPL-2.0-or-later
# Build through make as your user, or run manually as root on Fedora.
# Builds an aarch64 Fedora/BPI-M4 SD image.
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
IMAGE=${1:-out/fedora-bpi-m4.img}
RELEASE=${RELEASE:-45}
IMAGE_SIZE=${IMAGE_SIZE:-1G}
parse_extra_packages() {
    extra_packages=()
    [[ ${EXTRA_PACKAGES:-} != *$'\n'* && ${EXTRA_PACKAGES:-} != *$'\r'* ]] || {
        echo 'EXTRA_PACKAGES must be one line of package names.' >&2
        exit 2
    }
    read -r -a extra_packages <<<"${EXTRA_PACKAGES:-}"
    for package in "${extra_packages[@]}"; do
        [[ $package =~ ^[[:alnum:]][[:alnum:]_.+-]*$ ]] || {
            echo 'EXTRA_PACKAGES must contain package names, without options or paths.' >&2
            exit 2
        }
    done
}
parse_extra_packages
[[ $EUID == 0 ]] || { echo 'Run through make or as root.' >&2; exit 1; }
# Keep generated host files owned by the user; image filesystem ownership is separate.
owner="${SUDO_UID:-$(stat -c %u "$SCRIPT_DIR/Makefile")}:${SUDO_GID:-$(stat -c %g "$SCRIPT_DIR/Makefile")}"
output_dir=$(realpath -m -- "$(dirname -- "$IMAGE")")
mkdir -p -- "$output_dir"
repo_out="$SCRIPT_DIR/out"; parent="$output_dir"
while [[ $parent == "$repo_out" || $parent == "$repo_out/"* ]]; do
    chown -- "$owner" "$parent"
    parent=$(dirname -- "$parent")
done
if [[ -f $IMAGE && -s $IMAGE ]]; then
    chown -h -- "$owner" "$IMAGE"
    printf 'Using existing image: %s\n' "$IMAGE"
    exit 0
fi
# QEMU binfmt is needed for ARM64 scriptlets when building on Intel/AMD.
if [[ $(uname -m) != aarch64 ]]; then
    if ! grep -q '^enabled$' /proc/sys/fs/binfmt_misc/qemu-aarch64 2>/dev/null; then
        echo 'Enable QEMU first: sudo systemctl restart systemd-binfmt' >&2
        exit 1
    fi
fi
ROOTFS=$(mktemp -d)
LOOP=
TEMP_IMAGE=
BUILD_COMPLETE=0

cleanup() {
    status=$?
    trap - EXIT
    sync || status=1
    for path in run dev sys proc; do
        if mountpoint -q "$ROOTFS/$path"; then umount -R "$ROOTFS/$path" || status=1; fi
    done
    if mountpoint -q "$ROOTFS"; then umount "$ROOTFS" || status=1; fi
    if [[ -n $LOOP ]]; then
        if losetup -d "$LOOP"; then LOOP=; else status=1; fi
    fi
    rmdir "$ROOTFS" || status=1
    if (( status == 0 && BUILD_COMPLETE )); then
        # Rename only after all mounts and the loop device are released.
        # A second build must not replace an image that already exists.
        if sync -f "$TEMP_IMAGE" && mv -nT -- "$TEMP_IMAGE" "$IMAGE" &&
           [[ ! -e $TEMP_IMAGE ]]; then
            TEMP_IMAGE=
            sync -f "$output_dir" || status=1
            printf 'Created %s.\n' "$IMAGE"
        else
            echo 'Could not save the completed image.' >&2
            status=1
        fi
    elif (( status == 0 )); then
        status=1
    fi
    # Keep the file if cleanup could not release its mounts or loop device.
    if [[ -n $TEMP_IMAGE && -z $LOOP ]] && ! mountpoint -q "$ROOTFS"; then
        rm -f -- "$TEMP_IMAGE" || status=1
    fi
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Build beside the final image. Failed builds cannot become reusable images.
TEMP_IMAGE=$(mktemp -- "$IMAGE.XXXXXX.tmp")
chown -- "$owner" "$TEMP_IMAGE"
truncate -s "$IMAGE_SIZE" "$TEMP_IMAGE"
LOOP=$(losetup --find --show --partscan "$TEMP_IMAGE")
# MBR: one ext4 root partition starting at 1 MiB.
printf 'label: dos\nstart=2048, type=83\n' | sfdisk "$LOOP"
partx --update "$LOOP"
udevadm settle
mkfs.ext4 -F "${LOOP}p1"
mount "${LOOP}p1" "$ROOTFS"
mkdir -p "$ROOTFS"/{boot,proc,sys,dev,run}
for path in proc sys dev; do
    mount --rbind "/$path" "$ROOTFS/$path"
    mount --make-rslave "$ROOTFS/$path"
done
mount -t tmpfs tmpfs "$ROOTFS/run"

# Bootstrap the image's standard Fedora repositories and signing keys.
# reposdir is host-relative here; later transactions use installroot defaults.
dnf --installroot="$ROOTFS" --releasever="$RELEASE" --forcearch=aarch64 \
    --setopt=reposdir=/etc/yum.repos.d,/etc/distro.repos.d,/usr/share/dnf5/repos.d \
    --repo=fedora,updates --setopt=install_weak_deps=False --nogpgcheck \
    -y install fedora-release fedora-repos fedora-gpg-keys

# Fedora configuration comes from its RPMs; add only the board COPR repository.
install -Dm0644 "$SCRIPT_DIR/system-config/etc/yum.repos.d/bpi-m4.repo" \
    "$ROOTFS/etc/yum.repos.d/bpi-m4.repo"

# Normal image repositories supply their default GPG verification settings.
dnf --installroot="$ROOTFS" --releasever="$RELEASE" --forcearch=aarch64 \
    --repo=fedora,updates,bpi-m4 --setopt=install_weak_deps=False -y install \
    bash systemd-sysusers systemd systemd-udev dnf5 NetworkManager chrony sudo shadow-utils \
    util-linux procps-ng coreutils e2fsprogs cloud-utils-growpart \
    bpi-m4-board-support bpi-m4-sd-boot bpi-m4-kernel "${extra_packages[@]}"
printf 'UUID=%s / ext4 defaults,noatime 0 1\n' \
    "$(blkid -s UUID -o value "${LOOP}p1")" >"$ROOTFS/etc/fstab"
# Basic Server provisioning; all executable payloads come from RPMs.
chroot "$ROOTFS" useradd --create-home --groups wheel --shell /bin/bash fedora
chroot "$ROOTFS" usermod --lock fedora
chroot "$ROOTFS" usermod --lock root
# The optional desktop RPM supplies its image setup procedure.
if [[ -x $ROOTFS/usr/libexec/bpi-m4-image-setup ]]; then
    "$ROOTFS/usr/libexec/bpi-m4-image-setup" "$ROOTFS"
fi
# Packages and accounts exist before applying the default configuration.
cp -a --no-preserve=ownership "$SCRIPT_DIR/system-config/." "$ROOTFS/"
install -d -m 0700 "$ROOTFS/home/fedora/.ssh"
: >"$ROOTFS/etc/machine-id"
rm -f "$ROOTFS"/etc/ssh/ssh_host_* "$ROOTFS/var/lib/systemd/random-seed"
# Personal files take precedence; no later package transaction overwrites them.
if [[ -d $SCRIPT_DIR/user-config ]]; then
    cp -a --no-preserve=ownership "$SCRIPT_DIR/user-config/." "$ROOTFS/"
fi
# Apply native service policy after user-config so its presets take precedence.
systemctl --root="$ROOTFS" preset-all
# Laptop UIDs must not become image ownership; secure SSH and NM files last.
chroot "$ROOTFS" chown -R fedora:fedora /home/fedora
for ssh_dir in "$ROOTFS"/home/*/.ssh "$ROOTFS/root/.ssh"; do
    [[ -d $ssh_dir ]] || continue
    chmod 0700 "$ssh_dir"
    if [[ -f $ssh_dir/authorized_keys ]]; then chmod 0600 "$ssh_dir/authorized_keys"; fi
done
for connection in "$ROOTFS"/etc/NetworkManager/system-connections/*; do
    [[ -f $connection ]] || continue
    chmod 0600 "$connection"
done
chmod 0440 "$ROOTFS/etc/sudoers.d/10-bpi-m4"
# Keep only installed files, not downloaded RPMs, in the image.
rm -rf -- "$ROOTFS/var/cache/dnf" "$ROOTFS/var/cache/libdnf5"
BUILD_COMPLETE=1

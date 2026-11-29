#!/usr/bin/env bash
set -euo pipefail

# SPDX-License-Identifier: GPL-2.0-or-later
# Run manually as root on Fedora. Builds an aarch64 Fedora/BPI-M4 SD image.
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
IMAGE=${1:-out/fedora-bpi-m4.img}
RELEASE=${RELEASE:-45}
IMAGE_SIZE=${IMAGE_SIZE:-1G}
USERNAME=${USERNAME:-fedora}
SSH_KEY=${SSH_KEY:-}
UART_AUTOLOGIN=${UART_AUTOLOGIN:-1}
[[ $EUID == 0 ]] || { echo 'Run manually as root.' >&2; exit 1; }
# QEMU binfmt is needed for ARM64 scriptlets when building on Intel/AMD.
if [[ $(uname -m) != aarch64 ]]; then
    if ! grep -q '^enabled$' /proc/sys/fs/binfmt_misc/qemu-aarch64 2>/dev/null; then
        echo 'Enable QEMU first: sudo systemctl restart systemd-binfmt' >&2
        exit 1
    fi
fi
ROOTFS=$(mktemp -d)
LOOP=

cleanup() {
    status=$?
    trap - EXIT
    sync || status=1
    for path in run dev sys proc ''; do
        if mountpoint -q "$ROOTFS/$path"; then umount -R "$ROOTFS/$path" || status=1; fi
    done
    if [[ -n $LOOP ]]; then losetup -d "$LOOP" || status=1; fi
    rmdir "$ROOTFS" || status=1
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# Use a new file; do not overwrite an existing image.
mkdir -p -- "$(dirname -- "$IMAGE")"
(set -o noclobber; : >"$IMAGE")
truncate -s "$IMAGE_SIZE" "$IMAGE"
LOOP=$(losetup --find --show --partscan "$IMAGE")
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

# Only repository definitions are needed before installing packages.
mkdir -p "$ROOTFS/etc/yum.repos.d"
cp -a --no-preserve=ownership "$SCRIPT_DIR/system-config/etc/yum.repos.d/." \
    "$ROOTFS/etc/yum.repos.d/"

# DNF initializes the target RPM database during the first installation.
dnf_root() {
    dnf --installroot="$ROOTFS" --releasever="$RELEASE" --forcearch=aarch64 \
        --setopt=reposdir="$ROOTFS/etc/yum.repos.d" --repo=fedora,bpi-m4 \
        --setopt=install_weak_deps=False --setopt=gpgcheck=0 --setopt='*.gpgcheck=0' "$@"
}
dnf_root -y install fedora-release fedora-repos fedora-gpg-keys

dnf_root -y install \
    bash systemd-sysusers systemd systemd-udev dnf5 NetworkManager chrony sudo shadow-utils \
    util-linux procps-ng coreutils e2fsprogs cloud-utils-growpart \
    bpi-m4-board-support bpi-m4-sd-boot bpi-m4-kernel
printf 'UUID=%s / ext4 defaults,noatime 0 1\n' \
    "$(blkid -s UUID -o value "${LOOP}p1")" >"$ROOTFS/etc/fstab"
# Basic Server provisioning; all executable payloads come from RPMs.
chroot "$ROOTFS" useradd --create-home --groups wheel --shell /bin/bash "$USERNAME"
chroot "$ROOTFS" usermod --lock "$USERNAME"
chroot "$ROOTFS" usermod --lock root
# Packages and accounts exist before applying the default configuration.
cp -a --no-preserve=ownership "$SCRIPT_DIR/system-config/." "$ROOTFS/"
sed -i "s/@USERNAME@/$USERNAME/g" "$ROOTFS/etc/sudoers.d/10-bpi-m4"
if [[ $UART_AUTOLOGIN != 1 ]]; then
    rm -f "$ROOTFS/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf"
fi
install -d -m 0700 "$ROOTFS/home/$USERNAME/.ssh"
if [[ -n $SSH_KEY ]]; then
    cp -- "$SSH_KEY" "$ROOTFS/home/$USERNAME/.ssh/authorized_keys"
fi
: >"$ROOTFS/etc/machine-id"
rm -f "$ROOTFS"/etc/ssh/ssh_host_* "$ROOTFS/var/lib/systemd/random-seed"
systemctl --root="$ROOTFS" enable sshd NetworkManager chronyd serial-getty@ttyS0.service
systemctl --root="$ROOTFS" mask fstrim.timer
systemctl --root="$ROOTFS" set-default multi-user.target
# Personal files take precedence; no later package transaction overwrites them.
if [[ -d $SCRIPT_DIR/user-config ]]; then
    cp -a --no-preserve=ownership "$SCRIPT_DIR/user-config/." "$ROOTFS/"
fi
# Laptop UIDs must not become image ownership; secure SSH and NM files last.
chroot "$ROOTFS" chown -R "$USERNAME:$USERNAME" "/home/$USERNAME"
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
sync
printf 'Created %s; cleanup will unmount partitions and detach the loop device.\n' "$IMAGE"

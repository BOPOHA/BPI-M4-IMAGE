#!/usr/bin/bash
# Runs only inside the private libguestfs appliance, as its internal root.
set -Eeuo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 022
[[ $EUID == 0 && -d /sysroot/tmp/direct-inputs ]] || { echo 'Run through build-image-direct.bash, not on the host.' >&2; exit 1; }
root=/sysroot
repo=$root/tmp/direct-inputs
manifest=$repo/manifest.json
profile=$(jq -r '.config.preset' "$manifest")
boot_mode=$(jq -r '.boot_mode // "sd"' "$manifest")
username=$(jq -r '.config.username' "$manifest")
hostname=$(jq -r '.config.hostname' "$manifest")
uart=$(jq -r '.config.uart_root_autologin' "$manifest")
size=$(jq -r '.config.root_size_mib' "$manifest")
root_uuid=$(jq -r '.layout.root_uuid' "$manifest")
scratch=$(mktemp -d /tmp/direct-install.XXXXXXXX)
report=$scratch/report
boot=$scratch/boot
mkdir "$report" "$boot"
cd "$repo"
mapfile -t fedora < <(jq -r '.inputs.packages[].filename | "cache/rpms/" + .' "$manifest")
mapfile -t project < <(jq -r '.project_packages[].path' "$manifest")
mapfile -t names < <(jq -r '.project_packages[].name' "$manifest")
mounts=()
die() { echo "$*" >&2; exit 1; }
mount_target() { mount "$@"; mounts+=("${@: -1}"); }
target() { chroot "$root" "$@"; }
cleanup() {
    status=$?
    trap - EXIT
    set +e
    clean=1
    for ((i=${#mounts[@]}-1; i>=0; i--)); do
        umount "${mounts[i]}" || { status=1; clean=0; }
    done
    tar -C "$report" -cf "$root/tmp/direct-reports.tar" .
    (( clean == 0 )) || rm -rf "$scratch"
    exit "$status"
}
trap cleanup EXIT
mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
cat /usr/lib/binfmt.d/qemu-aarch64-static.conf >/proc/sys/fs/binfmt_misc/register
mount_target /dev/sda1 "$boot"
# RPM 6 needs target bash/sysusers before its first complete transaction.
# These seven payloads are subsequently installed and owned by the full DNF transaction.
mkdir -p "$root/etc"
: >"$root/etc/resolv.conf"
for name in filesystem glibc libgcc ncurses-libs bash systemd-shared systemd-sysusers; do
    filename=$(jq -er --arg name "$name" '.inputs.packages[] | select(.filename | startswith($name + "-")) |
        select(.filename | test("^" + $name + "-[0-9]")) | .filename' "$manifest")
    rpm2cpio "cache/rpms/$filename" | (cd "$root"; cpio --quiet -idm --no-absolute-filenames --no-preserve-owner)
done
mkdir -p "$root"/{dev,proc,sys,run}
mount_target -t tmpfs -o mode=0755 tmpfs "$root/dev"
for device in null zero random urandom; do
    touch "$root/dev/$device"
    mount_target --bind "/dev/$device" "$root/dev/$device"
done
mount_target -t proc proc "$root/proc"
mount_target -t tmpfs -o mode=0755 tmpfs "$root/run"
target /bin/sh -c true
target /usr/bin/systemd-sysusers --version
rpm --root "$root" --initdb
rpm --root "$root" --import "$repo/cache/keys/fedora-45.asc" "$repo/cache/keys/copr.asc"
mkdir "$scratch/repos"
cat >"$scratch/dnf.conf" <<EOF
[main]
reposdir=$scratch/repos
cachedir=$scratch/dnf-cache
logdir=$scratch/dnf-log
persistdir=$scratch/dnf-persist
install_weak_deps=False
gpgcheck=True
EOF
dnf --config="$scratch/dnf.conf" --releasever=45 --forcearch=aarch64 \
    --use-host-config --installroot="$root" \
    --setopt=tsflags=nodocs,noplugins,nocontexts --setopt=localpkg_gpgcheck=1 \
    --assumeyes install "${fedora[@]/#/$repo/}" 2>&1 | tee "$report/dnf-install.log"
if grep -Ei 'scriptlet failed|install failed' "$report/dnf-install.log"; then die 'A Fedora RPM scriptlet failed.'; fi
# DNF prefixes logdir/persistdir with installroot even with --use-host-config.
# Keep the report copies in the appliance; remove these target-only temp files.
rm -rf "$root$scratch"
dnf --config="$scratch/dnf.conf" --releasever=45 --forcearch=aarch64 \
    --use-host-config --installroot="$root" \
    --setopt=tsflags=nodocs,noplugins,nocontexts --setopt=localpkg_gpgcheck=1 \
    --assumeyes install "${project[@]/#/$repo/}" 2>&1 | tee "$report/project-install.log"
rm -rf "$root$scratch"
if grep -Ei 'scriptlet failed|install failed' "$report/project-install.log"; then die 'A project RPM scriptlet failed.'; fi

# Provision the requested profile; all executable payloads come from RPMs.
printf '%s\n' "$hostname" >"$root/etc/hostname"
: >"$root/etc/machine-id"
rm -f "$root"/etc/ssh/ssh_host_* "$root/var/lib/systemd/random-seed"
target /usr/sbin/useradd --create-home --groups wheel --shell /bin/bash "$username"
target /usr/sbin/usermod --lock "$username"
target /usr/sbin/usermod --lock root
install -d -m 0700 "$root/home/$username/.ssh"
printf '# ssh-rsa changeme feroda@localhost\n' >"$root/home/$username/.ssh/authorized_keys"
jq -r '.config.ssh_authorized_keys[]' "$manifest" >>"$root/home/$username/.ssh/authorized_keys"
chmod 0600 "$root/home/$username/.ssh/authorized_keys"
target /usr/bin/chown -R "$username:$username" "/home/$username/.ssh"
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$username" >"$root/etc/sudoers.d/10-bpi-m4"
chmod 0440 "$root/etc/sudoers.d/10-bpi-m4"
printf 'UUID=%s / ext4 defaults,noatime 0 1\n' "$root_uuid" >"$root/etc/fstab"
cat >"$root/etc/NetworkManager/system-connections/wired.nmconnection" <<'EOF'
[connection]
id=Wired
type=ethernet
autoconnect=true
[ethernet]
[ipv4]
method=auto
[ipv6]
method=auto
EOF
chmod 0600 "$root/etc/NetworkManager/system-connections/wired.nmconnection"
if [[ $uart == true ]]; then
mkdir -p "$root/etc/systemd/system/serial-getty@ttyS0.service.d"
cat >"$root/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/usr/sbin/agetty --autologin root --noreset --noclear --keep-baud 115200,57600,38400,9600 - ${TERM}
EOF
target /usr/bin/systemctl enable serial-getty@ttyS0.service
fi
target /usr/bin/systemctl enable sshd.service NetworkManager.service chronyd.service bluetooth.service
target /usr/bin/systemctl mask fstrim.timer
target /usr/bin/systemctl set-default multi-user.target
printf 'SELINUX=disabled\nSELINUXTYPE=targeted\n' >"$root/etc/selinux/config"
printf '%s\n' "$profile" >"$root/etc/bpi-m4-profile"
{
    if [[ $boot_mode == spi ]]; then
        echo 'Banana Pi M4 / Fedora (Server default; optional Media mode)'
        echo 'Current/next boot: bpi-m4-mode status'
    else
        printf 'Banana Pi M4 / Fedora (%s)\n' "$profile"
    fi
    if [[ $uart == true ]]; then echo 'UART ttyS0: automatic root login; root password remains locked.'; fi
    echo 'SSH accepts public keys only; passwords remain locked.'
    printf 'User: %s; passwordless sudo. Initial root: %s MiB.\n' "$username" "$size"
    echo 'SD expansion and key setup: /usr/share/doc/bpi-m4/first-boot.md'
    if [[ $profile == media ]]; then
        echo 'Headless media; HDMI firmware activation is manual: bpi-m4-hdmi-start'
        echo 'Player: openvt -s -w -- bpi-m4-play /path/to/video'
    fi
} >"$root/etc/motd"
jq '{kernel, vendor_media_firmware, native_media_codecs,
     lock_sha256:.input_lock_sha256, onboard_firmware_dependency:.inputs.onboard_dependency,
     image_profile, kernel_profile, qualification:"host-built, hardware-unqualified"}' \
    "$manifest" >"$root/etc/bpi-m4-build.json"
target /usr/bin/systemd-hwdb update --usr
target /usr/sbin/ldconfig -X
target /usr/bin/journalctl --update-catalog
target /usr/lib/systemd/systemd-update-done
target /usr/bin/rpm --verifydb
target /usr/bin/rpm -V "${names[@]}" >"$report/project-rpm-verify.txt"
if [[ $profile == media ]]; then
    target /usr/bin/env LD_LIBRARY_PATH=/usr/lib64/bpi-m4-codecs LD_BIND_NOW=1 \
        /usr/bin/mpv --version >"$report/media-runtime.log"
fi
target /usr/bin/rpm -qa --qf '%{NEVRA}\n' | grep -v '^gpg-pubkey-' | sort >"$report/new-packages.txt"
rm -rf "$root/var/cache/dnf" "$root/var/cache/libdnf5"
rm -f "$root/var/log/dnf5.log"
mkdir -p "$boot/bananapi/bpi-m4/linux"
    target /usr/sbin/bpi-m4-bootctl verify >"$report/boot-verify.txt"
    release=$(jq -r .kernel.release "$manifest")
    generation=$root/boot/bpi-m4/$release
    grep -Fx "DEFAULT $release" "$root/boot/extlinux/extlinux.conf"
    cp "$root/usr/lib/bpi-m4/kernels/$release/kernel-manifest.json" "$report/kernel-manifest.json"
    cp "$root/usr/lib/bpi-m4/sd-boot/initramfs-manifest.json" "$report/initramfs-manifest.json"


jq -r '(.inputs.packages[].nevra),(.project_packages[].nevra)' "$manifest" | sort >"$report/expected-packages.txt"
diff -u "$report/expected-packages.txt" "$report/new-packages.txt" >"$report/packages.diff" || die 'RPM inventory differs from declared inputs.'
    jq -n --arg Image "$(sha256sum "$generation/Image" | cut -d ' ' -f 1)" \
        --arg dtb "$(sha256sum "$generation/board.dtb" | cut -d ' ' -f 1)" \
        --arg initrd "$(sha256sum "$generation/initramfs.img" | cut -d ' ' -f 1)" \
        --arg config "$(sha256sum "$root/boot/extlinux/extlinux.conf" | cut -d ' ' -f 1)" \
        '{Image:$Image,"board.dtb":$dtb,"initramfs.img":$initrd,"extlinux.conf":$config}' >"$report/boot-files.json"
    cmp "$generation/Image" "$root/usr/lib/bpi-m4/kernels/$release/Image"
    cmp "$generation/board.dtb" "$root/usr/lib/bpi-m4/kernels/$release/board.dtb"

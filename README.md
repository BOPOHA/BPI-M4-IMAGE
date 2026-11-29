# BPI-M4-IMAGE

Build a Fedora 45 aarch64 SD image for the original Banana Pi M4 (RTD1395,
2 GiB), using Fedora base and [vorona/bpi-m4 COPR](https://copr.fedorainfracloud.org/coprs/vorona/bpi-m4/)
packages. The board needs the compatible independent
[BPI-M4-SPI loader](https://github.com/BOPOHA/BPI-M4-SPI).

Install host tools manually on Fedora:

```sh
sudo dnf install dnf5 rpm util-linux e2fsprogs qemu-user-static-aarch64
sudo systemctl restart systemd-binfmt
```

Add public keys and optional configuration under `user-config/`:

```sh
mkdir -p user-config/home/fedora/.ssh
cp "$HOME/.ssh/id_ed25519.pub" user-config/home/fedora/.ssh/authorized_keys
sudo ./bootstrap-rootfs.sh out/fedora-bpi-m4.img
```

The output file must not already exist. The default image is 1 GiB with one
ext4 partition starting at 1 MiB. `RELEASE=45`, `IMAGE_SIZE=2G`, `USERNAME=fedora`,
`SSH_KEY=/path/to/public-key` and `UART_AUTOLOGIN=0` can be set after sudo.
Architecture is always aarch64. Intel/AMD hosts execute ARM64 scriptlets through
QEMU binfmt; no kernel or bootloader compilation happens here.

`system-config/` contains tracked defaults at their target filesystem paths.
Only repository definitions are copied before DNF installation. All defaults
are applied after packages and account creation; optional `user-config/` is
copied last, overriding defaults and SSH_KEY. No package transaction follows.
Both directories are resolved relative to the script. Repository URLs use DNF's
`$releasever`; only Fedora base and the board COPR are enabled during assembly.

```text
user-config/
├── etc/hostname
└── home/fedora/.ssh/authorized_keys
```

Personal configuration is ignored by Git. Copies preserve modes but discard
host ownership. The selected user's home ownership and SSH permissions are set
last, along with NetworkManager connection and sudoers permissions. Use the
selected USERNAME in home paths. Other files are root-owned unless you arrange
their ownership. The script generates UUID-based fstab; user-config/etc/fstab
can override it.

The image uses DHCP Ethernet, SSH public-key login and automatic root UART login
at 115200 8N1. Root and user passwords are locked; fedora has passwordless sudo.
Use `nmcli device show end0` over UART to find the address, then connect with
`ssh fedora@ADDRESS`. Without a supplied public key, initial access is through
UART. Rebuilt images generate new SSH host keys on first boot. If a known-host
warning appears, confirm the board's fingerprint over UART before removing the
old entry with `ssh-keygen -R ADDRESS` on your workstation.

SPI scans partitions for /boot/extlinux/extlinux.conf and derives root identity
and SD write bounds from the selected partition. Kernel RPM scriptlets populate
versioned kernel, DTB and initramfs bundles under /boot. The script syncs,
unmounts and detaches its loop device; physical flashing is manual. See the
[flashing guide](docs/FLASH.md) and [boot contract](docs/BOOT-CONTRACT.md).

The image includes util-linux (lsblk), procps-ng (free), coreutils (df),
e2fsprogs (resize2fs) and cloud-utils-growpart (growpart).
`system-config/etc/motd` provides the first-boot expansion instructions;
`user-config/etc/motd` can override them.

Unused card space stays unallocated. Build with `IMAGE_SIZE=2G` for more root
space, or expand the default 1 GiB root on the running board over SSH or UART:

```sh
sudo growpart /dev/mmcblk0 1
sudo resize2fs /dev/mmcblk0p1
lsblk
df -h /
```

Kernel r9 and later enable both expansion settings by default. No IMAGE boot
arguments or SPI reflash are needed. SD writes remain bound to the card CID
and capacity supplied by SPI. If `growpart` changes the table but cannot
refresh the mounted partition size, reboot, then run `resize2fs`. Keep the
partition start and filesystem UUID unchanged. Expansion is manual.

On 2026-11-29, the operator expanded the root online on a 32 GB SD card using
Media r8 with explicit test options. Partition 1 kept its start at sector 2048;
Linux refreshed the partition size, and ext4 grew while `/` remained mounted:

```text
CHANGED: partition=1 start=2048 old: size=2095104 end=2097151 new: size=61140992 end=61143039
The filesystem on /dev/mmcblk0p1 is now 7642624 (4k) blocks long.
Filesystem      Size  Used Avail Use% Mounted on
/dev/mmcblk0p1   29G  501M   27G   2% /
```

The native r9 kernels are published. The recorded board test uses Media r8
with `bpi_m4_sd_cmd18.full_card_write=1 bdev_allow_write_mounted=1`; hardware
verification of r9 without those arguments remains separate. New r9 images
need neither option.

Fedora and COPR updates use DNF; retain a working kernel fallback. SPI updates
are separate.

On 2026-11-29, the operator built the image on an Intel host with QEMU and
confirmed a single-partition board boot, root UART login, Ethernet DHCP and
SSH login using a public key supplied through user-config. The tested kernel
was 7.3.5-bpi_m4_fc_p10.r7.ad26b33b92c4. Wi-Fi/Bluetooth firmware is not included
in this minimal package list. A kernel-only Server-to-Media reboot also passed
on 2026-11-29, reaching SSH with 1.7 GiB RAM. HDMI/audio, reboot after Media
firmware activation and eMMC boot remain unqualified.

On 2026-11-29, the operator confirmed that image tests, kernel boot and SD
resizing passed. Read-only SSH inspection also confirmed all five utility
packages installed, a 29G root filesystem and zero ext4 errors.

See [LICENSE.md](LICENSE.md) for source and package licenses.

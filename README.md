# BPI-M4-IMAGE

Build a Fedora 45 aarch64 SD image for the original Banana Pi M4 (RTD1395,
2 GiB), using Fedora base, updates and [vorona/bpi-m4 COPR](https://copr.fedorainfracloud.org/coprs/vorona/bpi-m4/)
packages. The board needs the compatible independent
[BPI-M4-SPI loader](https://github.com/BOPOHA/BPI-M4-SPI).

The boot path is **SPI → SD → Linux**. SPI retains the vendor DDR/FSBL stage
and runs one U-Boot, which reads extlinux, the kernel, initramfs and DTB from SD
and starts Linux directly. The SD image does not run a second U-Boot.

The terminal replays are condensed operator logs from 2026-11-30, with
accelerated timing and personal identifiers removed. Public repository names
and build revisions are retained.

![UART replay: one U-Boot in SPI loads Linux from SD, Fedora boots, and the SD root expands to 29G](docs/demo/spi-sd-linux.gif)

[Read the UART transcript](docs/demo/spi-sd-linux.txt). This Server r14 example
shows four CPUs, 1.9 GiB RAM, Ethernet and online SD expansion. Other boot
messages, including warnings, are omitted; this excerpt ends in the running
system.

Install host tools manually on Fedora:

```sh
sudo dnf install dnf5 rpm util-linux e2fsprogs qemu-user-static-aarch64
sudo systemctl restart systemd-binfmt
```

Add public keys and optional configuration under `user-config/`:

```sh
mkdir -p user-config/home/fedora/.ssh
cp "$HOME/.ssh/id_ed25519.pub" user-config/home/fedora/.ssh/authorized_keys
```

Run Make as your regular user in your dedicated terminal. `make build` invokes
`sudo` for `bootstrap-rootfs.sh`; `make flash` invokes `sudo dd` for card I/O.
Sudo may request authentication when you run these targets.

`make flash` builds the image automatically when missing, then writes the
selected SD device. An existing nonempty image is reused. To rebuild with new
configuration, run `make clean` first. `make build` is available to create an
image without flashing. The default image is 1 GiB with one
ext4 partition starting at 1 MiB. The build options are:

| Option | Default | Purpose |
| --- | --- | --- |
| `IMAGE` | `out/fedora-bpi-m4.img` | Image file to build or reuse. |
| `IMAGE_SIZE` | `1G` | Size of a new image; for example, `2G`. |
| `RELEASE` | `45` | Fedora release used for both package transactions. |
| `DEVICE` | None | Whole SD device required by `make flash`. |

OS settings belong in configuration files, rather than Make options. The local
login account is `fedora`. Add its public SSH keys to
`user-config/home/fedora/.ssh/authorized_keys`; never copy a private key.
The former `SSH_KEY`, `USERNAME` and `UART_AUTOLOGIN` options are removed.

Architecture is always aarch64. Intel/AMD hosts execute ARM64 scriptlets through
QEMU binfmt; no kernel or bootloader compilation happens here.

`system-config/etc/` contains native Fedora configuration at its installed paths.
`user-config/` mirrors the image filesystem and overrides those defaults.

| Preset under `system-config/etc/` | Behavior |
| --- | --- |
| `hostname` | Board hostname `bpi-m4`. |
| `NetworkManager/system-connections/wired.nmconnection` | Ethernet DHCP and autoconnect. |
| `sudoers.d/10-bpi-m4` | Passwordless sudo for the `wheel` group, including `fedora`. |
| `systemd/system-preset/00-bpi-m4.preset` | Enable board services and disable selected unused systemd features. |
| `systemd/system/serial-getty@ttyS0.service.d/autologin.conf` | Root UART autologin at 115200 baud. |
| `systemd/system/default.target` | Native symlink selecting `multi-user.target`. |
| `systemd/system/fstrim.timer` | Native `/dev/null` symlink masking automatic trim. |
| `selinux/config` | Existing SELinux-disabled board configuration. |
| `yum.repos.d/bpi-m4.repo` | Board COPR repository with GPG verification. |
| `motd` | Welcome message and SD expansion instructions. |

To change a setting, place the replacement at the same path under `user-config/`.
For example, disable UART autologin with this getty override:

```sh
mkdir -p user-config/etc/systemd/system/serial-getty@ttyS0.service.d
cat > user-config/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/usr/sbin/agetty --noreset --noclear --keep-baud 115200 - ${TERM}
EOF
```

Services are configured with `systemctl --root=... preset-all` after both
configuration trees are copied. Add an earlier preset, such as
`user-config/etc/systemd/system-preset/00-00-user.preset`, to change service
policy (`disable sshd.service`, for example). Files are copied directly; no
templates or placeholder substitution.

The board preset disables `systemd-homed*.service`, `systemd-report*.socket`,
`systemd-sysupdate-notify-*.socket` and `systemd-tpm2-clear.service`. The image
uses a normal local `fedora` account and DNF RPM updates. Applying `preset-all`
also removes enablement links created by package scriptlets for these units.
D-Bus, networking, time synchronization and other units retain Fedora defaults.
These are startup defaults, not masks: a unit can still be started explicitly
or activated by another unit. Earlier user presets can re-enable them.

Use a fresh image path to test these defaults; existing images are reused:

```sh
make build IMAGE=out/fedora-bpi-m4-minimal-test.img
```

The builder creates the local account, generates the filesystem-specific fstab,
and sets file ownership and SSH/NetworkManager/sudoers permissions.

The builder first uses the host's Fedora base/updates repositories to install
`fedora-release`, `fedora-repos` and `fedora-gpg-keys`. Only this bootstrap
transaction, including its dependencies, uses `--nogpgcheck`; it establishes
the image's standard repository configuration and signing keys.

The builder then adds the board COPR repository and installs the remaining
packages using the image's Fedora base/updates defaults and COPR `gpgcheck=1`.
`reposdir` is overridden only for bootstrap. Fedora repository definitions and
keys are supplied by Fedora RPMs; this project maintains only the COPR definition.
DNF imports the COPR public key from the project's normal HTTPS key URL.
Both transactions include Fedora updates available at build time.

All other defaults are applied after packages and account creation; optional
`user-config/` is copied last, overriding defaults. No package
transaction follows. Both configuration directories are relative to the script.
Repository URLs use DNF's `$releasever`.

To test a fresh image without flashing or reusing an older image, run manually:

```sh
make build IMAGE=out/fedora-bpi-m4-bootstrap-test.img
```

Use a new image path for each test. A failed build must not be flashed.

```text
user-config/
├── etc/hostname
└── home/fedora/.ssh/authorized_keys
```

Personal configuration is ignored by Git. Copies preserve modes but discard
host ownership. Files under `/home/fedora` are assigned to the image's `fedora`
account; other files are root-owned. SSH, NetworkManager connection and sudoers
permissions are secured last. The script generates UUID-based fstab;
`user-config/etc/fstab` can override it.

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

Build and flash with one command in the user's dedicated terminal:

```sh
make flash DEVICE=/dev/sdX
```

![Build and flash replay: Fedora bootstrap, signed Fedora and COPR packages, a 1 GiB image and the recorded SD write](docs/demo/build-flash.gif)

[Read the build/flash transcript](docs/demo/build-flash.txt). The recorded run
used a 1 MiB pre-read; today's Makefile uses 64 MiB. A later run still had a
first-write I/O error; the larger pre-read has not been qualified as a fix.

Replace `/dev/sdX` with the actual SD device. `make flash` requires an explicit
whole block device, rejects mounted devices/partitions and oversized images,
and prints the equivalent `sudo dd` command before writing. It builds the
default `out/fedora-bpi-m4.img` if needed. Set `IMAGE=...` to use another path,
or `IMAGE_SIZE=2G` for a new 2 GiB image. `make build` creates an image without
writing a card. Make runs as your user; only the builder and `dd` use sudo.
Before the write, the target performs a 64 MiB uncached card read; failure stops
flashing. Autosuspend remains enabled. The previous 1 MiB read did not prevent
the Alcor `058f:8468` reader's first-write failure at 12 MiB. The larger read
was requested by the user; its effect on this error has not been verified.

`make clean` removes `cache/`, `work/`, `out/` and root-level `.img`/`.raw`
files. IMAGE is Bash-only; no Python cache cleanup is needed. `user-config/`,
other personal directories and local settings are preserved. Store
personal configuration there and keep recovery images outside generated paths.
`make build` gives the image and its directories under this checkout's `out/`
to the user who invoked sudo for the builder, allowing ordinary `make clean`
afterwards. The builder also corrects ownership when reusing an existing image.
In a root terminal without sudo identity, it uses the checkout Makefile's owner.
Ownership inside the image is unchanged; unrelated existing output directories
are not chowned.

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

On 2026-11-30, the operator expanded the root online on a 32 GB SD card using
Server r14 with the default kernel settings. Partition 1 kept its start at
sector 2048; Linux refreshed the partition size, and ext4 grew while `/`
remained mounted:

```text
CHANGED: partition=1 start=2048 old: size=2095104 end=2097151 new: size=61140992 end=61143039
The filesystem on /dev/mmcblk0p1 is now 7642624 (4k) blocks long.
Filesystem      Size  Used Avail Use% Mounted on
/dev/mmcblk0p1   29G  346M   28G   2% /
```

The recorded Server r14 command line contains neither
`bpi_m4_sd_cmd18.full_card_write=1` nor `bdev_allow_write_mounted=1`.
Online growth passed using the kernel defaults. Earlier Media r8 growth was
also tested on 2026-11-29 with both explicit options.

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

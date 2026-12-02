# BPI-M4-IMAGE

Build a Fedora 45 aarch64 SD image for the Banana Pi BPI-M4 / RTD1395, 2 GiB.
The image uses Fedora and published `vorona/bpi-m4` COPR packages.
It requires the compatible [BOPOHA SPI](https://github.com/BOPOHA/BPI-M4-SPI).

BOPOHA SPI runs one U-Boot. It loads Linux, DTB, and initramfs from SD.
Linux runs the initramfs and mounts the SD root filesystem.
The vendor two-stage SD setup loads a second U-Boot from SD.
See [boot paths and firmware installation](https://github.com/BOPOHA/BPI-M4-SPI#boot-paths).

## Prepare the host

Run these privileged commands manually in your Fedora terminal:

```sh
sudo dnf install dnf5 rpm util-linux e2fsprogs qemu-user-static-aarch64
sudo systemctl restart systemd-binfmt
```

QEMU is required for ARM64 RPM scriptlets on Intel or AMD hosts.
No kernel or firmware compilation is performed by this repository.

## Add your configuration

Run as your regular user:

```sh
mkdir -p user-config/home/fedora/.ssh
cp "$HOME/.ssh/id_ed25519.pub" user-config/home/fedora/.ssh/authorized_keys
```

Copy only the public key. `user-config/` overrides the native files in
`system-config/`. See [configuration](docs/CONFIGURATION.md).
The default account is `fedora`. SSH key login works only after you add a
public key. Without a key, use the UART root autologin.
The default configuration also enables passwordless sudo for `wheel`.
SELinux is disabled in this bring-up image; it is not a hardened baseline.

## Build and write the SD card

Run Make as your regular user in your dedicated terminal:

```sh
make build
make flash DEVICE=/dev/sdX
```

Select the actual whole SD device in place of `/dev/sdX`.
`make build` uses sudo to create the image filesystem.
`make flash` uses sudo for image preparation and `dd`.
It builds a missing image and reuses an existing nonempty image.
A new build uses a `.tmp` file beside the image.
The builder renames that file only after the build and cleanup succeed.
Files with a `.tmp` suffix are not reused or written to the SD card.
Unmount the card and its partitions before writing.
See [manual flashing and verification](docs/FLASH.md).

| Option | Default | Purpose |
| --- | --- | --- |
| `IMAGE` | `out/fedora-bpi-m4.img` | Image path. |
| `IMAGE_SIZE` | `1G` | Size of a new image. |
| `RELEASE` | `45` | Fedora release. |
| `EXTRA_PACKAGES` | Empty | Additional RPM package names. |
| `DEVICE` | Required for flashing. | Whole SD block device. |

## Xfce desktop image

Install the optional desktop in a new image:

```sh
make build IMAGE=out/fedora-bpi-m4-xfce.img IMAGE_SIZE=8G EXTRA_PACKAGES=bpi-m4-meta-xfce
```

The optional metapackage supplies Xfce, Labwc, audio, Falkon, and desktop startup.
Its setup helper downloads checked firmware directly from the vendor and selects
Media. The builder applies the desktop preset after it creates `fedora`.
The desktop starts without a login prompt. It uses software rendering.
This image contains downloaded vendor firmware. COPR RPMs contain no firmware blob.
See [desktop installation and support](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/DESKTOP.md).

## First boot and maintenance

Insert the card into the powered-off board. Use compatible BOPOHA SPI.
Connect UART at 115200 baud, 8N1, and physically power-cycle the board.
Use `nmcli device show end0` to find the DHCP address.
Connect by SSH as `fedora` with the configured public key.

BOPOHA SPI sets the Ethernet MAC address from the SD card identity (CID).
The MAC address stays the same when you use the same card.
A different card can give the board a different MAC address and DHCP address.
The MAC address can differ from the address used with BPI-SINOVOIP SPI.
Check the router's DHCP list or use UART to find the current address.
Do not publish your MAC address, card CID, or network details in a support report.

- [First boot and SD expansion](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/FIRST-BOOT.md).
- [Kernel updates and fallback selection](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/KERNEL-UPDATES.md).
- [Server and Media selection](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/MODES.md).
- [Image boot contract](docs/BOOT-CONTRACT.md).

The builder makes one ext4 root partition starting at 1 MiB.
Kernel RPM scriptlets create the extlinux bundles.
The builder installs Fedora repository keys, then uses Fedora and COPR GPG policy
for normal package installation. Check repository changes in `bootstrap-rootfs.sh`.

Run `make test` to check package arguments and image cleanup without root access.
Use a new image path or `make clean` after configuration changes.
`make clean` removes `out/`, root-level `.img`/`.raw`/`.tmp` files, and
`.pytest_cache`.
Keep private images and captures elsewhere. Personal configuration is not removed.

## Repositories

| Repository | Product |
| --- | --- |
| [COPR](https://github.com/BOPOHA/BPI-M4-COPR) | Kernel, initramfs, board support, and optional Media packages. |
| [IMAGE](https://github.com/BOPOHA/BPI-M4-IMAGE) | Fedora SD image from published RPMs. |
| [SPI](https://github.com/BOPOHA/BPI-M4-SPI) | SPI firmware and programming instructions. |
| [SPI-tools](https://github.com/BOPOHA/BPI-M4-SPI-tools) | Static SPI updater. |
| [SPI-recovery](https://github.com/BOPOHA/BPI-M4-SPI-recovery) | USB SPI recovery tool for the host computer. |
| [binaries](https://github.com/BOPOHA/BPI-M4-binaries) | Vendor recovery inputs and source records. |

See [LICENSE.md](LICENSE.md). Package licenses remain in RPM metadata and the image.

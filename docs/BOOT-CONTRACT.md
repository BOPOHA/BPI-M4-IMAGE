# Image boot contract

Use the Banana Pi BPI-M4 / RTD1395, 2 GiB, with compatible BOPOHA SPI.
The image has one ext4 root partition starting at 1 MiB.
That partition must have a PARTUUID.

SPI runs one U-Boot and reads `/boot/extlinux/extlinux.conf` from SD.
It loads the selected kernel, DTB, and initramfs.
Linux runs the initramfs and mounts the SD root.
The image does not contain a second-stage U-Boot.

Kernel RPMs and `bpi-m4-sd-boot` supply matching versioned bundles.
Do not replace individual bundle files with files from another kernel release.

Server and Media share the filesystem but use different kernel/DTB bundles.
Media requires matching reserved memory and the SPI Media handoff.
SD writes and expansion require the card identity and capacity supplied by SPI.
SPI eMMC boot is not implemented.

See the [kernel boot contract](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/BOOT-CONTRACT.md)
for CPU entry, Media handoff, and storage requirements.
See [kernel updates](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/KERNEL-UPDATES.md)
for bundle verification and fallback selection.

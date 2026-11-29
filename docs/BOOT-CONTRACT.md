# Boot contract

The supported board is the original Banana Pi M4 (RTD1395, 2 GiB).
The SPI loader discovers the SD partition containing
`/boot/extlinux/extlinux.conf` and loads its versioned kernel, DTB and generic
initramfs bundle.

## Server and Media modes

Server uses full RAM. Media requires the SPI handoff capability
`bananapi,spi-media-handoff = "v1"` and compatible reserved memory in its DTB.
A physical power cycle is the supported way to switch modes. Media output and
eMMC boot remain unqualified.

## CPU handoff

FSBL CPU0 entry is `0x100000`. The secondary entry is `0x30000`, with the
verified 112-byte waiting loop. Kernel mailbox and EL3-to-EL2 patches must match
the loader's handoff.

Kernel updates do not require SPI rebuilds when they preserve this contract.

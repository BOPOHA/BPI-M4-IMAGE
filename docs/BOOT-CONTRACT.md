# Boot contract

The supported board is the original Banana Pi M4 (RTD1395, 2 GiB).
The SPI loader discovers the SD partition containing
`/boot/extlinux/extlinux.conf` and loads its versioned kernel, DTB and generic
initramfs bundle.

## Server and Media modes

Server uses full RAM. Media requires the SPI handoff capability
`bananapi,spi-media-handoff = "v1"` and compatible reserved memory in its DTB.
On 2026-11-29, a normal Server-to-Media reboot was tested successfully with
the kernel-only Media package, before ACPU firmware activation. It reached SSH
with all four CPUs, 1.7 GiB RAM and read/write SD root. After Media firmware
activation, use a physical power cycle until warm reset is qualified. Media
HDMI/audio and eMMC boot remain unqualified.

## CPU handoff

FSBL CPU0 entry is `0x100000`. The secondary entry is `0x30000`, with the
verified 112-byte waiting loop. Kernel mailbox and EL3-to-EL2 patches must match
the loader's handoff.

Kernel updates do not require SPI rebuilds when they preserve this contract.

## SD writes and expansion

Kernel r9 and later enable CID/capacity-bound whole-card SD writes and mounted
block-device write opens by default. The image needs no extra boot arguments
for `growpart` or `resize2fs`. Existing SPI supplies the card identity and full
capacity; no SPI reflash is required. Older r7 kernels remain partition-bound;
r8 needs explicit boot options for both expansion steps.
On-board partition and filesystem growth with explicit r8 test options passed
on 2026-11-29, producing a 29G root on a 32 GB card. The operator confirmed
successful image/kernel/resizing tests; read-only SSH inspection found zero
ext4 errors on the grown root.

On 2026-11-30, the operator's UART log confirmed a fresh Server r14 boot
and online growth from a 1 GiB image to a 29G root using the default kernel
settings, without either explicit expansion option. The log ends at ROM
restart after shutdown and does not include a completed subsequent boot.
See the [sanitized UART replay and image guide](../README.md).

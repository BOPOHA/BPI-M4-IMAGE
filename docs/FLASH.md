# Manual SD flashing

Select the actual unmounted whole SD device yourself. In the user's dedicated
terminal, replace `/dev/sdX` with that device:

```sh
make flash DEVICE=/dev/sdX
```

Run Make as your regular user. The target invokes `sudo ./bootstrap-rootfs.sh`
(with the selected build settings) and `sudo dd`, so sudo may request
authentication in your terminal. It automatically builds `out/fedora-bpi-m4.img`
when missing, or reuses an existing nonempty image, then flashes it. Set `IMAGE=...` to choose another
image path. Run `make clean` first to rebuild with different configuration.
`make build` creates the image without flashing.

The target checks that the device and its partitions are unmounted and that
the image fits. Immediately before writing, it reads 64 MiB from the selected
card with uncached I/O to wake the reader. Autosuspend policy is unchanged;
if this read fails, the write is not started. A successful read does not
establish reliable writing.
It prints the equivalent commands:

```sh
sudo dd if=/dev/sdX of=/dev/null bs=1M count=64 iflag=direct,fullblock status=none &&
sudo dd if=out/fedora-bpi-m4.img of=/dev/sdX bs=4M oflag=direct conv=fsync,notrunc status=progress
```

The user starts the build and flash manually; no reboot is performed.
Wait for successful completion before removing the card. No automatic checksum or readback is supplied by this simple workflow.
Insert the card into the powered-off board and cold boot with the compatible
independent SPI loader.

On 2026-11-30, the user tested the Alcor `058f:8468` USB reader. The 1 MiB
warm-up read passed, but the first image write failed at 12 MiB; a second manual
attempt completed the 1 GiB image. The host kernel reported `Not Ready` and
`Unaligned partial completion (resid=64, sector_sz=512)` at sector 24576.
An insertion-time read also failed near the end of the card. The root cause
within the card/reader/USB path is unresolved; the warm-up is not a fix.
No automatic write retry is performed. The pre-flash read was increased to
64 MiB at the user's request. Its effect on the first-write error is unverified.

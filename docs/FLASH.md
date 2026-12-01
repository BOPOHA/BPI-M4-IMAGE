# Write and verify the SD image

Select the actual whole SD device. Unmount it and all its partitions.
The commands below use `/dev/sdX`; replace it with the selected device.
Do not select a partition or an internal disk.

Run in your dedicated terminal as a regular user:

```sh
make flash DEVICE=/dev/sdX
```

The target uses sudo to prepare the image and run `dd`.
It builds a missing image or reuses an existing nonempty image.
A new build uses a `.tmp` file. The final image appears only after the build,
unmount, and loop-device cleanup succeed. Failed temporary files are not reused.
Use `IMAGE=...` to choose another image path.
Use `make build` to create the image without writing a card.

The target checks device type, mounts, and image size.
It reads 64 MiB before writing. A failed read stops the write.
It prints and runs these commands:

```sh
sudo dd if=/dev/sdX of=/dev/null bs=1M count=64 iflag=direct,fullblock status=none &&
sudo dd if=out/fedora-bpi-m4.img of=/dev/sdX bs=4M oflag=direct conv=fsync,notrunc status=progress
```

Wait for successful completion. The target performs no automatic retry.
For a readback comparison, run manually after a successful write:

```sh
sudo cmp -n "$(stat -c %s out/fedora-bpi-m4.img)" out/fedora-bpi-m4.img /dev/sdX
```

Use the same image and device selected for the write.
`cmp` returns zero when the image bytes match.
If a read, write, or comparison fails, stop. Check the card, reader, and kernel errors.
Do not boot an incomplete image.

Insert the verified card into the powered-off board.
Use compatible [BOPOHA SPI](https://github.com/BOPOHA/BPI-M4-SPI).
Connect UART and physically power-cycle the board.
See [first boot](https://github.com/BOPOHA/BPI-M4-COPR/blob/main/docs/FIRST-BOOT.md).

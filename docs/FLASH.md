# Manual SD flashing

Select the actual unmounted whole SD device yourself. The image builder never
flashes hardware. In your dedicated operator terminal, replace IMAGE and DEVICE:

```sh
sudo dd if=IMAGE of=DEVICE bs=4M oflag=direct conv=fsync,notrunc status=progress
```

Wait for successful completion before removing the card. No automatic checksum
or readback is supplied by this simple workflow. Insert the card into the
powered-off board and cold boot with the compatible independent SPI loader.

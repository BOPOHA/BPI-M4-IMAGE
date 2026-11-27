Verify the image checksum and select the unmounted whole SD disk manually.
In your dedicated operator terminal (replace DEVICE and IMAGE):

```sh
sudo dd if=IMAGE of=DEVICE bs=4M oflag=direct conv=fsync,notrunc status=progress
sudo dd if=DEVICE bs=4M count="$(stat -c %s IMAGE)" iflag=direct,fullblock,count_bytes status=progress | sha256sum
```

The readback digest must equal IMAGE.sha256. The agent never runs these commands.
The retained flash helper performs device/mount/size checks and direct readback;
it cannot request authentication automatically.

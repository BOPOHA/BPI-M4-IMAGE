# Source and package provenance

Image tooling was extracted from [BPI-M4-fc at ab5375ceb78cdb83a8fc3d87257f866a81a5d35d](https://github.com/BOPOHA/BPI-M4-fc/blob/ab5375ceb78cdb83a8fc3d87257f866a81a5d35d).
Retained notices and licenses apply; see [LICENSE.md](../LICENSE.md). The image
contains signed Fedora and COPR RPMs selected by inputs.image.lock.json. Each
input pins its identity and URL. RPM signatures and signing-key trust pins are
checked before assembly; historical per-RPM hashes are no longer enforced. Upstream package licenses remain in the RPMs and assembled image.

The output manifest records installed inventory, origins, provisioning and boot
payload hashes. No kernel/U-Boot sources, SPI firmware, private dumps or build
products are tracked here. See [RELEASE-LOCK.md](RELEASE-LOCK.md).

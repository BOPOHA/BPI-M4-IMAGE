# Image validation

All 28 Bash regressions passed, including wrong-signer and damaged-RPM rejection. Rootless make check and a complete make image
passed with config/example.json. All 189 Fedora and three COPR RPMs passed
identity and trusted-signature checks; installed inventory, RPM verification,
boot activation and payload comparison passed.

The validated image is 2416967680 bytes with a 256 MiB FAT partition and 2 GiB
ext4 root. Kernel ABI: 7.3.5-bpi_m4_fc_p10.r5.59e7e69ddaad. Exact package,
provisioning and boot identities are in [validation.json](validation.json).
Whole-image hashes vary between assemblies with filesystem metadata.

The committed lock is a validated snapshot, independent of newer COPR kernels.
Review successful build IDs with make refresh-copr before selecting a new release.
No compiler, Python build scripts, Mock, SPI binary or sibling checkout is needed.
The target Fedora runtime can contain Python packages. Provision personal SSH
keys before deployment; the example enables root UART autologin.
No physical device was flashed or boot-qualified by this build.

The direct build-image entry point supports only Server/SPI images. Per-RPM
byte hashes are no longer enforced; exact NEVRA/architecture and trusted
signatures select packages. Key pins, request identity, boot checks and the
final image checksum remain. The simplified build retained the same 192-package
inventory, root UUID/layout, provisioning and boot payload hashes. Temporary
COPR lock refresh succeeded without package hash fields.

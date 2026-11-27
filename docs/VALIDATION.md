Independent image extraction validation, 2026-11-27

12 regression tests passed, including release-lock rejection, public API
failed-build rejection, provisioning and direct flash-readback failures.

The Server image built using only this checkout and ordinary rootless image
tools. All 189 Fedora and 3 native COPR RPMs passed hash, identity and signature
checks. DNF checked both origins' signatures inside the private appliance.
Installed inventory, RPM verification, boot activation and payload comparison
passed; there is no SPI binary or build receipt dependency.

Image: out/fedora-bpi-m4.raw
Bytes: 2416967680
SHA256: 3399ec9078c05e5d1b6c6b5b7835307c8896dd3d3802162722987fa312d47a4a
Kernel: 7.3.5-bpi_m4_fc_p10.r5.59e7e69ddaad
Layout: 256 MiB FAT plus 2 GiB ext4 root.
See IMAGE-BUILD-2026-11-27.json for exact package identities, origins, hashes,
provisioning and boot payload checksums. The input lock pins the COPR key.
Retired Fedora mirror URLs were replaced with signed Koji locations while
preserving package identities/hashes. Host verification imports keys into
private keyrings; no package database initialization or host install is needed.

This build used config/example.yaml. Configure personal SSH keys before
building an operator-specific image. Hardware boot remains unqualified; no
physical device was flashed. Flashing and readback are operator-only.

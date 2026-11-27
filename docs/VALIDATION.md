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

Bash/jq migration validation, 2026-11-27

All 25 Bash regression checks passed. Live COPR and Fedora refresh helpers were
exercised against temporary locks; the committed package lock stayed unchanged.
`make check` and a complete `make image` passed using config/example.json.
The new image contains the same 192 RPMs, provisioning, layout, root UUID and
boot payload hashes as the earlier image. RPM verification and installed
inventory comparison produced empty difference reports. Filesystem metadata
makes the complete raw image hash differ between assemblies.

Current image SHA256:
a6c657ed2adf1a3bbd686d59b63a3e27c3ab76f42b463878a1ff4e066ce43bb6
Bytes: 2416967680
See IMAGE-BASH-BUILD-2026-11-27.json for the complete replacement-tooling build
manifest and PYTHON-REMOVAL.md for the tooling review and config migration.
No hardware was flashed or boot-tested.

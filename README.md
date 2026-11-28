# BPI-M4-IMAGE

Rootless Fedora SD image assembly from signed Fedora/COPR RPMs selected by NEVRA.
Configuration, lock refresh, assembly and regression checks use Bash and jq;
Python, Mock and compilers are not required.

Host: Fedora 45; operator installs dependencies `gnupg2 jq curl rpm libguestfs-tools-c supermin dnf5 qemu-user-static-aarch64 parted util-linux` manually. No sudo/authentication is
started by build scripts. No sibling checkout or submodule is required.

Run `make help` for build/test targets. `make clean` removes this project's
products; `make clean-hard` deletes all ignored content, including cache/work/out.
Preserve useful artifacts outside the checkout first.

See [boot contract](docs/BOOT-CONTRACT.md) and [source provenance](docs/PROVENANCE.md).
The locked Server image passed rootless assembly and regression checks.
See [validation](docs/VALIDATION.md). New image hardware qualification is pending.

Licensing: extracted code retains GPL/LGPL and imported notices. Selected new
standalone files use [As-Is Noncommercial terms](licenses/As-Is-Noncommercial.txt).
See [license scope](LICENSE.md).

Build with `make image`. For personal provisioning, copy config/example.json to
config/local.json, add SSH public keys, and run `make image CONFIG=config/local.json`.
The saved example image has UART root autologin and no configured SSH keys.
See docs/FLASH.md for operator-only flashing and exact direct readback commands.

The build verifies trusted RPM signatures and package identities, without a
separate RPM hash pass. Key trust pins and the output image checksum remain.
Only Server images for the independent SPI loader are supported.

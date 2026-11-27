# BPI-M4-IMAGE

Rootless Fedora SD image assembly from exact signed Fedora/COPR RPMs.
Configuration, lock refresh, assembly and regression checks use Bash and jq;
Python, Mock and compilers are not required.

Host: Fedora 45; operator installs dependencies `gnupg2 jq curl rpm libguestfs-tools-c supermin dnf5 qemu-user-static-aarch64 parted util-linux` manually. No sudo/authentication is
started by build scripts. No sibling checkout or submodule is required.

Run `make help` for build/test targets. `make clean` removes this project's
products; `make clean-hard` deletes all ignored content, including cache/work/out.
Preserve useful artifacts outside the checkout first.

See [boot contract](docs/BOOT-CONTRACT.md), [extraction](docs/EXTRACTION.md),
[approved plan](docs/REPOSITORY-SPLIT.md) and [provenance](docs/PROVENANCE.md).
Native Server COPR packages are published and the independent image build
passed. New hardware qualification remains pending; see docs/VALIDATION.md.

Licensing: extracted code retains GPL/LGPL and imported notices. Selected new
standalone files use [As-Is Noncommercial terms](licenses/As-Is-Noncommercial.txt).
See [license scope](LICENSE.md).

Build with `make image`. For personal provisioning, copy config/example.json to
config/local.json, add SSH public keys, and run `make image CONFIG=config/local.json`.
The saved example image has UART root autologin and no configured SSH keys.
See docs/FLASH.md for operator-only flashing and exact direct readback commands.
See [tooling review](docs/PYTHON-REMOVAL.md) for the YAML-to-JSON migration and
Python packages retained inside the Fedora runtime.

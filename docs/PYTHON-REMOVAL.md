IMAGE tooling review, 2026-11-27

The extracted Python package handled configuration/request generation, release
lock validation, COPR artifact selection and retired Fedora URL refresh. Its
common module also retained unused source-builder utilities. Image installation
already used Bash, jq and a private libguestfs appliance.

These Python modules and their Python tests have been removed. Bash entry points
and jq filters now perform those tasks. Configuration is JSON: copy
config/example.json to config/local.json and migrate any personal YAML settings
manually. Make automatically selects local.json when present. The unused YAML
package preset has been removed; inputs.image.lock.json is the exact runtime
package closure. Existing private YAML files remain ignored.

`make test` runs 25 Bash regression checks covering provisioning, the previous
image's deterministic UUIDv5, lock validation, rejected COPR builds, and file-only
flash verification. `make refresh-copr BUILDS="11396974 11396975 11396976"`
verified the same three signed native ARM64 artifacts against a temporary lock.
`make refresh-fedora` reviewed archive URLs against a temporary lock and preserved
all package identities, hashes and other fields. The committed lock is unchanged.
`make check` verified all 189 Fedora and 3 native COPR RPMs.

Host scripts have no Python invocation or PyYAML dependency. The locked Fedora
runtime includes python3, python3-libs and python-pip-wheel; those distribution
packages remain part of the reviewed image closure. This change concerns IMAGE
implementation, without changing the COPR/SPI source builders or historical fc
checkout. No kernel compilation is performed by IMAGE.

Inherited configuration/assembly code and the Bash test runner retain GPL terms.
The standalone replacement release utilities are explicitly listed in
licenses/As-Is-Noncommercial.txt; these terms do not apply to inherited code.

A complete `make image` also passed. Its installed inventory, configuration,
layout, root UUID and all boot payload hashes equal the earlier image manifest.
See IMAGE-BASH-BUILD-2026-11-27.json and VALIDATION.md for the saved result.

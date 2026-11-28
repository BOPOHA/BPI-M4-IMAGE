inputs.image.lock.json retains exact Fedora runtime packages. Before building,
set copr to {owner, project, key_url, key_sha256}, kernel_release to the exact
published ABI, and project_packages to the complete Server closure. Each RPM
record needs name, filename, nevra, arch, url and origin. Required board
packages are bpi-m4-board-support, bpi-m4-kernel and bpi-m4-sd-boot.
Do not include optional Media/devel/SPI packages in the default image.
Use successful native COPR build results, HTTPS URLs and its pinned repository
key. The builder verifies trusted RPM signatures and exact NEVRA/architecture,
including cached files. DNF also enforces signatures during installation.
Older sha256 fields are optional historical metadata and are not checked.
The output manifest captures the installed inventory and boot payload hashes.
The committed lock selects the published native Server packages. Invalid or incomplete
COPR inputs are rejected before assembly.

Refresh from successful native builds without a COPR CLI or source checkout:

```sh
make refresh-copr BUILDS="11396974 11396975 11396976"
make check
make image
```

The refresh verifies public API success, native chroot, exact RPM identities and
COPR signatures before updating the lock. Optional devel and Media packages
remain outside the default image. Fedora refresh must separately review its
complete runtime closure and pin signed package URLs and identities.

If Fedora update mirrors retire pinned RPM URLs, `make refresh-fedora`
selects stable signed Koji archive URLs. Package identities and the
Fedora trust anchor stay unchanged; image verification rejects untrusted signatures or different package
identities. This refresh changes only image runtime locations, never kernel source
pins. It requires Bash, jq and curl, without Mock or compilers.

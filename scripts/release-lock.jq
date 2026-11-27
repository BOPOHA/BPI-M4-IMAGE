# Covered by licenses/As-Is-Noncommercial.txt.
def require($condition; $message): if $condition then . else error($message) end;
def digest: type == "string" and test("^[0-9a-f]{64}$");
def https: type == "string" and test("^https://[^[:space:]]+$");
def rpm_record:
  type == "object" and
  (.filename | type == "string" and test("^[A-Za-z0-9+_.-]+\\.rpm$")) and
  (.nevra | type == "string" and test("^[^[:space:]]+$")) and
  (.arch == "aarch64" or .arch == "noarch") and
  (.url | https) and (.sha256 | digest);
require(.schema == 3 and .release == 45 and .arch == "aarch64" and .preset == "server";
        "Expected Fedora 45 aarch64 Server lock") |
require((.copr | type) == "object" and
        (.copr.owner | type == "string" and test("^[A-Za-z0-9_-]+$")) and
        (.copr.project | type == "string" and test("^[A-Za-z0-9_.-]+$")) and
        (.copr.key_url | https) and (.copr.key_sha256 | digest);
        "Published COPR repository and pinned HTTPS key required") |
require((.packages | type) == "array" and (.packages | length) > 0 and
        (.project_packages | type) == "array"; "Package arrays required") |
require(all((.packages[], .project_packages[]); rpm_record); "Invalid RPM identity, filename, architecture, URL or hash") |
(.packages + .project_packages) as $all |
require(($all | map(.nevra) | length) == ($all | map(.nevra) | unique | length) and
        ($all | map(.filename) | length) == ($all | map(.filename) | unique | length);
        "Duplicate RPM identities or filenames") |
require((.project_packages | map(.name) | sort) ==
        ["bpi-m4-board-support", "bpi-m4-kernel", "bpi-m4-sd-boot"];
        "Default Server lock requires exactly board, kernel and generic boot packages") |
("copr:" + .copr.owner + "/" + .copr.project) as $origin |
require(all(.project_packages[]; .origin == $origin); "COPR origin differs") |
require((.kernel_release | type == "string" and test("^7\\.3\\.5-bpi_m4_fc_p10\\.r[1-9][0-9]*\\.[0-9a-f]{12}$"));
        "Expected versioned Server kernel ABI") |
true

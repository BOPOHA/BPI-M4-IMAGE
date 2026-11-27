# SPDX-License-Identifier: GPL-2.0-or-later
def require($condition; $message): if $condition then . else error($message) end;
def integer: type == "number" and floor == .;
$defaults[0] as $d | $user[0] as $u |
require(($u | type) == "object"; "Configuration must be a JSON object") |
require((($u | keys) - (($d | keys) + ["root_uuid", "kernel_profile"]) | length) == 0; "Unknown configuration option") |
($d + $u + {preset:$preset, jobs:$jobs} +
 if $size == null then {} else {root_size_mib:$size} end) |
.kernel_profile //= "peripherals" |
require(.release == 45 and .arch == "aarch64" and .preset == "server" and .kernel_profile == "peripherals";
        "Only Fedora 45 aarch64 Server/peripherals configuration is supported") |
require((.root_size_mib | integer and . >= 1024 and . <= 16384); "root_size_mib must be 1024..16384") |
require((.jobs | integer and . >= 1 and . <= 64); "jobs must be 1..64") |
require((.uart_root_autologin | type) == "boolean"; "uart_root_autologin must be a boolean") |
require((.hostname | type == "string" and test("^[a-zA-Z0-9][a-zA-Z0-9.-]{0,62}$")); "Invalid hostname") |
require((.username | type == "string" and test("^[a-z_][a-z0-9_-]{0,31}$")); "Invalid username") |
require((.ssh_authorized_keys | type) == "array"; "SSH keys must be an array") |
.ssh_authorized_keys += $keys |
require(all(.ssh_authorized_keys[]; type == "string" and
  (contains("\n") | not) and
  test("^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)) [A-Za-z0-9+/]+={0,2}( |$)")); "Invalid SSH public key") |
require(.root_uuid == null or (.root_uuid | type == "string" and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")); "Invalid root UUID")

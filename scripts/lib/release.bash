# Covered by licenses/As-Is-Noncommercial.txt.
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
die() { printf '%s\n' "$*" >&2; exit 1; }
download() {
    [[ $1 == https://* ]] || die 'HTTPS required.'
    curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 90 "$1" -o "$2"
}
check_hash() {
    [[ $1 =~ ^[0-9a-f]{64}$ ]] || die 'Invalid SHA256.'
    printf '%s  %s\n' "$1" "$2" | sha256sum --check --status || die "Hash mismatch: $2"
}
validate_lock() { jq -e -f "$repo/scripts/release-lock.jq" "$1" >/dev/null; }
verify_rpm() {
    local result
    result=$(rpmkeys --dbpath "$1" --checksig "$2") || die 'RPM signature verification failed.'
    [[ $result == *'digests signatures OK'* ]] || die 'Trusted RPM signature required.'
}

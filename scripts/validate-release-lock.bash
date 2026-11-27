#!/usr/bin/bash
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/release.bash"
(( $# == 1 )) || die 'Usage: validate-release-lock.bash LOCK'
validate_lock "$1"

#!/usr/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -Eeuo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$repo"
config=config/example.json lock=inputs.image.lock.json output=work/requests/server.json
preset=server jobs=8 size=null keys='[]'
while (( $# )); do
    case $1 in
        --config) config=${2:?}; shift 2;;
        --lock) lock=${2:?}; shift 2;;
        --write-request) output=${2:?}; shift 2;;
        --preset) preset=${2:?}; shift 2;;
        --jobs) jobs=${2:?}; shift 2;;
        --root-size-mib) size=${2:?}; shift 2;;
        --ssh-key)
            key=$(cat -- "${2:?}")
            keys=$(jq --arg key "$key" '. + [$key]' <<<"$keys"); shift 2;;
        *) echo "Unknown option: $1" >&2; exit 2;;
    esac
done
[[ -f $config && -f $lock ]] || { echo 'Config JSON and release lock required.' >&2; exit 1; }
config_json=$(jq -n --slurpfile defaults config/example.json --slurpfile user "$config" \
    --arg preset "$preset" --argjson jobs "$jobs" --argjson size "$size" --argjson keys "$keys" \
    -f scripts/image-config.jq)
lock=$(realpath -- "$lock")
lock_sha=$(sha256sum "$lock" | cut -d ' ' -f1)
size=$(jq -r .root_size_mib <<<"$config_json")
uuid=$(jq -r '.root_uuid // empty' <<<"$config_json")
if [[ -z $uuid ]]; then
    # RFC 4122 UUIDv5: preserve the historical URL namespace and lock/layout seed.
    seed="bpi-m4:$lock_sha:$size"
    hex=$({ printf '\x6b\xa7\xb8\x11\x9d\xad\x11\xd1\x80\xb4\x00\xc0\x4f\xd4\x30\xc8'; printf '%s' "$seed"; } | sha1sum)
    hex=${hex:0:32}
    variant=$(printf '%x' "$(( (16#${hex:16:1} & 3) | 8 ))")
    hex="${hex:0:12}5${hex:13:3}$variant${hex:17:15}"
    uuid="${hex:0:8}-${hex:8:4}-${hex:12:4}-${hex:16:4}-${hex:20:12}"
fi
uuid=${uuid,,}
mkdir -p -- "$(dirname -- "$output")"
temporary=$(mktemp "$(dirname -- "$output")/.request.XXXXXXXX")
trap 'rm -f -- "$temporary"' EXIT
jq -n --argjson config "$config_json" --arg lock "$lock" --arg digest "$lock_sha" --arg uuid "$uuid" \
    '{config:($config + {sector_bytes:512,boot_start:2048,boot_sectors:524288,root_start:526336,
       root_sectors:($config.root_size_mib * 2048),disk_id:2973327173,root_uuid:$uuid}),lock:$lock,lock_sha256:$digest}' >"$temporary"
if [[ ! -f $output ]] || ! cmp -s <(jq -S . "$output") <(jq -S . "$temporary"); then
    mv -- "$temporary" "$output"
fi

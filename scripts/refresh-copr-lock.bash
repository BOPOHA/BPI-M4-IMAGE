#!/usr/bin/bash
# Covered by licenses/As-Is-Noncommercial.txt.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/release.bash"
cd "$repo"
lock=inputs.image.lock.json builds=()
while (( $# )); do
    case $1 in
        --lock) lock=${2:?}; shift 2;;
        *) [[ $1 =~ ^[1-9][0-9]*$ ]] || die 'Expected numeric COPR build IDs.'; builds+=("$1"); shift;;
    esac
done
(( ${#builds[@]} > 0 )) || die 'Usage: refresh-copr-lock.bash [--lock JSON] BUILD_ID...'
owner=$(jq -er .copr.owner "$lock") project=$(jq -er .copr.project "$lock")
[[ $owner =~ ^[A-Za-z0-9_-]+$ && $project =~ ^[A-Za-z0-9_.-]+$ ]] || die 'Invalid COPR owner/project.'
mkdir -p work cache/rpms
scratch=$(mktemp -d work/copr-lock.XXXXXXXX)
trap 'rm -rf -- "$scratch"; [[ -z ${staged:-} ]] || rm -f -- "$staged"' EXIT
api=https://copr.fedorainfracloud.org/api_3 chroot=fedora-45-aarch64
# Preflight all requested builds before downloading artifacts or updating the lock.
for id in "${builds[@]}"; do
    download "$api/build/$id" "$scratch/build-$id.json"
    jq -e --arg owner "$owner" --arg project "$project" \
        '.ownername==$owner and .projectname==$project and .state=="succeeded"' "$scratch/build-$id.json" >/dev/null || die 'Successful builds in the selected COPR project required.'
    download "$api/build-chroot/list?build_id=$id" "$scratch/chroots-$id.json"
    jq -e --arg chroot "$chroot" 'any(.items[]; .name==$chroot and .state=="succeeded")' "$scratch/chroots-$id.json" >/dev/null || die 'Native ARM64 build did not succeed.'
done
key_url="https://download.copr.fedorainfracloud.org/results/$owner/$project/pubkey.gpg"
download "$key_url" "$scratch/key.asc"
key_sha=$(sha256sum "$scratch/key.asc" | cut -d ' ' -f1)
known_key=$(jq -r '.copr.key_sha256 // empty' "$lock")
[[ -z $known_key || $known_key == "$key_sha" ]] || die 'COPR key changed; review its trust pin before refreshing.'
mkdir "$scratch/keyring"
rpm --dbpath "$repo/$scratch/keyring" --import "$scratch/key.asc"
: >"$scratch/packages.jsonl"
release=
for id in "${builds[@]}"; do
    result=$(jq -er --arg chroot "$chroot" '.items[] | select(.name==$chroot) | .result_url' "$scratch/chroots-$id.json")
    [[ $result == "https://download.copr.fedorainfracloud.org/results/$owner/$project/$chroot/"* ]] || die 'Unexpected artifact origin.'
    download "$api/build/built-packages/$id" "$scratch/results-$id.json"
    jq -r --arg chroot "$chroot" '.[$chroot].packages[] |
      select(.arch=="aarch64" or .arch=="noarch") |
      select(.name=="bpi-m4-board-support" or .name=="bpi-m4-kernel" or .name=="bpi-m4-sd-boot") |
      [.name,.version,.release,.arch] | @tsv' "$scratch/results-$id.json" >"$scratch/rows"
    while IFS=$'\t' read -r name version rpm_release arch; do
        [[ $name =~ ^[A-Za-z0-9+_.-]+$ && $version =~ ^[A-Za-z0-9+_.~]+$ && $rpm_release =~ ^[A-Za-z0-9+_.~]+$ ]] || die 'Invalid artifact metadata.'
        filename="$name-$version-$rpm_release.$arch.rpm"
        url="$result$filename" target="cache/rpms/$filename"
        download "$url" "$scratch/package.rpm"
        verify_rpm "$repo/$scratch/keyring" "$scratch/package.rpm"
        actual=$(rpm -qp --qf '%{NAME}\t%{VERSION}\t%{RELEASE}\t%{ARCH}' "$scratch/package.rpm")
        [[ $actual == "$name"$'\t'"$version"$'\t'"$rpm_release"$'\t'"$arch" ]] || die 'RPM metadata differs from COPR.'
        nevra=$(rpm -qp --qf '%{NEVRA}' "$scratch/package.rpm")
        sha=$(sha256sum "$scratch/package.rpm" | cut -d ' ' -f1)
        if [[ $name == bpi-m4-kernel ]]; then
            provides=$(rpm -qp --provides "$scratch/package.rpm")
            release=$(sed -n 's/^kernel-uname-r = //p' <<<"$provides")
        fi
        mv -- "$scratch/package.rpm" "$target"
        jq -n --arg name "$name" --arg filename "$filename" --arg nevra "$nevra" --arg arch "$arch" \
            --arg url "$url" --arg sha "$sha" --arg origin "copr:$owner/$project" --argjson id "$id" \
            '{name:$name,filename:$filename,nevra:$nevra,arch:$arch,url:$url,sha256:$sha,origin:$origin,build_id:$id}' >>"$scratch/packages.jsonl"
    done <"$scratch/rows"
done
jq -s . "$scratch/packages.jsonl" >"$scratch/packages.json"
jq --slurpfile packages "$scratch/packages.json" --arg release "$release" --arg key_url "$key_url" --arg key_sha "$key_sha" \
    '.project_packages=$packages[0] | .kernel_release=$release | .copr.key_url=$key_url | .copr.key_sha256=$key_sha' "$lock" >"$scratch/candidate.json"
validate_lock "$scratch/candidate.json"
staged=$(mktemp "$(dirname -- "$lock")/.release-lock.XXXXXXXX")
cp -- "$scratch/candidate.json" "$staged"
mv -- "$staged" "$lock"
printf 'Locked %s signed native COPR RPMs for %s.\n' "$(jq length "$scratch/packages.json")" "$release"

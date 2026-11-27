#!/usr/bin/bash
# Covered by licenses/As-Is-Noncommercial.txt.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/lib/release.bash"
cd "$repo"
lock=${1:-inputs.image.lock.json}
(( $# <= 1 )) || die 'Usage: refresh-fedora-urls.bash [LOCK]'
validate_lock "$lock"
mkdir -p work
scratch=$(mktemp -d work/fedora-urls.XXXXXXXX)
trap 'rm -rf -- "$scratch"; [[ -z ${staged:-} ]] || rm -f -- "$staged"' EXIT
jq -r '.packages | to_entries[] |
  if .value.signer != "4F50A6114CD5C6976A7F1179655A4B02F577861E" then error("Fedora signer differs") else
  (.value.filename | capture("^(?<name>.+)-(?<version>[^-]+)-(?<release>[^-]+)\\.(?<arch>aarch64|noarch)\\.rpm$")) as $p |
  [.key, ("https://kojipkgs.fedoraproject.org/packages/"+$p.name+"/"+$p.version+"/"+$p.release+"/data/signed/f577861e/"+$p.arch+"/"+.value.filename), .value.url] | @tsv end' "$lock" >"$scratch/rows"
# Pass every URL as an argument, never as shell code. Each worker owns one result.
while IFS=$'\t' read -r index url previous; do
    printf '%s\0%s\0%s\0%s\0' "$index" "$url" "$previous" "$repo/$scratch"
done <"$scratch/rows" | xargs -0 -n4 -P8 bash -c '
    set -euo pipefail
    index=$1 url=$2 previous=$3 output=$4
    if ! curl -fsSLI --proto "=https" --proto-redir "=https" --max-time 20 "$url" >/dev/null 2>&1; then url=$previous; fi
    jq -n --argjson index "$index" --arg url "$url" "{index:\$index,url:\$url}" >"$output/$index.json"
' worker
jq -s . "$scratch/"[0-9]*.json >"$scratch/urls.json"
jq --slurpfile updates "$scratch/urls.json" 'reduce $updates[0][] as $u (. ; .packages[$u.index].url=$u.url)' "$lock" >"$scratch/candidate.json"
validate_lock "$scratch/candidate.json"
staged=$(mktemp "$(dirname -- "$lock")/.fedora-lock.XXXXXXXX")
cp -- "$scratch/candidate.json" "$staged"
mv -- "$staged" "$lock"
echo 'Fedora locations reviewed; package identities and hashes preserved.'

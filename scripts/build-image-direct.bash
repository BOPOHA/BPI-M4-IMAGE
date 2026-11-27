#!/usr/bin/bash
# Rootless SD-image installation using existing RPMs and a libguestfs appliance.
set -Eeuo pipefail
export LC_ALL=C PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 022
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
cd "$repo"
profile=server
boot_mode=spi
request=
output=
report=
replace=0
check=0
while (( $# )); do
    case $1 in
        --profile) profile=${2:?}; shift 2;;
        --boot-mode) boot_mode=${2:?}; shift 2;;
        --request) request=${2:?}; shift 2;;
        --output) output=${2:?}; shift 2;;
        --work-dir) report=${2:?}; shift 2;;
        --replace) replace=1; shift;;
        --check) check=1; shift;;
        --help) echo 'Usage: build-image [--profile server|media] [--boot-mode spi|sd] [--request path] [--output path] [--work-dir path] [--replace] [--check]'; echo 'Defaults: common SPI image, Server mode. Use --boot-mode sd for legacy images.'; exit 0;;
        *) echo "Unknown option: $1" >&2; exit 1;;
    esac
done
die() { echo "$*" >&2; exit 1; }
[[ $profile == server || $profile == media ]] || die 'Profile must be server or media.'
[[ $boot_mode == sd || $boot_mode == spi ]] || die 'Boot mode must be sd or spi.'
[[ $boot_mode != spi || $profile == server ]] || die 'The common image starts in Server mode; install bpi-m4-media and select Media after boot.'
request=${request:-work/requests/$profile.json}
product=$profile
[[ $boot_mode != spi ]] || product=spi-$profile
if [[ $boot_mode == spi ]]; then
    output=${output:-out/fedora-bpi-m4.raw}
else
    output=${output:-out/fedora-bpi-m4-$product.raw}
fi
[[ ! -L $output ]] || die 'Output must not be a symlink.'
output=$(realpath -m "$output")
report=$(realpath -m "${report:-work/$product}")
[[ $report == "$repo/work/"* && $report != "$repo/work/rpms"* && $report != "$repo/work/requests"* ]] || die 'Work directory must be a separate child of work/.'
for tool in jq sha256sum parted sfdisk rpm supermin guestfish tar curl mountpoint; do
    command -v "$tool" >/dev/null || die "Missing runtime tool: $tool"
done
[[ -f $request ]] || die "Missing $request; run make request first."
[[ ! -L $output && ( ! -e $output || ( $replace == 1 && -f $output ) || $check == 1 ) ]] || die 'Output exists or is unsafe; use --replace for a regular image.'
[[ $EUID != 0 ]] || die 'Run as your regular user.'
mkdir -p "$report" "$(dirname "$output")"
scratch=$(mktemp -d "$report/run.XXXXXXXX")
manifest=$scratch/manifest.json
guest_pid=
staged=
cleanup() {
    status=$?
    trap - EXIT
    set +e
    [[ -z $guest_pid ]] || guestfish --remote="$guest_pid" exit
    [[ -z $staged ]] || rm -f "$staged"
    rm -rf "$scratch"
    (( status == 0 )) || echo "Build failed; previous completed image retained. See $report/build.log" >&2
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
exec > >(tee "$report/build.log") 2>&1
lock=$(jq -er .lock "$request")
[[ $(sha256sum "$lock" | cut -d ' ' -f 1) == "$(jq -r .lock_sha256 "$request")" ]] || die 'Lock changed; regenerate the image request.'
./scripts/validate-release-lock.bash "$lock"
[[ $(jq -r .config.preset "$request") == "$profile" ]] || die 'Request profile mismatch.'
[[ $boot_mode == spi && $profile == server ]] || die 'Only the versioned Server image is supported.'
jq -n --slurpfile request "$request" --slurpfile lock "$lock" -f scripts/image-manifest.jq >"$manifest"
mapfile -t fedora < <(jq -r '.inputs.packages[].filename | "cache/rpms/" + .' "$manifest")
mapfile -t project < <(jq -r '.project_packages[].path' "$manifest")
# Fetch only missing/changed locked RPMs; signatures are enforced by target DNF.
while IFS=$'\t' read -r filename url digest; do
    path=cache/rpms/$filename
    if [[ ! -f $path || $(sha256sum "$path" | cut -d ' ' -f 1) != "$digest" ]]; then
        [[ $url == https://* ]] || die 'Locked downloads require HTTPS.'
        if [[ $url == https://codecs.fedoraproject.org/openh264/45/aarch64/Packages/o/* ]]; then
            url=https://ciscobinary.openh264.org/$filename
        fi
        mkdir -p cache/rpms
        curl --silent --show-error --fail --location --proto '=https' --proto-redir '=https' --retry 3 -o "$path.part" "$url"
        printf '%s  %s\n' "$digest" "$path.part" | sha256sum --check --status || die 'Downloaded RPM hash differs.'
        mv "$path.part" "$path"
    fi
done < <(jq -r '(.inputs.packages[]),(.project_packages[])|[.filename,.url,.sha256]|@tsv' "$manifest")
mkdir -p cache/keys
[[ -f cache/keys/fedora-45.asc ]] || cp /usr/share/pki/rpm-gpg/RPM-GPG-KEY-fedora-45-primary cache/keys/fedora-45.asc
key_url=$(jq -er .copr.key_url "$manifest")
key_sha=$(jq -er .copr.key_sha256 "$manifest")
[[ $key_url == https://* && $key_sha =~ ^[0-9a-f]{64}$ ]] || die 'COPR HTTPS key URL and pinned hash required.'
curl --silent --show-error --fail --location --proto '=https' --proto-redir '=https' -o "$scratch/copr.asc" "$key_url"
printf '%s  %s\n' "$key_sha" "$scratch/copr.asc" | sha256sum --check --status || die 'COPR key hash differs.'
cp "$scratch/copr.asc" cache/keys/copr.asc
fedora_fpr=$(gpg --batch --no-options --show-keys --with-colons cache/keys/fedora-45.asc | awk -F: '$1=="fpr" && !found {print $10; found=1}')
[[ $fedora_fpr == 4F50A6114CD5C6976A7F1179655A4B02F577861E ]] || die 'Unexpected Fedora signing key.'
for origin in fedora copr; do
    mkdir "$scratch/rpmdb-$origin"
    key=cache/keys/copr.asc
    [[ $origin != fedora ]] || key=cache/keys/fedora-45.asc
    rpm --dbpath "$scratch/rpmdb-$origin" --import "$key"
    filter='.project_packages[].path'
    [[ $origin != fedora ]] || filter='.inputs.packages[].filename | "cache/rpms/" + .'
    while IFS= read -r path; do
        verification=$(rpmkeys --dbpath "$scratch/rpmdb-$origin" --checksig "$path") || die 'RPM signature verification failed.'
        [[ $verification == *'digests signatures OK'* ]] || die 'RPM lacks a trusted signature.'
    done < <(jq -r "$filter" "$manifest")
done
{ jq -r '.inputs.packages[]|.sha256+"  cache/rpms/"+.filename' "$manifest"
  jq -r '.project_packages[]|.sha256+"  "+.path' "$manifest"
  } | sha256sum --check --strict >"$report/inputs.log"
while IFS=$'\t' read -r filename nevra arch; do
    [[ $(rpm -qp --qf '%{NEVRA}\t%{ARCH}' "cache/rpms/$filename") == "$nevra"$'\t'"$arch" ]] || die 'RPM header differs from locked identity.'
done < <(jq -r '(.inputs.packages[]),(.project_packages[])|[.filename,.nevra,.arch]|@tsv' "$manifest")
echo "Verified ${#fedora[@]} Fedora and ${#project[@]} project RPMs for $profile."
(( check == 0 )) || exit 0
appliance=$scratch/appliance
mkdir -p "$appliance/supermin.d"
supermin --prepare --use-installed -o "$appliance/extra" dnf5 jq qemu-user-static-aarch64
base=$(rpm --eval '%{_libdir}')/guestfs/supermin.d
cp -a "$base/." "$appliance/supermin.d/"
cp "$appliance/extra/base.tar.gz" "$appliance/supermin.d/direct-runtime.tar.gz"
cat "$appliance/extra/packages" >>"$appliance/supermin.d/packages"
export LIBGUESTFS_PATH=$appliance
image=$scratch/image.raw
truncate -s "$(jq -r .raw_bytes "$manifest")" "$image"
boot_start=$(jq -r .layout.boot_start "$manifest")
boot_sectors=$(jq -r .layout.boot_sectors "$manifest")
root_start=$(jq -r .layout.root_start "$manifest")
root_uuid=$(jq -r .layout.root_uuid "$manifest")
disk_id=$(printf '%08X' "$(jq -r .layout.disk_id "$manifest")")
parted --script --align none "$image" mklabel msdos \
    mkpart primary fat32 "${boot_start}s" "$((boot_start+boot_sectors-1))s" \
    mkpart primary ext4 "${root_start}s" 100% set 1 lba on
sfdisk --disk-id "$image" "0x$disk_id"
extra=()

tar -cf "$scratch/inputs.tar" "${fedora[@]}" "${project[@]}" "${extra[@]}" cache/keys/fedora-45.asc cache/keys/copr.asc
# RPM staging has its own temporary disk so a 1 GiB server root need not hold
# both installed files and the entire RPM download transaction at once.
input_mib=$(( ($(stat -c %s "$scratch/inputs.tar")+67108864+1048575)/1048576 ))
truncate -s "${input_mib}M" "$scratch/inputs.raw"
listen=$(guestfish --listen)
guest_pid=$(printf '%s\n' "$listen" | sed -n 's/^GUESTFISH_PID=\([0-9]*\);.*/\1/p')
[[ -n $guest_pid ]] || die 'Could not start guestfish.'
g() { guestfish --remote="$guest_pid" "$@"; }
g add-drive-opts "$image" format:raw
g add-drive-opts "$scratch/inputs.raw" format:raw
g run
g debug sh "set -e; mkfs.fat -F 32 -n BPI-BOOT -i $disk_id /dev/sda1; mkfs.ext4 -F -L BPI_M4_FEDORA -U $root_uuid -E root_owner=0:0,lazy_itable_init=0,lazy_journal_init=0 /dev/sda2; mkfs.ext2 -q -F /dev/sdb"
g mount /dev/sda2 /
g mkdir-p /tmp/direct-inputs
g mount /dev/sdb /tmp/direct-inputs
g tar-in "$scratch/inputs.tar" /tmp/direct-inputs
g upload "$manifest" /tmp/direct-inputs/manifest.json
g upload "$repo/scripts/image-appliance-worker.bash" /tmp/direct-worker.bash
echo 'Installing and provisioning in the rootless appliance...'
g debug sh '/bin/bash /sysroot/tmp/direct-worker.bash; status=$?; printf "%s\n" "$status" >/sysroot/tmp/direct-status' >"$report/appliance-install.log" 2>&1
g download /tmp/direct-status "$scratch/status"
g download /tmp/direct-reports.tar "$scratch/reports.tar"
tar -xf "$scratch/reports.tar" -C "$report"
if [[ $(cat "$scratch/status") != 0 ]]; then tail -40 "$report/appliance-install.log"; die 'Appliance installation failed.'; fi
g umount /tmp/direct-inputs
for file in direct-inputs direct-worker.bash direct-reports.tar direct-status; do g rm-rf "/tmp/$file"; done
g umount-all
g sync
g exit
guest_pid=
jq --rawfile packages "$report/new-packages.txt" --slurpfile boot "$report/boot-files.json" \
    '.packages=($packages|split("\n")|map(select(length>0))) | .artifacts_sha256=$boot[0]' "$manifest" >"$scratch/final-manifest.json"
if [[ $boot_mode == spi ]]; then
    jq --slurpfile kernel "$report/kernel-manifest.json" --slurpfile initrd "$report/initramfs-manifest.json" \
        '.kernel=$kernel[0] | .initramfs=$initrd[0]' "$scratch/final-manifest.json" >"$scratch/spi-manifest.json"
    mv "$scratch/spi-manifest.json" "$scratch/final-manifest.json"
fi
sha=$(sha256sum "$image" | cut -d ' ' -f 1)
jq --arg sha "$sha" '.raw_sha256=$sha' "$scratch/final-manifest.json" >"$scratch/publish-manifest.json"
# Completed image replaces an existing file only after successful installation/checks.
# Copy on the output filesystem before rename, even for a custom OUTPUT path.
staged=$(mktemp "$(dirname "$output")/.bpi-image.XXXXXXXX")
cp --sparse=always "$image" "$staged"
chmod 0644 "$staged"
mv -f "$staged" "$output"
staged=
mv "$scratch/publish-manifest.json" "$output.manifest.json"
printf '%s  %s\n' "$sha" "$(basename "$output")" >"$output.sha256"
printf 'Created %s; %s RPMs installed. No hardware boot tested.\n' "$output" "$(wc -l <"$report/new-packages.txt")"

$request[0] as $r | $r.config as $c | $lock[0] as $l |
if $c.preset != "server" or $l.kernel_release == null or $l.copr == null or
   ($l.project_packages | length) == 0 then error("Complete the published COPR release input lock first") else
["sector_bytes","boot_start","boot_sectors","root_start","root_sectors","disk_id","root_uuid"] as $fields |
{schema:3, inputs:$l, config:$c, layout:($c|with_entries(select(.key as $k|$fields|index($k)))),
 boot_mode:"spi", input_lock_sha256:$r.lock_sha256, image_profile:"server", kernel_profile:$c.kernel_profile,
 raw_bytes:(($c.root_start+$c.root_sectors)*512), kernel:{release:$l.kernel_release},
 project_packages:[$l.project_packages[]|. + {path:("cache/rpms/"+.filename)}],
 copr:$l.copr, hardware_boot_validated:false, qualification:"host-built, hardware-unqualified"} end

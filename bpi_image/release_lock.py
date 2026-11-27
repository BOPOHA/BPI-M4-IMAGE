"""Validate the public package interface without source checkouts."""
import json
import re
import sys
from pathlib import Path

def validate(lock):
    if (lock.get('schema'), lock.get('release'), lock.get('arch'), lock.get('preset')) != (3,45,'aarch64','server'):
        raise ValueError('Expected Fedora 45 aarch64 Server lock')
    copr = lock.get('copr')
    if not isinstance(copr, dict) or not all(copr.get(k) for k in ('owner','project','key_url','key_sha256')):
        raise ValueError('Published COPR repository and pinned key required')
    if not copr['key_url'].startswith('https://') or not re.fullmatch('[0-9a-f]{64}',copr['key_sha256']):
        raise ValueError('Invalid COPR key URL/hash')
    names=set(); identities=set()
    for origin, packages in [('fedora',lock['packages']),('copr',lock['project_packages'])]:
        for p in packages:
            if not all(p.get(k) for k in ('filename','nevra','arch','url','sha256')):
                raise ValueError('Incomplete RPM record')
            if Path(p['filename']).name != p['filename'] or not p['filename'].endswith('.rpm'):
                raise ValueError('Unsafe RPM filename')
            if p['arch'] not in ('aarch64','noarch') or not p['url'].startswith('https://') or not re.fullmatch('[0-9a-f]{64}',p['sha256']):
                raise ValueError('Invalid RPM architecture, URL or hash')
            if p['nevra'] in identities: raise ValueError('Duplicate RPM identity')
            identities.add(p['nevra'])
            if origin=='copr':
                if p.get('origin') != f"copr:{copr['owner']}/{copr['project']}": raise ValueError('COPR origin differs')
                names.add(p.get('name'))
    if names != {'bpi-m4-board-support','bpi-m4-kernel','bpi-m4-sd-boot'}:
        raise ValueError('Default Server lock requires exactly board, kernel and generic boot packages')
    if not re.fullmatch(r'7\.3\.5-bpi_m4_fc_p10\.r[1-9][0-9]*\.[0-9a-f]{12}',lock.get('kernel_release') or ''):
        raise ValueError('Expected versioned Server kernel ABI')
    return lock

if __name__=='__main__':
    try: validate(json.loads(Path(sys.argv[1]).read_text()))
    except (ValueError,KeyError) as e: raise SystemExit('Invalid release lock: '+str(e))

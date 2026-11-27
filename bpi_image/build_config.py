"""Configuration and layout identities used by RPM preparation and Make."""
import argparse
import json
from pathlib import Path
import re
import uuid
import yaml
from .common import ROOT, sha, write_json

def layout(root_size_mib=4096, root_uuid=None):
    if not isinstance(root_size_mib, int) or not 1024 <= root_size_mib <= 16384:
        raise ValueError('root_size_mib must be 1024..16384')
    return {'sector_bytes': 512, 'boot_start': 2048, 'boot_sectors': 524288,
            'root_start': 526336, 'root_sectors': root_size_mib * 2048,
            'disk_id': 0xb1395f45, 'root_uuid': str(uuid.UUID(root_uuid)) if root_uuid else str(uuid.uuid4())}


def configuration(args):
    config=yaml.safe_load((ROOT/'config/example.yaml').read_text())
    if args.config:
        loaded=yaml.safe_load(args.config.read_text())
        if not isinstance(loaded,dict): raise ValueError('YAML configuration must be a mapping')
        unknown=set(loaded)-set(config)-{'root_uuid','kernel_profile'}
        if unknown: raise ValueError('Unknown YAML options: '+', '.join(sorted(unknown)))
        config.update(loaded)
    for name in ('release','arch','preset','jobs','root_size_mib'):
        value=getattr(args,name)
        if value is not None: config[name]=value
    if config['release']!=45 or config['arch']!='aarch64': raise ValueError('Only Fedora 45 aarch64 has reviewed inputs')
    if not isinstance(config['jobs'],int) or not 1<=config['jobs']<=64: raise ValueError('jobs must be 1..64')
    if not (ROOT/'presets'/(config['preset']+'.yaml')).is_file(): raise ValueError('Unknown package preset')
    config.setdefault('kernel_profile', 'peripherals')
    if config['kernel_profile'] != 'peripherals':
        raise ValueError('Server/media profiles require the peripheral kernel and watchdog reboot support')
    if not isinstance(config['uart_root_autologin'], bool):
        raise ValueError('uart_root_autologin must be true or false')
    keys=config.get('ssh_authorized_keys')
    if not isinstance(keys,list) or not all(isinstance(x,str) for x in keys): raise ValueError('ssh_authorized_keys must be a list of public key strings')
    config['ssh_authorized_keys'] = keys + [p.read_text().strip() for p in args.ssh_key]
    if args.lock is None: args.lock=ROOT/'inputs.image.lock.json'
    if args.lock.exists():
        seed='bpi-m4:'+sha(args.lock)+':'+str(config['root_size_mib'])
        root_uuid=config.get('root_uuid') or str(uuid.uuid5(uuid.NAMESPACE_URL,seed))
    else: root_uuid=config.get('root_uuid')
    config.update(layout(config['root_size_mib'],root_uuid))
    return config


def parser():
    p=argparse.ArgumentParser(description='Record image provisioning and RPM layout inputs')
    p.add_argument('--config', type=Path)
    p.add_argument('--preset', choices=['server','media'], default='server')
    p.add_argument('--lock', type=Path)
    p.add_argument('--root-size-mib', type=int)
    p.add_argument('--jobs', type=int, default=8)
    p.add_argument('--ssh-key', type=Path, action='append', default=[])
    p.set_defaults(release=None, arch=None)
    return p

def request(args):
    config=configuration(args)
    if not re.fullmatch('[a-z_][a-z0-9_-]{0,31}', config['username']): raise ValueError('Invalid username')
    if not re.fullmatch('[a-zA-Z0-9][a-zA-Z0-9.-]{0,62}', config['hostname']): raise ValueError('Invalid hostname')
    for key in config['ssh_authorized_keys']:
        if '\n' in key or not re.match(r'^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(?:256|384|521)) [A-Za-z0-9+/]+={0,2}(?: |$)', key):
            raise ValueError('Invalid SSH public key')
    return {'config':config, 'lock':str(args.lock.absolute()), 'lock_sha256':sha(args.lock)}

if __name__=='__main__':
    p=parser()
    p.add_argument('--write-request', type=Path, required=True)
    args=p.parse_args()
    value=request(args)
    if not args.write_request.exists() or json.loads(args.write_request.read_text()) != value:
        write_json(args.write_request, value)

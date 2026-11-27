"""Lock successful native COPR releases using only public APIs and RPM tools."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import urllib.request
ROOT = Path(__file__).absolute().parents[1]

def write_json(path, value):
    with path.open('w') as output:
        json.dump(value, output, indent=4)
        output.write('\n')

from .release_lock import validate

API='https://copr.fedorainfracloud.org/api_3'
CHROOT='fedora-45-aarch64'

def download(url):
    if not url.startswith('https://'): raise ValueError('HTTPS required')
    with urllib.request.urlopen(url,timeout=90) as r:
        if not r.url.startswith('https://'): raise ValueError('HTTPS redirect required')
        return r.read()

def api(path): return json.loads(download(API+path))

def lock_release(path, builds):
    lock=json.loads(path.read_text()); packages=[]; release=None
    for build_id in builds:
        build=api('/build/'+str(build_id))
        if (build['ownername'],build['projectname'],build['state']) != ('vorona','bpi-m4','succeeded'):
            raise ValueError('Build must be successful in vorona/bpi-m4')
        chroots=api('/build-chroot/list?build_id='+str(build_id))['items']
        chroot=next(c for c in chroots if c['name']==CHROOT)
        if chroot['state']!='succeeded': raise ValueError('Native ARM64 chroot did not succeed')
        results=api('/build/built-packages/'+str(build_id))[CHROOT]['packages']
        for p in results:
            if p['arch'] not in ('aarch64','noarch'): continue
            if p['name'] not in {'bpi-m4-board-support','bpi-m4-kernel','bpi-m4-sd-boot'}: continue
            filename=f"{p['name']}-{p['version']}-{p['release']}.{p['arch']}.rpm"
            url=chroot['result_url']+filename
            content=download(url); target=ROOT/'cache/rpms'/filename
            target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(content)
            nevra=subprocess.check_output(['rpm','-qp','--qf','%{NEVRA}',target],text=True)
            record={'name':p['name'],'filename':filename,'nevra':nevra,'arch':p['arch'],
                    'url':url,'sha256':hashlib.sha256(content).hexdigest(),'origin':'copr:vorona/bpi-m4','build_id':build_id}
            packages.append(record)
            if p['name']=='bpi-m4-kernel':
                provides=subprocess.check_output(['rpm','-qp','--provides',target],text=True).splitlines()
                release=next(v.split(' = ',1)[1] for v in provides if v.startswith('kernel-uname-r = '))
    key_url='https://download.copr.fedorainfracloud.org/results/vorona/bpi-m4/pubkey.gpg'
    key=download(key_url)
    lock.update(copr={'owner':'vorona','project':'bpi-m4','key_url':key_url,'key_sha256':hashlib.sha256(key).hexdigest()},
                project_packages=packages,kernel_release=release)
    validate(lock)
    # Lock only signed artifacts, independently from the Fedora trust database.
    import tempfile
    (ROOT/'work').mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=ROOT/'work') as t:
        temp=Path(t);keyfile=temp/'copr.asc';keyfile.write_bytes(key)
        db=temp/'db';db.mkdir()
        subprocess.run(['rpm','--dbpath',db,'--import',keyfile],check=True)
        for p in packages:
            output=subprocess.check_output(['rpmkeys','--dbpath',db,'--checksig',ROOT/'cache/rpms'/p['filename']],text=True)
            if 'digests signatures OK' not in output: raise ValueError('RPM signature missing')
    write_json(path,lock)
    return lock

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('build_ids',nargs='+',type=int)
    p.add_argument('--lock',type=Path,default=ROOT/'inputs.image.lock.json')
    args=p.parse_args();lock_release(args.lock,args.build_ids)

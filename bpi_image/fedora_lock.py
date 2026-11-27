"""Retain exact signed Fedora RPMs via stable Koji archive locations."""
import concurrent.futures
import json
import re
import urllib.request
from pathlib import Path
ROOT = Path(__file__).absolute().parents[1]
FEDORA_FPR = '4F50A6114CD5C6976A7F1179655A4B02F577861E'

def write_json(path, value):
    with path.open('w') as output:
        json.dump(value, output, indent=4)
        output.write('\n')


def archived_url(package):
    if package.get('signer')!=FEDORA_FPR: raise ValueError('Fedora signer differs')
    m=re.fullmatch(r'(.+)-([^-]+)-([^-]+)\.(aarch64|noarch)\.rpm',package['filename'])
    if not m: raise ValueError('Invalid Fedora RPM filename')
    name,version,release,arch=m.groups()
    return f'https://kojipkgs.fedoraproject.org/packages/{name}/{version}/{release}/data/signed/{FEDORA_FPR[-8:].lower()}/{arch}/{package["filename"]}'

def candidate(package):
    url=archived_url(package)
    try:
        with urllib.request.urlopen(urllib.request.Request(url,method='HEAD'),timeout=20) as r:
            if r.status==200:return url
    except (OSError,ValueError):pass
    return package['url']

if __name__=='__main__':
    path=ROOT/'inputs.image.lock.json';lock=json.loads(path.read_text())
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        urls=list(pool.map(candidate,lock['packages']))
    count=0
    for p,url in zip(lock['packages'],urls):
        if p['url']!=url:p['url']=url;count+=1
    write_json(path,lock)
    print(f'{count} package URLs now use signed Koji archives; identities and hashes unchanged.')

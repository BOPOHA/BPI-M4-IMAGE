import copy
import unittest
from bpi_image.release_lock import validate

class ReleaseLockTests(unittest.TestCase):
    def lock(self):
        record={'filename':'base.rpm','nevra':'base-1-1.aarch64','arch':'aarch64','url':'https://example.org/base.rpm','sha256':'a'*64}
        return {'schema':3,'release':45,'arch':'aarch64','preset':'server','packages':[record],
          'kernel_release':'7.3.5-bpi_m4_fc_p10.r5.0123456789ab',
          'copr':{'owner':'owner','project':'bpi','key_url':'https://example.org/key','key_sha256':'b'*64},
          'project_packages':[{**record,'name':n,'filename':n+'.rpm','nevra':n+'-1-1.aarch64','origin':'copr:owner/bpi'} for n in ('bpi-m4-board-support','bpi-m4-kernel','bpi-m4-sd-boot')]}
    def test_reviewed_server_set(self): validate(self.lock())
    def test_rejects_unpublished_keys_and_wrong_origins(self):
        for field in ('key_url','key_sha256'):
            lock=self.lock();lock['copr'][field]='bad'
            with self.assertRaises(ValueError):validate(lock)
        lock=self.lock();lock['project_packages'][0]['origin']='copr:other/bpi'
        with self.assertRaises(ValueError):validate(lock)
    def test_rejects_unsafe_download_and_optional_packages(self):
        lock=self.lock();lock['packages'][0]['filename']='../escape.rpm'
        with self.assertRaises(ValueError):validate(lock)
        lock=self.lock();lock['project_packages'][0]['name']='bpi-m4-spi'
        with self.assertRaises(ValueError):validate(lock)

"""Exercise native read-back checks with files; never write a physical device."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'scripts/flash-sd.bash'


class FlashTests(unittest.TestCase):
    def run_helper(self, code, *args):
        return subprocess.run(
            ['bash', '-c', 'source "$1"; shift; ' + code, 'flash-test',
             str(SCRIPT), *(str(arg) for arg in args)],
            capture_output=True, text=True)

    def test_direct_readback_checks_only_image_bytes_including_partial_final_block(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / 'readback'
            payload = b'board-SD' * (512 * 1024 + 64)  # 4 MiB + 512 bytes
            target.write_bytes(payload + b'existing unused card space')
            digest = hashlib.sha256(payload).hexdigest()
            result = self.run_helper('verify_readback "$@"', target, len(payload), digest)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn('VERIFIED:', result.stdout)

    def test_corruption_and_short_reads_cannot_pass(self):
        payload = b'SD' * 4096
        digest = hashlib.sha256(payload).hexdigest()
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / 'readback'
            for contents in (b'X' + payload[1:], payload[:512]):
                with self.subTest(size=len(contents)):
                    target.write_bytes(contents)
                    result = self.run_helper('verify_readback "$@"', target, len(payload), digest)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertNotIn('VERIFIED:', result.stdout)
                    self.assertIn('checksum mismatch', result.stderr)

    def test_read_error_fails_even_if_emitted_bytes_match(self):
        with tempfile.TemporaryDirectory() as temporary:
            target = Path(temporary) / 'readback'
            payload = b'SD' * 4096
            target.write_bytes(payload)
            result = self.run_helper(
                'dd() { command dd "$@"; return 1; }; verify_readback "$@"',
                target, len(payload), hashlib.sha256(payload).hexdigest())
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('SD read-back failed', result.stderr)
            self.assertNotIn('VERIFIED:', result.stdout)

    def test_source_checksum_rejects_tampering_and_wrong_filename(self):
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / 'SD image.raw'
            payload = b'SD' * 4096
            image.write_bytes(payload)
            digest = hashlib.sha256(payload).hexdigest()
            checksum = Path(str(image) + '.sha256')
            checksum.write_text(f'{digest}  {image.name}\n')
            result = self.run_helper('check_image "$@"', image)
            self.assertEqual(result.returncode, 0, result.stderr)
            image.write_bytes(b'X' + payload[1:])
            result = self.run_helper('check_image "$@"', image)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Source image checksum failed', result.stderr)
            checksum.write_text(f'{digest}  another.raw\n')
            result = self.run_helper('check_image "$@"', image)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('must name this image', result.stderr)

    def test_rejects_partitions_mounted_disks_swap_readonly_and_small_cards(self):
        disk = {'name': '/dev/flash-test', 'type': 'disk', 'size': 8192,
                'ro': False, 'mountpoints': [None]}
        result = self.run_helper('check_device_info "$@"', disk['name'], 8192,
                                 json.dumps({'blockdevices': [disk]}))
        self.assertEqual(result.returncode, 0, result.stderr)
        invalid = [dict(disk, type='part'), dict(disk, size=4096),
                   dict(disk, ro=True), dict(disk, mountpoints=['/']),
                   dict(disk, children=[{'name': '/dev/flash-test1',
                                        'mountpoints': ['/run/media/SD']}]),
                   dict(disk, children=[{'name': '/dev/flash-test2',
                                        'mountpoints': ['[SWAP]']}])]
        for target in invalid:
            with self.subTest(target=target):
                result = self.run_helper('check_device_info "$@"', disk['name'], 8192,
                                         json.dumps({'blockdevices': [target]}))
                self.assertNotEqual(result.returncode, 0)



    def test_regular_files_are_never_flash_targets(self):
        with tempfile.TemporaryDirectory() as temporary:
            image = Path(temporary) / 'image.raw'
            payload = b'SD' * 4096
            image.write_bytes(payload)
            Path(str(image) + '.sha256').write_text(
                f'{hashlib.sha256(payload).hexdigest()}  {image.name}\n')
            target = Path(temporary) / 'target'
            target.write_bytes(b'keep')
            result = subprocess.run([str(SCRIPT), str(image), str(target)],
                                    capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Not a block device', result.stderr)
            self.assertEqual(target.read_bytes(), b'keep')

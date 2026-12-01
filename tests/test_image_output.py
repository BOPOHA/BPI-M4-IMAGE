"""Check image publication without mounts, loop devices, or root commands."""
import os
from pathlib import Path
import subprocess
import tempfile
from unittest import TestCase

ROOT = Path(__file__).resolve().parent.parent


class ImageOutputTests(TestCase):
    def check_cleanup(self, *, complete=1, status=0, detach_fail=0,
                      unmount_fail=0, sync_fail=0, existing=False):
        source = (ROOT / 'bootstrap-rootfs.sh').read_text()
        body = source.split('\ncleanup() {\n', 1)[1].split('\n}\ntrap cleanup EXIT\n', 1)[0]
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            (directory / 'rootfs').mkdir()
            image = directory / 'test.img'
            partial = directory / 'test.img.123456.tmp'
            partial.write_bytes(b'complete image')
            if existing:
                image.write_bytes(b'existing image')
            script = '''set -euo pipefail
ROOTFS=$TEST_DIR/rootfs
IMAGE=$TEST_DIR/test.img
TEMP_IMAGE=$TEST_DIR/test.img.123456.tmp
output_dir=$TEST_DIR
LOOP=fake-loop
BUILD_COMPLETE=$TEST_COMPLETE
sync() { return "$TEST_SYNC_FAIL"; }
mountpoint() { [[ $TEST_UNMOUNT_FAIL == 1 && ( ${@: -1} == "$ROOTFS/" || ${@: -1} == "$ROOTFS" ) ]]; }
umount() { return "$TEST_UNMOUNT_FAIL"; }
losetup() { printf 'detach\n' >>"$TEST_DIR/events"; return "$TEST_DETACH_FAIL"; }
mv() {
    [[ -z $LOOP && ! -d $ROOTFS ]] || return 1
    printf 'rename\n' >>"$TEST_DIR/events"
    command mv "$@"
}
cleanup() {
''' + body + '''
}
trap cleanup EXIT
exit "$TEST_STATUS"
'''
            environment = dict(os.environ, TEST_DIR=temporary,
                               TEST_COMPLETE=str(complete), TEST_STATUS=str(status),
                               TEST_DETACH_FAIL=str(detach_fail),
                               TEST_UNMOUNT_FAIL=str(unmount_fail), TEST_SYNC_FAIL=str(sync_fail))
            result = subprocess.run(['bash', '-c', script], env=environment,
                                    text=True, capture_output=True)
            return (result.returncode,
                    image.read_bytes() if image.exists() else None,
                    partial.exists(),
                    (directory / 'events').read_text().splitlines())

    def test_completed_image_is_renamed_after_cleanup(self):
        self.assertEqual(self.check_cleanup(),
                         (0, b'complete image', False, ['detach', 'rename']))

    def test_failed_build_does_not_create_a_final_image(self):
        self.assertEqual(self.check_cleanup(complete=0, status=17),
                         (17, None, False, ['detach']))

    def test_early_success_exit_does_not_publish_an_incomplete_image(self):
        self.assertEqual(self.check_cleanup(complete=0),
                         (1, None, False, ['detach']))

    def test_interrupt_does_not_publish_an_image(self):
        self.assertEqual(self.check_cleanup(status=130),
                         (130, None, False, ['detach']))

    def test_loop_cleanup_failure_keeps_only_the_temporary_file(self):
        self.assertEqual(self.check_cleanup(detach_fail=1),
                         (1, None, True, ['detach']))

    def test_unmount_failure_keeps_only_the_temporary_file(self):
        self.assertEqual(self.check_cleanup(unmount_fail=1),
                         (1, None, True, ['detach']))

    def test_sync_failure_does_not_publish_an_image(self):
        self.assertEqual(self.check_cleanup(sync_fail=1),
                         (1, None, False, ['detach']))

    def test_another_build_cannot_replace_an_existing_image(self):
        self.assertEqual(self.check_cleanup(existing=True),
                         (1, b'existing image', False, ['detach', 'rename']))

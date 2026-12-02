"""Validate package arguments without running image or host commands."""
import os
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ExtraPackages(unittest.TestCase):
    def parse(self, value):
        source = (ROOT/'bootstrap-rootfs.sh').read_text()
        body = source.split('parse_extra_packages() {\n', 1)[1].split('\n}\nparse_extra_packages', 1)[0]
        script = 'set -euo pipefail\nparse_extra_packages() {\n'+body+'\n}\nparse_extra_packages\n'
        script += 'for p in "${extra_packages[@]}"; do printf "%s\\n" "$p"; done\n'
        return subprocess.run(['bash', '-c', script], capture_output=True, text=True,
                              env=dict(os.environ, EXTRA_PACKAGES=value))

    def test_empty_and_desktop_package_lists(self):
        self.assertEqual(self.parse('').stdout, '')
        result = self.parse('bpi-m4-meta-xfce falkon')
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), ['bpi-m4-meta-xfce', 'falkon'])

    def test_options_paths_and_multiline_arguments_are_rejected(self):
        for value in ('--nogpgcheck', '../package.rpm', 'a;echo', 'a\nb', 'a\rb'):
            with self.subTest(value=value):
                self.assertNotEqual(self.parse(value).returncode, 0)

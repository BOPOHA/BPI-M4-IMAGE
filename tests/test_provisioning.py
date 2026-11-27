"""Configuration rejects unsafe provisioning values before RPM/image work."""
from pathlib import Path
import tempfile
import unittest
from bpi_image.build_config import configuration, parser, request

class ProvisioningTests(unittest.TestCase):
    def test_uart_switch_rejects_string_instead_of_yaml_boolean(self):
        with tempfile.TemporaryDirectory() as temporary:
            path=Path(temporary)/'config.yaml'
            path.write_text('uart_root_autologin: "false"\n')
            with self.assertRaisesRegex(ValueError,'uart_root_autologin must be true or false'):
                configuration(parser().parse_args(['--config',str(path)]))

    def test_public_key_and_username_validation(self):
        with tempfile.TemporaryDirectory() as temporary:
            path=Path(temporary)/'config.yaml'
            for value,message in [('username: bad/name\n','Invalid username'),
                                  ('ssh_authorized_keys: ["not a public key"]\n','Invalid SSH public key')]:
                path.write_text(value)
                with self.assertRaisesRegex(ValueError,message):
                    request(parser().parse_args(['--config',str(path)]))

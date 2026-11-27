import tempfile
from pathlib import Path
from unittest import TestCase
from unittest.mock import patch
from bpi_image.copr_lock import lock_release

class CoprRefreshTests(TestCase):
    def test_failed_or_wrong_owner_build_cannot_replace_existing_lock(self):
        with tempfile.TemporaryDirectory() as t:
            lock=Path(t)/'lock.json';lock.write_text('{}')
            for state,owner in [('failed','vorona'),('running','vorona'),('succeeded','other')]:
                with patch('bpi_image.copr_lock.api',return_value={'ownername':owner,'projectname':'bpi-m4','state':state}):
                    with self.assertRaises(ValueError):lock_release(lock,[1])
                self.assertEqual(lock.read_text(),'{}')

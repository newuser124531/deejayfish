"""Exercise the portable process lookup in both standalone phone scripts."""
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class DeviceToolTests(unittest.TestCase):
    def run_lookup(self, script, executables):
        text = (ROOT / 'tools' / script).read_text()
        function = text[text.index('find_app_pid(){'):text.index('\npid=$(find_app_pid)')]
        with tempfile.TemporaryDirectory() as temporary:
            proc = Path(temporary) / 'proc'
            proc.mkdir()
            for pid, target in executables.items():
                directory = proc / str(pid)
                directory.mkdir()
                if target is not None:
                    (directory / 'exe').symlink_to(target)
            # Exercise the actual embedded function against synthetic proc entries.
            function = function.replace('/proc/[0-9]*/exe', '"$1"/[0-9]*/exe')
            return subprocess.run(['sh', '-c', function + '\nfind_app_pid "$1"', 'fixture', str(proc)],
                                  capture_output=True, text=True)

    def test_unique_exact_executable(self):
        for script in ('security-device.sh', 'device-metrics.sh'):
            with self.subTest(script=script):
                result = self.run_lookup(script, {100: '/usr/bin/harbour-deejayfish',
                    101: '/usr/bin/harbour-deejayfish-helper', 102: '/usr/bin/harbour-opendeezer',
                    103: None})
                self.assertEqual(result.returncode, 0)
                self.assertEqual(result.stdout.strip(), '100')

    def test_missing_or_ambiguous_executable(self):
        for script in ('security-device.sh', 'device-metrics.sh'):
            for executables in ({}, {100: None}, {100: '/usr/bin/harbour-opendeezer'},
                    {100: '/usr/bin/harbour-deejayfish', 101: '/usr/bin/harbour-deejayfish'}):
                with self.subTest(script=script, executables=executables):
                    result = self.run_lookup(script, executables)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertEqual(result.stdout, '')

    def test_legacy_package_conflict_and_entrypoint(self):
        self.assertIn('Conflicts: harbour-opendeezer', (ROOT / 'rpm/harbour-deejayfish.spec').read_text())
        self.assertTrue((ROOT / 'qml/harbour-deejayfish.qml').is_file())
        self.assertFalse((ROOT / 'qml/harbour-opendeezer.qml').exists())
        for script in ('security-device.sh', 'device-metrics.sh'):
            subprocess.run(['sh', '-n', str(ROOT / 'tools' / script)], check=True)
            self.assertNotIn('pidof -s', (ROOT / 'tools' / script).read_text())

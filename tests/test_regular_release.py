"""Regular-release metadata and publication contract; no network or device access."""
from pathlib import Path
import shlex
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RegularReleaseTests(unittest.TestCase):
    def test_regular_rpm_and_display_version(self):
        spec = (ROOT/'rpm/harbour-deejayfish.spec').read_text().splitlines()
        self.assertIn('Version: 1.1.16', spec)
        self.assertIn('Release: 2', spec)
        self.assertIn('Name: harbour-deejayfish', spec)
        page = (ROOT/'qml/pages/SettingsPage.qml').read_text()
        self.assertIn('setApplicationVersion(QStringLiteral("1.1.16"))', (ROOT/'src/main.cpp').read_text())
        self.assertNotIn('Unofficial client',page)
        self.assertNotIn('1.1.16 RC', page)

    def test_regular_release_publication_contract(self):
        script = ROOT/'tools/publish-public-1.1.16-deejayfish.sh'
        subprocess.run(['sh', '-n', str(script)], check=True)
        source = script.read_text()
        command = next(line for line in source.splitlines()
                       if line.startswith('gh release create '))
        args = shlex.split(command)
        self.assertIn('TAG=v1.1.16\n', source)
        self.assertIn('--verify-tag', args)
        self.assertIn('--latest', args)
        self.assertIn('$STAGE/$RPM', args)
        self.assertNotIn('--prerelease', args)
        self.assertNotIn('--draft', args)
        self.assertIn('(.isDraft == false and .isPrerelease == false)', source)
        self.assertIn('= PUBLIC', source)
        self.assertIn('RELEASE-NOTES.md', args)
        self.assertTrue((ROOT/'RELEASE-NOTES.md').is_file())

"""Regular-release metadata and publication contract; no network or device access."""
from pathlib import Path
import shlex
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RegularReleaseTests(unittest.TestCase):
    def test_regular_rpm_and_display_version(self):
        spec = (ROOT/'rpm/harbour-deejayd.spec').read_text().splitlines()
        self.assertIn('Version: 1.1.27', spec)
        self.assertIn('Release: 1', spec)
        self.assertIn('Name: harbour-deejayd', spec)
        summary = 'Unofficial Deezer client for Sailfish OS'
        self.assertIn('Summary: ' + summary, spec)
        self.assertEqual((ROOT/'RELEASE-NOTES.md').read_text().splitlines()[0], summary)
        page = (ROOT/'qml/pages/SettingsPage.qml').read_text()
        self.assertIn('setApplicationVersion(QStringLiteral("1.1.27"))', (ROOT/'src/main.cpp').read_text())
        self.assertIn('text: appDisplayName + " " + appVersion', page)

    def test_regular_release_publication_contract(self):
        script = ROOT/'tools/publish-public-1.1.26-deejayd.sh'
        subprocess.run(['sh', '-n', str(script)], check=True)
        source = script.read_text()
        command = next(line for line in source.splitlines()
                       if line.startswith('gh release create '))
        args = shlex.split(command)
        self.assertIn('TAG=v1.1.26\n', source)
        self.assertIn('--verify-tag', args)
        self.assertNotIn('--latest', args)
        self.assertIn('$STAGE/$RPM', args)
        self.assertIn('--prerelease', args)
        self.assertNotIn('--draft', args)
        self.assertIn('(.isDraft == false and .isPrerelease == true)', source)
        self.assertIn('= PUBLIC', source)
        self.assertIn('RELEASE-NOTES.md', args)
        self.assertIn('Newuser Deejay D 1.1.26', args)
        self.assertTrue((ROOT/'RELEASE-NOTES.md').is_file())

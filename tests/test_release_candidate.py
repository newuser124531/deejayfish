"""1.1.0 source contracts and release curation fixtures; no Docker or device access."""
import configparser
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
spec = importlib.util.spec_from_file_location('curation', ROOT / 'tools/curate-release.py')
curation = importlib.util.module_from_spec(spec)
spec.loader.exec_module(curation)


class ReleaseCandidateTests(unittest.TestCase):
    def test_left_grip_separate_from_swipe_and_menu(self):
        source = (ROOT / 'qml/pages/QueuePage.qml').read_text()
        self.assertIn('id: grip; anchors.left: parent.left; anchors.leftMargin: Theme.paddingSmall', source)
        self.assertIn('id: dragHandleArea; anchors.top: queueView.top; anchors.bottom: queueView.bottom; anchors.left: queueView.left', source)
        self.assertIn('id: trackArea; anchors.left: grip.right; anchors.right: more.left; height: parent.height; clip: true', source)
        self.assertIn('id: more; anchors.right: parent.right', source)
        self.assertIn('id: slide; width: parent.width;', source)

    def test_branding_and_identity(self):
        desktop = configparser.ConfigParser(interpolation=None)
        desktop.read(ROOT / 'harbour-deejayd.desktop')
        self.assertEqual(desktop['Desktop Entry']['Name'], 'Deejay D')
        self.assertEqual(desktop['X-Sailjail']['ApplicationName'], 'OpenDeezer')
        source = (ROOT / 'src/main.cpp').read_text()
        self.assertIn('setApplicationDisplayName(QStringLiteral("Newuser Deejay D"))', source)
        self.assertIn('setApplicationName(QStringLiteral("OpenDeezer"))', source)
        self.assertIn('Release: 1', (ROOT / 'rpm/harbour-deejayd.spec').read_text())
        self.assertIn('return QGuiApplication::applicationDisplayName();', (ROOT / 'src/mpris.h').read_text())

    def test_deejay_d_suite_svg(self):
        root = ET.parse(ROOT / 'branding/deejayd.svg').getroot()
        ns = {'s': 'http://www.w3.org/2000/svg'}
        self.assertEqual(root.attrib['viewBox'], '0 0 86 86')
        self.assertEqual(root.find('s:title', ns).text, 'Newuser Deejay D')
        gradient = root.find('s:defs/s:linearGradient', ns)
        self.assertEqual(gradient.attrib['id'], 'deejay-tile')
        self.assertEqual(root.find('s:path', ns).attrib['fill'], 'url(#deejay-tile)')
        record, badge = root.findall('s:g', ns)
        self.assertEqual([path.attrib['fill-rule'] for path in record.findall('s:path', ns)],
                         ['evenodd', 'evenodd'])
        self.assertEqual(badge.attrib['aria-label'], 'D')
        self.assertIsNotNone(badge.find('s:rect', ns))
        self.assertEqual(badge.find('s:path', ns).attrib['fill'], '#70349B')
        self.assertIsNone(root.find('.//s:image', ns))

    def test_audit_default_and_source_manifest(self):
        for name in ('build.sh', 'deploy.sh', 'tools/inspect-rpm.sh', 'tools/build-core.sh'):
            self.assertIn('${OD_SECURITY_SCAN:-1}', (ROOT / name).read_text())
        self.assertIn('shasum -a 256 -c SOURCE-SHA256SUMS', (ROOT / 'build.sh').read_text())
        self.assertIn('source-sha256sums.txt', (ROOT / 'rpm/harbour-deejayd.spec').read_text())

    def test_curated_go_inventory(self):
        main = {'Path': 'github.com/Cycl0o0/OpenDeezer/v3', 'Main': True}
        dep = {'Path': 'example.org/demo', 'Version': 'v1.2.3', 'Sum': 'h1:fixture'}
        values = curation.parse_modules(json.dumps(main) + '\n' + json.dumps(dep))
        bom = curation.make_bom(values, '1.27.5')
        self.assertEqual(bom['bomFormat'], 'CycloneDX')
        self.assertEqual(len(bom['components']), 3)
        self.assertEqual(bom['components'][1]['purl'], 'pkg:golang/example.org/demo@v1.2.3')
        self.assertIn('not a complete native SBOM', bom['metadata']['properties'][0]['value'])
        with self.assertRaises(ValueError):
            curation.parse_modules(json.dumps(main) + json.dumps(dict(dep, Replace={'Path': '/tmp/local'})))
        with self.assertRaises(ValueError):
            curation.parse_modules(json.dumps(main) + json.dumps(main))

    def test_curated_source_exact_and_tamper_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            names = ['README.md', 'RELEASE-FILES.txt', 'SOURCE-SHA256SUMS']
            (root / 'README.md').write_text('fixture')
            (root / 'RELEASE-FILES.txt').write_text('\n'.join(names) + '\n')
            (root / 'SOURCE-SHA256SUMS').write_text(''.join(hashlib.sha256((root/n).read_bytes()).hexdigest()+'  '+n+'\n' for n in names[:-1]))
            archive = root / 'source.zip'
            with zipfile.ZipFile(archive, 'w') as z:
                for n in names:
                    z.write(root / n, curation.FOLDER + '/' + n)
            curation.verify_source(root, archive)
            (root / 'README.md').write_text('changed')
            with self.assertRaises(ValueError):
                curation.verify_source(root, archive)


if __name__ == '__main__':
    unittest.main()

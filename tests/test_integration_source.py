"""Static source contracts, not live service, Qt or audio tests."""
from pathlib import Path
import re
import unittest
ROOT = Path(__file__).resolve().parents[1]
class IntegrationSourceTests(unittest.TestCase):
    def test_qml_invocations_declared(self):
        header=(ROOT/'src/engine.h').read_text()
        for path in (ROOT/'qml').rglob('*.qml'):
            for method in re.findall(r'\bengine\.(\w+)\s*\(',path.read_text()):
                self.assertRegex(header,r'Q_INVOKABLE\s+\w+\s+'+method+r'\s*\(',msg=str(path))
    def test_qml_page_links(self):
        for path in (ROOT/'qml').rglob('*.qml'):
            for link in re.findall(r'Qt\.resolvedUrl\("([^\"]+\.qml)"\)',path.read_text()):
                self.assertTrue((path.parent/link).is_file(),str(path)+': '+link)
    def test_upstream_build_is_pinned(self):
        s=(ROOT/'tools/build-core.sh').read_text()
        for fragment in ('UPSTREAM_TAG=v3.1.4','8c86ea1','GOTOOLCHAIN=local','go mod verify','-buildmode=c-archive','sha256sum -c -'):
            self.assertIn(fragment,s)
    def test_cache_and_credential_contracts(self):
        s=(ROOT/'src/engine.cpp').read_text()
        for fragment in ('SFDownloadEncrypted','cacheKey(cacheIndex()', '"Encrypted"','"Preview"','QSaveFile','QFileDevice::ReadOwner|QFileDevice::WriteOwner','reset-cache','!premium()'):
            self.assertIn(fragment,s)
        for fragment in ('DZDownloadTrack(','DZSetAdsDisabled(1'):
            self.assertNotIn(fragment,s)
    def test_native_integration(self):
        s=(ROOT/'src/main.cpp').read_text()
        self.assertIn('SailfishApp::createView()',s)
        self.assertIn('org.mpris.MediaPlayer2.harbour_deejayfish',s)
        self.assertIn('QDBusConnection::ExportAdaptors',s)
        self.assertIn('libdeezercore.a',(ROOT/'harbour-deejayfish.pro').read_text())
if __name__=='__main__': unittest.main()

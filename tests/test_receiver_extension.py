"""Source contracts only: not a receiver or macOS runtime test."""
from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[1]
def read(name): return (ROOT/name).read_text()
class ReceiverExtensionTests(unittest.TestCase):
    def test_receiver_queue(self):
        go=read('engine-extension/cast_control.go'); cpp=read('src/engine.cpp')
        for s in ('SFCastNext','RetireTrack','SFDLNAStart'): self.assertIn(s,go)
        for s in ('castAdvance(true)','castPlayIndex','castLocalTrack_'): self.assertIn(s,cpp)
    def test_manual_consent(self):
        qml=read('qml/pages/CastPage.qml'); dlna=read('engine-extension/sfcast/dlna.go')
        self.assertIn('consent.checked&&engine.connected',qml)
        self.assertIn('DLNA control and audio are not encrypted or authenticated',qml)
        self.assertIn('Proxy: nil',dlna)
        self.assertIn('CheckRedirect',dlna)
    def test_mac_import(self):
        swift=read('tools/LoginMac.swift'); cpp=read('src/engine.cpp')
        self.assertIn('.nonPersistent()',swift);self.assertIn('c.isSecure',swift)
        self.assertIn('p.standardInput=input',swift);self.assertIn('umask 077',swift)
        self.assertIn('info.isSymLink()',cpp);self.assertIn('age>900',cpp)
        self.assertIn('Existing account is not replaced',cpp)
    def test_editorial_no_credentials(self):
        e=read('engine-extension/editorial.go')
        self.assertIn('Host: "api.deezer.com"',e);self.assertIn('CheckRedirect',e)
        self.assertNotIn('SetCookie',e);self.assertNotIn('Authorization',e)
    def test_provenance(self):
        s=read('tools/build-core.sh');self.assertIn('a32bef06b86b0eb7b62f69ca60b2574b3c402e73',s);self.assertIn('go mod verify',s);self.assertIn('go list -m -json all',s)
        self.assertIn('build-provenance',read('rpm/harbour-deejayfish.spec'))
    def test_metrics(self):
        s=read('tools/device-metrics.sh');self.assertIn('3600',s);self.assertIn('Process restarted',s);self.assertIn('Average CPU',s)

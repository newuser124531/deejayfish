"""Source-contract checks; hardware playback and live GraphQL remain device tests."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
class PolishContracts(unittest.TestCase):
    def test_cache_only_start_has_no_network_fallback(self):
        g=(ROOT/'engine-extension/offline_start.go').read_text()
        for s in ('meta.Encrypted','meta.Preview','mc.Get(key)','p.Play(plan, ms)','Encrypted: true','SFInitCacheOnly','SFPlayCached'):
            self.assertIn(s,g)
        self.assertNotIn('deezer.New(',g)
        c=(ROOT/'src/engine.cpp').read_text()
        for s in ('restoreOfflineAccess();','sessionDigest(secret)','now-t>=offlineWindow','SFPlayCached','offline-access.json'):
            self.assertIn(s,c)
    def test_radio_separate_audio_path(self):
        c=(ROOT/'src/engine.cpp').read_text()
        for s in ('DZStop();DZClearPreload();','radioPlayer_->setMedia(QMediaContent(url))','url.scheme()!="https"','radios.json'):
            self.assertIn(s,c)
        self.assertIn('if(radioActive_){pollRadio();return;}',c)
    def test_player_and_navigation(self):
        q=(ROOT/'qml/pages/NowPlayingPage.qml').read_text()
        self.assertNotIn('Paid account verified',q)
        self.assertNotIn('MP3',q)
        self.assertIn('onClicked: page.album()',q)
        self.assertIn('onClicked: page.artist()',q)
        for name in ('HomePage','BrowsePage','QueuePage','RadioPage','InfoPage','SettingsPage','TrackActions','LyricsPage'):
            q=(ROOT/'qml/pages'/f'{name}.qml').read_text()
            self.assertIn('MiniPlayer {',q)
            if name!='BrowsePage': self.assertIn('anchors.bottom: mini.top',q)
    def test_new_requests_fixed_and_bounded(self):
        g=(ROOT/'engine-extension/pipe_features.go').read_text()
        for s in ('https://auth.deezer.com/','https://pipe.deezer.com/api','http.ErrUseLastResponse','io.LimitReader','!= expected','18 * time.Second'):
            self.assertIn(s,g)
        for line in g.splitlines():
            if 'query = `' in line: self.assertEqual(line.count('{'),line.count('}'))

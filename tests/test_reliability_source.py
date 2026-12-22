"""Source integration contracts; does not simulate Sailfish runtime or the service."""
import unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
class ReliabilityTests(unittest.TestCase):
 def test_offline_does_not_use_online_track_resolution(self):
  s=(ROOT/'src/engine.cpp').read_text()
  self.assertIn('const bool localOnly=offlineMode_;',s)
  self.assertIn('if(localOnly){\n            DZClearPreload();',s)
  self.assertNotIn('Stop offline playback before connecting to Deezer',s)
  login=s.split('void Engine::login(',1)[1].split('void Engine::restoreSession',1)[0]
  self.assertNotIn('queue_.clear()',login)
  self.assertIn('false,&browsePool_',login)
 def test_pins_restored_before_player(self):
  s=(ROOT/'src/engine.cpp').read_text()
  self.assertIn('unlockLocalData();refreshOffline();restoreOfflineAccess();',s)
  self.assertIn('syncPins();emit offlineChanged();',s)
  self.assertIn('activeDownloadId_=idOf(t);syncPins()',s)
  self.assertIn('sfIsPinned(c, k)',(ROOT/'tools/patch-cache.sh').read_text())
 def test_artwork_uses_allowlist_and_bounds(self):
  g=(ROOT/'engine-extension/artwork.go').read_text()
  for needle in ('CheckRedirect','sfArtworkURL','io.LimitReader','image.DecodeConfig','os.CreateTemp','os.Rename'):
   self.assertIn(needle,g)
  self.assertNotIn('Authorization',g)
  self.assertNotIn('AddCookie',g)
 def test_wifi_guard_at_each_download(self):
  s=(ROOT/'src/engine.cpp').read_text()
  self.assertIn('QNetworkConfiguration::BearerWLAN',s)
  self.assertIn('Paused: waiting for ',s)
  self.assertIn('networkInterrupted_=true;SFInterruptDownload()',s)
  self.assertIn('pendingDownloads_[row].toMap()',s)
  self.assertNotIn('pendingDownloads_.takeFirst()',s)
 def test_pulley_order_and_no_audio_test(self):
  s=(ROOT/'qml/components/MusicMenu.qml').read_text()
  names=['Refresh','Queue','Now Playing','Home','Actions']
  self.assertEqual(sorted(names,key=lambda v:s.index('text: I18n.t(engine.uiLanguage,"'+v+'")')),names)
  for f in (ROOT/'qml').rglob('*.qml'):
   self.assertNotIn('Audio test',f.read_text())
 def test_all_new_invokables_declared(self):
  h=(ROOT/'src/engine.h').read_text();c=(ROOT/'src/engine.cpp').read_text()
  for name in ('plainBiography','artworkSource','toggleCurrentFavourite','setWifiOnly','setAutoUpdatePlaylists','updateDownloadedPlaylists'):
   self.assertIn(name+'(',h);self.assertIn('Engine::'+name+'(',c)

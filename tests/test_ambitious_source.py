"""Static integration contracts. Go transport tests cover packet and HTTP behaviour."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
class AmbitiousContracts(unittest.TestCase):
 def test_download_pause_retains_head_and_uses_own_client(self):
  cpp=(ROOT/'src/engine.cpp').read_text();go=(ROOT/'engine-extension/download_control.go').read_text()
  self.assertIn('pendingDownloads_[row].toMap()',cpp)
  self.assertIn('const int row=downloadRow(pendingDownloads_,id)',cpp)
  self.assertIn('next.removeAt(row)',cpp)
  self.assertIn('download-queue.json',cpp)
  self.assertIn('SFInterruptDownload()',cpp)
  self.assertIn('c.SetQuality(int(quality))',go)
  self.assertIn('mc.SailfishStoreDownload(ctx, key, meta, exact, size)',go)
  self.assertNotIn('DownloadTrackContext',go)
 def test_cast_requires_consent_and_no_cache(self):
  g=(ROOT/'engine-extension/cast_control.go').read_text();c=(ROOT/'engine-extension/sfcast/cast.go').read_text();ui=(ROOT/'qml/pages/CastPage.qml').read_text()
  for v in ('VerifyConnection','ConstantTimeCompare','peer.Equal','rand.Read','net.JoinHostPort(local.String(), "0")','RevokeMedia','ReadHeaderTimeout'):
   self.assertIn(v,c)
  for v in ('!c.Account().Premium','plan.Preview','sfdownload.SafeURL','s.Load(data.Bytes()'):
   self.assertIn(v,g)
  self.assertNotIn('curMediaCache',g)
  self.assertIn('consent.checked',ui)
  self.assertIn('castEnabled",false', (ROOT/'src/engine.cpp').read_text())
 def test_journal_never_auto_replays_uncertain_changes(self):
  s=(ROOT/'src/engine.cpp').read_text();self.assertIn('p.value("uncertain").toBool()',s);self.assertLess(s.index('marked["uncertain"]=true'),s.index('mutateLibrary(p,[this,p]'));self.assertIn('pending-changes.json',s)
 def test_larger_playlist_bounded(self):
  s=(ROOT/'engine-extension/next_features.go').read_text();self.assertIn('sfPlaylistLimit = 1000',s);self.assertIn('hasNextPage endCursor',s);self.assertIn('cursors[cursor]',s)
 def test_limited_permissions(self):
  self.assertIn('Permissions=Audio;Internet;RemovableMedia;WebView\n',(ROOT/'harbour-deejayfish.desktop').read_text())
 def test_collection_size_is_deduplicated(self):
  source=(ROOT/'src/engine.cpp').read_text().split('int Engine::requestOfflineStorageUsage',1)[1].split('bool Engine::isPinned',1)[0]
  self.assertEqual(source.count('readCacheIndex(path)'),1)
  self.assertIn('!keys.contains(key)',source)
  self.assertIn('false,&datePool_',source)
  page=(ROOT/'qml/pages/StoragePage.qml').read_text()
  self.assertIn('!seen[ids[i]]',page)
  self.assertIn('SilicaListView',page)

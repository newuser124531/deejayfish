"""RC4 failure-policy checks; no live Deezer or Sailfish runtime."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
CPP = (ROOT / 'src/engine.cpp').read_text()
GO = (ROOT / 'engine-extension/download_control.go').read_text()
QML = (ROOT / 'qml/pages/DownloadQueuePage.qml').read_text()
NEXT = CPP.split('void Engine::downloadNext()', 1)[1].split('void Engine::pauseDownloads()', 1)[0]


class DownloadFailureTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which('c++'), 'host C++ compiler unavailable')
    def test_native_failure_classifier_exhaustive(self):
        # Compile and execute the same C++ helper called by the engine. Every
        # combination of interruption, eligibility and shared failure is covered.
        source = '''#include "downloadfailure.h"
using namespace DownloadFailure;
int main() {
    for (int i=0; i<2; ++i) for (int e=0; e<2; ++e) for (int b=0; b<2; ++b) {
        auto want = (i || !e) ? Action::KeepPending : (b ? Action::PauseQueue : Action::PauseTrack);
        if (classify(i,e,b)!=want) return 1;
    }
    return 0;
}
'''
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'test.cpp'
            path.write_text(source)
            binary = Path(tmp) / 'test'
            subprocess.run(['c++', '-std=c++11', '-Wall', '-Wextra', '-Werror', '-I', str(ROOT/'src'), str(path), '-o', str(binary)], check=True)
            subprocess.run([str(binary)], check=True)

    def test_eligible_failure_persists_only_failed_row_before_continuation(self):
        self.assertIn('DownloadFailure::classify(itemPaused||networkInterrupted_||manuallyPaused_', NEXT)
        self.assertIn('downloadNetworkAllowed()&&connected_&&premium()', NEXT)
        part = NEXT.split('else if(action==DownloadFailure::Action::PauseTrack)', 1)[1]
        self.assertIn('auto failedTrack=next[row].toMap()', part)
        self.assertIn('failedTrack["downloadPaused"]=true;failedTrack["downloadFailed"]=true;next[row]=failedTrack', part)
        self.assertLess(part.index('replaceDownloads(next)'), part.index('updateDownloadNetwork()'))
        self.assertNotIn('pauseDownloads()', part.split('else {++downloadFailed_', 1)[1])

    def test_skip_paused_and_stop_when_none_eligible(self):
        self.assertIn('while(row<pendingDownloads_.size()&&pendingDownloads_[row].toMap().value("downloadPaused").toBool())++row;', NEXT)
        self.assertIn('if(row==pendingDownloads_.size())', NEXT)
        self.assertIn('All remaining downloads paused or failed', NEXT)
        self.assertLess(NEXT.index('if(row==pendingDownloads_.size())'), NEXT.index('SFBeginDownload()'))

    def test_shared_failures_preserve_global_guard(self):
        self.assertIn('if(action==DownloadFailure::Action::PauseQueue){\n                pauseDownloads()', NEXT)
        self.assertIn('if(!replaceDownloads(next)){pauseDownloads();setMessage("Could not save failed track state; queue paused")', NEXT)
        self.assertIn('QStorageInfo(cacheDirectory_).bytesAvailable()<512LL*1024*1024', NEXT)
        self.assertIn('failure["queueBlocked"]=true', NEXT)
        self.assertIn('"queueBlocked":true', GO)
        self.assertIn('if mc == nil {\n\t\treturn queueFailure()', GO)
        self.assertIn('!c.Account().Premium || ctx.Err() != nil {\n\t\treturn queueFailure()', GO)

    def test_explicit_retry_clears_failed_state_without_global_resume(self):
        part = CPP.split('void Engine::setDownloadItemPaused', 1)[1].split('void Engine::cancelDownloadItem', 1)[0]
        self.assertIn('if(!paused)t.remove("downloadFailed")', part)
        self.assertIn('replaceDownloads(next)', part)
        self.assertIn('updateDownloadNetwork()', part)
        self.assertNotIn('manuallyPaused_=false', part)
        self.assertIn('row.failedTrack?"Retry song"', QML)
        self.assertIn('Failed - tap to retry', QML)
        self.assertIn('record.remove("downloadFailed")', NEXT)

    def test_download_verifies_stream_and_cache_entry(self):
        self.assertIn('r.contains("error")?QString():cacheKey(cacheIndex(),id,r.value("key").toString())', NEXT)
        self.assertIn('!plan.Encrypted || plan.Preview', GO)
        self.assertIn('mediacache.SailfishDownloadKey(id, plan.TrackID, plan.Format)', GO)
        self.assertIn('mc.SailfishStoreDownload(ctx, key, meta, exact, size)', GO)
        self.assertIn('if nbytes != size', GO)

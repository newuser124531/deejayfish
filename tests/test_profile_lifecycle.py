"""Profile lifecycle regressions and a Linux execution fixture; no real account."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
CPP = (ROOT/'src/engine.cpp').read_text()


class ProfileLifecycleTests(unittest.TestCase):
    def test_explicit_relaunch_only_after_safe_transition(self):
        main = (ROOT/'src/main.cpp').read_text()
        self.assertRegex(main, r'restart\s*=\s*engine\.restartRequested\(\)')
        self.assertIn('bus.unregisterService(service)', main)
        launch = re.search(r'const int result\s*=\s*runApplication\(', main)
        self.assertIsNotNone(launch)
        self.assertLess(launch.start(),
                        main.index('DeejayFishLifecycle::replaceImage("/usr/bin/harbour-deejayfish")'))
        self.assertRegex(main, r'if\s*\(restart\)\s*\{')
        self.assertEqual(CPP.count('restartApplication();'), 4)
        move = CPP.split('void Engine::moveOfflineStorage(', 1)[1].split('void Engine::reconnectOfflineStorage(', 1)[0]
        reconnect = CPP.split('void Engine::reconnectOfflineStorage(', 1)[1].split('bool Engine::isSaved(', 1)[0]
        for transition in (move, reconnect):
            for guard in ('!profileIdle()', 'signingOut_=true', 'if(ready())DZStop()'):
                self.assertLess(transition.index(guard), transition.index('restartApplication();'))
        self.assertLess(move.index('OfflineStorage::scheduleMove('), move.index('restartApplication();'))
        self.assertLess(reconnect.index('OfflineStorage::resolve('), reconnect.index('restartApplication();'))
        self.assertIn('restartRequested_=true;\n    QCoreApplication::quit();', CPP)
        self.assertIn('QCoreApplication::quit()', CPP.split('bool Engine::resetCacheOnNextLaunch()',1)[1].split('void Engine::forgetSession',1)[0])
        helper = (ROOT/'src/relaunch.h').read_text()
        self.assertIn('FD_CLOEXEC', helper)
        self.assertNotIn('system(', helper)
        self.assertNotIn('fork(', helper)
        self.assertNotIn('QProcess', main)

    def test_signout_from_linked_profile_validates_selection(self):
        s = CPP.split('void Engine::forgetSession(){',1)[1].split('void Engine::restartApplication()',1)[0]
        for text in ('owner!=profileId_', 'readPrivateFile(marker,selected,80)',
                     'selected!=(rootOwner_+":"+profileId_).toLatin1()', 'persistDownloads()',
                     'signingOut_=true;localDataUnlocked_=false;', 'restartApplication();'):
            self.assertIn(text, s)
        steps = ['readPrivateFile(marker,selected,80)', 'QFile::remove(rootDir_+"/session-inbox")',
                 'QFile::remove(sessionPath())', 'QFile::remove(marker)', 'signingOut_=true',
                 'revokeOfflineAccess()', 'restartApplication()']
        positions = [s.index(x) for x in steps]
        self.assertEqual(positions, sorted(positions))
        self.assertNotIn('Return to the main profile to sign out', s)

    def test_interrupted_signout_never_authenticated_fallback(self):
        s = CPP.split('bool Engine::ensurePrivateStorage(){',1)[1].split('Engine::~Engine',1)[0]
        self.assertLess(s.index('parts[0]!=rootOwner_'), s.index('!sessionInfo.exists()&&!sessionInfo.isSymLink()'))
        self.assertIn('if(!sessionInfo.exists()&&!sessionInfo.isSymLink()){\n            if(!QFile::remove(selection))return false;\n        }else{\n            profileId_=parts[1];', s)
        self.assertIn('if(!readPrivateFile(sessionPath(),secret,4096))return false;', s)

    def test_login_landing_and_profile_signout_ui(self):
        home = "".join((ROOT/'qml/pages/HomePage.qml').read_text().split())
        self.assertIn('!home.initialLoginShown&&home.status===PageStatus.Active&&engine.configured&&!engine.savedSession&&!engine.connected&&!engine.connecting&&!engine.linkedProfile', home)
        self.assertIn('home.initialLoginShown=true;pageStack.push(Qt.resolvedUrl("LoginPage.qml"))', home)
        profiles = (ROOT/'qml/pages/FamilyProfilesPage.qml').read_text()
        self.assertIn('title: I18n.t(engine.uiLanguage,"Sign out"); glyph: "icon-m-redirect"; destructive: true; visible: engine.savedSession||engine.connected', profiles)
        self.assertIn('{action:"logout"}', profiles)
        self.assertIn('Switching profile…', profiles)
        self.assertNotIn('Reopen DeejayFish', profiles)
        settings = (ROOT/'qml/pages/SettingsPage.qml').read_text()
        self.assertIn('title: I18n.t(engine.uiLanguage,"Sign out"); glyph: "icon-m-redirect"; destructive: true; visible: engine.savedSession||engine.connected', settings)
        self.assertIn('all profiles', (ROOT/'qml/pages/ConfirmPage.qml').read_text())

    @unittest.skipUnless(Path('/proc/self/fd').is_dir() and shutil.which('g++'),
                         'Linux procfs and C++ compiler required for actual exec fixture')
    def test_actual_exec_retains_pid_and_drops_descriptor(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            code = root/'lifecycle.cpp'
            code.write_text(r'''
#include "relaunch.h"
#include <cassert>
#include <cstdio>
#include <cstring>
#include <sys/stat.h>
int main(int argc, char **argv){
    if(argc==2 && std::strcmp(argv[1],"fail")==0){
        assert(DeejayFishLifecycle::replaceImage("/nonexistent-deejayfish-executable")==-1);
        assert(errno==ENOENT);
        return 0;
    }
    if(argc==2){
        // Retained lock/file descriptor would survive an ordinary exec without CLOEXEC.
        int fd=::open(argv[1],O_RDONLY);assert(fd>=3);
        assert(::fcntl(fd,F_SETFD,0)==0);
        char pid[40], num[40];std::snprintf(pid,sizeof(pid),"%ld",(long)::getpid());
        std::snprintf(num,sizeof(num),"%d",fd);
        assert(::setenv("DF_TEST_PID",pid,1)==0);
        assert(::setenv("DF_TEST_FD",num,1)==0);
        assert(::setenv("WAYLAND_SOCKET",num,1)==0);
        DeejayFishLifecycle::replaceImage(argv[0]);
        return 2;
    }
    assert(argc==1);assert(::getenv("DF_TEST_PID"));assert(::getenv("DF_TEST_FD"));
    assert(::getpid()==::strtol(::getenv("DF_TEST_PID"),nullptr,10));
    assert(::fcntl(std::atoi(::getenv("DF_TEST_FD")),F_GETFD)==-1 && errno==EBADF);
    assert(!::getenv("WAYLAND_SOCKET"));
    return 0;
}
''')
            binary = root/'test'
            subprocess.run(['g++','-std=c++11','-Wall','-Wextra','-Werror','-I',str(ROOT/'src'),str(code),'-o',str(binary)],check=True,timeout=30)
            data = root/'fixture'; data.write_text('not personal data')
            subprocess.run([str(binary),str(data)],check=True,timeout=15)
            subprocess.run([str(binary),'fail'],check=True,timeout=15)

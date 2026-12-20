import configparser
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from select_rpm import select_rpm


class ProjectTests(unittest.TestCase):
    def test_identity_and_permissions(self):
        d = configparser.ConfigParser(interpolation=None)
        d.read(str(ROOT / 'harbour-deejayfish.desktop'))
        self.assertEqual(d['Desktop Entry']['Name'], 'DeejayFish for Deezer')
        self.assertEqual(d['Desktop Entry']['Exec'], '/usr/bin/harbour-deejayfish %U')
        self.assertEqual(d['Desktop Entry']['Icon'], 'harbour-deejayfish')
        self.assertEqual(d['X-Sailjail']['OrganizationName'], 'org.opendeezer.sailfish')
        self.assertEqual(d['X-Sailjail']['ApplicationName'], 'OpenDeezer')
        self.assertEqual(d['X-Sailjail']['Permissions'], 'Audio;Internet;RemovableMedia;WebView')
        for name in ('org.opendeezer.sailfish', 'OpenDeezer', '1.1.17'):
            self.assertIn('"%s"' % name, (ROOT/'src/main.cpp').read_text())
        spec = (ROOT/'rpm/harbour-deejayfish.spec').read_text()
        for field in ('Name: harbour-deejayfish', 'Version: 1.1.17', 'License: AGPL-3.0-only AND MIT', 'ExclusiveArch: aarch64', 'BuildRequires: pkgconfig(Qt5Multimedia)'):
            self.assertIn(field, spec)
        self.assertTrue((ROOT/'LICENSE').is_file())
        self.assertIn('QStandardPaths::AppDataLocation', (ROOT/'src/player.cpp').read_text())
        self.assertIn('QSaveFile', (ROOT/'src/player.cpp').read_text())

    def test_png_assets(self):
        for size in (86, 108, 128, 172):
            path = ROOT/'icons'/('%dx%d' % (size, size))/'harbour-deejayfish.png'
            data = path.read_bytes()
            self.assertEqual(data[:8], b'\x89PNG\r\n\x1a\n')
            self.assertEqual(struct.unpack('>II', data[16:24]), (size, size))

    def test_audio_fixture(self):
        with wave.open(str(ROOT/'audio/diagnostic.wav'), 'rb') as audio:
            self.assertEqual((audio.getnchannels(), audio.getsampwidth(), audio.getframerate()), (1, 2, 22050))
            self.assertEqual(audio.getnframes(), 60 * 22050)
            self.assertTrue(any(audio.readframes(1000)))

    def test_shell_syntax(self):
        for name in ('build.sh', 'deploy.sh', 'tools/inspect-rpm.sh', 'tools/build-core.sh'):
            subprocess.run(['sh', '-n', str(ROOT/name)], check=True)

    def test_rpm_prep_normalises_future_source_timestamps(self):
        spec = (ROOT/'rpm/harbour-deejayfish.spec').read_text()
        prep = spec.split('%prep\n', 1)[1].split('%build\n', 1)[0]
        # Run the shell body after RPM has unpacked the source with %autosetup.
        shell_body = prep.split('\n', 1)[1]
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)/'harbour-deejayfish.pro'
            contents = (ROOT/project.name).read_bytes()
            project.write_bytes(contents)
            future = time.time() + 8 * 60 * 60
            os.utime(project, (future, future))
            subprocess.run(['sh', '-e', '-c', shell_body], cwd=tmp, check=True)
            self.assertLess(project.stat().st_mtime, time.time())
            self.assertEqual(project.read_bytes(), contents)

    def test_rpm_selection(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)/'RPMS'
            arch = base/'aarch64'
            arch.mkdir(parents=True)
            with self.assertRaises(ValueError):
                select_rpm(base)
            for name in ('harbour-deejayfish-debuginfo-1.1.17-1.aarch64.rpm',
                         'harbour-deejayfish-0.1.0-1.aarch64.rpm',
                         'harbour-deejayfish-1.1.9-2.1.aarch64.rpm',
                         'harbour-deejayfish-1.1.16-3.2612192318.aarch64.rpm',
                         'harbour-deejayfish-1.1.17-1.1.x86_64.rpm'):
                (arch/name).touch()
            main = arch/'harbour-deejayfish-1.1.17-1.1.aarch64.rpm'
            main.touch()
            self.assertEqual(select_rpm(base), main)
            (arch/'harbour-deejayfish-1.1.17-1.2.aarch64.rpm').touch()
            with self.assertRaises(ValueError):
                select_rpm(base)

    def test_rpm_symlink_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)/'RPMS'
            base.mkdir()
            external = Path(tmp)/'other.rpm'
            external.touch()
            (base/'harbour-deejayfish-1.1.17-1.1.aarch64.rpm').symlink_to(external)
            with self.assertRaises(ValueError):
                select_rpm(base)

    def test_stale_build_refused(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            shutil.copyfile(ROOT/'build.sh', base/'build.sh')
            (base/'RPMS').mkdir()
            result = subprocess.run(['sh', str(base/'build.sh')], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('Existing RPMS directory', result.stderr)


class DeployTests(unittest.TestCase):
    def test_only_legacy_migration_skips_outgoing_postun(self):
        source = (ROOT / 'deploy.sh').read_text()
        installer = source.split('devel-su /bin/sh -c \'"\'"\'\n', 1)[1].split('\n    \'"\'"\' deejayfish-install', 1)[0]
        with tempfile.TemporaryDirectory() as temp:
            stub = Path(temp) / 'rpm'
            stub.write_text('#!/bin/sh\ncase "$1" in -q) printf "%s\\n" "$INSTALLED";; *) printf "%s\\n" "$*";; esac\n')
            stub.chmod(0o755)
            for installed, command in (('1.1.11', '-Uvh --nopostun fixture.rpm'),
                                       ('1.1.10', '-Uvh fixture.rpm'),
                                       ('1.1.14', '-Uvh fixture.rpm'),
                                       ('', '-Uvh fixture.rpm')):
                with self.subTest(installed=installed):
                    result = subprocess.run(['/bin/sh', '-c', installer, 'fixture', 'fixture.rpm'],
                                            capture_output=True, text=True, check=True,
                                            env=dict(os.environ, PATH=temp + os.pathsep + os.environ['PATH'], INSTALLED=installed))
                    self.assertEqual(result.stdout.splitlines()[-1], command)

    def simulate(self, fail_build=False, ambiguous=False, fail_copy=False, mismatch=False,
                 fail_remote_hash=False, resume=False, bad_receipt=False, audited=False,
                 fail_inspection=False, retry_copy=False):
        # Stub every remote action; never contact any device or run Docker.
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            shutil.copyfile(ROOT/'deploy.sh', base/'deploy.sh')
            (base/'tools').mkdir()
            shutil.copyfile(ROOT/'tools/select_rpm.py', base/'tools/select_rpm.py')
            shutil.copyfile(ROOT/'tools/retire-link-chooser.sh', base/'tools/retire-link-chooser.sh')
            commands = base/'bin'
            commands.mkdir()
            calls = base/'calls.txt'
            def stub(name, text):
                p = commands/name
                p.write_text('#!/bin/sh\n' + text)
                p.chmod(0o755)
            fake_build = 'exit 1\n' if fail_build else 'mkdir RPMS\ntouch RPMS/harbour-deejayfish-1.1.17-1.1.aarch64.rpm\n'
            if not fail_build:
                fake_build += 'shasum -a 256 RPMS/harbour-deejayfish-1.1.17-1.1.aarch64.rpm > RPMS/.verified-sha256\n'
            if ambiguous:
                fake_build += 'touch RPMS/harbour-deejayfish-1.1.17-1.2.aarch64.rpm\n'
            (base/'build.sh').write_text(fake_build)
            sha = 'a' * 64
            stub('shasum', 'printf "%s  file\\n" ' + sha + '\n')
            stub('scp', r'''
case "$*" in
    *' -O -o ControlPath=none '*'Downloads/.harbour-deejayfish-'*'-scp.rpm')
        printf 'scp-direct\n' >> "$CALLS"
        exit "$FAIL_COPY"
        ;;
    *'Downloads/.harbour-deejayfish-'*'-sftp.rpm')
        printf 'scp\n' >> "$CALLS"
        [ "$RETRY_COPY" = 0 ] && exit "$FAIL_COPY"
        exit 1
        ;;
esac
exit 2
''')
            stub('ssh', r'''
case "$*" in
    *-MNf*) printf 'auth\n' >> "$CALLS" ;;
    *'-O exit'*) printf 'close\n' >> "$CALLS" ;;
    *sha256sum*)
        printf 'hash\n' >> "$CALLS"
        case "$*" in
            *'set -e'*'Downloads/.harbour-deejayfish-'*"$EXPECTED_SHA"*'sha256sum -c -'*'mv -f'*)
                exit "$HASH_STATUS"
                ;;
        esac
        exit 2
        ;;
    *'sh -s'*) printf 'migrate\n' >> "$CALLS" ;;
    *'rpm -Uvh'*)
        [ "$1 $2 $3" = '-tt -o ControlPath=none' ] || exit 2
        printf 'install\n' >> "$CALLS"
        ;;
    *) printf 'mkdir\n' >> "$CALLS" ;;
esac
''')
            # The parent build may set OD_SECURITY_SCAN=1. Each simulated
            # deployment must choose its own mode and must never invoke Docker.
            (base/'tools/inspect-rpm.sh').write_text(
                '#!/bin/sh\nprintf "inspect\\n" >> "$CALLS"\nexit %d\n' % int(fail_inspection))
            env = dict(os.environ, PATH=str(commands) + os.pathsep + os.environ['PATH'],
                       CALLS=str(calls), OD_SECURITY_SCAN='1' if audited else '0',
                       FAIL_COPY=str(int(fail_copy)), RETRY_COPY=str(int(retry_copy)),
                       EXPECTED_SHA=sha, HASH_STATUS=str(1 if mismatch else 2 if fail_remote_hash else 0))
            if resume:
                (base/'RPMS').mkdir()
                (base/'RPMS/harbour-deejayfish-1.1.17-1.1.aarch64.rpm').touch()
                (base/'RPMS/.verified-sha256').write_text(('b'*64 if bad_receipt else sha)+'  file\n')
            result = subprocess.run(['sh', str(base/'deploy.sh')]+(['--resume'] if resume else [])+['defaultuser@phone.invalid'], env=env, capture_output=True, text=True)
            return result.returncode, calls.read_text().splitlines() if calls.exists() else []

    def test_failed_build_never_transfers(self):
        code, calls = self.simulate(fail_build=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'close'])

    def test_ambiguous_build_never_transfers(self):
        code, calls = self.simulate(ambiguous=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'close'])

    def test_failed_copy_never_installs(self):
        code, calls = self.simulate(fail_copy=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'migrate', 'mkdir', 'scp', 'scp-direct', 'close'])

    def test_failed_sftp_retries_direct_copy_and_installs(self):
        code, calls = self.simulate(retry_copy=True)
        self.assertEqual(code, 0)
        self.assertEqual(calls, ['auth', 'migrate', 'mkdir', 'scp', 'scp-direct', 'hash', 'install', 'close'])

    def test_checksum_mismatch_never_installs(self):
        code, calls = self.simulate(mismatch=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'migrate', 'mkdir', 'scp', 'hash', 'close'])

    def test_failed_hash_never_installs(self):
        code, calls = self.simulate(fail_remote_hash=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'migrate', 'mkdir', 'scp', 'hash', 'close'])

    def test_successful_build_and_transfer_installs(self):
        code, calls = self.simulate()
        self.assertEqual(code, 0)
        self.assertEqual(calls, ['auth', 'migrate', 'mkdir', 'scp', 'hash', 'install', 'close'])

    def test_resume_verified_rpm(self):
        code,calls=self.simulate(resume=True,fail_build=True)
        self.assertEqual(code,0)
        self.assertEqual(calls,['auth','migrate','mkdir','scp','hash','install','close'])

    def test_audited_resume_inspects_before_transfer(self):
        code, calls = self.simulate(resume=True, fail_build=True, audited=True)
        self.assertEqual(code, 0)
        self.assertEqual(calls, ['auth', 'inspect', 'migrate', 'mkdir', 'scp', 'hash', 'install', 'close'])

    def test_audited_resume_inspection_failure_never_transfers(self):
        code, calls = self.simulate(resume=True, audited=True, fail_inspection=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'inspect', 'close'])

    def test_audited_resume_rejects_wrong_receipt(self):
        code, calls = self.simulate(resume=True, audited=True, bad_receipt=True)
        self.assertNotEqual(code, 0)
        self.assertEqual(calls, ['auth', 'inspect', 'close'])

    def test_resume_rejects_wrong_receipt(self):
        code,calls=self.simulate(resume=True,bad_receipt=True)
        self.assertNotEqual(code,0)
        self.assertEqual(calls,['auth','close'])


if __name__ == '__main__':
    unittest.main()

import os
import pathlib
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]

# Expanded body of the published 1.1.11-3 %postun scriptlet.
HOOK = '''
run_bounded() (
    limit=$1; shift;
    "$@" </dev/null & command_pid=$!;
    (
        timer_pid=;
        trap 'if [ -n "$timer_pid" ]; then kill "$timer_pid" 2>/dev/null || :; wait "$timer_pid" 2>/dev/null || :; fi; exit 0' TERM;
        sleep "$limit" & timer_pid=$!;
        wait "$timer_pid" || exit 0;
        timer_pid=;
        kill -TERM "$command_pid" || exit 0;
        sleep 2 & timer_pid=$!;
        wait "$timer_pid" || exit 0;
        timer_pid=;
        kill -KILL "$command_pid" || :;
    ) </dev/null >/dev/null 2>&1 & watchdog_pid=$!;
    status=0; wait "$command_pid" || status=$?;
    kill "$watchdog_pid" 2>/dev/null || :;
    wait "$watchdog_pid" 2>/dev/null || :;
    exit "$status";
)
run_bounded 8 /usr/bin/update-desktop-database /usr/share/applications >/dev/null 2>&1 || :
'''


@unittest.skipUnless(sys.platform.startswith('linux') and shutil.which('g++'),
                     'requires Linux process descriptors and a C++ compiler')
class HarpoonMigrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.directory = pathlib.Path(cls.temp.name)
        cls.helper = cls.directory / 'finish-legacy-cleanup'
        cls.fixture = cls.directory / 'rpm-cleanup-fixture'
        for source, output, defines in (
            ('packaging/finish-legacy-cleanup.cpp', cls.helper,
             [f'-DDEEJAYFISH_RPM_TMP="{cls.directory}/"']),
            ('tests/rpm_cleanup_fixture.cpp', cls.fixture, []),
        ):
            subprocess.run(['g++', '-std=c++11', '-O2', '-Wall', '-Wextra', '-Werror',
                            *defines, ROOT / source, '-o', output], check=True)

    def run_transaction(self, script, *, settles, live_updater=False, stale=False):
        path = self.directory / 'rpm-tmp.Abc123'
        path.write_text(script)
        path.chmod(0o600)
        env = os.environ.copy()
        if live_updater:
            env['FIXTURE_LIVE_UPDATER'] = '1'
        rpm = subprocess.Popen([self.fixture, path], start_new_session=True,
                               stdout=subprocess.PIPE, text=True, env=env)
        try:
            self.assertTrue(select.select([rpm.stdout], [], [], 4)[0])
            self.assertEqual(rpm.stdout.readline().strip(), 'watchdog ready')
            start = pathlib.Path(f'/proc/{rpm.pid}/stat').read_text().split()[21]
            command = [self.helper, str(rpm.pid), str(int(start) + 1) if stale else start]
            if settles or stale:
                result = subprocess.run(command, capture_output=True, text=True, timeout=7)
                self.assertEqual(result.returncode, 0, result.stderr)
                if settles:
                    self.assertIn('released the stalled 1.1.11 cleanup hook', result.stdout)
                    self.assertEqual(rpm.wait(timeout=3), 0)
                else:
                    self.assertIsNone(rpm.poll())
            else:
                with self.assertRaises(subprocess.TimeoutExpired):
                    subprocess.run(command, capture_output=True, timeout=3.5)
                self.assertIsNone(rpm.poll())
        finally:
            try:
                os.killpg(rpm.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            rpm.wait(timeout=4)
            rpm.stdout.close()

    def test_watchdog_releases_rpm_for_either_legacy_release(self):
        for script in (HOOK, HOOK.replace('"$@" </dev/null &', '"$@" &', 1)):
            with self.subTest(script=script.splitlines()[3]):
                self.run_transaction(script, settles=True)

    def test_other_hook_is_left_alone(self):
        self.run_transaction(HOOK.replace('/usr/share/applications', '/unrelated/path'),
                             settles=False)

    def test_live_updater_is_left_alone(self):
        self.run_transaction(HOOK, settles=False, live_updater=True)

    def test_stale_rpm_identity_is_left_alone(self):
        self.run_transaction(HOOK, settles=False, stale=True)

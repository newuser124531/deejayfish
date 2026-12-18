"""Regression tests for the dependency-remediation policy; no network or Docker."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PINS = {
    'golang.org/x/crypto': 'v0.61.0',
    'golang.org/x/net': 'v0.65.0',
    'golang.org/x/sys': 'v0.51.0',
    'golang.org/x/text': 'v0.45.0',
}


class SecurityDependencyUpdate(unittest.TestCase):
    def run_fixture(self, **overrides):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            go = base / 'go'
            calls = base / 'calls'
            go.write_text('''#!/bin/sh
printf '%s\n' "$*" >> "$CALLS"
case "$1:$2" in
  env:GOTOOLCHAIN) printf '%s\n' "$TOOLCHAIN";;
  env:GOSUMDB) printf '%s\n' "$SUMDB";;
  list:-m)
    [ "$GOFLAGS" = '-mod=readonly' ] || exit 5
    [ "$LIST_STATUS" = 0 ] || exit "$LIST_STATUS"
    case "$5" in
      golang.org/x/crypto) v=v0.61.0;;
      golang.org/x/net) v=v0.65.0;;
      golang.org/x/sys) v=v0.51.0;;
      golang.org/x/text) v=v0.45.0;;
      *) exit 6;;
    esac
    if [ "$5" = "$WRONG_MODULE" ]; then v=v0.1.0; fi
    if [ "$5" = "$REPLACED_MODULE" ]; then v="$v (replaced)"; fi
    printf '%s\n' "$v";;
  *) exit 7;;
esac
''')
            go.chmod(0o755)
            env = dict(os.environ, PATH=str(base) + os.pathsep + os.environ['PATH'],
                       CALLS=str(calls), GOFLAGS='-mod=readonly', TOOLCHAIN='local',
                       SUMDB='sum.golang.org', LIST_STATUS='0', WRONG_MODULE='',
                       REPLACED_MODULE='')
            env.update(overrides)
            result = subprocess.run(['sh', str(ROOT / 'tools/verify-go-deps.sh')],
                                    cwd=base, env=env, capture_output=True, text=True)
            return result, calls.read_text().splitlines()

    def test_exact_readonly_version_checks(self):
        result, calls = self.run_fixture()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[2:], [
            'list -m -f {{.Version}}{{if .Replace}} (replaced){{end}} ' + module
            for module in PINS
        ])
        for module, version in PINS.items():
            self.assertIn(module+' '+version, result.stdout)

    def test_module_resolution_failure_stops(self):
        result, calls = self.run_fixture(LIST_STATUS='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(calls), 3)

    def test_unexpected_selected_version_stops(self):
        result, _ = self.run_fixture(WRONG_MODULE='golang.org/x/net')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Unexpected resolved version', result.stderr)

    def test_replaced_module_stops(self):
        result, _ = self.run_fixture(REPLACED_MODULE='golang.org/x/crypto')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('(replaced)', result.stderr)

    def test_checksum_database_cannot_be_disabled(self):
        result, calls = self.run_fixture(SUMDB='off')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(calls), 2)

    def test_automatic_compiler_switch_is_rejected(self):
        result, calls = self.run_fixture(TOOLCHAIN='auto')
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(len(calls), 1)

    def test_upgrade_precedes_exact_source_audit_and_archive(self):
        source = (ROOT / 'tools/build-core.sh').read_text()
        self.assertIn('GO_VERSION=1.27.5', source)
        self.assertIn('GO_SHA=6646f0fca41f88090aef3ebbfc2b93a80b33c329f16f8a140302809eea0ebbdb', source)
        points = [source.index(item) for item in ('git rev-parse HEAD', 'tools/verify-go-deps.sh',
                  'go mod verify', 'go list -m -json all', 'go vet ./corelib',
                  'govulncheck@v1.10.0 -show verbose ./corelib', 'go build -p 2')]
        self.assertEqual(points, sorted(points))
        self.assertIn('refusing audited build', source)
        self.assertIn('GOTOOLCHAIN=local', source)
        self.assertIn('GOSUMDB=sum.golang.org', source)
        self.assertIn("['go', 'version', 'go1.27.5', 'linux/arm64']", (ROOT / 'tools/curate-release.py').read_text())

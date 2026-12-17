#!/bin/sh
# Exercise the old header and compiled new RPM in a disposable Sailfish container.
set -eu
[ "$#" -eq 1 ] || { echo 'Usage: sh tools/test-legacy-upgrade.sh NEW_RPM' >&2; exit 2; }
image='sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008'
rpm_dir=$(cd "$(dirname "$1")" && pwd -P)
rpm_path="$rpm_dir/$(basename "$1")"
[ -f "$rpm_path" ]
work=$(mktemp -d "${TMPDIR:-/tmp}/deejayfish-upgrade.XXXXXXXX")
container="deejayfish-upgrade-${work##*.}"
cleanup() {
    docker rm -f "$container" >/dev/null 2>&1 || :
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
origin=https://github.com/newuser124531/deejayfish/releases/download/v1.1.11
old=harbour-deejayfish-1.1.11-3.2612171454.aarch64.rpm
curl -fLSs --retry 2 --max-time 60 "$origin/$old" -o "$work/$old"
(cd "$work" && printf '%s  %s\n' 1a7b5d71bc7909c255d12f271c03ea954f58b8e86f179279386cf7f1fb669f9e "$old" | shasum -a 256 -c)
cat >"$work/test.sh" <<'CONTAINER'
set -eu
test "$(rpm -qp --qf '%{VERSION}' /upgrade-new.rpm)" = 1.1.13
test "$(rpm -qp --qf '%{VERSION}' /upgrade-old.rpm)" = 1.1.11
# Nothing installed outside this container is touched. Install the original
# header so RPM itself runs the exact outgoing scriptlet during the upgrade.
rpm -ivh --nodeps --justdb --noscripts --notriggers /upgrade-old.rpm
test "$(rpm -q --qf '%{VERSION}\n' harbour-deejayfish)" = 1.1.11
# Stand in for the systemd manager and run the compiled migration helper.
mv /usr/bin/systemd-run /usr/bin/systemd-run.real
cat >/usr/bin/systemd-run <<'SYSTEMD'
#!/bin/sh
printf '%s\n' "$*" >> /tmp/deejayfish-systemd-jobs
while [ "$#" -gt 0 ]; do
    case "$1" in
        */harbour-deejayfish/finish-legacy-cleanup)
            "$@" </dev/null >/tmp/deejayfish-migration.log 2>&1 &
            exit 0 ;;
    esac
    shift
done
SYSTEMD
chmod 0755 /usr/bin/systemd-run
rpm -Uvh --nodeps --noposttrans /upgrade-new.rpm
test "$(rpm -q --qf '%{VERSION}\n' harbour-deejayfish)" = 1.1.13
grep -Eq '^--quiet --no-block .*finish-legacy-cleanup [0-9]+ [0-9]+$' /tmp/deejayfish-systemd-jobs
test "$(grep -c 'finish-legacy-cleanup' /tmp/deejayfish-systemd-jobs)" -eq 1
echo 'Published 1.1.11 header → 1.1.13 RPM: upgrade succeeded and the migration trigger queued exactly once.'
CONTAINER
python3 - "$container" "$work" "$old" "$rpm_path" "$image" <<'PY'
import pathlib
import subprocess
import sys

container, directory, old, rpm, image = sys.argv[1:]
base = pathlib.Path(directory).resolve()
command = [
    'docker', 'run', '--rm', '--pull=never', '--platform', 'linux/arm64',
    '--name', container, '--network', 'none',
    '-v', f'{base / old}:/upgrade-old.rpm:ro',
    '-v', f'{rpm}:/upgrade-new.rpm:ro',
    '-v', f'{base / "test.sh"}:/upgrade-test.sh:ro',
    '--entrypoint', '/bin/sh', image, '/upgrade-test.sh',
]
try:
    subprocess.run(command, check=True, timeout=100)
except subprocess.TimeoutExpired:
    raise SystemExit('The disposable Sailfish RPM upgrade test timed out.')
PY

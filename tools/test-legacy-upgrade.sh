#!/bin/sh
# Exercise both published upgrade paths with the compiled RPM in disposable SDK containers.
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
origin=https://github.com/newuser124531/deejayfish/releases/download
legacy=harbour-deejayfish-1.1.11-3.2612171454.aarch64.rpm
stable=harbour-deejayfish-1.1.14-1.2612180057.aarch64.rpm
rm -f "$rpm_dir/.verified-upgrades-sha256"
fetch_old() {
    curl -fLSs --retry 2 --max-time 60 "$origin/v$1/$2" -o "$work/$2"
    (cd "$work" && printf '%s  %s\n' "$3" "$2" | shasum -a 256 -c)
}
fetch_old 1.1.11 "$legacy" 1a7b5d71bc7909c255d12f271c03ea954f58b8e86f179279386cf7f1fb669f9e
fetch_old 1.1.14 "$stable" 7eb12dff0e6625f69c7bc389f9193043571d21ee7c151c49bdc92b906ce366fd
cat >"$work/test.sh" <<'CONTAINER'
set -eu
old_version=$1
expected_triggers=$2
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' /upgrade-new.rpm)" = "harbour-deejayfish 1.1.15 aarch64"
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' /upgrade-old.rpm)" = "harbour-deejayfish $old_version aarch64"
# Nothing installed outside this container is touched. Install the original
# header so RPM itself runs the exact outgoing scriptlet during the upgrade.
rpm -ivh --nodeps --justdb --noscripts --notriggers /upgrade-old.rpm
test "$(rpm -q --qf '%{VERSION}\n' harbour-deejayfish)" = "$old_version"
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
rpm -Uvh --nodeps /upgrade-new.rpm
test "$(rpm -q --qf '%{VERSION}\n' harbour-deejayfish)" = 1.1.15
test "$(grep -Ec '^--quiet --no-block .*finish-legacy-cleanup [0-9]+ [0-9]+$' /tmp/deejayfish-systemd-jobs || :)" -eq "$expected_triggers"
test "$(grep -c 'finish-legacy-cleanup' /tmp/deejayfish-systemd-jobs || :)" -eq "$expected_triggers"
test "$(grep -Ec '^--quiet --no-block .*refresh-link-chooser.sh register$' /tmp/deejayfish-systemd-jobs || :)" -eq 1
printf 'Published %s header → 1.1.15 RPM: upgrade passed with %s legacy migration job(s).\n' "$old_version" "$expected_triggers"
CONTAINER
python3 - "$container" "$work" "$legacy" "$stable" "$rpm_path" "$image" <<'PY'
import hashlib
import pathlib
import subprocess
import sys
import tempfile

container, directory, legacy, stable, rpm_path, image = sys.argv[1:]
base = pathlib.Path(directory).resolve()
rpm = pathlib.Path(rpm_path)
digest = hashlib.sha256(rpm.read_bytes()).hexdigest()
for old, version, triggers in ((legacy, '1.1.11', '1'), (stable, '1.1.14', '0')):
    command = [
        'docker', 'run', '--rm', '--pull=never', '--platform', 'linux/arm64',
        '--name', container, '--network', 'none',
        '-v', f'{base / old}:/upgrade-old.rpm:ro',
        '-v', f'{rpm}:/upgrade-new.rpm:ro',
        '-v', f'{base / "test.sh"}:/upgrade-test.sh:ro',
        '--entrypoint', '/bin/sh', image, '/upgrade-test.sh', version, triggers,
    ]
    try:
        subprocess.run(command, check=True, timeout=100)
    except subprocess.TimeoutExpired:
        raise SystemExit(f'The disposable Sailfish RPM upgrade test from {version} timed out.')
    except subprocess.CalledProcessError as error:
        raise SystemExit(f'The Sailfish SDK upgrade test from {version} failed with exit status {error.returncode}.')
if hashlib.sha256(rpm.read_bytes()).hexdigest() != digest:
    raise SystemExit('RPM changed during upgrade testing.')
with tempfile.NamedTemporaryFile(mode='w', dir=rpm.parent, prefix='.upgrade-', delete=False) as receipt:
    receipt.write(f'{digest}  {rpm.name}\n')
pathlib.Path(receipt.name).replace(rpm.with_name('.verified-upgrades-sha256'))
PY

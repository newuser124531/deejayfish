#!/bin/sh
# Exercise published upgrade paths with the compiled RPM in disposable SDK containers.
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
previous=harbour-deejayfish-1.1.15-1.2612191055.aarch64.rpm
stable=harbour-deejayfish-1.1.16-3.2612192318.aarch64.rpm
current=harbour-deejayfish-1.1.17-1.2612202051.aarch64.rpm
prerelease=harbour-deejayfish-1.1.18-1.2612211931.aarch64.rpm
latest=harbour-deejayfish-1.1.19-1.2612221333.aarch64.rpm
current_stable=harbour-deejayfish-1.1.20-1.2612230853.aarch64.rpm
previous_candidate=harbour-deejayfish-1.1.22-1.2612260821.aarch64.rpm
latest_candidate=harbour-deejayfish-1.1.23-1.2612281233.aarch64.rpm
network_base=harbour-deejayfish-1.1.24-1.2612312127.aarch64.rpm
rm -f "$rpm_dir/.verified-upgrades-sha256"
fetch_old() {
    curl -fLSs --retry 2 --max-time 60 "$origin/v$1/$2" -o "$work/$2"
    (cd "$work" && printf '%s  %s\n' "$3" "$2" | shasum -a 256 -c)
}
fetch_old 1.1.11 "$legacy" 1a7b5d71bc7909c255d12f271c03ea954f58b8e86f179279386cf7f1fb669f9e
fetch_old 1.1.15 "$previous" c33d2d68baac40fd49ace6fb65c1802fbd2ce6618b88fa01d6efa07bf057167d
fetch_old 1.1.16 "$stable" 431e36b10a890c512b78d7c2fba7c77b22c0605e6ad116b21189308bc6694e4c
fetch_old 1.1.17 "$current" 9d89df2e073f10c95ef467651c3d1f2ca6fa48534623b38f661341b881bb83e1
fetch_old 1.1.18 "$prerelease" e04babfddb93a539d7deb8de1d040f0c055929243ba4ec2d815a392f15d2661b
fetch_old 1.1.19 "$latest" c6d51aafb77640b00c7f9fdf73664a0a784e546d27652606b538d532eadafdf2
fetch_old 1.1.20 "$current_stable" adce7d95ace9c27c02dc425be950bf426b5ef61598b3cb46184edbaa1495666f
fetch_old 1.1.22 "$previous_candidate" 3be80d6c849ba552376cb68eabfacad7054965a2e98e33978ef7b7cc7b1137d1
fetch_old 1.1.23 "$latest_candidate" 24407fd49e80cd1939cf624704baa7a8bbb4bf0edd260a7ea5598417c3f4f045
fetch_old 1.1.24 "$network_base" a6a8677c6c24f7c2b0c2dcad461971df6ca8810484b5bad226e85741681af33d
cat >"$work/test.sh" <<'CONTAINER'
set -eu
old_version=$1
expected_triggers=$2
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' /upgrade-new.rpm)" = "harbour-deejayfish 1.1.25 aarch64"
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
test "$(rpm -q --qf '%{VERSION}\n' harbour-deejayfish)" = 1.1.25
grep -Fxq "Name=Deejay D" /usr/share/applications/harbour-deejayfish.desktop
test "$(grep -Ec '^--quiet --no-block .*finish-legacy-cleanup [0-9]+ [0-9]+$' /tmp/deejayfish-systemd-jobs || :)" -eq "$expected_triggers"
test "$(grep -c 'finish-legacy-cleanup' /tmp/deejayfish-systemd-jobs || :)" -eq "$expected_triggers"
test "$(grep -Ec '^--quiet --no-block .*refresh-link-chooser.sh register$' /tmp/deejayfish-systemd-jobs || :)" -eq 1
printf 'Published %s header → 1.1.25 RPM: upgrade passed with %s legacy migration job(s).\n' "$old_version" "$expected_triggers"
CONTAINER
python3 - "$container" "$work" "$legacy" "$previous" "$stable" "$current" "$prerelease" "$latest" "$current_stable" "$previous_candidate" "$latest_candidate" "$network_base" "$rpm_path" "$image" <<'PY'
import hashlib
import pathlib
import subprocess
import sys
import tempfile

container, directory, legacy, previous, stable, current, prerelease, latest, current_stable, previous_candidate, latest_candidate, network_base, rpm_path, image = sys.argv[1:]
base = pathlib.Path(directory).resolve()
rpm = pathlib.Path(rpm_path)
digest = hashlib.sha256(rpm.read_bytes()).hexdigest()
upgrades = (
    (legacy, '1.1.11', '1'),
    (previous, '1.1.15', '0'),
    (stable, '1.1.16', '0'),
    (current, '1.1.17', '0'),
    (prerelease, '1.1.18', '0'),
    (latest, '1.1.19', '0'),
    (current_stable, '1.1.20', '0'),
    (previous_candidate, '1.1.22', '0'),
    (latest_candidate, '1.1.23', '0'),
    (network_base, '1.1.24', '0'),
)
for old, version, triggers in upgrades:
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

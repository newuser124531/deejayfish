#!/bin/sh
# Exercise the actual RPM remove/install sequence in the disposable Sailfish SDK.
set -eu
[ "$#" -eq 1 ] || { echo 'Usage: sh tools/test-clean-install.sh NEW_RPM' >&2; exit 2; }
image='sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008'
rpm_dir=$(cd "$(dirname "$1")" && pwd -P)
rpm_path="$rpm_dir/$(basename "$1")"
[ -f "$rpm_path" ]
rm -f "$rpm_dir/.verified-install-sha256"
work=$(mktemp -d "${TMPDIR:-/tmp}/deejayd-install.XXXXXXXX")
container="deejayd-install-${work##*.}"
cleanup() {
    docker rm -f "$container" >/dev/null 2>&1 || :
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
previous=harbour-deejayfish-1.1.25-1.2612312157.aarch64.rpm
asset="releases/download/v1.1.25/$previous"
# The container check is also run before the GitHub repository is renamed.
if ! curl -fLSs --max-time 60 "https://github.com/newuser124531/harbour-deejayd/$asset" -o "$work/previous.rpm"; then
    curl -fLSs --retry 2 --max-time 60 "https://github.com/newuser124531/deejayfish/$asset" -o "$work/previous.rpm"
fi
(cd "$work" && printf '%s  previous.rpm\n' 'b30d52e0903579ea814d2de101c38176cf8ad26c87bbbcf130525b690a89147d' | shasum -a 256 -c)
cat >"$work/test.sh" <<'CONTAINER'
set -eu
export LC_ALL=C
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' /previous.rpm)" = 'harbour-deejayfish 1.1.25 aarch64'
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' /candidate.rpm)" = 'harbour-deejayd 1.1.26 aarch64'

# Record the actual RPM jobs without relying on a running Sailfish session in
# the SDK. Chooser cache manipulation is exercised separately by host fixtures.
mv /usr/bin/systemd-run /usr/bin/systemd-run.real
cat >/usr/bin/systemd-run <<'SYSTEMD'
#!/bin/sh
printf '%s\n' "$*" >> /tmp/deejayd-systemd-jobs
SYSTEMD
chmod 0755 /usr/bin/systemd-run

rpm -ivh --nodeps --noscripts --notriggers /previous.rpm
old_desktop=/usr/share/applications/harbour-deejayfish.desktop
desktop=/usr/share/applications/harbour-deejayd.desktop
test -f "$old_desktop"
if rpm -ivh --test /candidate.rpm > /tmp/deejayd-conflicts 2>&1; then
    echo 'RPM accepted co-installation with the old package.' >&2
    exit 1
fi
grep -Eq '(harbour-deejayfish.*conflicts with harbour-deejayd|harbour-deejayd.*conflicts with harbour-deejayfish)' /tmp/deejayd-conflicts || {
    cat /tmp/deejayd-conflicts >&2
    exit 1
}
rpm -e --nodeps harbour-deejayfish
! rpm -q harbour-deejayfish
test ! -e "$old_desktop"

rpm -ivh --nodeps /candidate.rpm
rpm -q harbour-deejayd
test -x /usr/bin/harbour-deejayd
test -s /usr/share/harbour-deejayd/qml/harbour-deejayd.qml
test -f /usr/share/harbour-deejayd/audio/diagnostic.wav
for size in 86 108 128 172; do
    test -s "/usr/share/icons/hicolor/${size}x${size}/apps/harbour-deejayd.png"
done
test ! -e "$old_desktop"
test ! -e /usr/bin/harbour-deejayfish
test ! -e /etc/sailjail/permissions/harbour-deejayfish.profile
for entry in \
    'Name=Deejay D' \
    'Exec=/usr/bin/harbour-deejayd %U' \
    'ExecDBus=/usr/bin/harbour-deejayd' \
    'X-DBusActivatable=true' \
    'X-Maemo-Service=org.opendeezer.sailfish.OpenDeezer' \
    'X-Maemo-Object-Path=/org/opendeezer/sailfish/OpenDeezer' \
    'X-Maemo-Method=org.opendeezer.sailfish.OpenDeezer.openUrl' \
    'OrganizationName=org.opendeezer.sailfish' \
    'ApplicationName=OpenDeezer'; do
    grep -Fxq "$entry" "$desktop"
done
grep -Fxq 'dbus-user.talk org.sailfishos.browser.ui' /etc/sailjail/permissions/harbour-deejayd.profile
test "$(readlink /usr/lib/systemd/user/user-session.target.wants/harbour-deejayd-links.service)" = '../harbour-deejayd-links.service'
test "$(grep -c ' /usr/share/harbour-deejayfish/tools/refresh-link-chooser.sh unregister$' /tmp/deejayd-systemd-jobs)" = 1
test "$(grep -c ' /usr/share/harbour-deejayd/tools/refresh-link-chooser.sh register$' /tmp/deejayd-systemd-jobs)" = 1

rpm -e --nodeps harbour-deejayd
test ! -e "$desktop"
test ! -e /usr/lib/systemd/user/user-session.target.wants/harbour-deejayd-links.service
test "$(grep -c ' /usr/share/harbour-deejayd/tools/refresh-link-chooser.sh unregister$' /tmp/deejayd-systemd-jobs)" = 1
printf '%s\n' 'Published 1.1.25 removal, fresh 1.1.26 installation, and chooser registration hooks passed.'
CONTAINER
python3 - "$container" "$work" "$rpm_path" "$image" <<'PY'
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

container, directory, rpm_path, image = sys.argv[1:]
work = Path(directory).resolve()
rpm = Path(rpm_path)
checksum = hashlib.sha256(rpm.read_bytes()).hexdigest()
try:
    subprocess.run([
        'docker', 'run', '--rm', '--pull=never', '--platform', 'linux/arm64',
        '--name', container, '--network', 'none',
        '-v', f'{work / "previous.rpm"}:/previous.rpm:ro',
        '-v', f'{work / "test.sh"}:/test-install.sh:ro',
        '-v', f'{rpm}:/candidate.rpm:ro', '--entrypoint', '/bin/sh', image,
        '/test-install.sh',
    ], check=True, timeout=120)
except subprocess.TimeoutExpired:
    raise SystemExit('The disposable Sailfish install check timed out.')
if hashlib.sha256(rpm.read_bytes()).hexdigest() != checksum:
    raise SystemExit('RPM changed during clean-install testing.')
with tempfile.NamedTemporaryFile(mode='w', dir=rpm.parent, prefix='.install-', delete=False) as receipt:
    receipt.write(f'{checksum}  {rpm.name}\n')
Path(receipt.name).replace(rpm.with_name('.verified-install-sha256'))
PY

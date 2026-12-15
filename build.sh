#!/bin/sh
set -eu
cd "$(dirname "$0")"
IMAGE='sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008'
if [ -e RPMS ] || [ -L RPMS ]; then
    printf '%s\n' 'Existing RPMS directory; move it aside before retrying.' >&2
    exit 1
fi
if [ "${OD_SECURITY_SCAN:-1}" = 1 ]; then shasum -a 256 -c SOURCE-SHA256SUMS; fi
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_*.py'
case "${OD_SECURITY_SCAN:-1}" in 0|1) ;; *) exit 2;; esac
docker run --rm --pull=never --platform linux/arm64 -e OD_SECURITY_SCAN="${OD_SECURITY_SCAN:-1}" -v "$PWD:/source" "$IMAGE" buildrpm -s harbour-deejayfish.spec
rpm_file=$(python3 tools/select_rpm.py)
sh tools/inspect-rpm.sh "$rpm_file"
printf 'Built and inspected: %s\n' "$rpm_file"
shasum -a 256 "$rpm_file"
# Written only after a new build and RPM inspection both succeed.
shasum -a 256 "$rpm_file" > RPMS/.verified-sha256

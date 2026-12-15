#!/bin/sh
set -eu
IMAGE='sha256:3238a8434d0c678a3865ea38f2e55c78cca1d86e8deb9a07c0603cb314787008'
[ "$#" -eq 1 ]
[ -f "$1" ]
DIR=$(cd "$(dirname "$1")" && pwd -P)
FILE="/rpms/$(basename "$1")"
query() {
    docker run --rm --pull=never --platform linux/arm64 --network none --read-only --cap-drop ALL --security-opt no-new-privileges -v "$DIR:/rpms:ro" --entrypoint /usr/bin/rpm "$IMAGE" "$@" "$FILE"
}
header=$(query -qp --qf '%{NAME} %{VERSION} %{ARCH} %{LICENSE}')
[ "$header" = 'harbour-deejayfish 1.0.0 aarch64 AGPL-3.0-only AND MIT' ] || { printf 'Unexpected RPM header: %s\n' "$header" >&2; exit 1; }
printf '%s\n' "$header"
release=$(query -qp --qf '%{RELEASE}')
case "$release" in 1|1.*) ;; *) echo 'Unexpected RPM release; expected 1.0.0 release 1' >&2; exit 1;; esac
printf 'Release: %s\n' "$release"
printf '\nRequirements:\n'
query -qpR
printf '\nPayload:\n'
payload=$(query -qpl)
printf '%s\n' "$payload"
if [ "${OD_SECURITY_SCAN:-1}" = 1 ]; then
    printf '%s\n' "$payload" | grep -Fx /usr/share/harbour-deejayfish/build-provenance/govulncheck-passed.txt >/dev/null || { echo 'Audited scan receipt missing; refusing deployment' >&2; exit 1; }
fi
printf '\nScriptlets:\n'
query -qp --scripts

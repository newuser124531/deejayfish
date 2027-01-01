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
[ "$header" = 'harbour-deejayd 1.1.26 aarch64 AGPL-3.0-only AND MIT' ] || { printf 'Unexpected RPM header: %s\n' "$header" >&2; exit 1; }
printf '%s\n' "$header"
release=$(query -qp --qf '%{RELEASE}')
case "$release" in 1|1.*) ;; *) echo 'Unexpected RPM release; expected 1.1.26 release 1' >&2; exit 1;; esac
printf 'Release: %s\n' "$release"
printf '\nRequirements:\n'
requirements=$(query -qpR)
printf '%s\n' "$requirements"
if printf '%s\n' "$requirements" | grep -Ei '(^python3([[:space:]]|$)|/usr/bin/python3([[:space:]]|$))' >/dev/null; then echo 'Unexpected phone-side Python requirement' >&2; exit 1; fi
printf '\nPayload:\n'
payload=$(query -qpl)
printf '%s\n' "$payload"
# Exactly one app desktop file: only host-specific Deezer registration.
for member in /usr/share/applications/harbour-deejayd.desktop \
              /usr/bin/harbour-deejayd \
              /usr/share/harbour-deejayd/qml/harbour-deejayd.qml \
              /usr/share/harbour-deejayd/audio/diagnostic.wav \
              /etc/sailjail/permissions/harbour-deejayd.profile \
              /usr/share/harbour-deejayd/tools/repair-link-chooser.sh \
              /usr/share/harbour-deejayd/tools/refresh-link-chooser.sh \
              /usr/lib/systemd/user/harbour-deejayd-links.service \
              /usr/lib/systemd/user/user-session.target.wants/harbour-deejayd-links.service; do
    printf '%s\n' "$payload" | grep -Fx "$member" >/dev/null || { echo "Missing expected link handler file: $member" >&2; exit 1; }
done
conflicts=$(query -qp --conflicts)
for entry in harbour-deejayfish harbour-opendeezer; do
    printf '%s\n' "$conflicts" | grep -Fxq "$entry" || { echo "Missing package conflict: $entry" >&2; exit 1; }
done
obsoletes=$(query -qp --obsoletes)
if printf '%s\n' "$obsoletes" | grep -Eq '^harbour-deejayfish([[:space:]]|$)'; then
    echo 'The legacy package must be removed before installing this RPM.' >&2; exit 1
fi
if printf '%s\n' "$payload" | grep -Eq '/harbour-deejayfish([/.]|-(shared-)?links[.])|/harbour-deejayd-(shared-)?links[.](desktop|profile)$'; then
    echo 'Obsolete launcher, profile or files in RPM' >&2; exit 1
fi
if [ "${OD_SECURITY_SCAN:-1}" = 1 ]; then
    printf '%s\n' "$payload" | grep -Fx /usr/share/harbour-deejayd/build-provenance/govulncheck-passed.txt >/dev/null || { echo 'Audited scan receipt missing; refusing deployment' >&2; exit 1; }
fi
printf '\nScriptlets:\n'
scriptlets=$(query -qp --scripts)
printf '%s\n' "$scriptlets"
if ! printf '%s\n' "$scriptlets" | awk '
    /systemd-run --quiet --no-block --service-type=oneshot/ { queued++ }
    /systemd-run --quiet --wait --service-type=oneshot/ { waited++ }
    /run_bounded\(\)/ { old_watchdog++ }
    END { exit queued != 2 || waited != 1 || old_watchdog }
'; then
    echo 'Expected systemd jobs are missing from the RPM scriptlets.' >&2
    exit 1
fi

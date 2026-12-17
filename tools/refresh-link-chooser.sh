#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Invoked in a transient systemd unit with a startup deadline.
set -eu

has_sailfish_session() {
    /usr/bin/loginctl list-sessions --no-legend --no-pager 2>/dev/null |
        awk '$4 == "seat0" { found=1 } END { exit !found }'
}

case "${1:-}" in
    register)
        cache_status=0
        /usr/bin/update-desktop-database /usr/share/applications || cache_status=$?
        if has_sailfish_session; then
            /usr/bin/systemctl-user daemon-reload
            /usr/bin/systemctl-user --no-block restart harbour-deejayfish-links.service
        fi
        exit "$cache_status"
        ;;
    unregister)
        if has_sailfish_session; then
            exec /usr/bin/systemctl-user stop harbour-deejayfish-links.service
        fi
        ;;
    *)
        echo 'Expected register or unregister.' >&2
        exit 2
        ;;
esac

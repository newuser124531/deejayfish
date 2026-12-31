#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Read-only checks. Run in the normal Sailfish user session.
set -eu
desktop=harbour-deejayfish.desktop
app_dir=/usr/share/applications
service=org.opendeezer.sailfish.OpenDeezer

printf 'Package: '
rpm -q harbour-deejayfish
printf 'Desktop activation:\n'
grep -E '^(Name|Exec|X-DBusActivatable|X-Maemo-Service|X-Maemo-Object-Path|X-Maemo-Method|ExecDBus)=' "$app_dir/$desktop"
printf 'Installed MIME cache:\n'
for type in x-scheme-handler/deezer x-url-handler/deezer.com x-url-handler/www.deezer.com \
    x-url-handler/link.deezer.com x-url-handler/deezer.page.link x-url-handler/dzr.page.link
do
    if awk -F= -v key="$type" -v app="$desktop" '$1==key && index(";" $2, ";" app ";") {found=1} END {exit !found}' "$app_dir/mimeinfo.cache"; then
        printf '  %s registered\n' "$type"
    else
        printf '  %s missing\n' "$type"
    fi
done
user_app_dir=${XDG_DATA_HOME:-$HOME/.local/share}/applications
if [ "$(readlink "$user_app_dir/$desktop" 2>/dev/null || :)" = "$app_dir/$desktop" ]; then
    printf '%s\n' 'An obsolete launcher symlink is present and may create a second icon.'
elif [ -e "$user_app_dir/$desktop" ] || [ -L "$user_app_dir/$desktop" ]; then
    printf '%s\n' 'A user desktop entry exists with the same ID and may override the installed entry.'
else
    printf '%s\n' 'No user copy of the installed launcher.'
fi
printf 'User MIME cache for short Deezer links:\n'
grep '^x-url-handler/link[.]deezer[.]com=' "$user_app_dir/mimeinfo.cache" 2>/dev/null || printf '  No user entry.\n'
if command -v lca-tool >/dev/null 2>&1; then
    printf 'Sailfish chooser actions for short Deezer links:\n'
    lca-tool --actionsformime x-url-handler/link.deezer.com || :
fi
printf 'Link registration service:\n'
if ! systemctl --user show -p ActiveState -p Result harbour-deejayfish-links.service; then
    printf '%s\n' 'Could not query the Sailfish user service.'
fi
printf 'Session bus: '
if services=$(dbus-send --session --print-reply --dest=org.freedesktop.DBus \
    /org/freedesktop/DBus org.freedesktop.DBus.ListActivatableNames 2>/dev/null); then
    if printf '%s\n' "$services" | grep -Fq "\"$service\""; then
        printf '%s\n' 'Newuser Deejay D is activatable'
    else
        printf '%s\n' 'Newuser Deejay D is missing from the activatable services'
    fi
else
    printf '%s\n' 'could not query activation'
fi

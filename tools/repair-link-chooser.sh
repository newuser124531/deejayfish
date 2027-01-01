#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
set -eu
umask 077

fail() { printf 'Newuser Deejay D: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || fail 'Run this as the ordinary Sailfish user.'

case "${1:-}" in
    '') remove=no ;;
    --remove) remove=yes ;;
    *) fail 'Expected no argument or --remove.' ;;
esac

desktop=harbour-deejayd.desktop
legacy=harbour-deejayfish.desktop
system_apps=/usr/share/applications
installed=$system_apps/$desktop
types='x-scheme-handler/deezer x-url-handler/deezer.com x-url-handler/www.deezer.com x-url-handler/link.deezer.com x-url-handler/deezer.page.link x-url-handler/dzr.page.link'

user_apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
case "$user_apps" in /*) ;; *) fail 'The user application directory is not absolute.';; esac
if [ "$remove" = no ]; then
    grep -Fxq 'Exec=/usr/bin/harbour-deejayd %U' "$installed" || fail 'Install Newuser Deejay D first.'
    mkdir -p "$user_apps"
elif [ ! -d "$user_apps" ]; then
    exit 0
fi
user_entry=$user_apps/$desktop
user_cache=$user_apps/mimeinfo.cache
[ ! -L "$user_cache" ] || fail 'The user MIME cache is a symbolic link.'

# ContentAction resolves desktop IDs across the XDG data directories. The
# system launcher is sufficient, and Lipstick shows the old symlink as a
# second icon. Remove only the exact symlink made by earlier versions.
if [ "$(readlink "$user_entry" 2>/dev/null || :)" = "$installed" ]; then
    rm -f "$user_entry"
fi

# Retire a leftover legacy ID after the old system package is gone. Preserve
# a user-supplied launcher and remove only our exact old launcher symlink.
retired=
if [ "$remove" = no ] && [ ! -e "$system_apps/$legacy" ]; then
    old_entry=$user_apps/$legacy
    if [ "$(readlink "$old_entry" 2>/dev/null || :)" = "$system_apps/$legacy" ]; then
        rm -f "$old_entry"
    fi
    if [ ! -e "$old_entry" ] && [ ! -L "$old_entry" ]; then
        retired=$legacy
    fi
fi

work=$(mktemp -d "$user_apps/.deejayd-links.XXXXXXXX")
cleanup() { rm -rf "$work"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

original=no
if [ -e "$user_cache" ]; then
    [ -f "$user_cache" ] || fail 'The user MIME cache is not a regular file.'
    cp "$user_cache" "$work/original"
    original=yes
fi
if [ "$original" = yes ] && [ -s "$work/original" ]; then
    grep -Fxq '[MIME Cache]' "$work/original" || fail 'Unexpected user MIME cache format.'
    cp "$work/original" "$work/input"
else
    printf '[MIME Cache]\n' > "$work/input"
fi

# Sailfish uses the first cache containing a MIME key. Merge only Deezer's
# keys into that user cache, retaining the other handlers for those keys.
set -- "$work/input"
if [ "$remove" = no ]; then
    set -f
    saved_ifs=$IFS
    IFS=:
    for data_dir in ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
        dir_cache=$data_dir/applications/mimeinfo.cache
        if [ "$dir_cache" != "$user_cache" ] && [ -f "$dir_cache" ]; then
            set -- "$@" "$dir_cache"
        fi
    done
    IFS=$saved_ifs
    set +f
fi

awk -v app="$desktop" -v retired="$retired" -v keys="$types" -v user="$work/input" -v remove="$remove" '
    BEGIN {
        count = split(keys, order, " ")
        for (i = 1; i <= count; i++) wanted[order[i]] = 1
    }
    function add(key, id) {
        if (id != "" && id != retired && !(remove == "yes" && id == app) && !seen[key, id]++)
            handlers[key] = handlers[key] id ";"
    }
    {
        separator = index($0, "=")
        key = separator ? substr($0, 1, separator - 1) : ""
        if (key in wanted) {
            n = split(substr($0, separator + 1), ids, ";")
            for (i = 1; i <= n; i++) {
                sub(/^[ \t]+/, "", ids[i])
                sub(/[ \t\r]+$/, "", ids[i])
                add(key, ids[i])
            }
        } else if (FILENAME == user) {
            print
        }
    }
    END {
        for (i = 1; i <= count; i++) {
            key = order[i]
            if (remove == "no") add(key, app)
            if (handlers[key] != "") print key "=" handlers[key]
        }
    }
' "$@" > "$work/mimeinfo.cache"

if [ "$original" = yes ]; then
    cmp -s "$work/original" "$user_cache" || fail 'The MIME cache changed concurrently. Run this again.'
else
    [ ! -e "$user_cache" ] && [ ! -L "$user_cache" ] || fail 'The MIME cache changed concurrently. Run this again.'
fi
if [ "$original" = yes ]; then
    if ! cmp -s "$work/mimeinfo.cache" "$user_cache"; then
        mv -f "$work/mimeinfo.cache" "$user_cache"
    fi
elif [ "$remove" = no ]; then
    mv -f "$work/mimeinfo.cache" "$user_cache"
fi
if [ "$remove" = no ]; then
    printf 'Registered Newuser Deejay D in the user chooser cache.\n'
fi

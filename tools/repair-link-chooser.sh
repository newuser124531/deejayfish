#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
set -eu
umask 077

fail() { printf 'DeejayFish: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || fail 'Run this as the ordinary Sailfish user.'

case "${1:-}" in
    '') remove=no ;;
    --remove) remove=yes ;;
    *) fail 'Expected no argument or --remove.' ;;
esac

desktop=harbour-deejayfish.desktop
system_apps=/usr/share/applications
installed=$system_apps/$desktop
types='x-scheme-handler/deezer x-url-handler/deezer.com x-url-handler/www.deezer.com x-url-handler/link.deezer.com x-url-handler/deezer.page.link x-url-handler/dzr.page.link'

user_apps=${XDG_DATA_HOME:-$HOME/.local/share}/applications
case "$user_apps" in /*) ;; *) fail 'The user application directory is not absolute.';; esac
if [ "$remove" = no ]; then
    grep -Fxq 'Name=DeejayFish' "$installed" || fail 'Install DeejayFish first.'
    mkdir -p "$user_apps"
elif [ ! -d "$user_apps" ]; then
    exit 0
fi
user_entry=$user_apps/$desktop
user_cache=$user_apps/mimeinfo.cache
[ ! -L "$user_cache" ] || fail 'The user MIME cache is a symbolic link.'

work=$(mktemp -d "$user_apps/.deejayfish-links.XXXXXXXX")
backup=
linked=no
committed=no
cleanup() {
    if [ "$committed" = no ]; then
        if [ "$linked" = yes ] && [ "$(readlink "$user_entry" 2>/dev/null || :)" = "$installed" ]; then
            rm -f "$user_entry"
        fi
        if [ -n "$backup" ] && [ ! -e "$user_entry" ] && [ ! -L "$user_entry" ]; then
            mv "$backup/$desktop" "$user_entry"
            rmdir "$backup"
        fi
    fi
    rm -rf "$work"
}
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

awk -v app="$desktop" -v keys="$types" -v user="$work/input" -v remove="$remove" '
    BEGIN {
        count = split(keys, order, " ")
        for (i = 1; i <= count; i++) wanted[order[i]] = 1
    }
    function add(key, id) {
        if (id != "" && !(remove == "yes" && id == app) && !seen[key, id]++)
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

if [ "$remove" = no ] && [ "$(readlink "$user_entry" 2>/dev/null || :)" != "$installed" ]; then
    if [ -e "$user_entry" ] || [ -L "$user_entry" ]; then
        [ -f "$user_entry" ] || [ -L "$user_entry" ] || fail 'Unexpected existing desktop entry.'
        backup=$(mktemp -d "$user_apps/.deejayfish-backup.XXXXXXXX")
        mv "$user_entry" "$backup/$desktop"
    fi
    ln -s "$installed" "$user_entry"
    linked=yes
fi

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
committed=yes
if [ "$remove" = yes ]; then
    if [ "$(readlink "$user_entry" 2>/dev/null || :)" = "$installed" ]; then
        rm -f "$user_entry"
    fi
    exit 0
fi
[ -z "$backup" ] || printf 'Previous DeejayFish launcher saved at %s/%s\n' "$backup" "$desktop"
printf 'Registered DeejayFish in the user chooser cache.\n'

#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Restore defaults owned by the retired 1.1.4/1.1.5 generic HTTP(S) chooser.
# Run BEFORE upgrading, as the ordinary phone user. Never edit other choices.
set -eu
umask 077
fail() { printf 'Link migration stopped: %s\n' "$*" >&2; exit 1; }
uid=$(id -u)
[ "$uid" != 0 ] || fail 'Run as the normal phone user.'
BROWSER=sailfish-browser.desktop
TUBE=harbour-tubefish-links.desktop
ROUTER=harbour-deejayfish-links.desktop
SHARED=harbour-deejayfish-shared-links.desktop
APPS=/usr/share/applications
HTTP=x-scheme-handler/http
HTTPS=x-scheme-handler/https
folder=${XDG_CONFIG_HOME:-$HOME/.config}/deejayfish-link-router
state=$folder/state
legacy=$folder/state.json
owner_mode() { stat -c '%u:%a' "$1" 2>/dev/null || stat -f '%u:%Lp' "$1"; }
file_size() { stat -c '%s' "$1" 2>/dev/null || stat -f '%z' "$1"; }
ours() { [ "$1" = "$ROUTER" ] || [ "$1" = "$SHARED" ]; }
query() { xdg-mime query default "$1"; }
command -v xdg-mime >/dev/null 2>&1 || fail 'xdg-mime unavailable.'
[ ! -L "$folder" ] || fail 'Linked routing directory.'
# If never configured, do not create new state. The router IDs themselves
# encode the only two possible original defaults in the previous releases.
if [ -e "$folder" ]; then
    [ -d "$folder" ] && [ "$(owner_mode "$folder")" = "$uid:700" ] || fail 'Routing directory is not private.'
    lock=$folder/transaction.lock
    mkdir "$lock" 2>/dev/null || fail 'Another routing operation or interrupted transaction exists.'
    trap 'rmdir "$lock" 2>/dev/null || :' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
fi
previous=; router=
read_pair() {
    # Both previous implementations wrote one of these exact pairs.
    case "$1" in
        browser) p=$BROWSER; r=$ROUTER;;
        tube) p=$TUBE; r=$SHARED;;
        *) fail 'Unrecognised restore record; no changes made.';;
    esac
    [ -z "$previous" ] || [ "$previous:$router" = "$p:$r" ] || fail 'Conflicting restore records; no changes made.'
    previous=$p; router=$r
}
check_file() {
    [ ! -L "$1" ] && [ -f "$1" ] && [ "$(owner_mode "$1")" = "$uid:600" ] && [ "$(file_size "$1")" -le 4096 ] || fail 'Unexpected or linked restore record; no changes made.'
}
for record in "$state" "$legacy"; do
    if [ -e "$record" ] || [ -L "$record" ]; then
        check_file "$record"
        if [ "$record" = "$state" ]; then
            value=$(cat "$record")
            if [ "$value" = "$(printf '%s\n%s' "$BROWSER" "$ROUTER")" ]; then read_pair browser
            elif [ "$value" = "$(printf '%s\n%s' "$TUBE" "$SHARED")" ]; then read_pair tube
            else fail 'Unexpected shell restore record; no changes made.'; fi
        else
            # v1.1.4 used json.dump with exactly these keys in this order.
            # Strip JSON whitespace only; compare the complete literal object.
            value=$(tr -d ' \t\r\n' < "$record")
            case "$value" in
                '{"schema":1,"previous":"sailfish-browser.desktop","router":"harbour-deejayfish-links.desktop"}') read_pair browser;;
                '{"schema":1,"previous":"harbour-tubefish-links.desktop","router":"harbour-deejayfish-shared-links.desktop"}') read_pair tube;;
                *) fail 'Unexpected legacy restore record; no changes made.';;
            esac
        fi
    fi
done
current_http=$(query "$HTTP") || fail 'Cannot query HTTP default.'
current_https=$(query "$HTTPS") || fail 'Cannot query HTTPS default.'
# Plan and validate both changes before writing either default.
for actual in "$current_http" "$current_https"; do
    if ours "$actual"; then
        [ -z "$router" ] || [ "$actual" = "$router" ] || fail 'Default contradicts restore record; no changes made.'
        case "$actual" in "$ROUTER") read_pair browser;; "$SHARED") read_pair tube;; esac
    fi
done
if [ -n "$previous" ]; then
    target=$previous
    if [ "$target" = "$TUBE" ] && [ ! -f "$APPS/$TUBE" ]; then target=$BROWSER; fi
    if ours "$current_http" || ours "$current_https"; then
        [ -f "$APPS/$target" ] || fail 'Original browser is unavailable; restore record retained.'
        for scheme in "$HTTP" "$HTTPS"; do
            actual=$(query "$scheme") || fail 'Cannot query default; restore record retained.'
            # Preserve browser choices made independently since setup.
            if [ "$actual" = "$router" ]; then
                xdg-mime default "$target" "$scheme" || fail 'Restoration incomplete; retry before upgrading.'
                [ "$(query "$scheme")" = "$target" ] || fail 'Restoration incomplete; retry before upgrading.'
            fi
        done
    fi
fi
current_http=$(query "$HTTP") || fail 'Cannot verify HTTP default.'
current_https=$(query "$HTTPS") || fail 'Cannot verify HTTPS default.'
if ours "$current_http" || ours "$current_https"; then fail 'Obsolete chooser still selected; records retained.'; fi
# Remove only the validated, now obsolete records, never the user's MIME file.
[ ! -e "$state" ] || rm -f "$state"
[ ! -e "$legacy" ] || rm -f "$legacy"
printf 'Native browser defaults preserved/restored:\nhttp=%s\nhttps=%s\n' "$current_http" "$current_https"

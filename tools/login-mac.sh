#!/bin/sh
# Optional assisted first sign-in; only a private WebKit session, no browser profile access.
set -eu
cd "$(dirname "$0")"
[ "$#" -eq 1 ] || { echo 'Usage: sh tools/login-mac.sh defaultuser@PHONE_ADDRESS' >&2; exit 2; }
TARGET=$1
case "$TARGET" in defaultuser@?*) ;; *) exit 2 ;; esac
case "$TARGET" in *[!a-zA-Z0-9._@-]*) exit 2 ;; esac
[ "$(uname -s)" = Darwin ] || { echo 'This helper requires macOS and Apple Swift command-line tools.' >&2; exit 1; }
command -v swift >/dev/null
DIR=$(mktemp -d /tmp/odlogin.XXXXXXXX)
SOCKET="$DIR/control"
cleanup(){ ssh -S "$SOCKET" -O exit "$TARGET" >/dev/null 2>&1 || true; rm -rf "$DIR"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
ssh -MNf -o ControlMaster=yes -o ControlPath="$SOCKET" -o ControlPersist=no -o ServerAliveInterval=30 "$TARGET"
ssh -o BatchMode=yes -S "$SOCKET" "$TARGET" 'dir="$HOME/.local/share/org.opendeezer.sailfish/OpenDeezer"; test -d "$dir" && test ! -L "$dir" && test ! -e "$dir/session" && test ! -L "$dir/session" && test ! -e "$dir/session-inbox" && test ! -L "$dir/session-inbox"' || { echo 'Open the installed app once; do not replace an existing account or pending import.' >&2; exit 1; }
swift LoginMac.swift "$TARGET" "$SOCKET"

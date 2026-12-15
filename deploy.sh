#!/bin/sh
set -eu
cd "$(dirname "$0")"
RESUME=0
if [ "${1:-}" = '--resume' ]; then RESUME=1; shift; fi
if [ "$#" -ne 1 ]; then printf '%s\n' 'Usage: sh deploy.sh [--resume] defaultuser@PHONE_ADDRESS' >&2; exit 2; fi
TARGET=$1
case "$TARGET" in defaultuser@?*) ;; *) printf '%s\n' 'Expected defaultuser@PHONE_ADDRESS' >&2; exit 2 ;; esac
case "$TARGET" in *[!a-zA-Z0-9._@-]*) printf '%s\n' 'Invalid SSH target' >&2; exit 2 ;; esac
if [ "$RESUME" = 0 ] && { [ -e RPMS ] || [ -L RPMS ]; }; then printf '%s\n' 'Existing RPMS directory; use --resume for an inspected build or move it aside deliberately.' >&2; exit 1; fi
SESSION=$(mktemp -d /tmp/odssh.XXXXXXXX)
SOCKET="$SESSION/control"
cleanup() { ssh -S "$SOCKET" -O exit "$TARGET" >/dev/null 2>&1 || true; rm -rf "$SESSION"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
printf '%s\n' 'Connect to phone now (SSH password may be requested).'
ssh -MNf -o ControlMaster=yes -o ControlPath="$SOCKET" -o ControlPersist=no -o ServerAliveInterval=30 -o ServerAliveCountMax=4 "$TARGET"
if [ "$RESUME" = 0 ]; then sh build.sh; fi
RPM=$(python3 tools/select_rpm.py)
if [ "$RESUME" = 1 ] && [ "${OD_SECURITY_SCAN:-1}" = 1 ]; then sh tools/inspect-rpm.sh "$RPM"; fi
LOCAL_SHA_LINE=$(shasum -a 256 "$RPM")
LOCAL_SHA=${LOCAL_SHA_LINE%% *}
[ "${#LOCAL_SHA}" -eq 64 ]
[ -f RPMS/.verified-sha256 ] && [ ! -L RPMS/.verified-sha256 ] && [ "$(cat RPMS/.verified-sha256)" = "$LOCAL_SHA_LINE" ] || { printf '%s\n' 'No matching verified build receipt; refusing transfer.' >&2; exit 1; }
# The unique socket is private. A broken master fails rather than asking for a
# new SSH password after the build. --resume can use a new authenticated master.
ssh -o BatchMode=yes -S "$SOCKET" "$TARGET" 'sh -s' < tools/retire-link-chooser.sh
ssh -o BatchMode=yes -S "$SOCKET" "$TARGET" 'mkdir -p "$HOME/Downloads"'
scp -o BatchMode=yes -o ControlPath="$SOCKET" "$RPM" "$TARGET:Downloads/harbour-deejayfish-1.1.6.rpm"
REMOTE_SHA_LINE=$(ssh -o BatchMode=yes -S "$SOCKET" "$TARGET" 'sha256sum "$HOME/Downloads/harbour-deejayfish-1.1.6.rpm"')
REMOTE_SHA=${REMOTE_SHA_LINE%% *}
[ "$LOCAL_SHA" = "$REMOTE_SHA" ] || { printf '%s\n' 'Transferred RPM checksum mismatch; not installing.' >&2; exit 1; }
ssh -t -o BatchMode=yes -S "$SOCKET" "$TARGET" 'devel-su rpm -Uvh "$HOME/Downloads/harbour-deejayfish-1.1.6.rpm"'

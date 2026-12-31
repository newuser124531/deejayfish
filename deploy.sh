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
SESSION=$(mktemp -d "${TMPDIR:-/tmp}/odssh.XXXXXXXX")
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

copy_rpm() {
    python3 -c '
import subprocess
import sys

try:
    sys.exit(subprocess.run(sys.argv[1:], timeout=45).returncode)
except subprocess.TimeoutExpired:
    sys.exit("Newuser Deejay D: RPM transfer exceeded 45 seconds.")
' scp -o ConnectTimeout=10 -o ServerAliveInterval=5 -o ServerAliveCountMax=2 "$@"
}

# Keep the last complete RPM intact while the new copy is being checked.
staging_prefix="Downloads/.harbour-deejayfish-${SESSION##*.}"
remote_rpm="$staging_prefix-sftp.rpm"
set -- -o BatchMode=yes -S "$SOCKET"
if ! copy_rpm -o BatchMode=yes -o ControlPath="$SOCKET" "$RPM" "$TARGET:$remote_rpm"; then
    printf '%s\n' 'Retrying the copy over a separate SSH connection.'
    remote_rpm="$staging_prefix-scp.rpm"
    set -- -o ControlPath=none -o ConnectTimeout=10
    copy_rpm -O -o ControlPath=none "$RPM" "$TARGET:$remote_rpm"
fi

ssh "$@" "$TARGET" "
    set -e
    staged=\"\$HOME/$remote_rpm\"
    printf '%s  %s\n' '$LOCAL_SHA' \"\$staged\" | sha256sum -c -
    mv -f \"\$staged\" \"\$HOME/Downloads/harbour-deejayfish-1.1.25.rpm\"
" || { printf '%s\n' 'Could not verify and place the transferred RPM.' >&2; exit 1; }
# Recover the local terminal when deploy.sh is called from a pasted heredoc.
if [ ! -t 0 ] && ( : </dev/tty ) 2>/dev/null; then
    exec </dev/tty
fi
# Use an independent terminal channel for developer authentication.
printf '%s\n' 'Opening the install terminal. SSH and developer passwords may both be requested.'
ssh -tt -o ControlPath=none "$TARGET" '
    rpm_file="$HOME/Downloads/harbour-deejayfish-1.1.25.rpm"
    devel-su /bin/sh -c '"'"'
        printf "%s\n" "Newuser Deejay D: developer authentication accepted; starting RPM."
        if rpm -q --qf "%{VERSION}\n" harbour-deejayfish </dev/null | grep -Fxq "1.1.11"; then
            # The incoming package schedules its own cache and chooser refresh.
            printf "%s\n" "Newuser Deejay D: migrating past the 1.1.11 cleanup hook."
            exec rpm -Uvh --nopostun "$1"
        fi
        exec rpm -Uvh "$1"
    '"'"' deejayfish-install "$rpm_file"
'

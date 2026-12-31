#!/bin/sh
# Normal-user, read-only audit. Never read or print the session, URL or logs.
set -eu
name=harbour-deejayfish
fail=0
rpm -q "$name"
if rpm -V "$name"; then echo 'PASS installed RPM verification'; else echo 'FAIL RPM verification (review reported differences)'; fail=1; fi
base=${XDG_DATA_HOME:-$HOME/.local/share}/org.opendeezer.sailfish/OpenDeezer
check_path(){
 p=$1; label=$2
 if [ -L "$p" ]; then echo "FAIL $label is a symbolic link"; fail=1; return; fi
 if [ ! -e "$p" ]; then echo "SKIP $label not present"; return; fi
 if [ "$(stat -c '%u' "$p")" != "$(id -u)" ]; then echo "FAIL $label not owned by current user"; fail=1; return; fi
 mode=$(stat -c '%a' "$p")
 case "$mode" in 600|700) echo "PASS $label private mode $mode";; *) echo "FAIL $label mode $mode (expected 600 or 700)"; fail=1;; esac
}
[ -d "$base" ] || { echo 'FAIL expected application directory missing'; exit 2; }
check_path "$base" 'application directory'
for f in session session-inbox offline-access.json pending-changes.json download-queue.json cache-owner offline.json artists.json recent.json radios.json pinned.json download-exclusions.json library-snapshots.json album-catalogs.json; do check_path "$base/$f" "$f"; done
# Linked-profile records: check paths without printing owner/profile IDs or values.
check_path "$base/active-profile" 'profile selection'
if [ -L "$base/profiles" ]; then
 echo 'FAIL profile storage is a symbolic link'; fail=1
elif [ -d "$base/profiles" ]; then
 check_path "$base/profiles" 'profile storage directory'
 for family in "$base/profiles"/*; do
  [ -e "$family" ] || [ -L "$family" ] || continue
  if [ -L "$family" ] || [ ! -d "$family" ]; then echo 'FAIL invalid Family directory'; fail=1; continue; fi
  check_path "$family" 'Family storage directory'
  for profile in "$family"/*; do
   [ -e "$profile" ] || [ -L "$profile" ] || continue
   if [ -L "$profile" ] || [ ! -d "$profile" ]; then echo 'FAIL invalid linked profile directory'; fail=1; continue; fi
   check_path "$profile" 'linked profile directory'
   for f in settings.ini engine-config offline-access.json pending-changes.json download-queue.json cache-owner offline.json artists.json recent.json radios.json pinned.json download-exclusions.json library-snapshots.json album-catalogs.json; do check_path "$profile/$f" "linked profile $f"; done
   if [ -e "$profile/session" ] || [ -L "$profile/session" ]; then echo 'FAIL duplicate linked credential file'; fail=1; fi
  done
 done
else
 echo 'SKIP linked profile storage not present'
fi
if [ -r /usr/share/harbour-deejayfish/build-provenance/security-scan-status.txt ]; then cat /usr/share/harbour-deejayfish/build-provenance/security-scan-status.txt; else echo 'UNVERIFIED build scan status missing'; fail=1; fi
if [ ! -r /usr/share/harbour-deejayfish/build-provenance/govulncheck-passed.txt ]; then echo 'FAIL audited Go scan receipt missing'; fail=1; fi
# Match the full executable path, not a truncated comm name or pidof option.
# Refuse ambiguous or inaccessible matches; do not select an arbitrary PID.
find_app_pid(){
 found=''
 for link in /proc/[0-9]*/exe; do
  target=$(readlink "$link" 2>/dev/null) || continue
  [ "$target" = /usr/bin/harbour-deejayfish ] || continue
  candidate=${link%/exe}; candidate=${candidate##*/}
  case "$candidate" in ''|*[!0-9]*) continue;; esac
  [ -z "$found" ] || return 1
  found=$candidate
 done
 [ -n "$found" ] || return 1
 printf '%s\n' "$found"
}
pid=$(find_app_pid) || { echo 'UNVERIFIED unique running executable not observable; open Newuser Deejay D with Cast off and repeat'; exit 2; }
printf 'Process security flags (not proof of Sailjail isolation):\n'
if ! awk '/^(NoNewPrivs|Seccomp|CapEff):/{print; n++} END{exit n!=3}' "/proc/$pid/status"; then
 echo 'UNVERIFIED process security flags'; fail=1
fi
if [ -r "/proc/$pid/fd" ] && [ -r /proc/net/tcp ] && [ -r /proc/net/tcp6 ]; then
  inodes=''; readable=0; incomplete=0
  for fd in /proc/"$pid"/fd/*; do
    if ! target=$(readlink "$fd" 2>/dev/null); then incomplete=1; continue; fi
    readable=1
    case "$target" in socket:\[*\]) inode=${target#socket:\[}; inode=${inode%\]}; inodes="$inodes $inode";; esac
  done
  if [ "$readable" = 1 ] && [ "$incomplete" = 0 ] && count=$(awk -v ids="$inodes" 'BEGIN{n=split(ids,a," ");for(i=1;i<=n;i++)if(a[i]!="")s[a[i]]=1} FNR>1&&$4=="0A"&&($10 in s){nlisten++} END{print nlisten+0}' /proc/net/tcp /proc/net/tcp6); then
    if [ "$count" = 0 ]; then echo 'PASS no app-owned TCP listening sockets observed'; else echo "REVIEW $count app-owned TCP listeners observed with Cast off"; fail=1; fi
  else echo 'UNVERIFIED socket ownership incomplete or inaccessible; repeat with Cast off'; fail=1; fi
else echo 'UNVERIFIED socket tables inaccessible'; fail=1; fi
echo 'Scope: package, selected private files, process flags, TCP listeners; no packet capture, vulnerability scan or proof of sandbox isolation.'
exit "$fail"

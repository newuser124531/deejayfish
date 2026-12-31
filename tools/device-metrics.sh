#!/bin/sh
# Read-only normal-user sampling. No credentials, URLs, command lines or logs.
set -eu
seconds=${1:-30}; workload=${2:-unspecified}
case "$seconds" in ''|*[!0-9]*) exit 2;; esac
[ "$seconds" -ge 30 ] && [ "$seconds" -le 3600 ] && [ $((seconds%5)) -eq 0 ] || { echo 'Duration must be 30-3600 seconds, divisible by five.' >&2; exit 2; }
case "$workload" in idle|streaming|offline|cast|download|bluetooth|unspecified) ;; *) exit 2;; esac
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
pid=$(find_app_pid) || { echo 'Open Newuser Deejay D; a unique running executable must be observable' >&2; exit 1; }
hz=$(getconf CLK_TCK)
read_stats(){ awk '{sub(/^.*\) /, ""); print $12+$13, $20}' "/proc/$pid/stat"; }
battery(){ for d in /sys/class/power_supply/*; do if [ -r "$d/type" ] && [ "$(cat "$d/type")" = Battery ]; then for f in capacity status charge_now energy_now current_now voltage_now; do if [ -r "$d/$f" ]; then printf '%s: ' "$f"; cat "$d/$f"; fi; done; break; fi; done; }
set -- $(read_stats); start_ticks=$1; identity=$2; previous=$1
printf 'Workload: %s; sampling for %s seconds. Keep conditions constant.\n' "$workload" "$seconds"
printf 'Battery before:\n'; battery
printf 'seconds,CPU_percent_one_core,RSS_kB,PSS_kB_if_sampled\n'
elapsed=0; peak=0; maxrss=0
while [ "$elapsed" -lt "$seconds" ]; do
 sleep 5; elapsed=$((elapsed+5)); set -- $(read_stats); [ "$#" -eq 2 ] && [ "$2" = "$identity" ] || { echo 'Process restarted; sample invalid' >&2; exit 1; }
 rss=$(awk '/^VmRSS:/ {print $2}' "/proc/$pid/status"); [ -n "$rss" ] || exit 1
 cpu=$(awk -v a="$previous" -v b="$1" -v hz="$hz" 'BEGIN{printf "%.2f",(b-a)*100/(hz*5)}'); previous=$1
 pss=NA
 if [ $((elapsed%30)) -eq 0 ] && [ -r "/proc/$pid/smaps_rollup" ]; then pss=$(awk '/^Pss:/ {print $2; found=1} END{if(!found)print "NA"}' "/proc/$pid/smaps_rollup" 2>/dev/null || echo NA); fi
 printf '%s,%s,%s,%s\n' "$elapsed" "$cpu" "$rss" "$pss"
 peak=$(awk -v a="$peak" -v b="$cpu" 'BEGIN{print (a>b?a:b)}'); [ "$rss" -le "$maxrss" ] || maxrss=$rss
done
awk -v a="$start_ticks" -v b="$previous" -v hz="$hz" -v s="$seconds" 'BEGIN {printf "Average CPU (one core = 100%%): %.2f%%\n",(b-a)*100/(hz*s)}'
printf 'Peak sampled CPU: %s%%; peak sampled RSS: %s kB\n' "$peak" "$maxrss"
printf 'Battery after:\n'; battery

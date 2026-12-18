#!/usr/bin/env bash
# System Health Monitoring Script
# Checks CPU, memory, disk and process count. Prints an ALERT (console + log
# file) when a value goes above its threshold.
# Exit code: 0 = all OK, 1 = at least one alert.
#
# Usage:  ./system_health_monitor.sh
#         CPU_THRESHOLD=70 ./system_health_monitor.sh
#         ./system_health_monitor.sh --watch 30     (repeat every 30 seconds)
set -u

CPU_THRESHOLD="${CPU_THRESHOLD:-80}"
MEM_THRESHOLD="${MEM_THRESHOLD:-80}"
DISK_THRESHOLD="${DISK_THRESHOLD:-80}"
PROC_THRESHOLD="${PROC_THRESHOLD:-300}"
DISK_PATH="${DISK_PATH:-/}"
LOG_FILE="${LOG_FILE:-./system_health.log}"

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') [$1] $2"
  echo "$line"
  echo "$line" >> "$LOG_FILE"
}

# CPU: read /proc/stat twice, 1 second apart, compare busy time vs total time.
cpu_usage() {
  local u1 n1 s1 i1 w1 q1 sq1 st1 u2 n2 s2 i2 w2 q2 sq2 st2
  read -r _ u1 n1 s1 i1 w1 q1 sq1 st1 _ < /proc/stat
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 st2 _ < /proc/stat
  local idle1=$((i1 + w1)) idle2=$((i2 + w2))
  local total1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1 + st1))
  local total2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2 + st2))
  local dt=$((total2 - total1)) di=$((idle2 - idle1))
  [ "$dt" -le 0 ] && { echo 0; return; }
  echo $(( (100 * (dt - di)) / dt ))
}

# Memory: used = total - available
mem_usage() {
  awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {printf "%d", (t-a)*100/t}' /proc/meminfo
}

disk_usage() {
  df -P "$DISK_PATH" | awk 'NR==2 {gsub("%","",$5); print $5}'
}

proc_count() {
  ps -e --no-headers | wc -l
}

check() {
  local name="$1" value="$2" limit="$3" unit="$4"
  if [ "$value" -gt "$limit" ]; then
    log "ALERT" "$name is ${value}${unit} (threshold ${limit}${unit})"
    return 1
  fi
  log "OK" "$name is ${value}${unit} (threshold ${limit}${unit})"
  return 0
}

run_once() {
  local status=0
  check "CPU usage" "$(cpu_usage)" "$CPU_THRESHOLD" "%" || status=1
  check "Memory usage" "$(mem_usage)" "$MEM_THRESHOLD" "%" || status=1
  check "Disk usage (${DISK_PATH})" "$(disk_usage)" "$DISK_THRESHOLD" "%" || status=1
  check "Running processes" "$(proc_count)" "$PROC_THRESHOLD" "" || status=1
  if [ "$status" -ne 0 ]; then
    log "INFO" "Top 5 CPU-hungry processes:"
    ps -eo pid,pcpu,pmem,comm --sort=-pcpu | head -6 | tee -a "$LOG_FILE"
  fi
  return "$status"
}

if [ "${1:-}" = "--watch" ]; then
  interval="${2:-60}"
  while true; do run_once; echo "---"; sleep "$interval"; done
else
  run_once
fi

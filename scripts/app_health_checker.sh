#!/usr/bin/env bash
# Application Health Checker
# Checks one or more URLs and reports UP or DOWN from the HTTP status code.
#   2xx / 3xx            -> UP
#   4xx / 5xx            -> DOWN
#   no answer / timeout  -> DOWN (code 000)
# Exit code: 0 = every URL is UP, 1 = at least one is DOWN.
#
# Usage:  ./app_health_checker.sh https://example.com
#         ./app_health_checker.sh http://localhost:8080 https://example.com/health
#         ./app_health_checker.sh https://wisecow.local --insecure
set -u

TIMEOUT="${TIMEOUT:-5}"
RETRIES="${RETRIES:-1}"
LOG_FILE="${LOG_FILE:-./app_health.log}"

CURL_EXTRA=()
URLS=()
for arg in "$@"; do
  case "$arg" in
    --insecure) CURL_EXTRA+=(--insecure) ;;
    *)          URLS+=("$arg") ;;
  esac
done

if [ "${#URLS[@]}" -eq 0 ]; then
  echo "Usage: $0 <url> [url...] [--insecure]" >&2
  exit 2
fi

log() {
  local line
  line="$(date '+%Y-%m-%d %H:%M:%S') $1"
  echo "$line"
  echo "$line" >> "$LOG_FILE"
}

check_url() {
  local url="$1" code="000" attempt
  for attempt in $(seq 1 "$RETRIES"); do
    code="$(curl "${CURL_EXTRA[@]}" -s -o /dev/null -w '%{http_code}' \
            --max-time "$TIMEOUT" "$url" 2>/dev/null)" || true
    [ -z "$code" ] && code="000"
    case "$code" in 2??|3??) break ;; esac
    [ "$attempt" -lt "$RETRIES" ] && sleep 1
  done

  case "$code" in
    2??|3??) log "UP    $url (HTTP $code)"; return 0 ;;
    000)     log "DOWN  $url (no response within ${TIMEOUT}s)"; return 1 ;;
    *)       log "DOWN  $url (HTTP $code)"; return 1 ;;
  esac
}

overall=0
for url in "${URLS[@]}"; do
  check_url "$url" || overall=1
done
exit "$overall"

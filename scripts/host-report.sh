#!/usr/bin/env bash
# One screen of "is this box healthy": disk, memory, the app services, and
# each app's /healthz from inside the host (no proxy, no CDN in between).
#
#   host-report.sh                 # uses SERVICES and HEALTH below
#   SERVICES="api worker" host-report.sh
set -uo pipefail

SERVICES=${SERVICES:-"app app-worker nginx postgresql redis-server rabbitmq-server"}
# name=url pairs, checked on the loopback interface.
HEALTH=${HEALTH:-"app=http://127.0.0.1:8000/healthz"}

status=0
warn() { printf '  ! %s\n' "$*"; status=1; }

echo "disk"
df -Ph / | awk 'NR==2 {print "  "$5" used of "$2", "$4" free"}'
used=$(df -P / | awk 'NR==2 {gsub("%","",$5); print $5}')
(( used < 85 )) || warn "root disk is ${used}% full"

echo "memory"
free -m | awk '/^Mem:/ {print "  "$7" MB available of "$2" MB"}'
avail=$(free -m | awk '/^Mem:/ {print $7}')
(( avail > 300 )) || warn "under 300 MB available"
swap=$(free -m | awk '/^Swap:/ {print $3}')
(( ${swap:-0} < 512 )) || warn "${swap} MB of swap in use"

echo "services"
for s in $SERVICES; do
  state=$(systemctl is-active "$s" 2>/dev/null || true)
  restarts=$(systemctl show "$s" -p NRestarts --value 2>/dev/null || echo "?")
  printf '  %-20s %-9s restarts=%s\n' "$s" "$state" "$restarts"
  [[ $state == active ]] || warn "$s is $state"
done

echo "health"
for pair in $HEALTH; do
  name=${pair%%=*}; url=${pair#*=}
  code=$(curl -s -o /tmp/health.$$ -w '%{http_code}' --max-time 5 "$url" || echo 000)
  printf '  %-20s %s %s\n' "$name" "$code" "$(head -c 120 /tmp/health.$$ 2>/dev/null)"
  [[ $code == 200 ]] || warn "$name health returned $code"
done
rm -f /tmp/health.$$

exit $status

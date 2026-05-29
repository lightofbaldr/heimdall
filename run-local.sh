#!/usr/bin/env bash
# heimdall — local demo launcher.
# Starts the collector, fires the agent once to populate real host data,
# seeds the audit-inventory research lookup, and prints what to open.
#
#   bash run-local.sh
#   then open  http://localhost:8000/   in your browser.
#   stop with: pkill -f build/heimdall-collector

set -euo pipefail

PORT="${HEIMDALL_PORT:-8000}"
DB="${HEIMDALL_DB:-/tmp/heimdall-local.db}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COLLECTOR="$ROOT/heimdall-collector/build/heimdall-collector"
AGENT="$ROOT/heimdall-agent/build/heimdall-agent"

echo "==> heimdall local demo"

# Build if the binaries are missing.
if [ ! -x "$COLLECTOR" ]; then
  echo "    building collector..."; ( cd "$ROOT/heimdall-collector" && pixi run build >/dev/null )
fi
if [ ! -x "$AGENT" ]; then
  echo "    building agent...";     ( cd "$ROOT/heimdall-agent"     && pixi run build >/dev/null )
fi

# Fresh start.
pkill -f "build/heimdall-collector" 2>/dev/null || true
sleep 1
rm -f "$DB"

echo "==> building Tailwind CSS"
( cd "$ROOT/heimdall-collector" && pixi run css >/dev/null 2>&1 ) && echo "    app.css built" || echo "    (css build skipped)"

echo "==> starting collector on :$PORT (db $DB)"
HEIMDALL_DB="$DB" HEIMDALL_PORT="$PORT" HEIMDALL_STATIC="$ROOT/heimdall-collector/static" \
  nohup "$COLLECTOR" > /tmp/heimdall-collector.log 2>&1 &
sleep 2
if ! pgrep -f "build/heimdall-collector" >/dev/null; then
  echo "!! collector failed to start — log:"; cat /tmp/heimdall-collector.log; exit 1
fi
cat /tmp/heimdall-collector.log

echo "==> firing the agent once (real /proc snapshot of THIS host -> ~300KB report)"
HEIMDALL_COLLECTOR_IP=127.0.0.1 HEIMDALL_COLLECTOR_PORT="$PORT" "$AGENT"

echo "==> seeding audit inventory for the research demo (host-a -> 192.0.2.10)"
sqlite3 "$DB" "INSERT OR REPLACE INTO inv_hosts(host_id,name,primary_ip,role) VALUES('host-a','host-a','192.0.2.10','workstation');" 2>/dev/null \
  && echo "    seeded" || echo "    (sqlite3 CLI not found; skip — dashboard still works)"

echo ""
echo "================================================================"
echo "  heimdall is live."
echo "  Dashboard:   http://localhost:$PORT/"
echo "  Hosts API:   curl -s http://localhost:$PORT/api/hosts"
echo "  Research:    curl -s http://localhost:$PORT/api/host/host-a   # -> {\"ip\":\"192.0.2.10\"} then: ping 192.0.2.10"
echo ""
echo "  Re-run the agent any time to refresh the snapshot:"
echo "    HEIMDALL_COLLECTOR_IP=127.0.0.1 HEIMDALL_COLLECTOR_PORT=$PORT $AGENT"
echo "  Stop the collector:"
echo "    pkill -f build/heimdall-collector"
echo "================================================================"

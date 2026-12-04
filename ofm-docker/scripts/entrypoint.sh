#!/usr/bin/env bash
# Container entrypoint for the Our Free Model standalone server.
#
# Layout inside the container:
#   /app            pinned release source (read-only)
#   /data           OFM_HOME — settings.json (keys), stats, lock file (volume)
#
# The official service binds 127.0.0.1 by design. In bridge-mode Docker we
# publish it through socat (ENABLE_SOCAT=1). The LAN relay (--lan) binds
# 0.0.0.0 itself and needs no forwarder.
set -euo pipefail

DATA_DIR="${OFM_HOME:-/data}"
PORT="${OFM_PORT:-18900}"
LAN_PORT="${LAN_PORT:-18901}"
ENABLE_SOCAT="${ENABLE_SOCAT:-1}"
ENABLE_LAN="${ENABLE_LAN:-1}"
NO_REFRESH="${NO_REFRESH:-0}"

mkdir -p "$DATA_DIR"
# Best-effort: with a bind-mounted host dir the container uid must be able to write.
chmod 777 "$DATA_DIR" 2>/dev/null || true

ARGS=(--data-dir "$DATA_DIR" --port "$PORT")
[[ "$NO_REFRESH" == "1" ]] && ARGS+=(--no-refresh)
[[ "$ENABLE_LAN" == "1" ]] && ARGS+=(--lan --lan-port "$LAN_PORT")

SOCAT_PID=""
NODE_PID=""

cleanup() {
  [[ -n "$NODE_PID" ]] && kill -TERM "$NODE_PID" 2>/dev/null || true
  [[ -n "$SOCAT_PID" ]] && kill -TERM "$SOCAT_PID" 2>/dev/null || true
}
trap cleanup TERM INT

# Republish the loopback-only main listener on all interfaces.
if [[ "$ENABLE_SOCAT" == "1" ]]; then
  socat TCP-LISTEN:"$PORT",fork,reuseaddr,bind=0.0.0.0 TCP:127.0.0.1:"$PORT" &
  SOCAT_PID=$!
  echo "[entrypoint] socat forwarding 0.0.0.0:$PORT -> 127.0.0.1:$PORT"
fi

echo "[entrypoint] starting standalone server (OFM_REF=${OFM_REF:-unknown})"
echo "[entrypoint] data dir: $DATA_DIR | main port: $PORT | lan relay: ${ENABLE_LAN} (port $LAN_PORT)"

node /app/packages/standalone/cli.mjs "${ARGS[@]}" &
NODE_PID=$!

# Wait for node; forward its exit status.
wait "$NODE_PID" || true
cleanup

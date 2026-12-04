#!/usr/bin/env bash
# Container entrypoint for the Our Free Model standalone server.
#
# Port layout inside the container (the service binds loopback only by design):
#   node service : 127.0.0.1:$OFM_INTERNAL_PORT  (management UI + local API)
#   socat         : 0.0.0.0:$OFM_PORT             (publishes the loopback
#                  service so Docker can map the host port to it)
#   LAN relay     : 0.0.0.0:$LAN_PORT             (inference-only, own key)
#
# Node and socat use DIFFERENT ports: socat occupying 0.0.0.0:18900 first
# would make node's bind of 127.0.0.1:18900 fail with EADDRINUSE.
set -euo pipefail

DATA_DIR="${OFM_HOME:-/data}"
HOST_PORT="${OFM_PORT:-18900}"              # published port (socat listen)
INTERNAL_PORT="${OFM_INTERNAL_PORT:-19000}" # node loopback listener
LAN_PORT="${LAN_PORT:-18901}"
ENABLE_SOCAT="${ENABLE_SOCAT:-1}"
ENABLE_LAN="${ENABLE_LAN:-1}"
NO_REFRESH="${NO_REFRESH:-0}"

mkdir -p "$DATA_DIR"
# Best-effort: with a bind-mounted host dir the container uid must be able to write.
chmod 777 "$DATA_DIR" 2>/dev/null || true

ARGS=(--data-dir "$DATA_DIR" --port "$INTERNAL_PORT")
[[ "$NO_REFRESH" == "1" ]] && ARGS+=(--no-refresh)
[[ "$ENABLE_LAN" == "1" ]] && ARGS+=(--lan --lan-port "$LAN_PORT")

SOCAT_PID=""
NODE_PID=""

cleanup() {
  [[ -n "$NODE_PID" ]] && kill -TERM "$NODE_PID" 2>/dev/null || true
  [[ -n "$SOCAT_PID" ]] && kill -TERM "$SOCAT_PID" 2>/dev/null || true
}
trap cleanup TERM INT

# Republish the loopback-only node service on a reachable port.
if [[ "$ENABLE_SOCAT" == "1" ]]; then
  socat TCP-LISTEN:"$HOST_PORT",fork,reuseaddr,bind=0.0.0.0 TCP:127.0.0.1:"$INTERNAL_PORT" &
  SOCAT_PID=$!
  echo "[entrypoint] socat forwarding 0.0.0.0:$HOST_PORT -> 127.0.0.1:$INTERNAL_PORT"
fi

echo "[entrypoint] starting standalone server (OFM_REF=${OFM_REF:-unknown})"
echo "[entrypoint] data dir: $DATA_DIR | node: 127.0.0.1:$INTERNAL_PORT | lan relay: ${ENABLE_LAN} (port $LAN_PORT)"

node /app/packages/standalone/cli.mjs "${ARGS[@]}" &
NODE_PID=$!

# Wait for node; forward its exit status.
wait "$NODE_PID" || true
cleanup

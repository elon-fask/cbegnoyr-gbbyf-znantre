#!/usr/bin/env bash
# Recovery: stop -> fix ./data permissions/lock from inside the container -> start.
# Use when the container restart-loops on service.lock or permission errors.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "[reset] stopping..."
docker compose down || true

mkdir -p data

echo "[reset] fixing /data ownership and clearing stale lock (root inside container)..."
docker compose run --rm --user root --entrypoint sh ofm -c '
  chmod -R u+rwX /data 2>/dev/null || true
  chmod 700 /data
  rm -f /data/service.lock
  echo "[reset] lock removed, /data writable"
' || true

echo "[reset] rebuilding and starting..."
docker compose up -d --build

sleep 6
echo
docker compose ps || true
echo
docker compose logs --tail=30 ofm || true

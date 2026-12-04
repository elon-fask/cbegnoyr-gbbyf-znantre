#!/usr/bin/env bash
# Full recovery from a restart loop / stale lock:
#   stop containers -> clear stale lock -> fix permissions -> rebuild -> start
# Usage: ./scripts/reset.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

echo "[reset] stopping containers..."
docker compose down

echo "[reset] clearing stale lock and fixing data dir permissions..."
rm -f ./data/service.lock
mkdir -p ./data
chmod -R 777 ./data

echo "[reset] rebuilding image (picks up entrypoint changes) and starting..."
docker compose up -d --build

sleep 6
echo
docker compose ps
echo
echo "[reset] last log lines:"
docker compose logs --tail=30 ofm

#!/usr/bin/env bash
# Container twin of start-our-free-model.sh.
#
# Native action          This script
# --------------------   --------------------------------
# (run launcher)         ./scripts/ofm.sh
# --stop                 ./scripts/ofm.sh --stop
# --status               ./scripts/ofm.sh --status
# --show-key             ./scripts/ofm.sh --show-key
# --show-login           ./scripts/ofm.sh --show-login
# --reset-key            ./scripts/ofm.sh --reset-key
# --port <n>             ./scripts/ofm.sh --port <n>
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

[[ -f .env ]] || cp .env.example .env
set -a; # shellcheck disable=SC1091
source .env; set +a

usage() {
  cat <<'EOF'
Usage: ./scripts/ofm.sh [action]
  (no action)       build (first run) and start the service
  --stop            stop the container (data kept)
  --status          container state, key presence, models endpoint
  --show-key        print the local API forwardKey (Bearer token)
  --show-login      print the one-time management UI login URL
  --reset-key       back up settings.json; regenerate keys on next start
  --port <n>        set OFM_PORT in .env and restart
  --logs            follow container logs
  --help            this help
EOF
}

action=start
port=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --stop)     action=stop; shift ;;
    --status)   action=status; shift ;;
    --show-key) action=key; shift ;;
    --show-login) action=login; shift ;;
    --reset-key) action=resetkey; shift ;;
    --logs)     action=logs; shift ;;
    --port)     port="${2:?--port needs a value}"; shift 2 ;;
    -h|--help)  usage; exit 0 ;;
    *) echo "Unknown option: $1"; usage; exit 1 ;;
  esac
done

if [[ -n "$port" ]]; then
  if grep -q '^OFM_PORT=' .env; then
    sed -i "s/^OFM_PORT=.*/OFM_PORT=$port/"
  else
    echo "OFM_PORT=$port" >> .env
  fi
  action=restart
fi

read_key() {
  docker compose exec -T ofm node -e \
    'const fs=require("fs");try{const s=JSON.parse(fs.readFileSync("/data/settings.json","utf8"));process.stdout.write(s.forwardKey||"")}catch(e){}' \
    2>/dev/null || true
}

case "$action" in
start)
  docker compose up -d --build
  sleep 5
  docker compose ps
  echo
  echo "API:  http://localhost:${OFM_PORT:-18900}/v1  (Bearer: \$(./scripts/ofm.sh --show-key))"
  echo "UI:   ./scripts/ofm.sh --show-login"
  ;;
restart)
  docker compose up -d --build --force-recreate
  echo "OFM_PORT=${OFM_PORT:-18900}"
  ;;
stop)
  docker compose stop
  echo "stopped; data kept in ./data"
  ;;
status)
  docker compose ps
  key="$(read_key || true)"
  if [[ -n "$key" ]]; then
    echo "forwardKey present: …${key: -8}"
    code="$(curl -s -o /tmp/ofm-launcher-models.json -w '%{http_code}' -m 5 \
      -H "Authorization: Bearer $key" \
      "http://localhost:${OFM_PORT:-18900}/v1/models" || true)"
    echo "GET /v1/models -> HTTP ${code:-unreachable}"
  else
    echo "forwardKey not ready yet — check: ./scripts/ofm.sh --logs"
  fi
  ;;
key)
  key="$(read_key)"
  if [[ -n "$key" ]]; then printf '%s\n' "$key"; else
    echo "no forwardKey yet — start the service first: ./scripts/ofm.sh" >&2; exit 1
  fi
  ;;
login)
  token="$(docker compose logs --no-color ofm 2>&1 \
    | sed -n 's#.*#login=\([^ ]*\).*#\1#p' | tail -n1)"
  if [[ -n "$token" ]]; then
    echo "http://localhost:${OFM_PORT:-18900}/#login=$token"
    echo "(one-time link, valid ~10 minutes; restart the container to mint a new one)"
  else
    echo "no login token in logs yet — check: ./scripts/ofm.sh --logs" >&2; exit 1
  fi
  ;;
resetkey)
  docker compose stop
  mkdir -p data
  if [[ -f data/settings.json ]]; then
    mv data/settings.json "data/settings.json.bak.$(date +%Y%m%d-%H%M%S)"
    echo "settings.json backed up; forwardKey/managementKey regenerate on next start"
  fi
  rm -f data/.api_key
  docker compose up -d --build
  ;;
logs)
  docker compose logs -f ofm
  ;;
esac

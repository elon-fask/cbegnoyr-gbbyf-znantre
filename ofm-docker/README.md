# Our Free Model — Docker (standalone server)

Docker setup for **[Ebony-Vinyl/dsh-our-free-model](https://github.com/Ebony-Vinyl/dsh-our-free-model)**
(v`2.9.2`, MIT). It runs the project's official **standalone local server**
(`node packages/standalone/cli.mjs`, a.k.a. `npm run start:standalone`) in a
container and exposes:

- a web **management UI** with the model picker, settings, usage dashboard;
- an **OpenAI-compatible API** at `/v1` (`/v1/models`, `/v1/chat/completions`, `/v1/responses`);
- a free model lane (anonymous OpenCode gateway + Kilo free pool) that needs
  **no login, no account, no API key**;
- optional **LAN relay** so other machines can call the models over the network.

## Plugin mode vs standalone mode — read this first

The upstream repository is a **plugin for dsh (DeepSeek Harness)**, which is an
Electron desktop app / desktop CLI host. The plugin (`dsh plugin add …`)
cannot run inside Docker on its own: it needs the dsh host process and its
GUI plugin manager.

What *can* be containerized officially is the **standalone server** shipped in
the same repository: it bundles the same free lanes, account channels,
aggregate providers and the local gateway, and does not read any plugin data.
This project packages that mode. If you specifically need the dsh desktop app,
install the Windows/macOS release from the upstream [Releases page](https://github.com/Ebony-Vinyl/dsh-our-free-model/releases/latest)
on a desktop machine instead.

## Requirements

- Docker Engine 24+ and the Docker Compose plugin (`docker compose version`)
- Outbound network access (the free lanes call upstream model gateways)

## Quick start

```bash
cd ofm-docker
docker compose up -d --build      # first build downloads the pinned release tarball
docker compose logs -f ofm        # watch boot; the management link is printed here
```

Open the **management link** shown in the logs. It looks like
`http://127.0.0.1:18900/<bootstrap-fragment>` — replace the host with
`http://localhost:18900/...` because port 18900 is published to your machine.
The bootstrap link expires after 10 minutes; if it does, log in with the
`forwardKey` from `./scripts/get-key.sh` (the management login page accepts it).

### Keys

```bash
./scripts/get-key.sh
# local API  : forwardKey       -> http://localhost:18900/v1  (Bearer)
# LAN relay  : standaloneLanKey -> http://<host-ip>:18901/v1 (Bearer)
```

### Call the API

```bash
KEY="$(docker compose exec -T ofm node -e '
const s=JSON.parse(require("fs").readFileSync("/data/settings.json","utf8"));
process.stdout.write(s.forwardKey)')"

# list available models
curl http://localhost:18900/v1/models -H "Authorization: Bearer $KEY"

# chat completion
curl http://localhost:18900/v1/chat/completions \
  -H "Authorization: Bearer $KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "kimi-k3",
    "messages": [{"role": "user", "content": "Say hello in one sentence."}]
  }'
```

`./scripts/test-api.sh` runs the model-list smoke test automatically.

## Ports

| Port | Binding inside container | Purpose |
|------|--------------------------|---------|
| `18900` | `127.0.0.1`, republished by `socat` on `0.0.0.0` | Management UI + local OpenAI-compatible API (`forwardKey`) |
| `18901` | `0.0.0.0` (LAN relay, when `ENABLE_LAN=1`) | Inference-only API on the LAN (`standaloneLanKey`); management UI is never exposed here |

The main service **binds loopback by design** (the upstream code refuses any
non-loopback host). `socat` in the entrypoint republishes it for bridge-mode
port publishing. On a Linux host you can alternatively use host networking
(`network_mode: host` in `docker-compose.yml`) and remove the socat layer.

## Configuration (environment variables)

| Variable | Default | Meaning |
|----------|---------|---------|
| `OFM_REF` | `v2.9.2` | Upstream git tag built into the image (build-time arg) |
| `OFM_PORT` | `18900` | Main service port (management UI + local API) |
| `ENABLE_SOCAT` | `1` | Republish the loopback service on `0.0.0.0` for Docker ports |
| `ENABLE_LAN` | `1` | Enable the `0.0.0.0` inference relay |
| `LAN_PORT` | `18901` | LAN relay port |
| `NO_REFRESH` | `0` | `1` skips startup/periodic model-list refresh; manual refresh still works |

A `.env` file at the project root overrides Compose variables (see `.env.example`).

## Data persistence

All state lives in the Docker volume `ofm_data` mounted at `/data`
(`OFM_HOME`): `settings.json` (API keys, channel tokens), usage stats,
the service lock and cached model lists. Keys survive container rebuilds.

```bash
docker compose logs -f ofm     # follow logs
docker compose restart ofm     # restart
docker compose down            # stop, keep data
docker compose down -v         # stop AND delete all data/keys
```

## Upgrade

```bash
OFM_REF=v2.9.3 docker compose up -d --build
```

Check the upstream [Releases](https://github.com/Ebony-Vinyl/dsh-our-free-model/releases)
page for the latest stable tag (tags ending in `-macos-unofficial` are community
desktop builds, not server releases).

## Security and limitations (from upstream docs)

- **Free ≠ unlimited or private.** The anonymous lanes are rate-limited and
  return HTTP 429 under heavy use; the Kilo free pool states prompts may be
  logged upstream for service improvement. **Do not send passwords, keys,
  personal data or commercial secrets through the free lanes** — use your own
  paid provider key in the aggregate channels for sensitive work.
- The local API requires a Bearer key; unauthenticated requests are rejected.
  The LAN relay uses a separate key and only allows the inference paths.
- The management UI itself stays loopback-only; the LAN relay serves inference
  only, never the management endpoints.
- Models come from third-party upstream gateways the author does not control;
  availability and model names can change without notice.
- Upstream license: MIT for the plugin code; bundled third-party components
  keep their own terms (see the release `LICENSE` files).

## Layout

```
ofm-docker/
├── Dockerfile             # node:22-slim + pinned upstream release tarball
├── docker-compose.yml     # service, ports, volume, healthcheck
├── .env.example           # optional overrides
├── .dockerignore
└── scripts/
    ├── entrypoint.sh      # starts node CLI + optional socat forwarder
    ├── get-key.sh         # prints forwardKey / standaloneLanKey from the volume
    └── test-api.sh        # GET /v1/models smoke test with the local key
```

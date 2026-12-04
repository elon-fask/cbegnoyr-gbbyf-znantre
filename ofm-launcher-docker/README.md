# OFM Launcher — Docker twin of `start-our-free-model.sh`

Containerizes the native launcher you uploaded: same upstream repo, same
`npm install`, same `node packages/standalone/cli.mjs` server, same keys and
management UI — no manual Node install, no host-side clone, everything in
Docker with data persisted under `./data` (put the project on `/goinfre/$USER`
when the home partition is full).

## What runs inside the container

| Native launcher step | Container equivalent |
|---|---|
| Install Node v22 under `$GOINFRE/node` | `node:22-bookworm-slim` base image |
| `git clone …/dsh-our-free-model.git` → `$GOINFRE/projects/...` | `git clone` at image build (`GIT_REF` arg, default `main`) |
| `npm install` | `npm install` at image build |
| `OFM_HOME=$GOINFRE/our-free-model-data` | bind mount `./data:/data`, `OFM_HOME=/data` |
| `exec node packages/standalone/cli.mjs` | `docker/entrypoint.sh` runs the same command |
| `--show-key` / `--show-login` / `--status` / `--stop` / `--reset-key` | `scripts/ofm.sh` subcommands |

The image clones the **full repository**: `packages/standalone` (the server),
`packages/plugin-sdk`, `packages/desktop`, `packages/market-service`, and the
shared `src/` engine/lane code. The standalone server reuses that same engine,
so the models and behavior match the dsh plugin.

### About "dsh in a container" — one honest boundary

The dsh desktop host (Electron/Cordis, `@deepseek-ai/*` peer packages, GUI)
needs a graphical desktop and **cannot run headless in this container**. What
the container provides:

- the standalone server with the same free lanes, account channels and local
  OpenAI gateway;
- the management web UI (`webUi: true`) and the OpenAI-compatible API;
- the complete source tree, so the dsh plugin artifact can be built inside the
  image and copied to a desktop dsh host:

```bash
docker compose run --rm --entrypoint sh ofm -c 'npm run pack:scoped'
```

## Requirements

- Docker Engine + Compose plugin
- Free ports `18900` (local API + UI) and `18901` (LAN relay, optional)

## Quick start

```bash
cd /goinfre/$USER
unzip ofm-launcher-docker.zip
cd ofm-launcher-docker

./scripts/ofm.sh                 # build (first run) + start
./scripts/ofm.sh --show-key      # local API Bearer key (forwardKey)
./scripts/ofm.sh --show-login   # one-time management UI link
```

Then:

- Management UI: open the `--show-login` URL (one-time, ~10 minutes).
- API: `http://localhost:18900/v1` with `Authorization: Bearer <forwardKey>`.
- LAN relay: `http://<host-LAN-IP>:18901/v1` with the separate `standaloneLanKey`
  shown in the management UI.

## Commands

```bash
./scripts/ofm.sh                 # start (builds image on first run)
./scripts/ofm.sh --stop          # stop; data kept in ./data
./scripts/ofm.sh --status        # state + key + /v1/models reachability
./scripts/ofm.sh --show-key      # print forwardKey
./scripts/ofm.sh --show-login     # print one-time UI login URL
./scripts/ofm.sh --reset-key      # back up settings.json, regenerate keys
./scripts/ofm.sh --port 19000    # change host port and restart
./scripts/ofm.sh --logs           # follow logs
./scripts/reset.sh               # recovery from lock/permission loops
```

## Configuration (`.env`)

| Variable | Default | Purpose |
|---|---|---|
| `OFM_PORT` | `18900` | Host port for local API + UI |
| `LAN_PORT` | `18901` | Host port for the inference-only LAN relay |
| `GIT_REF` | `main` | Tag/branch built into the image (pin e.g. `v2.9.2`) |
| `REPO_URL` | upstream | Upstream clone URL |
| `ENABLE_LAN` | `1` | Start the `--lan` relay on 18901 |
| `NO_REFRESH` | `0` | `1` skips startup/scheduled catalog refresh |

Rebuild after changing `GIT_REF`: `./scripts/ofm.sh` (it runs `up --build`).

## Keys (stored in `./data/settings.json`)

- `forwardKey` — local API + management UI Bearer token (`--show-key`).
- `managementKey` — management UI secret; the boot log prints a one-time
  `#login=<token>` link (`--show-login`). Restart to mint a fresh link.
- `standaloneLanKey` — separate key for the LAN relay; view it in the UI.

## Troubleshooting

- **Restart loop / `service.lock` / EEXIST** → `./scripts/reset.sh`
  (stops, clears the stale lock and fixes `./data` permissions from inside the
  container, rebuilds, starts).
- **`chmod: Operation not permitted` on `./data` from the host** → files are
  owned by the container uid; use `reset.sh`, not host-side `chmod`.
- **Port already in use** → `./scripts/ofm.sh --port <free-port>`.
- **Login link expired** → links are one-time (~10 min); rerun `--show-login`
  after a restart, or sign in through the management UI with the keys above.
- **429 on free lanes** → rate-limited; space out requests and reuse one model.

## Layout

```
ofm-launcher-docker/
├── Dockerfile               # node:22 + clone + npm install + entrypoint
├── docker-compose.yml
├── .env.example
├── docker/entrypoint.sh     # socat publish + node cli.mjs (trap-aware)
├── scripts/
│   ├── ofm.sh               # launcher twin (all native actions)
│   └── reset.sh             # lock/permission recovery
└── data/                    # settings.json, stats, channels (bind mount)
```

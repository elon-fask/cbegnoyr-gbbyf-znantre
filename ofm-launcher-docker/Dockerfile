# Faithful containerization of start-our-free-model.sh:
# Node 22 + git clone + npm install + `node packages/standalone/cli.mjs`,
# with the full dsh-our-free-model repo (plugin-sdk, desktop, market-service,
# adapter sources) present in the image.

FROM node:22-bookworm-slim

ARG REPO_URL=https://github.com/Ebony-Vinyl/dsh-our-free-model.git
ARG GIT_REF=main

ENV DEBIAN_FRONTEND=noninteractive \
    OFM_HOME=/data \
    NODE_ENV=production

# git: clone at build ; curl: healthcheck ; socat: publish the loopback-only
# server on 0.0.0.0 inside the container (the service hard-binds 127.0.0.1).
RUN apt-get update \
 && apt-get install -y --no-install-recommends git ca-certificates curl socat \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Mirror the native script: clone the repo, then npm install.
RUN git clone --depth 1 --branch "${GIT_REF}" "${REPO_URL}" . \
 && npm install \
 && (npm run build:standalone-ui || true) \
 && (npm run pack:scoped || true)

# Container-side entrypoint replaces the native launcher's launch step.
COPY docker/entrypoint.sh /app/docker/entrypoint.sh
RUN chmod +x /app/docker/entrypoint.sh \
 && mkdir -p /data \
 && chown -R node:node /app /data

USER node

EXPOSE 18900 18901

ENTRYPOINT ["/app/docker/entrypoint.sh"]

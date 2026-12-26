#!/usr/bin/env bash
set -euo pipefail

CONFIG_PATH="/data/options.json"

REDIS_URL="$(jq -r '.redis_url' "$CONFIG_PATH")"
PUBLIC_DIR="$(jq -r '.public_dir' "$CONFIG_PATH")"
DOCKER_HOST_OPT="$(jq -r '.docker_host // empty' "$CONFIG_PATH")"
UVICORN_HOST="$(jq -r '.uvicorn_host' "$CONFIG_PATH")"
UVICORN_PORT="$(jq -r '.uvicorn_port' "$CONFIG_PATH")"

mkdir -p "$PUBLIC_DIR" /data/redis /data/containers

# Point Podman storage at persistent /data so image caches survive restarts
export CONTAINERS_STORAGE_CONF=/tmp/storage.conf
cat > "$CONTAINERS_STORAGE_CONF" <<EOF
[storage]
driver = "overlay"
graphroot = "/data/containers/storage"
runroot = "/tmp/containers-run"
EOF

# Start local Redis if pointing to loopback
if [[ "$REDIS_URL" == "redis://127.0.0.1"* || "$REDIS_URL" == "redis://localhost"* ]]; then
  redis-server --dir /data/redis --appendonly yes --daemonize yes
fi

# Start Podman API socket for asu/build.py
rm -f /var/podman.sock
podman system service --time=0 unix:///var/podman.sock &
PODMAN_PID=$!

# Wait briefly for socket creation
for _ in $(seq 1 20); do
  [[ -S /var/podman.sock ]] && break
  sleep 0.25
done

# Ensure the Podman network expected by asu/build.py exists
if ! podman network exists asu-build >/dev/null 2>&1; then
  podman network create asu-build
fi

export REDIS_URL
export ASU_PUBLIC_DIR="$PUBLIC_DIR"
export CONTAINER_HOST="unix:///var/podman.sock"
if [[ -n "$DOCKER_HOST_OPT" ]]; then
  export DOCKER_HOST="$DOCKER_HOST_OPT"
fi

# Start ASU worker in background
uv run --no-sync rq worker -u "$REDIS_URL" &
WORKER_PID=$!

cleanup() {
  kill "$WORKER_PID" "$PODMAN_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Start ASU API server in foreground
exec uv run --no-sync uvicorn --host "$UVICORN_HOST" --port "$UVICORN_PORT" asu.main:app

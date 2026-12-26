#!/usr/bin/env bash
set -euo pipefail

CONFIG_PATH="/data/options.json"

REDIS_URL="$(jq -r '.redis_url' "$CONFIG_PATH")"
PUBLIC_DIR="$(jq -r '.public_dir' "$CONFIG_PATH")"
DOCKER_HOST_OPT="$(jq -r '.docker_host // empty' "$CONFIG_PATH")"
UVICORN_HOST="$(jq -r '.uvicorn_host' "$CONFIG_PATH")"
UVICORN_PORT="$(jq -r '.uvicorn_port' "$CONFIG_PATH")"

mkdir -p "$PUBLIC_DIR" /data/redis

# Start local Redis if pointing to loopback
if [[ "$REDIS_URL" == "redis://127.0.0.1"* || "$REDIS_URL" == "redis://localhost"* ]]; then
  redis-server --dir /data/redis --appendonly yes --daemonize yes
fi

export REDIS_URL
export ASU_PUBLIC_DIR="$PUBLIC_DIR"
if [[ -n "$DOCKER_HOST_OPT" ]]; then
  export DOCKER_HOST="$DOCKER_HOST_OPT"
fi

# Start ASU worker in background
uv run rq worker -u "$REDIS_URL" &
WORKER_PID=$!

cleanup() {
  kill "$WORKER_PID" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

# Start ASU API server in foreground
exec uv run uvicorn --host "$UVICORN_HOST" --port "$UVICORN_PORT" asu.main:app

#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PORT=18787
MARKER="isolated-pglite"
BASE="http://127.0.0.1:${PORT}/v1"
DERIVED="${DETOUR_DERIVED_DATA:-/tmp/detour-ios-derived}"
DESTINATION="${DETOUR_SIM_DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"
TSX="$ROOT/server/node_modules/.bin/tsx"

if [[ -n "${DATABASE_URL:-}" ]]; then
  echo "Isolated smoke refuses DATABASE_URL." >&2
  exit 1
fi

if [[ ! -x "$TSX" ]]; then
  echo "Install server dependencies first: cd server && npm ci" >&2
  exit 1
fi

if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "Port ${PORT} is already in use. Stop that process before isolated smoke." >&2
  exit 1
fi

SMOKE_PID=""
SMOKE_LISTEN_PID=""

port_listener_pids() {
  lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t 2>/dev/null || true
}

kill_tree() {
  local pid="$1"
  local child
  [[ -n "$pid" ]] || return 0
  for child in $(pgrep -P "$pid" 2>/dev/null || true); do
    kill_tree "$child"
  done
  if kill -0 "$pid" >/dev/null 2>&1; then
    kill "$pid" >/dev/null 2>&1 || true
  fi
}

wait_until_stopped() {
  local pid="$1"
  local _
  [[ -n "$pid" ]] || return 0
  for _ in $(seq 1 50); do
    if ! kill -0 "$pid" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done
  kill -9 "$pid" >/dev/null 2>&1 || true
}

wait_port_free() {
  local _
  for _ in $(seq 1 50); do
    if [[ -z "$(port_listener_pids)" ]]; then
      return 0
    fi
    sleep 0.1
  done
  echo "Port ${PORT} is still in use after stopping isolated smoke." >&2
  return 1
}

stop_smoke() {
  if [[ -n "$SMOKE_PID" ]]; then
    kill_tree "$SMOKE_PID"
    wait_until_stopped "$SMOKE_PID"
    wait "$SMOKE_PID" >/dev/null 2>&1 || true
  fi
  if [[ -n "$SMOKE_LISTEN_PID" ]]; then
    kill_tree "$SMOKE_LISTEN_PID"
    wait_until_stopped "$SMOKE_LISTEN_PID"
  fi
  SMOKE_PID=""
  SMOKE_LISTEN_PID=""
  wait_port_free
}

cleanup() {
  local status=$?
  stop_smoke || true
  if [[ -n "$(port_listener_pids)" ]]; then
    echo "Isolated smoke left a listener on ${PORT}." >&2
    status=1
  fi
  exit "$status"
}
trap cleanup EXIT

start_smoke() {
  (
    cd "$ROOT/server"
    unset DATABASE_URL
    export DETOUR_MODE=test
    exec "$TSX" src/smoke-server.ts
  ) &
  SMOKE_PID=$!
  for _ in $(seq 1 50); do
    if curl -fsS -D - -o /dev/null "$BASE/health" 2>/dev/null | grep -qi "x-detour-smoke: ${MARKER}"; then
      SMOKE_LISTEN_PID="$(port_listener_pids | awk 'NR==1 { print; exit }')"
      if [[ -z "$SMOKE_LISTEN_PID" ]]; then
        echo "Isolated smoke server became ready without a recorded listener." >&2
        exit 1
      fi
      return 0
    fi
    if ! kill -0 "$SMOKE_PID" >/dev/null 2>&1; then
      echo "Isolated smoke server exited before becoming ready on ${BASE}." >&2
      exit 1
    fi
    sleep 0.2
  done
  echo "Isolated smoke server did not become ready on ${BASE}." >&2
  exit 1
}

start_smoke

cd "$ROOT/ios"
xcodegen generate
xcodebuild -project Detour.xcodeproj -scheme Detour \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:DetourTests/LiveAPISmokeTests \
  test

stop_smoke
start_smoke

xcodebuild -project Detour.xcodeproj -scheme Detour \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:DetourUITests/OnboardingFlowUITests \
  test

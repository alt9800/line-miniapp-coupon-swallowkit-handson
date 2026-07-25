#!/usr/bin/env bash
set -euo pipefail

readonly container_name="swallowkit-cosmos-emulator"
readonly image_name="mcr.microsoft.com/cosmosdb/linux/azure-cosmos-emulator:vnext-latest"
readonly pull_attempts="${COSMOS_EMULATOR_PULL_ATTEMPTS:-5}"
readonly optional_start="${COSMOS_EMULATOR_OPTIONAL:-0}"

fail_startup() {
  local message="$1"

  echo "[cosmos-emulator] ${message}" >&2
  if [[ "${optional_start}" == "1" ]]; then
    echo "[cosmos-emulator] Codespaces will continue without the emulator." >&2
    echo "[cosmos-emulator] Retry after the Codespace opens:" >&2
    echo "[cosmos-emulator]   bash .devcontainer/scripts/start-cosmos-emulator.sh" >&2
    exit 0
  fi

  exit 1
}

# The container runtime is an implementation detail used only by Cosmos DB Emulator vNext.
echo "[cosmos-emulator] Preparing the emulator runtime..."
for attempt in $(seq 1 30); do
  if docker info >/dev/null 2>&1; then
    break
  fi

  if [[ "${attempt}" -eq 30 ]]; then
    fail_startup "The emulator runtime did not become ready."
  fi

  sleep 2
done

# Pull explicitly so transient registry or TLS errors can be retried. `docker run`
# otherwise performs only one implicit pull and makes postStartCommand fail.
if ! docker image inspect "${image_name}" >/dev/null 2>&1; then
  for attempt in $(seq 1 "${pull_attempts}"); do
    echo "[cosmos-emulator] Pulling the emulator image (attempt ${attempt}/${pull_attempts})..."
    if docker pull "${image_name}"; then
      break
    fi

    if [[ "${attempt}" -eq "${pull_attempts}" ]]; then
      fail_startup "Could not pull the emulator image after ${pull_attempts} attempts."
    fi

    wait_seconds=$((attempt * 5))
    echo "[cosmos-emulator] Pull failed. Retrying in ${wait_seconds} seconds..." >&2
    sleep "${wait_seconds}"
  done
else
  echo "[cosmos-emulator] Emulator image is already available."
fi

if docker ps --format '{{.Names}}' | grep --fixed-strings --line-regexp --quiet "${container_name}"; then
  echo "[cosmos-emulator] ${container_name} is already running."
elif docker ps --all --format '{{.Names}}' | grep --fixed-strings --line-regexp --quiet "${container_name}"; then
  echo "[cosmos-emulator] Starting the existing container..."
  if ! docker start "${container_name}" >/dev/null; then
    fail_startup "Could not start the existing emulator container."
  fi
else
  echo "[cosmos-emulator] Creating the Cosmos DB Emulator vNext container..."
  if ! docker run \
      --detach \
      --name "${container_name}" \
      --publish 8081:8081 \
      --publish 8080:8080 \
      --publish 1234:1234 \
      --restart unless-stopped \
      --pull never \
      "${image_name}" >/dev/null; then
    fail_startup "Could not create the emulator container."
  fi
fi

if docker port "${container_name}" 8080/tcp >/dev/null 2>&1; then
  readiness_url="http://localhost:8080/ready"
else
  # Containers created by an older version of this script did not publish the
  # health-probe port. Keep them usable until the Codespace is rebuilt.
  readiness_url="http://localhost:8081"
fi

echo "[cosmos-emulator] Waiting for readiness on ${readiness_url}..."
for attempt in $(seq 1 60); do
  if curl --fail --silent --max-time 2 --output /dev/null "${readiness_url}"; then
    echo "[cosmos-emulator] Ready. Gateway: http://localhost:8081"
    echo "[cosmos-emulator] Data Explorer: http://localhost:1234"
    exit 0
  fi

  if ! docker ps --format '{{.Names}}' | grep --fixed-strings --line-regexp --quiet "${container_name}"; then
    docker logs --tail 100 "${container_name}" >&2 || true
    fail_startup "The container stopped unexpectedly."
  fi

  sleep 2
done

docker logs --tail 100 "${container_name}" >&2 || true
fail_startup "Timed out while waiting for the gateway."

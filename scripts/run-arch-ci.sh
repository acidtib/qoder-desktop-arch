#!/usr/bin/env bash
# Build and validate the package in a clean Arch Linux container.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${CONTAINER_ENGINE:-}" ]]; then
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    CONTAINER_ENGINE=docker
  elif command -v podman >/dev/null 2>&1; then
    CONTAINER_ENGINE=podman
  else
    echo "error: docker or podman is required" >&2
    exit 1
  fi
fi

engine_args=()
if [[ "$CONTAINER_ENGINE" == podman && "$(id -u)" -ne 0 ]]; then
  engine_args+=(--userns=keep-id --user 0:0)
fi

echo "==> Using ${CONTAINER_ENGINE} with archlinux:base-devel"
"$CONTAINER_ENGINE" run --rm \
  "${engine_args[@]}" \
  --volume "$PWD:/repo" \
  --workdir /repo \
  --env HOST_UID="$(id -u)" \
  --env HOST_GID="$(id -g)" \
  archlinux:base-devel \
  bash /repo/scripts/ci-in-container.sh

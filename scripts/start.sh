#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required but was not found in PATH." >&2
  exit 1
fi

if ! docker compose version >/dev/null 2>&1; then
  echo "docker compose v2 is required." >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required for the Ollama preflight check." >&2
  exit 1
fi

if ! curl --fail --silent http://127.0.0.1:11434/api/tags >/dev/null; then
  echo "Ollama is not reachable on http://127.0.0.1:11434. Start Ollama on the host before bringing the stack up." >&2
  exit 1
fi

docker compose up -d

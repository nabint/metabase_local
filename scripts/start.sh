#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${ROOT_DIR}"

ENV_FILE="${ROOT_DIR}/.env"

read_env_var() {
  local key="$1"
  local default_value="$2"
  local value=""

  if [[ -f "${ENV_FILE}" ]]; then
    value="$(grep -E "^${key}=" "${ENV_FILE}" | tail -n 1 | cut -d= -f2- || true)"
  fi

  if [[ -n "${value}" ]]; then
    printf '%s' "${value}"
  else
    printf '%s' "${default_value}"
  fi
}

OLLAMA_HOST_API_BASE="${OLLAMA_HOST_API_BASE:-$(read_env_var OLLAMA_HOST_API_BASE "http://127.0.0.1:11434")}"
OLLAMA_MODEL="${OLLAMA_MODEL:-$(read_env_var OLLAMA_MODEL "qwen2.5-coder:14b")}"

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is required but was not found in PATH." >&2
  exit 1
fi

if ! docker info >/dev/null 2>&1; then
  echo "docker is installed but the daemon is not running." >&2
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

OLLAMA_TAGS_JSON="$(curl --fail --silent "${OLLAMA_HOST_API_BASE}/api/tags" || true)"
if [[ -z "${OLLAMA_TAGS_JSON}" ]]; then
  echo "Ollama is not reachable on ${OLLAMA_HOST_API_BASE}. Start Ollama on the host before bringing the stack up." >&2
  exit 1
fi

if ! grep -F "\"name\":\"${OLLAMA_MODEL}\"" >/dev/null <<<"$(printf '%s' "${OLLAMA_TAGS_JSON}" | tr -d '[:space:]')"; then
  echo "The Ollama model ${OLLAMA_MODEL} is not installed on the host. Pull it first with: ollama pull ${OLLAMA_MODEL}" >&2
  exit 1
fi

docker compose up -d

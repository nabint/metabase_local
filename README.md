# Metabase Local AI

Self-hosted Metabase wired to a LiteLLM proxy that accepts Anthropic-style requests and serves them from a local Ollama `qwen2.5-coder:14b` model.

## Architecture

```mermaid
flowchart LR
    Browser["Browser / Analyst"] -->|http://localhost:3000| Metabase["Metabase"]
    Metabase -->|Anthropic-compatible API| LiteLLM["LiteLLM Proxy"]
    LiteLLM -->|http://host.docker.internal:11434/v1| Ollama["Ollama on Host"]
    Ollama --> Models["Local Model<br/>qwen2.5-coder:14b"]
    Metabase -->|Metadata DB| Postgres["Postgres 16"]
```

## Repository Layout

```text
metabase-local-ai/
├── .env
├── docker-compose.yml
├── litellm/
│   └── config.yaml
├── metabase/
│   └── Dockerfile
├── scripts/
│   ├── logs.sh
│   ├── start.sh
│   └── stop.sh
└── README.md
```

## What This Stack Does

- Runs Metabase with a dedicated Postgres 16 metadata database.
- Exposes LiteLLM on port `4000` with Anthropic-style model aliases that all map to a local `qwen2.5-coder:14b` backend.
- Reaches Ollama from containers through `host.docker.internal:11434/v1`, using Ollama's OpenAI-compatible API to reduce request-shape incompatibilities.
- Persists Postgres data and Metabase plugins with named Docker volumes.
- Uses healthchecks and `restart: unless-stopped` on all long-running services, and fails startup early if Ollama or the expected local model is missing.

## Prerequisites

- Docker Engine or Docker Desktop with Docker Compose v2.
- Ollama installed and running on the host.
- The local model pulled into Ollama:

```bash
ollama pull qwen2.5-coder:14b
```

If you want a different local model, update `OLLAMA_MODEL`, `OLLAMA_HOST_API_BASE`, `OLLAMA_API_BASE`, and `OLLAMA_OPENAI_API_BASE` in `.env`.

## Startup Instructions

From the repository root:

```bash
cd metabase-local-ai
./scripts/start.sh
```

This starts:

- Metabase at `http://localhost:3000`
- LiteLLM at `http://localhost:4000`

Useful operational commands:

```bash
./scripts/logs.sh
./scripts/logs.sh metabase
./scripts/stop.sh
docker compose ps
```

## Connection Flow

Metabase is configured with:

- `MB_ENABLE_AI=true`
- `MB_LLM_ENABLED=true`
- `MB_LLM_PROVIDER=anthropic`
- `MB_LLM_BASE_URL=http://litellm:4000`
- `MB_LLM_API_KEY=sk-local`

LiteLLM exposes Anthropic-style aliases such as:

- `claude-3-5-sonnet-latest`
- `claude-3-7-sonnet-latest`
- `claude-3-opus-latest`

All of those aliases resolve to the same local backend model:

- `openai/qwen2.5-coder:14b` via `http://host.docker.internal:11434/v1`

LiteLLM is also configured with `drop_params: true`, which helps absorb Anthropic-only request fields that Ollama's OpenAI-compatible endpoint does not use.

## Curl Tests

List proxy models:

```bash
curl -sS \
  -H "Authorization: Bearer sk-local" \
  http://localhost:4000/v1/models
```

OpenAI-compatible chat completion test:

```bash
curl -sS http://localhost:4000/v1/chat/completions \
  -H "Authorization: Bearer sk-local" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "claude-3-5-sonnet-latest",
    "messages": [
      {
        "role": "user",
        "content": "Reply in one sentence and confirm the request reached Ollama through LiteLLM."
      }
    ],
    "temperature": 0.2,
    "max_tokens": 128
  }'
```

Anthropic-compatible messages test:

```bash
curl -sS http://localhost:4000/v1/messages \
  -H "x-api-key: sk-local" \
  -H "anthropic-version: 2023-06-01" \
  -H "content-type: application/json" \
  -d '{
    "model": "claude-3-5-sonnet-latest",
    "max_tokens": 128,
    "messages": [
      {
        "role": "user",
        "content": "Say hello from the local Metabase AI stack."
      }
    ]
  }'
```

Direct Ollama reachability check from the host:

```bash
curl -sS http://127.0.0.1:11434/api/tags
```

## Troubleshooting

### LiteLLM stays unhealthy

- Verify Ollama is running on the host: `curl http://127.0.0.1:11434/api/tags`
- Confirm the expected model is installed on the host: `ollama list`
- Confirm Docker can resolve the host gateway:
  `docker compose exec litellm getent hosts host.docker.internal`
- If you changed the model or port, make sure `.env` stays consistent across `OLLAMA_MODEL`, `OLLAMA_HOST_API_BASE`, `OLLAMA_API_BASE`, and `OLLAMA_OPENAI_API_BASE`

### Metabase does not become healthy

- Follow the Metabase logs:
  `./scripts/logs.sh metabase`
- Confirm Postgres is healthy:
  `docker compose ps`
- Check the Metabase health endpoint:
  `curl http://localhost:3000/api/health`

### Model not found errors

- Pull the expected model again:

```bash
ollama pull qwen2.5-coder:14b
```

- If you intentionally want a different Ollama model, update `.env` before running `./scripts/start.sh`

### Docker daemon is not running

- Start Docker Desktop or the Docker daemon, then rerun `./scripts/start.sh`

### Metabase AI controls do not appear

- This repository wires the local LLM path end to end, but actual AI UI availability depends on the Metabase build and feature set you are running.
- If the AI settings are gated in your Metabase edition, the LiteLLM and Ollama bridge is still ready for compatible self-hosted builds.

## Production Notes

- Postgres data persists in the named volume `metabase-local-ai_metabase_db_data`.
- Metabase plugin storage persists in `metabase-local-ai_metabase_plugins`.
- Containers share a dedicated bridge network named `metabase-local-ai_network`.
- No GPU is required. This stack is designed for CPU-only local model execution through Ollama.

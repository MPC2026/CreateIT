# CreateIT - Server Selection Integration Guide

## Overview

CreateIT connects to **any local LLM server that speaks an OpenAI-compatible API** — LM Studio, Ollama, llama.cpp server, Jan, LocalAI, and more. There is no provider picker; you just enter the server URL.

## Supported Servers (examples)

### LM Studio
- **Default URL**: `http://127.0.0.1:1234`
- **API**: OpenAI-compatible (`/v1`) or LM Studio native API (`/api/v1`, auto-detected)
- **Setup**: Install LM Studio, load a model, start local server

### Ollama
- **Default URL**: `http://127.0.0.1:11434`
- **API**: OpenAI-compatible (`/v1`)
- **Setup**: Install Ollama, pull a model (`ollama pull llama2`)

### Anything else
- Any server exposing `/models` and `/chat/completions` works (llama.cpp `server`, Jan, LocalAI, etc.)

## How to Configure a Server

1. Open Settings from the main menu
2. Click on "Local AI Assistant"
3. Enter your server URL (or tap "Auto" for the LM Studio default)
4. Click "Connect to AI Server" — models load automatically

## Technical Implementation

### Unified Client
A single `LMStudioClient` handles all OpenAI-compatible servers:
- Tries `/v1/models` first (OpenAI format `{"data": [...]}`)
- Falls back to LM Studio's native `/api/v1/models` (`{"models": [...]}` with loaded instances)
- `complete(...)` posts to `/v1/chat/completions` and extracts text from any common response shape

## Troubleshooting

### Connection Failed
1. Verify server is running
2. Check URL and port match your setup
3. Test with curl: `curl http://localhost:1234/v1/models`

### No Models Available
- LM Studio: Load a model in the UI first
- Ollama: Pull a model with `ollama pull <model>`

## API Endpoints

### LM Studio
- Models: `GET /api/v1/models`
- Chat: `POST /api/v1/chat/completions`

### Ollama
- Models: `GET /v1/models`
- Chat: `POST /v1/chat/completions`

Both use OpenAI-compatible endpoints.

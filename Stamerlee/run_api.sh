#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
API_DIR="$SCRIPT_DIR/stutter_api"

if [ -x "$HOME/Desktop/dataset/.venv/bin/uvicorn" ]; then
  UVICORN="$HOME/Desktop/dataset/.venv/bin/uvicorn"
elif command -v uvicorn >/dev/null 2>&1; then
  UVICORN="$(command -v uvicorn)"
else
  echo "Error: uvicorn not found. Activate your Python venv or install requirements.txt."
  exit 1
fi

# Free port 8000 if an old server instance is still running
if lsof -ti :8000 >/dev/null 2>&1; then
  echo "Stopping existing process on port 8000..."
  kill -9 $(lsof -ti :8000) || true
fi

echo "Starting Stutter Detection (/analyze) + Forced Alignment (/align-prolonged) on port 8000..."
cd "$API_DIR"
exec "$UVICORN" api:app --host 0.0.0.0 --port 8000

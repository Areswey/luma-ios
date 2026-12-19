#!/bin/bash
set -eu
cd "$(dirname "$0")"
if /usr/bin/curl --noproxy '*' --max-time 2 -fsS http://127.0.0.1:49372/ready 2>/dev/null | /usr/bin/grep -q 'Luma Qwen3-TTS'; then
    echo "轻屿配音已在运行。"
    exit 0
fi
exec "$PWD/.venv/bin/python" -B -u "$PWD/serve.py"

#!/bin/bash
set -eu
cd "$(dirname "$0")"
support="$HOME/Library/Application Support/MPScribe"
mkdir -p "$support/models"
uv venv --managed-python --allow-existing --python 3.12 "$support/runtime"
uv pip install --python "$support/runtime/bin/python" -r requirements.txt

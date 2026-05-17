#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="番茄时光钟"

if [[ -x "$APP_NAME.app/Contents/MacOS/PomodoroClock" ]]; then
  open "$APP_NAME.app"
else
  swift run PomodoroClock
fi

#!/usr/bin/env bash
set -euo pipefail
if ! command -v pwsh >/dev/null 2>&1; then
  echo "PowerShell 7 (pwsh) is required. Run deploy.ps1 directly on Windows or install PowerShell on Linux/macOS." >&2
  exit 2
fi
exec pwsh -NoProfile -File "$(cd "$(dirname "$0")" && pwd)/deploy.ps1" "$@"

#!/usr/bin/env bash
# Minimal install fixture for jmjava/.github CI.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ "${SDLC_INSTALL_SKIP_SYSTEM_DEPS:-}" == "1" ]]; then
  echo "fixture install ok (skip system deps)"
  exit 0
fi
probe="$(mktemp -d)"
if command -v python3.12 >/dev/null 2>&1 && ! python3.12 -m venv "${probe}" >/dev/null 2>&1; then
  rm -rf "${probe}"
  echo "error: need python3.12-venv" >&2
  exit 1
fi
rm -rf "${probe}"
echo "fixture install ok"
#!/usr/bin/env bash
# Run install.sh in CI without apt when the script supports skip flags.
set -euo pipefail

REPO_ROOT="${REPO_ROOT:-${GITHUB_WORKSPACE:-$(pwd)}}"
INSTALL_SH="${REPO_ROOT}/.cursor/install.sh"

if [[ ! -f "${INSTALL_SH}" ]]; then
  echo "error: missing ${INSTALL_SH}" >&2
  exit 1
fi

if grep -q 'SDLC_INSTALL_SKIP_SYSTEM_DEPS' "${INSTALL_SH}"; then
  export SDLC_INSTALL_SKIP_SYSTEM_DEPS=1
elif grep -q 'CLOUD_INSTALL_SKIP_SYSTEM_DEPS' "${INSTALL_SH}"; then
  export CLOUD_INSTALL_SKIP_SYSTEM_DEPS=1
elif grep -q 'PLAYGROUND_INSTALL_SKIP_SYSTEM_DEPS' "${INSTALL_SH}"; then
  export PLAYGROUND_INSTALL_SKIP_SYSTEM_DEPS=1
else
  echo "skip: install.sh has no known SKIP_SYSTEM_DEPS hook"
  exit 0
fi

export SDLC_INSTALL_ROOT="${REPO_ROOT}"
echo "== install smoke (skip system deps) =="
bash "${INSTALL_SH}"
echo "install smoke passed."
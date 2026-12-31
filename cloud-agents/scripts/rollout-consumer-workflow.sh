#!/usr/bin/env bash
# Add org reusable cloud-install workflow to a checked-out repo. Idempotent.
set -euo pipefail

REPO_ROOT="${1:?repo root}"
WF="${REPO_ROOT}/.github/workflows/test-cloud-environment.yml"

if [[ ! -f "${REPO_ROOT}/.cursor/environment.json" ]] || [[ ! -f "${REPO_ROOT}/.cursor/install.sh" ]]; then
  echo "skip ${REPO_ROOT}: missing .cursor/environment.json or install.sh"
  exit 0
fi

mkdir -p "$(dirname "${WF}")"

python_venv_guard=true
run_install_smoke=false
if grep -qE 'SDLC_INSTALL_SKIP_SYSTEM_DEPS|CLOUD_INSTALL_SKIP_SYSTEM_DEPS|PLAYGROUND_INSTALL_SKIP_SYSTEM_DEPS' "${REPO_ROOT}/.cursor/install.sh"; then
  run_install_smoke=true
fi
if ! grep -qE 'python3\.12-venv|python3 -m venv|python3\.12 -m venv' "${REPO_ROOT}/.cursor/install.sh"; then
  python_venv_guard=false
fi

WF_ORG="${REPO_ROOT}/.github/workflows/test-cloud-environment-org.yml"
if [[ -f "${REPO_ROOT}/.github/workflows/test-cloud-environment.yml" ]] && \
   grep -q 'test-cloud-environment.sh' "${REPO_ROOT}/.github/workflows/test-cloud-environment.yml" 2>/dev/null; then
  WF="${WF_ORG}"
fi

if [[ -f "${WF}" ]] && grep -q 'jmjava/.github/.github/workflows/cloud-environment-install.yml' "${WF}"; then
  echo "ok ${REPO_ROOT}: already uses org reusable workflow (${WF})"
  exit 0
fi

cat > "${WF}" <<YAML
name: Test Cloud Environment

on:
  pull_request:
    paths:
      - '.cursor/**'
      - '.github/workflows/test-cloud-environment.yml'
  push:
    branches: [main]
    paths:
      - '.cursor/**'
      - '.github/workflows/test-cloud-environment.yml'

jobs:
  cloud-install:
    uses: jmjava/.github/.github/workflows/cloud-environment-install.yml@main
    with:
      python_venv_guard: ${python_venv_guard}
      run_install_smoke: ${run_install_smoke}
YAML

echo "wrote ${WF} (python_venv_guard=${python_venv_guard} run_install_smoke=${run_install_smoke})"
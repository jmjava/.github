#!/usr/bin/env bash
# Local + CI validation for jmjava/.github cloud-environment-install dogfood.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ACTION_SCRIPTS="${ROOT}/actions/cloud-environment-install/scripts"
FIXTURE="${ROOT}/cloud-agents/fixtures/minimal"

failures=0
run_case() {
  local name="$1"
  shift
  echo
  echo "== ${name} =="
  if "$@"; then
    echo "  -> PASS"
  else
    echo "  -> FAIL"
    failures=$((failures + 1))
  fi
}

contract() {
  local repo_root="$1"
  GITHUB_WORKSPACE="${repo_root}" REPO_ROOT="${repo_root}" PYTHON_VENV_GUARD="${2:-false}" ENFORCE_GIT_TRACKING="${3:-true}" \
    bash "${ACTION_SCRIPTS}/test-cloud-install-contract.sh" >/dev/null
}

smoke() {
  REPO_ROOT="$1" bash "${ACTION_SCRIPTS}/run-install-smoke.sh" >/dev/null
}

run_case "committed fixture (repo_root, enforce tracking)" \
  contract "${FIXTURE}" true true

run_case "committed fixture install smoke" \
  smoke "${FIXTURE}"

if [[ -d /agent/repos/sdlc-spdd-orchestrator/.cursor ]]; then
  run_case "orchestrator consumer contract (venv guard)" \
    contract /agent/repos/sdlc-spdd-orchestrator true true
fi

run_case "ephemeral copy at repo root must fail when enforce tracking" \
  env ROOT="${ROOT}" FIXTURE="${FIXTURE}" ACTION_SCRIPTS="${ACTION_SCRIPTS}" bash -c '
    set -euo pipefail
    trap "rm -rf \"${ROOT}/.cursor\" \"${ROOT}/.cursor.bak\"" EXIT
    if [[ -d "${ROOT}/.cursor" ]]; then mv "${ROOT}/.cursor" "${ROOT}/.cursor.bak"; fi
    cp -r "${FIXTURE}/.cursor" "${ROOT}/.cursor"
    if GITHUB_WORKSPACE="${ROOT}" REPO_ROOT="${ROOT}" ENFORCE_GIT_TRACKING=true \
      bash "${ACTION_SCRIPTS}/test-cloud-install-contract.sh" >/dev/null 2>&1; then
      exit 1
    fi
  '

echo
if [[ "${failures}" -gt 0 ]]; then
  echo "validate-cloud-environment-ci: ${failures} case(s) failed" >&2
  exit 1
fi
echo "validate-cloud-environment-ci: all cases passed"
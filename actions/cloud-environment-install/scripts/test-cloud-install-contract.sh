#!/usr/bin/env bash
# Generic Cursor Cloud environment contract for application repos.
# Run from repository root (GITHUB_WORKSPACE). Scripts live beside this file.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-${GITHUB_WORKSPACE:-$(pwd)}}"
ENV_JSON="${REPO_ROOT}/.cursor/environment.json"
INSTALL_SH="${REPO_ROOT}/.cursor/install.sh"
PYTHON_VENV_GUARD="${PYTHON_VENV_GUARD:-false}"
ENFORCE_GIT_TRACKING="${ENFORCE_GIT_TRACKING:-true}"

pass=0
fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1" >&2; fail=$((fail + 1)); }

assert_file() {
  if [[ -f "$1" ]]; then ok "exists $2"; else bad "missing $2 ($1)"; fi
}

assert_contains() {
  local hay="$1" needle="$2" label="$3"
  if grep -Fq -- "${needle}" "${hay}"; then ok "${label}"; else bad "${label} (missing '${needle}' in ${hay})"; fi
}

assert_absent() {
  local hay="$1" needle="$2" label="$3"
  if grep -Fq -- "${needle}" "${hay}"; then bad "${label} (found '${needle}' in ${hay})"; else ok "${label}"; fi
}

echo "== Cloud environment install contract (jmjava/.github) =="

assert_file "${ENV_JSON}" ".cursor/environment.json"
assert_file "${INSTALL_SH}" ".cursor/install.sh"

if python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "${ENV_JSON}"; then
  ok "environment.json is valid JSON"
else
  bad "environment.json is not valid JSON"
fi

if [[ "${ENFORCE_GIT_TRACKING}" == "true" || "${ENFORCE_GIT_TRACKING}" == "1" ]]; then
  GIT_ROOT="${GITHUB_WORKSPACE:-}"
  if [[ -z "${GIT_ROOT}" ]] && git -C "${REPO_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    GIT_ROOT="$(git -C "${REPO_ROOT}" rev-parse --show-toplevel)"
  fi
  if [[ -n "${GIT_ROOT}" ]] && git -C "${GIT_ROOT}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    ENV_REL="${ENV_JSON#"${GIT_ROOT}"/}"
    if git -C "${GIT_ROOT}" ls-files --error-unmatch "${ENV_REL}" >/dev/null 2>&1; then
      ok "environment.json is tracked"
    else
      bad "environment.json is not tracked (${ENV_REL})"
    fi
    if git -C "${GIT_ROOT}" check-ignore -q "${ENV_REL}" 2>/dev/null; then
      bad "environment.json is gitignored"
    else
      ok "environment.json is not gitignored"
    fi
  else
    bad "cannot verify git tracking (not inside a git work tree)"
  fi
else
  ok "git tracking checks skipped (enforce_git_tracking=false)"
fi

eval "$(python3 - "${ENV_JSON}" << 'PY'
import json, sys
path = sys.argv[1]
data = json.load(open(path))
def emit(name, value):
    print(f'{name}={json.dumps(value)}')
emit("ENV_NAME", data.get("name", ""))
emit("ENV_INSTALL", data.get("install", ""))
emit("ENV_SNAPSHOT", data.get("snapshot", ""))
emit("ENV_HAS_BUILD", bool(data.get("build")))
emit("ENV_HAS_IMAGE", bool(data.get("image")))
PY
)"

if [[ -n "${ENV_NAME}" ]]; then
  ok "environment.json has name"
else
  bad "environment.json missing name (recommended for dashboard clarity)"
fi

if [[ "${ENV_INSTALL}" == *"install.sh"* ]] || [[ "${ENV_INSTALL}" == *".cursor/"* ]]; then
  ok "install command references .cursor install"
else
  bad "install should run bash .cursor/install.sh (or similar)"
fi

if flag_out="$(python3 "${SCRIPT_DIR}/agent_can_update_snapshot.py" "${ENV_JSON}")"; then
  flag_status="$(sed -n 's/^status=//p' <<< "${flag_out}" | head -n1)"
  ok "agentCanUpdateSnapshot ${flag_status}"
else
  bad "agentCanUpdateSnapshot is not a valid schema boolean"
fi

if [[ -z "${ENV_SNAPSHOT}" ]]; then
  ok "no committed snapshot id"
else
  bad "do not commit a dashboard snapshot id in environment.json"
fi

if [[ "${ENV_HAS_BUILD}" == "True" ]]; then
  bad "dockerfile build base forces agentCanUpdateSnapshot false per schema"
else
  ok "no dockerfile build base"
fi

if [[ "${ENV_HAS_IMAGE}" == "True" ]]; then
  bad "image base forces agentCanUpdateSnapshot false per schema"
else
  ok "no registry image base"
fi

secret_re='(API_KEY|ACCESS_TOKEN|REFRESH_TOKEN|PRIVATE_KEY|BEGIN [A-Z ]*PRIVATE KEY|password=|secret=)'
secret_allow_re='(PLACEHOLDER|dummy-key|example|changeme|__REPLACE|not-a-real)'
if matches="$(grep -Ei -- "${secret_re}" "${ENV_JSON}" "${INSTALL_SH}" 2>/dev/null | grep -Eiv -- "${secret_allow_re}" || true)"; then
  if [[ -n "${matches}" ]]; then
    bad "secret-looking material in environment files"
  else
    ok "no secret-looking material in environment files"
  fi
else
  ok "no secret-looking material in environment files"
fi

assert_absent "${INSTALL_SH}" ".git/hooks/" "install.sh does not write .git/hooks"

if [[ "${PYTHON_VENV_GUARD}" == "true" || "${PYTHON_VENV_GUARD}" == "1" ]]; then
  if grep -Fq "python3.12-venv" "${INSTALL_SH}" || grep -Fq "python3 -m venv" "${INSTALL_SH}"; then
    ok "install.sh mentions python venv / python3.12-venv guard"
  else
    bad "python_venv_guard: install.sh should ensure python3.12-venv when venv creation fails"
  fi
fi

if bash -n "${INSTALL_SH}"; then
  ok "install.sh bash -n"
else
  bad "install.sh bash -n failed"
fi

echo
echo "Summary: ${pass} passed, ${fail} failed"
if [[ "${fail}" -gt 0 ]]; then
  echo "Cloud environment contract FAILED." >&2
  exit 1
fi
echo "Cloud environment contract passed."
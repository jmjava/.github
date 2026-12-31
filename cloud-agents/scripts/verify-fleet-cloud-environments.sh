#!/usr/bin/env bash
# Verify every repo in ORG with committed .cursor/environment.json on default branch.
set -euo pipefail

ORG="${ORG:-jmjava}"
ACTION_ROOT="${ACTION_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"
CONTRACT="${ACTION_ROOT}/actions/cloud-environment-install/scripts/test-cloud-install-contract.sh"
SMOKE="${ACTION_ROOT}/actions/cloud-environment-install/scripts/run-install-smoke.sh"
CLONE_ROOT="${CLONE_ROOT:-/agent/repos/fleet-verify}"
REPORT="${REPORT:-/opt/cursor/artifacts/fleet-cloud-env-verify.md}"
TOKEN="$(gh auth token)"

api_sha() {
  local url="$1"
  curl -s -H "Authorization: token ${TOKEN}" -H "Accept: application/vnd.github+json" "${url}" \
    | jq -r 'if type == "object" and .sha then .sha else empty end' 2>/dev/null || true
}

mkdir -p "${CLONE_ROOT}"
: > "${REPORT}.tmp"

printf '# Fleet cloud environment verification\n\n' >> "${REPORT}.tmp"
printf 'Generated: %s (org **%s**)\n\n' "$(TZ=America/New_York date '+%Y-%m-%d %H:%M %Z')" "${ORG}" >> "${REPORT}.tmp"
printf '| Repo | env.json | install.sh | CI workflow | contract | smoke | last cloud GHA | notes |\n' >> "${REPORT}.tmp"
printf '|------|----------|------------|-------------|----------|-------|----------------|-------|\n' >> "${REPORT}.tmp"

repos=()
while IFS= read -r name; do
  [[ -n "${name}" ]] && repos+=("${name}")
done < <(gh repo list "${ORG}" --limit 400 --json name -q '.[].name' | sort)

pass_contract=0
pass_smoke=0
total=0

for name in "${repos[@]}"; do
  base_url="https://api.github.com/repos/${ORG}/${name}/contents"
  env_sha="$(api_sha "${base_url}/.cursor/environment.json")"
  [[ -z "${env_sha}" ]] && continue
  total=$((total + 1))

  inst_sha="$(api_sha "${base_url}/.cursor/install.sh")"
  wf="—"
  if [[ -n "$(api_sha "${base_url}/.github/workflows/test-cloud-environment.yml")" ]]; then
    wf="test-cloud-environment.yml"
  elif [[ -n "$(api_sha "${base_url}/.github/workflows/test-cloud-environment-org.yml")" ]]; then
    wf="test-cloud-environment-org.yml"
  fi

  notes=""
  contract_st="—"
  smoke_st="—"
  gha_st="—"
  inst_cell=$([[ -n "${inst_sha}" ]] && echo yes || echo "**no**")

  if [[ -z "${inst_sha}" ]]; then
    notes="missing install.sh on default branch"
    contract_st="N/A"
    smoke_st="N/A"
  else
    dest="${CLONE_ROOT}/${name}"
    if [[ ! -d "${dest}/.git" ]]; then
      if ! gh repo clone "${ORG}/${name}" "${dest}" -- --depth 1 --quiet 2>/dev/null; then
        notes="clone failed"
        printf '| %s | yes | %s | %s | SKIP | SKIP | — | %s |\n' \
          "${name}" "${inst_cell}" "${wf}" "${notes}" >> "${REPORT}.tmp"
        continue
      fi
    else
      git -C "${dest}" fetch --depth 1 origin main -q 2>/dev/null || true
      git -C "${dest}" checkout -q main 2>/dev/null && git -C "${dest}" pull --ff-only -q 2>/dev/null || true
    fi

    if [[ ! -f "${dest}/.cursor/environment.json" || ! -f "${dest}/.cursor/install.sh" ]]; then
      notes="clone missing .cursor files on default branch"
      printf '| %s | yes | %s | %s | SKIP | SKIP | — | %s |\n' \
        "${name}" "${inst_cell}" "${wf}" "${notes}" >> "${REPORT}.tmp"
      continue
    fi

    pyguard=false
    if grep -Fq 'python' "${dest}/.cursor/install.sh" 2>/dev/null || grep -Fq 'venv' "${dest}/.cursor/install.sh" 2>/dev/null; then
      pyguard=true
    fi
    guard_flag=false
    [[ "${pyguard}" == true ]] && guard_flag=true

    if GITHUB_WORKSPACE="${dest}" REPO_ROOT="${dest}" PYTHON_VENV_GUARD="${guard_flag}" ENFORCE_GIT_TRACKING=true \
      bash "${CONTRACT}" >/tmp/contract-"${name}".log 2>&1; then
      contract_st="PASS"
      pass_contract=$((pass_contract + 1))
    else
      contract_st="**FAIL**"
      notes="$(grep 'FAIL' /tmp/contract-"${name}".log 2>/dev/null | sed 's/^  //' | head -2 | tr '\n' '; ')"
    fi

    if REPO_ROOT="${dest}" bash "${SMOKE}" >/tmp/smoke-"${name}".log 2>&1; then
      smoke_st="PASS"
      pass_smoke=$((pass_smoke + 1))
    elif grep -q '^skip:' /tmp/smoke-"${name}".log 2>/dev/null; then
      smoke_st="skip"
      [[ -z "${notes}" ]] && notes="no skip-system-deps hook"
    else
      smoke_st="**FAIL**"
      notes="${notes} smoke:$(tail -1 /tmp/smoke-"${name}".log 2>/dev/null)"
    fi
  fi

  if [[ "${wf}" != "—" ]]; then
    gha_st="$(gh run list --repo "${ORG}/${name}" --limit 15 --json conclusion,workflowName \
      -q '.[] | select(.workflowName | test("Cloud Environment|cloud-environment|Test Cloud")) | .conclusion' 2>/dev/null | head -1)"
    [[ -z "${gha_st}" ]] && gha_st="no run"
  fi

  printf '| %s | yes | %s | %s | %s | %s | %s | %s |\n' \
    "${name}" "${inst_cell}" "${wf}" "${contract_st}" "${smoke_st}" "${gha_st}" "${notes}" >> "${REPORT}.tmp"
done

{
  echo
  echo "## Summary"
  echo
  echo "- Repos with **committed** \`.cursor/environment.json\` on default branch: **${total}**"
  echo "- Contract pass (repos with install.sh): **${pass_contract}**"
  echo "- Install smoke pass: **${pass_smoke}**"
  echo
  echo "Re-run: \`cloud-agents/scripts/verify-fleet-cloud-environments.sh\`"
} >> "${REPORT}.tmp"

mv "${REPORT}.tmp" "${REPORT}"
echo "Wrote ${REPORT} (${total} repos with env.json)"
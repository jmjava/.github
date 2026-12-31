# Cursor Cloud Agent install CI

Reusable checks so **repository-managed** Cloud Environments (`.cursor/environment.json` + `.cursor/install.sh`) stay green before Cursor **SYSTEM/RECURRING** builds fail.

## Quick adopt (any repo with `.cursor/`)

Add `.github/workflows/test-cloud-environment.yml`:

```yaml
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
      python_venv_guard: true
      run_install_smoke: true
```

Tune flags per repo:

| Input | When to enable |
|--------|----------------|
| `python_venv_guard: true` | Python / `python3.12 -m venv` in install (Ubuntu cloud images often lack `python3.12-venv`) |
| `run_install_smoke: true` | `install.sh` supports `SDLC_INSTALL_SKIP_SYSTEM_DEPS=1` or `CLOUD_INSTALL_SKIP_SYSTEM_DEPS=1` |
| `run_full_install: true` | Heavy: runs full install with apt on every CI run (use sparingly) |

Production repos should leave `enforce_git_tracking` at the default (`true`) so `.cursor/environment.json` stays committed.

## Composite action only

```yaml
steps:
  - uses: actions/checkout@v4
  - uses: jmjava/.github/actions/cloud-environment-install@main
    with:
      python_venv_guard: "true"
```

## Install script patterns

1. **Idempotent** `bash .cursor/install.sh` — safe on recurring Cursor builds.
2. **Probe venv** before assuming `python3.12 -m venv` works; `apt-get install python3.12-venv` when needed.
3. **Skip system deps in CI** — honor `SDLC_INSTALL_SKIP_SYSTEM_DEPS=1` (or `CLOUD_INSTALL_SKIP_SYSTEM_DEPS=1`) so smoke tests do not require sudo.
4. **Never write** `.git/hooks` from install.
5. **Do not commit** dashboard snapshot ids into `environment.json`.

Reference implementation: [jmjava/sdlc-spdd-orchestrator](https://github.com/jmjava/sdlc-spdd-orchestrator) (`tests/test-cloud-environment.sh` is stricter and repo-specific; this package is the portable subset).

## Fleet hygiene

Weekly: in [Cloud Agents → Environments](https://cursor.com/dashboard/cloud-agents/environments), confirm newest build **SUCCEEDED** and **active** snapshot matches. Fix install + merge when recurring builds show `INSTALL_FAILED`.
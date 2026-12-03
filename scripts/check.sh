#!/usr/bin/env bash
# Runs every check the CI runs: Terraform format/validate/lint, then Python lint, types, tests.
# Expects terraform, tflint, ruff, mypy and pytest on PATH (the Dockerfile provides them).
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== terraform fmt"
terraform fmt -check -recursive

echo "== terraform validate (environments/example)"
terraform -chdir=environments/example init -backend=false -input=false >/dev/null
terraform -chdir=environments/example validate

echo "== terraform test (offline, mocked providers)"
terraform -chdir=environments/example test

echo "== tflint"
tflint --config="$PWD/.tflint.hcl" --recursive

echo "== ruff"
ruff check .
ruff format --check .

echo "== mypy"
mypy

echo "== pytest"
pytest -q

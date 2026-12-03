# Runs every check of this repo: terraform fmt/validate, tflint, ruff, mypy, pytest.
# Build:  docker build -t terraform-aws-ecs-starter .
# Run:    docker run --rm terraform-aws-ecs-starter
FROM hashicorp/terraform:1.15.8 AS terraform
FROM ghcr.io/terraform-linters/tflint:v0.66.0 AS tflint

FROM python:3.13-slim
COPY --from=terraform /bin/terraform /usr/local/bin/terraform
COPY --from=tflint /usr/local/bin/tflint /usr/local/bin/tflint

RUN useradd --create-home app
WORKDIR /repo
COPY requirements-dev.txt .
RUN pip install --no-cache-dir -r requirements-dev.txt
COPY --chown=app:app . .
RUN chown app:app /repo
USER app

# Download providers at build time so `docker run` works offline.
RUN terraform -chdir=environments/example init -backend=false -input=false >/dev/null
# Warm the mypy cache too (a cold run type-checks all of pytest and takes a while).
RUN mypy >/dev/null

CMD ["bash", "scripts/check.sh"]

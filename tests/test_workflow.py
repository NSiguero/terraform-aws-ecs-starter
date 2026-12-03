"""Light checks on the example deploy workflow: the safety steps must exist, in order."""

from pathlib import Path

import pytest
import yaml

WORKFLOW = Path(__file__).parent.parent / ".github" / "workflows" / "deploy.yml"


@pytest.fixture(scope="module")
def workflow() -> dict:
    return yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))


def step_text(step: dict) -> str:
    return " ".join(str(v) for v in step.values()) + " " + str(step.get("with", ""))


def index_of(steps: list[dict], needle: str) -> int:
    for i, step in enumerate(steps):
        if needle in step_text(step):
            return i
    raise AssertionError(f"no step contains {needle!r}")


@pytest.fixture(scope="module")
def steps(workflow) -> list[dict]:
    return workflow["jobs"]["deploy"]["steps"]


def test_safety_steps_run_in_order(steps):
    order = [
        index_of(steps, "aws-actions/configure-aws-credentials"),
        index_of(steps, "docker build"),
        index_of(steps, "aquasecurity/trivy-action"),
        index_of(steps, "docker push"),
        index_of(steps, "create-db-snapshot"),
        index_of(steps, "db-snapshot-available"),
        index_of(steps, "aws ecs run-task"),
        index_of(steps, "aws ecs update-service"),
        index_of(steps, "/health"),
    ]
    assert order == sorted(order) and len(set(order)) >= 8  # snapshot create+wait share a step


def test_trivy_blocks_critical(steps):
    trivy = steps[index_of(steps, "aquasecurity/trivy-action")]["with"]
    assert trivy["severity"] == "CRITICAL"
    assert str(trivy["exit-code"]) == "1"


def test_snapshot_id_is_findable_by_a_cleanup_job(steps):
    assert "predeploy" in step_text(steps[index_of(steps, "create-db-snapshot")])


def test_migration_failure_stops_the_deploy(steps):
    migration = step_text(steps[index_of(steps, "aws ecs run-task")])
    assert "exit 1" in migration


def test_concurrency_never_cancels_a_running_deploy(workflow):
    assert workflow["concurrency"]["cancel-in-progress"] is False


def test_uses_oidc_and_no_long_lived_keys(workflow):
    assert workflow["permissions"]["id-token"] == "write"
    text = WORKFLOW.read_text(encoding="utf-8")
    assert "AWS_ACCESS_KEY_ID" not in text
    assert "AWS_SECRET_ACCESS_KEY" not in text


def test_only_placeholder_account_id():
    text = WORKFLOW.read_text(encoding="utf-8")
    assert "123456789012" in text

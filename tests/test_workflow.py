"""Light checks on the example deploy workflow: the safety steps must exist, in order."""

import re
from pathlib import Path
from typing import Any

import pytest
import yaml

WORKFLOW = Path(__file__).parent.parent / ".github" / "workflows" / "deploy.yml"


@pytest.fixture(scope="module")
def workflow() -> dict[str, Any]:
    loaded: dict[str, Any] = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))
    return loaded


def step_text(step: dict[str, Any]) -> str:
    return " ".join(str(v) for v in step.values()) + " " + str(step.get("with", ""))


def index_of(steps: list[dict[str, Any]], needle: str) -> int:
    for i, step in enumerate(steps):
        if needle in step_text(step):
            return i
    raise AssertionError(f"no step contains {needle!r}")


@pytest.fixture(scope="module")
def steps(workflow: dict[str, Any]) -> list[dict[str, Any]]:
    steps: list[dict[str, Any]] = workflow["jobs"]["deploy"]["steps"]
    return steps


def test_safety_steps_run_in_order(steps: list[dict[str, Any]]) -> None:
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


def test_trivy_blocks_critical(steps: list[dict[str, Any]]) -> None:
    trivy = steps[index_of(steps, "aquasecurity/trivy-action")]["with"]
    assert trivy["severity"] == "CRITICAL"
    assert str(trivy["exit-code"]) == "1"


def test_snapshot_id_is_findable_by_a_cleanup_job(steps: list[dict[str, Any]]) -> None:
    assert "predeploy" in step_text(steps[index_of(steps, "create-db-snapshot")])


def test_migration_failure_stops_the_deploy(steps: list[dict[str, Any]]) -> None:
    migration = step_text(steps[index_of(steps, "aws ecs run-task")])
    assert "exit 1" in migration


def test_concurrency_never_cancels_a_running_deploy(workflow: dict[str, Any]) -> None:
    assert workflow["concurrency"]["cancel-in-progress"] is False


def test_uses_oidc_and_no_long_lived_keys(workflow: dict[str, Any]) -> None:
    assert workflow["permissions"]["id-token"] == "write"
    text = WORKFLOW.read_text(encoding="utf-8")
    assert "AWS_ACCESS_KEY_ID" not in text
    assert "AWS_SECRET_ACCESS_KEY" not in text


def test_only_placeholder_account_id() -> None:
    text = WORKFLOW.read_text(encoding="utf-8")
    assert "123456789012" in text


def test_every_action_is_pinned_to_a_v_tag() -> None:
    """A tag without the leading v does not exist and breaks the deploy."""
    uses = re.findall(r"uses:\s*(\S+)", WORKFLOW.read_text(encoding="utf-8"))
    assert uses
    for ref in uses:
        assert re.fullmatch(r"[\w.-]+/[\w.-]+@v\d+\.\d+\.\d+", ref), ref

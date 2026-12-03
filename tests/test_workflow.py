"""Light checks on the example deploy workflow: the safety steps must exist, in order."""

import re
from pathlib import Path
from typing import Any

import pytest
import yaml

ROOT = Path(__file__).parent.parent
WORKFLOW = ROOT / ".github" / "workflows" / "deploy.yml"
WORKFLOWS = sorted((ROOT / ".github" / "workflows").glob("*.yml"))
PLACEHOLDER_ACCOUNT_ID = "123456789012"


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
        index_of(steps, "aws ecr describe-images"),
        index_of(steps, "docker build"),
        index_of(steps, "aquasecurity/trivy-action"),
        index_of(steps, "docker push"),
        index_of(steps, "create-db-snapshot"),
        index_of(steps, "db-snapshot-available"),
        index_of(steps, "aws ecs run-task"),
        index_of(steps, "aws ecs update-service"),
        index_of(steps, "PRIMARY"),
        index_of(steps, "/health"),
    ]
    # Snapshot create and wait live in the same step, so exactly one index repeats.
    assert order == sorted(order)
    assert len(set(order)) == len(order) - 1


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
    """Every 12-digit number in the repo's workflows and Terraform is the placeholder."""
    files = [*WORKFLOWS, *ROOT.glob("modules/**/*.tf"), *ROOT.glob("environments/**/*.tf")]
    assert files
    found = set()
    for path in files:
        found |= set(re.findall(r"(?<!\d)\d{12}(?!\d)", path.read_text(encoding="utf-8")))
    assert found <= {PLACEHOLDER_ACCOUNT_ID}, found
    assert PLACEHOLDER_ACCOUNT_ID in WORKFLOW.read_text(encoding="utf-8")


def test_every_action_is_pinned_to_a_commit_sha() -> None:
    """A tag can be moved to other code; a full commit SHA cannot. Applies to CI and deploy."""
    for path in WORKFLOWS:
        text = path.read_text(encoding="utf-8")
        refs = re.findall(r"uses:\s*(\S+)(.*)", text)
        assert refs, path
        for ref, rest in refs:
            assert re.fullmatch(r"[\w.-]+/[\w.-]+@[0-9a-f]{40}", ref), (path.name, ref)
            # The human-readable tag stays as a comment so updates are easy to review.
            assert re.search(r"#\s*v\d+\.\d+\.\d+", rest), (path.name, ref)


def test_deploy_fails_when_the_circuit_breaker_rolled_back(steps: list[dict[str, Any]]) -> None:
    check = step_text(steps[index_of(steps, "PRIMARY")])
    assert "TASK_DEF_ARN" in check and "COMPLETED" in check and "exit 1" in check


def test_rerun_of_the_same_commit_does_not_push_again(steps: list[dict[str, Any]]) -> None:
    """ECR tags are immutable: an existing tag must skip build and push, not fail."""
    for needle in ("docker build", "docker push"):
        assert "exists != 'true'" in str(steps[index_of(steps, needle)].get("if", ""))


def test_migration_propagates_cost_tags(steps: list[dict[str, Any]]) -> None:
    assert "--propagate-tags" in step_text(steps[index_of(steps, "aws ecs run-task")])

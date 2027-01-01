"""Only copies of Stage 03 may be changed by these tests."""

import csv
import json

import pytest

from build_stage031_artifacts import build_ownership
from test_validator_negative import REPO, STAGE02, codes, copy_stage03, load_model
from validate_logical_model import validate


@pytest.mark.parametrize("field,value", [
    ("review_status", "REJECTED"),
    ("review_status", "APPROVED"),
    ("review_status", "REVIEWED_OK"),
    ("evidence", ""),
    ("canonical_owner", "UNASSIGNED"),
])
def test_register_cannot_invent_a_decision(tmp_path, field, value):
    stage = copy_stage03(tmp_path)
    path = stage / "canonical-ownership-review.csv"
    with path.open(encoding="utf-8-sig", newline="") as stream:
        rows = list(csv.DictReader(stream))
    rows[0][field] = value
    with path.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    assert "OWNERSHIP_REVIEW_INCOMPLETE" in codes(validate(stage, STAGE02, REPO))


def test_review_survives_rebuild_and_rejection_blocks_acceptance(tmp_path):
    stage = copy_stage03(tmp_path)
    source = stage / "ownership-decisions.json"
    model = load_model(stage)
    component = model["components"][0]
    record = {
        "component_id": component["logical_id"],
        "canonical_owner": component["canonical_owner"],
        "model_version": model["logical_model_version"],
        "reason": "Synthetic review for this test only",
        "status": "REJECTED",
        "evidence": "README.md#L1",
    }
    source.write_text(json.dumps([record]), encoding="utf-8")
    for _ in range(2):
        assert build_ownership(stage, model)[0]["review_status"] == "REJECTED"
        assert json.loads(source.read_text(encoding="utf-8")) == [record]
        assert "OWNERSHIP_REJECTED" in codes(validate(stage, STAGE02, REPO))
    record["status"] = "APPROVED"
    source.write_text(json.dumps([record]), encoding="utf-8")
    build_ownership(stage, model)
    result = validate(stage, STAGE02, REPO)
    assert result["ok"] and result["ownership_review"]["APPROVED"] == 1
    assert "OWNERSHIP_PENDING" in codes(validate(stage, STAGE02, REPO, require_approval=True))
    for field, value in [("model_version", "other"), ("evidence", "missing.md#L1"),
                         ("reason", ""), ("canonical_owner", "other")]:
        source.write_text(json.dumps([{**record, field: value}]), encoding="utf-8")
        assert "INVALID_OWNERSHIP_DECISION" in codes(validate(stage, STAGE02, REPO))


def test_diagram_and_matrix_cannot_lose_link_to_extensions(tmp_path):
    stage = copy_stage03(tmp_path)
    diagram = stage / "architecture.mmd"
    link = "MOD_PROVENANCE -->|использует| MOD_EXTENSIONS"
    content = diagram.read_text(encoding="utf-8")
    assert content.count(link) == 1
    diagram.write_text(content.replace(link, ""), encoding="utf-8")
    matrix = stage / "component-matrix.csv"
    with matrix.open(encoding="utf-8-sig", newline="") as stream:
        rows = list(csv.DictReader(stream))
    next(row for row in rows if row["module_id"] == "MOD-PROVENANCE")["dependencies"] = ""
    with matrix.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    errors = codes(validate(stage, STAGE02, REPO))
    assert {"MODULE_MATRIX_MISMATCH", "MODULE_DIAGRAM_MISMATCH"} <= errors


def test_attribute_mapping_detects_a_missing_technical_row(tmp_path):
    stage = copy_stage03(tmp_path)
    path = stage / "logical-attributes.csv"
    with path.open(encoding="utf-8-sig", newline="") as stream:
        rows = list(csv.DictReader(stream))
    rows.remove(next(row for row in rows if not row["source_attribute_id"]))
    with path.open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    assert "ATTRIBUTE_ROWS_MISMATCH" in codes(validate(stage, STAGE02, REPO))

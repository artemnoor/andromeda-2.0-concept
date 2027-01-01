"""Reproduce the Stage 03.1 observations. Only temporary copies are modified."""

import csv
import json
import re
import runpy
import shutil
import sys
import tempfile
from collections import Counter
from pathlib import Path

DB = Path(__file__).resolve().parents[2]
STAGE = DB / "stage-03"


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream, strict=True))


def compare_views():
    model = json.loads((STAGE / "logical-model.json").read_text(encoding="utf-8"))
    modules = {item["module_id"] for item in model["modules"]}

    def dependencies(items):
        return {
            (item["module_id"], target)
            for item in items
            for target in re.findall(r"MOD-[A-Z0-9-]+", item["dependencies"])
            if target in modules and target != item["module_id"]
        }

    declared = dependencies(model["modules"])
    matrix = dependencies(rows(STAGE / "component-matrix.csv"))
    diagram = (STAGE / "architecture.mmd").read_text(encoding="utf-8")
    # Only module-to-module links in the Stage 03 diagram, excluding the prototypes.
    drawn = {
        (left.replace("_", "-"), right.replace("_", "-"))
        for left, right in re.findall(r"(MOD_\w+)\s+-->\|использует\|\s+(MOD_\w+)", diagram)
    }
    print(
        "Explicit dependencies (model, matrix, diagram):",
        len(declared),
        len(matrix),
        len(drawn),
    )
    print("Model vs matrix:", sorted(declared ^ matrix))
    print(
        "Missing on diagram:",
        sorted(declared - drawn),
        "extra:",
        sorted(drawn - declared),
    )
    counts = json.loads(
        (STAGE / "raw-results/build-summary.json").read_text(encoding="utf-8")
    )
    print(
        "Attribute rows (CSV, build):",
        len(rows(STAGE / "logical-attributes.csv")),
        counts["logical_attribute_rows"],
    )
    review = rows(STAGE / "canonical-ownership-review.csv")
    print(
        "Generated statuses:", dict(Counter(item["review_status"] for item in review))
    )
    print("Different evidence strings:", len({item["evidence"] for item in review}))


def check_review(repo):
    stage = repo / "db-v2/stage-03"
    shutil.copytree(
        STAGE,
        stage,
        ignore=shutil.ignore_patterns(
            "__pycache__", ".pytest_cache", ".ruff_cache", "*.pyc"
        ),
    )
    # The validator expects the layout of the research repository.
    for source, target in [
        (
            DB / "stage-01/problem-register.csv",
            repo / "db-v2/stage-01/problem-register.csv",
        ),
        (DB.parents[1] / "stage-07/current.csv", repo / "stage-07/current.csv"),
    ]:
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)

    sys.path.insert(0, str(stage / "validation"))
    validate = runpy.run_path(str(stage / "validation/validate_logical_model.py"))[
        "validate"
    ]
    checksums = runpy.run_path(str(stage / "validation/checksums.py"))[
        "verify_manifest"
    ]
    table = stage / "canonical-ownership-review.csv"
    original = table.read_bytes()
    line_end = "\r\n" if b"\r\n" in original else "\n"

    def inspect(label):
        report = validate(stage, DB / "stage-02", repo)
        errors = [item["code"] for item in report["issues"]]
        changed = [item["path"] for item in checksums()]
        print(label, "validation:", errors, "checksum differences:", changed)
        return not errors and not changed

    if not inspect("original"):
        raise SystemExit("Unexpected baseline. The three experiments were skipped.")
    for key, value in [
        ("review_status", "REJECTED"),
        ("evidence", ""),
        ("canonical_owner", "UNASSIGNED"),
    ]:
        table.write_bytes(original)
        data = rows(table)
        data[0][key] = value
        with table.open("w", encoding="utf-8", newline="") as stream:
            writer = csv.DictWriter(
                stream, fieldnames=list(data[0]), lineterminator=line_end
            )
            writer.writeheader()
            writer.writerows(data)
        inspect(f"{data[0]['component_id']}.{key}={value!r}")


if __name__ == "__main__":
    compare_views()
    with tempfile.TemporaryDirectory(prefix="andromeda-review-") as directory:
        check_review(Path(directory))

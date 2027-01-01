"""Explicit module dependencies and the separately maintained ownership decisions."""

import json
import re
from pathlib import Path


def dependency_edges(modules):
    for module in modules:
        for target in re.findall(r"MOD-[A-Z0-9-]+", module.get("dependencies") or ""):
            yield module["module_id"], target


def diagram_edges(text):
    return [
        (source.replace("_", "-"), target.replace("_", "-"))
        for source, target in re.findall(
            r"^\s*(MOD_\w+)\s+-->\|использует\|\s+(MOD_\w+)\s*$", text, re.MULTILINE
        )
    ]


def decisions(stage: Path, model: dict) -> dict:
    """Read only human decisions. Never infer approval from a generated row."""
    records = json.loads((stage / "ownership-decisions.json").read_text(encoding="utf-8"))
    if not isinstance(records, list):
        raise ValueError("Expected a list of ownership decisions")
    components = {item["logical_id"]: item for item in model["components"]}
    result = {}
    fields = {"component_id", "canonical_owner", "model_version", "status", "reason", "evidence"}
    for record in records:
        if not isinstance(record, dict) or set(record) != fields or not all(
            isinstance(value, str) and value.strip() for value in record.values()
        ):
            raise ValueError("Every decision requires owner, component, version, status, reason and evidence")
        key = record["component_id"]
        if key in result or key not in components:
            raise ValueError(f"Unknown or duplicate component: {key}")
        if record["canonical_owner"] != components[key]["canonical_owner"]:
            raise ValueError(f"Different owner for {key}")
        if record["model_version"] != model["logical_model_version"]:
            raise ValueError(f"Stale review of {key}")
        if record["status"] not in {"APPROVED", "REJECTED"}:
            raise ValueError(f"Invalid decision for {key}")
        match = re.fullmatch(r"([\w./-]+\.(?:md|py|sql))#L([1-9]\d*)", record["evidence"])
        if not match:
            raise ValueError(f"Expected a relative evidence link with a line number for {key}")
        path = (stage / match[1]).resolve()
        if not path.is_relative_to(stage.resolve()) or not path.is_file():
            raise ValueError(f"Missing evidence for {key}")
        lines = path.read_text(encoding="utf-8-sig").splitlines()
        if int(match[2]) > len(lines) or not lines[int(match[2])-1].strip():
            raise ValueError(f"Missing evidence line for {key}")
        result[key] = record
    return result


def review_fields(index, decision):
    if decision is None:
        return {
            "review_status": "PENDING",
            "review_finding": "",
            "evidence": f"logical-model.json#/components/{index}",
        }
    return {
        "review_status": decision["status"],
        "review_finding": decision["reason"],
        "evidence": decision["evidence"],
    }

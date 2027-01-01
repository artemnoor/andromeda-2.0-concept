from pathlib import Path
import shutil

import validate_logical_model as validator


ROOT = Path(__file__).resolve().parents[2]


def test_archived_register_and_public_projection_agree_with_trace():
    original = ROOT / "stage-01/problem-register.csv"
    expected = validator.load_csv(ROOT / "stage-03/validation/public-problems-98d497e.csv")
    assert len(expected) == 29
    assert validator.trace_register(original) == expected


def test_edited_register_does_not_inherit_public_projection(tmp_path):
    source = ROOT / "stage-01/problem-register.csv"
    changed = tmp_path / "register.csv"
    changed.write_bytes(source.read_bytes().replace(b"P-01,", b"P-999,", 1))
    assert "P-999" in {r["problem_id"] for r in validator.trace_register(changed)}


def test_tampered_projection_fails_closed(tmp_path, monkeypatch):
    monkeypatch.setattr(validator, "__file__", str(tmp_path / "validator.py"))
    path = tmp_path / "public-problems-98d497e.csv"
    shutil.copyfile(ROOT / "stage-03/validation" / path.name, path)
    path.write_bytes(path.read_bytes().replace(b"P-01,", b"P-999,", 1))
    assert not validator.trace_register(ROOT / "stage-01/problem-register.csv")

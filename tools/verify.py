"""Read-only checks for a clean source archive. Requires Python 3.11."""
from collections import Counter
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[1]
SKIP = {".git", ".venv", "__pycache__", ".pytest_cache", ".ruff_cache", "node_modules", ".hypothesis"}
DB = "docs/db-v2"


def check_files():
    version = (ROOT / "VERSION").read_text().strip()
    if not re.fullmatch(r"(?:0|[1-9]\d*)(?:\.(?:0|[1-9]\d*)){2}", version):
        raise ValueError("Invalid VERSION")
    if not re.search(r"^## " + re.escape(version) + r" · \d{4}-\d{2}-\d{2}$",
                     (ROOT / "CHANGELOG.md").read_text("utf8"), re.M):
        raise ValueError("Missing version entry in CHANGELOG.md")
    counts = Counter()
    csv.field_size_limit(8_000_000)
    for folder, dirs, names in os.walk(ROOT):
        dirs[:] = [d for d in dirs if d not in SKIP]
        for name in names:
            p = Path(folder, name)
            ext = p.suffix.lower()
            if name.startswith(".env") or ext in {".pem", ".key", ".sqlite", ".sqlite3", ".dump", ".pfx", ".db", ".p12"}:
                raise ValueError("Prohibited file type in snapshot")
            if ext not in {".md", ".json", ".jsonl", ".csv", ".mmd"}:
                continue
            counts[ext] += 1
            try:
                with p.open(encoding="utf-8-sig", newline="") as stream:
                    if ext == ".json":
                        json.load(stream)
                    elif ext == ".jsonl":
                        for row in stream:
                            json.loads(row)
                    elif ext == ".csv":
                        header = stream.readline()
                        sep = max(",;\t", key=header.count)
                        stream.seek(0)
                        rows = csv.reader(stream, delimiter=sep, strict=True)
                        width = len(next(rows))
                        if not width or any(len(row) != width for row in rows if row):
                            raise ValueError("Inconsistent CSV width")
                    elif ext == ".mmd":
                        header = next(line for line in stream if line.strip() and not line.lstrip().startswith("%%"))
                        if not re.fullmatch(r"erDiagram|flowchart \w+", header.strip()):
                            raise ValueError("Unexpected Mermaid header")
                    elif ext == ".md":
                        for link in re.findall(r"\[[^\]\n]*\]\(([^)\n]+)\)", stream.read()):
                            url = urlsplit(link.strip("<>"))
                            if len(url.scheme) == 1 or url.scheme == "file":
                                raise ValueError("Non-portable local link")
                            if not url.scheme and url.path:
                                target = (p.parent / unquote(url.path)).resolve()
                                if not target.is_relative_to(ROOT) or not target.exists():
                                    raise ValueError(f"Missing local target {url.path}")
                                counts["links"] += 1
            except Exception:
                print("Check failed in", p.relative_to(ROOT), file=sys.stderr)
                raise
    print(version, dict(counts), flush=True)


def check_stage10():
    # The historical script compares a Windows-sorted manifest byte for byte.
    # On a case-sensitive filesystem compare the same inventory by path.
    if os.name == "nt":
        run("stage-10/verify_artifacts.py")
        return
    stage = ROOT / "stage-10"
    manifest = stage / "SHA256SUMS.txt"
    expected = {p for p in stage.rglob("*") if p.is_file()
                and p != manifest and "__pycache__" not in p.parts}
    expected.update(ROOT / name for name in (
        "stage-03/fixture.json", "stage-07/checks7.csv", "stage-07/input/multilingual-e5-small.json",
        "stage-09/ingest.py", "stage-09/prototype.py", "stage-09/run.py",
        "stage-09/scenarios.py", "stage-09/schema.sql", "stage-09/fixtures/sources.json"))
    for entry in manifest.read_text("utf8").splitlines():
        digest, name = entry.split("  ", 1)
        p = ROOT / name
        if p not in expected or hashlib.sha256(p.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected or changed Stage 10 file: {name}")
        expected.remove(p)
    if expected:
        raise ValueError("Incomplete Stage 10 manifest")
    print("PASS: Stage 10 file inventory and hashes")


def run(*args, cwd="."):
    print(">", cwd, *args, flush=True)
    subprocess.run([sys.executable, "-B", *args], cwd=ROOT / cwd, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--full", action="store_true", help="Add schema validation and offline regression suites")
    args = parser.parse_args()
    if not __debug__ or os.environ.get("PYTHONOPTIMIZE"):
        raise SystemExit("Disable Python optimization to keep evidence assertions active")
    check_files()
    for number in (5, 6, 7):
        folder = ROOT / DB / f"stage-05/05-02-0{number}-adm"
        report = json.loads((folder / "verification.json").read_bytes())
        for name, digest in report["artifacts_sha256"].items():
            path = (folder / name).resolve()
            if not path.is_relative_to(folder) or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
                raise ValueError(f"ADM checksum mismatch: {name}")
    for line in (ROOT / "stage-07/retest.sha256").read_text("utf8").splitlines():
        digest, name = line.split("  ", 1)
        path = (ROOT / "stage-07" / name).resolve()
        if not path.is_relative_to(ROOT / "stage-07") or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError("Stage 7 checksum mismatch: " + name)
    for script in ("verify_results.py", "retest_report.py"):
        run("code/" + script, cwd="stage-07")
    run("stage-08/verify_links.py")
    run("stage-09/verify.py")
    check_stage10()
    run("stage-11/verify.py", "stage-11/evidence")
    for stage in ("stage-02", "stage-03"):
        run(f"{DB}/{stage}/validation/checksums.py", "--verify")
    run(f"{DB}/stage-01/evidence/tools/publication_preflight.py", "--check")
    if args.full:
        run(f"{DB}/stage-02/validation/validate_model.py")
        run(f"{DB}/stage-03/validation/validate_logical_model.py")
        os.environ["PYTEST_DISABLE_PLUGIN_AUTOLOAD"] = "1"
        for suite in ["stage-02/tests/test_artifacts.py", "stage-03/tests"]:
            run("-m", "pytest", "-q", "-p", "no:cacheprovider", f"{DB}/{suite}")
    print("OK", "full" if args.full else "base")


if __name__ == "__main__":
    main()

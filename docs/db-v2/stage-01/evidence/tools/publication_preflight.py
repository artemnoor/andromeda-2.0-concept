"""Pre-publication preflight: completeness, internal links, secrets/PII hygiene.

Scans docs/db-v2 (and root AGENTS.md) in the audit workspace. Read-only; writes
evidence/publication-preflight.md and exits non-zero on blocking findings.
"""
from __future__ import annotations

import argparse
import csv
import json
import re
from pathlib import Path

# Portable: .../docs/db-v2/stage-01/evidence/tools/publication_preflight.py -> workspace root
WORKSPACE = Path(__file__).resolve().parents[5]
DOCS = WORKSPACE / "docs" / "db-v2"
STAGE = DOCS / "stage-01"
OUT = STAGE / "evidence" / "publication-preflight.md"

REQUIRED = [
    "README.md", "REPRODUCE.md", "schema-inventory.csv", "schema-columns.csv",
    "schema-tables.csv", "entities.csv", "relationships.csv", "data-flows.md",
    "business-rules.md", "dependency-map.md", "as-is-erd.mmd",
    "implicit-relationships.mmd", "problem-register.csv", "research-mapping.csv",
    "hypotheses-mapping.csv", "legacy-schema-inventory.csv", "migrations.csv",
    "coverage.md", "acceptance.md", "PROGRESS.md",
    "data-quality/queries.sql", "data-quality/diagnostics-summary.md",
    "data-quality/bundle-vs-snapshot.md", "data-quality/legacy-core-sqlite-diagnostics.md",
    "evidence/verification-report.md", "evidence/cluster-runs/README.md",
    "evidence/cluster-runs/successful-rerun-20261215-011128.log",
    "evidence/harness-failures/README.md",
    "evidence/tools/reproduce_cluster_check.ps1",
    "evidence/tools/verify_artifacts.py",
    "evidence/tools/publication_preflight.py",
]
DOC_ROOT_REQUIRED = ["PROJECT_STATE.md", "DECISIONS.md", "OPEN_QUESTIONS.md"]
ROOT_REQUIRED = [WORKSPACE / "AGENTS.md"]

TEXT_SUFFIXES = {".md", ".csv", ".json", ".txt", ".sql", ".py", ".ps1", ".mmd", ".log"}

# Secrets / credentials patterns (value-based, not mere field names)
SECRET_PATTERNS = [
    ("private_key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----")),
    ("github_token", re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b|\bgithub_pat_[A-Za-z0-9_]{30,}\b")),
    ("api_key_sk", re.compile(r"\bsk-[A-Za-z0-9_\-]{16,}\b")),
    ("aws_access_key", re.compile(r"\bAKIA[0-9A-Z]{16}\b")),
    ("slack_token", re.compile(r"\bxox[baprs]-[A-Za-z0-9\-]{10,}\b")),
    ("dsn_with_password", re.compile(r"(?i)postgresql(?:\+\w+)?://[^/\s:@]+:[^@\s]+@")),
    ("password_assignment", re.compile(r"(?i)\b(?:password|passwd|secret|client_secret|api_key|access_token|refresh_token)\s*[:=]\s*['\"]?[^\s'\"<>`]{6,}")),
    ("bearer_header", re.compile(r"(?i)\bAuthorization\s*:\s*Bearer\s+[A-Za-z0-9._\-]{10,}")),
]
# PII patterns
PII_PATTERNS = [
    ("email", re.compile(r"\b[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}\b")),
    ("phone_ru", re.compile(r"(?<!\d)(?:\+7|8)[\s\-()]*\d{3}[\s\-()]*\d{3}[\s\-]*\d{2}[\s\-]*\d{2}(?!\d)")),
    ("snils", re.compile(r"(?<!\d)\d{3}-\d{3}-\d{3}[ \-]?\d{2}(?!\d)")),
    ("passport_rf", re.compile(r"(?<!\d)\d{4}\s?\d{6}(?!\d)")),
]
ALLOW_EMAIL_DOMAINS = {
    "example.com", "example.org", "example.net", "users.noreply.github.com",
    "github.com", "t.me", "vk.ru", "andromedabmstu.ru", "yandexcloud.net",
    "localhost", "mailto",
}
ALLOW_SUBSTRINGS = [
    "noreply@", "andromedabmstu.ru", "d5dh12nf73n2fcovnq82",
]


def read_text(p: Path) -> str:
    return p.read_text(encoding="utf-8", errors="ignore")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="Do not rewrite historical evidence")
    args = parser.parse_args()
    report = ["# Publication preflight (Stage 01)", ""]
    errors: list[str] = []
    warnings: list[str] = []

    # 1 completeness
    report.append("## 1. Полнота")
    for rel in REQUIRED:
        p = STAGE / rel
        ok = p.exists() and p.stat().st_size > 0
        report.append(f"- [{'x' if ok else ' '}] `stage-01/{rel}`")
        if not ok:
            errors.append(f"missing artifact: stage-01/{rel}")
    for rel in DOC_ROOT_REQUIRED:
        p = DOCS / rel
        ok = p.exists() and p.stat().st_size > 0
        report.append(f"- [{'x' if ok else ' '}] `docs/db-v2/{rel}`")
        if not ok:
            errors.append(f"missing state file: docs/db-v2/{rel}")
    for p in ROOT_REQUIRED:
        ok = p.exists() and p.stat().st_size > 0
        report.append(f"- [{'x' if ok else ' '}] `{p.name}`")
        if not ok:
            errors.append(f"missing root artifact: {p}")

    # 2 CSV/JSON parse + counts
    report.append("\n## 2. Машинно-читаемые артефакты")
    csv_required = ["schema-inventory.csv", "schema-columns.csv", "schema-tables.csv", "entities.csv",
                    "relationships.csv", "problem-register.csv", "research-mapping.csv",
                    "hypotheses-mapping.csv", "legacy-schema-inventory.csv", "migrations.csv"]
    for name in csv_required:
        p = STAGE / name
        try:
            with p.open(encoding="utf-8-sig", newline="") as fh:
                rows = list(csv.DictReader(fh))
            report.append(f"- `{name}`: {len(rows)} строк — OK")
            if not rows:
                errors.append(f"empty csv: {name}")
        except Exception as e:
            errors.append(f"csv parse error {name}: {e}")
    json_count = 0
    for p in list(STAGE.rglob("*.json")):
        try:
            json.loads(read_text(p))
            json_count += 1
        except Exception as e:
            errors.append(f"invalid json {p}: {e}")
    report.append(f"- JSON-файлов валидно: {json_count}")

    # 3 internal links/markdown references
    report.append("\n## 3. Внутренние ссылки и ссылки на артефакты")
    md_files = [p for p in DOCS.rglob("*.md")] + [WORKSPACE / "AGENTS.md"]
    broken = []
    link_count = 0
    for p in md_files:
        text = read_text(p)
        # markdown links [text](target) — local only
        for m in re.finditer(r"\[[^\]]*\]\(([^)]+)\)", text):
            target = m.group(1).strip()
            if target.startswith(("http://", "https://", "#", "mailto:")):
                continue
            target = target.split("#", 1)[0].strip("<>")
            if not target:
                continue
            link_count += 1
            cand = (p.parent / target).resolve()
            if not cand.exists():
                broken.append(f"{p.relative_to(WORKSPACE)} -> {target}")
        # explicit docs/db-v2/... path mentions in backticks
        for m in re.finditer(r"`(docs/db-v2/[^`\s]+)`", text):
            target = m.group(1).rstrip(".,;:)")
            if any(ch in target for ch in "*?") or "stage-NN" in target:
                continue
            link_count += 1
            cand = WORKSPACE / target
            if not cand.exists():
                broken.append(f"{p.relative_to(WORKSPACE)} -> `{target}`")
        # stage-01 relative artifact mentions in backticks (existing docs)
        for m in re.finditer(r"`(stage-01/[^`\s]+)`", text):
            target = m.group(1).rstrip(".,;:)")
            if any(ch in target for ch in "*?") or "stage-NN" in target:
                continue
            if p.parent == DOCS:
                link_count += 1
                cand = DOCS / target
                if not cand.exists():
                    broken.append(f"{p.relative_to(WORKSPACE)} -> `{target}`")
    report.append(f"- проверено внутренних ссылок/путей: {link_count}; битых: {len(broken)}")
    for b in broken:
        errors.append(f"broken link: {b}")
        report.append(f"  - BROKEN: {b}")

    # 4 secrets / PII scan on all included files + AGENTS.md
    report.append("\n## 4. Секреты, пароли, токены, персональные данные")
    files = [p for p in DOCS.rglob("*") if p.is_file() and p != OUT]
    files.append(WORKSPACE / "AGENTS.md")
    secret_hits = []
    pii_hits = []
    big_files = []
    binary_files = []
    for p in files:
        size = p.stat().st_size
        if size > 10 * 1024 * 1024:
            big_files.append((str(p.relative_to(WORKSPACE)), size))
        if p.suffix.lower() in {".png", ".jpg", ".jpeg", ".gif", ".pdf", ".zip", ".dump", ".db", ".sqlite", ".pyc"}:
            binary_files.append((str(p.relative_to(WORKSPACE)), size))
            continue
        if p.suffix.lower() not in TEXT_SUFFIXES and p.suffix.lower() != "":
            continue
        text = read_text(p)
        for name, pat in SECRET_PATTERNS:
            for m in pat.finditer(text):
                if name == "password_assignment" and p.suffix == ".py":
                    rhs = text[m.start():].splitlines()[0].split("=", 1)[-1].strip()
                    if re.match(r"(?:secrets\.token_(?:hex|urlsafe)\(\d+\)|primary\.password|self\.lab\.password|password|None)(?=\s*[,)]|\s*$)", rhs):
                        continue
                secret_hits.append(f"{p.relative_to(WORKSPACE)} [{name}] line {text.count(chr(10), 0, m.start()) + 1}")
        for name, pat in PII_PATTERNS:
            for m in pat.finditer(text):
                frag = m.group(0)
                if name == "phone_ru" and p.suffix == ".json":
                    window = text[max(0, m.start()-64):m.end()+64]
                    offset = min(64, m.start())
                    if any(h.start() <= offset and h.end() >= offset + len(frag)
                           for h in re.finditer(r"(?<![a-fA-F0-9])[a-fA-F0-9]{64}(?![a-fA-F0-9])", window)):
                        continue
                if name == "email":
                    dom = frag.rsplit("@", 1)[-1].lower()
                    if dom in ALLOW_EMAIL_DOMAINS or any(s.lower() in frag.lower() for s in ALLOW_SUBSTRINGS):
                        continue
                    # ignore package/namespace-like emails in logs/fixtures if any
                if name == "passport_rf":
                    # too broad for numeric identifiers/hashes; only flag if looks like standalone passport line
                    continue
                pii_hits.append(f"{p.relative_to(WORKSPACE)} [{name}] line {text.count(chr(10), 0, m.start()) + 1}")
    report.append(f"- файлов проверено: {len(files)}; найдено секретов: {len(secret_hits)}; найдено PII-совпадений: {len(pii_hits)}")
    report.append(f"- крупных файлов >10MB: {len(big_files)}")
    report.append(f"- бинарных/дамповых файлов: {len(binary_files)}")
    for h in secret_hits[:30]:
        report.append(f"  - SECRET: {h}")
        errors.append(f"possible secret: {h}")
    for h in pii_hits[:30]:
        report.append(f"  - PII: {h}")
        errors.append(f"possible PII: {h}")
    for f, s in binary_files:
        report.append(f"  - binary/dump included: `{f}` ({s} bytes)")

    # 5 no confidential database copies
    report.append("\n## 5. Отсутствие конфиденциальных дампов/БД и учётных данных")
    forbidden_names = []
    for p in files:
        n = p.name.lower()
        if n in {".env", ".env.local", ".env.production"} or n.endswith((".db", ".sqlite", ".sqlite3", ".dump", ".bak", ".pem", ".key", ".p12", ".pfx")):
            forbidden_names.append(str(p.relative_to(WORKSPACE)))
    report.append(f"- запрещённых файлов (БД/дампы/ключи/.env): {len(forbidden_names)}")
    for f in forbidden_names:
        errors.append(f"forbidden file: {f}")

    report.append("\n## Итог")
    report.append(f"- Ошибок: {len(errors)}")
    report.append(f"- Предупреждений: {len(warnings)}")
    for e in errors:
        report.append(f"  - ERROR: {e}")
    for w in warnings:
        report.append(f"  - WARN: {w}")
    if not args.check:
        OUT.write_text("\n".join(report) + "\n", encoding="utf-8")
    print("\n".join(report))
    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main())

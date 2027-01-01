"""Verify Stage 01 artifacts, counts, CSV integrity, references and secret hygiene."""
from __future__ import annotations

import csv
import json
import re
from pathlib import Path

STAGE = Path(__file__).resolve().parents[2]
EV = STAGE / "evidence"
REPO = Path.home() / Path(r"Documents\ChatGPT\Andromeda_backend_performance")
OLD_ROOT = Path.home() / Path(r"Documents\ChatGPT\Andromeda\old-version-of-bd\andromeda-reference")
D_ROOT = Path(r"D:\Andromeda")
CAMPUS = Path.home() / Path(r"Documents\ChatGPT\Andromeda_stud")
RESEARCH = Path.home() / Path(r"Documents\ChatGPT\бд_андромеда 2")

REQUIRED = [
    "README.md", "REPRODUCE.md", "schema-inventory.csv", "entities.csv", "relationships.csv",
    "data-flows.md", "business-rules.md", "dependency-map.md", "as-is-erd.mmd",
    "implicit-relationships.mmd", "problem-register.csv", "research-mapping.csv",
    "hypotheses-mapping.csv", "coverage.md", "acceptance.md", "PROGRESS.md",
    "data-quality/queries.sql", "data-quality/diagnostics-summary.md",
    "data-quality/bundle-vs-snapshot.md", "evidence/verification-report.md",
    "evidence/publication-preflight.md", "evidence/cluster-runs/README.md",
    "evidence/cluster-runs/successful-rerun-20261215-011128.log",
    "evidence/schema-head-a419d3e81b7c/metadata.json",
]

REF_CHECKS = [
    (REPO, "services/ingestion/src/andromeda_parser/cli.py", "def _parser"),
    (REPO, "services/ingestion/src/andromeda_parser/ingest.py", "def capture_sources"),
    (REPO, "services/ingestion/src/andromeda_parser/ingest.py", "def parse_capture"),
    (REPO, "services/ingestion-cli/src/andromeda_ingestion_cli/proposal_workflow.py", "def register_candidate_bundle"),
    (REPO, "services/ingestion-cli/src/andromeda_ingestion_cli/proposal_workflow.py", "def review_candidate_bundle"),
    (REPO, "services/ingestion-cli/src/andromeda_ingestion_cli/proposal_workflow.py", "def publication_commands"),
    (REPO, "services/ingestion/src/andromeda/ingestion/universities/bmstu/capture.py", "class BmstuSource"),
    (REPO, "services/ingestion/src/andromeda/ingestion/universities/bmstu/capture.py", "def _capture_live"),
    (REPO, "services/ingestion/src/andromeda/ingestion/universities/bmstu/adapter.py", "class BmstuUniversityAdapter"),
    (REPO, "services/api/src/andromeda_api/cli.py", "def run_database_upgrade"),
    (REPO, "services/api/src/andromeda_api/application/importer/cli.py", "def execute_bundle_import"),
    (REPO, "services/api/src/andromeda_api/application/importer/persistence.py", "def run_bundle_import"),
    (REPO, "services/api/src/andromeda_api/application/importer/mapping.py", "DATASET_MAPPING_REGISTRY"),
    (REPO, "services/api/src/andromeda_api/application/importer/mapping.py", "def project_bundle"),
    (REPO, "services/api/src/andromeda_api/application/importer/mapping.py", "def stable_uuid"),
    (REPO, "services/api/src/andromeda_api/application/publication.py", "class PublicationApplicationService"),
    (REPO, "services/api/src/andromeda_api/application/publication.py", "def publish_reviewed_bundle"),
    (REPO, "services/api/src/andromeda_api/application/publication.py", "def _validate_proposal_bundle_binding"),
    (REPO, "services/api/src/andromeda_api/application/proposals.py", "class ProposalApplicationService"),
    (REPO, "services/api/src/andromeda_api/application/proposals.py", "class TrustedInternalCLIProposalAuthorization"),
    (REPO, "services/api/src/andromeda_api/application/queries.py", "class AcademicDataQueries"),
    (REPO, "services/api/src/andromeda_api/application/queries.py", "def _prefetch_shared_offering_programs"),
    (REPO, "services/api/src/andromeda_api/dependencies/queries.py", "def get_queries"),
    (REPO, "services/api/src/andromeda_api/main.py", "def create_app"),
    (REPO, "services/api/src/andromeda_api/routers/v1.py", "def place_quotas"),
    (REPO, "services/api/src/andromeda_api/routers/v1.py", "def data_gaps"),
    (REPO, "packages/db/src/andromeda_db/repositories/release_publication.py", "def publish_projection"),
    (REPO, "packages/db/src/andromeda_db/repositories/release_publication.py", "def _record_failed_batch"),
    (REPO, "packages/db/src/andromeda_db/repositories/release_lifecycle.py", "def rollback_release"),
    (REPO, "packages/db/src/andromeda_db/repositories/release_lifecycle.py", "def adopt_legacy_archive"),
    (REPO, "packages/db/src/andromeda_db/repositories/proposals.py", "class SQLAlchemyProposalRepository"),
    (REPO, "packages/db/src/andromeda_db/repositories/proposals.py", "def canonical_target_tables"),
    (REPO, "packages/db/src/andromeda_db/repositories/read_repository.py", "class SQLAlchemyAcademicDataReadRepository"),
    (REPO, "packages/db/src/andromeda_db/repositories/read_repository.py", "EVIDENCE_BRIDGES"),
    (REPO, "packages/db/src/andromeda_db/repositories/classification.py", "def persist_classification_batch"),
    (REPO, "packages/db/src/andromeda_db/connection.py", "def verify_server_identity"),
    (REPO, "packages/db/src/andromeda_db/settings.py", "def load_database_settings"),
    (REPO, "packages/db/src/andromeda_db/revisions.py", "SERVICE_SCHEMA_HEAD"),
    (REPO, "packages/db/src/andromeda_db/migration_config.py", "def build_alembic_config"),
    (REPO, "packages/release-bundles/src/andromeda_release_bundles/bundle.py", "ALLOWED_STORAGE_STATUSES"),
    (REPO, "platform/directus/metadata/apply_metadata.py", "def _validate_metadata_target"),
    (REPO, "apps/web-react-poc/src/shared/api/client.ts", "export async function loadCatalog"),
    (REPO, "apps/web-react-poc/src/shared/api/client.ts", "export async function listStudyPlans"),
    (REPO, "apps/web-react-poc/src/shared/api/client.ts", "export async function getStudyPlanItems"),
    (REPO, "apps/web-react-poc/src/shared/api/client.ts", "export function assertSingleRelease"),
    (REPO, "apps/web-react-poc/src/features/catalog/admission-api.ts", "export async function getProgramAdmission"),
    (REPO, "apps/web-react-poc/src/features/catalog/admission-model.ts", "function selectRelatedPools"),
    (REPO, "apps/web-react-poc/src/features/catalog/admission-model.ts", "function quotaMatchesProgram"),
    (REPO, "apps/web-react-poc/src/features/catalog/admission-model.ts", "export function buildAdmissionSummary"),
    (REPO, "apps/web-react-poc/src/features/prof-test/api.ts", "export async function loadProfTestData"),
    (REPO, "apps/web-react-poc/src/features/prof-test/session.ts", "export function readProfTestSession"),
    (REPO, "apps/web-react-poc/src/features/prof-test/session.ts", "export function saveProfTestSession"),
    (REPO, "apps/web-react-poc/src/features/comparison/api.ts", "export async function loadProgramComparison"),
    (REPO, "apps/web-react-poc/src/shared/analytics/analytics.ts", "export function trackEvent"),
    (REPO, "apps/web-react-poc/src/shared/browser-state/storage.ts", "MAX_COMPARE_PROGRAMS"),
    (REPO, "apps/web-react-poc/src/features/catalog/catalog-search.tsx", "export function CatalogSearch"),
    (OLD_ROOT, "services/academic-data/migrations/versions/f4d2c8a10e7b_guard_committed_release_data.py", "PROTECTED_RELEASE_TABLES"),
    (OLD_ROOT, "backend/alembic/versions/0022_ingestion_concurrency.py", "revision = \"0022_ingestion_concurrency\""),
    (D_ROOT, "backend/db/schema.sql", "CREATE TABLE directions"),
    (D_ROOT, "docs/DATABASE_DECISIONS.md", "promotion_level"),
    (CAMPUS, "campus/db/models.py", "metadata = MetaData()"),
    (CAMPUS, "migrations/versions/e958071110f5_initial.py", "revision"),
    (RESEARCH, "stage-02/README.md", "21"),
    (RESEARCH, "stage-03/checks.csv", "T01"),
    (RESEARCH, "stage-07/current.csv", "H01.1"),
    (RESEARCH, "stage-07/checks7.csv", "S19"),
    (RESEARCH, "stage-11/decision.md", "PostgreSQL"),
]


def read_csv(path: Path) -> list[dict]:
    with path.open(encoding="utf-8-sig", newline="") as fh:
        return list(csv.DictReader(fh))


def main() -> int:
    report = ["# Отчёт о проверке артефактов и ссылок Stage 01", ""]
    errors: list[str] = []
    warnings: list[str] = []

    # 1 required files
    report.append("## 1. Обязательные файлы")
    for rel in REQUIRED:
        p = STAGE / rel
        ok = p.exists() and p.stat().st_size > 0
        report.append(f"- [{'x' if ok else ' '}] `{rel}` ({p.stat().st_size if p.exists() else 0} bytes)")
        if not ok:
            errors.append(f"missing/empty required artifact: {rel}")

    # 2 CSV integrity
    report.append("\n## 2. CSV-артефакты")
    csv_files = ["schema-inventory.csv", "schema-columns.csv", "schema-tables.csv", "entities.csv",
                 "relationships.csv", "problem-register.csv", "research-mapping.csv",
                 "hypotheses-mapping.csv", "legacy-schema-inventory.csv", "migrations.csv"]
    tables = {}
    for name in csv_files:
        p = STAGE / name
        if not p.exists():
            errors.append(f"missing csv: {name}")
            continue
        rows = read_csv(p)
        tables[name] = rows
        headers = list(rows[0].keys()) if rows else []
        report.append(f"- `{name}`: {len(rows)} строк, {len(headers)} колонок")
        if not rows:
            errors.append(f"empty csv: {name}")
        if any(not h for h in headers):
            errors.append(f"empty header in {name}")

    # unique IDs
    for name, id_field in [("schema-inventory.csv", "object_id"), ("entities.csv", "entity_id"),
                           ("relationships.csv", "rel_id"), ("problem-register.csv", "problem_id"),
                           ("research-mapping.csv", "scenario_id"), ("hypotheses-mapping.csv", "hypothesis_id")]:
        rows = tables.get(name, [])
        ids = [r.get(id_field) for r in rows]
        dup = len(ids) - len(set(ids))
        if dup:
            errors.append(f"duplicate ids in {name}: {dup}")
        report.append(f"- `{name}`: уникальных ID {len(set(ids))}, дублей {dup}")

    # 3 schema counts vs metadata
    report.append("\n## 3. Сверка schema-inventory с метаданными head")
    meta = json.loads((EV / "schema-head-a419d3e81b7c/metadata.json").read_text(encoding="utf-8"))
    inv = tables.get("schema-inventory.csv", [])
    from collections import Counter
    by_type = Counter(r["object_type"] for r in inv)
    meta_counts = {
        "schema": len([s for s in meta["schemas"]]),
        "table": len([t for t in meta["tables"] if t["schema_name"] == "public" and t["relkind"] == "table"]),
        "view": len([t for t in meta["tables"] if t["schema_name"] == "academic_read"]),
        "read_model_table": len([t for t in meta["tables"] if t["schema_name"] == "directus_read"]),
        "column": len([c for c in meta["columns"] if c["table_schema"] == "public"]),
        "constraint": len([c for c in meta["constraints"] if c["schema_name"] == "public"]),
        "index": len([i for i in meta["indexes"] if i["schema_name"] == "public"]),
        "trigger": len([t for t in meta["triggers"] if t["schema_name"] == "public"]),
        "function": len([f for f in meta["functions"] if f["function_name"].startswith(("academic_data_", "refresh_directus_"))]),
        "role": len([r for r in meta["roles"] if r["rolname"].startswith("andromeda_")]),
        "migration": len(tables.get("migrations.csv", [])),
    }
    for k, v in meta_counts.items():
        actual = by_type.get(k, 0)
        ok = actual == v
        report.append(f"- `{k}`: inventory={actual}, metadata={v} {'OK' if ok else 'MISMATCH'}")
        if not ok:
            errors.append(f"schema-inventory count mismatch {k}: {actual} vs {v}")
    # every public table in schema-tables
    st_names = {r["table_name"] for r in tables.get("schema-tables.csv", []) if r["kind"] == "base_table"}
    pub_tables = {t["table_name"] for t in meta["tables"] if t["schema_name"] == "public" and t["relkind"] == "table"}
    if st_names != pub_tables:
        errors.append(f"schema-tables mismatch: missing={sorted(pub_tables-st_names)}, extra={sorted(st_names-pub_tables)}")
    else:
        report.append(f"- все {len(pub_tables)} public-таблиц присутствуют в schema-tables.csv")
    # migrations files match
    migration_files = sorted(p.name for p in (REPO / "packages/db/migrations/versions").glob("*.py"))
    mig_rows = tables.get("migrations.csv", [])
    if len(mig_rows) != len(migration_files):
        errors.append(f"migrations count {len(mig_rows)} != files {len(migration_files)}")
    else:
        report.append(f"- migrations.csv покрывает все {len(migration_files)} файлов Alembic")
    # FK count
    fk_count = len([c for c in meta["constraints"] if c["schema_name"] == "public" and c["constraint_type"] == "f"])
    rel_fk = len([r for r in tables.get("relationships.csv", []) if r["system"] == "andromeda-academic@1183cfc" and r["relation_kind"] == "explicit_fk"])
    report.append(f"- FK текущей схемы: metadata={fk_count}, relationships.csv={rel_fk}")
    if fk_count != rel_fk:
        errors.append(f"FK count mismatch: {fk_count} vs {rel_fk}")

    # 4 research mapping
    report.append("\n## 4. Сопоставление с исследованием")
    rm = tables.get("research-mapping.csv", [])
    hm = tables.get("hypotheses-mapping.csv", [])
    report.append(f"- сценариев: {len(rm)} (ожидается 87), гипотез: {len(hm)} (ожидается 48)")
    if len(rm) != 87:
        errors.append(f"research-mapping rows {len(rm)} != 87")
    if len(hm) != 48:
        errors.append(f"hypotheses-mapping rows {len(hm)} != 48")
    problem_ids = {r["problem_id"] for r in tables.get("problem-register.csv", [])}
    known_classes = {f"К{i:02d}" for i in range(1, 22)}
    for row in tables.get("problem-register.csv", []):
        if row["class_code"] not in known_classes:
            errors.append(f"unknown class {row['class_code']} in {row['problem_id']}")
    for fname, rows in [("problem-register.csv", tables.get("problem-register.csv", [])),
                        ("research-mapping.csv", rm), ("hypotheses-mapping.csv", hm)]:
        for r in rows:
            for pid in [x for x in re.split(r"[;,]", r.get("related_problem_ids", "")) if x.strip()]:
                pid = pid.strip()
                if pid and pid not in problem_ids:
                    errors.append(f"{fname} references unknown {pid}")
    report.append(f"- problem-register: {len(problem_ids)} проблем; ссылки на проблемы проверены")

    # 5 file/function references
    report.append("\n## 5. Проверка ссылок на файлы и функции")
    ref_rows = []
    for root, rel, symbol in REF_CHECKS:
        p = root / rel
        exists = p.exists()
        found = False
        if exists and p.is_file():
            try:
                text = p.read_text(encoding="utf-8", errors="ignore")
                found = symbol in text
            except OSError:
                pass
        ok = exists and found
        ref_rows.append({"root": str(root), "file": rel, "symbol": symbol, "exists": exists, "symbol_found": found, "ok": ok})
        if not ok:
            errors.append(f"reference missing: {root / rel} :: {symbol} (exists={exists}, symbol={found})")
    with (EV / "file-reference-check.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["root", "file", "symbol", "exists", "symbol_found", "ok"])
        w.writeheader()
        w.writerows(ref_rows)
    report.append(f"- проверено ссылок: {len(ref_rows)}, успешно: {sum(1 for r in ref_rows if r['ok'])}, ошибок: {sum(1 for r in ref_rows if not r['ok'])}")

    # 6 CJK / secrets / mermaid
    report.append("\n## 6. Гигиена артефактов, Mermaid, секреты")
    cjk = re.compile(r"[\u4e00-\u9fff]")
    all_md_csv = [p for p in STAGE.rglob("*") if p.is_file() and p.suffix in {".md", ".csv", ".mmd", ".json", ".txt"} and "node_modules" not in p.parts]
    cjk_hits = []
    secret_hits = []
    secret_patterns = [
        re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
        re.compile(r"(?i)(password|passwd|secret|token)\s*[:=]\s*['\"]?[A-Za-z0-9_\-]{8,}"),
        re.compile(r"(?i)postgresql(?:\+\w+)?://[^/\s:]+:[^@\s]+@"),
    ]
    for p in all_md_csv:
        try:
            text = p.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        if cjk.search(text):
            cjk_hits.append(str(p.relative_to(STAGE)))
        for pat in secret_patterns:
            for m in pat.finditer(text):
                # allow documented role/hash identifiers like password_hash (no =/)
                frag = m.group(0)
                if "password_hash" in frag or "password_min" in frag:
                    continue
                secret_hits.append(f"{p.relative_to(STAGE)}: {frag[:60]}")
    if cjk_hits:
        errors.append(f"CJK characters in artifacts: {cjk_hits}")
    report.append(f"- CJK-символы: {len(cjk_hits)} файлов")
    if secret_hits:
        errors.append(f"possible secrets found: {secret_hits[:5]}")
    report.append(f"- потенциальные секреты по шаблонам: {len(secret_hits)}")
    for mmd in ["as-is-erd.mmd", "implicit-relationships.mmd"]:
        text = (STAGE / mmd).read_text(encoding="utf-8")
        ok = text.strip().startswith("%%") and "erDiagram" in text and ("--" in text or ".." in text)
        report.append(f"- `{mmd}`: базовая проверка Mermaid {'OK' if ok else 'FAIL'}")
        if not ok:
            errors.append(f"mermaid basic check failed: {mmd}")

    # 7 json validity
    report.append("\n## 7. JSON-артефакты")
    for p in list(EV.rglob("*.json")) + list((STAGE / "data-quality").glob("*.json")):
        try:
            json.loads(p.read_text(encoding="utf-8"))
        except Exception as e:
            errors.append(f"invalid json {p}: {e}")
    report.append(f"- проверено JSON-файлов: {len(list(EV.rglob('*.json')) + list((STAGE / 'data-quality').glob('*.json')))}")

    report.append("\n## Итог")
    report.append(f"- Ошибок: {len(errors)}")
    report.append(f"- Предупреждений: {len(warnings)}")
    for e in errors:
        report.append(f"  - ERROR: {e}")
    for w in warnings:
        report.append(f"  - WARN: {w}")
    (EV / "verification-report.md").write_text("\n".join(report) + "\n", encoding="utf-8")
    print("\n".join(report))
    return 0 if not errors else 1


if __name__ == "__main__":
    raise SystemExit(main())

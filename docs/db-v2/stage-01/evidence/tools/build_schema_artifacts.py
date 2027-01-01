"""Build schema inventory artifacts for Stage 01 from captured metadata.

Inputs:
- evidence/schema-head-a419d3e81b7c/metadata.json (current monorepo head, temp PG17 cluster)
- data-quality/local-db-metadata-de41afbb52c8.json (safe local copy v3 snapshot)
- repository source files (read-only)
"""
from __future__ import annotations

import csv
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

REPO = Path.home() / Path(r"Documents\ChatGPT\Andromeda_backend_performance")
STAGE = Path(__file__).resolve().parents[2]
EVIDENCE = STAGE / "evidence"
DQ = STAGE / "data-quality"
HEAD_META = EVIDENCE / "schema-head-a419d3e81b7c" / "metadata.json"
LOCAL_META = DQ / "local-db-metadata-de41afbb52c8.json"
SHA = "1183cfcdee9e6673824720daddf6d68b12d897a8"
SNAPSHOT_REV = "de41afbb52c8"
HEAD_REV = "a419d3e81b7c"

# Table purposes (Russian, concise, evidence-based from ORM/migrations/docs).
PURPOSE: dict[str, str] = {
    "academic_data_alembic_version": "Служебная таблица версии Alembic (единственная строка); не входит в ORM.",
    "achievement_evidence": "Мост: individual_achievement_policies ↔ source_evidence (typed evidence).",
    "active_data_release": "Указатель активного выпуска (slot_key='active', release_id, activated_at); singleton-слот.",
    "admission_campaigns": "Приёмные кампании вуза: год, уровень образования, вид кампании, название, примечание.",
    "admission_document_evidence": "Мост: admission_documents ↔ source_evidence.",
    "admission_document_page_evidence": "Мост: admission_document_pages ↔ source_evidence.",
    "admission_document_pages": "Страницы приёмных документов: номер страницы, текст/извлечение, ссылка на документ.",
    "admission_documents": "Приёмные документы (приказы/правила/приложения): URL, тип, область, метаданные.",
    "admission_exams": "Справочник вступительных испытаний (код, название).",
    "admission_requirement_nodes": "Узлы булева дерева требований: operator/exam, AND/OR/AT_LEAST, минимальные баллы.",
    "admission_requirement_sets": "Наборы требований к поступлению (направление, категория абитуриента, дерево, период).",
    "admission_result_source_evidence": "Мост: admission_result_sources ↔ source_evidence.",
    "admission_result_sources": "Источники результатов зачисления/приказов; данные о сохранении/хэше.",
    "admission_statistic_evidence": "Мост: admission_statistics ↔ source_evidence.",
    "admission_statistics": "Статистика приёмной кампании: баллы/статусы по направлению, финансированию, форме; admitted_count (head).",
    "calendar_event_evidence": "Мост: campaign_calendar_events ↔ source_evidence.",
    "campaign_calendar_events": "Календарные события приёмной кампании (даты/этапы/сроки).",
    "campaign_evidence": "Мост: admission_campaigns ↔ source_evidence.",
    "catalog_course_evidence": "Мост: catalog_courses ↔ source_evidence.",
    "catalog_courses": "Курсы/дисциплины каталога образовательной программы (название, описание, статус).",
    "competition_pool_evidence": "Мост: competition_pools ↔ source_evidence.",
    "competition_pool_offerings": "M:N связь конкурсного пула и предложения приёма (offering_competes_in_pool).",
    "competition_pools": "Конкурсные пулы: места, вид финансирования, квота, область (offering/direction/target), организация-цель.",
    "curriculum_evidence": "Мост: curriculum_items ↔ source_evidence.",
    "curriculum_items": "Строки учебных планов: дисциплина, семестр, часы, ЗЕТ, форма контроля, кафедра, источник.",
    "data_release_bundle_artifacts": "Неизменяемый архив исходного bundle (bytea, SHA-256, формат) для выпуска.",
    "data_releases": "Неизменяемые выпуски академических данных: ключ, digest, mapper/schema revision, статус.",
    "department_evidence": "Мост: departments ↔ source_evidence.",
    "departments": "Кафедры/подразделения вуза: official_code, название, факультет, кампус.",
    "direction_department_evidence": "Мост: direction_departments ↔ source_evidence.",
    "direction_departments": "M:N связь направления и кафедры с типом отношения из источника.",
    "direction_evidence": "Мост: directions ↔ source_evidence.",
    "directions": "Направления подготовки: код, название, описание, степень/срок, каталог-ссылки.",
    "educational_program_departments": "M:N связь образовательной программы и кафедры; relation_type и verification_status.",
    "educational_programs": "Образовательные программы/профили: код, название, направление, кампус, ссылки каталога.",
    "exam_evidence": "Мост: admission_exams ↔ source_evidence.",
    "funding_type_evidence": "Мост: funding_types ↔ source_evidence.",
    "funding_types": "Справочник видов финансирования (budget/paid).",
    "historical_admission_statistics": "Историческая статистика приёма по годам: баллы, количество, область, кампус.",
    "historical_statistic_evidence": "Мост: historical_admission_statistics ↔ source_evidence.",
    "import_batches": "Журнал импортов/публикаций: статус, digest bundle, mapper, row_counts, идемпотентность.",
    "individual_achievement_policies": "Политики индивидуальных достижений: баллы, требуемые документы, строка источника.",
    "manual_review_evidence": "Мост: manual_review_items ↔ source_evidence.",
    "manual_review_items": "Очередь ручной проверки: неоднозначные ссылки, конфликты, пробелы источников.",
    "migration_audit": "Аудит операций миграции (revision, operation, applied_at).",
    "offering_evidence": "Мост: program_offerings ↔ source_evidence.",
    "offering_requirement_evidence": "Мост: offering_requirement_links ↔ source_evidence.",
    "offering_requirement_links": "Связь предложения приёма с набором требований (relation_type).",
    "place_quota_assertions": "Явные утверждения о квотах мест (pool_id/funding/quota/places); в снимке 0 строк.",
    "place_quota_evidence": "Мост: place_quota_assertions ↔ source_evidence.",
    "pool_offering_evidence": "Мост: competition_pool_offerings ↔ source_evidence.",
    "program_department_evidence": "Мост: educational_program_departments ↔ source_evidence.",
    "program_evidence": "Мост: educational_programs ↔ source_evidence.",
    "program_offerings": "Предложения приёма: кампания, направление, программа, кафедра, форма, год, статус сопоставления.",
    "proposal_events": "Неизменяемая история переходов/решений предложений (append-only trigger).",
    "proposal_evidence_refs": "Ссылки на свидетельства в ревизиях предложений (artifact key, locator, SHA-256).",
    "proposal_revisions": "Неизменяемые ревизии предложений: payload JSONB, SHA-256, целевой dataset/key, базовый выпуск.",
    "proposals": "Заголовок агрегата предложения: статус, версия, автор, текущая ревизия, опубликованный выпуск.",
    "quota_type_evidence": "Мост: quota_types ↔ source_evidence.",
    "quota_types": "Справочник типов квот (общая, особая, отдельная, целевая и т.п.).",
    "release_activation_events": "История активаций/откатов выпусков (append-only).",
    "requirement_node_evidence": "Мост: admission_requirement_nodes ↔ source_evidence.",
    "requirement_set_evidence": "Мост: admission_requirement_sets ↔ source_evidence.",
    "rule_pack_versions": "Версии правил/политик (scope, статус, checksum, период действия) — в снимке пусто.",
    "rule_packs": "Справочник наборов правил (rule packs) — задел, в снимке пусто.",
    "rule_scopes": "Области действия правил (вуз, кампания, направление и т.п.) — в снимке пусто.",
    "service_metadata": "Key-value метаданные сервиса.",
    "source_artifacts": "Исходные артефакты (URL, fetch time, SHA-256, byte size, storage_status).",
    "source_evidence": "Свидетельства источника: artifact, field_path, locator, claim, verification_status, observed_at.",
    "source_observations": "Сырые нормализованные записи (JSONB payload) по dataset_name и артефакту.",
    "source_relationship_evidence": "Мост: source_relationships ↔ source_evidence.",
    "source_relationships": "Явные связи между внешними ключами записей (relation_type, source_key, target_key).",
    "study_plan_evidence": "Мост: study_plans ↔ source_evidence.",
    "study_plans": "Учебные планы: профиль, год, статус парсинга, часы, семестры, URL документа.",
    "subject_classification_runs": "Запуски классификатора Jev: версии, хэши входов, стоимость, статус (append-only).",
    "subject_classifications": "Факты классификации предметов по 16 категориям (confidence, probabilities, review_status).",
    "subject_taxonomies": "Версии таксономии предметных областей (append-only).",
    "subject_taxonomy_categories": "Категории таксономии (код, название, определение, порядок) (append-only).",
    "tuition_assertions": "Утверждения о стоимости обучения: сумма, валюта, учебный год, категория, кампус, период.",
    "tuition_evidence": "Мост: tuition_assertions ↔ source_evidence.",
    "universities": "Вузы: official_code, название, город, сайт, примечание об идентичности.",
    "university_evidence": "Мост: universities ↔ source_evidence.",
}

USAGE_FAMILY: dict[str, str] = {
    "core_read": "Читается API /api/v1 через read_repository (active release); пишется mapper/publish_projection.",
    "bridge": "Пишется mapper; читается как evidence_refs в API (bridges) и Directus.",
    "proposal": "Пишется/читается application services proposals + CLI; HTTP-маршрутов записи нет.",
    "release": "Управляется publish_projection / release_lifecycle / DB triggers; читается /api/v1/release, /health.",
    "source": "Пишется mapper; читается API/Directus как источник и evidence (raw observations не отдаются публично).",
    "classification": "Пишется classification importer (append-only); читается API /subject-taxonomies и проекциями.",
    "service": "Служебная/аудит; не является предметным API.",
}

USAGE_BY_TABLE: dict[str, str] = {}
for t in ["universities", "directions", "departments", "direction_departments",
          "educational_programs", "educational_program_departments", "catalog_courses",
          "study_plans", "curriculum_items", "admission_campaigns", "campaign_calendar_events",
          "funding_types", "quota_types", "program_offerings", "competition_pools",
          "competition_pool_offerings", "place_quota_assertions", "admission_exams",
          "admission_requirement_sets", "admission_requirement_nodes", "offering_requirement_links",
          "tuition_assertions", "historical_admission_statistics", "admission_statistics",
          "individual_achievement_policies", "admission_documents", "admission_document_pages",
          "admission_result_sources", "manual_review_items"]:
    USAGE_BY_TABLE[t] = USAGE_FAMILY["core_read"]
for t in PURPOSE:
    if t.endswith("_evidence") and t not in {"source_evidence"}:
        USAGE_BY_TABLE[t] = USAGE_FAMILY["bridge"]
for t in ["proposals", "proposal_revisions", "proposal_evidence_refs", "proposal_events"]:
    USAGE_BY_TABLE[t] = USAGE_FAMILY["proposal"]
for t in ["data_releases", "active_data_release", "data_release_bundle_artifacts", "release_activation_events", "import_batches", "migration_audit", "service_metadata"]:
    USAGE_BY_TABLE[t] = USAGE_FAMILY["release"]
for t in ["source_artifacts", "source_evidence", "source_observations", "source_relationships"]:
    USAGE_BY_TABLE[t] = USAGE_FAMILY["source"]
for t in ["subject_taxonomies", "subject_taxonomy_categories", "subject_classification_runs", "subject_classifications"]:
    USAGE_BY_TABLE[t] = USAGE_FAMILY["classification"]
for t in ["rule_scopes", "rule_packs", "rule_pack_versions"]:
    USAGE_BY_TABLE[t] = "Задел для политик решений; в локальном снимке 0 строк, кодом-потребителем не используется."
USAGE_BY_TABLE["academic_data_alembic_version"] = "Служебная таблица Alembic; читается db check/миграциями."


def load_json(p: Path) -> dict:
    return json.loads(p.read_text(encoding="utf-8"))


def scan_migrations(repo: Path) -> list[dict]:
    out = []
    mig_dir = repo / "packages" / "db" / "migrations" / "versions"
    for f in sorted(mig_dir.glob("*.py")):
        text = f.read_text(encoding="utf-8")
        rev = re.search(r'^revision\s*:\s*str\s*=\s*"([^"]+)"', text, re.M)
        down = re.search(r'^down_revision[^=]*=\s*(?:"([^"]+)"|None)', text, re.M)
        doc = re.search(r'^"""(.+?)"""', text, re.S)
        purpose = " ".join(doc.group(1).split()) if doc else ""
        created = re.findall(r'op\.create_table\(\s*["\']([^"\']+)["\']', text)
        created_views = re.findall(r'CREATE (?:OR REPLACE )?VIEW\s+(?:academic_read\.)?([a-z_][a-z0-9_]*)', text, re.I)
        out.append({
            "file": f"packages/db/migrations/versions/{f.name}",
            "revision": rev.group(1) if rev else "",
            "down_revision": down.group(1) if down and down.group(1) else "",
            "purpose": purpose,
            "text": text,
            "tables_created": sorted(set(created)),
            "views_created": sorted(set(created_views)),
        })
    # order chain from head
    by_rev = {m["revision"]: m for m in out}
    children = {m["revision"]: [] for m in out}
    for m in out:
        if m["down_revision"] in children:
            children[m["down_revision"]].append(m["revision"])
    heads = [r for r in by_rev if not any(r in m["down_revision"] for m in out)]
    # walk from root
    roots = [r for r in by_rev if not by_rev[r]["down_revision"]]
    ordered = []
    cur = roots[0] if roots else None
    while cur:
        ordered.append(by_rev[cur])
        kids = children.get(cur, [])
        cur = kids[0] if kids else None
    for i, m in enumerate(ordered, 1):
        m["order"] = i
    return ordered


def orm_sources(repo: Path) -> tuple[dict[str, dict], dict[str, dict]]:
    tables: dict[str, dict] = {}
    columns: dict[str, dict] = {}
    for f in sorted((repo / "packages/db/src/andromeda_db/models").glob("*.py")):
        lines = f.read_text(encoding="utf-8").splitlines()
        current_table = None
        current_class = None
        for idx, line in enumerate(lines, 1):
            mcls = re.match(r"class\s+(\w+)\s*\(", line)
            if mcls:
                current_class = mcls.group(1)
            mt = re.match(r'\s*__tablename__\s*=\s*"([^"]+)"', line)
            if mt:
                current_table = mt.group(1)
                tables[current_table] = {
                    "model_class": current_class,
                    "file": f"packages/db/src/andromeda_db/models/{f.name}",
                    "line": idx,
                }
                continue
            if current_table:
                mc = re.match(r"\s{4}(\w+):\s*Mapped\[", line)
                if mc:
                    columns[(current_table, mc.group(1))] = {
                        "file": f"packages/db/src/andromeda_db/models/{f.name}",
                        "line": idx,
                    }
        # reset at next file
    return tables, columns


def table_migration_map(migrations: list[dict], migrations_meta: dict) -> dict[str, str]:
    result = {}
    for tname in migrations_meta:
        for m in migrations:
            if re.search(r'create_table\(\s*["\']' + re.escape(tname) + r'["\']', m["text"]):
                result[tname] = f'packages/db/migrations/versions/{Path(m["file"]).name}'
                break
    # fallback: first migration mentioning quoted name
    for tname in migrations_meta:
        if tname in result:
            continue
        for m in migrations:
            if f'"{tname}"' in m["text"] or f"'{tname}'" in m["text"]:
                result[tname] = f'packages/db/migrations/versions/{Path(m["file"]).name}'
                break
    return result


def code_refs(repo: Path, names: set[str]) -> dict[str, dict[str, int]]:
    roots = [
        repo / "packages" / "db" / "src",
        repo / "services" / "api" / "src",
        repo / "services" / "ingestion" / "src",
        repo / "services" / "ingestion-cli" / "src",
        repo / "services" / "ingestion" / "src" / "andromeda_parser",
        repo / "apps" / "web-react-poc" / "src",
        repo / "apps" / "web",
    ]
    refs: dict[str, Counter] = defaultdict(Counter)
    patterns = {n: re.compile(r"(?<![A-Za-z0-9_])" + re.escape(n) + r"(?![A-Za-z0-9_])") for n in names}
    for root in roots:
        if not root.exists():
            continue
        for f in root.rglob("*"):
            if not f.is_file() or f.suffix not in {".py", ".ts", ".tsx", ".js", ".mjs"}:
                continue
            if any(part in {"node_modules", ".venv", "build", "__pycache__"} for part in f.parts):
                continue
            try:
                text = f.read_text(encoding="utf-8", errors="ignore")
            except OSError:
                continue
            rel = str(f.relative_to(repo)).replace("\\", "/")
            for n, pat in patterns.items():
                c = len(pat.findall(text))
                if c:
                    refs[n][rel] += c
    return {n: dict(c.most_common(6)) for n, c in refs.items()}


def main() -> int:
    head = load_json(HEAD_META)
    local = load_json(LOCAL_META)
    migrations = scan_migrations(REPO)
    regex_tables, regex_cols = orm_sources(REPO)
    # Authoritative ORM metadata (includes dynamically generated evidence bridge tables from mixins/factory).
    sys.path.insert(0, str(REPO / "packages" / "db" / "src"))
    import andromeda_db.models as orm_models
    orm_tables = {}
    orm_cols = {}
    for tname, tbl in orm_models.Base.metadata.tables.items():
        meta = regex_tables.get(tname) or {
            "model_class": next(iter(tbl.columns)).__class__.__name__ if False else "",
            "file": "packages/db/src/andromeda_db/models/evidence_models.py",
            "line": "",
        }
        orm_tables[tname] = dict(meta)
        for c in tbl.columns:
            rc = regex_cols.get((tname, c.name))
            if rc:
                orm_cols[(tname, c.name)] = rc
            else:
                orm_cols[(tname, c.name)] = {
                    "file": meta["file"],
                    "line": meta["line"],
                }

    head_tables = {(t["schema_name"], t["relkind"], t["table_name"]): t for t in head["tables"]}
    local_tables = {(t["schema_name"], t["relkind"], t["table_name"]): t for t in local["tables"]}
    local_cols = {(c["table_schema"], c["table_name"], c["column_name"]): c for c in local["columns"]}
    head_cols = {(c["table_schema"], c["table_name"], c["column_name"]): c for c in head["columns"]}

    head_public_tables = sorted(name for (schema, kind, name) in head_tables if schema == "public" and kind == "table")
    local_public_tables = {name for (schema, kind, name) in local_tables if schema == "public" and kind == "table"}
    public_counts = Counter()
    for c in head["columns"]:
        if c["table_schema"] == "public":
            public_counts[c["table_name"]] += 1

    cons_by_table = defaultdict(list)
    for c in head["constraints"]:
        if c["schema_name"] == "public":
            cons_by_table[c["table_name"]].append(c)
    idx_by_table = defaultdict(list)
    for i in head["indexes"]:
        if i["schema_name"] == "public":
            idx_by_table[i["table_name"]].append(i)
    trig_by_table = defaultdict(list)
    for t in head["triggers"]:
        if t["schema_name"] == "public":
            trig_by_table[t["table_name"]].append(t)

    mig_map = table_migration_map(migrations, {t: None for t in head_public_tables})
    mig_by_file = {m["file"]: m for m in migrations}

    # code references for all public tables + views? just public tables
    refs = code_refs(REPO, set(head_public_tables))

    # ---------- schema-inventory.csv ----------
    inv_rows = []
    # schemas
    for s in head["schemas"]:
        inv_rows.append({
            "object_id": f"schema:{s['schema_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "schema",
            "schema_name": s["schema_name"],
            "object_name": s["schema_name"],
            "parent_object": "",
            "column_or_position": "",
            "data_type_or_definition": f"owner={s['owner']}",
            "nullable_or_mode": "",
            "definition_source": "pg_namespace (head temp cluster, revision a419d3e81b7c)",
            "head_status": "present",
            "local_snapshot_status": "present" if s["schema_name"] == "public" else "absent",
            "orm_status": "n/a",
            "purpose": {"public": "Канонические таблицы и расширения", "academic_read": "Read-only views активного выпуска (security_barrier)", "directus_read": "Материализованная проекция активного выпуска для Directus", "directus_meta": "Служебные метаданные Directus"}.get(s["schema_name"], ""),
            "dependencies": "",
            "actual_usage": "Права ролей и триггер обновления проекций (f4b19a7c2d61)." if s["schema_name"] != "public" else "Основная схема данных; публичный API читает через роль andromeda_api_readonly.",
            "notes": "",
        })

    # public tables
    for tname in head_public_tables:
        cts = cons_by_table[tname]
        pk = sum(1 for c in cts if c["constraint_type"] == "p")
        fks = [c for c in cts if c["constraint_type"] == "f"]
        uq = sum(1 for c in cts if c["constraint_type"] == "u")
        ck = sum(1 for c in cts if c["constraint_type"] == "c")
        deps = sorted({c["references_table"].replace("public.", "") for c in fks if c.get("references_table")})
        src = mig_map.get(tname, "")
        orm = orm_tables.get(tname)
        lstatus = "present" if tname in local_public_tables else "absent"
        if lstatus == "present":
            added_cols = sorted(c for (s, tn, c) in head_cols if s == "public" and tn == tname and (s, tn, c) not in local_cols)
            if added_cols:
                lstatus = "present (older shape; missing columns: " + ",".join(added_cols) + ")"
        cref = refs.get(tname, {})
        cref_str = "; ".join(f"{p} ({n})" for p, n in list(cref.items())[:4])
        notes = ""
        if tname == "academic_data_alembic_version":
            notes = "Единственная таблица БД, отсутствующая в SQLAlchemy ORM metadata."
        inv_rows.append({
            "object_id": f"table:public.{tname}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "table",
            "schema_name": "public",
            "object_name": tname,
            "parent_object": "",
            "column_or_position": str(public_counts[tname]),
            "data_type_or_definition": f"columns={public_counts[tname]}, pk={pk}, fk={len(fks)}, unique={uq}, check={ck}, indexes={len(idx_by_table[tname])}, triggers={len(trig_by_table[tname])}",
            "nullable_or_mode": "",
            "definition_source": (f"ORM {orm['file']}:{orm['line']}; " if orm else "") + (f"migration {src}" if src else "migration: not located by name"),
            "head_status": "present",
            "local_snapshot_status": lstatus,
            "orm_status": "present" if orm else "absent",
            "purpose": PURPOSE.get(tname, ""),
            "dependencies": ",".join(deps),
            "actual_usage": USAGE_BY_TABLE.get(tname, "Не найден в коде-потребителе (см. code_references).") + (f" | code_refs: {cref_str}" if cref_str else ""),
            "notes": notes,
        })

    # views & directus read model tables
    for t in sorted([x for x in head["tables"] if x["schema_name"] == "academic_read"], key=lambda x: x["table_name"]):
        inv_rows.append({
            "object_id": f"view:academic_read.{t['table_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "view",
            "schema_name": "academic_read",
            "object_name": t["table_name"],
            "parent_object": "public." + t["table_name"] if t["table_name"] != "active_release" else "public.active_data_release + data_releases",
            "column_or_position": "",
            "data_type_or_definition": "security_barrier view; фильтрует строки по active_data_release",
            "nullable_or_mode": "read-only projection",
            "definition_source": "migration packages/db/migrations/versions/f4b19a7c2d61_add_readonly_runtime_roles_and_views.py",
            "head_status": "present",
            "local_snapshot_status": "absent",
            "orm_status": "n/a",
            "purpose": "Проекция активного выпуска ( академическое чтение / Directus / refresh_directus_read_model ).",
            "dependencies": "public.active_data_release",
            "actual_usage": "Используется функцией refresh_directus_read_model и грантами Directus/API; в локальном снимке отсутствует.",
            "notes": "",
        })
    for t in sorted([x for x in head["tables"] if x["schema_name"] == "directus_read"], key=lambda x: x["table_name"]):
        inv_rows.append({
            "object_id": f"table:directus_read.{t['table_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "read_model_table",
            "schema_name": "directus_read",
            "object_name": t["table_name"],
            "parent_object": "academic_read." + t["table_name"],
            "column_or_position": "",
            "data_type_or_definition": "TABLE AS SELECT * FROM academic_read.<name>; PK(id)",
            "nullable_or_mode": "refresh via trigger",
            "definition_source": "migration packages/db/migrations/versions/f4b19a7c2d61_add_readonly_runtime_roles_and_views.py",
            "head_status": "present",
            "local_snapshot_status": "absent",
            "orm_status": "n/a",
            "purpose": "Материализованный read-model для Directus 12; обновляется триггером при смене active_data_release.",
            "dependencies": "academic_read." + t["table_name"],
            "actual_usage": "Читается ролью andromeda_directus_runtime; синхронизируется refresh_directus_read_model().",
            "notes": "Не канонические данные; копия активного выпуска.",
        })

    # columns (public only)
    for c in sorted([x for x in head["columns"] if x["table_schema"] == "public"], key=lambda x: (x["table_name"], x["ordinal_position"])):
        tname, cname = c["table_name"], c["column_name"]
        tcons = cons_by_table[tname]
        memberships = []
        for con in tcons:
            if con.get("columns") and cname in con["columns"]:
                memberships.append(f"{con['constraint_type']}:{con['constraint_name']}")
        orm_c = orm_cols.get((tname, cname))
        lstat = "present" if ("public", tname, cname) in local_cols else "absent (added after de41afbb52c8)"
        orm_status_col = "present"
        orm_src = ""
        if orm_c:
            orm_src = f"ORM {orm_c.get('file','')}" + (f":{orm_c['line']}" if orm_c.get("line") else "") + "; "
        else:
            orm_status_col = "present (mixin/factory; см. ORM metadata)"
        default = c["column_default"] or ""
        type_str = c["data_type"]
        if c["character_maximum_length"]:
            type_str += f"({c['character_maximum_length']})"
        inv_rows.append({
            "object_id": f"column:public.{tname}.{cname}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "column",
            "schema_name": "public",
            "object_name": f"{tname}.{cname}",
            "parent_object": tname,
            "column_or_position": str(c["ordinal_position"]),
            "data_type_or_definition": type_str + (f" DEFAULT {default}" if default else ""),
            "nullable_or_mode": "NULL" if c["is_nullable"] == "YES" else "NOT NULL",
            "definition_source": orm_src + f"pg_attribute/information_schema head; migration {mig_map.get(tname, '')}",
            "head_status": "present",
            "local_snapshot_status": lstat,
            "orm_status": orm_status_col,
            "purpose": "",
            "dependencies": "",
            "actual_usage": "",
            "notes": ";".join(memberships),
        })

    # constraints
    for con in sorted([c for c in head["constraints"] if c["schema_name"] == "public"], key=lambda x: (x["table_name"], x["constraint_name"])):
        ctype = {"p": "PRIMARY KEY", "f": "FOREIGN KEY", "u": "UNIQUE", "c": "CHECK", "x": "EXCLUSION"}.get(con["constraint_type"], con["constraint_type"])
        deps = con.get("references_table") or ""
        mig_src = mig_map.get(con["table_name"], "")
        inv_rows.append({
            "object_id": f"constraint:public.{con['table_name']}.{con['constraint_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "constraint",
            "schema_name": "public",
            "object_name": con["constraint_name"],
            "parent_object": con["table_name"],
            "column_or_position": ",".join(con.get("columns") or []) if isinstance(con.get("columns"), list) else (con.get("columns") or ""),
            "data_type_or_definition": f"{ctype}: {con['definition']}",
            "nullable_or_mode": f"deferrable={con['deferrable']}, validated={con['validated']}, on_delete={con['on_delete']}, on_update={con['on_update']}",
            "definition_source": f"pg_constraint head; migration {mig_src}",
            "head_status": "present",
            "local_snapshot_status": "present" if any(x["table_name"] == con["table_name"] and x["constraint_name"] == con["constraint_name"] for x in local["constraints"] if x["schema_name"] == "public") else "absent/different",
            "orm_status": "declared or autogenerated by mapper",
            "purpose": "",
            "dependencies": deps,
            "actual_usage": "",
            "notes": "",
        })

    # indexes
    for idx in sorted([i for i in head["indexes"] if i["schema_name"] == "public"], key=lambda x: (x["table_name"], x["index_name"])):
        inv_rows.append({
            "object_id": f"index:public.{idx['table_name']}.{idx['index_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "index",
            "schema_name": "public",
            "object_name": idx["index_name"],
            "parent_object": idx["table_name"],
            "column_or_position": "",
            "data_type_or_definition": idx["definition"],
            "nullable_or_mode": "",
            "definition_source": f"pg_indexes head; migration {mig_map.get(idx['table_name'], '')}",
            "head_status": "present",
            "local_snapshot_status": "present" if any(x["table_name"] == idx["table_name"] and x["index_name"] == idx["index_name"] for x in local["indexes"] if x["schema_name"] == "public") else "absent/different",
            "orm_status": "declared or PK/FK/unique autogenerated",
            "purpose": "",
            "dependencies": idx["table_name"],
            "actual_usage": "",
            "notes": "",
        })

    # triggers
    for trg in sorted(head["triggers"], key=lambda x: (x["schema_name"], x["table_name"], x["trigger_name"])):
        inv_rows.append({
            "object_id": f"trigger:{trg['schema_name']}.{trg['table_name']}.{trg['trigger_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "trigger",
            "schema_name": trg["schema_name"],
            "object_name": trg["trigger_name"],
            "parent_object": trg["table_name"],
            "column_or_position": "",
            "data_type_or_definition": trg["definition"],
            "nullable_or_mode": f"enabled={trg['enabled']}",
            "definition_source": "pg_trigger head; определяется миграциями (de41af, a7d2c, 71d8c, bb3f6, e9153, f4b19, a0337, 7c2a1?)",
            "head_status": "present",
            "local_snapshot_status": "present" if any(x["table_name"] == trg["table_name"] and x["trigger_name"] == trg["trigger_name"] for x in local["triggers"] if x["schema_name"] == "public") else "absent (added after local snapshot)",
            "orm_status": "n/a (DDL only)",
            "purpose": {
                "academic_data_guard_committed_fact": "Запрещает INSERT/UPDATE/DELETE фактов committed-выпуска (но только для 7 таблиц в текущей истории).",
                "academic_data_guard_active_release_state": "Не позволяет активировать невалидный выпуск и менять/удалять активный выпуск.",
                "academic_data_reject_proposal_history_mutation": "Append-only защита истории предложений.",
                "academic_data_reject_subject_classification_mutation": "Append-only защита классификации/таксономии.",
                "academic_data_reject_activation_event_mutation": "Append-only защита истории активаций.",
                "academic_data_reject_release_bundle_mutation": "Append-only защита архива bundle.",
                "refresh_directus_read_model": "Обновляет directus_read при смене active_data_release.",
            }.get(trg["function_name"], trg["function_name"]),
            "dependencies": trg["function_name"],
            "actual_usage": "Выполняется СУБД при изменении таблицы.",
            "notes": "",
        })

    # custom functions (exclude btree_gist extension functions)
    custom_funcs = [f for f in head["functions"] if f["function_name"].startswith(("academic_data_", "refresh_directus_"))]
    for fn in custom_funcs:
        inv_rows.append({
            "object_id": f"function:public.{fn['function_name']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "function",
            "schema_name": "public",
            "object_name": fn["function_name"],
            "parent_object": "",
            "column_or_position": "",
            "data_type_or_definition": f"returns {fn['result_type']}; {fn['language']}; security_definer={fn['security_definer']}",
            "nullable_or_mode": f"volatility={fn['volatility']}",
            "definition_source": "pg_proc head; см. schema-head-a419d3e81b7c/schema-head-a419d3e81b7c.sql",
            "head_status": "present",
            "local_snapshot_status": "absent" if fn["function_name"] == "refresh_directus_read_model" else "present",
            "orm_status": "n/a",
            "purpose": "Триггерная функция БД (см. triggers).",
            "dependencies": "",
            "actual_usage": "Вызывается триггерами.",
            "notes": "Расширение btree_gist добавляет собственные функции в public; они исключены как не принадлежащие Андромеде (см. schema-object-counts.json).",
        })

    # roles
    app_roles = [r for r in head["roles"] if r["rolname"].startswith("andromeda_")]
    for r in app_roles:
        inv_rows.append({
            "object_id": f"role:{r['rolname']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "role",
            "schema_name": "",
            "object_name": r["rolname"],
            "parent_object": "",
            "column_or_position": "",
            "data_type_or_definition": f"login={r['rolcanlogin']}, inherit={r['rolinherit']}, super={r['rolsuper']}, createrole={r['rolcreaterole']}, createdb={r['rolcreatedb']}",
            "nullable_or_mode": "NOLOGIN group role" if not r["rolcanlogin"] else "LOGIN runtime role",
            "definition_source": "миграции f4b19a7c2d61, 71d8c4a29f30, 7c2a16df09b4, c7e2b4a91d63; pg_roles",
            "head_status": "present",
            "local_snapshot_status": "absent (роли созданы в f4b19, после снимка)",
            "orm_status": "n/a",
            "purpose": "Разграничение прав: API read-only/runtime, Directus read-only/runtime.",
            "dependencies": "",
            "actual_usage": "Членство и гранты (см. metadata.json role_memberships/table_privileges).",
            "notes": "Пароли ролей (PASSWORD NULL) не публикуются.",
        })

    # migrations
    for m in migrations:
        inv_rows.append({
            "object_id": f"migration:{m['revision']}",
            "system": "andromeda-academic@1183cfc",
            "object_type": "migration",
            "schema_name": "",
            "object_name": m["revision"],
            "parent_object": m["down_revision"] or "base",
            "column_or_position": str(m["order"]),
            "data_type_or_definition": m["purpose"],
            "nullable_or_mode": "",
            "definition_source": m["file"],
            "head_status": "present",
            "local_snapshot_status": "applied" if m["revision"] == SNAPSHOT_REV else ("earlier in chain" if m["order"] < 8 else "not applied"),
            "orm_status": "n/a",
            "purpose": m["purpose"],
            "dependencies": m["down_revision"] or "",
            "actual_usage": "Alembic upgrade head; версия в academic_data_alembic_version.",
            "notes": "tables_created=" + ",".join(m["tables_created"]),
        })

    inv_fields = list(inv_rows[0].keys())
    with (STAGE / "schema-inventory.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=inv_fields)
        w.writeheader()
        w.writerows(inv_rows)

    # ---------- schema-columns.csv ----------
    cols_fields = ["table_name", "ordinal_position", "column_name", "data_type", "nullable", "default_value",
                   "constraints", "orm_source", "migration_source", "local_snapshot_status"]
    col_rows = []
    for c in sorted([x for x in head["columns"] if x["table_schema"] == "public"], key=lambda x: (x["table_name"], x["ordinal_position"])):
        tname, cname = c["table_name"], c["column_name"]
        memberships = []
        for con in cons_by_table[tname]:
            if con.get("columns") and cname in con["columns"]:
                memberships.append(f"{con['constraint_name']}({con['constraint_type']})")
        orm_c = orm_cols.get((tname, cname))
        type_str = c["data_type"] + (f"({c['character_maximum_length']})" if c["character_maximum_length"] else "")
        col_rows.append({
            "table_name": tname,
            "ordinal_position": c["ordinal_position"],
            "column_name": cname,
            "data_type": type_str,
            "nullable": c["is_nullable"],
            "default_value": c["column_default"] or "",
            "constraints": ";".join(memberships),
            "orm_source": f"{orm_c['file']}:{orm_c['line']}" if orm_c else "",
            "migration_source": mig_map.get(tname, ""),
            "local_snapshot_status": "present" if ("public", tname, cname) in local_cols else "absent (added after de41afbb52c8)",
        })
    with (STAGE / "schema-columns.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=cols_fields)
        w.writeheader()
        w.writerows(col_rows)

    # ---------- schema-tables.csv ----------
    tfields = ["table_name", "kind", "columns", "pk", "fk", "unique", "check", "indexes", "triggers",
               "migration_source", "orm_source", "in_orm", "in_local_snapshot",
               "purpose", "fk_dependencies", "usage_summary", "code_references"]
    trows = []
    for tname in head_public_tables:
        cts = cons_by_table[tname]
        orm = orm_tables.get(tname)
        trows.append({
            "table_name": tname,
            "kind": "base_table",
            "columns": public_counts[tname],
            "pk": sum(1 for c in cts if c["constraint_type"] == "p"),
            "fk": sum(1 for c in cts if c["constraint_type"] == "f"),
            "unique": sum(1 for c in cts if c["constraint_type"] == "u"),
            "check": sum(1 for c in cts if c["constraint_type"] == "c"),
            "indexes": len(idx_by_table[tname]),
            "triggers": len(trig_by_table[tname]),
            "migration_source": mig_map.get(tname, ""),
            "orm_source": f"{orm['file']}:{orm['line']}" if orm else "",
            "in_orm": "yes" if orm else "no",
            "in_local_snapshot": "yes" if tname in local_public_tables else "no",
            "purpose": PURPOSE.get(tname, ""),
            "fk_dependencies": ",".join(sorted({c["references_table"].replace("public.", "") for c in cts if c["constraint_type"] == "f" and c.get("references_table")})),
            "usage_summary": USAGE_BY_TABLE.get(tname, ""),
            "code_references": "; ".join(f"{p} ({n})" for p, n in list(refs.get(tname, {}).items())[:4]),
        })
    for view in sorted([x for x in head["tables"] if x["schema_name"] == "academic_read"], key=lambda x: x["table_name"]):
        trows.append({
            "table_name": f"academic_read.{view['table_name']}",
            "kind": "view",
            "columns": "",
            "pk": "", "fk": "", "unique": "", "check": "", "indexes": "", "triggers": "",
            "migration_source": "packages/db/migrations/versions/f4b19a7c2d61_add_readonly_runtime_roles_and_views.py",
            "orm_source": "", "in_orm": "no", "in_local_snapshot": "no",
            "purpose": "View активного выпуска (security_barrier).",
            "fk_dependencies": "public.active_data_release",
            "usage_summary": "Directus refresh trigger + read-only роли.",
            "code_references": "",
        })
    for t in sorted([x for x in head["tables"] if x["schema_name"] == "directus_read"], key=lambda x: x["table_name"]):
        trows.append({
            "table_name": f"directus_read.{t['table_name']}",
            "kind": "read_model_table",
            "columns": "", "pk": "1", "fk": "", "unique": "", "check": "", "indexes": "", "triggers": "",
            "migration_source": "packages/db/migrations/versions/f4b19a7c2d61_add_readonly_runtime_roles_and_views.py",
            "orm_source": "", "in_orm": "no", "in_local_snapshot": "no",
            "purpose": "Материализованная проекция для Directus 12.",
            "fk_dependencies": "academic_read." + t["table_name"],
            "usage_summary": "Читается andromeda_directus_runtime.",
            "code_references": "",
        })
    with (STAGE / "schema-tables.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=tfields)
        w.writeheader()
        w.writerows(trows)

    # ---------- migrations.csv ----------
    mfields = ["order", "revision", "down_revision", "file", "purpose", "tables_created", "views_created", "applied_in_local_snapshot"]
    with (STAGE / "migrations.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=mfields)
        w.writeheader()
        for m in migrations:
            w.writerow({
                "order": m["order"],
                "revision": m["revision"],
                "down_revision": m["down_revision"],
                "file": m["file"],
                "purpose": m["purpose"],
                "tables_created": ",".join(m["tables_created"]),
                "views_created": ",".join(m["views_created"]),
                "applied_in_local_snapshot": "yes" if m["revision"] == SNAPSHOT_REV else ("earlier" if m["order"] <= 8 else "no"),
            })

    # ---------- diff head vs local snapshot ----------
    def cons_set(m):
        return {(c["table_name"], c["constraint_name"], c["constraint_type"], c["definition"]) for c in m["constraints"] if c["schema_name"] == "public"}
    def idx_set(m):
        return {(i["table_name"], i["index_name"], i["definition"]) for i in m["indexes"] if i["schema_name"] == "public"}
    def trg_set(m):
        return {(t["table_name"], t["trigger_name"], t["function_name"]) for t in m["triggers"] if t["schema_name"] == "public"}
    hp = {t for (s, k, t) in head_tables if s == "public" and k == "table"}
    lp = {t for (s, k, t) in local_tables if s == "public" and k == "table"}
    hc = {(c["table_name"], c["column_name"]) for c in head["columns"] if c["table_schema"] == "public"}
    lc = {(c["table_name"], c["column_name"]) for c in local["columns"] if c["table_schema"] == "public"}
    diff_rows = []
    for t in sorted(hp - lp):
        diff_rows.append({"change": "table_added_after_snapshot", "object": t, "details": PURPOSE.get(t, "")})
    for (t, c) in sorted(hc - lc):
        diff_rows.append({"change": "column_added_after_snapshot", "object": f"{t}.{c}", "details": head_cols[("public", t, c)]["data_type"]})
    for x in sorted(cons_set(head) - cons_set(local)):
        diff_rows.append({"change": "constraint_added_or_changed_after_snapshot", "object": f"{x[0]}.{x[1]}", "details": x[3][:200]})
    for x in sorted(idx_set(head) - idx_set(local)):
        diff_rows.append({"change": "index_added_or_changed_after_snapshot", "object": f"{x[0]}.{x[1]}", "details": x[2][:160]})
    for x in sorted(trg_set(head) - trg_set(local)):
        diff_rows.append({"change": "trigger_added_after_snapshot", "object": f"{x[0]}.{x[1]}", "details": f"-> {x[2]}"})
    for t in sorted([x["table_name"] for x in head["tables"] if x["schema_name"] in {"academic_read", "directus_read"}]):
        pass
    diff_rows.append({"change": "schemas_added_after_snapshot", "object": "academic_read,directus_read,directus_meta", "details": "57 views + 57 read-model tables created by f4b19a7c2d61"})
    with (EVIDENCE / "schema-diff-head-vs-local.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["change", "object", "details"])
        w.writeheader()
        w.writerows(diff_rows)

    # ---------- counts ----------
    counts = {
        "head_revision": HEAD_REV,
        "local_snapshot_revision": SNAPSHOT_REV,
        "schemas": len(head["schemas"]),
        "public_tables": len(head_public_tables),
        "public_columns": len([c for c in head["columns"] if c["table_schema"] == "public"]),
        "constraints_public": len([c for c in head["constraints"] if c["schema_name"] == "public"]),
        "constraint_types_public": dict(Counter(c["constraint_type"] for c in head["constraints"] if c["schema_name"] == "public")),
        "indexes_public": len([i for i in head["indexes"] if i["schema_name"] == "public"]),
        "triggers_public": len([t for t in head["triggers"] if t["schema_name"] == "public"]),
        "custom_functions_public": len(custom_funcs),
        "extension_btree_gist_functions_public": len(head["functions"]) - len(custom_funcs),
        "academic_read_views": len([t for t in head["tables"] if t["schema_name"] == "academic_read"]),
        "directus_read_tables": len([t for t in head["tables"] if t["schema_name"] == "directus_read"]),
        "app_roles": len(app_roles),
        "migrations": len(migrations),
        "inventory_rows": len(inv_rows),
        "columns_rows": len(col_rows),
        "table_summary_rows": len(trows),
        "local_snapshot_public_tables": len(lp),
        "local_snapshot_public_columns": len(lc),
        "diff_rows": len(diff_rows),
    }
    (EVIDENCE / "schema-object-counts.json").write_text(json.dumps(counts, ensure_ascii=False, indent=2), encoding="utf-8")

    # ---------- ORM vs DB (authoritative SQLAlchemy metadata comparison) ----------
    orm_fields = ["check", "table", "column", "detail"]
    orm_rows = []
    orm_set = set(orm_tables)
    db_set = set(head_public_tables)
    for t in sorted(db_set - orm_set):
        orm_rows.append({"check": "table_only_in_db", "table": t, "column": "", "detail": "Служебная таблица версии Alembic; не входит в ORM metadata." if t == "academic_data_alembic_version" else ""})
    for t in sorted(orm_set - db_set):
        orm_rows.append({"check": "table_only_in_orm", "table": t, "column": "", "detail": ""})
    for t in sorted(orm_set & db_set):
        orm_names = set(orm_tables[t].keys()) if False else {c.name for c in orm_models.Base.metadata.tables[t].columns}
        meta_cols = {c["column_name"]: c for c in head["columns"] if c["table_schema"] == "public" and c["table_name"] == t}
        for c in sorted(orm_names - set(meta_cols)):
            orm_rows.append({"check": "column_only_in_orm", "table": t, "column": c, "detail": ""})
        for c in sorted(set(meta_cols) - orm_names):
            orm_rows.append({"check": "column_only_in_db", "table": t, "column": c, "detail": ""})
        for c in sorted(orm_names & set(meta_cols)):
            orm_c = orm_models.Base.metadata.tables[t].columns[c]
            db_nullable = meta_cols[c]["is_nullable"] == "YES"
            if bool(orm_c.nullable) != bool(db_nullable):
                orm_rows.append({"check": "nullable_mismatch", "table": t, "column": c, "detail": f"orm={orm_c.nullable}, db={db_nullable}"})
        orm_pk = {c.name for c in orm_models.Base.metadata.tables[t].primary_key.columns}
        db_pk = set()
        for con in cons_by_table[t]:
            if con["constraint_type"] == "p":
                db_pk = set(con.get("columns") or [])
        if orm_pk != db_pk:
            orm_rows.append({"check": "pk_mismatch", "table": t, "column": "", "detail": f"orm={sorted(orm_pk)}, db={sorted(db_pk)}"})
    if not orm_rows:
        orm_rows.append({"check": "no_differences", "table": "", "column": "", "detail": ""})
    with (EVIDENCE / "orm-vs-db-head.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=orm_fields)
        w.writeheader()
        w.writerows(orm_rows)

    print(json.dumps(counts, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

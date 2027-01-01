"""Generate relationships.csv from explicit FK metadata + manually evidenced implicit links."""
from __future__ import annotations
import csv
import json
from pathlib import Path

STAGE = Path(__file__).resolve().parents[2]
EV = STAGE / "evidence"

DEL = {"a": "NO ACTION", "r": "RESTRICT", "c": "CASCADE", "n": "SET NULL", "d": "SET DEFAULT"}


def main() -> int:
    head = json.loads((EV / "schema-head-a419d3e81b7c/metadata.json").read_text(encoding="utf-8"))
    core = json.loads((EV / "core-old-schema-metadata.json").read_text(encoding="utf-8"))
    campus = json.loads((EV / "campus-schema-metadata.json").read_text(encoding="utf-8"))
    # usage/purpose lookup
    usage = {}
    with (STAGE / "schema-tables.csv").open(encoding="utf-8-sig") as fh:
        for r in csv.DictReader(fh):
            usage[r["table_name"]] = (r["purpose"], r["usage_summary"])
    cols_null = {}
    for c in head["columns"]:
        if c["table_schema"] == "public":
            cols_null[(c["table_name"], c["column_name"])] = c["is_nullable"] == "YES"

    rows = []
    n = 0

    def add(system, kind, src, tgt, card, opt, basis, lifecycle, phys, cname, usage_ev, evidence, notes):
        nonlocal n
        n += 1
        rows.append({
            "rel_id": f"REL-{n:03d}",
            "system": system,
            "relation_kind": kind,
            "source_entity": src,
            "target_entity": tgt,
            "cardinality": card,
            "optionality": opt,
            "identification_basis": basis,
            "lifecycle_rules": lifecycle,
            "physical_constraint": phys,
            "constraint_name": cname,
            "usage_evidence": usage_ev,
            "evidence": evidence,
            "notes": notes,
        })

    # ---- current monorepo explicit FKs ----
    for con in sorted([c for c in head["constraints"] if c["schema_name"] == "public" and c["constraint_type"] == "f"],
                      key=lambda x: (x["table_name"], x["constraint_name"])):
        cols = con.get("columns") or []
        refcols = con.get("references_columns") or []
        on_delete = DEL.get(con.get("on_delete") or "a", str(con.get("on_delete")))
        on_update = DEL.get(con.get("on_update") or "a", str(con.get("on_update")))
        nullable = any(cols_null.get((con["table_name"], c), True) for c in cols)
        target = (con.get("references_table") or "").replace("public.", "")
        purpose, us = usage.get(con["table_name"], ("", ""))
        notes = ""
        if "release_id" in cols and con["table_name"] != "data_releases":
            notes = "Составной release-scope FK: запрещает связь между разными выпусками."
        if con["table_name"] == "data_releases":
            notes = "Принадлежность строки выпуску; CASCADE удаляет строки вместе с выпуском."
        add(
            "andromeda-academic@1183cfc", "explicit_fk",
            con["table_name"], target,
            "N:1", "необязательная (NULL допустим)" if nullable else "обязательная",
            f"FK ({', '.join(cols)}) -> {target}({', '.join(refcols)})",
            f"ON DELETE {on_delete}; ON UPDATE {on_update}",
            "да", con["constraint_name"],
            us or purpose,
            "schema-head-a419d3e81b7c/metadata.json (pg_constraint)",
            notes,
        )

    # ---- core-old explicit FKs (from ORM metadata) ----
    for tname, tbl in sorted(core["tables"].items()):
        for c in tbl["columns"]:
            for fk in c["fks"]:
                target, tcol = (fk.split(".") + [""])[:2]
                add("andromeda-core-old@snapshot-626c28a", "explicit_fk",
                    tname, target, "N:1", "необязательная (NULL)" if c["nullable"] else "обязательная",
                    f"FK ({c['name']}) -> {target}({tcol})", "в ORM/миграциях; ondelete не извлечён",
                    "да", "", f"core-old-schema-metadata.json", "legacy-schema-inventory.csv (core)", "")

    # ---- campus explicit FKs ----
    for tname, tbl in sorted(campus["tables"].items()):
        for c in tbl["columns"]:
            for fk in c["fks"]:
                target, tcol = (fk.split(".") + [""])[:2]
                add("andromeda-campus@f94503e", "explicit_fk",
                    tname, target, "N:1", "необязательная (NULL)" if c["nullable"] else "обязательная",
                    f"FK ({c['name']}) -> {target}({tcol})", "в SQLAlchemy metadata/миграциях",
                    "да", "", "campus-schema-metadata.json", "legacy-schema-inventory.csv (campus)", "")

    # ---- D:\Andromeda legacy explicit FKs parsed from schema.sql ----
    import re as _re
    d_schema = Path(r"D:\Andromeda\backend\db\schema.sql").read_text(encoding="utf-8")
    for tbl_m in _re.finditer(r"CREATE TABLE\s+(\w+)\s*\((.*?)\);", d_schema, _re.S):
        tname, body = tbl_m.group(1), tbl_m.group(2)
        for line in body.split("\n"):
            line = line.strip().rstrip(",")
            fm = _re.match(r"(\w+)\s+.*?REFERENCES\s+(\w+)\((\w+)\)(?:\s+ON DELETE\s+([A-Z ]+))?", line)
            if fm:
                col, target, tcol, ondel = fm.groups()
                add("andromeda-legacy-d@2026-05-24", "explicit_fk",
                    tname, target, "N:1", "необязательная (NULL)" if "NOT NULL" not in line else "обязательная",
                    f"FK ({col}) -> {target}({tcol})", f"ON DELETE {ondel.strip() if ondel else 'NO ACTION'}",
                    "да", "", "D:\\Andromeda\\backend\\db\\schema.sql", "backend/db/schema.sql", "")

    # ---- implicit / logical links (current monorepo) ----
    A = "andromeda-academic@1183cfc"
    imp = [
        ("direction_departments", "departments (через direction_id/department_id)", "N:M (роль/тип отношения)",
         "relation_type nullable, значения не ограничены CHECK", "Нет FK на словарь ролей; role из source_relation_type",
         "DQ52: source_relation_type заполнен, relation_type NULL/пуст у 110 строк",
         "Смысл роли связи (выпускающая/участвующая) не формализован."),
        ("educational_program_departments", "departments / educational_programs", "N:M (роль кафедры)",
         "relation_type CHECK owner/coordinator/teaching, но NULL во всех 152 строках",
         "FK на program/department есть; роль не заполнена",
         "DQ52: program_dept_null_relation_type=152",
         "Неоднозначная принадлежность кафедры: все связи verified, но роль NULL."),
        ("program_offerings.direction_code / department_code", "directions.code / departments.official_code", "N:1 (текстовый код)",
         "строки nullable; связь с программой/кафедрой также через nullable FK; 21 offering без program_id",
         "Обнаружение: сверка кодов; no FK на code; manual_review offering_to_catalog_profile_unresolved=21",
         "DQ11, DQ14, DQ43 (mismatch 0 среди заполненных)",
         "Неявная связь по коду; код не уникален глобально вне release/university."),
        ("competition_pools.direction_code / department_code", "directions.code / departments.official_code", "N:1 (текстовый код)",
         "строки nullable; target_organization/_inn/_kpp/_ogrn/region — свободные строки (head)",
         "Обнаружение: сверка кодов; target-поля не нормализованы в справочник организаций",
         "DQ43 (mismatch 0); migration b62d4e91a8c3",
         "Целевые организации/территории не имеют таблицы-справочника."),
        ("curriculum_items.chair_name", "departments.name / departments.official_code", "N:1 (аббревиатура кафедры)",
         "chair_name nullable (358 пустых в снимке); 12 различных значений не находятся простым сопоставлением",
         "Обнаружение: эвристика/текст; no FK; identity строится по study_plan+названию+контексту",
         "DQ21, DQ43; docs CURRICULUM_IDENTITY",
         "Кафедра в строке плана — свободный текст; связь с departments не гарантируется."),
        ("study_plans.profile_code / header_profile_code", "educational_programs.code", "N:1 (код профиля)",
         "profile_code nullable (25 unavailable); header_profile_code отличается у 48 планов; program_id FK non-null",
         "Обнаружение: exact link через program_id; код профиля вторичен",
         "DQ12; docs CURRICULUM_IDENTITY",
         "Профиль связан FK, но текстовые коды могут расходиться (суффиксы/форматы) — нельзя использовать код как ключ."),
        ("source_relationships (source_key, target_key)", "Любая canonical-таблица (external_key)", "полиморфная N:M",
         "relation_type + source_key + target_key, оба NOT NULL; source_artifact_id nullable",
         "Обнаружение: relation_type + external_key; no FK (полиморфизм); 7 типов связей, 3478 строк",
         "DQ10: unresolved 0 в снимке; DQ62: 2912 relationships без source_artifact; distinct relation_types",
         "Полиморфная связь без FK; целостность держится валидатором/приложением."),
        ("manual_review_items (subject_type, subject_key, source_key, target_key, candidate_keys)", "Разные canonical-таблицы / source", "полиморфная очередь",
         "subject_type/subject_key/source_key/target_key nullable; candidate_keys JSONB; status open/resolved/dismissed",
         "Обнаружение: по issue_code и subject_type; no FK на subject/target",
         "DQ14: 560 open; 167 record_reference_unresolved, 100 tuition_direction_unresolved, 80 quota conflict",
         "Очередь хранит ссылки на сущности как строки."),
        ("proposals / proposal_revisions (target_dataset, target_key)", "Канонические датасеты/таблицы", "полиморфная N:1",
         "target_dataset (имя JSONL dataset), target_key (external_key); проверяется canonical_target_tables()",
         "Обнаружение: реестр датасетов в mapping.py/canonical_target_tables; no FK",
         "proposals.py canonical_target_tables; migration 71d8c; docs PROPOSAL_WORKFLOW",
         "Цель предложения не имеет FK; проверка при публикации в приложении."),
        ("source_observations.payload / source_evidence.locator", "Вложенные внешние ключи (JSONB)", "вложенные ссылки",
         "payload JSONB содержит direction_key/department_key/curriculum_key/educational_program_key и др.; no FK",
         "Обнаружение: bundle validation/manual_review; 167 unresolved nested references",
         "bundle-validate-current.json: unresolved_nested_references=167; DQ64",
         "Вложенные ссылки не обеспечены ограничениями БД."),
        ("evidence bridge-таблицы (29 шт.)", "source_evidence ↔ canonical rows", "M:N (evidence)",
         "у каждой bridge (release_id, target_id, evidence_id) с FK; НО нет требования «у каждой canonical строки есть evidence»",
         "FK есть; покрытие неполное: curriculum_items 8898/14165, competition_pools 836/940 в снимке",
         "DQ13; dry-run текущего bundle: curriculum_evidence 14165 (исправлено в v5), pools 836",
         "Целостность ссылок есть, полнота происхождения не гарантирована ограничением."),
        ("curriculum_items.source_row->>'identity'", "Алгоритм идентичности строки", "идентичность/дедупликация",
         "identity.source_identity_id хранится в JSONB, не отдельная колонка/уникальный индекс",
         "Обнаружение: канонизатор curriculum_identity.py; exact-key сопоставление",
         "docs CURRICULUM_IDENTITY; DQ05 (4 группы дублей по названию/контексту)",
         "Смена/повтор названия или семестра остаётся ручным review; ключ зависит от источника."),
        ("prof-test-profile-snapshot.json.release_key", "data_releases.release_key", "1:1 (артефакт сборки → выпуск)",
         "статический JSON в public/data; проверяется в браузере; при несовпадении fail closed",
         "Обнаружение: строковое сравнение release_key; no FK",
         "snapshot release_key 4a9048…:v5 vs bundle dry-run 1b44c9…:v5; api.ts проверка",
         "Проверяемый bundle и снапшот профтеста относятся к разным digest; требуется регенерация."),
        ("data_releases.schema_revision", "academic_data_alembic_version.version_num", "строковая ссылка на ревизию",
         "строка revision в data_releases; no FK/CHECK",
         "Обнаружение: сравнение строк",
         "DQ63: release schema_revision=a7d2c91e4f60 при alembic_version=de41afbb52c8",
         "Версия схемы выпуска не проверяется ограничением."),
        ("directus_read.* / academic_read.*", "active_data_release / data_releases", "производная проекция",
         "57 views + 57 read-model tables; обновление триггером refresh_directus_read_model при изменении active_data_release",
         "Триггерная связь (FK нет на строки-копии; PK id внутри read model)",
         "migration f4b19a7c2d61; schema-inventory views/read_model_table",
         "Синхронное копирование 57 таблиц в транзакции активации."),
        ("source_artifacts / source_evidence / source_observations", "store content vs metadata", "1:N provenance",
         "storage_status: saved 458, omitted_privacy 24, omitted_by_user_request 12, not_captured 4; quoted_fragment NULL у всех 13886",
         "FK artifact→evidence/observations есть; содержимое не гарантируется storage_status",
         "DQ60, DQ61, DQ62",
         "Ссылка на источник есть, но повторная проверка цитаты/документа может быть невозможна."),
        ("frontend localStorage/sessionStorage", "API external_key / release_key", "клиентская связь",
         "andromeda.prof-test.session.v1, andromeda.analytics.visitor.v1, browser-state storage; no server table",
         "Обнаружение: адаптеры storage.ts/session.ts; привязка к release_key",
         "apps/web-react-poc/src/shared/browser-state/storage.ts; prof-test/session.ts",
         "Пользовательские предпочтения/избранное/ответы не сохраняются в БД и теряются при очистке браузера."),
        ("frontend /insights/track", "внешний сборщик аналитики (не в репозитории)", "HTTP-событие",
         "POST /insights/track при наличии VITE_ANALYTICS_SITE_ID; anonymous_id в localStorage",
         "Нет серверной схемы/таблицы в academic monorepo",
         "analytics.ts, client-observers.ts, route-analytics.tsx",
         "Аналитика вне БД и вне данного репозитория; аудит хранения/доступа невозможен."),
        ("directions.code / educational_programs.code", "identity по коду", "НЕ является связью",
         "11 программ с code=12.03.04 (11 разных названий); коды программ не уникальны после c81b2907f4a1",
         "Обнаружение: анализ дублей кодов",
         "DQ02; migration c81b2907f4a1",
         "Код направления/профиля нельзя использовать как идентификатор программы."),
    ]
    for src, tgt, card, opt, basis, uev, notes in imp:
        add(A, "implicit_or_logical", src, tgt, card, opt, basis, "не формализован в БД", "нет", "",
            uev, "implicit-relationships.mmd; data-quality; schema metadata", notes)

    # legacy implicit
    def imp(system, src, tgt, card, opt, basis, lifecycle, uev, evidence, notes):
        add(system, "implicit_or_logical", src, tgt, card, opt, basis, lifecycle, "нет", "", uev, evidence, notes)

    imp("andromeda-core-old@snapshot-626c28a",
        "event_department_links.department_id / venue_department_links.department_id",
        "departments (отсутствует в схеме core)", "N:1", "NOT NULL, но целевой таблицы нет",
        "ORM metadata не содержит departments; FK отсутствует", "нет контроля",
        "core-old-schema-metadata.json: department_id без FKs", "core-old-schema-metadata.json",
        "Висячая ссылка/отсутствующая сущность в старом ядре.")
    imp("andromeda-core-old@snapshot-626c28a",
        "provenance_json / source_gaps_json (TEXT/JSON)", "source_snapshots / raw_source_records", "вложенные ссылки",
        "строки JSON без FK", "Обнаружение: app parsing; миграции 0019/0020", "не формализован",
        "migrations 0019,0020; core-old-schema-metadata.json", "core-old-schema-metadata.json",
        "Вложенное происхождение без FK.")
    imp("andromeda-core-old@snapshot-626c28a + andromeda-academic-old@snapshot-626c28a",
        "core directions/educational_programs/admission_*",
        "academic-data directions/educational_programs/program_offerings/competition_pools/tuition_assertions",
        "дублирование домена между БД", "разные БД/схемы; идентификаторы разные (direction:code vs external_key)",
        "нет синхронизации/общего ключа (кроме кодов, которые неоднозначны)", "не автоматизировано",
        "legacy README: сервис хранит независимо от core; core models admissions.py",
        "services/academic-data/README.md; backend models",
        "Два независимых источника истины по академическим данным и приёму.")
    imp("andromeda-core-old@snapshot-626c28a",
        "user_profiles / decision_contexts / proftest_answer_sessions (account_id/session_key_hash)",
        "accounts(account_id) / анонимная сессия", "N:1 (nullable, без FK в ORM)",
        "account_id nullable, session_key_hash nullable, ровно один владелец проверяется приложением",
        "Обнаружение: owner_key + account_id/session_key_hash", "нет FK на accounts (в metadata fks пусто)",
        "core-old-schema-metadata.json", "core-old-schema-metadata.json",
        "Профили/контексты привязаны к аккаунту или анонимной сессии логикой приложения.")
    imp("andromeda-legacy-d@2026-05-24",
        "saved_results.payload (JSONB)", "directions/education_programs/curricula/disciplines", "снимок на момент сохранения",
        "JSON-снимок без FK", "Обнаружение: чтение результата по result_code",
        "TTL expires_at; данные-снимок не обновляется",
        "docs DATABASE_DECISIONS п.10; schema.sql", "D:\\Andromeda\\backend\\db\\schema.sql; docs/DATABASE_DECISIONS.md",
        "Сохранённый результат устойчив к изменениям справочников (снимок), но не связан с ними FK.")
    imp("andromeda-legacy-d@2026-05-24",
        "prof_test_options.weights (JSONB) + directions.promotion_level", "рекомендации профтеста", "алгоритмическая связь",
        "веса/уровень продвижения в JSON/числе; рекомендации не хранятся",
        "Обнаружение: расчёт в приложении по весам и promotion_level 1..10", "не формализован",
        "docs DATABASE_DECISIONS п.8-9; schema.sql", "D:\\Andromeda\\backend\\db\\schema.sql",
        "Рекомендации не сохраняются в БД; аудит выдачи невозможен.")
    imp("andromeda-legacy-d@2026-05-24",
        "analytics_events (session_id/direction_id/program_id/result_id)", "directions/education_programs/saved_results",
        "аналитическая N:1", "nullable FKs ON DELETE SET NULL; session_id свободная строка",
        "Обнаружение: event_type enum + id", "SET NULL для direction/program/result",
        "D:\\Andromeda\\backend\\db\\schema.sql", "schema.sql",
        "События аналитики хранятся в БД, но session_id не связан с пользователем (аккаунтов нет).")
    imp("andromeda-campus@f94503e",
        "organization_profile / recommendation_* / analytics_events / rate_limits",
        "organizations / recommendation_options / categories / interests", "алгоритмическая/агрегатная связь",
        "recommendation_results связывает сессию и организацию FK; веса и ранжирование в коде; analytics_events без сущностных FK",
        "Обнаружение: campus/domain.py + db/models.py", "не формализован",
        "campus/db/models.py; docs/architecture.md", "campus-schema-metadata.json",
        "Подбор объясним и сохраняется; аналитика обезличена, rate_limits HMAC.")
    imp("andromeda-campus@f94503e",
        "organizations/events ↔ sources/verifications", "редакционные правила публикации", "M:N + проверки",
        "источники и проверки связаны FK; публикация только published; demo-флаг",
        "Обнаружение: application/moderation/intake; docs/data-operations.md", "редукция/публикация по статусу",
        "campus/db/models.py; docs/data-operations.md", "campus-schema-metadata.json",
        "Редакторский импорт кандидата JSON + CLI intake.")

    fields = list(rows[0].keys())
    with (STAGE / "relationships.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)
    summary = {}
    for r in rows:
        summary.setdefault(r["system"], {"total": 0, "explicit_fk": 0, "implicit_or_logical": 0})
        summary[r["system"]]["total"] += 1
        summary[r["system"]][r["relation_kind"]] = summary[r["system"]].get(r["relation_kind"], 0) + 1
    (EV / "relationships-summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

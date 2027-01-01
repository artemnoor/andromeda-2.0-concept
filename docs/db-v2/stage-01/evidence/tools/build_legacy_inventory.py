"""Build legacy/secondary systems schema inventory (static analysis, no live DB write)."""
from __future__ import annotations

import ast
import csv
import json
import re
from pathlib import Path

STAGE = Path(__file__).resolve().parents[2]
EVIDENCE = STAGE / "evidence"
LEGACY_ROOT = Path.home() / Path(r"Documents\ChatGPT\Andromeda\old-version-of-bd\andromeda-reference")
LEGACY_D = Path(r"D:\Andromeda")
CAMPUS = Path.home() / Path(r"Documents\ChatGPT\Andromeda_stud")

CURRENT_PURPOSE = {}
# Minimal reuse of current purposes (read from generated table summary if available)
import csv as _csv
with (STAGE / "schema-tables.csv").open(encoding="utf-8-sig") as fh:
    for row in _csv.DictReader(fh):
        if row["kind"] == "base_table":
            CURRENT_PURPOSE[row["table_name"]] = row["purpose"]

CORE_PURPOSE = {
    "accounts": "Учётные записи core-пользователей (email, Argon2 password_hash, timestamps).",
    "auth_sessions": "Серверные сессии (token_hash, expires_at, revoked_at).",
    "admission_exam_requirements": "Требования к вступительным испытаниям старого ядра (offering_id, subject, minimum_score, source).",
    "admission_offerings": "Предложения приёма старого ядра (program_id, admission_year, study_form, funding_type, places, source).",
    "admission_passing_scores": "Проходные баллы старого ядра (offering_id, score_type, score, source).",
    "admission_quotas": "Квоты старого ядра (offering_id, quota_type, places).",
    "admission_tuition": "Стоимость обучения старого ядра (offering_id, amount, currency, academic_year, period).",
    "assessment_types": "Справочник форм контроля (зачёт/экзамен).",
    "curricula": "Учебные планы старого ядра (program_id, education_year, source_url).",
    "curriculum_item_assessments": "M:N связь строки учебного плана и формы контроля.",
    "curriculum_items": "Строки учебных планов старого ядра (curriculum_id, discipline_id, semester, hours, credits).",
    "decision_analytics_events": "Аналитические события DecisionContext (owner_key, event_type, payload_json).",
    "decision_contexts": "Сохранённый контекст выбора пользователя (shortlist, constraints, revision).",
    "directions": "Направления старого ядра (id='direction:'||code, university_id, education_level).",
    "discipline_area_weights": "Веса дисциплин по предметным областям (Content Fit).",
    "discipline_areas": "Предметные области для Content Fit.",
    "disciplines": "Справочник дисциплин (normalized_name unique).",
    "education_levels": "Справочник уровней образования.",
    "educational_programs": "Образовательные программы старого ядра (direction_id, code, education_year, URLs).",
    "event_department_links": "M:N связь события и кафедры.",
    "event_program_links": "M:N связь события и программы.",
    "event_university_links": "M:N связь события и вуза.",
    "events": "События/мероприятия (venue, даты, источник, хэш).",
    "ingest_runs": "Журнал запусков ingestion (status, этапы, projection, heartbeat, recovery).",
    "proftest_analytics_events": "Аналитические события профтеста.",
    "proftest_answer_sessions": "Адаптивные сессии профтеста (answers/state JSON, cursor, revision, expires_at).",
    "raw_source_records": "Сырые записи источника (snapshot_sha256, record_type, payload_json).",
    "source_snapshots": "Снимки исходных страниц/документов (URL, status, body, content_sha256).",
    "universities": "Вузы старого ядра (id='university:...', name, city).",
    "user_profiles": "Профили предпочтений (session_key_hash/account_id, profile_json, revision).",
    "venue_department_links": "M:N связь площадки и кафедры.",
    "venue_program_links": "M:N связь площадки и программы.",
    "venue_university_links": "M:N связь площадки и вуза.",
    "venues": "Площадки проведения событий (адрес, координаты, источник).",
}

D_PURPOSE = {
    "universities": "Вузы (title, short_title, description, timestamps).",
    "university_access_codes": "Коды доступа вуза (access_code UNIQUE, is_active).",
    "faculties": "Факультеты вуза.",
    "departments": "Кафедры факультета.",
    "directions": "Направления приёма: код, форма, уровень, бюджетные/платные места, цена 2026, военная кафедра, promotion_level 1..10, is_active.",
    "direction_departments": "M:N направление ↔ кафедра (is_primary).",
    "exam_subjects": "Справочник предметов ЕГЭ (title UNIQUE).",
    "direction_exam_subjects": "Предметы направления с min_score 0..100.",
    "direction_passing_scores": "Динамика проходных баллов по годам (year 2000..2100, score 0..400).",
    "education_programs": "Образовательные программы внутри направления (department_id, title, tags).",
    "curricula": "Учебные планы программы (year, source_type, status, file_url).",
    "discipline_categories": "Категории дисциплин для диаграмм (title UNIQUE, color_key).",
    "disciplines": "Дисциплины учебного плана (category_id, semester 1..12, hours, credits, control_type).",
    "prof_test_questions": "Вопросы профориентационного теста (sort_order, is_active).",
    "prof_test_options": "Варианты ответов с весами weights JSONB.",
    "saved_results": "Сохранённые результаты сравнения/профтеста: result_code UNIQUE, payload JSONB-снимок, expires_at.",
    "analytics_events": "Универсальные события аналитики (event_type enum, session_id, direction_id, program_id, result_id, metadata JSONB).",
}

CAMPUS_PURPOSE = {
    "organizations": "Организации/клубы Campus (slug, описание, статус публикации, demo).",
    "events": "Мероприятия (slug, даты, статус, категория, demo).",
    "categories": "Категории организаций/событий.",
    "interests": "Интересы/теги.",
    "organization_categories": "M:N организации ↔ категории.",
    "organization_interests": "M:N организации ↔ интересы.",
    "event_interests": "M:N события ↔ интересы.",
    "event_organizers": "Организаторы события (M:N).",
    "organization_links": "Типизированные ссылки организации (сайт, соцсети, вступление).",
    "sources": "Источники сведений (URL, kind official/demo).",
    "organization_sources": "M:N организация ↔ источник.",
    "event_sources": "M:N событие ↔ источник.",
    "verifications": "Проверки сведений с датой и привязкой к источнику.",
    "feedback_reports": "Обращения/сообщения об ошибках.",
    "moderation_decisions": "Решения модерации по обращениям.",
    "recommendation_options": "Варианты ответов подбора.",
    "recommendation_sessions": "Сессии подбора по интересам.",
    "recommendation_answers": "Ответы сессий подбора.",
    "recommendation_results": "Ранжированные результаты подбора с объяснениями.",
    "organization_profile": "Профиль характеристик организации для подбора.",
    "analytics_events": "Аналитика: тип события и время (без персональных данных).",
    "rate_limits": "Краткоживущие HMAC-счётчики rate limit.",
    "staff_accounts": "Учётные записи персонала панели управления.",
    "staff_clubs": "Назначения ответственных за клуб.",
    "editorial_entries": "Редакционные записи/настройки страниц.",
    "editorial_revisions": "История редакций.",
    "media_assets": "Медиатека (изображения, метаданные).",
    "media_addresses": "Закреплённые адреса медиа.",
    "club_logos": "Логотипы клубов.",
    "club_covers": "Обложки клубов.",
    "club_changes": "Предложения клубов об изменениях.",
    "page_redirects": "Редиректы страниц.",
    "report_assignments": "Назначения обращений модераторам.",
    "students": "Учётные записи студентов (если используются).",
    "student_events": "M:N студент ↔ событие.",
    "student_clubs": "M:N студент ↔ клуб.",
    "student_registrations": "Регистрации студентов на события.",
    "student_deliveries": "Доставки/уведомления студентам.",
    "universities": "Справочник вузов Campus.",
    "listing_checks": "Проверки листингов/событий (служебное).",
    "listing_columns": "Настройки отображаемых колонок листингов.",
}


def parse_old_core_migrations() -> dict[str, str]:
    res = {}
    for f in sorted((LEGACY_ROOT / "backend/alembic/versions").glob("*.py")):
        src = f.read_text(encoding="utf-8")
        for m in re.finditer(r'op\.create_table\(\s*["\']([^"\']+)["\']', src):
            res.setdefault(m.group(1), f.name)
    return res


def parse_old_academic_tables() -> list[dict]:
    base = LEGACY_ROOT / "services/academic-data/migrations/versions"
    tables: dict[str, dict] = {}
    for f in sorted(base.glob("*.py")):
        src = f.read_text(encoding="utf-8")
        rev = re.search(r'revision(?:\s*:\s*str)?\s*=\s*"([^"]+)"', src)
        try:
            tree = ast.parse(src)
        except SyntaxError:
            continue
        for node in ast.walk(tree):
            if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == "create_table":
                if node.args and isinstance(node.args[0], ast.Constant) and isinstance(node.args[0].value, str):
                    name = node.args[0].value
                    cols = []
                    for arg in node.args[1:]:
                        if isinstance(arg, ast.Call) and isinstance(arg.func, ast.Attribute) and arg.func.attr == "Column":
                            if arg.args and isinstance(arg.args[0], ast.Constant):
                                cols.append(str(arg.args[0].value))
                    tables[name] = {
                        "file": f"services/academic-data/migrations/versions/{f.name}",
                        "revision": rev.group(1) if rev else "",
                        "columns": cols,
                    }
    return [{"table_name": k, **v} for k, v in sorted(tables.items())]


def parse_d_schema() -> list[dict]:
    text = (LEGACY_D / "backend/db/schema.sql").read_text(encoding="utf-8")
    rows = []
    for m in re.finditer(r"CREATE TABLE\s+(\w+)\s*\((.*?)\);", text, re.S):
        name, body = m.group(1), m.group(2)
        cols = []
        for line in body.split("\n"):
            line = line.strip().rstrip(",")
            if not line or line.startswith(("CONSTRAINT", "PRIMARY KEY", "FOREIGN KEY", "UNIQUE", "CHECK")):
                continue
            col = re.match(r"(\w+)\s+(.*)", line)
            if col:
                cols.append(col.group(1))
        rows.append({"table_name": name, "columns": cols, "file": "backend/db/schema.sql"})
    return rows


def main() -> int:
    core_meta = json.loads((EVIDENCE / "core-old-schema-metadata.json").read_text(encoding="utf-8"))
    campus_meta = json.loads((EVIDENCE / "campus-schema-metadata.json").read_text(encoding="utf-8"))
    core_mig = parse_old_core_migrations()
    old_ac = parse_old_academic_tables()
    d_tables = parse_d_schema()

    rows = []
    # Old core (34)
    for name, info in sorted(core_meta["tables"].items()):
        cols = info["columns"]
        fks = sorted({fk for c in cols for fk in c["fks"]})
        rows.append({
            "system": "andromeda-core-old@snapshot-626c28a",
            "object_type": "table",
            "schema_name": "public(sqlite/pg)",
            "table_name": name,
            "columns_count": len(cols),
            "columns": ",".join(c["name"] for c in cols),
            "primary_key": ",".join(c["name"] for c in cols if c["pk"]),
            "foreign_keys": ";".join(fks),
            "constraints_indexes": ";".join(info["constraints"]) + (f" | idx={len(info['indexes'])}" if info["indexes"] else ""),
            "definition_source": f"backend/alembic/versions/{core_mig.get(name,'?')} (ORM backend/src/andromeda/infrastructure/database/models)",
            "purpose": CORE_PURPOSE.get(name, ""),
            "notes": "Живая БД недоступна; инвентаризация по ORM и 22 миграциям (head 0022_ingestion_concurrency).",
        })
    # Old academic-data service (72 tables; superset of local snapshot lineage up to de41af + guard migration f4d2c8a10e7b)
    for t in old_ac:
        rows.append({
            "system": "andromeda-academic-old@snapshot-626c28a",
            "object_type": "table",
            "schema_name": "public",
            "table_name": t["table_name"],
            "columns_count": len(t["columns"]),
            "columns": ",".join(t["columns"]),
            "primary_key": "",
            "foreign_keys": "",
            "constraints_indexes": "",
            "definition_source": t["file"],
            "purpose": CURRENT_PURPOSE.get(t["table_name"], ""),
            "notes": "Статическая инвентаризация по миграциям; head ветки f4d2c8a10e7b (guard committed release data) расходится с текущим monorepo после de41afbb52c8.",
        })
    # D:\Andromeda legacy May 2026 (17 tables)
    for t in d_tables:
        rows.append({
            "system": "andromeda-legacy-d@2026-05-24",
            "object_type": "table",
            "schema_name": "public",
            "table_name": t["table_name"],
            "columns_count": len(t["columns"]),
            "columns": ",".join(t["columns"]),
            "primary_key": "id" if "id" in t["columns"] else "",
            "foreign_keys": "",
            "constraints_indexes": "",
            "definition_source": t["file"],
            "purpose": D_PURPOSE.get(t["table_name"], ""),
            "notes": "Ранний прототип (schema.sql/seed.sql, май 2026), без Alembic и без живого источника данных; seed содержит демонстрационные данные.",
        })
    # Campus (39 tables)
    for name, info in sorted(campus_meta["tables"].items()):
        cols = info["columns"]
        fks = sorted({fk for c in cols for fk in c["fks"]})
        rows.append({
            "system": "andromeda-campus@f94503e",
            "object_type": "table",
            "schema_name": "public",
            "table_name": name,
            "columns_count": len(cols),
            "columns": ",".join(c["name"] for c in cols),
            "primary_key": ",".join(c["name"] for c in cols if c["pk"]),
            "foreign_keys": ";".join(fks),
            "constraints_indexes": ";".join(info["constraints"]) + (f" | idx={len(info['indexes'])}" if info["indexes"] else ""),
            "definition_source": "campus/db/models.py + migrations/versions (14 ревизий)",
            "purpose": CAMPUS_PURPOSE.get(name, ""),
            "notes": "Отдельный продукт Andromeda Campus (PostgreSQL 17); живая БД не предоставлена, аудит по моделям/миграциям/докам.",
        })
    # Enums/indexes of D:\Andromeda as extra rows
    dtext = (LEGACY_D / "backend/db/schema.sql").read_text(encoding="utf-8")
    for m in re.finditer(r"CREATE TYPE\s+(\w+)\s+AS ENUM\s*\((.*?)\);", dtext, re.S):
        rows.append({
            "system": "andromeda-legacy-d@2026-05-24", "object_type": "enum_type", "schema_name": "public",
            "table_name": m.group(1), "columns_count": "", "columns": " ".join(m.group(2).split()),
            "primary_key": "", "foreign_keys": "", "constraints_indexes": "",
            "definition_source": "backend/db/schema.sql", "purpose": "ENUM тип PostgreSQL раннего прототипа.", "notes": "",
        })
    idx_count = len(re.findall(r"CREATE INDEX", dtext))
    rows.append({
        "system": "andromeda-legacy-d@2026-05-24", "object_type": "index", "schema_name": "public",
        "table_name": f"({idx_count} indexes)", "columns_count": "", "columns": "",
        "primary_key": "", "foreign_keys": "", "constraints_indexes": "",
        "definition_source": "backend/db/schema.sql", "purpose": "Индексы раннего прототипа.", "notes": "CREATE INDEX: " + str(idx_count),
    })

    fields = ["system", "object_type", "schema_name", "table_name", "columns_count", "columns",
              "primary_key", "foreign_keys", "constraints_indexes", "definition_source", "purpose", "notes"]
    with (STAGE / "legacy-schema-inventory.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)

    summary = {
        "andromeda-core-old": {"tables": len(core_meta["tables"]), "migrations": 22, "head": "0022_ingestion_concurrency", "source": str(LEGACY_ROOT / "backend")},
        "andromeda-academic-old": {"tables_created_in_migrations": len(old_ac), "migrations": 9, "head": "f4d2c8a10e7b", "source": str(LEGACY_ROOT / "services/academic-data")},
        "andromeda-legacy-d": {"tables": len(d_tables), "source": str(LEGACY_D / "backend/db/schema.sql"), "date": "2026-05-24"},
        "andromeda-campus": {"tables": len(campus_meta["tables"]), "migrations": 14, "head": "2b45d9276fac", "source": str(CAMPUS)},
        "rows": len(rows),
    }
    (EVIDENCE / "legacy-systems-summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

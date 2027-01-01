# Stage 01 — PROGRESS

Легенда: [x] выполнено, [~] в работе, [ ] ожидает.

## 0. Подготовка
- [x] Изучены рабочее пространство, README, TASK_STATE, этапы исследования 1–11.
- [x] Найдены локальные репозитории и зафиксированы SHA (PROJECT_STATE, coverage).
- [x] Найдена безопасная локальная копия PostgreSQL (55432, снимок 2026-10-05) и SQLite старого ядра `D:\andromeda-live-all-20260919.db`.
- [x] Созданы `docs/db-v2/*` и `AGENTS.md`.
- [x] Поднята локальная копия БД (55432) и временный кластер PG17 (55435) для проверки head-схемы.

## 1. Инвентаризация физической БД
- [x] Извлечены объекты из 16 Alembic-миграций (head `a419d3e81b7c`) и ORM (81 таблица).
- [x] Получена фактическая метадата head через `information_schema`/`pg_catalog` на временном кластере: 4 схемы, 82 public table, 727 columns, 575 constraints, 339 indexes, 19 triggers, 7 functions, 4 roles, 16 migrations, 57 views + 57 directus_read.
- [x] Сверено с ORM: полное совпадение (кроме `academic_data_alembic_version`); `alembic check` — no new operations.
- [x] Сверено с локальной копией (ревизия `de41afbb52c8`, 76 таблиц): зафиксировано 163 отличия (6 таблиц, 65 колонок, constraints/indexes/triggers/views/roles).
- [x] Созданы `schema-inventory.csv` (1887), `schema-columns.csv` (727), `schema-tables.csv` (196), `migrations.csv` (16), `legacy-schema-inventory.csv` (167), `schema-diff-head-vs-local.csv`.
- [x] Зафиксированы расхождения ORM↔migration↔факт и расхождение Alembic-веток `f4d2c8a10e7b` vs `a419d3e81b7c` (P-02).

## 2. Предметные данные
- [x] Разобраны `data/bmstu-2026` (28 JSONL), ORM, API DTO, React/legacy frontend, старая схема/Campus/D.
- [x] Проверены все пункты задания; `entities.csv` (53 сущности) с presence «есть/частично/нет».
- [x] Зафиксировано отсутствие в текущем monorepo: филиалы (только строки), продвижение направлений, пользователи/аккаунты, аналитика в БД, серверный профтест/рекомендации; наличие в legacy-системах.

## 3. Связи и семантика
- [x] `relationships.csv` — 314 строк (192 FK current + 29 core + 46 Campus + 19 D + 28 implicit/логических).
- [x] `as-is-erd.mmd` и `implicit-relationships.mmd`.
- [x] Проверены циклы/сироты/кардинальность/жизненный цикл: FK release-scope, 0 mismatches release_id (DQ73), 167 unresolved nested refs, 21 unresolved offering, implicit chair/role/scope links.

## 4. Потоки данных
- [x] `data-flows.md` (16 разделов): первичный/повторный импорт, capture/parse/stage/diff/review/commit, идемпотентность, модерация, стоимость/кампании, конфликты источников, удаление/восстановление, сравнение, поиск, аналитика, профтест, админ, API-чтение, legacy core, D-прототип, Campus.
- [x] `business-rules.md` (BR-REL/ID/ADM/PROV/MOD/CLS/API/UI/CORE/D/CAMPUS).
- [x] `dependency-map.md` (пакеты, API→таблицы, frontend→API, пишущие пути, триггеры/роли, внешние источники, тесты).

## 5. Качество данных
- [x] 39 воспроизводимых SQL на локальной копии (read-only) — `data-quality/queries.sql`, `results/*.csv`, `diagnostics-summary.md`.
- [x] Реальные результаты: дубли кодов программ, 7356 vs 10758 мест, evidence gaps, 560 open, valid_from/to NULL, квалификация 28.4% needs_review, 94/43/56 логических групп и т.д.
- [x] Сверка локального снимка v3 и текущего bundle v5 (dry-run) — `bundle-vs-snapshot.md`.
- [x] Read-only агрегатная диагностика SQLite старого ядра — `legacy-core-sqlite-diagnostics.md/.json`.

## 6. Сопоставление с исследованием
- [x] Разобраны 21 класс, 48 гипотез (stage-07/current.csv), 87 сценариев (checks7.csv), retest, stage-10/11 decision.
- [x] `research-mapping.csv` (87 строк), `hypotheses-mapping.csv` (48 строк), `problem-register.csv` (25 проблем P-01…P-25).
- [x] Запущен `stage-07/code/verify_results.py` — EXIT=0.

## 7. Проверка полноты
- [x] Повторный автоматический проход по схеме/CSV/ссылкам/секретам — `evidence/verification-report.md`.
- [x] Проверены ссылки на файлы/функции — `evidence/file-reference-check.csv`.
- [x] Запущены существующие тесты baseline: Python 181 passed/29 skipped/1 warning; Vitest 180 passed; apps/web 23 passed; bundle validate/dry-run; stage-07 verifier.
- [x] Зафиксированы исходные результаты и ограничения (PG16 integration/Directus/Playwright/prod не запускались).
- [x] `coverage.md`, `acceptance.md`.

## 8. Итог
- [x] `README.md` этапа 01.
- [x] Обновлены `PROJECT_STATE.md`, `DECISIONS.md`, `OPEN_QUESTIONS.md`.
- [x] Финальная верификация артефактов выполнена.
- [x] Подготовка к независимому аудиту: `REPRODUCE.md`, журналы кластеров и harness-ошибок, `publication_preflight.py`/`publication-preflight.md`; успешный повторный запуск кластеров зафиксирован (`EXIT=0`).

## 01.01.2027 · Перенос в закрытый комплект

Восстановлены ссылки на закреплённые версии недостающих материалов, обезличены пути, исключены служебные журналы. Проверка публикации с --check не меняет исторический отчёт. Разобраны 17 ссылок, пять присваиваний переменных или генераторов и 12 совпадений внутри SHA-256. В отдельной копии после исправлений ошибок публикационной диагностики нет. Исходные выводы аудита и данные БД не изменялись.

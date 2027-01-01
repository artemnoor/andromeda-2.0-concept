# Stage 01 — Карта зависимостей (backend, frontend, БД)

> Основной репозиторий: `andromeda-academic@1183cfc` (`C:\Users\LOCAL_USER\Documents\ChatGPT\Andromeda_backend_performance`).
> Дополнительно: `andromeda-core-old` (снимок 626c28a), `andromeda-legacy-d` (`D:\Andromeda`), `andromeda-campus@f94503e`.

## 1. Пакеты и направление зависимостей (Python monorepo)

Из `pyproject.toml` (`[tool.uv.workspace] members`) и `docs/architecture/ARCHITECTURE.md`:

| Пакет/каталог | Владелец | Зависит от | Не зависит (границы) |
|---|---|---|---|
| `domain/` (`andromeda-ontology`) | семантика онтологии, proposal-правила/статусы, порты репозиториев, авторизация | stdlib / pydantic (по коду) | FastAPI, SQLAlchemy, Directus, Dagster, ingestion |
| `packages/contracts/` (`andromeda-contracts`) | HTTP DTO v1 (`api/v1/models.py`) | pydantic | роутеры, БД |
| `packages/release-bundles/` (`andromeda-release-bundles`) | безопасное чтение/валидация ZIP/каталога, `BundleReader`, проверка путей/персональных полей | stdlib | API, БД, ORM, ingestion |
| `packages/db/` (`andromeda-db`) | SQLAlchemy-модели (81 таблица), репозитории (`read_repository`, `publication`, `proposals`, `release_lifecycle`, `classification`, `health`, `migration_audit`), Alembic (16 ревизий), настройки/подключение | SQLAlchemy, Alembic, psycopg, `domain` (порты) | FastAPI, ingestion |
| `services/ingestion/` (`andromeda-ingestion`) | BMSTU capture/parse/normalize/candidates/diff/review materialization, parser CLI (`andromeda-bmstu`), HSE `deferred/` | `domain`, `contracts`, `release-bundles` | API, DB runtime, FastAPI, SQLAlchemy (проверяется `tests/test_import_boundaries.py`) |
| `services/api/` (`andromeda-api`) | FastAPI read-only `/api/v1`, application services (`queries`, `publication`, `proposals`, `operations`, `classification`, `importer`), CLI `academic-data` | `domain`, `contracts`, `db`, `release-bundles`, FastAPI | ingestion (в обратную сторону) |
| `services/ingestion-cli/` | композиция parser CLI + proposal/publication use cases (`andromeda-bmstu` entry point), без SQL | `services/api`, `services/ingestion`, `release-bundles` | собственная SQL/ORM-реализация |
| `platform/directus/metadata/` | metadata manifests + `apply_metadata.py`, ограниченный `directus_meta` | Directus HTTP API, psycopg (operator connection) | запись в `public`/канонические таблицы |
| `apps/web-react-poc/` | текущий React-сайт (React 19.3, React Router 7.18, Vite 7.3, TypeScript 5.9, openapi-fetch) | `/api/v1` HTTP, статический snapshot, `/insights/track` (опц.) | прямой доступ к БД |
| `apps/web/` | исходный vanilla multi-page frontend + Node dev/proxy server | `/api/v1` HTTP | прямой доступ к БД |
| `platform/dagster/` | пустая заготовка/вне runtime (README: Dagster не реализован) | — | — |
| `apps/graph-explorer/` | заготовка/вне runtime | — | — |

**Границы проверяются тестом** `tests/test_import_boundaries.py` (AST-проверка обычных/lazy-импортов) и subprocess-тестом парсера без API/DB/FastAPI/SQLAlchemy.

**Фактические предупреждения зависимостей:**
- Alembic `command.check` выдаёт `SAWarning: Cannot correctly sort tables; there are unresolvable cycles between tables "proposal_revisions, proposals"` из-за взаимных FK `proposals.current_revision → proposal_revisions(proposal_id,revision)` (DEFERRABLE INITIALLY DEFERRED) и `proposal_revisions.proposal_id → proposals.id`. Это не ошибка (alembic check: no new operations), но влияет на топологическую сортировку таблиц в Alembic/SQLAlchemy (`evidence/alembic-check-head.txt`).
- `docs/architecture/ARCHITECTURE.md` утверждает «автоматический AST-контроль», но не заменяет проверку production-зависимостей (deployment не описан в репозитории).

## 2. API → application → repository → таблицы

Источник: `services/api/src/andromeda_api/routers/v1.py`, `application/queries.py`, `packages/db/src/andromeda_db/repositories/read_repository.py`, `apps/web-react-poc/openapi.json` (27 путей, 46 схем).

| HTTP endpoint (`/api/v1`) | Метод queries | Основные таблицы (чтение) | Примечание |
|---|---|---|---|
| `GET /health` | `health`/`operations/readiness` | `academic_data_alembic_version`, `active_data_release`, `data_releases` (health.py) | проверка версии PostgreSQL 16 |
| `GET /release` | `release` | `active_data_release`, `data_releases` | release metadata |
| `GET /directions`, `GET /directions/{key}` | `directions`, `direction` | `directions`, `universities`, `direction_departments`, `departments`, `direction_evidence` | evidence + manual review |
| `GET /departments`, `GET /departments/{key}` | `departments`, `department` | `departments`, `universities`, `direction_departments`, `educational_program_departments`, `department_evidence` | |
| `GET /programs`, `GET /programs/{key}` | `programs`, `program` | `educational_programs`, `directions`, `educational_program_departments`, `departments`, `program_evidence`, `manual_review_items` | `catalog_courses` напрямую не читается (см. ниже) |
| `GET /programs/{key}/study-plans` | `program_study_plans` | `study_plans`, `educational_programs` | |
| `GET /study-plans`, `GET /study-plans/{key}` | `study_plans`, `study_plan` | `study_plans`, `educational_programs`, `study_plan_evidence` | |
| `GET /study-plans/{key}/items` | `curriculum_items` | `curriculum_items`, `subject_classifications`, `subject_taxonomy_categories`, `curriculum_evidence`, `manual_review_items` | фильтр `semester`, пагинация |
| `GET /campaigns`, `/campaigns/{key}` | `campaigns`, `campaign` | `admission_campaigns`, `campaign_evidence` | фильтры year/education_level |
| `GET /campaigns/{key}/offerings` | `campaign_offerings` | `program_offerings`, `directions`, `educational_programs`, `departments`, `competition_pool_offerings`, `competition_pools`, `source_relationships`, evidence | shared offerings проверяются |
| `GET /campaigns/{key}/calendar` | `campaign_calendar` | `campaign_calendar_events`, `calendar_event_evidence` | |
| `GET /requirements`, `/requirements/{key}` | `requirements`, `requirement` | `admission_requirement_sets`, `admission_requirement_nodes`, `admission_exams`, `offering_requirement_links`, `directions`, `campaigns`, evidence | сборка дерева |
| `GET /tuition` | `tuition` | `tuition_assertions`, `directions`, `tuition_evidence` | |
| `GET /statistics` | `statistics` | `historical_admission_statistics` или `admission_statistics`, `directions`, `funding_types`, bridges | kind=historical|admission |
| `GET /exams`, `/exams/{key}` | `exams`, `exam` | `admission_exams`, `exam_evidence` | |
| `GET /individual-achievements` | `achievements` | `individual_achievement_policies`, `admission_campaigns`, `achievement_evidence` | |
| `GET /subject-taxonomies/{key}/{version}` | `subject_taxonomy` | `subject_taxonomies`, `subject_taxonomy_categories` | грант `7c2a16df09b4` |
| `GET /competition-pools` | `competition_pools` | `competition_pools`, `competition_pool_offerings`, `program_offerings`, `funding_types`, `quota_types`, `departments`, `directions`, bridges | фильтры campaign_key, direction_code |
| `GET /place-quotas` | `place_quotas` | `place_quota_assertions`, `competition_pools`, `funding_types`, `quota_types`, bridges | в текущих данных 0 строк |
| `GET /data-gaps` | `manual_reviews` | `manual_review_items` (status=open), `manual_review_evidence`, `source_artifacts` | |

**Методы queries.py без HTTP-маршрута (в v1.py/OpenAPI отсутствуют):** `program_courses` (`catalog_courses`), `admission_documents`, `source_artifacts`, `source_evidence`, `manual_review_summary`. Таблицы `catalog_courses`, `admission_documents`, `admission_document_pages`, `admission_result_sources`, `source_observations` доступны только через БД/Directus/внутренние сервисы. `source_artifacts`/`source_evidence` отдаются как вложенные ссылки в DTO, не отдельным маршрутом. `proposals`, `proposal_revisions`, `proposal_evidence_refs`, `proposal_events`, `rule_*`, `subject_classification_runs` не отдаются публичным API.

## 3. Frontend → API / источники данных

### 3.1 Текущий React (`apps/web-react-poc`)

| Маршрут / компонент | Вызовы API / файлы данных | Локальное состояние | Запись на сервер |
|---|---|---|---|
| `/` (`app/routes/home.tsx`, `features/home/*`) | `loadCatalog` (SSR/клиент: `/release`, `/programs`, `/directions`, `/departments`), демо-превью сравнения из snapshot? | — | нет |
| `/discover` (`features/prof-test/*`) | `loadCatalog`, `listStudyPlans`, `fetch /data/prof-test-profile-snapshot.json`, `GET /subject-taxonomies/bmstu-subject-domain-16/v1` | `sessionStorage["andromeda.prof-test.session.v1"]` | нет (ответы не отправляются) |
| `/programs` (`routes/programs.tsx`, `catalog-search.tsx`, `program-card.tsx`) | `loadCatalog` | `localStorage["andromeda.favorites.v1"]`, `["andromeda.compare.v1"]` (max 3, legacy migration) | нет |
| `/programs/:slug` (`routes/program-detail.tsx`, `catalog/admission-api.ts`, `admission-facts.tsx`, `comparison/api.ts`) | `loadCatalog`, `getProgramAdmission` (`/campaigns`, `/campaigns/{key}/offerings|calendar`, `/requirements`, `/competition-pools`, `/place-quotas`, `/statistics`, `/tuition`), `getStudyPlans`, `getStudyPlanItems`, `getTaxonomy`, `getActiveRelease` (повторно) | favorites/compare | нет |
| `/compare` (`routes/compare.tsx`, `features/comparison/*`) | `loadProgramComparison`: `loadCatalog`, `getProgramAdmission`, `getStudyPlans`, `getStudyPlanItems`, `getTaxonomy`, `/release` before & after | выбранные программы в localStorage | нет |
| `/feedback` (`routes/feedback.tsx`) | — (внешние ссылки t.me/proximart, vk.ru) | — | нет |
| все страницы (`shared/analytics/*`) | `POST /insights/track` (если `VITE_ANALYTICS_SITE_ID`; не в DEV без `VITE_ANALYTICS_DEBUG`) | `localStorage["andromeda.analytics.visitor.v1"]`, `["andromeda.analytics.disabled"]` | внешний сборщик (не в репозитории) |
| сборка (`scripts/generate-prof-test-profile-snapshot.mjs`, `export_openapi.py`) | `public/data/prof-test-profile-snapshot.json`, `src/shared/api/schema.d.ts` | — | — |

Сетевые предохранители: `shared/api/client.ts` — `PAGE_SIZE=100`, `MAX_PAGES=500`, `REQUEST_TIMEOUT_MS=15_000`; `collectPages` проверяет `release_key` каждой страницы; ошибки не подменяются демо-данными (кроме явного demo-режима в legacy `apps/web`).

### 3.2 Legacy vanilla (`apps/web`)

- `app.js`, `admission.html`, `programs.html`, `compare.html`, `discover.html`, `favorites.html`, `profile.html`, `workspace.html`, `first-screen.html`, `index.html`; Node-сервер `tools/server.mjs` проксирует `/api/*` на `API_ORIGIN` (по умолчанию `http://127.0.0.1:8000`).
- Использует те же `/api/v1` контракты, хранит профиль/избранное/сравнение в localStorage; demo-снимки требуют `?data=demo` и показывают баннер.
- Тесты: `npm test` — 23 passed (`evidence/web-test-baseline.log`); Playwright конфиг/сьюты в `apps/web/tests/e2e/*.spec.js`.

### 3.3 Старое ядро (`old-version-of-bd/andromeda-reference/frontend-next`, `telegram-bot`)

- `frontend-next` (Next.js) генерирует типы из `backend/scripts/export_openapi.py` (`openapi.json`) и ходит в core API (`/api` same-origin); `telegram-bot` (aiogram) — только public HTTP API + подписанные `/og/*`; локальная SQLite хранит только зашифрованные opaque session cookies.
- Core API обслуживает `proftest`, `recommendations`, `decision`, `admission_fit`, `admissions`, `compare`, `events`, `campus`, `auth`, `admin_ops`; БД — отдельная от `academic_data_2026`.

### 3.4 `D:\Andromeda` и `Андромеда_frontend`

- `D:\Andromeda\src\api\mockClient.js` (mock по умолчанию, `src/data/mock/`) или `backendClient.js` (`http://localhost:8000/api/v1`, backend в `backend/db` — только schema.sql/seed.sql/Dockerfile). Маршруты Hash: `#/directions`, `#/programs`, `#/prof-test`, `#/recommendations`, `#/university/login|dashboard|data|promotion|analytics`.
- `Андромеда_frontend` (без git-коммитов, 04.10.2026): статические HTML, `assets/academic-data.js` → HTTPS-шлюз Yandex Cloud (`https://d5dh12nf73n2fcovnq82.4kscn31j.apigw.yandexcloud.net`) → read-only Academic Data API; fallback на JSON-снимки `data/{programs,curriculum,admission}.json`; обновление `scripts/refresh-db-snapshots.ps1` по SSH к VM (SELECT → `/tmp` → JSON). Профтест использует `data/prof-test-profiles.json`. Не подключён к текущему `/api/v1` React-контуру напрямую.

### 3.5 Campus (`Andromeda_stud/frontend`)

- React Router + сгенерированные из `openapi.json` типы; API FastAPI `campus` + SQLAdmin `/admin`; отдельная PostgreSQL 17; роли/сессии админки (см. docs campus).

## 4. Пишущие пути → таблицы (кто и что меняет)

| Компонент/функция | Таблицы записи | Условия/ограничения |
|---|---|---|
| `publish_projection` (`release_publication.py`) | `import_batches`, `data_releases`, `data_release_bundle_artifacts`, все канонические таблицы + bridges + `source_*`, `active_data_release`, `release_activation_events` | schema head, advisory lock, base check, idempotency; trigger refresh Directus; proposals publish in tx |
| `reconcile_release_projection` | staging-выпуск: пересборка строк проекции | только не-committed release |
| `ProposalApplicationService` / `SQLAlchemyProposalRepository` | `proposals`, `proposal_revisions`, `proposal_evidence_refs`, `proposal_events` | CAS version, transitions, append-only history; no HTTP |
| `proposal_workflow` (`andromeda-bmstu`) | те же + вызов `publish_reviewed_bundle` | trusted local OS actor |
| `release_lifecycle.rollback_release` | `active_data_release`, `release_activation_events` | expected active + verified digest target |
| `release_lifecycle.adopt_legacy_archive` | `data_release_bundle_artifacts` | exact digest, append-only |
| `migration_runner.upgrade_to_head` | DDL всех таблиц/индексов/триггеров/ролей/views + `academic_data_alembic_version`, `migration_audit` | Alembic 16 ревизий, requires PG16 |
| `classification.importer` / `classification.repository.persist_classification_batch` | `subject_classification_runs`, `subject_classifications` | append-only; digest/release match; complete run |
| `platform/directus/metadata/apply_metadata.py` | только `directus_meta` (operator connection, local academic_data_test/*_dev, not runtime role) | Directus API + metadata DDL/DML |
| `directus_read` refresh trigger | 57 таблиц `directus_read.*` | синхронно при изменении `active_data_release` |
| `apps/web-react-poc` | нет записи в БД; browser storage + `/insights/track` | — |
| Старое ядро (репозитории `infrastructure/repositories/*`) | `user_profiles`, `proftest_answer_sessions`, `decision_contexts`, `decision_analytics_events`, `proftest_analytics_events`, `ingest_runs`, `source_snapshots`, `raw_source_records`, доменные таблицы admissions/curricula/events, `accounts`, `auth_sessions` | отдельная БД; optimistic revision/TTL |
| `D:\Andromeda` backend (если развёрнут) | `universities`, `directions`, `education_programs`, `curricula`, `disciplines`, `saved_results`, `analytics_events` и др. | прототип; реальный backend-код отсутствует в архиве (только schema.sql/seed.sql) |
| Campus `campus/intake.py`, `application.py`, admin | 39 таблиц Campus (organizations/events/recommendations/staff/editorial/media/…), `verifications`, `analytics_events`, `rate_limits` | отдельная БД PostgreSQL 17; публикация только published |

## 5. Зависимости БД (объекты, роли, расширения)

- **Расширение:** `btree_gist` (CREATE EXTENSION в `0001_initial_service_metadata.py`; используется exclusion constraint `ex_rule_pack_versions_published_scope_period`). В `public` также присутствуют 188 функций расширения `btree_gist` (не принадлежат Андромеде).
- **Триггеры (19 в head):**
  - `academic_data_guard_committed_fact` — 7 таблиц (requirement_sets, admission_statistics, competition_pools, historical_admission_statistics, individual_achievement_policies, place_quota_assertions, tuition_assertions);
  - `academic_data_guard_active_release_state` — `active_data_release`, `data_releases`;
  - `academic_data_reject_proposal_history_mutation` — `proposal_events`, `proposal_evidence_refs`, `proposal_revisions`;
  - `academic_data_reject_subject_classification_mutation` — `subject_classification_runs`, `subject_classifications`, `subject_taxonomies`, `subject_taxonomy_categories`;
  - `academic_data_reject_activation_event_mutation` — `release_activation_events`;
  - `academic_data_reject_release_bundle_mutation` — `data_release_bundle_artifacts`;
  - `refresh_directus_read_model` — на `active_data_release` (AFTER INSERT/UPDATE).
- **Роли (4):** `andromeda_api_readonly` (NOLOGIN), `andromeda_api_runtime` (LOGIN, член read-only), `andromeda_directus_readonly` (NOLOGIN), `andromeda_directus_runtime` (LOGIN, член read-only, CREATE на `directus_meta`). В локальном снимке ролей/схем `academic_read`/`directus_read` ещё нет (появились в `f4b19a7c2d61`). Гранты: API read-only — SELECT на allowlist таблиц (57 таблиц, включая taxonomy и source_relationships после c7e2b); runtime API дополнительно SELECT/INSERT/UPDATE `proposals` и INSERT в history (миграция 71d8c); Directus — SELECT на `directus_read` и DML только `directus_meta`.
- **Схемы:** `public` (82 таблицы), `academic_read` (57 security_barrier views), `directus_read` (57 материализованных проекций), `directus_meta` (служебные метаданные Directus; в пустом temp-кластере таблиц нет).
- **Ключевая внешняя зависимость БД:** триггер `refresh_directus_read_model` копирует 57 таблиц внутри транзакции активации выпуска → публикация/rollback зависят от объёма проекции; при сбое триггера откатывается вся активация.
- **Зависимости миграций:** `env.py` вызывает `verify_server_identity` (PG16); текущий head `a419d3e81b7c`; `data_releases.schema_revision` — строка, не FK; старый academic-data имел альтернативный head `f4d2c8a10e7b` (см. P-02).

## 6. Внешние зависимости и источники

| Источник/сервис | Кто использует | Где в коде | Примечание |
|---|---|---|---|
| BMSTU open catalog API / HTML / приказы / PDF планов / страницы стоимости / Appendix 8.1 PDF | ingestion capture+campaign_2026 parsers | `services/ingestion/src/andromeda/ingestion/universities/bmstu/{capture,fetch,parser/*}`; `data/bmstu-2026` | живые запросы ограничены fetch_policy/probe; текущие данные — сохранённые/нормализованные |
| Polza AI Jev (typesafe/jev) | classification CLI | `services/api/src/andromeda_api/application/classification/jev.py` | требует `POLZA_AI_API_KEY` (не хранится в репозитории); в снимке запуск от 03.10.2026, 284.71 ₽ |
| PostgreSQL 16 (Yandex Cloud VM) | production/локальный academic сервис | `.env.example` (значения не читались), `connection.py` | PG17 отклоняется сервисом (`database_version_unsupported`) |
| Docker Compose PostgreSQL 16 + Directus 12.4.1 | локальная разработка/интеграция | `docker-compose.yml` | Docker Desktop в сессии аудита не использовался (избегали зависаний); baseline-тесты без PG16 — 29 skipped |
| Directus 12.4.1 | внутренний viewer/metadata | `docker-compose.yml`, `platform/directus/` | опционален; runtime grants проверяются integration-тестами (skipped без окружения) |
| `/insights/track` analytics collector | React frontend | `shared/analytics/analytics.ts` | вне репозитория; включается `VITE_ANALYTICS_SITE_ID` |
| Yandex Cloud API Gateway/VM `bmstu_archive_2026` | `Андромеда_frontend` snapshot refresh | `Андромеда_frontend/scripts/refresh-db-snapshots.ps1`, `deploy/yandex-cloud/academic-data-api-gateway.yaml` | требует `yc` CLI + SSH; не запускался (нет доступа/не требуется) |
| GitHub `artemnoor/andromeda-bmstu-monorepo` (andromeda-public) / `andromeda-prod` / `andromeda-campus` | origin репозиториев | git remotes | сетевые fetch/push не выполнялись (аудит локальный) |

## 7. Тестовые и инфраструктурные зависимости

- Python: `pyproject.toml` `testpaths = ["tests", "services/api/tests"]`, marker `integration` требует dedicated local PostgreSQL 16 `academic_data_test`; `ACADEMIC_DATA_ENV=test` запрещает иные БД/хосты.
- Запуск baseline: `.venv` Python 3.14.6 (репозиторий требует Python 3.11+), `pytest -q` → **181 passed, 29 skipped, 1 warning** (skips: PG16/Directus integration tests 23+? и runtime permissions); см. `evidence/pytest-baseline.log`.
- Node: `apps/web-react-poc` — Vitest 5.0.3 (`npm test` → 180 passed, 22 files); `apps/web` — `node --test` (23 passed). Playwright e2e не запускался (требует прогретый стек/браузеры; в CI — PostgreSQL 16).
- CI: `.github/workflows/` (по docs: один полный PostgreSQL-backed verify job + path-aware jobs; фактически в локальной копии workflow-файлы есть в `.github/workflows`; не запускались).
- Текущий `apps/web-react-poc` имеет незакоммиченные изменения (10 файлов + 3 новых в `features/catalog`: department-code/department-colors) — baseline тесты запускались на этом рабочем дереве; Python-код не изменён.

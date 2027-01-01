# Как Андромеда хранит сведения вузов

В плане приёма вуз указал 20 бюджетных мест на две программы вместе. Сколько из них достанется первой программе? По одной этой строке ответить нельзя.

1. **Что написал вуз.** Сохраняем документ, его редакцию и координаты строки. По ним другой человек сможет проверить число 20. [Как найти источник](provenance-model.md).
2. **К чему относится число.** Указываем кампанию, конкурс, вид финансирования и обе программы. Общую строку учитываем один раз. Чтобы показать число мест одной программы, понадобится подтверждённое распределение. [Как считать места](admission-architecture.md).
3. **Кто отвечает за значение.** Само число хранит модуль приёма. Квитанция о принятии факта ссылается на его версию и решение проверяющего. Если число исправят, по старой квитанции останется доступно прежнее значение. [Как принимают факт](contracts/fact-acceptance.json).
4. **Что увидел читатель.** Состав опубликованной версии зафиксирован в выпуске. По нему можно восстановить показанные сведения. [Как публикуют изменения](publication-protocol.md).

Это учебный пример логической модели 03.1. [Карточка ННГУ, данные МГТУ и версии приложения](../README.md) описаны отдельно.

## Как читать схему

На [схеме](architecture.mmd) стрелка «использует» ведёт от модуля к его зависимости. Например, модуль происхождения данных использует расширения. Список связей задаёт поле `modules[].dependencies` в [модели](logical-model.json). Общие правила времени применяются к разным модулям, поэтому у них нет отдельной цепочки вызовов. Порядок действий при правке показан в [сценарии редактора](editorial-workflow.md).

В [реестре владельцев](canonical-ownership-review.csv) поле `canonical_owner` показывает, какой модуль отвечает за запись. Статус `PENDING` означает, что рецензент ещё не зафиксировал решение для этой версии. [Как проверить назначение владельца](REPRODUCE.md).

## 1. Что входит в модель

В [описании модели](logical-architecture.md) собраны правила хранения и связи между модулями. У одного логического компонента может быть несколько физических таблиц. Состав конкретной базы определяют миграции продукта.

<details>
<summary>Исходные версии, состав модели и результаты испытаний этапа 03.1</summary>

> Ветка: `db-v2/stage-03-logical-architecture`, база — принятый Stage 02 `57d023dcbe33d27999d93624cdde00a0b5060d3e` (ветка `db-v2/stage-02-domain-model`). Продукт: `artemnoor/andromeda` `70d780f3d0c59f3ca2b6b8428136d039af93cfd7` (`v1.0.1`, head `d1f4c7a92b60`). Исследование: `artemnoor/andromeda-db-research` `main` `7b8a6a3481c65674d7944c58c981c9bf53bad5ea`. Дата Stage 03.1: 2026-12-16 (Stage 03: 2026-12-15).
>
> **Границы:** только логическая архитектура, экспериментальные изолированные прототипы и проверки. Production-БД, backend, админ-панель и продукт не изменялись; миграции/индексы/физическая реализация/Stage 04 не выполнялись. Результаты Stage 03.1 prototype — изолированный smoke на PostgreSQL 16.12 (server_version=16.12, 18/18 checks; historical PG17 smoke сохранён отдельно), не финальная схема/parity/промышленная гарантия.

- **16 логических модулей**, **101 логический компонент** (не 101 физических таблиц: 45 canonical, 14 assertion, 4 relationship, 7 dictionary, 11 event, 2 observation, 5 optional, 9 derived, 3 operational, 1 deferred), **207 логических отношения** (190 отношений Stage 02 + 17 механизмов), 671 атрибут Stage 02 полностью спроецирован.
- **96/96** концептуальных понятий → обоснованная логическая проекция (`conceptual-to-logical.csv`); 0 неотображённых; 0 конфликтующих владельцев.
- **66/66** требований, **50/50** инвариантов (32 executable + 18 conceptual/partial с явным уровнем исполнения и остаточным риском), **29/29** публичных проблем Stage 01, **48/48** гипотез исследования, **42** сценария Stage 04 (SC-01…SC-42) и расширенная программа EX-01…EX-28 с warm-up/окнами/повторами/S17 protocol.
- Приняты ключевые механизмы: типизированное реляционное ядро + управляемые справочники/расширения; селективная бивременность; provenance-цепочка и квитанция принятия без дублирования accepted_value; formal completeness proof + seat-aggregation-v3 (v2 сохранён); release content/validation/activation; fail-closed доступ + epoch emit gate; атомарная идемпотентность/outbox; локальные неизменяемые ревизии + общий манифест выпуска + атомарная активация; единый эталонный агрегатор мест `seat-aggregation-v2`; редакционный workflow с оптимистической проверкой; RBAC/RLS/отзыв доступа; производные поисковые документы и подготовленные E5-векторы; единый PostgreSQL и модульный backend (без микросервисов и отдельной графовой/векторной СУБД).
- **Формальные контракты:** 13 JSON-контрактов в `contracts/` (identity-resolution, ingestion, fact-acceptance, temporal-query, seat-aggregation, requirement-evaluation, editorial-change, publication, projection-rebuild, semantic-search, access-revocation, extension-registration, recovery).
- **Проверки (фактические результаты — в `raw-results/`):**
  - Quality gate Stage 02: `validate_model.py` 0 issues, checksums 0 errors, свежий pytest **334 passed / 0 failed / 0 skipped** с product checkout и university docs (исторический `stage-02/raw-results/pytest.txt` с 311 тестами не изменялся; см. `raw-results/stage02-quality-gate-pytest-raw.txt`).
  - Валидатор логической модели: **0 issues** (`raw-results/logical-model-validation.json`).
  - Негативные тесты валидатора: **41 passed** (22 старых: 21 повреждение + позитив; 19 новых Stage 03.1 content checks; `tests/test_validator_negative.py`, `tests/test_stage031_validator_negative.py`).
  - Полный Stage03.1 pytest: **167 passed** (guard/contracts/temporal/receipt/completeness/publication/access/idempotency/identity/extensions + Stage02 regression + 41 validator negative).
  - Mutation testing guard-механизмов: **35/35 killed** (20 старых + 15 новых M21–M35 с проверкой наблюдаемого состояния; классификация `mutation-classification.csv`; `raw-results/mutation-testing/summary.json`).
  - Изолированный PostgreSQL 16.12 prototype: **18/18 checks** (включая concurrency T14–T17; `raw-results/prototypes/pg-smoke-results.json`, `postgres_version=16.12`, `is_pg16_12=true`; historical PG17 smoke и failed attempts сохранены).

</details>

## 2. Где найти правило

| Что нужно выяснить | Где посмотреть |
| --- | --- |
| Почему два похожих названия могут относиться к разным программам | [Идентификация](identity-resolution.md) |
| По каким сведениям приняли решение | [Происхождение данных](provenance-model.md) и [проверка полноты](completeness-contract.md) |
| Как действовать при одновременных правках | [Работа редактора](editorial-workflow.md) и [одновременные изменения](concurrency-contract.md) |
| Что увидит читатель после отзыва прав | [Проверка доступа](access-control.md) |
| Как проверить выводы | [Воспроизведение](REPRODUCE.md) и [условия приёмки](acceptance.md) |

<details>
<summary>Файлы модели, прототипов и тестов</summary>

| Область | Артефакты |
|---|---|
| Обзор и состояние | `README.md`, `PROGRESS.md`, `logical-architecture.md`, `architecture-principles.md`, `alternatives.md`, `FINAL_REVIEW.md`, `acceptance.md`, `GO-NO-GO.md`, `REPRODUCE.md`, `independent-review-response.md`, `completeness-contract.md`, `concurrency-contract.md`, `architecture-complexity-review.md` |
| Машинная модель | `logical-model.json` (101 компонент, 207 отношений, 96 проекций), `logical-model.schema.json`, `logical-entities.csv`, `logical-attributes.csv` (1203 строки: 671 предметный атрибут + механизменные/технические), `logical-relationships.csv`, `conceptual-to-logical.csv`, `component-matrix.csv` |
| Диаграммы | `architecture.mmd` (зависимости модулей), `logical-data-model.mmd` (ER-ядро) |
| Трассировка | `requirements-traceability.csv` (66), `invariant-enforcement.csv` (50), `invariant-test-coverage.csv` (50), `problem-traceability.csv` (29), `hypothesis-adoption.csv` (48), `research-scenario-mapping.csv` (87), `open-obligations.csv` (24), `compatibility-matrix.csv` (20), `stage04-scenarios.csv` (42), `canonical-ownership-review.csv` (101), `mutation-classification.csv` (35), `counterexamples.csv` (A–I), `defects-and-fixes.csv` (D-01…D-23) |
| Профильные решения | `admission-architecture.md`, `identity-resolution.md`, `temporal-model.md`, `provenance-model.md`, `ingestion-pipeline.md`, `extension-model.md`, `publication-protocol.md`, `editorial-workflow.md`, `transaction-model.md`, `access-control.md`, `search-and-projections.md`, `classification-architecture.md`, `recommendation-architecture.md`, `analytics-architecture.md`, `scalability-model.md`, `recovery-model.md`, `preliminary-cost-model.md`, `stage04-test-plan.md`, `architecture-review.md`, `defects-and-fixes.csv` |
| ADR | `ADR/README.md`, `ADR-013…ADR-033` |
| Контракты | `contracts/README.md`, 13 JSON-контрактов |
| Валидация и тесты | `validation/` (`build_stage03.py`, `stage03_defs.py`, `validate_logical_model.py`, `logical_guards.py`, `mutation_testing.py`, `build_contracts.py`, `contracts_defs.py`, `preflight.py`, `checksums.py`), `tests/`, `fixtures/`, `raw-results/`, `evidence/` |
| Прототипы | `prototypes/pg_smoke_schema.sql`, `prototypes/pg_smoke.py`, `prototypes/README.md` (изолированный smoke, не схема продукта) |

</details>

## 3. Что происходит при правке

Если каталог изменился, пока вы уточняли ссылку, сервер отклонит правку. Сверьте черновик с текущей карточкой и подтвердите сверку.

Если ответ на запрос потерялся, повторите команду с тем же ключом и содержимым. Если правка уже сохранилась, в квитанции будет тот же номер выпуска.

В [контракте редактора](contracts/editorial-change.json) перечислены данные правки. [Условия публикации](contracts/publication.json) определяют, когда её увидят читатели.

<details>
<summary>Технические решения по всем модулям</summary>

### Условия реализации и испытаний

1. **PostgreSQL — каноническое хранилище; единый модульный backend.** 16 логических модулей в одном кластере; микросервисы/распределённый брокер не вводятся. Логическая модель не привязана к ORM/библиотеке.
2. **Типизированное реляционное ядро + управляемые справочники + реестр типизированных расширений.** Универсальный EAV/JSONB не используется как ядро; словари (типы подразделений, уровни, формы финансирования/квот/категорий/оснований, формы контроля, значения расширений) используют общий типизированный механизм `ext.vocabulary_value` с разделением по `vocabulary_ref`; расширения — `ext.extension_definition` + типизированные значения/отношения. H12.1 (JSONB-расширения) отложена.
3. **Утверждения и факты принадлежат типизированным доменным компонентам; provenance — отдельный слой.** `prv.observation → claim → evidence_link → contradiction → gov.editorial_decision → prv.accepted_fact`; `accepted_fact` — квитанция принятия (`claim_refs`/`decision_ref`/`canonical_target_ref`/`canonical_version_ref`/`predicate`/`value_digest`/`value_type`/`schema_version`/`canonicalization_version`), НЕ хранит `accepted_value`; значение читается из канонической версии и проверяется digest. Completeness proof — отдельное assertion; `seat-aggregation-v3` требует complete/fresh proof, `v2` сохранён.
4. **Селективная бивременность.** Полная дорогая бивременность не применяется ко всем 101 компоненту: `bitemporal_fact` — для распределений мест, отношений распределений, стоимости, правил/фактов требований, классификаций, claims/accepted facts, внешних ID, статистики; `valid_time_fact` / `versioned_definition` / `event_log` / `derived_snapshot` / `master_data` — по потребности. Полуоткрытые интервалы `[from, to)`, unknown ≠ infinity, `known_at` только по `recorded_at`, ретро-исправление новой версией с `supersedes_ref`.
5. **Количество мест и область действия.** `ADM-008` (`seat_semantics`, `quantity_semantics`, `target_refs`, `beneficiary_refs`, `campaign_ref`, период), `ADM-009` (отношения), `ADM-010` (производный агрегат с обязательным `query_kind`, контекстом, раздельными `union_completeness`/`coverage_completeness`, bounds, `completeness_proof_ref` для v3); `ADM-020` не содержит мест. Версия `seat-aggregation-v3` добавляет проверку полноты к правилам `seat-aggregation-v2` и примерам AP-01…AP-29.
6. **Идентичность.** Сохраняем внутренний ключ объекта. У внешнего кода проверяем поставщика, область применения и срок. Совпадение имени или кода даёт повод проверить связь. Для слияния нужны свидетельство и решение. При разделении записей сохраняем последующие правки. [Правила идентификации](identity-resolution.md) и [порядок блокировок](concurrency-contract.md) описывают конкурентные изменения и проверку циклов.
7. **Локальные ревизии и выпуск:** immutable content `pub.release` (FSM draft→validated→archived/retracted; active derived) + `pub.release_manifest_entry` (OLD+NEW guards, closure, digest) + append-only `pub.release_validation` (bound to manifest_digest, passed/failed/revoked) + `pub.release_activation` (validation_ref+digest pinned, один active на channel/scope, advisory lock) + `pub.publication_event`/outbox в той же транзакции. Rollback — новая активация; полная копия БД на изменение одного вуза не требуется (H09.3).
8. **Правки редактора.** Предложение сохраняют как неизменяемую редакцию. После проверки и решения редактор отправляет команду публикации. Сервер сверяет прочитанную версию с текущей (CAS). При повторе он сопоставляет ключ команды и отпечаток её содержимого. План опыта S19 с пятью редакторами приведён в [программе испытаний](stage04-test-plan.md).
9. **Доступ:** RBAC + fail-closed scope (explicit/unrestricted/not_applicable/unknown/omitted), mandatory valid_period, server_session identity; PostgreSQL RLS + защищённые представления; отзыв под exclusive advisory lock повышает epoch/authorization_version; emit gate в свежей READ COMMITTED транзакции под shared epoch lock отвергает repeatable-read snapshot/stale epoch/revoked grant; residual network window документирован; владелец/`SECURITY DEFINER` — явный threat model.
10. **Поиск и производные:** только производные `search_document`/`embedding` с версией текста/модели/выпуска/прав; подготовленные E5-векторы (H16.2 conditional), структурные фильтры и проверка доступа до ранжирования, отказ при недостаточности доказательств; полный пересчёт — эталон; статические узкие таблицы без версии (H17.1) отклонены.
11. **Аналитика и пользовательские данные** — отдельные необязательные/персональные контуры: события/показатели не академические факты; `car.saved_result` — неизменяемый снимок по opaque token hash с server-side digest, release/algorithm/policy refs, revocation/retention/delete событиями.
12. **Расширяемость и совместимость:** 20 строк `compatibility-matrix.csv` для существующих API/UI/CLI/прототипов; P-04/P-21/P-26/P-27/P-32 требуют изменения продукта на Stage 05/06; обратная совместимость не обещается там, где новая семантика исправляет ошибочное поведение.

</details>

## 4. Что проверили на этапе 03.1

На отдельной базе PostgreSQL 16.12 воспроизвели одновременные изменения, повтор команд, отзыв доступа и возврат публикации. Проверили, можно ли восстановить прежнее значение по квитанции и обнаружить неполные данные о местах. [Итоги проверки](FINAL_REVIEW.md) и [журналы](raw-results/) относятся к прототипу.

Пять параллельных операций проверяют, как сервер разрешает конфликт. Чтобы узнать, смогут ли пять редакторов разобраться в нём без подсказки, нужен отдельный опыт с людьми. Это сценарий S19 из [программы испытаний](stage04-test-plan.md).

## 5. Какое решение приняли тогда

На этапе 03.1 разрешили перейти к [42 сценариям следующего этапа](stage04-scenarios.csv). В [условиях перехода](GO-NO-GO.md) перечислены проверки нагрузки, прав доступа, переноса классификаций и сроков хранения. [Оставшиеся вопросы того этапа](open-obligations.csv) и [текущее состояние проекта](../PROJECT_STATE.md) относятся к разным датам.

# Publication preflight (Stage 01)

## 1. Полнота
- [x] `stage-01/README.md`
- [x] `stage-01/REPRODUCE.md`
- [x] `stage-01/schema-inventory.csv`
- [x] `stage-01/schema-columns.csv`
- [x] `stage-01/schema-tables.csv`
- [x] `stage-01/entities.csv`
- [x] `stage-01/relationships.csv`
- [x] `stage-01/data-flows.md`
- [x] `stage-01/business-rules.md`
- [x] `stage-01/dependency-map.md`
- [x] `stage-01/as-is-erd.mmd`
- [x] `stage-01/implicit-relationships.mmd`
- [x] `stage-01/problem-register.csv`
- [x] `stage-01/research-mapping.csv`
- [x] `stage-01/hypotheses-mapping.csv`
- [x] `stage-01/legacy-schema-inventory.csv`
- [x] `stage-01/migrations.csv`
- [x] `stage-01/coverage.md`
- [x] `stage-01/acceptance.md`
- [x] `stage-01/PROGRESS.md`
- [x] `stage-01/data-quality/queries.sql`
- [x] `stage-01/data-quality/diagnostics-summary.md`
- [x] `stage-01/data-quality/bundle-vs-snapshot.md`
- [x] `stage-01/data-quality/legacy-core-sqlite-diagnostics.md`
- [x] `stage-01/evidence/verification-report.md`
- [x] `stage-01/evidence/cluster-runs/README.md`
- [x] `stage-01/evidence/cluster-runs/successful-rerun-20261215-011128.log`
- [x] `stage-01/evidence/harness-failures/README.md`
- [x] `stage-01/evidence/tools/reproduce_cluster_check.ps1`
- [x] `stage-01/evidence/tools/verify_artifacts.py`
- [x] `stage-01/evidence/tools/publication_preflight.py`
- [x] `docs/db-v2/PROJECT_STATE.md`
- [x] `docs/db-v2/DECISIONS.md`
- [x] `docs/db-v2/OPEN_QUESTIONS.md`
- [x] `AGENTS.md`

## 2. Машинно-читаемые артефакты
- `schema-inventory.csv`: 1887 строк — OK
- `schema-columns.csv`: 727 строк — OK
- `schema-tables.csv`: 196 строк — OK
- `entities.csv`: 53 строк — OK
- `relationships.csv`: 314 строк — OK
- `problem-register.csv`: 25 строк — OK
- `research-mapping.csv`: 87 строк — OK
- `hypotheses-mapping.csv`: 48 строк — OK
- `legacy-schema-inventory.csv`: 167 строк — OK
- `migrations.csv`: 16 строк — OK
- JSON-файлов валидно: 13

## 3. Внутренние ссылки и ссылки на артефакты
- проверено внутренних ссылок/путей: 20; битых: 0

## 4. Секреты, пароли, токены, персональные данные
- файлов проверено: 131; найдено секретов: 0; найдено PII-совпадений: 0
- крупных файлов >10MB: 0
- бинарных/дамповых файлов: 0

## 5. Отсутствие конфиденциальных дампов/БД и учётных данных
- запрещённых файлов (БД/дампы/ключи/.env): 0

## Итог
- Ошибок: 0
- Предупреждений: 0

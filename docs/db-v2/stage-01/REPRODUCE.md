# Stage 01 — Инструкция по воспроизведению проверок

> Все проверки безопасные: production не используется, секреты/`.env` не читаются, данные не изменяются (`SET default_transaction_read_only = on` / роль только SELECT). Неуспешные запуски сохранены в `evidence/cluster-runs/` и `evidence/harness-failures/`.

## 0. Предварительные условия

- Windows + PowerShell; PostgreSQL 17 binaries: `C:\Program Files\PostgreSQL\17\bin` (`pg_ctl`, `pg_isready`, `psql`, `pg_dump`).
- Репозиторий-объект аудита: `%USERPROFILE%\Documents\ChatGPT\Andromeda_backend_performance` @ `1183cfcdee9e6673824720daddf6d68b12d897a8` (и его `.venv` с Python 3.14; допустим Python 3.11+ с зависимостями workspace).
- Артефакты аудита: `docs/db-v2/stage-01/` в рабочей копии исследования (`бд_андромеда 2`).
- Локальная безопасная копия БД: `%USERPROFILE%\Documents\ChatGPT\Парсеры для Андромеды\postgres-local-copy-academic-data-2026\cluster` (PG 17.4, порт 55432, БД `academic_data_2026_dev`, роль `academic_data_local_reader`, ревизия `de41afbb52c8`).
- Временный кластер для head-схемы (создаётся/используется только локально): `%TEMP%\opencode\pg_audit_tmp\data`, порт 55435, БД `audit_schema_dev` (PG 17.4, ревизия `a419d3e81b7c`).
- Node.js 22+ / npm для frontend-тестов.
- Python 3.11 для `stage-07/code/verify_results.py` (если проверяется исследование).
- **Никакие production-подключения, `.env`, пароли и токены не используются.** DSN в локальных скриптах — только loopback и без пароля (trust/роль SELECT-only).

## 1. Повторный запуск/проверка локальных кластеров (с журналом)

Скрипт сам стартует, ждёт готовности, выполняет read-only SELECT и останавливает оба кластера:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\docs\db-v2\stage-01\evidence\tools\reproduce_cluster_check.ps1
```

Ожидаемый результат (см. `evidence/cluster-runs/successful-rerun-20261215-011128.log`):

- `academic_data_2026_dev|academic_data_local_reader|17.4`, `de41afbb52c8`, `76`;
- `audit_schema_dev|postgres|17.4`, `a419d3e81b7c`, `82`;
- `FINAL_EXIT local=0 temp=0`, код возврата 0.

Неуспешные попытки и их причины: `evidence/cluster-runs/README.md`.

## 2. Метаданные и диагностика локальной копии БД (порт 55432)

Запустите локальную копию (например, скриптом из шага 1, но не останавливая её, либо `pg_ctl` через отдельный процесс/терминал):

```powershell
$pg = 'C:\Program Files\PostgreSQL\17\bin'
$cluster = Join-Path $env:USERPROFILE 'Documents\ChatGPT\Парсеры для Андромеды\postgres-local-copy-academic-data-2026\cluster'
& "$pg\pg_ctl.exe" -D $cluster -l "$cluster\..\postgres-local.log" -o "-h 127.0.0.1 -p 55432" start
```

> На Windows `pg_ctl start` может удерживать pipe PowerShell; используйте `Start-Process`/отдельное окно, как в `reproduce_cluster_check.ps1`.

Извлечение метаданных (read-only):

```powershell
$py = 'C:\Users\LOCAL_USER\Documents\ChatGPT\Andromeda_backend_performance\.venv\Scripts\python.exe'
& $py .\docs\db-v2\stage-01\evidence\tools\extract_pg_metadata.py `
  'postgresql://academic_data_local_reader@127.0.0.1:55432/academic_data_2026_dev' `
  .\docs\db-v2\stage-01\data-quality\local-db-metadata-de41afbb52c8.json
```

39 диагностических SQL-запросов (скрипт использует READ ONLY транзакцию и перезаписывает `data-quality/results/` и `diagnostics-summary.md`):

```powershell
& $py .\docs\db-v2\stage-01\data-quality\run_local_db_diagnostics.py
```

Схема локальной копии:

```powershell
& "$pg\pg_dump.exe" -h 127.0.0.1 -p 55432 -U academic_data_local_reader -d academic_data_2026_dev `
  --schema-only --no-owner --no-privileges `
  -f .\docs\db-v2\stage-01\data-quality\local-db-schema-de41afbb52c8.sql
```

Остановка кластера:

```powershell
& "$pg\pg_ctl.exe" -D $cluster stop -m fast
```

## 3. Head-схема на одноразовом временном кластере PG17 (порт 55435)

Если временный кластер уже существует (`%TEMP%\opencode\pg_audit_tmp\data`), можно сразу запустить его и перейти к применению/проверке миграций. Для создания с нуля:

```powershell
$pg = 'C:\Program Files\PostgreSQL\17\bin'
$base = Join-Path $env:TEMP 'opencode\pg_audit_tmp'
New-Item -ItemType Directory -Force -Path $base | Out-Null
& "$pg\initdb.exe" -D "$base\data" -U postgres --auth=trust --encoding=UTF8 --locale=C
& "$pg\pg_ctl.exe" -D "$base\data" -l "$base\server.log" -o "-h 127.0.0.1 -p 55435" start
& "$pg\createdb.exe" -h 127.0.0.1 -p 55435 -U postgres audit_schema_dev
```

Применение всех 16 миграций (диагностический обход проверки PG16 только в памяти; **только для audit_schema_dev на 127.0.0.1:55435**, не для production):

```powershell
$repo = Join-Path $env:USERPROFILE 'Documents\ChatGPT\Andromeda_backend_performance'
Push-Location $repo
$env:ACADEMIC_DATA_ENV = 'development'
$env:ACADEMIC_DATA_DATABASE_URL = 'postgresql+psycopg://postgres@127.0.0.1:55435/audit_schema_dev'
& .\.venv\Scripts\python.exe .\..\..\..\Users\LOCAL_USER\Documents\ChatGPT\бд_андромеда 2\docs\db-v2\stage-01\evidence\tools\apply_head_migrations_pg17.py
Pop-Location
```

> Удобнее передать абсолютный путь к `apply_head_migrations_pg17.py` (скрипт проверяет, что DSN указывает на `127.0.0.1:55435/audit_schema_dev`). Ожидается `MIGRATION_OK revision= a419d3e81b7c`.

Извлечение метаданных и дампа head:

```powershell
& $py .\docs\db-v2\stage-01\evidence\tools\extract_pg_metadata.py `
  'postgresql://postgres@127.0.0.1:55435/audit_schema_dev' `
  .\docs\db-v2\stage-01\evidence\schema-head-a419d3e81b7c\metadata.json
& "$pg\pg_dump.exe" -h 127.0.0.1 -p 55435 -U postgres -d audit_schema_dev `
  --schema-only --no-owner --no-privileges `
  -f .\docs\db-v2\stage-01\evidence\schema-head-a419d3e81b7c\schema-head-a419d3e81b7c.sql
```

Проверка ORM↔БД и Alembic (в каталоге репозитория, с тем же `ACADEMIC_DATA_DATABASE_URL`):

- `alembic-check-head.txt` — результат `command.check(build_alembic_config())` после monkeypatch `verify_server_identity`; ожидается `No new upgrade operations detected.` (с предупреждением о цикле FK `proposals ↔ proposal_revisions`).
- `orm-vs-db-head-authoritative.json` — сравнение `inspect(engine)` с `andromeda_db.models.Base.metadata` (кроме `academic_data_alembic_version` отличий нет).

Остановка временного кластера:

```powershell
& "$pg\pg_ctl.exe" -D "$base\data" stop -m fast
```

## 4. Bundle current: валидация и dry-run (без БД)

```powershell
$repo = Join-Path $env:USERPROFILE 'Documents\ChatGPT\Andromeda_backend_performance'
Push-Location $repo
$env:ACADEMIC_DATA_ENV = 'test'
$env:ACADEMIC_DATA_DATABASE_URL = ''
$out = Join-Path $env:USERPROFILE 'Documents\ChatGPT\бд_андромеда 2\docs\db-v2\stage-01\evidence'
& .\.venv\Scripts\academic-data.exe bundle validate --input .\data\bmstu-2026 --output "$out\bundle-validate-current.json"
& .\.venv\Scripts\academic-data.exe bundle import --input .\data\bmstu-2026 --dry-run --output "$out\bundle-dryrun-current.json"
Pop-Location
```

Ожидается: `valid=true`, 0 errors, 1 warning, digest `1b44c9ecbe03136acd31ce0898fa65975b7ed2d9d7a164c458da575e68bae5e0`; dry-run `database_connection_opened=false`, release `bmstu-2026:1b44c9ec...:bmstu-2026-bundle-v5`.

## 5. Baseline-тесты (без изменения кода)

```powershell
# Python (из корня Andromeda_backend_performance)
$env:ACADEMIC_DATA_DATABASE_URL = ''
$env:PYTHONUTF8 = '1'
& .\.venv\Scripts\python.exe -m pytest -q
# ожидается: 181 passed, 29 skipped, 1 warning (skip'ы PG16/Directus integration)

# React unit tests
Push-Location .\apps\web-react-poc
npm test    # vitest run --config vitest.config.ts: 180 passed, 22 files
Pop-Location

# Vanilla frontend
Push-Location .\apps\web
npm test    # node --test: 23 passed
Pop-Location
```

Логи baseline: `evidence/pytest-baseline.log`, `evidence/vitest-baseline.log`, `evidence/web-test-baseline.log`.

## 6. SQLite старого ядра (read-only)

Файл: `D:\andromeda-live-all-20260919.db` (если доступен). Открывать только `file:...?mode=ro`; агрегатные запросы — в `data-quality/legacy-core-sqlite-diagnostics.md/.json`. Пример:

```powershell
& $py -c "import sqlite3; con=sqlite3.connect(r'file:D:\andromeda-live-all-20260919.db?mode=ro', uri=True); cur=con.cursor(); print(cur.execute('pragma integrity_check').fetchone()); print(cur.execute('select * from alembic_version').fetchone()); con.close()"
```

## 7. Проверка материалов исследования

```powershell
$py311 = 'C:\Users\LOCAL_USER\AppData\Local\Programs\Python\Python311\python.exe'
Push-Location 'C:\Users\LOCAL_USER\Documents\ChatGPT\бд_андромеда 2\stage-07'
& $py311 .\code\verify_results.py
Pop-Location
```

Ожидается `EXIT=0` и статусы `19/7/22` по гипотезам и `55/29/2/1` по сценариям (`evidence/research-stage07-verify.log`).

## 8. Пересборка и проверка артефактов

Генерация производных CSV/диаграмм (после обновления metadata JSON и локальных результатов):

```powershell
$tools = '.\docs\db-v2\stage-01\evidence\tools'
& $py "$tools\build_schema_artifacts.py"
& $py "$tools\build_legacy_inventory.py"
& $py "$tools\build_entities.py"
& $py "$tools\build_relationships.py"
& $py "$tools\build_problem_register.py"
& $py "$tools\build_research_mapping.py"
```

Проверка полноты/ссылок/секретов:

```powershell
& $py "$tools\verify_artifacts.py"
& $py "$tools\publication_preflight.py"
```

Ожидается 0 ошибок; отчёты — `evidence/verification-report.md`, `evidence/publication-preflight.md`.

## 9. Известные ограничения воспроизведения

- Production-БД, бэкапы, Directus runtime, PG16 integration и Playwright e2e недоступны/не запускались (см. `acceptance.md`, `coverage.md`).
- Сервис требует PostgreSQL 16, а безопасная локальная копия и временный кластер — PG 17.4; для head-схемы версия проверки обходится только в памяти диагностического скрипта (не для production).
- Временный кластер создаётся в `%TEMP%` и может быть удалён системой; при отсутствии его можно пересоздать шагами §3.
- Часть legacy-систем (old core/D/Campus) проверялась статически; live-БД Campus/D недоступны.
- Неуспешные запуски сохранены в `evidence/cluster-runs/` и `evidence/harness-failures/`.

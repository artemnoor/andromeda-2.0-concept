# Отчёт о проверке артефактов и ссылок Stage 01

## 1. Обязательные файлы
- [x] `README.md` (23666 bytes)
- [x] `REPRODUCE.md` (12163 bytes)
- [x] `schema-inventory.csv` (960484 bytes)
- [x] `entities.csv` (35700 bytes)
- [x] `relationships.csv` (145815 bytes)
- [x] `data-flows.md` (35586 bytes)
- [x] `business-rules.md` (32583 bytes)
- [x] `dependency-map.md` (24334 bytes)
- [x] `as-is-erd.mmd` (15644 bytes)
- [x] `implicit-relationships.mmd` (4540 bytes)
- [x] `problem-register.csv` (52193 bytes)
- [x] `research-mapping.csv` (65871 bytes)
- [x] `hypotheses-mapping.csv` (26249 bytes)
- [x] `coverage.md` (17957 bytes)
- [x] `acceptance.md` (8199 bytes)
- [x] `PROGRESS.md` (6262 bytes)
- [x] `data-quality/queries.sql` (33782 bytes)
- [x] `data-quality/diagnostics-summary.md` (19026 bytes)
- [x] `data-quality/bundle-vs-snapshot.md` (4187 bytes)
- [x] `evidence/verification-report.md` (3908 bytes)
- [x] `evidence/publication-preflight.md` (2817 bytes)
- [x] `evidence/cluster-runs/README.md` (3765 bytes)
- [x] `evidence/cluster-runs/successful-rerun-20261215-011128.log` (1951 bytes)
- [x] `evidence/schema-head-a419d3e81b7c/metadata.json` (1739368 bytes)

## 2. CSV-артефакты
- `schema-inventory.csv`: 1887 строк, 17 колонок
- `schema-columns.csv`: 727 строк, 10 колонок
- `schema-tables.csv`: 196 строк, 17 колонок
- `entities.csv`: 53 строк, 11 колонок
- `relationships.csv`: 314 строк, 14 колонок
- `problem-register.csv`: 25 строк, 14 колонок
- `research-mapping.csv`: 87 строк, 12 колонок
- `hypotheses-mapping.csv`: 48 строк, 8 колонок
- `legacy-schema-inventory.csv`: 167 строк, 12 колонок
- `migrations.csv`: 16 строк, 8 колонок
- `schema-inventory.csv`: уникальных ID 1887, дублей 0
- `entities.csv`: уникальных ID 53, дублей 0
- `relationships.csv`: уникальных ID 314, дублей 0
- `problem-register.csv`: уникальных ID 25, дублей 0
- `research-mapping.csv`: уникальных ID 87, дублей 0
- `hypotheses-mapping.csv`: уникальных ID 48, дублей 0

## 3. Сверка schema-inventory с метаданными head
- `schema`: inventory=4, metadata=4 OK
- `table`: inventory=82, metadata=82 OK
- `view`: inventory=57, metadata=57 OK
- `read_model_table`: inventory=57, metadata=57 OK
- `column`: inventory=727, metadata=727 OK
- `constraint`: inventory=575, metadata=575 OK
- `index`: inventory=339, metadata=339 OK
- `trigger`: inventory=19, metadata=19 OK
- `function`: inventory=7, metadata=7 OK
- `role`: inventory=4, metadata=4 OK
- `migration`: inventory=16, metadata=16 OK
- все 82 public-таблиц присутствуют в schema-tables.csv
- migrations.csv покрывает все 16 файлов Alembic
- FK текущей схемы: metadata=192, relationships.csv=192

## 4. Сопоставление с исследованием
- сценариев: 87 (ожидается 87), гипотез: 48 (ожидается 48)
- problem-register: 25 проблем; ссылки на проблемы проверены

## 5. Проверка ссылок на файлы и функции
- проверено ссылок: 67, успешно: 67, ошибок: 0

## 6. Гигиена артефактов, Mermaid, секреты
- CJK-символы: 0 файлов
- потенциальные секреты по шаблонам: 0
- `as-is-erd.mmd`: базовая проверка Mermaid OK
- `implicit-relationships.mmd`: базовая проверка Mermaid OK

## 7. JSON-артефакты
- проверено JSON-файлов: 13

## Итог
- Ошибок: 0
- Предупреждений: 0

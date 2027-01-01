# Диагностика локальной SQLite-копии старого ядра (`D:\andromeda-live-all-20260919.db`)

> Источник: локальный файл `D:\andromeda-live-all-20260919.db` (376 705 024 байт, 2026-09-20), открыт **только на чтение** (`file:...?mode=ro`). Содержит 35 таблиц (34 доменных + `alembic_version`) и 89 индексов; `PRAGMA integrity_check = ok`; `alembic_version = 0022_ingestion_concurrency` (совпадает с head старого ядра).
> Персональные таблицы (`accounts`, `auth_sessions`, `user_profiles`, `proftest_answer_sessions`, `proftest_analytics_events`) и `events`/`venues` в этой копии **пусты (0 строк)**; персональные данные не выгружались. В `decision_analytics_events` 5 строк, `decision_contexts` 2 строки — содержимое не публикуется.

## Фактические агрегаты (read-only SQL)

| Таблица / проверка | Результат |
|---|---|
| `universities` | 2: `university:bmstu` (Москва), `university:hse` (Москва) |
| `directions` | 92: BMSTU 54, HSE 38 |
| `educational_programs` | 230: BMSTU 134, HSE 96; дублей `code` нет; у одного направления бывает до 8 программ (например, `direction:bmstu:09.03.01` — 8) |
| `curricula` | 228 |
| `curriculum_items` | 23 646; `semester` NULL у 9 040 (38,2%), диапазон semester 1..12, `hours` 0..912 (5 строк с 0, >1000 нет) |
| `disciplines` | 7 318; дублей `normalized_name` нет |
| `curriculum_item_assessments` | 14 320 |
| `admission_offerings` | 1 777 на 183 программы; годы: 2023=371, 2024=385, 2025=322, 2026=608, **2030=91**; `places` NULL у 1 426 (80,2%); `funding_type`: budget 720 (19 506 мест), paid 686 (11 692), unknown 371 (NULL); `study_form`: full_time 486, unknown 1 291 |
| `admission_exam_requirements` | 1 040 (314 offerings), minimum_score 25..75 |
| `admission_passing_scores` | 2 132; типы: average 371 (198.69..303.6), budget 1 286 (10..335), paid 475 (124..304) |
| `admission_quotas` | 59: separate 38 (270 мест), targeted 21 (1 695) |
| `admission_tuition` | 293; `academic_year` NULL у 248 (84,6%), значение `'2030'` у 45; суммы 264 500..1 300 000 |
| Ссылочная целостность (программы→направления, планы→программы, строки→планы) | 0 сирот по проверенным связям |
| `source_snapshots` | 2 537, все SHA-256 уникальны; captured_at 2026-09-19 18:42:54..20:51:04 (один сеанс загрузки); типы: HSE curriculum document 1 282, BMSTU curriculum metadata 520, BMSTU curriculum document 130, HSE index 97, BMSTU orders 25 и др. |
| `raw_source_records` | 88 211: CurriculumRow 71 358, Admission 13 104, SourceGap 3 035, Program 510, Direction 202, University 2 |
| `ingest_runs` | 13: completed/reconciled 8, failed/failed 5 |
| `events`, `venues`, link-таблицы; `accounts`; `user_profiles`; `proftest_*` | 0 строк |

## Выводы для аудита

1. Локальная SQLite-копия старого ядра содержит реальные академические данные **двух вузов (BMSTU + HSE)**, в отличие от текущего academic monorepo (только BMSTU). Это подтверждает ценность старых данных и риск их потери при переходе.
2. Качество данных старого ядра имеет существенные пробелы: 80% предложений без `places`, 72,6% без `study_form`, 38% строк плана без семестра, 84,6% стоимости без учебного года, 91 предложение с годом 2030 (вне ожидаемого 2023–2026), 371 предложение с `funding_type=unknown`, 5 упавших ingest-запусков. Эти данные нельзя без проверки переносить в новую модель.
3. `accounts`/`user_profiles`/`proftest_*`/`events` пусты — в этой копии нет пользовательского контура; схемы существуют, но реальные данные пользователей/профтеста/аналитики в ней отсутствуют (кроме 2 decision_contexts и 5 analytics events, не раскрываются).
4. Сырые источники занимают основную часть файла (88 211 записей, 2 537 снимков на 376 МБ); retention/дедупликация не настроены.

"""Build research-mapping.csv (87 scenarios) and hypotheses-mapping.csv (48 hypotheses)."""
from __future__ import annotations
import csv
import json
from pathlib import Path

STAGE = Path(__file__).resolve().parents[2]
RESEARCH = Path.home() / Path(r"Documents\ChatGPT\бд_андромеда 2")

# scenario_id -> (current_status, related_problem_ids, evidence, note)
SCEN: dict[str, tuple[str, str, str, str]] = {
    "T01": ("соответствует (частично)", "P-06;P-25", "DQ02; external_key distinct; React uses external_key; API returns list with codes", "Код программы не уникален, но API/external_key разделяют записи; поиск по коду вернёт все совпадения."),
    "T02": ("не проверено", "P-06;P-17", "DQ74 (1 университет); external_key format program:bmstu:...; нет второго вуза в данных", "Мультивузовые коллизии локальных кодов не проверены; unique только (release,external_key)."),
    "T03": ("соответствует (частично)", "P-07;P-18", "departments.faculty_name nullable text; нет parent FK/таблицы факультетов; schema-columns", "Фиктивный факультет не создаётся, но иерархия не выражена: faculty_name — строка."),
    "T04": ("не соответствует", "P-07;P-18", "DQ52: program_dept relation_type NULL 152; direction_departments relation_type nullable; metadata constraints", "Роли кафедр не заполнены/не формализованы; повторный импорт сохраняет одну связь на пару."),
    "T05": ("не применимо", "P-18", "нет иерархии подразделений (departments без parent_id); source_relationships без цикл-проверки", "Сценарий циклов подчинения не применим к текущей модели иерархии (её нет)."),
    "T06": ("не проверено", "", "schema constraints; нет теста на допустимые множественные роли", "Допустимые связи program↔department допускаются FK; роли ограничены CHECK только для program departments."),
    "T07": ("соответствует (частично)", "P-01;P-09", "immutable release + new release publication; curriculum identity docs; 14165 items", "Часы не перезаписываются in-place приложением; но 56 таблиц без immutable-триггера (P-01), 289 строк без semester."),
    "T08": ("соответствует (частично)", "P-04;P-25", "admission-model.ts:selectRelatedPools/metricValue; DQ50 7356 vs 10758", "Текущий React выбирает один приоритетный набор пулов; API/сырые данные допускают двойной учёт."),
    "T09": ("соответствует (частично)", "P-21;P-22", "prof-test snapshot 127/152; DQ13/DQ22; UI gaps admission-model", "Не все профили/планы участвуют (25 unavailable); UI места показывает частичные значения, но покрытие неполное."),
    "T10": ("соответствует (частично)", "P-10", "React null/unknown handling tests; API DTO nullable; DQ22/DQ32", "API сохраняет NULL и различает значения; campus/period контекст неполный."),
    "T11": ("не проверено", "P-10", "mapper admissions; city nullable; нет теста на город по умолчанию", "В academic mapper нет подстановки города; для всех источников/старых систем не проверено."),
    "T12": ("соответствует (частично)", "P-01;P-09;P-11", "proposals workflow/revisions/events; 560 manual review; P-01 immutability gap", "Изменения проходят через новый выпуск/ревью, но темпоральность и защита committed-строк неполны."),
    "T13": ("не соответствует", "P-18", "rule_scopes/rule_packs/rule_pack_versions: 0 строк; нет оценщика правил в academic", "Правила приёма как версионируемые policy packs не реализованы (таблицы — задел)."),
    "T14": ("соответствует (частично)", "P-22", "CHECK допускает NULL score/minimum_score; React display unknown; DQ22", "Неопределённость сохраняется (NULL), но в API/UI не всегда явно отделена от отсутствия данных."),
    "T15": ("соответствует (частично)", "P-05;P-11", "exact-key review; manual_review 560; docs INGESTION_OPERATIONS", "Порядок строк не решает конфликт: конфликты идут в manual_review; правила приоритета не формализованы."),
    "T16": ("соответствует (частично)", "P-11;P-17", "packages/release-bundles strict paths/datasets; bundle validate warnings", "Закрытый реестр датасетов и проверка путей; неизвестные вложенные ссылки идут в manual review (167), а не теряются."),
    "T17": ("соответствует (частично)", "P-01;P-05", "proposals/revisions/evidence/events + release archive (head); P-01 guard gap; DQ13", "Два снимка/история решений поддерживаются структурой, но immutable-триггеры не на всех таблицах."),
    "T18": ("соответствует (частично)", "P-20", "publish_projection idempotency + proposals CAS; tests 181 passed, integration PG16 skipped", "Идемпотентность реализована; PG16 интеграционные тесты в аудите не запускались."),
    "T19": ("соответствует (частично)", "P-19", "proposals state machine/events; нет UI трёх версий/предпросмотра; T19/S19", "Конфликт/версии в БД есть, редакторского интерфейса с тремя версиями нет."),
    "T20": ("соответствует (частично)", "P-14", "API GET-only; DB roles/grants; Directus permissions tests skipped locally", "Сервер отклоняет запись (нет маршрутов, read-only роли); права на уровне строк/связанных объектов не проверены вживую."),
    "T21": ("соответствует (частично)", "P-07", "FK composite release-scope; CHECK; metadata; DQ73 0 mismatches", "СУБД отвергает недопустимое членство через FK/CHECK; но текстовые/polymorphic связи без FK."),
    "T22": ("соответствует (частично)", "P-09;P-01", "rollback_release + release archive; DQ63 один выпуск в снимке; valid_from/to NULL", "Откат выпуска реализован; as-of исторические ответы внутри выпуска не поддержаны."),
    "T23": ("соответствует (частично)", "P-19;P-01", "proposal_revisions/rebase; proposal_workflow; нет UI", "Второй пакет пересобирается и проверяется (rebase), но без редакторского UI и полной immutable-защиты."),
    "T24": ("соответствует (частично)", "P-20", "advisory lock, CAS, stale base checks; integration tests skipped", "Устаревшая команда отклоняется кодом; проверка на PG16 не выполнена."),
    "T25": ("не проверено", "", "mapper no-op при том же digest; внешние live-источники не проверялись", "Неизменность официальной выдачи при повторном импорте не проверялась в этом аудите."),
    "T26": ("соответствует (частично)", "P-01;P-03", "release archive/rollback; local snapshot only v3; P-01", "Истории/ссылки разделены по release_id; воспроизводимость прошлой публикации ограничена отсутствием архива в снимке и guard gap."),
    "T27": ("соответствует (частично)", "P-10", "campus_scope unverified 9/5; manual_review; frontend scope labels", "Неподтверждённый кампус виден в manual review; строгого исключения из всех итогов нет."),
    "T28": ("не соответствует", "P-04", "DQ50 7356 vs 10758; 80 quota conflicts open; admission-model UI mitigation", "UI смягчает выбор пулов, но API/БД не выявляют дублирующий вклад до выдачи для всех потребителей."),
    "T29": ("соответствует (частично)", "P-04;P-22", "metricValue known/conflicts; DQ22/DQ40", "UI различает известные/неизвестные места, но общий итог при неполном покрытии не всегда отсутствует."),
    "T30": ("соответствует (частично)", "P-04;P-25", "admission-model канонические квоты/строки без суммы", "Отдельные строки квот показываются; серверная защита от неверной суммы отсутствует."),
    "T31": ("соответствует (частично)", "P-19;P-01", "proposals workflow; нет UI и полноценной блокировки зависимых ответов", "Исправление сохраняется как предложение/выпуск, но старые ответы не приостанавливаются автоматически."),
    "T32": ("не проверено", "P-21;P-22", "study_plans 127 parsed/25 unavailable; selected latest verified plan; snapshot 127", "Выбор одного плана/траектории ограничен; 25 программ без плана; учебные планы 1:1, версии не сосуществуют."),
    "T33": ("соответствует (частично)", "P-09;P-01", "release rollback; valid_from/to NULL; DQ32", "Прошлый выпуск можно вернуть указателем; внутри выпуска исторические тарифы/периоды не выражены."),
    "T34": ("соответствует (частично)", "P-09;P-21", "snapshot pinned release + fail closed; rule packs empty", "Неизвестность сохраняется, право не обещается; повтор на прежней версии возможен только через rollback/переключение указателя."),
    "T35": ("соответствует (частично)", "P-20", "proposal publication validates exact review event + stale base; PG16 tests skipped", "Зависимости и свежесть согласования перепроверяются кодом; интеграционная проверка не выполнялась."),
    "T36": ("соответствует (частично)", "P-21", "React assertSingleRelease/release_key guard; proposal idempotency; snapshot mismatch 4a9048 vs 1b44c9", "Клиент не смешивает выпуски; производный snapshot может быть от другого digest."),
    "T37": ("соответствует (частично)", "P-01;P-05;P-09", "rollback/archive structure; DQ13/DQ14 evidence gaps", "Откат и архив предусмотрены; evidence/цитаты и immutable-триггеры неполны."),
    "T38": ("соответствует (частично)", "P-05;P-11;P-06", "rule manual review; no automatic merge; external_key identity", "Автоматического присвоения нет; обратная ссылка зависит от evidence/ручного разрешения."),
    "T39": ("соответствует (частично)", "P-04;P-05", "source_observations raw retained; admission-model partial places", "Исходное поле сохраняется; зависимый расчёт не всегда помечается как неполный."),
    "T40": ("соответствует (частично)", "P-05;P-09", "DQ61 quoted_fragment NULL 13886; DQ32 periods NULL", "Evidence bridge есть, но независимые доказательства/цитаты и периоды не сохранены в снимке."),
    "T41": ("соответствует (частично)", "P-07;P-10", "requirement trees with operator/category; language field nullable", "Деревья требований поддержаны; язык/категории не образуют строгих отдельных конкурсов без доработки."),
    "T42": ("соответствует (частично)", "P-09;P-01", "release rollback/activation; frontend legacy links", "Старые фильтры/ссылки работают в рамках release_key; откат не теряет правки, т.к. выпуски раздельны, но guard gap."),
    "T43": ("соответствует (частично)", "P-16;P-11", "publish transaction all-or-nothing; manual review per issue; no per-table isolation", "Ошибка публикации откатывается целиком; ошибка одного источника не изолируется частично, а идёт в gaps."),
    "T44": ("соответствует (частично)", "P-21;P-16", "React active release check; trigger Directus refresh; snapshot stale risk", "API/UI обновляются при смене active; старую версию можно вернуть rollback; производный snapshot нужно перегенерировать."),
    "T45": ("не проверено", "P-05;P-17", "research T45 открыт (нужен новый вуз + независимая разметка); текущий аудит не имеет нового вуза", "Сценарий независимой проверки переноса на новый вуз остаётся открытым."),
    "T46": ("соответствует (частично)", "P-05;P-12", "source_artifacts/source_relationships; старые системы дублируют", "Оба пути (артефакт и связь) есть в academic-data; между системами нет единого источника."),
    "T47": ("не соответствует", "P-05;P-06", "manual_review_items без group split/owner mapping; нет группового разделения", "После разделения ошибочно объединённых групп адресные правки не отслеживаются."),
    "T48": ("не соответствует", "P-09;P-11", "valid_from/to NULL; manual_review unversioned; нет правил приоритета", "Происхождение/дата применимости не установлены; голоса страниц не решают конфликт, но и правила приоритета нет."),
    "T49": ("не проверено", "P-14;P-13", "API roles/grants; нет row-level доступа/приватных строк; Directus tests skipped", "Проверка карточек/агрегатов/поиска/кэша под разными ролями не выполнена; в academic нет закрытых строк."),
    "T50": ("соответствует (частично)", "P-01;P-16", "publish rebuilds full release/projection; proposal approval binding; PG16 tests skipped", "Перед публикацией пересчитывается весь выпуск; отдельное согласование при изменении результата не автоматизировано."),
    "T51": ("соответствует (частично)", "P-07;P-17", "unresolved offerings 21, manual review, exact-key no auto link", "Некорректное действие не блокируется автоматически; исходник сохраняется, связь остаётся unresolved."),
    "T52": ("соответствует (частично)", "P-09;P-10", "scope strings + period NULL; DQ32/DQ33", "Контекст есть частично (кампания/направление/кафедра/форма), но периоды и кампусы не подтверждены."),
    "T53": ("соответствует (частично)", "P-08", "bundle validator strict; classification Jev docs mismatch; needs_review 4240", "Структурная проверка отклоняет некорректные данные; семантическая привязка классификации требует проверки."),
    "T54": ("соответствует (частично)", "P-04;P-22", "DQ22 50 NULL/32 zero pools; admission-model placeText/unknown", "Ошибка не превращается в 0 в текущем React; API/БД содержат 0 и NULL, старые клиенты могут путать."),
    "T55": ("соответствует (частично)", "P-05;P-11", "source_observations/manual_review сохраняют кандидатов; нет реестра сущностей", "Кандидат сохраняется и не регистрируется автоматически; новая сущность не создаётся без ревью."),
    "T56": ("не применимо", "P-14", "в academic-data нет скрытых/приватных строк; row-level security не настроена", "Проверка утечки скрытых сущностей неприменима к открытому академическому каталогу; для будущих закрытых данных не реализовано."),
    "T57": ("не применимо", "P-18", "Graph Explorer не реализован (README); нет graph API", "Сценарий графа/объяснения путей не реализован."),
    "T58": ("соответствует (частично)", "P-16;P-01", "trigger refreshes Directus; API pinned release; PG16 tests skipped", "Зависимые ответы обновляются синхронно в транзакции активной смены; при сбое триггера транзакция откатывается."),
    "T59": ("соответствует (частично)", "P-17", "валидатор bundle закрытый список/строгие проверки; live coverage ограничено", "Проверка разбиения отклоняет некорректный набор в validator; для новых источников не проверено."),
    "T60": ("соответствует (частично)", "P-14", "proposal binding + advisory lock + OS actor; нет реальной authn/z", "Перед записью перепроверяются контекст/база/событие; права ограничены только локальной OS-политикой."),
    "T61": ("соответствует (частично)", "P-06;P-17", "external_key включает источник (program:bmstu:...); 1 вуз", "Разные ID и пути к вузу есть в ключах; мультивузовость не проверена."),
    "T62": ("соответствует (частично)", "P-20", "idempotent publish/proposals; integration tests skipped", "Один результат и одна связь обеспечиваются транзакцией/ключами; PG16-тесты не запускались."),
    "T63": ("соответствует (частично)", "P-01;P-16", "transaction atomic; public API reads committed active release; search client current release", "Частичной записи нет (транзакция), утечки в поиске нет (публичный активный выпуск); guard gap остаётся."),
    "T64": ("не применимо", "P-24", "в academic нет событий/организаторов; events есть в old core/Campus", "Сценарий события и второго организатора относится к другим системам (old core/Campus), не к academic-каталогу."),
    "T65": ("соответствует (частично)", "P-11", "JSONL null/bool/missing validation; validator; DQ42", "Различимость null/false/отсутствия в bundle проверяется валидатором; в старых системах/UI не везде."),
    "T66": ("соответствует (частично)", "P-01;P-19", "review_decisions.jsonl append-only; proposals history; immutable gap", "Отклонение не удаляет предыдущие связи/решения; история хранится, но не все таблицы защищены триггерами."),
    "T67": ("не применимо", "P-14", "нет закрытых строк/RLS в academic", "Сценарий отсутствия в счётчиках закрытой записи не применим к открытому каталогу."),
    "T68": ("соответствует (частично)", "P-02;P-06", "exact-key reconciliation; migration divergence; one university", "Сопоставление ID проверяется, история хранится; ветки миграций расходятся, мультивузовые ID не проверены."),
    "S01": ("соответствует (частично)", "P-06;P-17", "DQ02; external_key; 1 университет; research S01", "4 контекста шифра не проверены (1 вуз); коды программ дублируются, но external_key разделяет."),
    "S02": ("соответствует (частично)", "P-04;P-10", "DQ50/DQ40/DQ41; admission-model", "Цена не переносится по году автоматически (academic_year_label), но сумма мест/конфликты пулов остаются."),
    "S03": ("соответствует (частично)", "P-07;P-10", "requirement sets/applicant_category_text; нет языка как отдельного конкурса", "Язык/категории не образуют строгих двух конкуренций; наборы требований частично разделены."),
    "S04": ("не соответствует", "P-09", "DQ32 valid_from/to NULL у всех 340 tuition; academic_year_label строка", "Исторические тарифы не имеют периодов действия; воспроизведение 460000/450000 по датам не обеспечено."),
    "S05": ("соответствует (частично)", "P-05;P-11", "DQ14 560 open; source_observations/evidence; manual_review", "Утверждения/источники сохраняются раздельно, автоматических победителей нет; обратный путь к цитате неполон."),
    "S06": ("соответствует (частично)", "P-20", "idempotency/CAS/transaction code; PG16 tests skipped", "0 частичных записей/дублей по коду; нагрузочный/интеграционный прогон 100 повторов не выполнялся."),
    "S07": ("не соответствует", "P-16;P-09", "single active pointer; synchronous refresh; no versioned views for all releases", "Публично виден только активный выпуск (старые через rollback), а не 30 выпусков одновременно во всех представлениях."),
    "S08": ("не применимо", "P-14", "нет row-level security/закрытых ролей в academic; Directus read-only", "Сценарий отзыва доступа на закрытых строках в academic-data не реализован; проверка ролей не выполнялась."),
    "S09": ("соответствует (частично)", "P-03;P-16", "data_release_bundle_artifacts (head), rollback/activation; backup/restore unverified; local snapshot lacks table", "Архив выпуска хранится в БД; production backup/restore и 30-мин окно не проверены."),
    "S10": ("не соответствует", "P-17;P-18", "schema fixed 82 tables; no type/property registry; docs architecture", "Новый вид/свойство/связь требует миграции/кода; реестра типов нет."),
    "S11": ("не соответствует", "P-18", "фиксированные таблицы/строки; нет синонимов/онтологии; research H13.1", "Синонимы и свойства совета не управляются словарём; дубли типов не предотвращаются."),
    "S12": ("соответствует (частично)", "P-05;P-11", "source_artifacts 498 (40 omitted/not captured), 560 manual review, 17 documents/74 pages", "Оригиналы частично сохранены, текущие записи и история есть; 40 артефактов недоступны, evidence неполон."),
    "S13": ("соответствует (частично)", "P-08;P-19", "proposals moderation + 0 auto-publish; classification needs_review 4240; Jev mismatch", "Кандидаты идут через ревью, автопубликации нет; классификация/семантика требуют проверки."),
    "S14": ("не соответствует", "P-15", "catalog-search substring only; research H16.2/H16.3; no search API", "Текущий поиск — подстрока на клиенте; нет BM25/E5; исследование показывает 1/4 на перефразировках."),
    "S15": ("не проверено", "P-16;P-20", "local dataset small; no production load tests; stage-10/11 numbers on prototypes", "Пороговые p95/ошибки на текущем production-стеке не измерялись."),
    "S16": ("не проверено", "P-16", "stage-07 retest: S16a один прогон превысил порог; длительные окна открыты", "Нагрузочный профиль/длительные окна для текущей системы не запускались."),
    "S17": ("не проверено", "P-16;P-20", "stage-11 decision: S17/тарифы открыты; нет ставок", "Денежная стоимость владения не измерена."),
    "S18": ("не применимо", "P-18", "Graph Explorer/графовые API не реализованы", "Сценарий кратчайших путей графа не применим к текущей системе."),
    "S19": ("не соответствует", "P-19", "нет редакторского web UI; CLI/CSV; S19 требует 5 редакторов; открыто", "Редакторская цепочка не измерена; интерфейса редактирования нет."),
}

HYP: dict[str, tuple[str, str, str]] = {
    # hypothesis_id: (current_system_fit, related_problem_ids, current_evidence)
    "H01.1": ("частично", "P-06;P-07", "external_key + source-scoped ID; multi-vuz identity not tested; duplicates programs"),
    "H01.2": ("нет", "P-06", "identity without model ranking; external_key exact"),
    "H01.3": ("нет", "P-06;P-19", "no group split/undo mechanism; manual review only"),
    "H02.1": ("частично", "P-07;P-04", "composite release-scope FKs + NOT NULL on FKs; but text/polymorphic links have no FK; evidence bridges optional"),
    "H02.2": ("частично", "P-07;P-04", "validator/check of links; no graph validation (no graph)"),
    "H03.1": ("частично", "P-10", "campus_scope/target_org fields but strings/unverified; no context entity"),
    "H03.2": ("частично", "P-10;P-22", "requirements trees/unknowns; scope periods incomplete"),
    "H04.1": ("нет", "P-09", "valid_from/to NULL; no bitemporal"),
    "H04.2": ("частично", "P-09;P-01", "release history + rollback/archive; guard gap; no as-of within release"),
    "H05.1": ("частично", "P-05", "locator JSON + field_path; quoted_fragment NULL; no fragment table"),
    "H05.2": ("частично", "P-05", "evidence bridges/provenance; no graph index"),
    "H06.1": ("частично", "P-05;P-11", "artifact/evidence separate; no publisher namespacing; 560 manual review"),
    "H06.2": ("нет", "P-11", "no document priority rules in current code"),
    "H07.1": ("частично", "P-04;P-22", "places + coverage gaps; UI combines known values; API raw pools risk double count"),
    "H07.2": ("нет", "P-18", "rule packs/scopes empty placeholder"),
    "H08.1": ("частично", "P-14;P-20", "proposal version CAS + publish lock/idempotency; no real user auth; integration skipped"),
    "H08.2": ("частично", "P-14;P-16", "single advisory lock serializes publication; proposals CAS; no group-level locks"),
    "H09.1": ("частично", "P-16;P-25", "full release rebuild/projection; no incremental summaries"),
    "H09.2": ("частично", "P-16;P-21", "single transaction release+activation; sync Directus trigger; no outbox/delta"),
    "H09.3": ("нет", "P-12;P-17", "no multi-university manifests; single vuz"),
    "H10.1": ("частично", "P-14", "DB roles + read-only views + security_barrier; no RLS for private rows"),
    "H10.2": ("нет", "P-14", "no authorization version in responses/revocation channels; Directus reads copy refreshed on active change"),
    "H11.1": ("частично", "P-03;P-16", "archive bytea + DB backup docs; prod restore not verified; no WAL procedure in repo"),
    "H11.2": ("частично", "P-01;P-03", "archive + reproducibility; but guard gap and prod parity unverified"),
    "H12.1": ("частично", "P-17;P-18", "typed columns + JSONB raw/source_row/probabilities; no extension registry"),
    "H12.2": ("нет", "P-17;P-18", "no ontology/type registry; schema fixed"),
    "H12.3": ("нет", "P-17", "single BMSTU adapter; HSE deferred; no multi-university routing"),
    "H13.1": ("нет", "P-18", "no controlled vocabulary/synonyms; strings/CHECK codes"),
    "H13.2": ("частично", "P-19;P-11", "proposal duplicate/idempotency keys; no semantic duplicate queue"),
    "H14.1": ("частично", "P-05;P-17", "BMSTU structural parsers + fixtures; bounded live probe; only BMSTU active"),
    "H14.2": ("нет", "P-17", "no universal document block view; parsers are vendor-specific"),
    "H15.1": ("частично", "P-08", "bundle validator + exact review; Jev classifications needs_review 4240 and review status hidden"),
    "H15.2": ("нет", "P-08", "no dual independent extraction pipeline in current academic"),
    "H15.3": ("нет", "P-08", "no sequential extraction with abstention in current academic"),
    "H16.1": ("нет", "P-15", "client substring only; no BM25/dictionary server search"),
    "H16.2": ("нет", "P-15", "no E5/vector search in production; research stage-11 prototype only"),
    "H16.3": ("нет", "P-15", "no hybrid rerank in production"),
    "H17.1": ("частично", "P-16;P-21", "materialized directus_read projection of all active-release tables refreshed sync in tx"),
    "H17.2": ("частично", "P-16", "indexes exist (339) but no evidence of single-index experiment adoption; EAV/no"),
    "H17.3": ("частично", "P-16", "internal UUIDs exist; no compact integer key migration"),
    "H18.1": ("частично", "P-02;P-18", "Alembic additive history; divergence f4d2 vs a419; no expand/contract protocol documented"),
    "H18.2": ("частично", "P-02;P-21", "API v1 contract + schema version; no versioned views for old clients"),
    "H19.1": ("частично", "P-16;P-08", "classification run cost recorded (284.71 RUB), no fragment cache/reuse"),
    "H19.2": ("нет", "P-16;P-17", "no extraction routing by complexity"),
    "H20.1": ("не применимо", "P-18", "no graph query/explorer; source_relationships are flat"),
    "H20.2": ("не применимо", "P-18", "no graph reachability cache"),
    "H21.1": ("нет", "P-19", "no editor UI; CLI review CSV"),
    "H21.2": ("нет", "P-19", "no preview of batch consequences"),
}


def read_csv(path: Path, delimiter: str = ";") -> list[dict]:
    with path.open(encoding="utf-8-sig", newline="") as fh:
        return list(csv.DictReader(fh, delimiter=delimiter))


def main() -> int:
    checks7 = read_csv(RESEARCH / "stage-07" / "checks7.csv")
    current = read_csv(RESEARCH / "stage-07" / "current.csv")
    checks3 = {r["ID"]: r for r in read_csv(RESEARCH / "stage-03" / "checks.csv")}
    assert len(checks7) == 87, len(checks7)
    assert len(current) == 48, len(current)
    missing = [r["ID"] for r in checks7 if r["ID"] not in SCEN]
    assert not missing, missing
    missingh = [r["Гипотеза"] for r in current if r["Гипотеза"] not in HYP]
    assert not missingh, missingh

    # scenario mapping
    with (STAGE / "research-mapping.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        fields = ["scenario_id", "class_code", "priority", "topic", "action", "acceptance_criterion",
                  "research_status", "research_observation", "current_system_status",
                  "current_evidence", "related_problem_ids", "notes"]
        w = csv.DictWriter(fh, fieldnames=fields)
        w.writeheader()
        for r in checks7:
            sid = r["ID"]
            status, probs, ev, note = SCEN[sid]
            c3 = checks3.get(sid, {})
            obs = (r.get("Наблюдение") or "").strip()
            if len(obs) > 300:
                obs = obs[:297] + "..."
            w.writerow({
                "scenario_id": sid,
                "class_code": r.get("Класс", ""),
                "priority": c3.get("Приоритет", ""),
                "topic": r.get("Тема", ""),
                "action": r.get("Вход или действие", ""),
                "acceptance_criterion": r.get("Условие приёмки", ""),
                "research_status": r.get("Статус", ""),
                "research_observation": obs,
                "current_system_status": status,
                "current_evidence": ev,
                "related_problem_ids": probs,
                "notes": note,
            })

    # hypothesis mapping
    with (STAGE / "hypotheses-mapping.csv").open("w", encoding="utf-8-sig", newline="") as fh:
        fields = ["hypothesis_id", "class_code", "title", "research_status", "research_result",
                  "current_system_fit", "current_evidence", "related_problem_ids"]
        w = csv.DictWriter(fh, fieldnames=fields)
        w.writeheader()
        for r in current:
            hid = r["Гипотеза"]
            fit, probs, ev = HYP[hid]
            res = (r.get("Результат") or "").strip()
            # keep concise in CSV
            if len(res) > 350:
                res = res[:347] + "..."
            w.writerow({
                "hypothesis_id": hid,
                "class_code": r.get("Класс", ""),
                "title": r.get("Название", ""),
                "research_status": r.get("Статус", ""),
                "research_result": res,
                "current_system_fit": fit,
                "current_evidence": ev,
                "related_problem_ids": probs,
            })

    summary = {
        "scenarios": len(checks7),
        "hypotheses": len(current),
        "current_status_counts": {},
    }
    for r in checks7:
        st = SCEN[r["ID"]][0]
        summary["current_status_counts"][st] = summary["current_status_counts"].get(st, 0) + 1
    (STAGE / "evidence" / "research-mapping-summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

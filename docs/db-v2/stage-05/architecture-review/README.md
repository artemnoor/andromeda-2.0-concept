# Где в архитектуре Андромеды теряется смысл

Здесь зафиксировано состояние **до исправлений**. [Как устроена система сейчас](../../README.md) · [Какие проверки прошли](../PROGRESS.md#readability-results) · [Как найти решение](../../DECISION_INDEX.md). Ссылки на прежнюю модель ведут к зафиксированному исследованию. Диагностический скрипт проверяет файлы рабочей копии.

Ревью от 31 декабря 2026 года. Разобраны логическая модель 03.1 и локальная версия DB 2.0 RC15. Проверены [код продукта `63b74be`](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/README.md#L3-L10) и [отчёт исследования `51d41c5`](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/stage-05/integration-rc/REPORT.md#L1-L20). Локальный эксперимент завершён. Допуск в эксплуатацию остаётся открытым.

**Первым делом я бы исправил навигацию и смысл статусов проверки.** Сейчас два разработчика могут сослаться на решение D-111 и обсуждать разные вещи. А по отметке `REVIEWED_OK` нельзя определить, кто проверил компонент и какое доказательство посмотрел.

## Как объяснить систему новому участнику

В карточке ННГУ за 2025 год ссылка вела на титульный лист. Редактор указал строки 62–72 листа «План», где видны три группы дисциплин по выбору. После публикации читатель увидел новую ссылку. Сам файл вуза остался прежним. Проверяющий открыл старую карточку в истории.

Это [сценарий испытания H17](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/stage-05/integration-rc/REPORT.md#L38-L42) на отдельной базе. В нём сразу видна разница между документом вуза, карточкой и выпуском каталога. Вот где искать каждую часть в коде.

| Что нужно понять | Где это видно в RC15 |
|---|---|
| Какую карточку правили | `nn-rpis-2025` передают в `/api/v2/programs/{id}`. Это ключ карточки. Поле `program` хранит отдельный ключ программы или маршрута от поставщика. [Ответ SQL](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0025_portal.sql#L1072-L1080), [правила идентичности](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0028_offer_identity.sql#L17-L48). |
| Что вправе поменять редактор | Пояснение и ссылку на место в источнике. Для сверки он передаёт отпечаток исходного файла. [Данные правки](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/routers/v2.py#L252-L266), [проверка источника](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L128-L135). |
| Как избежать потери чужой правки | Редактор указывает выпуск, который видел. Для новой команды сервер сравнивает его с текущим. Если за это время каталог обновился, редактор сверяет черновик с новой версией. [Проверка выпуска](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L45-L54), [форма сверки](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/app/routes/editor.tsx#L175-L188). |
| Что делать, если ответ потерялся | Повторить исходную команду с тем же идентификатором и содержимым. Если правку уже сохранили, в [квитанции](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0025_portal.sql#L874-L881) будет тот же выпуск и признак `replayed`. Изменённая команда с тем же идентификатором вызовет конфликт. [Проверка повтора](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L33-L53), [запись выпуска](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L148-L181). |

Такой пример стоит поставить перед перечнем модулей. Роберт Мартин в [главе 21 «Чистой архитектуры»](https://www.informit.com/store/clean-architecture-a-craftsmans-guide-to-software-structure-9780134494272) и [статье о сценариях](https://blog.cleancoder.com/uncle-bob/2011/09/30/Screaming-Architecture.html) предлагает проверять, видно ли назначение системы по её устройству. [Palantir](https://www.palantir.com/docs/foundry/action-types/overview) описывает действие через конкретные изменения объектов и связей за одну операцию.

## Что исправить в первую очередь

### 1. По оглавлению нельзя уверенно выбрать версию

[Прежнее оглавление](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/README.md#L15) сообщает, что этап 04 ещё не начался. [Сводка этапа 05.2](../05-02-FINAL.md#L1-L3) фиксирует миграцию 0023. В [отчёте H17](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/stage-05/integration-rc/REPORT.md#L11-L20) уже 0042. Все три среза полезны для своей даты. В местной папке `docs/db-v2/` ссылка «этапы 1–11» из [строки 3](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/README.md#L3) ведёт к отсутствующему файлу. [Исследование](../../../../README.md) лежит уровнем выше.

В исследовательском репозитории есть и более опасная неоднозначность. [Корневой README](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/README.md#L51-L54) направляет в `db-v2/`, а заключительный отчёт находится в `docs/db-v2/`. При сверке двух журналов обнаружились одинаковые номера с разным содержанием.

| Номер | Журнал `db-v2/` | Журнал `docs/db-v2/` |
|---|---|---|
| D-109…112 | [Поставка данных через SDK и локальный журнал](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/DECISIONS.md#L189-L195) | [Проверка правил приёма и распределение мест](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/DECISIONS.md#L80-L86) |
| Q-060…062 | [Ограничения SDK и восстановление](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/OPEN_QUESTIONS.md#L160-L164) | [Документы вузов и сверка реестров](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/OPEN_QUESTIONS.md#L80-L83) |

Например, в первом журнале D-111 означает хранение состояния в SQLite, во втором описывает полный пересчёт конкурсного списка. Для старых записей достаточно индекса с путём, заголовком и прямой ссылкой. Новым решениям нужен единый порядок выдачи номеров. На первой странице стоит указать проверенную версию и ограничения. [Google о едином основном документе](https://abseil.io/resources/swe-book/html/ch10.html) и [AWS об истории решений](https://docs.aws.amazon.com/prescriptive-guidance/latest/architectural-decision-records/adr-process.html) объясняют, как сохранить старые основания при смене версии.

### 2. Отметка о проверке появляется автоматически

[Генератор](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/validation/build_stage031_artifacts.py#L95-L152) ставит `REVIEWED_OK` всем 101 компонентам. Во всех строках [реестра](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/canonical-ownership-review.csv#L1-L3) поле `evidence` содержит один и тот же список файлов. [Валидатор](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/validation/validate_logical_model.py#L836-L849) сверяет набор идентификаторов, владельца и наличие текста в статусе.

В каждой пробе менялось одно поле строки `core.organization` на свежей временной копии. В местной версии и в исследовательском репозитории получены одинаковые результаты.

| Проба | Валидатор модели | Проверка контрольных сумм |
|---|---|---|
| Исходный файл | Ошибок нет | Совпали |
| Статус заменён на `REJECTED` | Ошибок нет | Обнаружила изменение |
| Поле доказательства очищено | Ошибок нет | Обнаружила изменение |
| Владелец заменён на `UNASSIGNED` | `OWNERSHIP_REVIEW_INCOMPLETE` | Обнаружила изменение |

Контрольные суммы защищают зафиксированную версию файла. Вопрос о том, рассмотрел ли кто-то конкретное решение, остаётся отдельным. Из опыта нельзя заключить, что ревью вообще не проводилось.

Предлагаю оставить генератору поле «Владелец по модели». Валидатор может сообщать, совпал ли владелец. Решение проверяющего стоит хранить отдельно, со ссылкой на проверенный пример и версию. При пересборке отклонённое решение должно оставаться отклонённым.

### 3. Схема пропускает зависимость, о которой знает модель

В [модели](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/logical-model.json#L93-L100) и [матрице](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/component-matrix.csv#L6) модуль происхождения данных зависит от расширений. На [схеме](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/architecture.mmd#L22-L51) эта связь потерялась. Совпали 30 из 31 явной зависимости между модулями. Связи с прототипами и текстовое описание сквозных правил времени в подсчёт не входят.

[Генератор схемы](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/validation/build_stage03.py#L1392-L1409) хранит отдельный список стрелок. Предлагаю строить его из `modules[].dependencies` и проверять совпадение пар. В легенде указать, что стрелка идёт от зависимого модуля к тому, который он использует. Для вопроса «что происходит при публикации» нужна отдельная последовательность шагов, как в примере с ННГУ. См. рекомендации Саймона Брауна по [подписям связей](https://c4model.com/diagrams/notation) и [диаграммам сценариев](https://c4model.com/diagrams/dynamic).

Та же проблема у счётчиков. В [описании модели](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/logical-architecture.md#L42) и [оглавлении](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/README.md#L27) указано 1 202 строки атрибутов. Разбор CSV без заголовка и [отчёт сборки](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/raw-results/build-summary.json#L27-L28) дают 1 203. Это расхождение в описании. Оно ничего не говорит о потере данных.

## Где сложность заметна в приложении

### 4. При снятии карточки редактору предлагают проверить дисциплины

В форме снятия есть только причина. При ответе 422 редактор видит «Проверьте значения полей и выбранные дисциплины». Сейчас это [общая подсказка для всех ошибок 422](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/src/features/cohorts/api.ts#L14-L35). [Форма](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/app/routes/editor.tsx#L67-L85) выводит её без уточнения операции.

Введите `Portal  revoke` с двумя пробелами. [Кнопка снятия](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/app/routes/editor.tsx#L33-L36) остаётся доступной. [Модель запроса](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/routers/v2.py#L269-L285) принимает текст. В SQL [нормализация](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0028_offer_identity.sql#L10-L15) сворачивает пробелы. [Правило снятия](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L36-L44) отвергает зарезервированный шаблон. Сходные случаи уже есть в [тесте SDK](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/tests/test_withdrawal_reason.py#L81-L126).

[Функция проверки](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0024_curriculum.sql#L232-L236) выдаёт код SQL `22023`. [SDK](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/portal.py#L37-L55) относит его к общей категории `invalid_publication`. Клиент затем оставляет только HTTP-статус. На временной копии прошли 17 штатных тестов редактора. Восемнадцатый тест подтвердил, что при таком вводе кнопка доступна и после имитации отказа 422 отображается сообщение о дисциплинах. Модель запроса и перевод ошибки SDK проверены отдельно. SQL изучен по коду, сквозной запрос в базу не выполнялся.

Для известной ошибки стоит передавать разрешённый код `invalid_withdrawal_reason` и привязать сообщение к полю. Например, «Укажите причину снятия своими словами. Служебный шаблон Portal revoke использовать нельзя». Для других ошибок 422 нужна подсказка с учётом действия. Исключения SQL и текст служебной причины должны оставаться закрытыми. [Google AIP-193](https://google.aip.dev/193) объясняет, как различать причины ошибок и подсказывать следующее действие.

### 5. Слово «выпуск» меняет смысл даже внутри API v2

В [словаре](../../stage-02/glossary.md#L350-L356) есть общее определение выпуска. В продукте рядом живут несколько разных версий. Ошибиться легко, потому что и карточки, и места доступны через v2.

| Что проверяем | Какой идентификатор нужен |
|---|---|
| Одинаковую версию каталога у двух карточек | [`release_id` каталога](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/src/features/cohorts/api.ts#L95-L105). Новая правка пояснения создаёт выпуск. |
| Версию образовательной программы и связанный выпуск учебного плана | [`program_version_id` и `curriculum_release`](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/routers/v2.py#L105-L126). Поле выпуска плана может быть пустым. |
| Места в опубликованном наборе МГТУ | [`expected_release_key` запроса и `release_key` набора](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/application/seat_aggregation.py#L174-L183). Клиент отдельно [проверяет отпечаток набора](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/src/features/catalog/seat-review.ts#L37-L49). |

При расчёте мест [SDK умеет учитывать доказательство полноты](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/INTEGRATION.ru.md#L208-L212). У [маршрута МГТУ](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/application/seat_aggregation.py#L217-L235) такого доказательства нет. [Контракт ответа](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/services/api/src/andromeda_api/application/seat_aggregation.py#L69-L94) требует `value = null`. Число мест отдельного конкурса может быть известно, а точная сумма для программы при этом остаётся неизвестной. В интерфейсе уже есть [пояснение «Как проверены места»](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/src/features/catalog/admission-facts.tsx#L84-L110). Для общего конкурса стоит проверить, замечает ли читатель оговорку в раскрывающемся блоке. Если её пропускают, вынести к числу фразу «Общую вместимость конкурса нельзя приписать одной программе».

В [Domain-Driven Design Эрика Эванса](https://www.domainlanguage.com/wp-content/uploads/2016/05/DDD_Reference_2015-03.pdf#page=6) смысл термина связан с областью его применения. [Microsoft](https://learn.microsoft.com/en-us/azure/architecture/microservices/model/domain-analysis) предлагает явно показывать точки взаимодействия таких областей. Для Андромеды достаточно таблицы выше в документации API и подписей «Выпуск каталога» и «Выпуск данных МГТУ» в интерфейсе. Внешние имена полей можно сохранить.

### 6. Четыре действия скрыты за одной операцией

[Методы SDK](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/portal.py#L285-L345) различают установку поставки, публикацию пояснения, снятие карточки и возврат прежнего пояснения. Внутри все вызывают [`portal.activate`](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L6-L53). У неё девять параметров. Поле `correction` содержит то публичную правку, то закрытую причину снятия. [Обработчик формы](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/app/routes/editor.tsx#L112-L121) выбирает действие по флагу `revoke`. [Клиент API](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/src/features/cohorts/api.ts#L140-L150) заново определяет действие по наличию поля `reason`.

Так при добавлении нового действия разработчику приходится восстанавливать допустимые сочетания параметров по нескольким файлам. Первым шагом я бы сделал вид команды явным в клиенте и описал отдельные типы входа для операций. При следующей правке SQL можно выделить проверки конкретных команд. Блокировку публикации, проверку повтора и запись нового выпуска стоит сохранить в одной транзакции. [Джон Оустерхаут о когнитивной нагрузке](https://web.stanford.edu/~ouster/cgi-bin/cs190-winter18/lecture.php?topic=complexity) предлагает оценивать сложность по объёму знаний, нужных для одной правки.

Есть и менее очевидная зависимость. [Общая проверка условия `cur.check`](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0024_curriculum.sql#L227-L236) живёт в схеме учебных планов. Её вызывают [справочники](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0033_vocabulary_order.sql#L1-L25), [публикация карточек](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L14-L17) и [совместимое представление](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0040_compat_decision.sql#L39-L47). При чтении кода можно ошибочно принять техническую зависимость за правило учебного плана. Пока достаточно указать назначение функции и её потребителей в описании схемы.

## Откуда берётся ощущение машинного текста

[В обзоре этапа 03](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/README.md#L45) редакторская работа описана фразой «оптимистическая версия/CAS, stale отклоняется, idempotency key + canonical payload digest». В одной строке смешаны действие человека, реализация и условия испытания. [Google Technical Writing](https://developers.google.com/tech-writing/one/words) советует вводить термины последовательно. [Palantir](https://www.palantir.com/docs/foundry/ontology/ontology-best-practices) рекомендует давать понятные имена и скрывать вспомогательные типы из основного представления.

Для редактора, который работает с RC15, полезнее описать два случая.

> Если каталог изменился, пока вы вносили правку, сравните черновик с новой карточкой. Если ответ не пришёл, оставьте вкладку открытой. До перезагрузки страницы, смены карточки или ключа нажмите «Повторить ту же команду». Если правка уже сохранена, в квитанции будет номер того же выпуска.

[Описание повтора в RC15](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/INTEGRATION.ru.md#L47-L51) и [технические правила](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/backend/db_v2/andromeda_db2/sql/0038_withdrawal_reason.sql#L45-L53) остаются рядом для разработчика. План испытания с пятью редакторами лучше оставить в разделе проверок.

| Фрагмент | Как можно начать абзац |
|---|---|
| [«сквозной контракт valid/knowledge/observation/decision/publication времени»](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/logical-architecture.md#L71) | «Вуз может изменить цену задним числом. Отдельно запишите, с какого дня она действует, когда мы об этом узнали и когда показали новую цену». Все [виды времени](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/db-v2/stage-03/temporal-model.md#L7-L16) перечислены в справочнике. |
| [«Зафиксировать заключительную локальную приёмку и остаток владельца раздельными результатами»](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/DECISIONS.md#L173) | «Этап 05.2 прошёл локальную проверку. Владельцу ещё нужно утвердить требования к работе системы и отдельно разрешить развёртывание». [Условия допуска](../05-02-FINAL.md#L14-L23). |

В описании времени мешает цепочка терминов. В решении о приёмке непонятно, каких действий ждут от владельца. По стилю текста нельзя установить его авторство.

## Как проверить, стало ли понятнее

Редактору дать пример ННГУ и попросить найти прежнюю ссылку на документ, затем объяснить, что произойдёт при повторной отправке. Разработчику дать [два примера из кампании МГТУ 2026 года](https://github.com/artemnoor/andromeda-db-research/blob/51d41c5241be9dee537dd3fad8daee411d42a019/docs/db-v2/stage-05/integration-rc/api/seat_controls.py#L11-L29) и попросить показать, какой выпуск он проверяет и где отличает неизвестное число мест от нуля. Записать, где понадобилась подсказка и какой файл привёл к неверному ответу. Такой сеанс с людьми пока не проводился. Приоритеты выше основаны на проверках файлов и сценариях кода.

[Диагностика модели и реестра](check_readability.py) запускается из корня рабочей копии с Python 3.11 и `jsonschema`.

```powershell
python -B docs/db-v2/stage-05/architecture-review/check_readability.py
```

Скрипт показывает различия в документах и результаты трёх отдельных проб на временной копии. Он не подключается к БД. Проверки редактора выполнены отдельно с Vitest и jsdom на основе [исходного теста](https://github.com/artemnoor/andromeda/blob/63b74be465ee54713b29efa3b8408939df0889dd/frontend/tests/db2/editor.test.tsx#L181-L208).

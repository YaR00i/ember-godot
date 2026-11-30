# Ember — карта документации

Обновлено: 2026-10-30. Это короткий маршрутизатор, а не список обязательного чтения.

## Вход в задачу

1. ../AGENTS.md — правила; EMBER_NOW.md — активный срез и точка возврата.
   Основная карта для игры и редактирования — [Островная деревня](../scenes/ember_village_island/ember_village_island.tscn).
2. Найти своё направление и затронутые зависимости. Начать с заголовка или владельца.
3. Прочитать выбранный раздел и необходимые зависимости, найти код и targeted tests.
4. Для нетривиальной работы — [контракт текущего среза](EMBER_WORKFLOW.md#контракт-текущего-среза).

Состояние по направлениям (что принято, что открыто, где остановились):
[directions/README.md](directions/README.md).
Очередь целей: EMBER_PRODUCT_PLAN.md → «Рабочая последовательность».
Для синхронизации без чтения всего проекта: EMBER_TECHNICAL_HANDOFF.md →
«Краткий контекст для синхронизации», затем NOW и только выбранная тема.
При продолжении организации мира: Workflow → «Общие изменения и потребители»,
Handoff → «Слои и зависимости», directions/world-map.md → «Где остановились».
В том же чате не перечитывать неизменное. Новый чат сверяет актуальность входа.
Противоречие или изменение зависимости — основание расширить чтение.

## Направления и минимальное чтение

### Инструменты создания мира

- Земля, кисти, создание/расширение карты, материалы:
  [EMBER_TERRAIN_AUTHORING.md](EMBER_TERRAIN_AUTHORING.md) → нужный раздел.
- Будущая разметка, генераторы, planners: EMBER_WORLD_AUTHORING_ARCHITECTURE.md
  → «Порядок развития», затем раздел выбранного среза.
- Мастерская/панели: EMBER_EDITOR_UI_REWORK_PLAN.md; конкретные кисти и штампы:
  EMBER_BRUSH_WORKSHOP_PLAN.md. Читать затронутую часть.
- Owners: EMBER_TECHNICAL_HANDOFF.md → «Voxel data, Canvas и Surface».
- Тесты: ../MIGRATION_TEST_PLAN.md → название затронутого инструмента.

### Облик и звук

- Деревья: EMBER_TERRAIN_AUTHORING.md → «Пять пород в основном редакторе».

- Вода, река, пена, отражение, свет:
  [EMBER_WATER_RENDERING.md](EMBER_WATER_RENDERING.md) → нужный раздел.
- Общий визуальный ориентир: EMBER_PRODUCT_PLAN.md → «Видение», «Столпы», D5.
- Сохранённые окружения ALLfiring: [референсы](art/references/allfiring/environments/README.md).
- Мира: docs/art/characters/mira/README.md относительно корня репозитория.
- Визуальная библиотека: EMBER_VISUAL_LIBRARY_DESIGN.md.
- Освещение: [проверки Forward+](../MIGRATION_TEST_PLAN.md#lighting-и-forward-gate) и [замеры мира](EMBER_WORLD_PERFORMANCE.md).
- Любой editor/player UI: EMBER_UI_PIPELINE.md → размер задачи и выбранный этап.

### Игра и история

- Общие модули предметов/экипировки/боя: EMBER_PRODUCT_PLAN.md →
  «Игровые системы редактора»; owners — Technical Handoff → «Общие игровые системы».

- EMBER_GAME_DESIGN.md → «Каноническая стартовая глава» и нужная сцена.
- Для сборки: «Принятая спецификация graybox» → «Минимальный набор для сборки
  и порядок контрактов». Лабораторию кузницы не смешивать с канонической главой.
- Редактирование событий: EMBER_OBJECT_INSPECTOR_DESIGN.md → конкретный modifier,
  quest/dialogue/shop/action-chain или preview-раздел; не весь документ.

### Исследование мира

- EMBER_TECHNICAL_HANDOFF.md → «Exploration, interactions и content»,
  «Party, save и переход в бой», при необходимости «Exploration и партия».
- EMBER_GAME_DESIGN.md → «Исследование и взаимодействие с окружением».
- ../MIGRATION_TEST_PLAN.md → «Exploration, party и save», «Active party 1–4 gate»
  или конкретный transition/interactions сценарий.

### Бой и развитие

- EMBER_TECHNICAL_HANDOFF.md → «Combat», затем «Combat Lab» при необходимости.
- EMBER_GAME_DESIGN.md → нужная встреча или отдельное правило боя/экипировки.
- ../MIGRATION_TEST_PLAN.md → «Combat», Retry/deployment или затронутый gate.
- Arena-декор и Battlefield — разные данные; владельца не заменять новой системой.

### Сборка и качество

- EMBER_WORKFLOW.md → нужный процесс/приёмка.
- Новый функционал/генератор: EMBER_WORKFLOW.md → «Пайплайн новой функции или механики»
  (роль → исследование → пригодность → план → срез; выводы у владельца темы).
- Роли и разрешение помощников в конкретной задаче: EMBER_WORKFLOW.md → «Команда и делегирование».
- ../MIGRATION_TEST_PLAN.md → «Как выбрать gate», затем проверка своей темы.
- Производительность мира, материалы/LOD/streaming, memory/startup и исследование игр:
  [EMBER_WORLD_PERFORMANCE.md](EMBER_WORLD_PERFORMANCE.md) — текущая точка/owners/gates.
  Это отдельный долговечный домен; World Authoring хранит архитектуру создания мира.
- Большие Surface — EMBER_SURFACE_LARGE_PROFILE.md. Landscape V2 —
  EMBER_LANDSCAPE_V2_RFC.md, отклонённый эксперимент; не текущий путь.
- Legacy/migration: EMBER_JOI_EXIT_PLAN.md. Addon-границы: EMBER_ADDONS.md.
- Старый UX-аудит: EMBER_EDITOR_UX_AUDIT.md, только при соответствующей задаче.

## Что обновлять после работы

- NOW: активная цель, ближайшее действие, точка возврата, открытые решения;
  около 80 строк. Не история и не полный список систем.
- Product Plan: порядок результатов и масштаб; GDD: игровые правила/канон.
- Тематический документ: действующее поведение и ограничения своей темы;
  измерения/LOD/residency/stress мира — только EMBER_WORLD_PERFORMANCE.md.
- Technical Handoff: технические owners и контракты; test plan: сценарии проверки.
- README: маршруты. Страницы Space: краткий обзор и ссылки, без второго канона.

Одна истина в одном месте; соседний документ ссылается. Заменять статус, не
дописывать хронологию/повторные PASS. Новые документы — только для долговечной темы.
Git хранит историю; незакоммиченный исходник перед сокращением сохранить отдельно.

## Дальнейшее сокращение

GDD, Inspector Design, handoff и test plan остаются справочниками. Вход к ним —
через разделы выше, не чтение целиком. При следующей работе в теме выделять
действующее, удалять повторы лишь после сохранения у owner. Два тематических
входа земли и воды уже выделены из NOW; подробности не возвращать обратно.

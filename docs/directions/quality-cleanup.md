# Качество и порядок
Обновлено: 2026-11-08. Уборка, совместимость Godot и общий путь детализации.

## Цель и владельцы
Актуальные карты, библиотека и инструменты работают без старых импортных веток и
повторяющихся ошибок. Owners: `EmberMapTransition`, native scenes/Resources,
`EmberMapLoader`, редакторские plugins, `tools/`, этот статус. Main project.godot
переведён на 4.8 beta 2 после проверки физической копии. Откат хранится
отдельно под 4.7.2 с авторскими картами, черновиками и игровым профилем.

## Сделано 07.11
- Проверен граф native .tscn/.scn/.tres/.res и текстовых/динамических потребителей.
  Все 19 карт игрового телепортатора, combat_lab, оптика и авторская проба полёта
  сохранены. Combat живёт вне телепортатора, но остаётся игровым consumer.
- Вне проекта заархивированы 263 файла, освобождено 173,84 МиБ: 23 старые сцены, отдельные
  terrain payloads, их одноразовые build/capture/study команды, spike,
  TileMesher и отвергнутый Landscape V2 с opt-in веткой WorldEditor.
  Архивы проверены по CRC и SHA256 каждого payload до удаления.
- 11 скрытых старых native DLL temps (118,93 МиБ) побайтно совпадали с рабочей
  editor DLL и удалены отдельно. Канонический Zylann сохранён: общий Surface/
  Canvas действительно использует native greedy meshing, а не только VoxelTerrain nodes.
- Большой старый полигон имеет ручной рельеф (120×96, высоты 8–128), поэтому его
  данные не заменены плоской нагрузкой: тот же SHA перенесён в
  `tools/fixtures/terrain/sculpted_stress_120x96.res`, Forward+ profile обновлён.
  Сам тест 96×96/576 tiles создаёт данные текущим Creation и сохраняет прежние
  проверки рельефа/воды/Undo/Redo/save/reopen. Одноразовый historical grass-transfer
  test с внешним before/ artifact архивирован; общий material workflow остаётся.
- Все 108 Sources `content/voxel_models` сохранены по SHA. Старые bench/fence всё
  ещё стоят на main; библиотечные canvas/merge/stamp — авторские данные, не мусор.
  Material-depth regression получает прежнюю Source существующим constructor.
- Исправлены dangling references при закрытии selection overlay, generator Undo,
  tool buttons и пустая строка Inspector Actions. История генератора переживает
  временный выход из дерева. Три устаревших UID main/берёзы заменены актуальными.
- Убраны legacy main-screen dock leaks в 4.8; workspace ищется под общим editor root,
  поскольку 4.8 переносит вкладки в EditorDock. Совместимость с 4.7 сохранена.
- Grass light sliders снова отправляют live preview, включая Undo/Redo.
- Shared shader loader сам получает каждый threaded request при исчезновении
  GrassPatch; invalid host/callback отменяет waiter без обращения к удалённому
  объекту. Poll прекращается после загрузки, остатки join при закрытии root.
- Disposable test preparation теперь включает новые animation/preset/texture
  зависимости и собственный native import/UID cache. Author maps/JOI не копируются
  в минимальные startup/interaction fixtures. Native cutaway ждёт результат fade
  с deadline вместо гонки короткого timer с Tween.

## Переход на Terrain3D

В тестовой копии сняты пустая воксельная поверхность острова, старый
переключатель подменных теней и дублирующая привязка цвета травы.
У острова размещение луга, рельеф и его физическая поверхность принадлежат
Terrain3D. Конвертированным картам ещё нужен мост для прежнего редактора,
детализации и воды. Сохранённые данные посадок и интерактивные растения
остаются у своих владельцев. Forward+ проверил повторное открытие острова
и конвертированной карты, смену библиотеки растений на острове, связь
материала луга с цветом Terrain3D и физическую опору в игре.

В редакторе острова воспроизведён сбой Terrain3D 1.1 при запуске мазка
на узле, который уже вышел из сцены. Данные высот ещё доступны, а инстансер,
к которому обращается Terrain3D при начале мазка, уже уничтожен.
Плагин проверяет текущий узел и инстансер перед мазком, при смене контекста
сбрасывает старую цель. Forward+ проверяет отклонение мазка на снятом узле
и цикл острова: мазок, Undo/Redo, Save, сброс несохранённого мазка,
повторное открытие и чтение результата в новом процессе. Ручная кисть открыта.
[Технические владельцы](../EMBER_TECHNICAL_HANDOFF.md).

## Что сохранено из материалов
`scenes/object_material_study.tscn` — шесть baked примеров стекла/льда/кристаллов.
Profiles `ice_clean`, `ice_natural`, `crystal_clean`, `crystal_rough`, shader и все
зависимости сохранены. Это процедурная оптика, без потерянных bitmap текстур.
Открыть сцену → F6: F чистый/природный; C cloud; O оптика; R искажение; 1/2/3 свет.
Owner/ограничения — Terrain Authoring → «Оптика».

## Проверка и границы
Native editor smoke на 4.7.2/4.8 beta2: три workspace, открытие Canvas и выход —
exit 0, stderr 0. Runtime lifecycle на обеих версиях также чистый. На 4.8 прошли
загрузка 21 сцены, создание карты, 576 tiles, material/rim/optics, native mesher,
анимации Хоши/Маны с посохом и кинжалом, снег и его сминание. Основная карта
прошла запуск и проход камеры в Forward+ 2560×1440: exit 0, stderr 0.
Минимальные native startup/cutaway и standalone trigger gates прошли на 4.7.2.
Граф 2342 native ресурсов не содержит отсутствующих файловых зависимостей.
Это техническая проверка; ручные F5/F6, DPI, все игровые действия/сохранения,
weak-PC, полный 120 FPS маршрут и release export остаются отдельной приёмкой.

Отдельно воспроизведено engine-level cold shader limitation обеих версий:
чистый ResourceLoader request→wait→get без кода Ember оставляет несколько
RefCounted RC0 при выходе. Это не повторяющийся runtime warning из нашего loader.
Repro сохранён; движок/глобальные ReShade/Vulkan настройки не патчились.
Нормальная карта уже загружает shared terrain shader до grass; lifecycle fixture
проверяет тот же порядок. Cold repro не выдаётся за чистый PASS.

## Сохранность и продолжение
Исходные архивы/manifest/source snapshot/логи:
`C:/Users/novos/Documents/Codex/2026-11-06/kimodo-cpp-kimodo-blender-bridge-1/work/cleanup/`.
Пользовательский итог, копия архивов, выбранные логи и открытие материалов:
sibling `outputs/Ember-cleanup/` → `Итог.md`, `results.json`, `archive/`, `evidence/`.
До изменений сохранены полные оригиналы затронутых dirty файлов; reset/checkout,
branch/commit/push не выполнялись. Снег интегрирован после завершения его чата.

Оставшиеся QA terrain templates/dense Surface имеют действующих потребителей;
перенос в синтетические fixtures возможен, но текущие stress размеры и проверяемые
water/section semantics нельзя уменьшать ради удаления файла. List/evidence в
cleanup-assets-audit/candidate-plan.json → blocked. Ценные материалы не входят
в будущие списки удаления только из-за возраста или отсутствия на main.

Сравнение4.7.2/4.8 beta2 на большом городе завершено08.11 на одинаковом актуальном
наборе. Устойчивый общий выигрыш и польза streaming для нынешних ресурсов не доказаны.
Дома/NPC определены по отключениям; native AV и cold-loader repro остаются OPEN.
Измерения/ограничения — [World Performance](../EMBER_WORLD_PERFORMANCE.md#проверка-godot48-на-большом-населённом-мире--измерено0811).
Общая детализация/reveal всех карт — World Performance → «Общая система детализации
и загрузки — план08.11». Floor-pass defect исправлен; береговые швы и общая поставка OPEN.
Количество удалённых файлов не является доказательством роста FPS.

## Предыдущие архивы
Test Pier/последние исходные импорты23.10:
`C:/Users/novos/Documents/Codex/2026-10-23/ember-pier-retirement/test-pier-and-original-imports.zip`.
Первая уборка23.10:
`C:/Users/novos/Documents/Codex/2026-10-23/ember-cleanup/retired-maps-and-imports.zip`.
Checkpoint trees15.10:
`C:/Users/novos/Documents/Codex/2026-10-15/ember-checkpoint-trees/`.
Текущий HEAD и dirty state проверять через Git; checkpoint не является приёмкой.

## Ссылки
`../EMBER_WORKFLOW.md`, `../EMBER_JOI_EXIT_PLAN.md`, `../EMBER_TERRAIN_AUTHORING.md`;
технический gate — `../../MIGRATION_TEST_PLAN.md` → «Как выбрать gate».

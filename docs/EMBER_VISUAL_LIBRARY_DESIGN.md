# Ember Visual Library

Статус: I2.39, общий picker реализован для item icons, shop items, VN backgrounds, speakers, expressions, полного voxel-каталога, карт и special locations/regions.

## Решение

Визуальная библиотека — это не новый asset database. Она строит плитки из уже существующего canonical resolver и возвращает его стабильный string ID. Save/runtime продолжают хранить `iconId`, `itemId`, `bgArtId`, `speaker` и `portraitKey`; thumbnail, фильтр и выделение являются только editor state.

Для ID-каталогов используется штатный Godot [`ItemList`](https://docs.godotengine.org/en/stable/classes/class_itemlist.html) в `ICON_MODE_TOP`: он уже поддерживает иконки, несколько колонок, tooltip, поиск по первой букве, выбор и активацию Enter/double-click. Ember добавляет один общий `EmberVisualLibraryPicker` с поисковой строкой и явной кнопкой подтверждения.

`EditorResourcePicker` не заменяет этот слой: по документации это стандартный Inspector-control для поля, которое непосредственно ссылается на `Resource`. Gameplay Ember намеренно хранит стабильные ID, а не пути/ссылки на editor resources, поэтому превращать `itemId` или `speaker` в Resource property только ради UI нельзя. Для настоящих `.tres`, texture и scene references следует использовать штатный [`EditorResourcePicker`](https://docs.godotengine.org/en/stable/classes/class_editorresourcepicker.html).

Для выбора внешнего файла остаётся [`FileDialog`](https://docs.godotengine.org/en/stable/classes/class_filedialog.html) с thumbnail display. Импорт создаёт/обновляет canonical asset, после чего visual library перечитывает resolver. FileDialog не становится вторым каталогом.

Для файлов и Godot Resources thumbnail должен запрашиваться через [`EditorResourcePreview`](https://docs.godotengine.org/en/stable/classes/class_editorresourcepreview.html). Собственный `EditorResourcePreviewGenerator` допустим только если встроенное превью сцены/ресурса не показывает нужный Ember-вид; генератор обязан быть thread-safe и кэшировать результат по Resource metadata.

## Направление25.10 · здания, интерьер и предметы

Автор хочет библиотеку домов, элементов фасада, мебели и декора, включая настенные,
напольные и стоящие/лежащие на других поверхностях предметы. Рекомендация — разделы и
фильтры прежней общей библиотеки; комнатный набор сохраняет композицию из общих asset IDs,
а не копирует меш каждого стула/стола. Это направление, не реализованный новый каталог/Resource.
Ручные, процедурные и AI-3D модели должны попадать в один авторский путь с предпросмотром,
масштабом, опорой, материалами, сохранением и согласованными обликами. Устройство mesh Source,
повторного импорта и сохранения правок ещё требует отдельного контракта — objects-looks.
Состояние дома/готовые кандидаты строительства/границы интерьера — World Authoring →
«Building Massing v0» / «Дальнейшее направление25.10». Новая библиотека этим обсуждением не создана.

### Склад 3D-моделей

«Ассеты → На складе» использует тот же визуальный каталог. Путь по умолчанию —
`E:/Склад/Ассеты`, настройка Godot —
`ember/assets/warehouse_root`. Реестр `content/editor/scene_asset_warehouse.json`
перечисляет модели с индивидуальным авторством и архивы с одной выбранной
папкой GLB/glTF. Полка фильтруется по набору. Поиск по названиям и ID действует
на весь выбранный список.

Предпросмотр загружает выбранную модель. При добавлении можно выбрать объект
карты или одну из опор в «Внутри → Расстановка». Godot импортирует только
выбранную модель, включая нужные текстуры из пакета. Проект сохраняет GLB
и сцену-шаблон с названием, опорой и сведениями об авторстве. Размещённый
предмет ссылается на шаблон проекта и открывается без доступа к складу.
У модели мебели с рабочей столешницей её границы задаются в источнике
через `EmberSurfaceMin` и `EmberSurfaceMax`.

**Жилой набор Мастерской.** В общей библиотеке 21 шаблон `residential_*`
из сцены Blender «Ember – Residential Props». В «Дом → Обстановка»
13 моделей доступны в «Мебель и предметы», 5 в настенных предметах и 3
в «Предметы на мебели». Круглый стол, кухонная и прикроватная тумбы и
стол для готовки имеют размеченные рабочие поверхности. Исходники
`content/mesh_models/residential_*/source.glb` самодостаточны, с UV и картами
цвета 4096×4096. Штатный импорт Godot сжимает их в Basis Universal.
Габариты взяты из мастерской для игровой примерки. На копии Островной деревни
через редактор поставлены печь, тумба, круглый стол и табурет, а на столе
кувшин и подсвечник. Проверено сохранение опор, Undo/Redo, повторное открытие
и вид рядом с персонажем с игровой камеры «Авто». На исходном зуме виден
силуэт комнаты, детали мебели и утварь читаются при приближении.

Amazon Berkeley Objects и Google Scanned Objects читаются из локальных
`metadata.jsonl` на диске E:. Склад поддерживает фильтры по паку и категории,
поиск по всему отфильтрованному списку и до 72 результатов на страницу.
У сжатых GLB превью открывается явной кнопкой. Общий обработчик
`ember_warehouse_meshopt.gd` подготавливает выбранную модель проверенной копией
gltfpack 1.3 из локального склада Windows. Временный файл очищается после превью
или копирования в проект. Godot сохраняет текстуры в импортированной сцене как
Basis Universal. Шаблон хранит ссылку на модель, назначение, адрес источника
и атрибуцию CC BY 4.0. Для посуды Google доступна опора «На поверхность мебели».
Произвольные архивы и наборы без GLB/glTF в этой полке не индексируются.

## Реализованный вертикальный срез

- `EmberItemCatalog` владеет native-only item definitions и pixel-icon Resources в content/items и content/item_icons; старый JSON не читается.
- `EmberItemVisuals` декодирует `palette + rows` в `Image`, масштабирует только nearest-neighbor и кэширует editor textures. Исходные palette/rows сохраняются в native icon Resources; второго registry или renderer нет.
- `EmberVisualLibraryPicker` показывает плитки 56×56, локализованное имя, ID, tooltip и поиск. Двойной клик/Enter или кнопка `Выбрать` возвращает только ID.
- `EmberItemEditor` показывает выбранную иконку рядом с прежним compact picker и открывает `Библиотека…`.
- каждая строка `EmberShopEditor` показывает иконку/локализованное имя предмета и открывает общую `БИБЛИОТЕКУ ПРЕДМЕТОВ`.
- `EmberVoxelVisuals` проецирует native-only `EmberVoxelCatalog`. Модели читаются из `content/voxel_models/*.tres/.res` и export remaps; historical `.json/.vox` доступны только явному importer/migration report и не попадают на полку. Один main-thread `SubViewport` размером 128×128 рендерит готовый PackedScene либо transient instance из того же resolved source. Текстуры кэшируются только в памяти по prefab/source mtime. `◇` означает лишь отсутствие собранного prefab.
- выбор voxel-плитки создаёт один scene-owned instance в `Map/Props` с новым `placement_id`, обычным transform-gizmo и Editor Undo/Redo. Каталог не получает нового registry, а UI не запускает массовую пересборку prefabs.
- headless не создаёт GPU texture, но тестирует исходный `Image`, catalog IDs и ItemList contract.
- `EmberMapVisuals` строит производную CPU-схему 96×96 по native scene snapshot/границам карты и сохранённым регионам, без запуска сцены и без старого tile JSON mesher. Выбранный region выделяется рамкой. Door form и action `change_map` открывают общий picker кнопкой `▦`, сохраняя только прежние `targetMapId/targetRegionId`.

## Порядок расширения

1. **Реализовано:** VN background и portrait используют тот же picker, а texture берут из существующего `EmberVnAssets.art_thumbnail/portrait_thumbnail`. Сохранение и импорт Resource не менялись. Пустая плитка background означает наследование scene default, а не новый ID; expressions фильтруются выбранным speaker. Native-only lookup использует Godot Resources и res:// image paths, включая импортированные texture remaps в PCK. Legacy registries и relative JOI paths больше не читаются; missing текущий ID остаётся warning entry без автоматической замены.
2. **Реализовано:** voxel props перечисляют все существующие model IDs. Штатный preview не прошёл ручной gate; отдельный `EditorResourcePreviewGenerator` также не выбран, поскольку его callbacks выполняются в worker thread. Один transient main-thread `SubViewport` инстанцирует PackedScene или вызывает тот же prefab mesher без save, кадрирует только `Mesh`, отключает authored lights и рендерит очередь по одному объекту. Это preview-adapter того же prefab contract, не второй renderer/runtime/importer.
3. **Реализовано:** карты и special locations используют CPU-схему canonical map JSON, а не запуск scene/screenshot. Texture живёт только в memory cache по mtime карты и не входит в `.tscn`/JSON schema; gameplay map/region IDs остаются прежними. При появлении полноценного native map owner адаптер должен перейти на общий resolver, а не создать второй каталог.
4. Персонажи и экипировка вне VN: portraits/item icons приходят из уже существующих resolvers. Нельзя создавать отдельный список только для конкретного editor card.
5. Audio/VFX: waveform/thumbnail добавляется как новый entry renderer общего picker, но выбранное значение остаётся canonical content ID.

Каждый следующий тип принимается по вертикальному контракту: resolver → visual entry projection → picker → selected preview → save/reopen → runtime ID parity → targeted test. OptionButton можно оставить компактным fallback, но тяжёлые динамические изображения внутри его PopupMenu не используются: раньше такой rebuild вызывал native crash Godot 4.7.2; thumbnail живёт в `TextureRect`/`ItemList`.

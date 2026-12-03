# Чёрный Бор (BlackBor) — v0.8 «Black Pine»

Кооперативный хоррор про побег из леса. Игровая версия **0.8** импортирована из
файла `BlackBor_v0.8 (1).rbxlx`, выложенного в репозиторий: игра целиком кодовая —
карта (лобби-станция и парк) строится кодом в `MapBuilder` из примитивов и Terrain.
Вся логика серверная, клиент только показывает и отправляет запросы.

## Структура

```
BlackBor_v0.8 (1).rbxlx   — исходный файл плейса (источник правды)
default.project.json      — дерево Rojo, повторяющее плейс 1-в-1
src/
  replicated-first/
    TitleScreen.client.luau   — заставка: чёрный экран, красный заголовок,
                                «PRESS ANY KEY» (ReplicatedFirst)
  shared/
    Config.luau               — весь баланс: движение, стамина, фонарь, HP,
                                урон, квесты, классы, Ending и т.д.
    Audio.luau                — поиск SoundId по имени в SoundService.AudioLibrary
  server/
    Main/
      init.server.luau        — сервер игры: лобби, команда, матч, квесты,
                                предметы, батареи, угроза, монстр, спасение,
                                концовки, награды, магазин, сохранения
      DataService.luau        — профили игроков (DataStore): монеты, классы,
                                косметика, настройки, статистика
      MapBuilder.luau         — постройка лобби и парка (Terrain + примитивы,
                                фиксированный сид)
      Threat.luau             — «лес помнит»: угроза от шума, света, троп и
                                разрозненности команды
      Monster.luau            — «The Stooped»: состояния hidden → observe →
                                search → chase → attack → lose → retreat
  client/
    Client.client.luau        — клиент: UI, ввод, камера, локальный фонарь,
                                атмосфера
```

## Как запустить

**Вариант 1 — без Rojo.** Откройте `BlackBor_v0.8 (1).rbxlx` напрямую в Roblox Studio.

**Вариант 2 — из репозитория (Rojo).**
```
rojo serve default.project.json   # затем в Studio: Connect
# или
rojo build default.project.json -o blackbor.rbxlx
```

## Важно

- **Звук.** Модуль `Audio` ищет SoundId по имени. Импортируйте свои `BB_*.ogg`
  (Asset Manager → в `SoundService.AudioLibrary`), имена Sound-объектов оставьте
  как в файле (например `BB_Footstep`). Папка `AudioLibrary` уже создаётся проектом.
- **Сохранения.** `DataService` использует DataStore: опубликуйте плейс и включите
  *Studio Access to API Services*, иначе в Studio сохранение отключится само.
- **Освещение.** `Lighting.Technology = Future`, у Workspace включён `StreamingEnabled`
  (как в файле 0.8).
- Комментарии и строки кода — на английском, как в исходном файле 0.8; перенесены
  без изменений.
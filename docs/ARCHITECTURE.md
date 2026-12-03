# Архитектура

## Слои

```
┌─ src/shared ────────────────────────────────────────────────┐
│ Config World Classes Items Quests Towers Endings Signals    │  данные/баланс
│ Bindings Assets Monetization                                │
│ Net/Protocol Net/Remotes      контракт и каналы сети        │
│ Data/ProfileTemplate ProfileStore  персистентность          │
│ Util/ Signal RateLimiter Log MathUtil                       │
│ Client/ ClientState UI/* Input/* Camera/* Character/*       │  клиентские
│        FlashlightRender                                    │  модули
└─────────────────────────────────────────────────────────────┘
┌─ src/server ────────────────────────────────────────────────┐
│ Main.server.luau   remotes+валидация, world, сервисы, цикл │
│ Build/             Props Forest Landmarks Lobby Monster     │  процедурная
│ Services/          17 сервисов матча                        │  геометрия
└─────────────────────────────────────────────────────────────┘
┌─ src/client ────────────────────────────────────────────────┐
│ ClientInit.client.luau  сборка UI/ввода/камеры              │
└─────────────────────────────────────────────────────────────┘
```

Клиентские модули лежат в `src/shared/Client/`, потому что их `require`-ает
`ClientInit` (StarterPlayerScripts); так они остаются общими и тестируемыми
анализатором. Отдельная папка `StarterCharacterScripts` не используется:
логика персонажа живёт в `Client/Character/CharacterController.luau`.

## Контекст (ctx)

Все сервисы инициализируются одним вызовом `Module.Init(ctx)` и общаются
через общий контекст:

```lua
ctx = {
    services = { ... },   -- реестр: Data, Lobby, Match, Quest, Item, Tower,
                          -- Rescue, Monster, Threat, Channel, Event, Signal,
                          -- Keeper, Ending, Shop, Ability, Map
    signals = { ... },    -- серверные Signal-объекты (PlayerDowned, ...)
    remotes = { ... },    -- созданные RemoteEvent (ServerCreateAll)
    world,                -- { model, lobby, spots, interact, windows, ... }
    match,                -- таблица текущего матча (см. ниже) или lobby-снимок
    rng,                  -- Random, пересоздаётся на каждый матч (seed)
    RegisterPrompt,       -- реестр ProximityPrompt (для переназначения клавиши)
}
```

Порядок инициализации в `Main.server.luau`:
`MapService` (построение мира) → `DataService, ChannelService, ThreatService,
QuestService, ItemService, TowerService, RescueService, MonsterService,
EventService, SignalService, KeeperService, EndingService, ShopService,
AbilityService, LobbyService, MatchService` → `MatchService.EnsureLobbyState()`
→ `LobbyService.SetupStands()` → привязка remote-обработчиков.

## Таблица матча

`ctx.match` — одна таблица на всё время:

- `state`: `Lobby | Countdown | Running | Results`;
- `flags`: `journalFound, powerOn, helpCalled, carReady, trapArmed,
  trapDeadline, radioJamUntil, keeperFound, keeperEscorted, recordsFound,
  cluesFound, openedShortcut, bunkerDiscovered, deception`;
- `players[player]`: `classDef, downed, bleedoutEnd, invulnUntil, charges,
  flashlightOn, chargeElapsed, inventory, flags{hasPart,hasFuel,hasJournal},
  clues, records, rescues, abilityUses, noiseHoldUntil, boarded, leftBehind,
  rewarded`;
- `placement`: случайные точки матча (лут/смотритель/поваленные деревья);
- `rewardLines/totals`: для экрана концовки.

## Жизненный цикл матча

```
LobbyService: ready-up всех (или кап-таймер) -> MatchService.StartCountdown(6)
Countdown: обратный отсчёт BroadcastState -> MatchService.StartMatch()
StartMatch: снимок игроков+классов -> телепорт к MatchSpawn ->
  Map.ApplyMatchRandomization -> StartMatch() у 10 сервисов -> StartLoop()
StartLoop (0.25s): Threat.Update/ScanPlayers, Rescue.Update, Event.Update,
  Ending.Update, Keeper.Update; тик скорости (0.5s); CheckProximity (2s);
  BroadcastState (5s); таймаут -> Ending.Resolve("failed")
Ending.Resolve -> Match.FinishMatch(endingId) -> награды один раз ->
  Results (PostMatchLobbySeconds) -> ReturnToLobby (телепорт, сброс, лобби-цикл)
```

Смерть не вычёркивает: `RescueService.DownPlayer` (bleedout 90 с) → промпт
«Поднять» у поверженного → канал подъёма/аптечка/ability Медика; если все
полегли — 14 с передышки; bleedout → респавн у точки матча с потерей части
прогресса (решает EndingService «Один остаётся»).

## Сеть

- `Protocol.ClientToServer`: имя → `{rate, validate(args)}`. `Main.bindRemote`
  проверяет валидатор, rate-лимит (токен-бакет на игрока) и оборачивает
  обработчик в pcall. Обработчики не доверяют клиенту: дистанция, состояние
  матча, разрешения и начисления — только серверные.
- `Protocol.ServerToClient`: схемы payload'ов; клиент (`ClientState`) только
  рендерит. Клиентские remote-имена строгие: неизвестные игнорируются.
- `Remotes.ServerCreateAll()` идемпотентна (создаёт/переиспользует папку
  `ReplicatedStorage.BlackBor.Remotes`), `Remotes.ClientGet(timeout)` ждёт.

## Монстр и «лес помнит»

`ThreatService` — ядро сигнатурной механики:
- `ReportNoise(pos, loudness, src)` — бег/шаги/присед/взрыв/сирена;
- `ReportLight(pos, intensity)` — фонарь (постоянный, но слабый сигнал);
- `ReportTrail(pos, moveState)` — сетка ячеек (TrailGrid): чем чаще тропа
  протоптана, тем сильнее след;
- `IsIsolated(player)` — оценка разброса команды;
- интерес игроков (`GetPlayerInterest`) растёт от всех источников и угасает
  (decay 0.30/с); пороги 30/62 переводят монстра в investigate/chase.

`MonsterService` читает интерес и решает поведение: observe → investigate
(по последней шумовой точке) → chase → attack → lose → retreat (30 с
после атаки). Спавн — только из `World.MonsterSpawnCandidates` по порогу
интереса; случайного спавна «из ниоткуда» нет. Силуэты/глаза/огни в окнах —
отдельный `EventService` с бюджетом скримеров (`Config.Scare`: MaxPerMatch,
MinGapSeconds, MinPlayerDistance) — они не влияют на objectives.

## Серверная авторитетность (примеры)

- Лут: клиент не просит «выдать батарейку» — сервер сам решает, что в
  контейнере (`ItemService`, `placement`), и шлёт `BatteryState/InventoryUpdate`.
- Скорость: клиент шлёт только намерение (`Player:SetAttribute("WantSprint")`),
  сервер тиком (0.5 с) выставляет `Humanoid.WalkSpeed` по классу/приседу.
- Шум: `ThreatService.ScanPlayers` сам читает `Humanoid.MoveDirection/WalkSpeed`
  — подделать клиентским remote'ом нельзя.
- Концовки: `EndingService.Resolve` вызывается только серверными условиями
  (посадка в машину, механизм, бункер-рация, ловушка, таймаут).
- Покупки: `ShopService.BuyItem` (валюта) и `ProcessReceipt` (Robux, дедуп
  по PurchaseId); клиентский `RequestRobuxPurchase` только вызывает
  `PromptProductPurchase` и ничего не выдаёт.

## Профили и DataStore

`DataService` оборачивает `ProfileStore` (`Data/ProfileStore.luau`):
`ProfileTemplate` задаёт схему (currency, tokens, ownedClasses, equippedClass,
settings, bindings, stats, clueStats, rescueStats). Ошибка чтения → профиль
по шаблону (данные не «теряются», сессия живёт); запись — с retry и
ограниченным логом; автосейв 120 с + `BindToClose` → `store:Shutdown()`.

## Производительность (mobile)

- Один `Terrain:FillBlock` вместо воксельной записи; декор — Mergeable-примитивы.
- Бюджет PointLight'ов мал (костёр, фонарь booth, 2 фонаря крыльца, лампа
  генератора, лампа бункера; глаза монстра — 0.22 brightness/range 5).
- `StreamingEnabled` + `StreamingTargetRadius = 320` включаются в Main.
- `Config.Scare.MaxPerMatch` и минимальная дистанция ограничивают тяжёлые FX.
- Процедурные меши вместо Toolbox-моделей: нет чужих скелетов/скриптов.

## Точки расширения

- Зоны карты: `World.luau` (координаты/кандидаты) + `Landmarks.luau`
  (Build-функции лендмарков). Новые зоны добавляются последовательно,
  «фальшивых/пустых» зон нет.
- Квесты: `Quests.luau` (данные цепочек) + `QuestService` (логика/промпты).
- Баланс: только `Config.luau`.
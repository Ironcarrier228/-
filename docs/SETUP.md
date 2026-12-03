# Установка и запуск (Studio + Rojo)

Проект не содержит `.rbxlx`-плейсфайла и не может быть опубликован из этой
репозиторной среды — здесь написан и статически проверен исходный код. Ниже —
точные шаги, чтобы получить рабочую игру в Roblox Studio.

## Вариант A: Rojo (рекомендуется)

1. Установите Rojo CLI:
   - Windows: `winget install rojo-space.rojo` или скачайте с
     <https://rojo.space/docs/v7/getting-started/installation/>;
   - Linux/macOS: см. документацию Rojo (Homebrew: `brew install rojo`).
2. Установите плагин Rojo в Studio:
   Studio → **Creator Hub / Plugins → поиск «Rojo»** → Install (или .rbxm с
   <https://github.com/rojo-rbx/rojo/releases>).
3. В корне репозитория:
   ```
   rojo serve
   ```
   В Studio откройте плагин Rojo → **Connect** (или **Connect to localhost:34872**).
   Дерево `BlackBor` появится в ReplicatedStorage / ServerScriptService /
   StarterPlayerScripts.
4. Любое сохранение файла в `src/` синхронизируется в Studio на лету.
5. Нажмите **Play** (одиночный тест). Для проверки мультиплеера:
   **Test → Local Server → 2 players** (или опубликуйте place и позовите
   друзей).

### Альтернатива без плагина

```
rojo build --output black-bor.rbxlx
```

Откройте `black-bor.rbxlx` в Studio как обычный place. Минус: правки в `src/`
нужно пересобирать (`rojo build`) и перезапускать.

## Вариант B: ручной импорт (без Rojo)

1. Создайте новый Baseplate place в Studio.
2. Создайте структуру:
   - `ReplicatedStorage` → папка `BlackBor` → содержимое `src/shared/`
     (папки и .luau-файлы конвертируйте в **ModuleScript** с теми же именами);
   - `ServerScriptService` → папка `BlackBor` → `Main` — это **Script**
     (содержимое `src/server/Main.server.luau`), рядом папки `Build` и
     `Services` (ModuleScript'ы);
   - `StarterPlayer` → `StarterPlayerScripts` → папка `BlackBor` → `ClientInit`
     — это **LocalScript** (содержимое `src/client/ClientInit.client.luau`).
3. Имена должны совпадать с `require`-путями в коде (`Shared:WaitForChild("Net")`
   и т.д.) — папки `Net`, `Util`, `Data`, `Client`, `UI`, `Input`, `Camera`,
   `Character` создают как папки, файлы — как ModuleScript.

Этот путь трудоёмок; Rojo делает то же самое автоматически.

## Обязательные настройки place

1. **Game Settings → Security → Enable Studio Access to API Services = ON**
   (без него DataStore-профили не сохранятся; в solo-тесте без Studio-доступа
   сервис корректно деградирует: профиль живёт в памяти сессии).
2. **Game Settings → Places → Start Place**: убедитесь, что запускается place с
   вашим кодом.
3. опубликуйте place (**File → Publish to Roblox**) — только после публикации
   работают DataStore на живых серверах и покупки.
4. Для тестирования покупки жетона: создайте Developer Product
   (см. docs/MANUAL-ASSETS.md), вставьте ID в `Monetization.luau`,
   тестируйте на опубликованном place (в Studio ProcessReceipt не вызывается).

## Что должно произойти при первом запуске

- Сервер: в output-окне Studio строка `[BlackBor] ... main.start` (Log.Info);
  в workspace появляются `World` (парка с лендмарками), `Lobby` (станция),
  спавны `LobbySpawn`/`MatchStart`/`Respawn`.
- Клиент: экран с HUD (компас-фаза «Сбор в лобби», панель лобби внизу),
  персонаж у станции; стойки классов с промптами «Открыть меню классов».
- Все меню закрываются крестиком и Escape; на устройствах с тачем появляются
  мобильные кнопки.

## Если что-то не работает

- **Клиент молчит**: проверьте, что `ClientInit` — именно **LocalScript**, а
  папка `Remotes` создалась в `ReplicatedStorage.BlackBor` (её создаёт сервер
  при старте; если сервер не запустился — см. output).
- **`ProfileStore`/DataStore ошибки в output**: это нормально вне Studio
  (нужен опубликованный place + API Services). Игра продолжает работать без
  персистентности; ошибки логируются, но не заспамливают output (лимит в Log).
- **Монстр не появился**: он спавнится только в матче (после ready-up всех
  игроков). В solo-тесте: нажмите «Готов» в панели лобби — через ~6 с начнётся
  отсчёт, затем матч.
- **Пустой экран**: убедитесь, что `ScreenGui` не перекрыт другим стартовым
  GUI; HUD создаётся кодом, ассеты не нужны.
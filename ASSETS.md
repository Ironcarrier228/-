# ASSETS.md — реестр внешних ассетов «Чёрный Бор» v0.9

## Текущее состояние

**Внешних ассетов (изображения, аудио, mesh) в проекте сейчас нет.** Всё строится на встроенных ресурсах Roblox:

| Категория | Что используется | Источник |
|-----------|-----------------|---------|
| Материалы | `Enum.Material.*` (WoodPlanks, Concrete, Metal, Glass, Rock, Grass, LeafyGrass, RoofShingles, Plaster, Cobblestone, DiamondPlate, CorrodedMetal…) | Встроенные в Roblox |
| Текстуры частиц | `rbxasset://textures/particles/sparkles_main.dds` | Встроенная в Roblox |
| Звуки | `BB_*.ogg` — импортируются вручную в `SoundService.AudioLibrary` | Пользовательские (см. ниже) |
| Анимации | `Config.AnimIds` — пустые по умолчанию | Пользовательские (см. ниже) |
| Текстуры PBR | `Config.Textures` — пусто по умолчанию | Пользовательские (см. ниже) |

---

## Как добавить свои ассеты

### 1. Звуки (аудио)

1. Импортируйте `.ogg` файлы в `SoundService.AudioLibrary` (папка уже есть в проекте).
2. Имена должны совпадать с ключами в `Config.SoundVolume` и `Config.SoundIds`, например:
   - `BB_DoorCreak`, `BB_DoorSlam`, `BB_DoorBreak`, `BB_WoodHit`
   - `BB_Slip`, `BB_Fall`, `BB_StairStep`
   - `BB_Rain`, `BB_RainMuffled`, `BB_Wind`, `BB_Thunder`
3. Либо пропишите ID напрямую в `Config.SoundIds`:
   ```lua
   Config.SoundIds = { BB_DoorCreak = 1234567890 }
   ```

### 2. PBR-текстуры (SurfaceAppearance)

Заполните `Config.Textures` в `src/shared/Config.luau`:

```lua
Config.Textures = {
    WoodPlanks = {
        Color     = "rbxassetid://0000000000",
        Normal    = "rbxassetid://0000000000",
        Roughness = "rbxassetid://0000000000",
    },
    Concrete = {
        Color  = "rbxassetid://0000000000",
        Normal = "rbxassetid://0000000000",
    },
}
```

Ключи — имена `Enum.Material`. MapBuilder автоматически применит `SurfaceAppearance` ко всем деталям с соответствующим материалом при сборке карты.

**Где брать бесплатные текстуры (без нарушения авторских прав):**
- [Poly Haven](https://polyhaven.com/textures) — CC0, можно использовать и распространять
- [CC0 Textures](https://cc0textures.com) — CC0
- Roblox Toolbox → раздел "Decals" / "MeshParts" — только ассеты, помеченные как CC0 или разрешённые для использования

> **Важно:** не загружайте чужие платные ассеты и не используйте текстуры с лицензией, запрещающей распространение. Все ID должны быть вашими собственными загруженными ассетами или ассетами с явной свободной лицензией (CC0, CC-BY с указанием автора).

### 3. Анимации

Заполните `Config.AnimIds` в `src/shared/Config.luau`:

```lua
Config.AnimIds = {
    slipFall  = { "rbxassetid://1111111111", "rbxassetid://2222222222" },
    slipGetUp = { "rbxassetid://3333333333" },
    hitReact  = { "rbxassetid://4444444444" },
    doorPush  = {},
    climbStairs = {},
}
```

Каждый список — несколько вариантов одной и той же анимации; клиент выбирает случайный, чтобы персонажи не двигались одинаково. Пустой список = анимация отключена (работают запасные камера/звук).

**Где брать бесплатные анимации:**
- Roblox Toolbox → "Animations" → фильтровать по CC0
- Собственные анимации в Roblox Studio (Animation Editor)

---

## Реестр изменений

| Версия | Дата | Изменения |
|--------|------|-----------|
| v0.9 | 2026-12-03 | Добавлены: `Config.Textures`, `Config.AnimIds`, `Config.SoundIds` (расширен), новые звуки в `Config.SoundVolume`. Внешних ассетов по-прежнему нет — всё на встроенных ресурсах Roblox. |
| v0.8 | 2026-12-03 | Базовый проект. |

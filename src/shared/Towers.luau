--[[
	Towers.luau
	Три вышки — три разные цели, а не одинаковые переключатели.
	Эффекты каждой применяются сервисами (TowerService, ThreatService, EventService).
]]

local Towers = {}

Towers.List = {
	{
		id = "towerMain",
		name = "Пожарная вышка",
		landmarkKey = "towerMain",
		description = "Главная вышка. Хороший обзор и вызов помощи, но её сигнал привлекает монстра.",
		stages = { "part", "panel", "tune" },
		effects = {
			threatOnOnline = 18,
			callForHelp = true,
			visionBonus = true, -- уменьшает туман в радиусе обзорной площадки
			monsterLure = 0.8, -- монстр чаще проверяет вышку после запуска
		},
	},
	{
		id = "relaySwamp",
		name = "Ретранслятор болота",
		landmarkKey = "swamp",
		description = "Открывает короткий путь к бункеру, но временно глушит рацию команды.",
		stages = { "part", "panel", "tune" },
		effects = {
			threatOnOnline = 10,
			opensShortcut = true, -- убирает одно падшее дерево на маршруте к бункеру
			radioJamMinutes = 6,
			monsterLure = 0.3,
		},
	},
	{
		id = "towerSawmill",
		name = "Вышка лесопилки",
		landmarkKey = "sawmill",
		description = "Позволяет вызвать эвакуацию сиреной, но сирена громкая и притягивает монстра.",
		stages = { "part", "panel", "tune" },
		effects = {
			threatOnOnline = 12,
			callForHelp = true,
			siren = true, -- вызов помощи = сирена: большой шум, затем машина готова
			monsterLure = 0.9,
		},
	},
}

Towers.ById = {}
for _, tower in ipairs(Towers.List) do
	Towers.ById[tower.id] = tower
end

-- Порядок этапов для всех вышек одинаков по структуре, но время/шум разные.
Towers.StageOrder = { "part", "panel", "tune" }

return Towers
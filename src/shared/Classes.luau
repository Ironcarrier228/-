--[[
	Classes.luau
	Пять классов для первой версии. Классы — альтернативные стили игры,
	а не уровни силы: каждый имеет ограничения. Покупаются за игровую валюту
	(«шишки») в лобби. За Robux классы не продаются.
]]

local Classes = {}

Classes.List = {
	{
		id = "scout",
		name = "Следопыт",
		description = "Замечает свежие следы и может отметить их команде. Носит меньше предметов.",
		price = 350,
		color = Color3.fromRGB(122, 168, 96),
		modifiers = {
			noiseMultiplier = 0.85, -- тище обычного
			medkitCapacity = 1, -- меньше предметов
		},
		ability = {
			id = "markTracks",
			name = "Отметить следы",
			description = "На 12 секунд показывает команде направление к активной цели и подсвечивает ближайшие контейнеры в 70 стадах.",
			cooldown = 45,
			usesPerMatch = 3,
		},
	},
	{
		id = "medic",
		name = "Медик",
		description = "Быстрее лечит и поднимает упавших. Раз за матч может оказать помощь без аптечки.",
		price = 450,
		color = Color3.fromRGB(214, 92, 92),
		modifiers = {
			reviveTimeMultiplier = 0.6,
			healAmountMultiplier = 1.25,
			medkitCapacity = 2,
		},
		ability = {
			id = "emergencyAid",
			name = "Экстренная помощь",
			description = "Мгновенно поднимает повернутого товарища в 9 стадах без аптечки. Один раз за матч.",
			cooldown = 90,
			usesPerMatch = 1,
		},
	},
	{
		id = "mechanic",
		name = "Механик",
		description = "Быстрее чинит вышки и генераторы. Раз за матч может выполнить временную починку без детали.",
		price = 500,
		color = Color3.fromRGB(214, 168, 84),
		modifiers = {
			repairSpeedMultiplier = 1.4,
			medkitCapacity = 2,
		},
		ability = {
			id = "fieldFix",
			name = "Временная починка",
			description = "Завершает этап вышки или генератора без нужной детали/топлива. Один раз за матч.",
			cooldown = 90,
			usesPerMatch = 1,
		},
	},
	{
		id = "radio",
		name = "Радист",
		description = "Получает точное направление к активной цели. Рядом с монстром рация может давать ложные сигналы.",
		price = 400,
		color = Color3.fromRGB(110, 150, 214),
		modifiers = {
			medkitCapacity = 2,
			-- пассивка: точный пеленг цели на компасе; шум рации у монстра — риск (EventService)
		},
		ability = {
			id = "ping",
			name = "Пеленг",
			description = "На 30 секунд даёт точное направление к активной цели. Рядом с монстром возможен ложный пеленг.",
			cooldown = 40,
			usesPerMatch = 4,
		},
	},
	{
		id = "quiet",
		name = "Тихий",
		description = "Почти не шумит, двигаясь пригнувшись, но имеет меньше выносливости для бега.",
		price = 300,
		color = Color3.fromRGB(150, 140, 170),
		modifiers = {
			crouchNoiseMultiplier = 0.4,
			staminaMaxMultiplier = 0.75,
			medkitCapacity = 2,
		},
		ability = {
			id = "holdBreath",
			name = "Затаить дыхание",
			description = "На 8 секунд монстр не реагирует на ваш шум (бег/шаги не создают событий угрозы).",
			cooldown = 60,
			usesPerMatch = 2,
		},
	},
}

Classes.ById = {}
for _, class in ipairs(Classes.List) do
	Classes.ById[class.id] = class
end

-- Базовый класс без покупок: доступен всем, даёт лечебные и навигационные средства.
Classes.FreeId = "scout_free"
Classes.Free = {
	id = Classes.FreeId,
	name = "Новобранец",
	description = "Базовое снаряжение: аптечка, компас, фонарь. Все классы покупаются за заработанные шишки.",
	price = 0,
	color = Color3.fromRGB(160, 160, 160),
	modifiers = { medkitCapacity = 1 },
	ability = nil,
}

function Classes.Get(classId)
	if classId == Classes.FreeId or classId == nil then
		return Classes.Free
	end
	return Classes.ById[classId] or Classes.Free
end

return Classes
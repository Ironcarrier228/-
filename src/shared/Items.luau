--[[
	Items.luau
	Описание предметов матча. Иконки — цветные плашки UI (без внешних ассетов);
	если владелец проекта добавит иконки в Assets.luau, UI подхватит их.
]]

local Items = {}

Items.Definitions = {
	battery = {
		id = "battery",
		name = "Батарейка",
		description = "Полный заряд для фонаря (+1 заряд, горит ~2 минуты).",
		kind = "consumable",
		color = Color3.fromRGB(226, 196, 106),
	},
	medkit = {
		id = "medkit",
		name = "Аптечка",
		description = "Лечит себя или поднимает повернутого товарища.",
		kind = "consumable",
		color = Color3.fromRGB(216, 96, 96),
	},
	fuelCan = {
		id = "fuelCan",
		name = "Канистра топлива",
		description = "Топливо для генератора станции смотрителей.",
		kind = "quest",
		color = Color3.fromRGB(196, 122, 72),
	},
	towerPart = {
		id = "towerPart",
		name = "Деталь ретранслятора",
		description = "Предохранительный блок для панели пожарной вышки.",
		kind = "quest",
		color = Color3.fromRGB(140, 160, 190),
	},
	journal = {
		id = "journal",
		name = "Дневник смотрителей",
		description = "Записи пропавших смотрителей. Начинает расследование.",
		kind = "quest",
		color = Color3.fromRGB(178, 156, 118),
	},
	clue = {
		id = "clue",
		name = "Улика",
		description = "Фотография, записка или предмет смотрителей. Даёт шишки и сюжет.",
		kind = "side",
		color = Color3.fromRGB(170, 170, 150),
	},
	record = {
		id = "record",
		name = "Запись бункера",
		description = "Плёнка с архивных записей. Нужны для концовки «Тишина в эфире».",
		kind = "side",
		color = Color3.fromRGB(120, 140, 160),
	},
}

function Items.Get(itemId)
	return Items.Definitions[itemId]
end

return Items
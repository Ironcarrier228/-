--[[
	Signals.luau
	Короткие командные сигналы (работают без голосового чата).
	Отправка — через SignalService с серверной проверкой кулдаунов.
]]

local Signals = {}

Signals.List = {
	{ id = "here", text = "Сюда", color = Color3.fromRGB(120, 200, 120), key = "1" },
	{ id = "battery", text = "Нужна батарейка", color = Color3.fromRGB(226, 196, 106), key = "2" },
	{ id = "monster", text = "Монстр рядом", color = Color3.fromRGB(226, 96, 96), key = "3" },
	{ id = "wait", text = "Подожди", color = Color3.fromRGB(150, 170, 220), key = "4" },
	{ id = "found", text = "Нашёл предмет", color = Color3.fromRGB(180, 150, 220), key = "5" },
}

Signals.ById = {}
for _, signal in ipairs(Signals.List) do
	Signals.ById[signal.id] = signal
end

Signals.Cooldowns = {
	Global = 6, -- один сигнал на команду не чаще
	PerPlayer = 3,
}

return Signals
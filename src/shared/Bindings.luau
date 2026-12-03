--[[
	Bindings.luau
	Действия игры и клавиши по умолчанию. Переназначение — в меню «Управление»;
	изменения хранятся в профиле игрока и применяются на клиенте.
	Конфликты биндов подсвечиваются игроку (InputManager).
]]

local Bindings = {}

-- rebindingEnabled: можно ли переназначать на ПК.
-- gamepad: назначение для геймпада (документируется в меню управления).
Bindings.Actions = {
	{
		id = "sprint",
		name = "Бег",
		defaultKey = Enum.KeyCode.LeftShift,
		defaultGamepad = Enum.KeyCode.ButtonL2,
		mode = "hold",
		rebindingEnabled = true,
		description = "Удерживайте для бега. Тратит выносливость, шумит.",
	},
	{
		id = "crouch",
		name = "Присесть",
		defaultKey = Enum.KeyCode.C,
		defaultGamepad = Enum.KeyCode.ButtonB,
		mode = "toggle",
		rebindingEnabled = true,
		description = "Переключить приседание. Тихо, медленнее.",
	},
	{
		id = "interact",
		name = "Взаимодействие",
		defaultKey = Enum.KeyCode.E,
		defaultGamepad = Enum.KeyCode.ButtonX,
		mode = "press",
		rebindingEnabled = true,
		description = "Поднять/открыть/подключиться. Также работает через подсказки-промпты (мышь/тап/геймпад).",
	},
	{
		id = "flashlight",
		name = "Фонарь",
		defaultKey = Enum.KeyCode.F,
		defaultGamepad = Enum.KeyCode.ButtonY,
		mode = "press",
		rebindingEnabled = true,
		description = "Включить/выключить фонарь. Свет привлекает монстра.",
	},
	{
		id = "signals",
		name = "Колесо сигналов",
		defaultKey = Enum.KeyCode.R,
		defaultGamepad = Enum.KeyCode.ButtonL1,
		mode = "press",
		rebindingEnabled = true,
		description = "Открыть быстрые командные сигналы (1–5).",
	},
	{
		id = "shiftlock",
		name = "Shift Lock",
		defaultKey = Enum.KeyCode.LeftShift,
		defaultGamepad = Enum.KeyCode.ButtonR3,
		mode = "tap", -- короткое нажатие переключает, удержание = бег
		rebindingEnabled = true,
		description = "Переключить фиксацию камеры. На ПК: короткое нажатие Shift; удержание — бег.",
	},
	{
		id = "ability",
		name = "Способность класса",
		defaultKey = Enum.KeyCode.G,
		defaultGamepad = Enum.KeyCode.ButtonR1,
		mode = "press",
		rebindingEnabled = true,
		description = "Активная способность вашего класса (у каждого класса своя).",
	},
	{
		id = "medkit",
		name = "Аптечка",
		defaultKey = Enum.KeyCode.H,
		defaultGamepad = Enum.KeyCode.ButtonR2,
		mode = "press",
		rebindingEnabled = true,
		description = "Поднять/вылечить ближайшего повернутого товарища или вылечиться.",
	},
	{
		id = "map",
		name = "Карта парка",
		defaultKey = Enum.KeyCode.M,
		mode = "press",
		rebindingEnabled = true,
		description = "Полноэкранная карта парка: зоны, тропы, ориентиры и ваше место.",
	},
}

Bindings.ById = {}
for _, action in ipairs(Bindings.Actions) do
	Bindings.ById[action.id] = action
end

-- Непереназначаемые (движок/интерфейс), отображаются в меню для полноты.
Bindings.FixedActions = {
	{ id = "move", name = "Движение", defaultKey = "W A S D", defaultGamepad = "Левый стик" },
	{ id = "jump", name = "Прыжок", defaultKey = "Space", defaultGamepad = "A" },
	{ id = "camera", name = "Камера", defaultKey = "Мышь", defaultGamepad = "Правый стик" },
	{ id = "menus", name = "Меню / Escape", defaultKey = "Esc", defaultGamepad = "View" },
}

return Bindings
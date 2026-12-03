--[[
	ProfileTemplate.luau
	Схема профиля игрока (DataStore) и безопасное слияние сохранённых данных
	с актуальной схемой. Никогда не затираем сохранённые данные при ошибке
	чтения: см. ProfileStore.luau.
]]

local ProfileTemplate = {}

function ProfileTemplate.Default()
	return {
		version = 1,
		currency = 0, -- «шишки»
		tokens = 0, -- жетоны спасения (бесплатные + купленные)
		ownedClasses = {}, -- { [classId] = true }
		equippedClass = nil, -- nil = базовый «Новобранец»
		ownedCosmetics = {}, -- { [cosmeticId] = true }
		equippedFlashlight = nil,
		lobbyDecor = {}, -- { [decorId] = true }
		settings = {
			masterVolume = 1,
			sfxVolume = 0.9,
			scaryVolume = 0.7,
			cameraShake = true,
			cameraBob = true,
			sensitivity = 1,
			lowFx = false,
		},
		bindings = {}, -- { [actionId] = "KeyCodeName" }
		stats = {
			matches = 0,
			cluesTotal = 0,
			rescues = 0,
			towersOnline = 0,
			endingsSeen = {}, -- { [endingId] = true }
			matchesSinceToken = 0,
		},
	}
end

-- Глубокое слияние сохранённых данных в свежий шаблон:
-- неизвестные ключи отбрасываются (защита от мусора/читерских payload),
-- отсутствующие — берутся из шаблона, значения проверяются по типам.
local function mergeValues(target, saved)
	if type(saved) ~= "table" or type(target) ~= "table" then
		return target
	end
	for k, v in pairs(saved) do
		local tv = target[k]
		if type(tv) == "table" and type(v) == "table" then
			mergeValues(tv, v)
		elseif tv ~= nil then
			if type(tv) == type(v) then
				target[k] = v
			end
		else
			-- ключа нет в шаблоне — игнорируем (безопасно)
		end
	end
	return target
end

function ProfileTemplate.Merge(defaults, saved)
	if type(saved) ~= "table" then
		return defaults
	end
	return mergeValues(defaults, saved)
end

return ProfileTemplate
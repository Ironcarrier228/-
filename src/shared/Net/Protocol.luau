--[[
	Protocol.luau
	Контракт всех RemoteEvent: имена, схемы payload'ов и серверная валидация.
	Правила:
	- сервер проверяет типы, диапазоны, whitelist-значения и состояние матча;
	- клиент НИКОГДА не присваивает себе валюту/предметы/победу;
	- каждый клиентский remote защищён rate-лимитом (см. RateLimiter).
]]

local Protocol = {}

-- ===================== Вспомогательные проверки =====================

local function isString(v)
	return type(v) == "string"
end

local function isBool(v)
	return type(v) == "boolean"
end

local function num(v, lo, hi)
	return type(v) == "number" and v >= (lo or -math.huge) and v <= (hi or math.huge)
end

local function inSet(v, set)
	return set[v] ~= nil
end

-- ===================== Клиент -> Сервер =====================
-- rate: {capacity, refill} токен-бакет на игрока.
-- validate(args) -> ok, optionalErrorCode.
Protocol.ClientToServer = {
	SetReady = {
		rate = { capacity = 4, refill = 1 },
		validate = function(a)
			return isBool(a[1])
		end,
	},
	JoinRoom = {
		rate = { capacity = 3, refill = 1 },
		validate = function(a)
			return type(a[1]) == "number" and a[1] >= 1 and a[1] <= 5 and a[1] % 1 == 0
		end,
	},
	SelectClass = {
		rate = { capacity = 6, refill = 1 },
		validate = function(a)
			return isString(a[1]) and #a[1] <= 24
		end,
	},
	BuyItem = {
		rate = { capacity = 4, refill = 0.5 },
		validate = function(a)
			return isString(a[1]) and inSet(a[1], { class = 1, cosmetic = 1, decor = 1 }) and isString(a[2]) and #a[2] <= 32
		end,
	},
	RequestRobuxPurchase = {
		rate = { capacity = 2, refill = 0.2 },
		validate = function(a)
			return isString(a[1]) and inSet(a[1], { RescueToken = 1 })
		end,
	},
	FlashlightToggle = {
		rate = { capacity = 4, refill = 1 },
		validate = function(a)
			return isBool(a[1])
		end,
	},
	UseMedkit = {
		rate = { capacity = 3, refill = 0.5 },
		validate = function(a)
			return true -- без аргументов; цель выбирает сервер
		end,
	},
	SendSignal = {
		rate = { capacity = 3, refill = 0.5 },
		validate = function(a)
			return isString(a[1]) and #a[1] <= 16
		end,
	},
	ActivateAbility = {
		rate = { capacity = 3, refill = 0.5 },
		validate = function(a)
			return isString(a[1]) and #a[1] <= 24
		end,
	},
	UpdateSettings = {
		rate = { capacity = 6, refill = 1 },
		validate = function(a)
			-- разрешены только известные ключи настроек с числовыми/булевыми значениями
			if type(a[1]) ~= "table" then
				return false
			end
			local allowed = {
				masterVolume = "number",
				sfxVolume = "number",
				scaryVolume = "number",
				cameraShake = "boolean",
				cameraBob = "boolean",
				sensitivity = "number",
				lowFx = "boolean",
			}
			local count = 0
			for k, v in pairs(a[1]) do
				count += 1
				if count > 12 then
					return false
				end
				local t = allowed[k]
				if not t then
					return false
				end
				if t == "number" and not num(v, 0, 3) then
					return false
				end
				if t == "boolean" and not isBool(v) then
					return false
				end
			end
			return true
		end,
	},
	UpdateBinding = {
		rate = { capacity = 8, refill = 1 },
		validate = function(a)
			return isString(a[1]) and #a[1] <= 24 and isString(a[2]) and #a[2] <= 40
		end,
	},
	BoardCar = {
		rate = { capacity = 3, refill = 0.5 },
		validate = function(a)
			return true
		end,
	},
}

-- ===================== Сервер -> Клиент =====================
-- Здесь только имена и задокументированные схемы (валидация на клиенте — косметическая).
Protocol.ServerToClient = {
	ProfileUpdate = "currency:number, tokens:number, ownedClasses:table, equippedClass:string?, settings:table, bindings:table, stats:table",
	LobbyUpdate = "players:{ {name:string, ready:boolean, classId:string} }",
	MatchState = "state:string, phaseText:string, timeLeft:number",
	QuestsUpdate = "quests:table",
	Toast = "text:string, kind:string, duration:number?",
	BatteryState = "charges:number, active:boolean, secondsLeft:number",
	InventoryUpdate = "items:table",
	MonsterProximity = "tier:number(0..3), heartbeat:number(0..1)",
	RadioMessage = "text:string, kind:string, fromName:string?",
	SignalBroadcast = "fromName:string, signalId:string, color:Color3?",
	ScareEvent = "kind:string, hint:table?", -- hint содержит позицию только для намеренных силуэтов
	EndingResult = "endingId:string, rewardLines:table, totals:table",
	ChannelProgress = "channelId:string, progress:number, text:string",
	ChannelEnd = "channelId:string, success:boolean",
	DownedState = "player:Player, downed:boolean, bleedoutLeft:number",
	ObjectiveUpdate = "label:string?, bearingDeg:number?, distance:number?",
	OpenMenu = "menu:string",
}

-- Ошибки, которые сервер может вернуть клиенту (без деталей внутренней реализации).
Protocol.Errors = {
	NOT_IN_LOBBY = "Сейчас нельзя: матч уже идёт.",
	BAD_REQUEST = "Некорректный запрос.",
	RATE_LIMITED = "Слишком часто. Подождите.",
	NO_PERMISSION = "Недоступно.",
	OUT_OF_RANGE = "Слишком далеко.",
}

return Protocol
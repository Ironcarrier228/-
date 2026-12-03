--[[
	ClientState.luau
	Клиентское состояние и шина событий. Здесь живут: снимок профиля,
	настройки, бинды, состояние матча/батареи/угрозы и сигналы для UI-модулей.
	Клиент НЕ решает ничего серверного — только отображает и отправляет намерения.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Bindings = require(Shared:WaitForChild("Bindings"))

local ClientState = {}

ClientState.player = Players.LocalPlayer
ClientState.remotes = nil
ClientState.profile = nil

ClientState.settings = {
	masterVolume = 1,
	sfxVolume = 0.9,
	scaryVolume = 0.7,
	cameraShake = true,
	cameraBob = true,
	sensitivity = 1,
	lowFx = false,
}

ClientState.bindings = {} -- actionId -> Enum.KeyCode
ClientState.matchState = "Lobby"
ClientState.phaseText = "Сбор в лобби"
ClientState.timeLeft = 0

ClientState.battery = { charges = 0, active = false, secondsLeft = 0 }
ClientState.inventory = { medkit = 0 }
ClientState.danger = { tier = 0, heartbeat = 0 }
ClientState.objective = nil -- { label, bearingDeg, distance, untilTime }
ClientState.lobbyPlayers = {}
ClientState.quests = { main = {}, side = {} }

-- Событийная шина
ClientState.events = {
	ProfileUpdated = Signal.new(),
	MatchStateChanged = Signal.new(), -- state, phaseText, timeLeft
	LobbyUpdated = Signal.new(), -- players list
	QuestsUpdated = Signal.new(), -- quests snapshot
	Toast = Signal.new(), -- text, kind, duration
	BatteryChanged = Signal.new(), -- charges, active, secondsLeft
	InventoryChanged = Signal.new(), -- items
	DangerChanged = Signal.new(), -- tier, heartbeat
	ObjectiveChanged = Signal.new(), -- objective?
	RadioMessage = Signal.new(), -- text, kind, fromName, jammed
	SignalBroadcast = Signal.new(), -- fromName, signalId, color
	Scare = Signal.new(), -- kind, hint
	CameraShake = Signal.new(), -- impulse
	ChannelProgress = Signal.new(), -- id, progress, text
	ChannelEnd = Signal.new(), -- id, success
	Downed = Signal.new(), -- targetPlayer, downed, bleedoutLeft
	Ending = Signal.new(), -- endingId, lines, totals
	OpenMenu = Signal.new(), -- menu
	StaminaChanged = Signal.new(), -- value 0..1
	HealthChanged = Signal.new(), -- value 0..1
}

local function fire(name, ...)
	local sig = ClientState.events[name]
	if sig then
		sig:Fire(...)
	end
end

-- Запустить клиент (ожидание remotes и первичная подписка).
function ClientState.Init()
	ClientState.remotes = Remotes.ClientGet(60)
	if not ClientState.remotes then
		warn("[BlackBor] Не удалось получить Remotes — проверьте сборку проекта.")
		return false
	end
	local R = ClientState.remotes

	R.ProfileUpdate.OnClientEvent:Connect(function(profile)
		ClientState.profile = profile
		if profile.settings then
			for k, v in pairs(profile.settings) do
				ClientState.settings[k] = v
			end
		end
		ClientState.bindings = {}
		if profile.bindings then
			for actionId, keyCodeName in pairs(profile.bindings) do
				local key = Enum.KeyCode[keyCodeName]
				if key and Bindings.ById[actionId] then
					ClientState.bindings[actionId] = key
				end
			end
		end
		-- клавиши по умолчанию для неназначенных действий
		for actionId, def in pairs(Bindings.ById) do
			if not ClientState.bindings[actionId] then
				ClientState.bindings[actionId] = def.defaultKey
			end
		end
		fire("ProfileUpdated", profile)
	end)

	R.MatchState.OnClientEvent:Connect(function(state, phaseText, timeLeft)
		ClientState.matchState = state
		ClientState.phaseText = phaseText or ""
		ClientState.timeLeft = timeLeft or 0
		fire("MatchStateChanged", state, phaseText, timeLeft)
	end)

	R.LobbyUpdate.OnClientEvent:Connect(function(players)
		ClientState.lobbyPlayers = players or {}
		fire("LobbyUpdated", players)
	end)

	R.QuestsUpdate.OnClientEvent:Connect(function(quests)
		ClientState.quests = quests or { main = {}, side = {} }
		fire("QuestsUpdated", quests)
	end)

	R.Toast.OnClientEvent:Connect(function(text, kind, duration)
		fire("Toast", text, kind or "info", duration or 4)
	end)

	R.BatteryState.OnClientEvent:Connect(function(charges, active, secondsLeft)
		ClientState.battery = { charges = charges, active = active, secondsLeft = secondsLeft }
		fire("BatteryChanged", charges, active, secondsLeft)
	end)

	R.InventoryUpdate.OnClientEvent:Connect(function(items)
		ClientState.inventory = items or {}
		fire("InventoryChanged", items)
	end)

	R.MonsterProximity.OnClientEvent:Connect(function(tier, heartbeat)
		ClientState.danger = { tier = tier, heartbeat = heartbeat }
		fire("DangerChanged", tier, heartbeat)
	end)

	R.ObjectiveUpdate.OnClientEvent:Connect(function(label, bearingDeg, distance)
		if label and bearingDeg then
			ClientState.objective = {
				label = label,
				bearingDeg = bearingDeg,
				distance = distance,
				untilTime = os.clock() + 30,
			}
		else
			ClientState.objective = nil
		end
		fire("ObjectiveChanged", ClientState.objective)
	end)

	R.RadioMessage.OnClientEvent:Connect(function(text, kind, fromName, jammed)
		fire("RadioMessage", text, kind, fromName, jammed)
	end)

	R.SignalBroadcast.OnClientEvent:Connect(function(fromName, signalId, color)
		fire("SignalBroadcast", fromName, signalId, color)
	end)

	R.ScareEvent.OnClientEvent:Connect(function(kind, hint)
		fire("Scare", kind, hint)
		if kind == "silhouette" or kind == "eyes" then
			fire("CameraShake", 0.5)
		end
	end)

	R.ChannelProgress.OnClientEvent:Connect(function(id, progress, text)
		fire("ChannelProgress", id, progress, text)
	end)

	R.ChannelEnd.OnClientEvent:Connect(function(id, success)
		fire("ChannelEnd", id, success)
	end)

	R.DownedState.OnClientEvent:Connect(function(target, downed, bleedoutLeft)
		fire("Downed", target, downed, bleedoutLeft)
	end)

	R.EndingResult.OnClientEvent:Connect(function(endingId, lines, totals)
		fire("Ending", endingId, lines, totals)
	end)

	R.OpenMenu.OnClientEvent:Connect(function(menu)
		fire("OpenMenu", menu)
	end)

	return true
end

-- Отправка намерения на сервер (клиентские фильтры грубые — сервер проверяет строго).
function ClientState.Fire(name, ...)
	local remote = ClientState.remotes and ClientState.remotes[name]
	if remote then
		remote:FireServer(...)
	end
end

function ClientState.GetBinding(actionId)
	return ClientState.bindings[actionId] or Bindings.ById[actionId].defaultKey
end

function ClientState.IsReady()
	for _, p in ipairs(ClientState.lobbyPlayers) do
		if p.name == ClientState.player.Name then
			return p.ready == true
		end
	end
	return false
end

function ClientState.IsInMatch()
	return ClientState.matchState == "Running" or ClientState.matchState == "Countdown"
end

return ClientState
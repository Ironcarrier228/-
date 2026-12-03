--[[
	DataService.luau
	Профили игроков: загрузка, автосейвы, сохранение при выходе,
	начисление валюты/жетонов (только сервер), настройки и бинды.

	Безопасность:
	- при недоступности DataStore профиль играет с дефолтом, но НЕ сохраняется,
	  пока чтение не повторится успешно (защита от перезаписи данных дефолтом);
	- начисления только через эти методы, с причиной для лога.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ProfileStore = require(Shared:WaitForChild("Data"):WaitForChild("ProfileStore"))
local Bindings = require(Shared:WaitForChild("Bindings"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local DataService = {}

local ctx = nil
local store = nil

local AUTOSAVE_SECONDS = 120

function DataService.Init(context)
	ctx = context
	ctx.services.Data = DataService
	ctx.services.Players = Players
	store = ProfileStore.new("BlackBor_Profiles_v1", 3)

	-- автосейв «грязных» профилей
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player in pairs(Players:GetPlayers()) do
				if store then
					-- сохраняем всех периодически (дёшево при малой онлайне)
					store:Save(player)
				end
			end
		end
	end)

	-- сейв при закрытии сервера
	game:BindToClose(function()
		if store then
			store:Shutdown()
		end
	end)
end

function DataService.LoadPlayer(player)
	local profile = store:Load(player)
	DataService.BroadcastProfile(player)
	return profile
end

function DataService.Get(player)
	return store:Get(player)
end

function DataService.MarkDirty(player)
	store:MarkDirty(player)
end

function DataService.Save(player)
	store:Save(player)
end

function DataService.OnPlayerRemoving(player)
	store:Save(player)
	store:Release(player)
end

-- ===== Начисления (только сервер) =====
function DataService.AddCurrency(player, amount, reason)
	local profile = store:Get(player)
	if not profile then
		return
	end
	profile.currency = math.max(0, profile.currency + amount)
	store:MarkDirty(player)
	Log.Info("data.currency", "%s +%d (%s) => %d", player.Name, amount, tostring(reason), profile.currency)
	DataService.BroadcastProfile(player)
end

function DataService.AddTokens(player, amount, reason)
	local profile = store:Get(player)
	if not profile then
		return
	end
	profile.tokens = math.max(0, profile.tokens + amount)
	store:MarkDirty(player)
	Log.Info("data.tokens", "%s +%d tokens (%s)", player.Name, amount, tostring(reason))
	DataService.BroadcastProfile(player)
end

function DataService.RecordMatch(player, endingId)
	local profile = store:Get(player)
	if not profile then
		return
	end
	profile.stats.matches += 1
	profile.stats.matchesSinceToken = (profile.stats.matchesSinceToken or 0) + 1
	if endingId and endingId ~= "failed" then
		profile.stats.endingsSeen[endingId] = true
	end
	store:MarkDirty(player)
end

function DataService.ConsumeMatchesSinceToken(player)
	local profile = store:Get(player)
	if profile then
		profile.stats.matchesSinceToken = 0
		store:MarkDirty(player)
	end
end

function DataService.AddClueStat(player, n)
	local profile = store:Get(player)
	if profile then
		profile.stats.cluesTotal = (profile.stats.cluesTotal or 0) + n
		store:MarkDirty(player)
	end
end

function DataService.AddRescueStat(player, n)
	local profile = store:Get(player)
	if profile then
		profile.stats.rescues = (profile.stats.rescues or 0) + n
		store:MarkDirty(player)
	end
end

-- ===== Настройки и бинды =====
function DataService.ApplySettings(player, settings)
	local profile = store:Get(player)
	if not profile or type(settings) ~= "table" then
		return
	end
	for k, v in pairs(settings) do
		if profile.settings[k] ~= nil then
			profile.settings[k] = v
		end
	end
	store:MarkDirty(player)
end

function DataService.ApplyBinding(player, actionId, keyCodeName)
	local profile = store:Get(player)
	if not profile then
		return false
	end
	if not Bindings.ById[actionId] then
		return false
	end
	-- валидация имени клавиши
	local ok = pcall(function()
		local _ = Enum.KeyCode[keyCodeName]
	end)
	if not ok or Enum.KeyCode[keyCodeName] == nil then
		return false
	end
	profile.bindings[actionId] = keyCodeName
	store:MarkDirty(player)
	return true
end

-- ===== Рассылка профиля клиенту =====
function DataService.BroadcastProfile(player)
	local profile = store:Get(player)
	if not profile then
		return
	end
	local remote = ctx.remotes and ctx.remotes.ProfileUpdate
	if remote and player.Parent then
		remote:FireClient(player, {
			currency = profile.currency,
			tokens = profile.tokens,
			ownedClasses = profile.ownedClasses,
			equippedClass = profile.equippedClass,
			ownedCosmetics = profile.ownedCosmetics,
			equippedFlashlight = profile.equippedFlashlight,
			lobbyDecor = profile.lobbyDecor,
			settings = profile.settings,
			bindings = profile.bindings,
			stats = {
				matches = profile.stats.matches,
				cluesTotal = profile.stats.cluesTotal,
				rescues = profile.stats.rescues,
				endingsSeen = profile.stats.endingsSeen,
				matchesSinceToken = profile.stats.matchesSinceToken,
			},
		})
	end
end

function DataService.BroadcastProfileToAll()
	for _, player in ipairs(Players:GetPlayers()) do
		DataService.BroadcastProfile(player)
	end
end

return DataService
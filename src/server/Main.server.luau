--[[
	Main.server.luau
	Точка входа сервера «Чёрного бора»:
	- создаёт Remotes и валидирует все входящие события (типы, rate-limit, pcall);
	- строит мир и лобби;
	- инициализирует сервисы в порядке зависимостей;
	- соединяет remote'ы с обработчиками;
	- ведёт реестр ProximityPrompt'ов (для переназначения клавиши взаимодействия);
	- включает StreamingEnabled.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Protocol = require(Shared:WaitForChild("Net"):WaitForChild("Protocol"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local RateLimiter = require(Shared:WaitForChild("Util"):WaitForChild("RateLimiter"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

-- ===================== Контекст =====================
local ctx = {
	remotes = {},
	signals = {},
	services = {},
	match = nil,
	world = nil,
	rng = Random.new(),
}

ctx.remotes = Remotes.ServerCreateAll()

-- ===================== Валидация и rate-limit =====================
local limiters = {} -- [player] = { [remoteName] = RateLimiter }

local function getLimiter(player, name)
	limiters[player] = limiters[player] or {}
	local bucket = limiters[player][name]
	if not bucket then
		local def = Protocol.ClientToServer[name]
		local r = (def and def.rate) or { capacity = 5, refill = 1 }
		bucket = RateLimiter.new(r.capacity, r.refill)
		limiters[player][name] = bucket
	end
	return bucket
end

function ctx.bindRemote(name, handler)
	local remote = ctx.remotes[name]
	local def = Protocol.ClientToServer[name]
	if not remote then
		Log.Error("net.setup", "Missing remote %s", name)
		return
	end
	remote.OnServerEvent:Connect(function(player, ...)
		if not player or not player.Parent then
			return
		end
		local args = { ... }
		if def and def.validate then
			local ok, err = pcall(def.validate, args)
			if not ok or not err then
				Log.Warn("net.bad", "Invalid payload %s from %s", name, player.Name)
				return
			end
		end
		local limiter = getLimiter(player, name)
		if not limiter.Try() then
			return -- флуд: молча игнорируем
		end
		local callOk, callErr = pcall(handler, player, table.unpack(args))
		if not callOk then
			Log.Error("net.handler", "Handler %s failed for %s: %s", name, player.Name, tostring(callErr))
		end
	end)
end

-- ===================== Реестр промптов (переназначение клавиши) =====================
local promptRegistry = {}

function ctx.RegisterPrompt(prompt)
	table.insert(promptRegistry, prompt)
end

local function updateInteractPromptKey(keyCode)
	local updated = 0
	for i = #promptRegistry, 1, -1 do
		local prompt = promptRegistry[i]
		if prompt and prompt.Parent then
			prompt.KeyboardKeyCode = keyCode
			updated += 1
		else
			table.remove(promptRegistry, i)
		end
	end
	return updated
end

-- ===================== StreamingEnabled =====================
local okStream, errStream = pcall(function()
	workspace.StreamingEnabled = true
	workspace.StreamingTargetRadius = 320
end)
if not okStream then
	Log.Warn("world.streaming", "StreamingEnabled failed: %s", tostring(errStream))
end

-- ===================== Построение мира =====================
local MapService = require(script.Parent.Services.MapService)
MapService.Init(ctx)
ctx.world = MapService.BuildWorld()
MapService.StartRuntime(ctx)

-- ===================== Сервисы =====================
local order = {
	"DataService",
	"ChannelService",
	"ThreatService",
	"QuestService",
	"ItemService",
	"TowerService",
	"RescueService",
	"MonsterService",
	"EventService",
	"SignalService",
	"KeeperService",
	"EndingService",
	"ShopService",
	"AbilityService",
	"LobbyService",
	"MatchService",
}

for _, moduleName in ipairs(order) do
	local module = require(script.Parent.Services:WaitForChild(moduleName))
	module.Init(ctx)
end

local DataService = ctx.services.Data
local LobbyService = ctx.services.Lobby
local MatchService = ctx.services.Match
local ShopService = ctx.services.Shop
local ItemService = ctx.services.Item
local SignalService = ctx.services.Signal
local AbilityService = ctx.services.Ability
local EndingService = ctx.services.Ending

MatchService.EnsureLobbyState()

-- стойки классов в лобби
LobbyService.SetupStands()

-- ===================== Remote handlers =====================
ctx.bindRemote("SetReady", function(player, ready)
	LobbyService.OnSetReady(player, ready)
end)

ctx.bindRemote("JoinRoom", function(player, roomId)
	MatchService.JoinRoom(player, roomId)
end)

ctx.bindRemote("SelectClass", function(player, classId)
	LobbyService.OnSelectClass(player, classId)
end)

ctx.bindRemote("BuyItem", function(player, category, itemId)
	ShopService.BuyItem(player, category, itemId)
end)

ctx.bindRemote("RequestRobuxPurchase", function(player, productKey)
	ShopService.RequestRobuxPurchase(player, productKey)
end)

ctx.bindRemote("FlashlightToggle", function(player, wantOn)
	ItemService.OnFlashlightToggle(player, wantOn)
end)

ctx.bindRemote("UseMedkit", function(player)
	ItemService.OnUseMedkit(player)
end)

ctx.bindRemote("SendSignal", function(player, signalId)
	SignalService.SendSignal(player, signalId)
end)

ctx.bindRemote("ActivateAbility", function(player, abilityId)
	AbilityService.Handle(player, abilityId)
end)

ctx.bindRemote("UpdateSettings", function(player, settings)
	DataService.ApplySettings(player, settings)
end)

ctx.bindRemote("UpdateBinding", function(player, actionId, keyCodeName)
	local applied = DataService.ApplyBinding(player, actionId, keyCodeName)
	if applied and actionId == "interact" then
		local keyCode = Enum.KeyCode[keyCodeName]
		if keyCode then
			updateInteractPromptKey(keyCode)
		end
	end
end)

ctx.bindRemote("BoardCar", function(player)
	local car = ctx.world.interact.car
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (car and hrp) then
		return
	end
	if (hrp.Position - car.pos).Magnitude > 16 then
		MatchService.BroadcastToast(player, "Машина далеко.", "error")
		return
	end
	EndingService.OnBoardCar(player)
end)

-- ===================== Игроки =====================
local function initPlayer(player)
	task.spawn(function()
		DataService.LoadPlayer(player)
		LobbyService.OnPlayerAdded(player)
		-- сообщить текущее состояние матча (если идёт)
		MatchService.BroadcastState(ctx.match and ctx.match.timeLeft or 0)
	end)
end

Players.PlayerAdded:Connect(initPlayer)

Players.PlayerRemoving:Connect(function(player)
	DataService.OnPlayerRemoving(player)
	LobbyService.OnPlayerRemoving(player)
	MatchService.OnPlayerRemoving(player)
	limiters[player] = nil
end)

-- уже подключившиеся (Studio: play solo до инициализации скрипта)
for _, player in ipairs(Players:GetPlayers()) do
	initPlayer(player)
end

-- ===================== Лобби-цикл =====================
task.spawn(function()
	local last = os.clock()
	while true do
		task.wait(0.5)
		local t = os.clock()
		local dt = t - last
		last = t
		local state = MatchService.GetState()
		if state == "Lobby" or state == "Results" then
			local ok, err = pcall(LobbyService.Update, dt)
			if not ok then
				Log.Error("lobby.loop", "Lobby update error: %s", tostring(err))
			end
		end
	end
end)

Log.Info("main.start", "BlackBor server initialized")
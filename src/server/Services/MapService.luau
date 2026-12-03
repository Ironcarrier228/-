--[[
	MapService.luau
	Сборка мира: земля (Roblox Terrain), лес, ориентиры, лобби, освещение,
	StreamingEnabled, цикл анимаций окружения и рандомизация маршрутов
	(поваленные деревья) при старте матча.

	Земля: Terrain FillBlock — дешёвая операция региона (без millions voxel writes),
	безопасна для телефонов. Холмы можно доработать в Studio при желании —
	код мира от этого не зависит (все ориентиры стоят на y=0).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local Props = require(script.Parent.Parent.Build.Props)
local Forest = require(script.Parent.Parent.Build.Forest)
local Landmarks = require(script.Parent.Parent.Build.Landmarks)
local LobbyBuild = require(script.Parent.Parent.Build.Lobby)

local MapService = {}

local ENVIRONMENT_SEED = 1337 -- окружение стабильно между матчами (карта узнаваема)
local updateErrorCount = 0

function MapService.Init(ctx)
	ctx.services.Map = MapService
end

function MapService.BuildWorld()
	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "BlackBorWorld"

	local mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	mapFolder.Parent = worldFolder

	local lobbyFolder = Instance.new("Folder")
	lobbyFolder.Name = "Lobby"
	lobbyFolder.Parent = worldFolder

	worldFolder.Parent = workspace

	-- Освещение: поздняя ночь, густой туман, холодная палитра.
	Lighting.TimeOfDay = 0
	Lighting.Ambient = Color3.fromRGB(12, 14, 20)
	Lighting.OutdoorAmbient = Color3.fromRGB(28, 32, 44)
	Lighting.Brightness = 1
	Lighting.FogStart = 28
	Lighting.FogEnd = 150
	Lighting.FogColor = Color3.fromRGB(13, 16, 21)
	Lighting.GlobalShadows = true

	-- Земля: единый слой травы через Terrain (дешёвый FillBlock).
	local ok, err = pcall(function()
		workspace.Terrain:FillBlock(
			CFrame.new(0, -2, 0),
			Vector3.new(World.MapSize, 4, World.MapSize),
			Enum.Material.Grass
		)
	end)
	if not ok then
		Log.Error("map.terrain", "Terrain FillBlock failed: %s", tostring(err))
	end

	-- Лес (детерминированный сид: карта одинакова между матчами,
	-- а рандомизируется СОДЕРЖИМОЕ: лут, события, блокеры троп).
	local envRng = Random.new(ENVIRONMENT_SEED)
	Forest.Populate(mapFolder, envRng, 360)
	Forest.BorderWalls(mapFolder, envRng)

	-- Ориентиры
	local world = Landmarks.BuildAll(mapFolder, envRng)
	world.model = mapFolder
	world.folder = worldFolder

	-- Лобби (pcall: один сбой пропа не должен съедать всю локацию)
	local okLobby, lobby = pcall(LobbyBuild.Build, lobbyFolder)
	if not okLobby then
		Log.Warn("map.lobby", "lobby build failed: %s", tostring(lobby))
		lobby = { updatables = {}, standPositions = {} }
	end
	world.lobby = lobby
	for _, fn in ipairs(lobby.updatables or {}) do
		table.insert(world.updatables, fn)
	end

	-- Служебные папки/точки
	local spawnsFolder = Instance.new("Folder")
	spawnsFolder.Name = "MatchSpawns"
	spawnsFolder.Parent = worldFolder

	-- Точка респауна в матче (включается только на время матча)
	local respawn = Instance.new("SpawnLocation")
	respawn.Name = "MatchRespawn"
	respawn.Size = Vector3.new(8, 1, 8)
	respawn.CFrame = CFrame.new(World.RespawnPoint)
	respawn.Neutral = true
	respawn.Duration = 0
	respawn.Enabled = false
	respawn.Anchored = true
	respawn.CanCollide = false
	respawn.Transparency = 1
	respawn.Parent = spawnsFolder
	world.respawnSpawn = respawn

	local matchSpawn = Instance.new("SpawnLocation")
	matchSpawn.Name = "MatchStart"
	matchSpawn.Size = Vector3.new(8, 1, 8)
	matchSpawn.CFrame = CFrame.new(World.MatchSpawn)
	matchSpawn.Neutral = true
	matchSpawn.Duration = 0
	matchSpawn.Enabled = false
	matchSpawn.Anchored = true
	matchSpawn.CanCollide = false
	matchSpawn.Transparency = 1
	matchSpawn.Parent = spawnsFolder
	world.matchSpawn = matchSpawn

	return world
end

-- Покадровый цикл лёгких анимаций (огонь, лампа, пилы, маяки).
function MapService.StartRuntime(ctx)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if not ctx.world then
			return
		end
		for _, fn in ipairs(ctx.world.updatables) do
			local ok, err = pcall(fn, dt, elapsed)
			if not ok then
				updateErrorCount += 1
				if updateErrorCount < 6 then
					Log.Error("map.update", "Updatable error: %s", tostring(err))
				end
			end
		end
	end)
end

-- Рандомизация безопасных маршрутов: 1–2 поваленных дерева на перекрёстках.
-- Обход всегда возможен (дерево перекрывает часть тропы, не всю).
function MapService.ApplyMatchRandomization(ctx)
	local rng = ctx.rng
	local count = rng:NextInteger(1, 2)
	local spots = World.FallTreeSpots
	local chosen = {}
	for _ = 1, count do
		if #spots == 0 then
			break
		end
		local idx = rng:NextInteger(1, #spots)
		local pos = table.remove(spots, idx)
		local part = Props.FallenTree(ctx.world.model, pos, rng:NextNumber() * math.pi * 2)
		part.Name = "MatchBlockage"
		table.insert(chosen, { pos = pos, model = part })
	end
	ctx.match.blockages = chosen
	-- возвращаем список обратно (на следующий матч он будет заново)
	for _, c in ipairs(chosen) do
		table.insert(spots, c.pos)
	end
	return chosen
end

-- Убрать динамические объекты матча (поваленные деревья и пр.).
function MapService.ClearMatchDynamic(ctx)
	if ctx.match and ctx.match.blockages then
		for _, b in ipairs(ctx.match.blockages) do
			if b.model then
				b.model:Destroy()
			end
		end
		ctx.match.blockages = {}
	end
end

-- Ретранслятор болота открывает короткий путь: убрать блокировку на маршруте к бункеру.
function MapService.OpenShortcut(ctx)
	if not (ctx.match and ctx.match.blockages) then
		return
	end
	for _, b in ipairs(ctx.match.blockages) do
		-- блокировки на западном подходе (к болоту/бункеру)
		if b.pos.X < -100 and b.model then
			b.model:Destroy()
			b.model = nil
			ctx.match.flags.openedShortcut = true
			return
		end
	end
end

return MapService
--[[
	ThreatService.luau
	«Лес запоминает поведение игроков» — ядро системы угрозы.

	Источники угрозы:
	- шум (бег, взаимодействия, вышки, сирена) — события ReportNoise;
	- свет фонарей — постоянная ReportLight для игроков с включённым светом;
	- протоптанные тропы — сетка ячеек, где часто ходит команда;
	- разделение команды — игроки далеко друг от друга;
	- запуск вышек — разовые бонусы;
	- время матча — медленный рост фона угрозы к концу.

	Монстр использует уровень угрозы и «интерес» к конкретным игрокам,
	чтобы реагировать на действия команды, а не появляться случайно.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local World = require(Shared:WaitForChild("World"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))

local ThreatService = {}

local ctx = nil
local threat = Config.Threat.StartValue
local trailGrid = {} -- [cellKey] = 0..100
local lightInterest = {} -- [player] = 0..100
local lastNoise = nil -- {pos, loudness, t}
local separationTimer = 0
local isolatedPlayers = {} -- [player] = true (далеко от команды)

local CELL = World.TrailGrid.CellSize
local GRID_N = math.floor(World.MapSize / CELL)

local function cellKey(pos)
	local cx = math.floor((pos.X + World.HalfSize) / CELL)
	local cz = math.floor((pos.Z + World.HalfSize) / CELL)
	cx = MathUtil.Clamp(cx, 0, GRID_N - 1)
	cz = MathUtil.Clamp(cz, 0, GRID_N - 1)
	return cx * 1000 + cz
end

function ThreatService.Init(context)
	ctx = context
	ctx.services.Threat = ThreatService
	ctx.signals.ThreatChanged = Signal.new()
	ctx.signals.Noise = Signal.new()
end

function ThreatService.StartMatch()
	threat = Config.Threat.StartValue
	trailGrid = {}
	lightInterest = {}
	isolatedPlayers = {}
	lastNoise = nil
end

function ThreatService.Get()
	return threat
end

function ThreatService.Add(amount)
	threat = MathUtil.Clamp(threat + amount, 0, Config.Threat.Max)
	ctx.signals.ThreatChanged:Fire(threat)
end

-- Событие шума: pos — позиция, loudness — «громкость» (0..1), source — игрок?
function ThreatService.ReportNoise(pos, loudness, source)
	loudness = MathUtil.Clamp(loudness or 0.5, 0, 1)
	lastNoise = { pos = pos, loudness = loudness, t = os.clock(), source = source }
	local t = Config.Threat.NoisePerEvent
	local amount = t.Min + (t.Max - t.Min) * loudness
	ThreatService.Add(amount)
	ctx.signals.Noise:Fire(pos, loudness, source)
end

-- Постоянный свет фонаря игрока (вызывается раз в секунду).
function ThreatService.ReportLight(player, dt)
	if not ctx.match then
		return
	end
	local ps = ctx.match.players[player]
	if ps and ps.flashlightOn then
		lightInterest[player] = MathUtil.Clamp((lightInterest[player] or 0) + Config.Threat.LightPerSec * dt * 10, 0, 100)
	end
end

-- Следы на тропе (вызывается раз в ~0.5с для движущихся игроков).
function ThreatService.ReportTrail(player, pos, moveState)
	if not ctx.match then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	-- «Тихий» пригнувшимся почти не оставляет следов
	local mult = 1
	if moveState == "sprint" then
		mult = 1.8
	elseif moveState == "crouch" then
		mult = 0.15
		local classDef = ps.classDef
		if classDef and classDef.modifiers and classDef.modifiers.crouchNoiseMultiplier then
			mult = classDef.modifiers.crouchNoiseMultiplier
		end
	end
	local key = cellKey(pos)
	trailGrid[key] = MathUtil.Clamp((trailGrid[key] or 0) + Config.Threat.TrailPerPlayerStep * 20 * mult, 0, 100)
end

-- Сервер сам определяет состояние движения игрока по Humanoid (WalkSpeed/MoveDirection),
-- поэтому шум нельзя подделать клиентским remote'ом.
local noiseTimers = {} -- [player] = время до следующего шумового события

function ThreatService.ScanPlayers(dt)
	if not ctx.match or ctx.match.state ~= "Running" then
		return
	end
	for player, ps in pairs(ctx.match.players) do
		if not player.Parent or ps.downed then
			noiseTimers[player] = nil
		else
			local char = player.Character
			local hum = char and char:FindFirstChild("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hum.MoveDirection.Magnitude > 0.1 then
				local speed = hum.WalkSpeed
				local moveState = "walk"
				if speed >= Config.Movement.SprintSpeed - 1 then
					moveState = "sprint"
				elseif speed <= Config.Movement.CrouchSpeed + 1 then
					moveState = "crouch"
				end

				ThreatService.ReportTrail(player, hrp.Position, moveState)

				-- ability «Тихого» (holdBreath) глушит шум
				if ps.noiseHoldUntil and os.clock() < ps.noiseHoldUntil then
					noiseTimers[player] = nil
				else
					noiseTimers[player] = noiseTimers[player] or 0
					noiseTimers[player] -= dt
					if noiseTimers[player] <= 0 then
						local interval = moveState == "sprint" and 1.2 or (moveState == "crouch" and 6 or 2.4)
						noiseTimers[player] = interval
						local loudKey = if moveState == "sprint" then "Sprint" elseif moveState == "crouch" then "Crouch" else "Walk"
						local baseLoud = Config.Movement.Noise[loudKey]
						local mult = 1
						if ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.noiseMultiplier then
							mult = ps.classDef.modifiers.noiseMultiplier
						end
						ThreatService.ReportNoise(hrp.Position, baseLoud / 34 * mult, player)
					end
				end
			else
				noiseTimers[player] = nil
			end
		end
	end
end

-- Разделение команды: кто далеко от всех — «изолирован», угроза растёт.
local function updateSeparation(dt)
	separationTimer += dt
	if separationTimer < 1 then
		return
	end
	separationTimer = 0
	if not ctx.match then
		return
	end
	local alive = {}
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and not ps.downed then
			alive[#alive + 1] = player
		end
	end
	table.clear(isolatedPlayers)
	if #alive < 2 then
		return
	end
	for _, player in ipairs(alive) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp then
			local nearest = math.huge
			for _, other in ipairs(alive) do
				if other ~= player then
					local ochar = other.Character
					local ohrp = ochar and ochar:FindFirstChild("HumanoidRootPart")
					if ohrp then
						nearest = math.min(nearest, MathUtil.Dist2D(hrp.Position, ohrp.Position))
					end
				end
			end
			if nearest > 110 then
				isolatedPlayers[player] = true
			end
		end
	end
	local isolatedCount = 0
	for _ in pairs(isolatedPlayers) do
		isolatedCount += 1
	end
	if isolatedCount > 0 then
		ThreatService.Add(Config.Threat.SeparationPerSec * isolatedCount)
	end
end

-- Главный тик (вызывается из MonsterService heartbeat или MatchService).
function ThreatService.Update(dt)
	if not ctx.match or ctx.match.state ~= "Running" then
		return
	end
	-- пассивный спад
	threat = MathUtil.Clamp(threat - Config.Threat.DecayPerSec * dt, 0, Config.Threat.Max)
	-- рост фона со временем матча
	threat = MathUtil.Clamp(
		threat + Config.Threat.LateMatchRampPerMin * (dt / 60),
		0,
		Config.Threat.Max
	)
	-- свет
	for player, ps in pairs(ctx.match.players) do
		if player.Parent then
			ThreatService.ReportLight(player, dt)
			-- интерес угасает, если свет выключен
			if not ps.flashlightOn then
				lightInterest[player] = MathUtil.Clamp((lightInterest[player] or 0) - 2 * dt, 0, 100)
			end
		end
	end
	-- тропы медленно затухают
	local decay = 0.35 * dt
	for key, v in pairs(trailGrid) do
		local nv = v - decay
		if nv <= 0 then
			trailGrid[key] = nil
		else
			trailGrid[key] = nv
		end
	end
	updateSeparation(dt)
end

-- «Интерес» монстра к игроку: близость + свет + изоляция + свежие следы рядом.
function ThreatService.GetPlayerInterest(player)
	if not (ctx.match and player.Character) then
		return -1
	end
	local hrp = player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return -1
	end
	local ps = ctx.match.players[player]
	local score = 0
	-- близость к монстру
	if ctx.services.Monster and ctx.services.Monster.GetRootPosition then
		local mpos = ctx.services.Monster.GetRootPosition()
		if mpos then
			local d = MathUtil.Dist2D(mpos, hrp.Position)
			score += MathUtil.Clamp(1 - d / 220, 0, 1) * 40
		end
	end
	score += (lightInterest[player] or 0) * 0.35
	if isolatedPlayers[player] then
		score += 18
	end
	-- свежие следы рядом с игроком (лес «помнит», где ходили)
	local key = cellKey(hrp.Position)
	score += (trailGrid[key] or 0) * 0.2
	-- поверженный игрок — лёгкая цель (монстр не «добивает», но замечает)
	if ps and ps.downed then
		score += 10
	end
	return score
end

-- Горячие точки троп для патруля монстра: список позиций с максимальными следами.
function ThreatService.GetTrailHotspots(count)
	count = count or 3
	local list = {}
	for key, v in pairs(trailGrid) do
		if v > 12 then
			list[#list + 1] = { key = key, value = v }
		end
	end
	table.sort(list, function(a, b)
		return a.value > b.value
	end)
	local out = {}
	for i = 1, math.min(count, #list) do
		local cx = math.floor(list[i].key / 1000)
		local cz = list[i].key % 1000
		out[i] = Vector3.new(
			cx * CELL - World.HalfSize + CELL / 2,
			0,
			cz * CELL - World.HalfSize + CELL / 2
		)
	end
	return out
end

-- Свежайший шум (для решения монстра о расследовании).
function ThreatService.GetLastNoise(maxAge)
	if not lastNoise then
		return nil
	end
	if os.clock() - lastNoise.t > (maxAge or 12) then
		return nil
	end
	return lastNoise
end

function ThreatService.IsIsolated(player)
	return isolatedPlayers[player] == true
end

return ThreatService
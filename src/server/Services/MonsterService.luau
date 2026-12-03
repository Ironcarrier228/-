--[[
	MonsterService.luau
	Монстр «Бор»: состояния поведения и реакция на действия команды.

	Состояния:
	Dormant   — матч только начался, монстр скрыт (нагнетание);
	Lurk      — наблюдение издалека (силуэты, редкие события);
	Patrol    — обход самых протоптанных троп (лес запоминает!);
	Investigate — поиск по шуму/свету;
	Chase     — преследование самой «интересной» цели;
	Attack    — замах и падение игрока (не убийство!);
	Lost      — потеря цели, блуждание;
	Retreat   — временный отход, чтобы команда могла продолжить.

	Монстр реагирует на: шум (бег/взаимодействия), свет фонарей,
	протоптанные тропы, разделение команды и запуск вышек.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local World = require(Shared:WaitForChild("World"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))
local MonsterBuild = require(script.Parent.Parent.Build.Monster)

local MonsterService = {}

local ctx = nil
local rig = nil
local st = nil -- внутреннее состояние

local SPEEDS = {
	Patrol = Config.Monster.PatrolSpeed,
	Investigate = Config.Monster.InvestigateSpeed,
	Chase = Config.Monster.ChaseSpeed,
	Retreat = Config.Monster.RetreatSpeed,
}

local function now()
	return os.clock()
end

function MonsterService.Init(context)
	ctx = context
	ctx.services.Monster = MonsterService

	-- подписка на шум: лес «слышит» события
	ctx.signals.Noise:Connect(function(pos, loudness, source)
		if not st or st.mode == "Dormant" or st.mode == "Retreat" then
			return
		end
		if not (ctx.match and ctx.match.state == "Running") then
			return
		end
		local dist = MathUtil.Dist2D(st.pos, pos)
		local awareness = Config.Monster.AwarenessRadius * (0.35 + loudness * 0.65)
		if dist < awareness then
			if st.mode == "Chase" then
				-- во время погони шум лишь обновляет цель
				return
			end
			MonsterService.Investigate(pos)
		end
	end)
end

function MonsterService.StartMatch()
	MonsterService.StopMatch()

	-- появление на самом дальнем от игроков краю карты:
	-- максимизируем минимальную дистанцию до всех игроков
	local spawnPos = World.MonsterSpawnCandidates[1]
	local farthest, farthestMin = World.MonsterSpawnCandidates[1], -1
	for _, cand in ipairs(World.MonsterSpawnCandidates) do
		local minD = math.huge
		for player in pairs(ctx.match.players) do
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				minD = math.min(minD, MathUtil.Dist2D(cand, hrp.Position))
			end
		end
		if minD > farthestMin then
			farthestMin, farthest = minD, cand
		end
	end
	spawnPos = farthest

	rig = MonsterBuild.Build(workspace)
	rig.model.Parent = workspace
	st = {
		pos = spawnPos + Vector3.new(0, 0, 0),
		yaw = 0,
		mode = "Dormant",
		modeUntil = now() + 32, -- первые секунды — тишина
		target = nil,
		path = nil,
		pathIndex = 0,
		pathAt = 0,
		lastAttack = 0,
		loseTimer = 0,
		waypoint = nil,
		lookUntil = 0,
		proximityTimer = 0,
	}
	MonsterService.ApplyRig()

	-- собственный heartbeat: только пока матч идёт
	task.spawn(function()
		local lastTick = now()
		while ctx.match and ctx.match.state == "Running" and rig do
			task.wait()
			local t = now()
			local dt = math.min(t - lastTick, 0.2)
			lastTick = t
			local ok, err = pcall(MonsterService.Update, dt)
			if not ok then
				Log.Error("monster.update", "Update error: %s", tostring(err))
			end
		end
	end)
end

function MonsterService.StopMatch()
	if rig then
		MonsterBuild.Remove(rig)
		rig = nil
	end
	st = nil
end

function MonsterService.ApplyRig()
	if rig and st then
		rig.Apply(CFrame.new(st.pos) * CFrame.Angles(0, st.yaw, 0), 0)
	end
end

function MonsterService.GetRootPosition()
	return st and st.pos or nil
end

function MonsterService.GetMode()
	return st and st.mode or "none"
end

-- ===== Выбор цели =====
local function getLivingPlayers()
	local list = {}
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and not ps.downed and player.Character then
			local hum = player.Character:FindFirstChild("Humanoid")
			if hum and hum.Health > 0 then
				list[#list + 1] = player
			end
		end
	end
	return list
end

local function pickTarget()
	local best, bestScore = nil, 0
	for _, player in ipairs(getLivingPlayers()) do
		local score = ctx.services.Threat.GetPlayerInterest(player)
		if score > bestScore then
			best, bestScore = player, score
		end
	end
	return best, bestScore
end

-- ===== Движение =====
local function groundY(pos)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Blacklist
	params.FilterDescendantsInstances = { rig and rig.model or workspace }
	local origin = pos + Vector3.new(0, 12, 0)
	local result = workspace:Raycast(origin, Vector3.new(0, -40, 0), params)
	if result then
		return result.Position.Y
	end
	return 0
end

local function clampToBounds(pos)
	local half = World.HalfSize - 6
	return Vector3.new(
		MathUtil.Clamp(pos.X, -half, half),
		pos.Y,
		MathUtil.Clamp(pos.Z, -half, half)
	)
end

-- Прямое движение с обходом препятствий (для близких дистанций).
local function moveDirect(dt, speed, targetPos)
	if not st then
		return
	end
	local toTarget = targetPos - st.pos
	toTarget = Vector3.new(toTarget.X, 0, toTarget.Z)
	if toTarget.Magnitude < 0.5 then
		return
	end
	local dir = toTarget.Unit

	-- проверка препятствия впереди
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Blacklist
	params.FilterDescendantsInstances = { rig and rig.model or workspace }
	local hit = workspace:Raycast(st.pos + Vector3.new(0, 2, 0), dir * 3.5, params)
	if hit then
		-- боковой обход
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local hit2 = workspace:Raycast(st.pos + Vector3.new(0, 2, 0), side * 3, params)
		if not hit2 then
			dir = side
		else
			dir = -side
		end
	end

	st.yaw = math.atan2(dir.X, dir.Z) -- модель смотрит по локальному +Z
	st.pos = clampToBounds(st.pos + dir * speed * dt)
	st.pos = Vector3.new(st.pos.X, groundY(st.pos), st.pos.Z)
end

-- Путь через PathfindingService (длинные дистанции, обход деревьев).
local function moveAlongPath(dt, speed)
	if not st or not st.path then
		return false
	end
	local waypoints = st.path:GetWaypoints()
	if st.pathIndex > #waypoints then
		st.path = nil
		return false
	end
	local wp = waypoints[st.pathIndex]
	local wpPos = wp.Position
	local dist = MathUtil.Dist2D(st.pos, wpPos)
	if dist < 3 then
		st.pathIndex += 1
		if st.pathIndex > #waypoints then
			st.path = nil
			return false
		end
		return true
	end
	moveDirect(dt, speed, wpPos)
	return true
end

local function computePathTo(targetPos)
	local ok, path = pcall(function()
		return PathfindingService:CreatePath({
			AgentRadius = 2,
			AgentHeight = math.min(Config.Monster.HeightScale * 5.6 + 1, 9.5),
			AgentCanWalk = true,
			AgentMaxSlope = 45,
			AgentMaxStride = 6,
			AgentMaxSpeed = 22,
		})
	end)
	if not ok or not path then
		return false
	end
	local ok2 = pcall(function()
		path:ComputeAsync(st.pos + Vector3.new(0, 2, 0), targetPos + Vector3.new(0, 1, 0))
	end)
	if not ok2 then
		return false
	end
	if path.Status ~= Enum.PathStatus.Success then
		return false
	end
	st.path = path
	st.pathIndex = 2 -- первая точка — текущая позиция
	st.pathAt = now()
	return true
end

local function travel(dt, speed, targetPos, usePath)
	if not st then
		return
	end
	local dist = MathUtil.Dist2D(st.pos, targetPos)
	if usePath and dist > 35 and (not st.path or now() - st.pathAt > 3) then
		computePathTo(targetPos)
	end
	if st.path and moveAlongPath(dt, speed) then
		return
	end
	-- без пути: прямое движение
	moveDirect(dt, speed, targetPos)
end

-- ===== Машина состояний =====
function MonsterService.Update(dt)
	if not st or not rig then
		return
	end
	local t = now()
	local threat = ctx.services.Threat.Get()

	-- выбор/потеря цели в погоне
	if st.mode == "Chase" then
		local targetAlive = st.target and st.target.Parent and not ctx.match.players[st.target].downed
		if not targetAlive then
			st.target = nil
			st.mode = "Patrol"
			st.modeUntil = t + 4
		else
			local thrp = st.target.Character and st.target.Character:FindFirstChild("HumanoidRootPart")
			if thrp then
				local dist = MathUtil.Dist2D(st.pos, thrp.Position)
				-- «чувствует» цель: близость, свет, шум
				local ps = ctx.match.players[st.target]
				local senses = dist < 45 or (ps and ps.flashlightOn and dist < 110)
				if senses then
					st.loseTimer = 0
				else
					st.loseTimer += dt
				end
				if st.loseTimer > Config.Monster.LoseTargetSeconds then
					st.mode = "Lost"
					st.modeUntil = t + 8
					st.lastSeen = thrp.Position
					st.path = nil
				elseif dist < Config.Monster.AttackRange and t - st.lastAttack > Config.Monster.AttackCooldown then
					st.mode = "Attack"
					st.modeUntil = t + Config.Monster.AttackWindup
					st.attackTarget = st.target
				else
					travel(dt, SPEEDS.Chase, thrp.Position, true)
				end
			else
				st.target = nil
				st.mode = "Patrol"
			end
		end
	end

	if st.mode == "Attack" then
		local target = st.attackTarget
		local thrp = target and target.Character and target.Character:FindFirstChild("HumanoidRootPart")
		if thrp then
			local dist = MathUtil.Dist2D(st.pos, thrp.Position)
			-- доворот к цели во время замаха
			local dir = thrp.Position - st.pos
			st.yaw = math.atan2(dir.X, dir.Z)
			if t >= st.modeUntil then
				-- удар
				if dist < Config.Monster.AttackRange * 1.4 then
					-- сначала снимаем HP, обморок только когда HP кончился
					local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
					local alive = hum and hum.Health > 0
					if alive then
						hum.Health = hum.Health - (Config.Monster.AttackDamage or 34)
						alive = hum.Health > 0
					end
					if not alive then
						ctx.services.Rescue.DownPlayer(target, "monster")
						ctx.services.Threat.Add(-Config.Monster.RetreatThreatReward)
					end
				end
				st.lastAttack = t
				st.target = nil
				st.attackTarget = nil
				st.mode = "Retreat"
				st.modeUntil = t + Config.Monster.RetreatSeconds
				st.path = nil
			end
		else
			st.mode = "Patrol"
		end
	end

	if st.mode == "Lost" then
		if t >= st.modeUntil then
			st.mode = "Patrol"
			st.modeUntil = t + 10
		elseif st.lastSeen then
			travel(dt, SPEEDS.Patrol, st.lastSeen, false)
		end
	end

	if st.mode == "Retreat" then
		-- уходит к самому дальнему краю
		if not st.retreatPos then
			local farthest, minD = World.MonsterSpawnCandidates[1], -1
			for _, cand in ipairs(World.MonsterSpawnCandidates) do
				local md = math.huge
				for _, player in ipairs(getLivingPlayers()) do
					local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if hrp then
						md = math.min(md, MathUtil.Dist2D(cand, hrp.Position))
					end
				end
				if md > minD then
					minD, farthest = md, cand
				end
			end
			st.retreatPos = farthest
		end
		travel(dt, SPEEDS.Retreat, st.retreatPos, true)
		if t >= st.modeUntil or MathUtil.Dist2D(st.pos, st.retreatPos) < 12 then
			st.retreatPos = nil
			st.mode = threat >= Config.Threat.WakeThreshold and "Patrol" or "Lurk"
			st.modeUntil = t + 6
		end
	end

	if st.mode == "Dormant" then
		if t >= st.modeUntil or threat >= Config.Threat.WakeThreshold * 0.7 then
			st.mode = "Lurk"
			st.modeUntil = t + 10
		end
	end

	if st.mode == "Lurk" then
		-- стоит и слушает; при угрозе — патрулирует
		if t >= st.modeUntil then
			if threat >= Config.Threat.WakeThreshold then
				st.mode = "Patrol"
				st.modeUntil = t + 20
			else
				st.modeUntil = t + 10
			end
		end
	end

	if st.mode == "Patrol" then
		-- решение: охотиться или искать
		if threat >= Config.Threat.HuntThreshold then
			local target, score = pickTarget()
			if target and score > 25 then
				st.target = target
				st.mode = "Chase"
				st.loseTimer = 0
				st.path = nil
			end
		end
		if st.mode == "Patrol" then
			if not st.waypoint or MathUtil.Dist2D(st.pos, st.waypoint) < 8 or t > st.modeUntil then
				st.waypoint = MonsterService.PickPatrolWaypoint()
				st.path = nil
				st.modeUntil = t + 45
			end
			travel(dt, SPEEDS.Patrol, st.waypoint, true)
			-- свежий шум рядом — свернуть
			local noise = ctx.services.Threat.GetLastNoise(8)
			if noise and MathUtil.Dist2D(st.pos, noise.pos) < 90 then
				MonsterService.Investigate(noise.pos)
			end
		end
	end

	if st.mode == "Investigate" then
		if not st.investigatePos then
			st.mode = "Patrol"
		else
			local dist = MathUtil.Dist2D(st.pos, st.investigatePos)
			if dist < 6 then
				-- осмотрелся
				if t >= st.lookUntil then
					st.investigatePos = nil
					st.mode = "Patrol"
					st.modeUntil = t + 8
				else
					st.yaw += dt * 1.4 -- медленный поворот на месте
				end
			else
				travel(dt, SPEEDS.Investigate, st.investigatePos, true)
			end
		end
	end

	-- анимация и позиция rig
	local speed = SPEEDS[st.mode] or SPEEDS.Patrol
	if st.mode == "Chase" then
		speed = SPEEDS.Chase
	elseif st.mode == "Attack" then
		speed = 0
	end
	rig.Update(dt, speed, st.mode == "Attack")
	MonsterService.ApplyRig()

	-- broadcast близости (раз в секунду)
	st.proximityTimer -= dt
	if st.proximityTimer <= 0 then
		st.proximityTimer = 1
		MonsterService.BroadcastProximity()
	end
end

function MonsterService.PickPatrolWaypoint()
	local rng = ctx.rng
	-- 50% — горячие точки троп (лес запоминает), 50% — случайный маршрут
	if rng:NextNumber() < 0.5 then
		local hotspots = ctx.services.Threat.GetTrailHotspots(3)
		if #hotspots > 0 then
			return hotspots[rng:NextInteger(1, #hotspots)] + Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-6, 6))
		end
	end
	local route = World.PatrolRoutes[rng:NextInteger(1, #World.PatrolRoutes)]
	local wp = route[rng:NextInteger(1, #route)]
	return wp + Vector3.new(rng:NextNumber(-10, 10), 0, rng:NextNumber(-10, 10))
end

-- ===== Публичные хуки =====
function MonsterService.Investigate(pos)
	if not st or st.mode == "Dormant" or st.mode == "Retreat" or st.mode == "Attack" then
		return
	end
	st.investigatePos = pos
	st.lookUntil = now() + 4
	st.path = nil
	if st.mode ~= "Chase" then
		st.mode = "Investigate"
	end
end

-- Вышка/сирена приманили монстра.
function MonsterService.LureTo(pos)
	if pos then
		MonsterService.Investigate(pos)
	end
end

function MonsterService.BroadcastProximity()
	if not st then
		return
	end
	local nearestDist = math.huge
	for _, player in ipairs(getLivingPlayers()) do
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			nearestDist = math.min(nearestDist, MathUtil.Dist2D(st.pos, hrp.Position))
		end
	end
	local tier = 0
	if nearestDist < 50 then
		tier = 3
	elseif nearestDist < 120 then
		tier = 2
	elseif nearestDist < 200 then
		tier = 1
	end
	local heartbeat = MathUtil.Clamp(1 - nearestDist / 170, 0, 1)
	for player in pairs(ctx.match.players) do
		local remote = ctx.remotes.MonsterProximity
		if remote and player.Parent then
			remote:FireClient(player, tier, heartbeat)
		end
	end
end

return MonsterService
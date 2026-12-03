-- Monster (ModuleScript, ServerScriptService.Main.Monster)
-- "The Stooped": tall (≈1.5× a player), hunched, long arms, pale dim eyes.
-- States: hidden → observe (distant silhouette) → search (goes to noise/light)
--         → chase → attack → lose (looks for you) → retreat (vanishes for a while).

local PathfindingService = game:GetService("PathfindingService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Audio = require(ReplicatedStorage.Shared:WaitForChild("Audio"))

local M = Config.Monster
local Monster = {}
Monster.__index = Monster

local HIDDEN_CF = CFrame.new(0, -300, 0)
local SKIN = Color3.fromRGB(38, 36, 34)
local HIP = 4.6 -- HipHeight; root centre stands HIP + 1 above the ground

local function weldPart(model, root, size, offset, color, material, shape)
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = root.CFrame * offset
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	local w = Instance.new("WeldConstraint")
	w.Part0 = root
	w.Part1 = p
	w.Parent = p
	return p
end

local function buildModel()
	local model = Instance.new("Model")
	model.Name = "Stooped"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.Anchored = true
	root.CFrame = HIDDEN_CF
	root.Parent = model
	-- legs (thin, long)
	for _, x in ipairs({ -0.55, 0.55 }) do
		weldPart(model, root, Vector3.new(0.5, 4.8, 0.5), CFrame.new(x, -3.1, 0), SKIN)
	end
	-- hunched torso leaning forward
	weldPart(model, root, Vector3.new(1.9, 3.6, 1.1), CFrame.new(0, 1.4, -0.5) * CFrame.Angles(math.rad(-28), 0, 0), SKIN)
	weldPart(model, root, Vector3.new(2.6, 0.7, 1), CFrame.new(0, 2.9, -1.3) * CFrame.Angles(math.rad(-28), 0, 0), SKIN)
	-- long arms hanging to the knees
	for _, x in ipairs({ -1.4, 1.4 }) do
		weldPart(model, root, Vector3.new(0.35, 6.2, 0.35), CFrame.new(x, -0.2, -1.6) * CFrame.Angles(math.rad(10), 0, math.rad(x > 0 and 6 or -6)), SKIN)
		for k = -1, 1 do
			weldPart(model, root, Vector3.new(0.12, 1.1, 0.12), CFrame.new(x * 1.08 + k * 0.12, -3.6, -2.1), SKIN)
		end
	end
	-- head pushed forward on a long neck
	weldPart(model, root, Vector3.new(0.35, 1.2, 0.35), CFrame.new(0, 3.3, -1.9) * CFrame.Angles(math.rad(-50), 0, 0), SKIN)
	local head = weldPart(model, root, Vector3.new(1.3, 1.6, 1.4), CFrame.new(0, 3.6, -2.6), SKIN, Enum.Material.Slate)
	head.Name = "Head"
	-- pale, dim eyes: no light source, partly transparent so they never act as a beacon
	for _, x in ipairs({ -0.3, 0.3 }) do
		local eye = weldPart(model, root, Vector3.new(0.22, 0.14, 0.05), CFrame.new(x, 3.75, -3.32), Color3.fromRGB(200, 208, 196), Enum.Material.Neon)
		eye.Name = "Eye"
		eye.Transparency = 0.55
	end
	local hum = Instance.new("Humanoid")
	hum.HipHeight = HIP
	hum.WalkSpeed = M.WalkSpeed
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.MaxSlopeAngle = 70
	hum.Parent = model
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	model.PrimaryPart = root
	model:SetAttribute("State", "hidden")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	return model, root, hum
end

-- hooks: members() -> list, threat (Threat), groundY(x,z), onAttack(player),
--        dropTrack(pos), elevatedSpot(pos) -> Vector3?, isSafe(pos) -> bool
function Monster.new(parent, hooks)
	local self = setmetatable({}, Monster)
	self.model, self.root, self.hum = buildModel()
	self.model.Parent = parent
	self.hooks = hooks
	self.state = "hidden"
	self.target = nil
	self.stateUntil = 0
	self.cooldownUntil = os.clock() + 90 -- quiet start
	self.nextObserve = os.clock() + 60
	self.chaseStart = 0
	self.lastSeen = 0
	self.lastSeenPos = nil
	self.searchPos = nil
	self.wanderPos = nil
	self.lastPath = 0
	self.waypoints = nil
	self.wpIndex = 0
	self.lastTrack = nil
	self.elevatedWait = 0
	self.humSound = Audio.make("BB_MonsterHum", self.root, { Looped = true, RollOffMaxDistance = 90, RollOffMinDistance = 8 })
	self.screamSound = Audio.make("BB_MonsterScream", self.root, { RollOffMaxDistance = 220, RollOffMinDistance = 20 })
	self.vanishSound = Audio.make("BB_MonsterVanish", self.root, { RollOffMaxDistance = 80, RollOffMinDistance = 10 })
	self.stepSound = Audio.make("BB_MonsterStep", self.root, { RollOffMaxDistance = 70, RollOffMinDistance = 6 })
	self.path = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 10, AgentCanJump = false, WaypointSpacing = 6 })
	self.visual = {}
	for _, d in ipairs(self.model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= self.root then
			table.insert(self.visual, { part = d, base = d.Transparency })
		end
	end
	self.running = true
	task.spawn(function()
		while self.running do
			local ok, err = pcall(self.update, self)
			if not ok then
				warn("[Monster] update error:", err)
			end
			task.wait(0.2)
		end
	end)
	return self
end

function Monster:setState(state)
	self.state = state
	self.model:SetAttribute("State", state)
end

function Monster:fade(amount, seconds)
	for _, v in ipairs(self.visual) do
		local goal = v.base + (1 - v.base) * amount
		if seconds <= 0 then
			v.part.Transparency = goal
		else
			TweenService:Create(v.part, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { Transparency = goal }):Play()
		end
	end
end

function Monster:anchor(anchored)
	self.root.Anchored = anchored
	if not anchored then
		pcall(function()
			self.root:SetNetworkOwner(nil)
		end)
	end
end

function Monster:placeAt(pos, lookAt)
	local y = (pos.Y > 15 and pos.Y or self.hooks.groundY(pos.X, pos.Z)) + HIP + 1
	local p = Vector3.new(pos.X, y, pos.Z)
	local look = Vector3.new(lookAt.X, y, lookAt.Z)
	if (look - p).Magnitude < 0.1 then
		look = p + Vector3.new(0, 0, -1)
	end
	self.model:PivotTo(CFrame.lookAt(p, look))
	self.lastTrack = nil
end

function Monster:appear(pos, lookAt, fadeSeconds)
	self:anchor(true)
	self:placeAt(pos, lookAt)
	self:fade(1, 0)
	self:fade(0, fadeSeconds)
	self.humSound:Play()
end

function Monster:hide()
	self:anchor(true)
	self.model:PivotTo(HIDDEN_CF)
	self.hum:MoveTo(HIDDEN_CF.Position)
	self.humSound:Stop()
	self.target = nil
	self.waypoints = nil
	self.searchPos = nil
	self:setState("hidden")
end

-- Temporary retreat: vanish and stay away for a while (lets the team recover)
function Monster:retreat(minS, maxS)
	if self.state == "hidden" or self.state == "retreat" then
		return
	end
	self.vanishSound:Play()
	self:setState("retreat")
	self.hum:MoveTo(self.root.Position)
	self:fade(1, 0.8)
	self.cooldownUntil = os.clock() + math.random(minS or M.RetreatMin, maxS or M.RetreatMax)
	self.hooks.threat:add(Config.Threat.Events.retreat)
	task.delay(0.9, function()
		if self.state == "retreat" then
			self:hide()
		end
	end)
end

function Monster:canSee(m)
	local from = self.root.Position + Vector3.new(0, 3.5, 0)
	local dir = m.pos - from
	if dir.Magnitude > 140 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { self.model, m.player.Character }
	return workspace:Raycast(from, dir, params) == nil
end

-- Can the monster notice this member right now?
function Monster:detects(m)
	if m.hidden or m.downed or m.boarded then
		return false
	end
	local d = (m.pos - self.root.Position).Magnitude
	if m.sprinting and d < 38 then
		return true -- heard
	end
	local range = M.SightRange
	if m.crouching and not m.flash then
		range = M.SightRangeDark
	end
	if m.flash then
		range = math.max(range, 75) -- the light gives you away
	end
	return d < range and self:canSee(m)
end

function Monster:moveToward(pos, directOk)
	if directOk then
		self.waypoints = nil
		self.hum:MoveTo(pos)
		return
	end
	local now = os.clock()
	if not self.waypoints or now - self.lastPath > 1 then
		self.lastPath = now
		local ok = pcall(function()
			self.path:ComputeAsync(self.root.Position, pos)
		end)
		if ok and self.path.Status == Enum.PathStatus.Success then
			self.waypoints = self.path:GetWaypoints()
			self.wpIndex = math.min(2, #self.waypoints)
		else
			self.waypoints = nil
			self.hum:MoveTo(pos)
			return
		end
	end
	local wp = self.waypoints[self.wpIndex]
	if wp then
		local flat = Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(self.root.Position.X, 0, self.root.Position.Z)
		if flat.Magnitude < 4 then
			self.wpIndex = math.min(self.wpIndex + 1, #self.waypoints)
			wp = self.waypoints[self.wpIndex]
		end
		self.hum:MoveTo(wp.Position)
	end
end

function Monster:startChase(m)
	if self.state ~= "chase" then
		self.screamSound:Play()
		self.chaseStart = os.clock()
	end
	if self.root.Anchored then
		self:fade(0, 0.4)
		self:anchor(false)
	end
	self.target = m.player
	self.lastSeen = os.clock()
	self.lastSeenPos = m.pos
	self.hum.WalkSpeed = M.ChaseSpeed
	self.waypoints = nil
	self:setState("chase")
end

local function nearest(members, pos, filter)
	local best, bestD = nil, math.huge
	for _, m in ipairs(members) do
		if not filter or filter(m) then
			local d = (m.pos - pos).Magnitude
			if d < bestD then
				best, bestD = m, d
			end
		end
	end
	return best, bestD
end

-- spawn point at a distance from pos, preferring places nobody is looking at
local function offsetFrom(pos, members, minD, maxD)
	local bestP, bestScore = nil, -math.huge
	for _ = 1, 10 do
		local a = math.random() * math.pi * 2
		local p = pos + Vector3.new(math.cos(a), 0, math.sin(a)) * math.random(minD, maxD)
		if math.abs(p.X) < 430 and math.abs(p.Z) < 430 and p.Z < 295 then
			local score = 0
			for _, m in ipairs(members) do
				local to = (p - m.pos)
				local d = to.Magnitude
				if d < minD * 0.8 then
					score -= 100
				end
				if m.look and d > 0.1 and m.look:Dot(to.Unit) > 0.5 then
					score -= 10
				end
			end
			if score > bestScore then
				bestP, bestScore = p, score
			end
		end
	end
	return bestP
end

function Monster:update()
	local now = os.clock()
	local members = self.hooks.members()
	local threat = self.hooks.threat
	local active = {}
	for _, m in ipairs(members) do
		if not m.downed and not m.boarded then
			table.insert(active, m)
		end
	end

	-- footprints while walking around
	if not self.root.Anchored and self.state ~= "hidden" then
		local p = self.root.Position
		if not self.lastTrack or (p - self.lastTrack).Magnitude > 6 then
			self.lastTrack = p
			self.hooks.dropTrack(Vector3.new(p.X, self.hooks.groundY(p.X, p.Z), p.Z), self.root.CFrame.LookVector)
		end
	end

	if self.state == "hidden" then
		if #active == 0 or now < self.cooldownUntil then
			return
		end
		local hot = threat:recentHotspot(20)
		if threat.value >= M.SearchThreat and hot then
			-- go and investigate the noise or light
			local p = offsetFrom(hot, active, 55, 75)
			if p then
				self:appear(p, hot, 1.2)
				self:anchor(false)
				self.searchPos = hot
				self.hum.WalkSpeed = M.SearchSpeed
				self.stateUntil = now + 35
				self:setState("search")
			end
		elseif threat.value >= Config.Threat.Tiers[1] and now >= self.nextObserve then
			-- a distant silhouette, preferably on a path the team keeps using
			local m = active[math.random(1, #active)]
			local spot = threat:wornCellNear(m.pos, 110)
			local p = spot or offsetFrom(m.pos, active, 65, 95)
			if p then
				self:appear(p, m.pos, 2.5)
				self.target = m.player
				self.stateUntil = now + math.random(6, 10)
				self:setState("observe")
			end
			self.nextObserve = now + M.ObserveEvery * (1.2 - threat.value / 100)
		end
		return
	end

	if self.state == "retreat" then
		return
	end

	-- detection from any non-hunting state
	if self.state == "observe" or self.state == "search" or self.state == "lose" then
		for _, m in ipairs(active) do
			if self:detects(m) and (self.state ~= "observe" or threat.value >= M.SearchThreat or (m.pos - self.root.Position).Magnitude < 25) then
				self:startChase(m)
				break
			end
		end
	end

	if self.state == "observe" then
		local m, d = nearest(active, self.root.Position)
		if now > self.stateUntil or (m and d < 22) then
			self:retreat(20, 40)
		end
		return
	end

	if self.state == "search" then
		local newer = threat:recentHotspot(6)
		if newer and (newer - (self.searchPos or newer)).Magnitude > 20 then
			self.searchPos = newer
			self.waypoints = nil
		end
		if self.searchPos then
			if (self.root.Position - self.searchPos).Magnitude > 8 then
				self:moveToward(self.searchPos, false)
			else
				self.wanderPos = self.searchPos + Vector3.new(math.random(-22, 22), 0, math.random(-22, 22))
				self.searchPos = nil
			end
		elseif self.wanderPos then
			self:moveToward(self.wanderPos, false)
			if (self.root.Position - self.wanderPos).Magnitude < 6 then
				self.wanderPos = nil
			end
		else
			self.wanderPos = self.root.Position + Vector3.new(math.random(-25, 25), 0, math.random(-25, 25))
		end
		if now > self.stateUntil then
			self:retreat()
		end
		return
	end

	if self.state == "chase" or self.state == "lose" then
		local m = nil
		for _, x in ipairs(members) do
			if x.player == self.target then
				m = x
			end
		end
		if not m or m.downed or m.boarded or (m.safe) then
			self:retreat()
			return
		end
		if now - self.chaseStart > M.ChaseMax then
			self:retreat()
			return
		end
		local seen = self:detects(m)
		if seen then
			self.lastSeen = now
			self.lastSeenPos = m.pos
			if self.state == "lose" then
				self:setState("chase")
				self.hum.WalkSpeed = M.ChaseSpeed
			end
		end
		local dist = (m.pos - self.root.Position).Magnitude
		-- target climbed the fire tower: wait at the bottom, then climb
		if m.pos.Y - self.root.Position.Y > 18 then
			if self.elevatedWait == 0 then
				self.elevatedWait = now
			end
			if now - self.elevatedWait > 10 then
				local spot = self.hooks.elevatedSpot(m.pos)
				if spot then
					self:anchor(true)
					self:placeAt(spot, m.pos)
					self:anchor(false)
				end
				self.elevatedWait = 0
			end
		else
			self.elevatedWait = 0
		end
		if dist < M.AttackRange then
			self.hooks.onAttack(m.player)
			self:retreat(M.RetreatMin, M.RetreatMax)
			return
		end
		if self.state == "chase" and now - self.lastSeen > M.LoseSightAfter then
			self:setState("lose")
			self.hum.WalkSpeed = M.SearchSpeed
			self.stateUntil = now + 10
		end
		if self.state == "lose" then
			if self.lastSeenPos and (self.root.Position - self.lastSeenPos).Magnitude > 6 then
				self:moveToward(self.lastSeenPos, false)
			elseif now > self.stateUntil then
				self:retreat()
			end
		else
			self:moveToward(m.pos, seen and dist < 40)
		end
		if now - (self.lastStepT or 0) > 0.55 then
			self.lastStepT = now
			self.stepSound:Play()
		end
	end
end

function Monster:reset()
	self:hide()
	self.cooldownUntil = os.clock() + 90
	self.nextObserve = os.clock() + 60
end

function Monster:destroy()
	self.running = false
	self.model:Destroy()
end

return Monster

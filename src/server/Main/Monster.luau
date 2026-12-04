-- Monster (ModuleScript, ServerScriptService.Main.Monster)
-- v0.9.7 — "The Stooped", rebuilt from scratch.
--
-- The creature: nine studs of wrong proportions. A narrow skull for a head with
-- a hinged jaw, heavy brow ridges and two cold lantern eyes sunk deep in the
-- sockets; a deeply arched spine studded with dorsal spikes; a barrel chest with
-- exposed rib plates; arms that hang past the knees and end in three clawed
-- fingers each; reverse-jointed (digitigrade) legs that end in splayed,
-- claw-tipped feet. It never stands upright like an NPC — it coils.
--
-- Animation: there are no animation assets in this project, so the whole body
-- is a procedural rig. Every part is anchored and posed from code at 30 Hz:
-- a damped pose system blends between idle, walk, run, look-around, scream and
-- attack-lunge envelopes, so transitions between gaits are smooth instead of
-- snapping. Legs run a digitigrade FK chain (hip -> thigh -> shin -> foot),
-- arms a shoulder -> elbow -> wrist -> claw chain, the spine breathes.
--
-- Navigation: PathfindingService routes around trees, walls and props; a
-- downward ground-follow keeps it on the terrain; forward probes and a stuck
-- watchdog make it sidestep instead of wedging against geometry. It roams the
-- forest on its own patrol, investigates noise and light, hunts by distance +
-- line of sight (never through walls), and when it loses a target it sniffs
-- around the last place it saw them before giving up.
--
-- States: hidden -> observe (distant silhouette) / roam (patrol) -> search
-- (goes to noise/light) -> chase -> strike (attack lunge) -> lose (searches
-- the last known position) -> retreat (vanishes for a while).
--
-- hooks: members() -> list, threat (Threat), groundY(x,z), onAttack(player),
--        dropTrack(pos), elevatedSpot(pos) -> Vector3?, isSafe(pos) -> bool

local PathfindingService = game:GetService("PathfindingService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Audio = require(ReplicatedStorage.Shared:WaitForChild("Audio"))

local M = Config.Monster
local Monster = {}
Monster.__index = Monster

local HIDDEN_CF = CFrame.new(0, -300, 0)
local ROOT_H = 5.0 -- root centre stands this far above the ground
local rad = math.rad

local SKIN = Color3.fromRGB(44, 40, 38)
local SKIN_DARK = Color3.fromRGB(28, 26, 25)
local BONE = Color3.fromRGB(158, 148, 128)
local EYE = Color3.fromRGB(178, 226, 178)

-- pose targets per state, all damped toward each frame so gaits blend:
-- freq = gait cycles per second, leg/arm = swing amplitude (deg), bob = vertical
-- bounce (studs), lean = extra spine hunch (deg), sweep/sweepHz = head look-around,
-- jaw = gape (deg), spread = arm outward angle (deg), headPitch = neck angle (deg)
local POSES = {
	hidden = { freq = 0, leg = 0, arm = 0, bob = 0, lean = 4, sweep = 0, sweepHz = 0, jaw = 4, spread = 0, headPitch = 2 },
	retreat = { freq = 0.3, leg = 0, arm = 6, bob = 0.05, lean = 8, sweep = 12, sweepHz = 0.12, jaw = 6, spread = 4, headPitch = 5 },
	observe = { freq = 0.35, leg = 0, arm = 5, bob = 0.05, lean = 7, sweep = 46, sweepHz = 0.15, jaw = 6, spread = 4, headPitch = 4 },
	roam = { freq = 0.85, leg = 26, arm = 15, bob = 0.14, lean = 13, sweep = 14, sweepHz = 0.1, jaw = 7, spread = 3, headPitch = 5 },
	search = { freq = 0.95, leg = 30, arm = 17, bob = 0.16, lean = 16, sweep = 32, sweepHz = 0.24, jaw = 9, spread = 4, headPitch = 7 },
	chase = { freq = 1.8, leg = 48, arm = 40, bob = 0.34, lean = 26, sweep = 0, sweepHz = 0, jaw = 26, spread = 13, headPitch = -4 },
	lose = { freq = 0.6, leg = 16, arm = 9, bob = 0.09, lean = 9, sweep = 50, sweepHz = 0.3, jaw = 8, spread = 5, headPitch = 9 },
	strike = { freq = 0, leg = 4, arm = 0, bob = 0, lean = 30, sweep = 0, sweepHz = 0, jaw = 55, spread = 30, headPitch = -10 },
}
local POSE_KEYS = { "freq", "leg", "arm", "bob", "lean", "sweep", "sweepHz", "jaw", "spread", "headPitch" }

local function buildModel()
	local model = Instance.new("Model")
	model.Name = "Stooped"
	local rig = {}
	local function add(name, size, color, material, transparency, shape)
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = HIDDEN_CF
		p.Color = color
		p.Material = material or Enum.Material.Slate
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		if transparency then
			p.Transparency = transparency
		end
		p.Parent = model
		rig[name] = p
		return p
	end

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.Anchored = true
	root.CFrame = HIDDEN_CF
	root.Parent = model
	model.PrimaryPart = root

	-- ===== torso: pelvis, abdomen, deeply arched chest =====
	add("Pelvis", Vector3.new(1.6, 1.3, 1.1), SKIN)
	add("Abdomen", Vector3.new(1.35, 1.5, 1.05), SKIN)
	add("Chest", Vector3.new(2.3, 1.9, 1.4), SKIN)
	-- exposed rib plates hugging the lower chest
	for _, sgn in ipairs({ -1, 1 }) do
		for i = 1, 2 do
			add("Rib" .. sgn .. i, Vector3.new(0.1, 0.42, 1.05), SKIN_DARK)
		end
	end
	-- dorsal spikes climbing the arched spine
	for i = 1, 4 do
		add("Spike" .. i, Vector3.new(0.2, 0.45 + i * 0.13, 0.42), SKIN_DARK)
	end
	-- shoulder blades jutting out of the hunch
	for _, sgn in ipairs({ -1, 1 }) do
		add("ShoulderSpike" .. sgn, Vector3.new(0.28, 0.95, 0.5), SKIN_DARK)
		add("Clavicle" .. sgn, Vector3.new(0.95, 0.22, 0.3), BONE)
	end

	-- ===== head: narrow skull, hinged jaw, brow ridges, lantern eyes =====
	add("Skull", Vector3.new(1.15, 1.25, 2.0), SKIN)
	add("Jaw", Vector3.new(0.95, 0.4, 1.6), SKIN)
	for _, sgn in ipairs({ -1, 1 }) do
		add("Brow" .. sgn, Vector3.new(0.52, 0.16, 0.46), SKIN_DARK)
		add("Eye" .. sgn, Vector3.new(0.26, 0.17, 0.1), EYE, Enum.Material.Neon, 0.3)
	end
	for i, x in ipairs({ -0.26, 0, 0.26 }) do
		add("Tooth" .. i, Vector3.new(0.09, 0.24, 0.09), BONE)
	end

	-- ===== arms: hanging past the knees, three claws to a hand =====
	for _, sgn in ipairs({ -1, 1 }) do
		add("UpperArm" .. sgn, Vector3.new(0.46, 2.3, 0.46), SKIN)
		add("ForeArm" .. sgn, Vector3.new(0.38, 2.3, 0.38), SKIN)
		add("Hand" .. sgn, Vector3.new(0.44, 0.5, 0.5), SKIN_DARK)
		for c = 1, 3 do
			add("Claw" .. sgn .. c, Vector3.new(0.1, 1.05, 0.13), BONE)
		end
	end

	-- ===== legs: reverse-jointed, splayed claw-tipped feet =====
	for _, sgn in ipairs({ -1, 1 }) do
		add("Thigh" .. sgn, Vector3.new(0.6, 2.3, 0.65), SKIN)
		add("Shin" .. sgn, Vector3.new(0.42, 2.4, 0.45), SKIN)
		add("Foot" .. sgn, Vector3.new(0.55, 0.3, 1.3), SKIN_DARK)
	end

	-- the eye glow: a dim chase-only accent, never a beacon at rest
	local light = Instance.new("PointLight")
	light.Name = "EyeGlow"
	light.Color = EYE
	light.Brightness = 0
	light.Range = 13
	light.Enabled = false
	light.Parent = rig["Skull"]

	model:SetAttribute("State", "hidden")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	return model, root, rig, light
end

local function dampAngle(a, b, rate, dt)
	local d = (b - a) % (2 * math.pi)
	if d > math.pi then
		d -= 2 * math.pi
	end
	return a + d * math.min(1, rate * dt)
end

-- a patrol destination in the forest: never on the road, never inside the
-- station compound, always inside the playable bounds
local function forestPoint()
	for _ = 1, 12 do
		local x = math.random(-420, 420)
		local z = math.random(-420, 285)
		local nearStation = (Vector3.new(x, 0, z) - Vector3.new(60, 0, 60)).Magnitude < 42
		local onRoad = z > 250 and math.abs(x) < 26
		if not nearStation and not onRoad and (math.abs(x) > 25 or math.abs(z) > 25) then
			return Vector3.new(x, 0, z)
		end
	end
	return Vector3.new(math.random(-200, 200), 0, math.random(-220, 80))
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

function Monster.new(parent, hooks)
	local self = setmetatable({}, Monster)
	self.model, self.root, self.rig, self.eyeLight = buildModel()
	self.model.Parent = parent
	self.hooks = hooks
	self.state = "hidden"
	self.target = nil
	self.stateUntil = 0
	self.cooldownUntil = os.clock() + 90 -- quiet start
	self.nextObserve = os.clock() + 60
	self.nextRoam = os.clock() + 40 -- first patrol soon after the match starts
	self.chaseStart = 0
	self.lastSeen = 0
	self.lastSeenPos = nil
	self.searchPos = nil
	self.wanderPos = nil
	self.roamTarget = nil
	self.sniffed = false
	self.lastPath = 0
	self.waypoints = nil
	self.wpIndex = 0
	self.moveTarget = nil
	self.moveSpeed = M.WalkSpeed
	self.curY = nil
	self.yaw = 0
	self.movingFlag = false
	self.movedDist = 0
	self.lastStuckCheck = 0
	self.strafeUntil = 0
	self.strafeDir = nil
	self.lastTrack = nil
	self.elevatedWait = 0
	self.lastUpT = os.clock()
	self.lastAi = 0
	self.lastDetect = 0
	self.nearDist = 999
	-- animation state
	self.phase = 0
	self.gait = 0
	self.animT = 0
	self.screamT = nil
	self.strikeT = 0
	self.strikeHit = false
	self.strikeTarget = nil
	self.lastWrap = 0
	self.breatheOn = false
	self.P = {}
	for _, k in ipairs(POSE_KEYS) do
		self.P[k] = POSES.hidden[k]
	end
	-- sounds (silent until the .ogg imports exist — see AudioLibrary)
	self.humSound = Audio.make("BB_MonsterHum", self.root, { Looped = true, RollOffMaxDistance = 90, RollOffMinDistance = 8 })
	self.screamSound = Audio.make("BB_MonsterScream", self.root, { RollOffMaxDistance = 220, RollOffMinDistance = 20 })
	self.vanishSound = Audio.make("BB_MonsterVanish", self.root, { RollOffMaxDistance = 80, RollOffMinDistance = 10 })
	self.stepSound = Audio.make("BB_MonsterStep", self.root, { RollOffMaxDistance = 70, RollOffMinDistance = 6 })
	self.breatheSound = Audio.make("BB_MonsterBreathe", self.root, { Looped = true, RollOffMaxDistance = 42, RollOffMinDistance = 4 })
	self.path = PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 10, AgentCanJump = false, WaypointSpacing = 6 })
	self.visual = {}
	for _, d in ipairs(self.model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= self.root then
			table.insert(self.visual, { part = d, base = d.Transparency })
		end
	end
	self.running = true
	self:poseRig()
	task.spawn(function()
		while self.running do
			local ok, err = pcall(function()
				local now = os.clock()
				local dt = math.clamp(now - (self.lastUpT or now), 0.001, 0.1)
				self.lastUpT = now
				-- the AI thinks at 5 Hz, but hunts and strikes react every frame;
				-- movement and the rig are posed at 30 Hz for smooth gaits
				if self.state == "chase" or self.state == "strike" or now - (self.lastAi or 0) >= 0.2 then
					self.lastAi = now
					self:think(dt)
				end
				self:integrate(dt)
				self:animate(dt)
			end)
			if not ok then
				warn("[Monster] update error:", err)
			end
			task.wait(1 / 30)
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

function Monster:placeAt(pos, lookAt)
	local y = (pos.Y > 15 and pos.Y or self.hooks.groundY(pos.X, pos.Z)) + ROOT_H
	local p = Vector3.new(pos.X, y, pos.Z)
	local look = Vector3.new(lookAt.X, y, lookAt.Z)
	local flat = Vector3.new(look.X - p.X, 0, look.Z - p.Z)
	if flat.Magnitude < 0.1 then
		self.yaw = 0
	else
		self.yaw = math.atan2(-flat.X, -flat.Z)
	end
	self.curY = y
	self.root.CFrame = CFrame.new(p) * CFrame.Angles(0, self.yaw, 0)
	self.lastTrack = nil
	self:poseRig()
end

function Monster:appear(pos, lookAt, fadeSeconds)
	self:placeAt(pos, lookAt)
	self:fade(1, 0)
	self:fade(0, fadeSeconds)
	self.humSound:Play()
end

function Monster:hide()
	self.root.CFrame = HIDDEN_CF
	self:poseRig()
	self.breatheSound:Stop()
	self.breatheOn = false
	self.humSound:Stop()
	self.eyeLight.Enabled = false
	self.moveTarget = nil
	self.waypoints = nil
	self.searchPos = nil
	self.wanderPos = nil
	self.roamTarget = nil
	self.sniffed = false
	self.target = nil
	self.movingFlag = false
	self:setState("hidden")
end

-- Temporary retreat: vanish and stay away for a while (lets the team recover)
function Monster:retreat(minS, maxS)
	if self.state == "hidden" or self.state == "retreat" then
		return
	end
	self.vanishSound:Play()
	self:setState("retreat")
	self.moveTarget = nil
	self.waypoints = nil
	self.breatheSound:Stop()
	self.breatheOn = false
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

-- Can the monster notice this member right now? Distance + line of sight only —
-- it never sees through walls.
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
		self.moveTarget = pos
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
			self.moveTarget = pos -- last resort: beeline; the obstacle probes deflect
			return
		end
	end
	local wp = self.waypoints and self.waypoints[self.wpIndex]
	if wp then
		local flat = Vector3.new(wp.Position.X, 0, wp.Position.Z) - Vector3.new(self.root.Position.X, 0, self.root.Position.Z)
		if flat.Magnitude < 4 then
			self.wpIndex = math.min(self.wpIndex + 1, #self.waypoints)
			wp = self.waypoints[self.wpIndex]
		end
	end
	self.moveTarget = wp and wp.Position or pos
end

function Monster:startChase(m)
	if self.state ~= "chase" then
		self.screamSound:Play()
		self.screamT = 0 -- head-throw-back roar envelope
		self.chaseStart = os.clock()
	end
	self:fade(0, 0.35)
	self.target = m.player
	self.lastSeen = os.clock()
	self.lastSeenPos = m.pos
	self.moveSpeed = M.ChaseSpeed
	self.waypoints = nil
	self.sniffed = false
	self:setState("chase")
end

-- ===================== AI =====================
function Monster:think(dt)
	local now = os.clock()
	local members = self.hooks.members()
	local threat = self.hooks.threat
	local active = {}
	local near = 999
	for _, m in ipairs(members) do
		if not m.downed and not m.boarded then
			table.insert(active, m)
			local d = (m.pos - self.root.Position).Magnitude
			if d < near then
				near = d
			end
		end
	end
	self.nearDist = near

	-- footprints while walking around
	if self.movingFlag and self.state ~= "hidden" then
		local p = self.root.Position
		if not self.lastTrack or (p - self.lastTrack).Magnitude > 6 then
			self.lastTrack = p
			self.hooks.dropTrack(Vector3.new(p.X, self.hooks.groundY(p.X, p.Z), p.Z), self.root.CFrame.LookVector)
		end
	end

	-- detection (rate-limited raycasts), from every awake state
	if now - self.lastDetect > 0.15 then
		self.lastDetect = now
		if self.state == "observe" or self.state == "search" or self.state == "roam" or self.state == "lose" then
			for _, m in ipairs(active) do
				if self:detects(m) and (self.state ~= "observe" or threat.value >= M.SearchThreat or (m.pos - self.root.Position).Magnitude < 25) then
					self:startChase(m)
					break
				end
			end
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
				self.searchPos = hot
				self.moveSpeed = M.SearchSpeed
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
		elseif now >= self.nextRoam then
			-- v0.9.7: autonomous patrol — it walks the forest on its own
			local m = active[math.random(1, #active)]
			local p = offsetFrom(m.pos, active, 75, 115)
			if p then
				self:appear(p, m.pos, 1.6)
				self.roamTarget = forestPoint()
				self.moveSpeed = M.WalkSpeed
				self.stateUntil = now + math.random(30, 55)
				self.nextRoam = now + math.random(110, 170)
				self:setState("roam")
			end
		end
		return
	end

	if self.state == "retreat" then
		return
	end

	if self.state == "roam" then
		-- a loud moment mid-patrol pulls it off the trail
		if threat.value >= M.SearchThreat then
			local hot = threat:recentHotspot(15)
			if hot then
				self.searchPos = hot
				self.moveSpeed = M.SearchSpeed
				self.stateUntil = now + 35
				self:setState("search")
				return
			end
		end
		if self.roamTarget then
			if (Vector3.new(self.root.Position.X, 0, self.root.Position.Z) - Vector3.new(self.roamTarget.X, 0, self.roamTarget.Z)).Magnitude > 10 then
				self:moveToward(self.roamTarget, false)
			else
				self.moveTarget = nil
				self.roamTarget = forestPoint() -- standing a moment, scanning, then on
			end
		else
			self:moveToward(forestPoint(), false)
		end
		if now > self.stateUntil then
			self:retreat(25, 55)
		end
		return
	end

	if self.state == "observe" then
		local m, d = nearest(active, self.root.Position)
		self.moveTarget = nil -- it stands very still and watches
		if now > self.stateUntil or (m and d < 22) then
			self:retreat(20, 40)
		end
		return
	end

	if self.state == "search" then
		local newer = threat:recentHotspot(6)
		if newer and (self.searchPos == nil or (newer - self.searchPos).Magnitude > 20) then
			self.searchPos = newer
			self.waypoints = nil
		end
		if self.searchPos then
			if (self.root.Position - self.searchPos).Magnitude > 8 then
				self:moveToward(self.searchPos, false)
			else
				self.moveTarget = nil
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

	if self.state == "strike" then
		-- the lunge plays out in animate(); the hit lands mid-swing
		self.moveTarget = nil
		if not self.strikeHit and self.strikeT >= M.StrikeTime * 0.4 and self.strikeTarget then
			self.strikeHit = true
			self.hooks.onAttack(self.strikeTarget)
		end
		if self.strikeT >= M.StrikeTime then
			self:retreat(M.RetreatMin, M.RetreatMax)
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
		if not m or m.downed or m.boarded or m.safe then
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
				self.moveSpeed = M.ChaseSpeed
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
					self:placeAt(spot, m.pos)
				end
				self.elevatedWait = 0
			end
		else
			self.elevatedWait = 0
		end
		if dist < M.AttackRange then
			-- v0.9.7: the attack is an animated lunge, not an instant hit
			self.strikeTarget = m.player
			self.strikeT = 0
			self.strikeHit = false
			self.moveTarget = nil
			self:setState("strike")
			return
		end
		if self.state == "chase" and now - self.lastSeen > M.LoseSightAfter then
			self:setState("lose")
			self.moveSpeed = M.SearchSpeed
			self.stateUntil = now + 14
			self.sniffed = false
		end
		if self.state == "lose" then
			if self.lastSeenPos then
				if (Vector3.new(self.root.Position.X, 0, self.root.Position.Z) - Vector3.new(self.lastSeenPos.X, 0, self.lastSeenPos.Z)).Magnitude > 6 then
					self:moveToward(self.lastSeenPos, false)
				elseif not self.sniffed then
					-- arrived: sniff around the last known position before giving up
					self.wanderPos = self.lastSeenPos + Vector3.new(math.random(-16, 16), 0, math.random(-16, 16))
					if (self.root.Position - self.wanderPos).Magnitude > 4 then
						self:moveToward(self.wanderPos, false)
					else
						self.moveTarget = nil
						self.sniffed = true
					end
				else
					self.moveTarget = nil -- stands and scans the dark
				end
			end
			if now > self.stateUntil then
				self:retreat()
			end
		else
			self:moveToward(m.pos, seen and dist < 40)
		end
	end
end

-- ===================== movement =====================
-- One raycast forward at chest height; returns the open direction among the
-- five probes (ahead, two diagonals, two sides) by clearance, or nil.
local function pickOpenDirection(rootPos, yaw, model)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	params.IgnoreWater = true
	local bestDir, bestClear = nil, -1
	for _, off in ipairs({ 0, rad(40), rad(-40), rad(80), rad(-80) }) do
		local dir = Vector3.new(-math.sin(yaw + off), 0, -math.cos(yaw + off))
		local hit = workspace:Raycast(rootPos + Vector3.new(0, 0.5, 0), dir * 4.2, params)
		local clear = hit and (hit.Position - rootPos).Magnitude or 4.2
		if clear > bestClear then
			bestClear, bestDir = clear, dir
		end
		if clear > 3.4 then
			return dir -- something ahead is passable at this angle
		end
	end
	return bestDir
end

function Monster:integrate(dt)
	local now = os.clock()
	self.movingFlag = false
	if not self.moveTarget or self.state == "hidden" or self.state == "retreat" then
		return
	end
	local pos = self.root.Position
	local flat = Vector3.new(self.moveTarget.X - pos.X, 0, self.moveTarget.Z - pos.Z)
	local dist = flat.Magnitude
	if dist <= 2.5 then
		return -- arrived; the AI picks the next goal
	end
	local dir = flat.Unit
	-- stuck watchdog: trying hard but going nowhere -> sidestep and repath
	if now - (self.lastStuckCheck or 0) > 1.1 then
		self.lastStuckCheck = now
		if self.movedDist < 0.6 then
			self.strafeDir = pickOpenDirection(pos, self.yaw, self.model)
			self.strafeUntil = now + 0.5
			self.waypoints = nil
			self.lastPath = 0
		end
		self.movedDist = 0
	end
	if self.strafeDir and now < self.strafeUntil then
		dir = self.strafeDir
	else
		self.strafeDir = nil
		-- obstacle probe: something solid right ahead?
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { self.model }
		params.IgnoreWater = true
		local hit = workspace:Raycast(pos + Vector3.new(0, 0.5, 0), dir * 3.4, params)
		if hit then
			self.waypoints = nil
			self.lastPath = 0
			self.strafeDir = pickOpenDirection(pos, self.yaw, self.model)
			self.strafeUntil = now + 0.45
			if self.strafeDir then
				dir = self.strafeDir
			end
		end
	end
	local step = math.min(dist, self.moveSpeed * dt)
	local np = pos + Vector3.new(dir.X, 0, dir.Z) * step
	local gy = self.hooks.groundY(np.X, np.Z)
	local targetY = gy + ROOT_H
	if self.curY then
		self.curY += (targetY - self.curY) * math.min(1, dt * 6) -- glide over bumps
	else
		self.curY = targetY
	end
	local desiredYaw = math.atan2(-dir.X, -dir.Z)
	self.yaw = dampAngle(self.yaw, desiredYaw, 7, dt)
	self.root.CFrame = CFrame.new(np.X, self.curY, np.Z) * CFrame.Angles(0, self.yaw, 0)
	self.movedDist += step
	self.movingFlag = true
end

-- ===================== animation =====================
-- Poses the whole rig from the root CFrame. All parts are anchored, so this is
-- pure kinematics — deterministic, jitter-free, and it never fights physics.
function Monster:poseRig()
	if self.state == "hidden" then
		return
	end
	local P = self.P
	local rig = self.rig
	local t = self.animT
	local phase = self.phase
	local gait = self.gait
	-- vertical bounce of the gait plus a slow idle breath through the ribs
	local bobY = P.bob * gait * math.abs(math.sin(phase)) + math.sin(t * 1.1) * 0.045
	-- envelopes: the scream roar and the attack lunge
	local screamEnv = self.screamT and math.sin(math.pi * math.clamp(self.screamT / 0.7, 0, 1)) or 0
	local strikeEnv, strikeLift = 0, 0
	if self.state == "strike" then
		local u = math.clamp((self.strikeT or 0) / M.StrikeTime, 0, 1)
		strikeEnv = math.sin(math.pi * u)
		local rise = math.clamp(u / 0.35, 0, 1)
		local fall = math.clamp((u - 0.4) / 0.35, 0, 1)
		strikeLift = 125 * rise * (1 - fall) -- arms rear up, then slam down
	end
	local lean = P.lean
	local headPitch = P.headPitch - lean * 0.25 + 26 * screamEnv - 8 * strikeEnv
	local sweepYaw = math.sin(t * 2 * math.pi * P.sweepHz) * P.sweep
	local jaw = P.jaw + 45 * screamEnv + 35 * strikeEnv
	local rootCF = self.root.CFrame

	-- ===== spine chain =====
	rig["Pelvis"].CFrame = rootCF * CFrame.new(0, 0.05 + bobY * 0.3, 0.1) * CFrame.Angles(rad(lean * 0.25), 0, 0)
	rig["Abdomen"].CFrame = rootCF * CFrame.new(0, 1.35 + bobY * 0.5, -0.18) * CFrame.Angles(rad(-8 - lean * 0.55), 0, 0)
	local chestCF = rootCF * CFrame.new(0, 2.75 + bobY * 0.8, -0.8 - lean * 0.016) * CFrame.Angles(rad(-24 - lean), 0, 0)
	rig["Chest"].CFrame = chestCF
	-- ribs, dorsal spikes, shoulder blades, clavicles ride the chest
	for _, sgn in ipairs({ -1, 1 }) do
		rig["Rib" .. sgn .. 1].CFrame = chestCF * CFrame.new(sgn * 1.02, 0.15, -0.3) * CFrame.Angles(0, 0, rad(sgn * 8))
		rig["Rib" .. sgn .. 2].CFrame = chestCF * CFrame.new(sgn * 1.0, 0.75, -0.25) * CFrame.Angles(0, 0, rad(sgn * 8))
		rig["ShoulderSpike" .. sgn].CFrame = chestCF * CFrame.new(sgn * 1.12, 1.55, 0.12) * CFrame.Angles(rad(-12), 0, rad(sgn * 20))
		rig["Clavicle" .. sgn].CFrame = chestCF * CFrame.new(sgn * 0.62, 1.25, -0.62) * CFrame.Angles(0, 0, rad(sgn * -14))
	end
	for i = 1, 4 do
		rig["Spike" .. i].CFrame = chestCF * CFrame.new(0, -0.35 + i * 0.52, 0.78 - i * 0.09) * CFrame.Angles(rad(34), 0, 0)
	end

	-- ===== head =====
	local skullCF = rootCF * CFrame.new(0, 3.8 + bobY * 0.9 - lean * 0.02, -2.15 - lean * 0.022) * CFrame.Angles(rad(headPitch - 12), rad(sweepYaw), 0)
	rig["Skull"].CFrame = skullCF
	for _, sgn in ipairs({ -1, 1 }) do
		rig["Brow" .. sgn].CFrame = skullCF * CFrame.new(sgn * 0.36, 0.24, -0.76) * CFrame.Angles(rad(-10), 0, 0)
		rig["Eye" .. sgn].CFrame = skullCF * CFrame.new(sgn * 0.33, 0.02, -0.92)
	end
	local jawCF = skullCF * CFrame.new(0, -0.42, -0.5) * CFrame.Angles(rad(-jaw), 0, 0) * CFrame.new(0, -0.14, -0.5)
	rig["Jaw"].CFrame = jawCF
	for i, x in ipairs({ -0.26, 0, 0.26 }) do
		rig["Tooth" .. i].CFrame = jawCF * CFrame.new(x, 0.16, -0.62)
	end

	-- ===== arms =====
	for _, sgn in ipairs({ -1, 1 }) do
		local aph = phase + math.pi + (sgn < 0 and 0 or math.pi) -- opposite to the same-side leg
		local aSwing = math.sin(aph) * P.arm * gait + math.sin(t * 0.9 + sgn) * 2.5 * (1 - gait)
		local elbow = 12 + math.max(0, math.sin(aph + 0.9)) * P.arm * gait * 0.5
		local spread = sgn * (P.spread + 3)
		local armLift = strikeLift * (1 - 0.25 * gait)
		local shoulderCF = rootCF * CFrame.new(sgn * 1.28, 2.95 + bobY * 0.75, -0.85 - lean * 0.014) * CFrame.Angles(rad(lean * 0.4), 0, rad(spread * 0.4))
		local upperCF = shoulderCF * CFrame.Angles(rad(aSwing + armLift), 0, rad(spread))
		rig["UpperArm" .. sgn].CFrame = upperCF * CFrame.new(0, -1.15, 0)
		local elbowCF = upperCF * CFrame.new(0, -2.3, 0) * CFrame.Angles(rad(elbow), 0, 0)
		rig["ForeArm" .. sgn].CFrame = elbowCF * CFrame.new(0, -1.15, 0)
		local wristCF = elbowCF * CFrame.new(0, -2.3, 0) * CFrame.Angles(rad(elbow * 0.4), 0, 0)
		local handCF = wristCF * CFrame.new(0, -0.3, 0)
		rig["Hand" .. sgn].CFrame = handCF
		for c = 1, 3 do
			rig["Claw" .. sgn .. c].CFrame = handCF * CFrame.new((c - 2) * 0.14, -0.55, -0.08) * CFrame.Angles(rad(-16), 0, 0)
		end
	end

	-- ===== legs (digitigrade FK chain) =====
	for _, sgn in ipairs({ -1, 1 }) do
		local ph = phase + (sgn < 0 and 0 or math.pi)
		local swing = math.sin(ph) * P.leg * gait
		local kneeB = (1 - math.cos(ph)) * 0.5 * P.leg * gait * 1.15 + 10 -- knees never fully straighten
		local hipCF = rootCF * CFrame.new(sgn * 0.55, -0.45 + bobY * 0.25, 0.05) * CFrame.Angles(rad(swing - 5), 0, 0)
		rig["Thigh" .. sgn].CFrame = hipCF * CFrame.Angles(rad(swing * 0.5), 0, 0) * CFrame.new(0, -1.15, 0)
		local kneeCF = hipCF * CFrame.Angles(rad(swing - kneeB), 0, 0) * CFrame.new(0, -2.3, 0)
		rig["Shin" .. sgn].CFrame = kneeCF * CFrame.new(0, -1.2, 0)
		local footCF = kneeCF * CFrame.Angles(rad(kneeB * 0.55 - swing * 0.45 + 6), 0, 0) * CFrame.new(0, -0.15, -0.25)
		rig["Foot" .. sgn].CFrame = footCF
	end
end

function Monster:animate(dt)
	local now = os.clock()
	self.animT += dt
	-- envelopes
	if self.screamT then
		self.screamT += dt
		if self.screamT > 0.7 then
			self.screamT = nil
		end
	end
	if self.state == "strike" then
		self.strikeT += dt
	end
	-- damp every pose parameter toward the current state's target: this is what
	-- makes walk->run->idle transitions glide instead of snap
	local T = POSES[self.state] or POSES.observe
	local P = self.P
	local k = math.min(1, dt * 3.0)
	for _, key in ipairs(POSE_KEYS) do
		P[key] += (T[key] - P[key]) * k
	end
	self.gait += ((self.movingFlag and 1 or 0) - self.gait) * math.min(1, dt * 4)
	self.phase += 2 * math.pi * P.freq * dt
	-- footstep on each cycle wrap while actually moving
	if self.gait > 0.5 and P.freq > 0.5 then
		local wrap = math.floor(self.phase / (2 * math.pi))
		if wrap ~= self.lastWrap then
			self.lastWrap = wrap
			if now - (self.lastStepT or 0) > 0.22 then
				self.lastStepT = now
				self.stepSound:Play()
			end
		end
	end
	-- close-range breathing while it hunts
	local breatheWanted = (self.state == "chase" or self.state == "strike") and self.nearDist < M.BreatheRange
	if breatheWanted and not self.breatheOn then
		self.breatheOn = true
		self.breatheSound:Play()
	elseif not breatheWanted and self.breatheOn then
		self.breatheOn = false
		self.breatheSound:Stop()
	end
	-- the eye glow is a chase-only accent
	self.eyeLight.Enabled = self.state == "chase" or self.state == "strike"
	self.eyeLight.Brightness = self.eyeLight.Enabled and 0.55 or 0
	self:poseRig()
end

-- compat: the old public tick
function Monster:update()
	self:think(0.2)
	self:integrate(1 / 30)
	self:animate(1 / 30)
end

function Monster:reset()
	self:hide()
	self.cooldownUntil = os.clock() + 90
	self.nextObserve = os.clock() + 60
	self.nextRoam = os.clock() + 40
	self.phase = 0
	self.gait = 0
	self.movingFlag = false
	self.moveTarget = nil
	self.strikeT = 0
	self.screamT = nil
end

function Monster:destroy()
	self.running = false
	self.model:Destroy()
end

return Monster
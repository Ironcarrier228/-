-- Blood (ModuleScript, ServerScriptService.Main.Blood)
-- v0.9: severe-wound state, server half. When a player's health drops below
-- Config.Blood.Threshold (25% of MaxHealth, with hysteresis so it does not flicker):
--   * a slight, server-authoritative slowdown (WalkSpeed * 0.9),
--   * a small dark-red drip ParticleEmitter on the character (never gory, low count),
--   * occasional floor decals under the feet while moving — capped per player
--     (Config.Blood.MaxDecals, FIFO) and auto-deleted after Config.Blood.DecalSeconds.
-- The camera sway / blur / vignette / heartbeat / breathing live on the client
-- (StarterPlayerScripts.Effects) and poll the humanoid directly, so no extra remotes
-- are needed. Everything here is cleaned up on death, revive, or leaving.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Blood = {}

local B = Config.Blood
local started = false

local BLOOD_TEX = "rbxasset://textures/particles/sparkles_main.dds" -- built-in, no downloads

-- [player] = { critical, emitter, decals = {part,...}, lastDecal, baseSpeed, conn, decalConn }
local states = {}
local decalFolder = nil

local function clearDecals(st)
	for _, d in ipairs(st.decals) do
		if d.Parent then
			d:Destroy()
		end
	end
	st.decals = {}
end

local function dropDecal(st, char)
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local vel = root.AssemblyLinearVelocity
	if Vector3.new(vel.X, 0, vel.Z).Magnitude < 2 then
		return -- only while actually moving
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -5, 0), params)
	if not hit then
		return
	end
	local r = 0.7 + math.random() * 0.8
	local d = Instance.new("Part")
	d.Name = "BB_BloodDecal"
	d.Shape = Enum.PartType.Cylinder
	d.Size = Vector3.new(0.04, r * 2, r * 2)
	d.CFrame = CFrame.new(hit.Position.X, hit.Position.Y + 0.04, hit.Position.Z)
		* CFrame.Angles(0, 0, math.pi / 2)
		* CFrame.Angles(0, math.random() * 6.28, 0)
	d.Color = Color3.fromRGB(96, 16, 14) -- dark, muted red: grim, never gory
	d.Material = Enum.Material.Glass
	d.Transparency = 0.45
	d.CanCollide = false
	d.CanQuery = false
	d.CanTouch = false
	d.CastShadow = false
	d.Parent = decalFolder
	table.insert(st.decals, d)
	-- FIFO cap + lifetime
	while #st.decals > B.MaxDecals do
		local old = table.remove(st.decals, 1)
		if old and old.Parent then
			old:Destroy()
		end
	end
	task.delay(B.DecalSeconds, function()
		if d.Parent then
			-- remove from the owner's list too (it may already be gone)
			for i, v in ipairs(st.decals) do
				if v == d then
					table.remove(st.decals, i)
					break
				end
			end
			d:Destroy()
		end
	end)
end

local function enterCritical(st, char, hum)
	if st.critical then
		return
	end
	st.critical = true
	char:SetAttribute("BB_Critical", true)
	if not st.baseSpeed then
		st.baseSpeed = hum.WalkSpeed
	end
	hum.WalkSpeed = st.baseSpeed * 0.9 -- slight slowdown, server-authoritative
	-- drip emitter on the root: small, dark, capped rate
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "BB_BloodDrip"
	pe.Texture = BLOOD_TEX
	pe.Color = ColorSequence.new(Color3.fromRGB(120, 20, 18), Color3.fromRGB(70, 12, 10))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.12), NumberSequenceKeypoint.new(1, 0.05) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.4, 0.9)
	pe.Speed = NumberRange.new(1, 3)
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.Acceleration = Vector3.new(0, -35, 0)
	pe.Rate = B.EmitRate
	pe.LightEmission = 0
	pe.Parent = char:FindFirstChild("HumanoidRootPart") or char
	st.emitter = pe
end

local function exitCritical(st, char, hum)
	if not st.critical then
		return
	end
	st.critical = false
	char:SetAttribute("BB_Critical", false)
	if st.baseSpeed and hum.Parent then
		hum.WalkSpeed = st.baseSpeed
	end
	st.baseSpeed = nil
	if st.emitter then
		if st.emitter.Parent then
			st.emitter:Destroy()
		end
		st.emitter = nil
	end
	clearDecals(st)
end

local function watch(player)
	if states[player] then
		return
	end
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	local st = { critical = false, decals = {}, lastDecal = 0 }
	states[player] = st
	st.conn = hum.HealthChanged:Connect(function(hp)
		if not st or not char.Parent then
			return
		end
		local maxHp = math.max(hum.MaxHealth, 1)
		local frac = hp / maxHp
		if hp <= 0 then
			exitCritical(st, char, hum)
			return
		end
		if frac <= B.Threshold then
			enterCritical(st, char, hum)
		elseif frac > B.Threshold + B.Hysteresis then
			exitCritical(st, char, hum)
		end
	end)
	-- decal drop loop: one cheap check per character every 1.5 s while critical
	st.decalConn = task.spawn(function()
		while st and char.Parent and hum.Parent and hum.Health > 0 do
			task.wait(1.5)
			if st.critical then
				dropDecal(st, char)
			end
		end
	end)
end

local function forget(player)
	local st = states[player]
	if not st then
		return
	end
	if st.conn then
		st.conn:Disconnect()
	end
	st.critical = false
	clearDecals(st)
	if st.emitter and st.emitter.Parent then
		st.emitter:Destroy()
	end
	st.emitter = nil
	states[player] = nil
end

function Blood.start(map)
	if started then
		return
	end
	started = true
	decalFolder = Instance.new("Folder")
	decalFolder.Name = "BB_Blood"
	decalFolder.Parent = map and map.root or workspace

	local function onAdded(p)
		watch(p)
		p.CharacterAdded:Connect(function()
			-- respawn / character swap: clear the old state, re-watch the new character
			forget(p)
			task.wait(0.5)
			watch(p)
		end)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		onAdded(p)
	end
	Players.PlayerAdded:Connect(onAdded)
	Players.PlayerRemoving:Connect(forget)
	print("[BlackBor] Blood: severe-wound tracking online (threshold " .. math.floor(B.Threshold * 100) .. "%)")
end

return Blood

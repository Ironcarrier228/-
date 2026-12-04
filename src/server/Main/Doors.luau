-- Doors (ModuleScript, ServerScriptService.Main.Doors)
-- v0.9: physical doors for every stilt house (parts tagged with the BB_Door attribute).
-- Open/close runs through a ProximityPrompt + TweenService rotation around the hinge
-- (deterministic, mobile-friendly), with creak/slam sounds, wobble when pushed and a
-- KICK-THROUGH when a player runs into a closed door fast enough.
-- Breaking is fully server-authoritative: the speed is read from the player's own
-- HumanoidRootPart on the server, so a client cannot fake it. A broken door becomes a
-- real physics object (Anchored = false, SetNetworkOwner to the nearest player), spawns
-- wood chips, and after DebrisSeconds it "sleeps" (Anchored = true) as a wreck.
-- Locked doors (attribute BB_DoorLocked) cannot be kicked or opened — meant for future
-- key mechanics; by default no house door is locked, so nothing can soft-lock a run.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
-- NOTE: Roblox has no CollisionGroup instances/services/enums — debris simply uses
-- default collisions (chips are small and short-lived, so chip-on-chip contact is fine).

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Audio = require(Shared:WaitForChild("Audio"))

local Doors = {}

local D = Config.Doors
local CHIPS_TEX = "rbxasset://textures/particles/sparkles_main.dds" -- built-in Roblox texture, no downloads

local active = {}
local chipFolder = nil

-- ===================== sounds (spatial, created on the fly) =====================
local function playAt(part, name, volMul, pitch)
	local id = Audio.id(name)
	if not id then
		return -- sound not imported yet: stay silent instead of spamming errors
	end
	local s = Instance.new("Sound")
	s.Name = "BB_DoorSound"
	s.SoundId = id
	s.Volume = (Config.SoundVolume[name] or 0.6) * (volMul or 1)
	s.PlaybackSpeed = pitch or 1
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMaxDistance = 110
	s.Parent = part
	s:Play()
	s.Ended:Connect(function()
		if s.Parent then
			s:Destroy()
		end
	end)
	task.delay(10, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

-- ===================== wood chips (particles + a few debris parts) =====================
local function woodChipsBurst(door)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "BB_Chips"
	pe.Texture = CHIPS_TEX
	pe.Color = ColorSequence.new(Color3.fromRGB(120, 92, 62), Color3.fromRGB(70, 52, 38))
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.04) })
	pe.Lifetime = NumberRange.new(0.35, 0.8)
	pe.Speed = NumberRange.new(6, 14)
	pe.SpreadAngle = Vector2.new(50, 50)
	pe.Acceleration = Vector3.new(0, -60, 0)
	pe.Rate = 0
	pe.Enabled = false
	pe.LightEmission = 0
	pe.Parent = door
	-- one-shot burst without EmitCount (ParticleEmitter has no such method — calling it
	-- would error): spike Rate briefly, then silence the emitter
	pe.Rate = (D.ChipCount + 3) * 8
	pe.Enabled = true
	task.delay(0.15, function()
		if pe.Parent then
			pe.Rate = 0
			pe.Enabled = false
		end
	end)
	task.delay(1.5, function()
		if pe.Parent then
			pe:Destroy()
		end
	end)
end

local function spawnChips(pos, count)
	if not chipFolder or not chipFolder.Parent then
		return
	end
	if #chipFolder:GetChildren() > 60 then
		return -- hard cap: debris never piles up
	end
	for _ = 1, count do
		local c = Instance.new("Part")
		c.Name = "DoorChip"
		c.Size = Vector3.new(0.22, 0.1, 0.5):Lerp(Vector3.new(0.5, 0.14, 0.16), math.random())
		c.CFrame = CFrame.new(pos + Vector3.new(math.random() - 0.5, math.random() * 1.5, math.random() - 0.5))
			* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		c.Color = Color3.fromRGB(96, 72, 50)
		c.Material = Enum.Material.Wood
		c.CanCollide = true
		c.Parent = chipFolder
		c.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 14, 6 + math.random() * 8, (math.random() - 0.5) * 14)
		c.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 12
		task.delay(12, function()
			if c.Parent then
				c:Destroy()
			end
		end)
	end
end

-- ===================== door state helpers =====================
-- CFrame of the door for a given swing angle (degrees) around the hinge
local function swungCF(st, angleDeg)
	return st.hingeCF * CFrame.Angles(0, math.rad(angleDeg), 0) * st.offsetCF
end

local function isLocked(st)
	return st.door:GetAttribute("BB_DoorLocked") == true
end

local function setClosed(st)
	st.open = false
	st.door.CanCollide = true
	if st.tween then
		st.tween:Cancel()
		st.tween = nil
	end
	st.door.CFrame = swungCF(st, 0)
	if st.prompt and st.prompt.Parent then
		st.prompt.ActionText = "Open"
		st.prompt.ObjectText = "Door"
	end
end

local function toggle(st, player)
	if st.broken or st.busy then
		return
	end
	if isLocked(st) then
		playAt(st.door, "BB_WoodHit", 0.45, 0.8)
		return
	end
	st.busy = true
	st.open = not st.open
	local target = st.open and st.openAngle or 0
	if st.prompt and st.prompt.Parent then
		st.prompt.ActionText = st.open and "Close" or "Open"
	end
	playAt(st.door, "BB_DoorCreak", 1, 0.92 + math.random() * 0.16)
	local tw = TweenService:Create(
		st.door,
		TweenInfo.new(st.open and 1.1 or 0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = swungCF(st, target) }
	)
	st.tween = tw
	tw.Completed:Connect(function()
		st.busy = false
		if not st.open and not st.broken then
			playAt(st.door, "BB_DoorSlam", 0.5, 1.05)
		end
	end)
	tw:Play()
end

-- damped-spring wobble around the current base angle (pushed by a player or a prop)
local function wobble(st, impulseDeg)
	if st.broken or st.busy or st.wobbling then
		return
	end
	local t = os.clock()
	if st.lastWobble and t - st.lastWobble < D.WobbleCooldown then
		return
	end
	st.lastWobble = t
	st.wobbling = true
	local base = st.open and st.openAngle or 0
	playAt(st.door, "BB_DoorCreak", 0.4, 1.12)
	task.spawn(function()
		local t0 = os.clock()
		local amp = math.clamp(math.abs(impulseDeg), 1.5, D.WobbleAngle)
		local sign = impulseDeg >= 0 and 1 or -1
		while os.clock() - t0 < 1.4 do
			if st.broken or not st.wobbling then
				break
			end
			local dt = os.clock() - t0
			if not st.busy then
				st.door.CFrame = swungCF(st, base + sign * amp * math.exp(-3.2 * dt) * math.sin(11 * dt))
			end
			RunService.Heartbeat:Wait()
		end
		st.wobbling = false
		if not st.busy and not st.broken then
			st.door.CFrame = swungCF(st, base)
		end
	end)
end

local function breakDoor(st, player, fromPos)
	if st.broken then
		return
	end
	st.broken = true
	st.open = false
	st.busy = false
	if st.tween then
		st.tween:Cancel()
		st.tween = nil
	end
	if st.prompt and st.prompt.Parent then
		st.prompt.ActionText = ""
		st.prompt.ObjectText = "Wrecked"
		st.prompt.Enabled = false
	end
	local door = st.door
	door.Anchored = false
	door.CanCollide = true
	local away = door.Position - fromPos
	away = Vector3.new(away.X, 0, away.Z)
	away = away.Magnitude > 0.5 and away.Unit or Vector3.new(0, 0, -1)
	door.AssemblyLinearVelocity = away * D.KickImpulse + Vector3.new(0, 5, 0)
	door.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 10
	if player and player.Parent then
		pcall(function()
			door:SetNetworkOwner(player)
		end)
	end
	playAt(door, "BB_DoorBreak", 1, 0.9 + math.random() * 0.2)
	woodChipsBurst(door)
	spawnChips(door.Position, D.ChipCount)
	-- after a while the wreck sleeps: anchored again, so it costs no physics
	task.delay(D.DebrisSeconds, function()
		if door.Parent then
			door.AssemblyLinearVelocity = Vector3.zero
			door.AssemblyAngularVelocity = Vector3.zero
			door.Anchored = true
		end
	end)
end

-- ===================== touch handling (wobble / kick-through) =====================
local function onTouched(st, otherPart)
	if st.broken or not st.door.Parent then
		return
	end
	local model = otherPart.Parent
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local vel
	local player = nil
	local isChar = false
	if humanoid and root and model:IsA("Model") then
		isChar = true
		vel = root.AssemblyLinearVelocity
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character == model then
				player = p
				break
			end
		end
	elseif otherPart:IsA("BasePart") then
		vel = otherPart.AssemblyLinearVelocity
	else
		return
	end
	local speed = vel.Magnitude
	if speed < 3 then
		return -- leaning against the door does nothing
	end
	if isChar and not st.open and not st.busy then
		local threshold = isLocked(st) and D.KickLockedSpeed or D.KickSpeed
		if speed >= threshold then
			breakDoor(st, player, st.door.Position)
			return
		end
	end
	if not st.busy and not st.open then
		-- wobble direction: push component along the door panel (hinge-local -Z swings it)
		local localVel = st.hingeCF:PointToObjectSpace(vel)
		local push = math.clamp(-localVel.Z * 0.5, -D.WobbleAngle, D.WobbleAngle)
		if math.abs(push) > 1 then
			wobble(st, push)
			if speed > 9 then
				playAt(st.door, "BB_WoodHit", 0.5, 1)
			end
		end
	end
end

-- ===================== public API =====================
function Doors.start(map)
	if not map or not map.root then
		return
	end
	chipFolder = Instance.new("Folder")
	chipFolder.Name = "DoorDebris"
	chipFolder.Parent = map.root

	local found = 0
	local seen = 0
	for _, d in ipairs(map.root:GetDescendants()) do
		seen += 1
		if seen % 500 == 0 then
			task.wait() -- never burn the whole execution budget in one sweep
		end
		if d:IsA("BasePart") and d:GetAttribute("BB_Door") then
			local hinge = d.Parent and d.Parent:FindFirstChild("DoorHinge")
			if hinge then
				found += 1
				local st = {
					door = d,
					hingeCF = hinge.CFrame,
					offsetCF = CFrame.new(d.Size.X / 2, d.Size.Y / 2 + 0.1, 0),
					openAngle = d:GetAttribute("BB_OpenAngle") or -100,
					open = false,
					broken = false,
					busy = false,
					wobbling = false,
				}
				active[d] = st
				setClosed(st)
				local pp = Instance.new("ProximityPrompt")
				pp.Name = "DoorPrompt"
				pp.ActionText = "Open"
				pp.ObjectText = "Door"
				pp.HoldDuration = 0
				pp.MaxActivationDistance = 9
				pp.RequiresLineOfSight = false
				pp.KeyboardKeyCode = Enum.KeyCode.E
				pp.GamepadKeyCode = Enum.KeyCode.ButtonX
				pp.Parent = d
				st.prompt = pp
				pp.Triggered:Connect(function(player)
					toggle(st, player)
				end)
				d.Touched:Connect(function(otherPart)
					local ok, err = pcall(onTouched, st, otherPart)
					if not ok then
						warn("[BlackBor] door touch error:", err)
					end
				end)
			else
				warn("[BlackBor] door without a hinge part:", d:GetFullName())
			end
		end
	end
	print("[BlackBor] Doors: " .. found .. " interactive doors online")
end

-- reset door states between matches (called from init on match end / map reset)
function Doors.reset()
	for _, st in pairs(active) do
		st.broken = false
		st.busy = false
		st.wobbling = false
		if st.tween then
			st.tween:Cancel()
			st.tween = nil
		end
		if st.door.Parent then
			st.door.Anchored = true
			st.door.CanCollide = true
			st.door.AssemblyLinearVelocity = Vector3.zero
			st.door.AssemblyAngularVelocity = Vector3.zero
			if st.prompt and st.prompt.Parent then
				st.prompt.Enabled = true
			end
			setClosed(st)
		end
	end
	if chipFolder and chipFolder.Parent then
		for _, c in ipairs(chipFolder:GetChildren()) do
			c:Destroy()
		end
	end
end

return Doors

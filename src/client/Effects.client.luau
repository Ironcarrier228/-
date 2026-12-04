-- Effects (LocalScript, StarterPlayerScripts.Effects)
-- v0.9: self-contained client atmosphere & feedback layer. Runs beside the main Client
-- script and shares nothing with it except the replicated remotes/attributes, so it can
-- never break the existing HUD. Responsibilities:
--   * severe-wound presentation (below Config.Blood.Threshold): red vignette pulsing with
--     the heartbeat, slight camera sway/tilt, soft blur, heartbeat + heavy breathing,
--     smooth fade in AND out (the server owns the slowdown and the blood particles),
--   * slip reaction: camera sway impulse + fall sounds when the server fires "slip",
--   * weather: localized rain cells that follow the camera (particles are client-side:
--     zero network, per-player cost caps), ground splashes, rain bed with an indoor
--     "muffled" variant, window droplets indoors, denser fog in the swamp region,
--   * wind sway: lantern glass / ferns / bushes tagged by the server (CollectionService)
--     sway only when near the local player — never a server or network cost,
--   * animation framework: Config.AnimIds variants (slip fall / get-up / hit) are played
--     through an AnimationController when IDs are configured; without IDs everything
--     degrades silently to camera/sound feedback.
-- Everything fades; nothing snaps; no effect is ever overly bright or gory.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Audio = require(Shared:WaitForChild("Audio"))

local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- a quick thunder-ish crack for cutscene beats (silent without an uploaded BB_Thunder)
local function playThunderNow(vol)
	local s = Audio.make("BB_Thunder", workspace, {})
	if s.SoundId == "" then
		s:Destroy()
		return
	end
	s.Volume = vol
	s.PlaybackSpeed = 0.9 + math.random() * 0.2
	s:Play()
	task.delay(4, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

-- ===================== tiny helpers =====================
local function newInstance(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props) do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local playerGui = player:WaitForChild("PlayerGui")

-- ===================== overlay UI (own ScreenGui, never blocks input) =====================
local gui = newInstance("ScreenGui", {
	Name = "BB_Effects",
	ResetOnSpawn = false,
	DisplayOrder = 1,
	IgnoreGuiInset = true,
}, playerGui)

-- red vignette for the severe-wound state (dark, muted — never gory)
local vignette = newInstance("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(96, 8, 6),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 1,
}, gui)
newInstance("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(1, 0.55),
	}),
}, vignette)
local vignette2 = newInstance("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(96, 8, 6),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 1,
}, gui)
newInstance("UIGradient", {
	Rotation = 0,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.25, 1),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(1, 0.55),
	}),
}, vignette2)

-- soft blur + color grade at very low health
local blur = newInstance("BlurEffect", { Name = "BB_WoundBlur", Size = 0, Enabled = false }, Lighting)
local grade = newInstance("ColorCorrectionEffect", {
	Name = "BB_WoundGrade",
	TintColor = Color3.fromRGB(255, 235, 235),
	Saturation = 0,
	Contrast = 0,
	Enabled = false,
}, Lighting)

-- window droplets (indoor rain): a few slow slides, cheap frames
local dropletsFolder = newInstance("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 2,
	Visible = false,
}, gui)
local droplets = {}
for i = 1, 7 do
	local xPix = math.random(4, 96)
	local d = newInstance("Frame", {
		Size = UDim2.new(0, 3, 0, 14 + i * 3),
		Position = UDim2.new(0, xPix, 0, -math.random(10, 90)),
		BackgroundColor3 = Color3.fromRGB(200, 215, 225),
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, dropletsFolder)
	newInstance("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
	table.insert(droplets, { frame = d, x = xPix, y = -math.random(10, 90), speed = 0.5 + math.random() * 1.4 })
end

-- ===================== sounds =====================
local soundBox = Instance.new("Folder")
soundBox.Name = "BB_EffectsSoundBox"
soundBox.Parent = workspace

local function loopSound(name)
	local id = Audio.id(name)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "BB_" .. name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.Parent = soundBox
	return s
end

local function oneShotSound(name)
	local id = Audio.id(name)
	if not id then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "BB_" .. name
	s.SoundId = id
	s.Looped = false
	s.Volume = 0
	s.Parent = soundBox
	return s
end

local heartbeat = loopSound("BB_Heartbeat")
local breathing = loopSound("BB_Breath")
local rainSound = loopSound("BB_Rain")
local rainMuffled = loopSound("BB_RainMuffled")
-- v0.9.5: intro cutscene car sounds (engine loop, tyre squeal); silent without ids
local engineSound = loopSound("BB_CarEngine")
local skidSound = loopSound("BB_CarSkid")
local forestRustle = loopSound("BB_ForestRustle")
-- v0.9.5: how deep we are under the canopy (0..1, eased); drives the fog, the
-- muffled rain and the rustle loop
local cutForestAmt = 0
local windSound = loopSound("BB_Wind")
local slipSound = oneShotSound("BB_Slip")
local fallSound = oneShotSound("BB_Fall")

-- the rain bed is positional at the camera: parent it to the rain cell (created below)
local rainCell = newInstance("Part", {
	Name = "BB_RainCell",
	Size = Vector3.new(150, 70, 150),
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	Transparency = 1,
}, workspace)
if rainSound then
	rainSound.Parent = rainCell
end
if rainMuffled then
	rainMuffled.Parent = rainCell
end
if windSound then
	windSound.Parent = rainCell
end

-- ===================== rain particles (localized cell around the camera) =====================
local SPARKLE_TEX = "rbxasset://textures/particles/sparkles_main.dds" -- built-in, always available
local rainCap = mobile and 200 or 460 -- hard particle caps, mobile-aware
local splashCap = mobile and 60 or 140

local rainEmitter = newInstance("ParticleEmitter", {
	Name = "BB_Rain",
	Texture = SPARKLE_TEX,
	Color = ColorSequence.new(Color3.fromRGB(170, 190, 205), Color3.fromRGB(120, 140, 160)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.07), NumberSequenceKeypoint.new(0.7, 0.05), NumberSequenceKeypoint.new(1, 0.02) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.6) }),
	Lifetime = NumberRange.new(0.9, 1.3),
	Speed = NumberRange.new(55, 75),
	SpreadAngle = Vector2.new(4, 4),
	Acceleration = Vector3.new(0, -30, 0),
	Rate = 0,
	Enabled = false,
	LightEmission = 0,
	LightInfluence = 0,
	ZOffset = 2,
}, rainCell)

local splashEmitter = newInstance("ParticleEmitter", {
	Name = "BB_Splash",
	Texture = SPARKLE_TEX,
	Color = ColorSequence.new(Color3.fromRGB(150, 170, 185)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.09), NumberSequenceKeypoint.new(1, 0.02) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
	Lifetime = NumberRange.new(0.25, 0.5),
	Speed = NumberRange.new(3, 7),
	SpreadAngle = Vector2.new(35, 35),
	Acceleration = Vector3.new(0, -40, 0),
	Rate = 0,
	Enabled = false,
	LightEmission = 0,
	LightInfluence = 0,
}, nil)

-- v0.9.3: ParticleEmitter has no WorldPosition — the splash rides on a hidden anchor
-- part that we teleport to the ground under the camera once per frame
local splashAnchor = newInstance("Part", {
	Name = "BB_SplashAnchor",
	Size = Vector3.new(0.2, 0.2, 0.2),
	Transparency = 1,
	Anchored = true,
	CanCollide = false,
	CanQuery = false,
	CanTouch = false,
	CFrame = CFrame.new(0, -200, 0),
}, workspace)
splashEmitter.Parent = splashAnchor

-- ===================== weather state =====================
-- `weather.intensity` eases toward `weather.target` so even a late join (or a phase
-- change received in one packet) fades its rain in/out smoothly instead of snapping.
local weather = { name = "clear", intensity = 0, target = 0, windSpeed = 0.2, windDir = 0 }
local indoor = false
local lastRateApply = 0

local function applyRainRates()
	local i = weather.intensity
	local target = math.floor(rainCap * i)
	rainEmitter.Rate = target
	rainEmitter.Enabled = target > 0
	splashEmitter.Rate = math.floor(splashCap * i)
	splashEmitter.Enabled = target > 0
	rainEmitter.Speed = NumberRange.new(45 + 30 * i, 65 + 35 * i)
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local fx = remotes:WaitForChild("Fx")

-- slip camera impulse (declared before the handlers so closures capture the local)
local slipImpulse = nil
-- forward declaration; the animation section fills it in
local playSlipAnims

-- v0.9.4: match-start cutscene cues (the cut_* kinds are fired by the server
-- IntroCut module; see ServerScriptService.Main.IntroCut). cutShake drives the
-- camera shake in updateCamera; cutFade drives the black-out overlay.
local cutShake = 0
local cutFade = false
local cutFadeFrame
-- v0.9.4: while the server runs the intro (player attribute "Cutscene"), the view
-- leaves first person and rides a scriptable chase cam behind BB_IntroCar, so the
-- explosion, the boarding and the monster chase are actually watchable. Restored
-- to first person when the attribute clears (the survivors wake up in the forest).
local cutCamWanted = false
local cutCamActive = false
-- v0.9.5: cabin <-> chase camera state (the C key flips cutWantChase while riding)
local cutWantChase = false
local cutCamBlend = 0
-- v0.9.5: C toggles the cabin view for the chase cam while riding
UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then
		return
	end
	if input.KeyCode ~= Enum.KeyCode.C then
		return
	end
	if cutCamWanted and player:GetAttribute("CutSeated") == true then
		cutWantChase = not cutWantChase
		if not cutWantChase then
			cutCamBlend = 0 -- ease back into the cabin instead of snapping
		end
	end
end)
local charHidden = false
local function setCharHidden(hidden)
	hidden = hidden == true
	if charHidden == hidden then
		return
	end
	charHidden = hidden
	local c = player.Character
	if not c then
		return
	end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = hidden and 1 or 0
		elseif d:IsA("Decal") then
			d.Transparency = hidden and 1 or 0
		end
	end
end
player.CharacterAdded:Connect(function()
	if charHidden then
		task.defer(setCharHidden, true)
	end
end)
player:GetAttributeChangedSignal("Cutscene"):Connect(function()
	cutCamWanted = player:GetAttribute("Cutscene") == true
	if not cutCamWanted then
		if cutCamActive then
			cutCamActive = false
			camera.CameraType = Enum.CameraType.Custom
			player.CameraMode = Enum.CameraMode.LockFirstPerson
		end
		cutWantChase = false
		cutCamBlend = 0
		setCharHidden(false)
	end
end)
local function updateCutCam(dt)
	if not cutCamWanted then
		return
	end
	local car = workspace:FindFirstChild("BB_IntroCar")
	if not car then
		return
	end
	if not cutCamActive then
		cutCamActive = true
		camera.CameraType = Enum.CameraType.Scriptable
	end
	-- v0.9.5: inside the van, the view rides the cabin instead of the chase cam.
	-- The server welded us to a seat and published the eye offset in chassis-local
	-- space ("CutSeatPos"); the C key toggles cabin <-> chase, the chase view eases
	-- back into the cabin so the cutaway never snaps. While seated the character is
	-- hidden — only the camera rides with the chassis (no per-frame rig writes).
	local inCar = player:GetAttribute("CutSeated") == true
	if cutWantChase and inCar then
		cutWantChase = false -- riding again: leave chase mode
	end
	if inCar and not cutWantChase then
		local seatPos = player:GetAttribute("CutSeatPos")
		if type(seatPos) == "vector" then
			local chassis = car.PrimaryPart
			if chassis then
				cutCamActive = true
				camera.CameraType = Enum.CameraType.Scriptable
				-- the welded passenger rig rides along hidden; the camera IS the view
				-- (no per-frame rig writes — the weld is server-side and physics-owned)
				setCharHidden(true)
				cutCamBlend = math.min(1, cutCamBlend + dt * 0.9)
				-- vibration: the engine shakes the cabin; it grows with speed.
				-- CFrame-only math: Vector3 * CFrame is not a CFrame product, so the
				-- eye offset is built as CFrame.new(seatPos) * jitter (Lerp wants CFrame)
				local vib = 0.018 + math.clamp(car:GetAttribute("Speed") or 0, 0, 60) / 60 * 0.02
				local eye = chassis.CFrame * CFrame.new(seatPos)
					* CFrame.new((math.random() - 0.5) * vib, (math.random() - 0.5) * vib, 0)
				camera.CFrame = camera.CFrame:Lerp(eye, cutCamBlend)
				return
			end
		end
	end
	-- the car's front faces local -Z: sit above and behind, looking where it drives
	local chase = car:GetPivot() * CFrame.new(0, 11, 26)
	camera.CFrame = camera.CFrame:Lerp(chase, math.min(1, dt * 3.5))
end
local function ensureCutFade()
	if cutFadeFrame and cutFadeFrame.Parent then
		return cutFadeFrame
	end
	local f = gui:FindFirstChild("BB_CutFade")
	if not f then
		f = Instance.new("Frame")
		f.Name = "BB_CutFade"
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = 50
		f.Visible = false
		f.Parent = gui
	end
	cutFadeFrame = f
	return f
end

fx.OnClientEvent:Connect(function(kind, arg)
	if kind == "cut_shake" then
		cutShake = math.max(cutShake, type(arg) == "number" and arg or 0.3)
	elseif kind == "cut_fade" then
		cutFade = true
		local f = ensureCutFade()
		if f then
			f.Visible = true
			TweenService:Create(f, TweenInfo.new(0.6), { BackgroundTransparency = 0 }):Play()
		end
	elseif kind == "cut_end" then
		cutFade = false
		local f = ensureCutFade()
		if f then
			TweenService:Create(f, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
			task.delay(1.4, function()
				if f.Parent and not cutFade then
					f.Visible = false
				end
			end)
		end
	elseif kind == "cut_explode" then
		cutShake = math.max(cutShake, 0.45)
		playThunderNow(0.32)
	elseif kind == "cut_boom" and type(arg) == "table" then
		-- v0.9.5: server explosion cue — the sound lands after a distance delay
		-- (speed of sound), the shake scales with power and falls off with distance
		local power = tonumber(arg.power) or 1
		local radius = tonumber(arg.radius) or 24
		local pos = arg.pos
		local dist = 1e6
		if type(pos) == "vector" and camera then
			dist = (camera.CFrame.Position - pos).Magnitude
		end
		local near = math.clamp(1 - dist / (radius * 6), 0.05, 1)
		task.delay(dist / 343, function()
			local s = oneShotSound("BB_Thunder")
			if s then
				s.Volume = math.clamp((Config.SoundVolume.BB_Thunder or 0.85) * (0.55 + power * 0.35) * near, 0.05, 1)
				s.PlaybackSpeed = 0.72 + 0.3 * (1 - math.clamp(power / 2, 0, 1))
				s:Play()
				task.delay(6, function()
					if s.Parent then
						s:Destroy()
					end
				end)
			end
		end)
		cutShake = math.max(cutShake, (0.35 + power * 0.55) * near)
	elseif kind == "cut_crash" then
		cutShake = math.max(cutShake, 0.55)
		playThunderNow(0.45)
		if rainSound then
			rainSound.PlaybackSpeed = 1.15
		end
	elseif kind == "cut_car" then
		if rainSound then
			rainSound.PlaybackSpeed = 1.1
		end
	elseif kind == "cut_board" then
		if playSlipAnims then
			playSlipAnims(0.75)
		end
	elseif kind == "cut_chase" then
		playThunderNow(0.25)
		if rainSound then
			rainSound.PlaybackSpeed = 1.25
		end
	elseif kind == "cut_engine" then
		-- v0.9.5: engine loop on/off + pitch that follows the van's speed attribute
		if engineSound then
			engineSound.Volume = arg == true and (Config.SoundVolume.BB_CarEngine or 0.7) or 0
			if arg == true then
				engineSound:Play()
			end
		end
	elseif kind == "cut_skid" then
		-- v0.9.5: tyre squeal on/off (the server says when the drift is on)
		if skidSound then
			skidSound.Volume = arg == true and (Config.SoundVolume.BB_CarSkid or 0.8) or 0
			if arg == true then
				skidSound:Play()
			end
		end
	elseif kind == "cut_forest" then
		-- v0.9.5: entering the tree line — rustle; the fog/rain/rustle amounts
		-- ease in RenderStepped (cutForestAmt), one-shot crack here
		player:SetAttribute("CutForest", arg == true)
		local s = oneShotSound("BB_Rustle")
		if s and s.SoundId ~= "" then
			s.Volume = (Config.SoundVolume.BB_Rustle or 0.7) * 0.8
			s.PlaybackSpeed = 0.85 + math.random() * 0.2
			s:Play()
			task.delay(4, function()
				if s.Parent then
					s:Destroy()
				end
			end)
		end
	elseif kind == "weather" and type(arg) == "table" then
		weather.name = arg.name or weather.name
		weather.target = arg.intensity or 0
		weather.windSpeed = arg.windSpeed or weather.windSpeed
		weather.windDir = arg.windDir or weather.windDir
	elseif kind == "slip" and type(arg) == "table" then
		-- camera sway + sounds; the server already applied PlatformStand/FallingDown
		slipImpulse = { t = 0, dur = math.clamp((arg.fall or 1.4) + 0.6, 1, 3), power = 0.5 + math.random() * 0.4 }
		if slipSound then
			slipSound.Volume = Config.SoundVolume.BB_Slip or 0.6
			slipSound.PlaybackSpeed = 0.9 + math.random() * 0.25
			slipSound:Play()
		end
		if fallSound then
			task.delay(0.25, function()
				if fallSound then
					fallSound.Volume = Config.SoundVolume.BB_Fall or 0.7
					fallSound.PlaybackSpeed = 0.9 + math.random() * 0.2
					fallSound:Play()
				end
			end)
		end
		playSlipAnims(arg.fall or 1.4) -- no-op without configured animation IDs
	end
end)

-- ===================== animation framework (silent without configured IDs) =====================
local animator = nil
local function ensureAnimator(char)
	if not char then
		return nil
	end
	if not animator or animator.Parent ~= char then
		animator = char:FindFirstChildOfClass("AnimationController")
		if not animator then
			animator = Instance.new("AnimationController")
			animator.Name = "BB_Anims"
			animator.Parent = char
		end
	end
	return animator
end

local function playVariant(listName, priority)
	local list = Config.AnimIds and Config.AnimIds[listName]
	if type(list) ~= "table" or #list == 0 then
		return -- no assets configured: camera/sound feedback carries the moment instead
	end
	local char = player.Character
	local anim = ensureAnimator(char)
	if not anim then
		return
	end
	local id = list[math.random(1, #list)] -- several variants: nobody moves identically twice
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local ok, track = pcall(function()
		return anim:LoadAnimation(animation)
	end)
	if ok and track then
		track.Priority = priority or Enum.AnimationPriority.Action
		track:Play()
		task.delay(2.5, function()
			pcall(function()
				track:Stop(0.3)
			end)
		end)
	end
end

-- fall/get-up variants, called from the Fx handler above
playSlipAnims = function(fallDur)
	playVariant("slipFall", Enum.AnimationPriority.Action3)
	task.delay(fallDur, function()
		playVariant("slipGetUp", Enum.AnimationPriority.Action2)
	end)
end

-- ===================== severe-wound state =====================
local wound = 0 -- 0..1, eased
local heartPhase = 0

local function updateWound(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local target = 0
	if hum and hum.Health > 0 then
		local frac = hum.Health / math.max(hum.MaxHealth, 1)
		if frac <= Config.Blood.Threshold then
			target = math.clamp((Config.Blood.Threshold - frac) / Config.Blood.Threshold, 0, 1)
		end
	end
	-- smooth fade in AND out
	wound += (target - wound) * math.min(1, dt * 2)
	if wound < 0.01 then
		wound = 0
	end

	-- vignette pulses with the heartbeat, faster and stronger as the wound deepens
	local bpm = 1.1 + wound * 1.5
	heartPhase += dt * bpm
	local pulse = (math.sin(heartPhase * math.pi * 2) + 1) / 2
	pulse = pulse ^ 2
	local vigAlpha = wound * (0.22 + 0.3 * pulse)
	vignette.BackgroundTransparency = 1 - vigAlpha
	vignette2.BackgroundTransparency = 1 - vigAlpha * 0.8

	-- blur + grade only at the deepest wounds (never blinding, never gory)
	local deep = math.clamp((wound - 0.55) / 0.45, 0, 1)
	blur.Enabled = deep > 0.02
	blur.Size = deep * 5
	grade.Enabled = deep > 0.02
	grade.Saturation = -deep * 0.25
	grade.Contrast = deep * 0.12

	-- heartbeat + heavy breathing audio
	if heartbeat then
		local wantVol = wound > 0.05 and (Config.SoundVolume.BB_Heartbeat or 0.7) * (0.3 + 0.7 * wound) or 0
		heartbeat.Volume += (wantVol - heartbeat.Volume) * math.min(1, dt * 3)
		if wound > 0.05 and not heartbeat.IsPlaying and heartbeat.Volume > 0.02 then
			heartbeat.PlaybackSpeed = 0.9 + wound * 0.35
			heartbeat:Play()
		elseif wound <= 0.05 and heartbeat.IsPlaying and heartbeat.Volume < 0.03 then
			heartbeat:Stop()
		end
	end
	if breathing then
		local wantVol = wound > 0.3 and (Config.SoundVolume.BB_Breath or 0.5) * ((wound - 0.3) / 0.7) or 0
		breathing.Volume += (wantVol - breathing.Volume) * math.min(1, dt * 2)
		if wound > 0.3 and not breathing.IsPlaying and breathing.Volume > 0.02 then
			breathing.PlaybackSpeed = 0.85 + wound * 0.3
			breathing:Play()
		elseif wound <= 0.3 and breathing.IsPlaying and breathing.Volume < 0.03 then
			breathing:Stop()
		end
	end
	return wound
end

-- ===================== wind sway (tagged instances near the player) =====================
local swayEntries = {} -- [inst] = { kind, pivotPos, baseCF/basePivot, amp, phase }
local swayList = {}    -- array form for fast iteration

local function scanSway()
	local tags = { BB_SwayLantern = true, BB_SwayFern = true, BB_SwayBush = true }
	local seen = {}
	for tag in pairs(tags) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inst.Parent then
				seen[inst] = tag
				if not swayEntries[inst] then
					local amp = 2
					if inst:IsA("BasePart") then
						amp = inst:GetAttribute("BB_SwayAmp") or 2
						-- lanterns hang from their top; plants bend from their base
						local pivot = tag == "BB_SwayLantern"
							and inst.CFrame * CFrame.new(0, inst.Size.Y / 2, 0)
							or inst.CFrame * CFrame.new(0, -inst.Size.Y / 2, 0)
						swayEntries[inst] = {
							kind = tag,
							pivotPos = pivot.Position,
							baseCF = inst.CFrame,
							amp = amp,
							phase = math.random() * 6.28,
						}
					elseif inst:IsA("Model") then
						amp = inst:GetAttribute("BB_SwayAmp") or 2
						local pv = inst:GetPivot()
						swayEntries[inst] = {
							kind = tag,
							pivotPos = pv.Position + Vector3.new(0, 0.2, 0),
							basePivot = pv,
							amp = amp,
							phase = math.random() * 6.28,
						}
					end
					table.insert(swayList, inst)
				end
			end
		end
	end
	-- drop entries whose instance disappeared (unstreamed / destroyed)
	local kept = {}
	for _, inst in ipairs(swayList) do
		local e = swayEntries[inst]
		if e and inst.Parent and seen[inst] == e.kind then
			table.insert(kept, inst)
		else
			swayEntries[inst] = nil
		end
	end
	swayList = kept
end

local function updateSway(t)
	local camPos = camera.CFrame.Position
	local windSpeed = workspace:GetAttribute("BB_WindSpeed") or 0.15
	local windDir = workspace:GetAttribute("BB_WindDir") or 0
	local wx, wz = math.cos(windDir), math.sin(windDir)
	local budget = mobile and 30 or 60
	local updated = 0
	for _, inst in ipairs(swayList) do
		if updated >= budget then
			break
		end
		local e = swayEntries[inst]
		if e then
			local pos
			if inst:IsA("Model") then
				pos = inst:GetPivot().Position
			else
				pos = inst.Position
			end
			if (pos - camPos).Magnitude < 150 then
				local speedMul = e.kind == "BB_SwayFern" and 1.7 or (e.kind == "BB_SwayBush" and 1.2 or 1)
				local w = math.clamp(windSpeed, 0.08, 1)
				local a1 = math.sin(t * 1.6 * speedMul + e.phase)
				local a2 = math.sin(t * 3.7 * speedMul + e.phase * 1.7) * 0.4
				local amp = math.rad(e.amp * w) * (a1 + a2)
				local ax = -wz * amp
				local az = wx * amp
				if inst:IsA("BasePart") then
					inst.CFrame = CFrame.new(e.pivotPos) * CFrame.Angles(ax, 0, az) * CFrame.new(-e.pivotPos) * e.baseCF
				elseif e.basePivot then
					local rot = CFrame.Angles(ax, 0, az)
					inst:PivotTo(CFrame.new(e.pivotPos) * rot * CFrame.new(-e.pivotPos) * e.basePivot)
				end
				updated += 1
			end
		end
	end
end

-- hoisted raycast params: reused tables, zero per-frame allocation
local splashExclude = {}
local splashParams = RaycastParams.new()
splashParams.FilterType = Enum.RaycastFilterType.Exclude
splashParams.FilterDescendantsInstances = splashExclude
local indoorExclude = {}
local indoorParams = RaycastParams.new()
indoorParams.FilterType = Enum.RaycastFilterType.Exclude
indoorParams.FilterDescendantsInstances = indoorExclude

-- ===================== main loops =====================
task.spawn(function()
	scanSway()
	while true do
		task.wait(4)
		scanSway()
	end
end)

task.spawn(function()
	-- indoor detection + zone fog + late-join weather sync, 2 Hz — cheap
	while true do
		task.wait(0.5)
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			-- indoors? raycast up from the head (hoisted params)
			table.clear(indoorExclude)
			table.insert(indoorExclude, char)
			local hit = workspace:Raycast(root.Position + Vector3.new(0, 1.5, 0), Vector3.new(0, 26, 0), indoorParams)
			indoor = hit ~= nil
			-- droplets on glass when it rains and we are under cover
			dropletsFolder.Visible = indoor and weather.intensity > 0.25
		end
		-- late joiners / reconnects: the server publishes its blended state as attributes
		local attrI = workspace:GetAttribute("BB_RainIntensity")
		if type(attrI) == "number" and math.abs(attrI - weather.target) > 0.01 then
			weather.target = attrI
			weather.name = workspace:GetAttribute("BB_WeatherName") or weather.name
		end
		-- swamp fog: the server publishes its blended fog; the client thickens it locally
		-- in the swamp region (per-player Lighting, never replicates back)
		local serverFog = workspace:GetAttribute("BB_FogEnd")
		if type(serverFog) == "number" then
			local fogEnd = serverFog
			if char then
				local p = char:GetPivot().Position
				local sw = Config.MapSwamp
				if math.abs(p.X - sw.center.X) < sw.size.X / 2 + 20 and math.abs(p.Z - sw.center.Z) < sw.size.Y / 2 + 20 then
					fogEnd = fogEnd * 0.55 -- denser fog deep in the swamp
				end
				-- v0.9.5: intro drive — the canopy closes in ahead of the tree line
				-- (cutForestAmt eases with the cut_forest cue), fog and mood thicken
				if cutCamWanted and cutForestAmt > 0.01 then
					fogEnd = fogEnd * (1 - cutForestAmt * 0.5)
				end
			end
			Lighting.FogEnd = fogEnd
			local fs = workspace:GetAttribute("BB_FogStart")
			if type(fs) == "number" then
				Lighting.FogStart = fs
			end
		end
	end
end)

local lastSwayUpdate = 0
RunService.RenderStepped:Connect(function(dt)
	local t = os.clock()
	-- v0.9.4: cutscene chase cam first, so everything below (shake, slip) stacks on top
	updateCutCam(dt)
	-- v0.9.5: canopy depth eases toward the server's cut_forest flag
	local forestWant = (cutCamWanted and player:GetAttribute("CutForest") == true) and 1 or 0
	cutForestAmt += (forestWant - cutForestAmt) * math.min(1, dt * 0.7)
	if cutForestAmt < 0.005 and forestWant == 0 then
		cutForestAmt = 0
	end
	-- ease the rain intensity toward the server target (smooth on every client)
	if math.abs(weather.target - weather.intensity) > 0.005 then
		weather.intensity += (weather.target - weather.intensity) * math.min(1, dt * 0.35)
		if t - lastRateApply > 0.25 then
			lastRateApply = t
			applyRainRates()
		end
	end
	-- keep the rain cell glued to the camera (one part, one CFrame write per frame)
	rainCell.CFrame = CFrame.new(camera.CFrame.Position)
	-- splash plane rides the cell, snapped to the ground under the camera
	table.clear(splashExclude)
	table.insert(splashExclude, rainCell)
	local ch = player.Character
	if ch then
		table.insert(splashExclude, ch)
	end
	local hit = workspace:Raycast(camera.CFrame.Position + Vector3.new(0, 6, 0), Vector3.new(0, -80, 0), splashParams)
	splashAnchor.CFrame = hit and CFrame.new(camera.CFrame.Position.X, hit.Position.Y, camera.CFrame.Position.Z) or CFrame.new(0, -200, 0)

	-- severe wound presentation: we multiply the final CFrame, so this never fights the
	-- main script's CameraOffset lerp (that one moves the rig, this moves the view)
	local w = updateWound(dt)
	if w > 0.02 then
		local sway = math.sin(t * 1.7) * 0.05 * w + math.sin(t * 0.9 + 1.3) * 0.04 * w
		local roll = math.sin(t * 1.1 + 0.5) * 1.1 * w
		camera.CFrame = camera.CFrame * CFrame.new(sway * 0.4, sway * 0.25, 0) * CFrame.Angles(0, 0, math.rad(roll))
	end

	-- v0.9.3: the downed pose is sold by the view — the camera lies on its side
	-- (Motor6D.C0 is read-only in the current client, so the server can't tilt the rig)
	if player:GetAttribute("Pose") == "downed" then
		camera.CFrame = camera.CFrame * CFrame.Angles(math.rad(74), 0, math.rad(6))
	end

	-- v0.9.4: cutscene shake — a decaying random offset, applied after the
	-- head-bob/pose work and before the slip impulse
	if cutShake > 0.001 then
		cutShake *= math.exp(-2.4 * dt)
		if cutShake < 0.004 then
			cutShake = 0
		end
		camera.CFrame = camera.CFrame * CFrame.new(
			(math.random() - 0.5) * cutShake,
			(math.random() - 0.5) * cutShake,
			0
		) * CFrame.Angles(0, 0, (math.random() - 0.5) * cutShake * 0.5)
	end

	-- slip impulse: a short, damped camera kick on top of everything
	if slipImpulse then
		slipImpulse.t += dt
		local k = 1 - (slipImpulse.t / slipImpulse.dur)
		if k <= 0 then
			slipImpulse = nil
		else
			local p = slipImpulse.power * k * k
			local sx = math.sin(slipImpulse.t * 22) * 0.5 * p
			local sy = math.sin(slipImpulse.t * 17 + 1) * 0.4 * p
			local roll = math.sin(slipImpulse.t * 13) * 7 * p
			camera.CFrame = camera.CFrame * CFrame.new(sx, sy, 0) * CFrame.Angles(0, 0, math.rad(roll))
		end
	end

	-- rain audio: outdoor bed vs muffled indoor, volume follows intensity.
	-- v0.9.5: during the intro, the canopy (cut_forest) muffles the rain and the
	-- van cabin damps it further while riding.
	if rainSound and rainMuffled then
		local canopy = cutCamWanted and player:GetAttribute("CutForest") == true
		local rideDamp = player:GetAttribute("CutSeated") == true and 0.5 or 1
		local targetOut = (indoor and 0 or (Config.SoundVolume.BB_Rain or 0.5) * weather.intensity) * (canopy and 0.3 or 1) * rideDamp
		local targetIn = (indoor and (Config.SoundVolume.BB_RainMuffled or 0.32) * weather.intensity or 0) * rideDamp
		rainSound.Volume += (targetOut - rainSound.Volume) * math.min(1, dt * 1.5)
		rainMuffled.Volume += (targetIn - rainMuffled.Volume) * math.min(1, dt * 1.5)
		if not rainSound.IsPlaying and rainSound.Volume > 0.02 then
			rainSound:Play()
		end
		if not rainMuffled.IsPlaying and rainMuffled.Volume > 0.02 then
			rainMuffled:Play()
		end
	end
	-- v0.9.5: engine pitch follows the van's speed attribute; the squeal fades out
	-- when the skid cue goes off; the forest rustle breathes under the canopy
	if cutCamWanted then
		local car2 = workspace:FindFirstChild("BB_IntroCar")
		if engineSound and engineSound.IsPlaying then
			local spd = car2 and (car2:GetAttribute("Speed") or 0) or 0
			local pitch = 0.85 + math.clamp(spd, 0, 55) / 55 * 0.55
			engineSound.PlaybackSpeed += (pitch - engineSound.PlaybackSpeed) * math.min(1, dt * 4)
		end
		if skidSound and skidSound.IsPlaying then
			if not car2 or car2:GetAttribute("Skid") ~= true then
				skidSound.Volume *= math.exp(-8 * dt)
				if skidSound.Volume < 0.02 then
					skidSound.Volume = 0
					skidSound:Stop()
				end
			else
				skidSound.PlaybackSpeed = 0.92 + math.random() * 0.16
			end
		end
		if cutForestAmt and player:GetAttribute("CutForest") == true and cutForestAmt > 0 then
			local s = forestRustle
			if s then
				local target = (Config.SoundVolume.BB_ForestRustle or 0.5) * cutForestAmt * 0.5
				s.Volume += (target - s.Volume) * math.min(1, dt * 2)
				if not s.IsPlaying and s.Volume > 0.02 then
					s.PlaybackSpeed = 0.85 + math.random() * 0.3
					s:Play()
				end
			end
		elseif forestRustle and forestRustle.Volume > 0.02 then
			forestRustle.Volume *= math.exp(-2 * dt)
		end
	end
	if windSound then
		local target = (Config.SoundVolume.BB_Wind or 0.4) * math.clamp((workspace:GetAttribute("BB_WindSpeed") or 0) * 0.8, 0, 1) * (indoor and 0.3 or 1)
		windSound.Volume += (target - windSound.Volume) * math.min(1, dt)
		if not windSound.IsPlaying and windSound.Volume > 0.02 then
			windSound:Play()
		end
	end

	-- wind sway at ~15 Hz
	if t - lastSwayUpdate > 0.066 then
		lastSwayUpdate = t
		updateSway(t)
	end
end)

-- droplets slide down the "glass" when indoors
RunService.Heartbeat:Connect(function(dt)
	if not dropletsFolder.Visible then
		return
	end
	local vpY = camera.ViewportSize.Y
	for _, d in ipairs(droplets) do
		d.y += d.speed * dt * 60
		if d.y > vpY + 20 then
			d.y = -math.random(10, 90)
			d.x = math.random(4, 96)
		end
		d.frame.Position = UDim2.new(0, d.x, 0, d.y)
	end
end)

-- hit reaction anims (no-op without configured IDs)
fx.OnClientEvent:Connect(function(kind)
	if kind == "hit" then
		playVariant("hitReact", Enum.AnimationPriority.Action4)
	end
end)

player.CharacterAdded:Connect(function(char)
	ensureAnimator(char)
end)

print("[BlackBor] Effects: client atmosphere layer online")

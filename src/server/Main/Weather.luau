-- Weather (ModuleScript, ServerScriptService.Main.Weather)
-- v0.9: server-authoritative weather state machine (clear / overcast / fog / drizzle /
-- rain / storm). Every phase lasts MinDuration..MaxDuration seconds and blends into the
-- next one over Transition seconds — nothing ever snaps. The server owns the shared
-- state (Lighting fog, Atmosphere, wind, puddles, thunder) and broadcasts the locked
-- phase to clients once per transition, so each client can start/stop its own
-- localized rain cells around the camera (particles stay client-side: zero network,
-- perfect localization, per-player cost cap).
--
-- Also drives workspace.GlobalWind (gusts) so Terrain grass, clouds and particles move,
-- and publishes BB_WindSpeed / BB_WindDir attributes for the Props sway system.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Audio = require(Shared:WaitForChild("Audio"))

local Weather = {}

local W = Config.Weather
local States = W.States

local current = 1      -- index into States
local fromState = States[1]
local toState = States[1]
local blend = 1        -- 0..1 progress of the current transition
local phaseEnd = 0     -- os.clock() when the current phase must end
local nextThunder = 0
local puddles = {}     -- live puddle parts
local puddleSpots = {} -- candidate XZ spots along trails / landmarks
local spotCursor = 0
local map = nil
local weatherFolder = nil
local R = nil
local started = false

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function blendState(a, b, t)
	return {
		name = t < 0.5 and a.name or b.name,
		intensity = lerp(a.intensity, b.intensity, t),
		fog = { lerp(a.fog[1], b.fog[1], t), lerp(a.fog[2], b.fog[2], t) },
		clouds = lerp(a.clouds, b.clouds, t),
		wind = lerp(a.wind, b.wind, t),
	}
end

-- ===================== atmosphere & fog =====================
local function ensureAtmosphere()
	local atm = Lighting:FindFirstChild("BB_Atmosphere")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Name = "BB_Atmosphere"
		atm.Density = 0.3
		atm.Haze = 1.2
		atm.Color = Color3.fromRGB(160, 170, 180)
		atm.Decay = Color3.fromRGB(80, 90, 100)
		atm.Glare = 0.2
		atm.Offset = 0.25
		atm.Parent = Lighting
	end
	return atm
end

local function applyVisuals(st)
	Lighting.FogStart = st.fog[1]
	Lighting.FogEnd = st.fog[2]
	local atm = ensureAtmosphere()
	atm.Density = 0.18 + st.clouds * 0.3 + st.intensity * 0.12
	atm.Haze = 0.8 + st.clouds * 1.6
	-- overcast/storm: slightly colder, dimmer ambient so lamps read better through the fog
	local dim = st.clouds * 0.35 + st.intensity * 0.15
	Lighting.OutdoorAmbient = Color3.new(
		lerp(0.106, 0.07, dim),
		lerp(0.126, 0.085, dim),
		lerp(0.153, 0.1, dim)
	)
	Lighting.Brightness = lerp(1.4, 1.1, dim)
end

-- ===================== wind =====================
local windDir = math.rad(35)
local function applyWind(st, t)
	-- slow directional drift + gusts on top of the base wind
	windDir += math.sin(t * 0.05) * 0.0004
	local gust = 0.75 + 0.25 * math.sin(t * 0.9) + 0.12 * math.sin(t * 2.3 + 1.7)
	local speed = st.wind * 14 * gust
	workspace.GlobalWind = Vector3.new(math.cos(windDir) * speed, 0, math.sin(windDir) * speed)
	workspace:SetAttribute("BB_WindSpeed", st.wind * gust)
	workspace:SetAttribute("BB_WindDir", windDir)
end

-- ===================== puddles =====================
local function groundYAt(x, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	return hit and hit.Position.Y or nil
end

local function buildPuddleSpots()
	-- candidate spots: along the trails and around the landmarks, never in the swamp water
	local spots = {}
	for _, name in ipairs({ "road", "detour", "oldRoad", "toVillage", "caveDetour" }) do
		local t = Config.Trails[name]
		if t then
			for i = 1, #t - 1 do
				for k = 0, 3 do
					local p = t[i]:Lerp(t[i + 1], (k + 0.5) / 4)
					table.insert(spots, p)
				end
			end
		end
	end
	for _, lm in ipairs(Config.MapLandmarks) do
		table.insert(spots, lm.pos)
	end
	return spots
end

local function ensurePuddles(intensity)
	local want = intensity >= 0.3 and math.floor(W.PuddleMax * math.min(1, intensity * 1.4)) or 0
	-- fade in new puddles (a rotating cursor walks the candidate spots)
	local attempts = 0
	while #puddles < want and attempts < #puddleSpots do
		attempts += 1
		spotCursor = (spotCursor % #puddleSpots) + 1
		local p = puddleSpots[spotCursor]
		local y = groundYAt(p.X + math.random() * 4 - 2, p.Z + math.random() * 4 - 2)
		if y and y > -2 then
			local r = 1.2 + math.random() * 2.2
			local pd = Instance.new("Part")
			pd.Name = "BB_Puddle"
			pd.Shape = Enum.PartType.Cylinder
			pd.Size = Vector3.new(0.06, r * 2, r * 2)
			pd.CFrame = CFrame.new(p.X, y + 0.06, p.Z) * CFrame.Angles(0, 0, math.pi / 2) * CFrame.Angles(0, math.random() * 6, 0)
			pd.Color = Color3.fromRGB(28, 34, 40)
			pd.Material = Enum.Material.Glass
			pd.Transparency = 1
			pd.CanCollide = false
			pd.CanQuery = false
			pd.CanTouch = false
			pd.CastShadow = false
			pd.Reflectance = W.WetReflectance
			pd.Parent = weatherFolder
			table.insert(puddles, pd)
			local tw = TweenService:Create(pd, TweenInfo.new(4), { Transparency = 0.35 })
			tw:Play()
		end
	end
	-- fade out / remove extras
	while #puddles > want do
		local pd = table.remove(puddles)
		if pd then
			local tw = TweenService:Create(pd, TweenInfo.new(4), { Transparency = 1 })
			tw.Completed:Connect(function()
				if pd.Parent then
					pd:Destroy()
				end
			end)
			tw:Play()
		end
	end
end

-- ===================== thunder =====================
local function maybeThunder(st, t)
	if st.intensity < 0.9 or t < nextThunder then
		return
	end
	nextThunder = t + 25 + math.random() * 45
	local a = math.random() * math.pi * 2
	local r = 220 + math.random() * 220
	local pos = Vector3.new(math.cos(a) * r, 120, math.sin(a) * r - 60)
	local anchor = Instance.new("Part")
	anchor.Name = "BB_ThunderPoint"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Position = pos
	anchor.Parent = workspace
	local id = Audio.id("BB_Thunder")
	if id then
		local s = Instance.new("Sound")
		s.SoundId = id
		s.Volume = Config.SoundVolume.BB_Thunder or 0.85
		s.PlaybackSpeed = 0.85 + math.random() * 0.3
		s.RollOffMode = Enum.RollOffMode.Linear
		s.RollOffMaxDistance = 900
		s.Parent = anchor
		s:Play()
		s.Ended:Connect(function()
			if anchor.Parent then
				anchor:Destroy()
			end
		end)
		task.delay(12, function()
			if anchor.Parent then
				anchor:Destroy()
			end
		end)
	end
	-- a brief lightning-ish flash in the ambient (subtle, never blinding)
	local baseB = Lighting.Brightness
	local flash = TweenService:Create(Lighting, TweenInfo.new(0.12), { Brightness = baseB + 0.5 })
	flash.Completed:Connect(function()
		TweenService:Create(Lighting, TweenInfo.new(0.7), { Brightness = baseB }):Play()
	end)
	flash:Play()
end

-- ===================== main loop =====================
local function pickNext()
	-- weather flows: clear <-> overcast <-> fog <-> drizzle <-> rain <-> storm,
	-- never jumping straight from clear to storm
	local order = { clear = 1, overcast = 2, fog = 2, drizzle = 3, rain = 4, storm = 5 }
	local curName = States[current].name
	local curRank = order[curName] or 2
	local options = {}
	for i, s in ipairs(States) do
		local rank = order[s.name] or 2
		if math.abs(rank - curRank) <= 1 and i ~= current then
			table.insert(options, i)
		end
	end
	if #options == 0 then
		options = { (current % #States) + 1 }
	end
	return options[math.random(1, #options)]
end

function Weather.start(gameMap, remotes)
	if started then
		return
	end
	started = true
	map = gameMap
	R = remotes
	weatherFolder = Instance.new("Folder")
	weatherFolder.Name = "BB_Weather"
	weatherFolder.Parent = map.root
	puddleSpots = buildPuddleSpots()
	current = math.random(1, 3) -- always start calm-ish: clear / overcast / fog
	fromState = States[current]
	toState = States[current]
	blend = 1
	phaseEnd = os.clock() + W.MinDuration + math.random() * (W.MaxDuration - W.MinDuration)
	applyVisuals(fromState)

	task.spawn(function()
		local lastPuddleCheck = 0
		while true do
			task.wait(0.5)
			local t = os.clock()
			-- advance the transition blend
			if blend < 1 then
				blend = math.min(1, blend + 0.5 / W.Transition)
			end
			local st = blend < 1 and blendState(fromState, toState, blend) or toState
			applyVisuals(st)
			applyWind(st, t)
			-- published for the clients: late joiners sync, the Effects layer reads the
			-- blended fog to thicken it locally in the swamp, droplets follow intensity
			workspace:SetAttribute("BB_FogStart", st.fog[1])
			workspace:SetAttribute("BB_FogEnd", st.fog[2])
			workspace:SetAttribute("BB_RainIntensity", st.intensity)
			workspace:SetAttribute("BB_WeatherName", toState.name)
			if t - lastPuddleCheck > 6 then
				lastPuddleCheck = t
				ensurePuddles(st.intensity)
			end
			maybeThunder(st, t)
			-- phase finished? pick the next one and start a smooth transition
			if t >= phaseEnd and blend >= 1 then
				local nextIdx = pickNext()
				fromState = toState
				toState = States[nextIdx]
				current = nextIdx
				blend = 0
				phaseEnd = t + W.MinDuration + math.random() * (W.MaxDuration - W.MinDuration)
				if R and R.Fx then
					-- one broadcast per phase: clients fade their rain cells in/out
					local windSpeed = toState.wind
					R.Fx:FireAllClients("weather", {
						name = toState.name,
						intensity = toState.intensity,
						fogStart = toState.fog[1],
						fogEnd = toState.fog[2],
						windDir = windDir,
						windSpeed = windSpeed,
					})
				end
			end
		end
	end)

	-- tell everyone about the opening state right away
	if R and R.Fx then
		R.Fx:FireAllClients("weather", {
			name = toState.name,
			intensity = toState.intensity,
			fogStart = toState.fog[1],
			fogEnd = toState.fog[2],
			windDir = windDir,
			windSpeed = toState.wind,
		})
	end
	print("[BlackBor] Weather: state machine online (starts: " .. toState.name .. ")")
end

-- current blended state (used by other modules / debugging)
function Weather.state()
	return blendState(fromState, toState, blend)
end

return Weather

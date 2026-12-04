-- Props (ModuleScript, ServerScriptService.Main.Props)
-- v0.9: two things, both performance-minded:
--
-- 1) PUSHABLE PHYSICS PROPS — small light items (bottles, cans, planks, rocks) scattered
--    around the existing containers and landmarks. They are real Roblox assemblies:
--    light density, proper friction, network ownership handed to the nearby player when
--    touched (responsive pushing without server lag), and they "sleep" (Anchored = true)
--    after Config.Props.SleepAfter seconds of rest so they cost no physics until touched
--    again. Hard cap: Config.Props.Max. Large furniture stays static on purpose —
--    gameplay containers must not slide around (see ASSETS/docs for the static/dynamic
--    split rationale).
--
-- 2) SWAY TAGGING — lantern glass, ferns and bushes are tagged via CollectionService
--    (BB_SwayLantern / BB_SwayFern / BB_SwayBush) with an amplitude attribute. The
--    CLIENT (StarterPlayerScripts.Effects) animates only the tagged instances near the
--    local player, so wind sway costs zero server time and zero network bandwidth.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Props = {}

local P = Config.Props
local props = {} -- { part, homeCF, still, lastOwner }
local propsFolder = nil
local mapRoot = nil
local mapContainers = nil
local rng = Random.new(777)

local terrainParams = RaycastParams.new()
terrainParams.FilterType = Enum.RaycastFilterType.Include
terrainParams.FilterDescendantsInstances = { workspace.Terrain }

local function groundY(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), terrainParams)
	return hit and hit.Position.Y or 0
end

-- ===================== pushable props =====================
local KINDS = {
	bottle = {
		shape = "Cylinder", height = 0.95, radius = 0.16,
		color = Color3.fromRGB(52, 78, 58), material = Enum.Material.Glass, transparency = 0.25,
		density = 0.45, friction = 0.35,
	},
	can = {
		shape = "Cylinder", height = 0.42, radius = 0.13,
		color = Color3.fromRGB(122, 84, 60), material = Enum.Material.CorrodedMetal, transparency = 0,
		density = 0.5, friction = 0.3,
	},
	plank = {
		shape = "Box", size = Vector3.new(2.4, 0.14, 0.42),
		color = Color3.fromRGB(104, 80, 58), material = Enum.Material.WoodPlanks, transparency = 0,
		density = 0.55, friction = 0.5,
	},
	brick = {
		shape = "Box", size = Vector3.new(0.9, 0.4, 0.55),
		color = Color3.fromRGB(96, 92, 86), material = Enum.Material.Concrete, transparency = 0,
		density = 1.4, friction = 0.6,
	},
}

local function makeProp(kindName, pos, homeCF)
	if #props >= P.Max then
		return
	end
	local k = KINDS[kindName]
	local part = Instance.new("Part")
	part.Name = "BB_Prop_" .. kindName
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if k.shape == "Cylinder" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(k.height, k.radius * 2, k.radius * 2)
		part.CFrame = homeCF * CFrame.Angles(0, 0, math.pi / 2)
	else
		part.Size = k.size
		part.CFrame = homeCF
	end
	part.Color = k.color
	part.Material = k.material
	part.Transparency = k.transparency
	part.CanCollide = true
	part.Anchored = false
	part.Parent = propsFolder
	part.CustomPhysicalProperties = PhysicalProperties.new(k.density, k.friction, 0.08, 1, 1)

	local entry = { part = part, homeCF = homeCF, still = 0, lastOwner = nil }
	table.insert(props, entry)

	part.Touched:Connect(function(other)
		local model = other.Parent
		if model and model:FindFirstChildOfClass("Humanoid") then
			-- a player pushed it: wake it up and hand ownership over for smooth local physics
			entry.still = 0
			if part.Anchored then
				part.Anchored = false
			end
			for _, pl in ipairs(Players:GetPlayers()) do
				if pl.Character == model and pl ~= entry.lastOwner then
					entry.lastOwner = pl
					pcall(function()
						part:SetNetworkOwner(pl)
					end)
					break
				end
			end
		end
	end)
end

local function scatterProps()
	-- around existing containers (they mark the "lived-in" spots) ...
	local spots = {}
	for _, c in ipairs(mapContainers or {}) do
		if c.part and c.part.Parent then
			table.insert(spots, c.part.Position)
		end
	end
	-- ... and around the landmarks
	for _, lm in ipairs(Config.MapLandmarks) do
		table.insert(spots, lm.pos)
	end
	-- deterministic shuffle
	for i = #spots, 2, -1 do
		local j = rng:NextInteger(1, i)
		spots[i], spots[j] = spots[j], spots[i]
	end
	local kindNames = { "bottle", "can", "plank", "brick" }
	for _, pos in ipairs(spots) do
		if #props >= P.Max then
			break
		end
		task.wait() -- one yield per cluster: keeps this start thread far under the budget
		if rng:NextNumber() < 0.6 then
			local n = rng:NextNumber() < 0.3 and 2 or 1
			for _ = 1, n do
				if #props >= P.Max then
					break
				end
				local ox = pos.X + rng:NextNumber(-3.5, 3.5)
				local oz = pos.Z + rng:NextNumber(-3.5, 3.5)
				local y = groundY(ox, oz)
				local kindName = kindNames[rng:NextInteger(1, #kindNames)]
				local k = KINDS[kindName]
				local halfH = k.shape == "Cylinder" and k.height / 2 or k.size.Y / 2
				local homeCF = CFrame.new(ox, y + halfH + 0.15, oz) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
				makeProp(kindName, homeCF.Position, homeCF)
			end
		end
	end
end

-- sleep / void recovery loop: 1 Hz over at most P.Max props — negligible cost
local function startLoops()
	task.spawn(function()
		while true do
			task.wait(1)
			for _, entry in ipairs(props) do
				local part = entry.part
				if part.Parent then
					if not part.Anchored then
						local vel = part.AssemblyLinearVelocity.Magnitude
						if vel < 0.6 then
							entry.still += 1
							if entry.still >= P.SleepAfter then
								part.Anchored = true -- asleep again: zero physics cost
							end
						else
							entry.still = 0
						end
						if part.Position.Y < -40 then
							-- fell into the void: put it back home, asleep
							part.Anchored = false
							part.CFrame = entry.homeCF
							part.AssemblyLinearVelocity = Vector3.zero
							part.AssemblyAngularVelocity = Vector3.zero
							part.Anchored = true
							entry.still = 0
						end
					end
				end
			end
		end
	end)
end

-- ===================== sway tagging (client animates, server only tags) =====================
local function tagSway()
	local lanterns, ferns, bushes = 0, 0, 0
	local seen = 0
	for _, d in ipairs(mapRoot:GetDescendants()) do
		seen += 1
		if seen % 1500 == 0 then
			task.wait() -- never burn the whole execution budget in one sweep
		end
		local name = d.Name
		if d:IsA("BasePart") and name == "LanternGlass" and lanterns < 24 then
			lanterns += 1
			CollectionService:AddTag(d, "BB_SwayLantern")
			d:SetAttribute("BB_SwayAmp", 3.5)
		elseif d:IsA("Model") and name == "Fern" and ferns < 150 then
			ferns += 1
			CollectionService:AddTag(d, "BB_SwayFern")
			d:SetAttribute("BB_SwayAmp", 2.0)
		elseif d:IsA("BasePart") and name == "Bush" and bushes < 110 then
			bushes += 1
			CollectionService:AddTag(d, "BB_SwayBush")
			d:SetAttribute("BB_SwayAmp", 1.1)
		end
	end
	print(("[BlackBor] Props: sway tagged — %d lanterns, %d ferns, %d bushes"):format(lanterns, ferns, bushes))
end

-- ===================== public API =====================
function Props.start(map)
	if not map or not map.root then
		return
	end
	mapRoot = map.root
	mapContainers = map.containers
	propsFolder = Instance.new("Folder")
	propsFolder.Name = "BB_Props"
	propsFolder.Parent = map.root
	tagSway()
	scatterProps()
	startLoops()
	print("[BlackBor] Props: " .. #props .. " pushable props scattered (cap " .. P.Max .. ")")
end

return Props

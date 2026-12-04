-- IntroCut (ModuleScript, ServerScriptService.Main.IntroCut)
-- v0.9.5: the match-start cinematic, rebuilt around the car.
--   1. an upper window of the BLACK PINE HOTEL blows out (Explosion module),
--   2. the van comes down the side road, drifts through the crossing and brakes
--      to a stop at the curb in front of the station door,
--   3. the doors swing open, the team walks over and climbs in one by one
--      (anchored walk -> climb arc -> WeldConstraint to the chassis, so every
--      character stays a real, visible object in Workspace for the whole ride),
--   4. the drive: plaza -> south fields -> the causeway road (built by
--      MapBuilder) -> through the park gate (it slides open) -> down the forest
--      trail, headlights on, fog thickening as the forest closes in; the clients
--      ride an interior camera (C toggles third person),
--   5. at the trail's end the silhouette steps out — explosion, roll-over, fire,
--   6. fade to black; the survivors wake up in the forest (the match spawn).
--
-- The van is KINEMATIC: every part is anchored and driven from one explicit
-- route state, and every position is raycast-validated against the real ground
-- before and after spawning. It therefore can never appear off the map, sink
-- under the terrain or roll over on its own — the three original bugs. The
-- suspension, body roll/pitch, wheel spin/steer, slip and skid smoke are
-- simulated per frame from raycast wheel contacts, so the motion reads like a
-- real vehicle without free-body instability in a scripted cutscene. Explosions
-- never touch it (its parts are CanQuery=false and name-excluded).

local Explosion = require(script.Parent:WaitForChild("Explosion"))

local IntroCut = {}

local function fire(R, kind, a)
	pcall(function()
		if a == nil then
			R.Fx:FireAllClients("cut_" .. kind)
		else
			R.Fx:FireAllClients("cut_" .. kind, a)
		end
	end)
end

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- ===================== the van =====================
-- Local space: origin on the ground under the middle of the van, front faces -Z.
-- High-roof delivery van so seated characters are visible through the glass.
local function buildVan(parent)
	local m = Instance.new("Model")
	m.Name = "BB_IntroCar"
	m.Parent = parent
	local body = Color3.fromRGB(56, 62, 66)
	local dark = Color3.fromRGB(24, 26, 28)
	local glassC = Color3.fromRGB(120, 148, 158)
	local trim = Color3.fromRGB(34, 36, 38)
	local bodyParts = {} -- { p = part, cf = local CFrame } — driven every frame
	local function add(name, size, cf, color, material, transparency)
		local pr = part({
			Name = name,
			Size = size,
			CFrame = cf,
			Color = color or body,
			Material = material or Enum.Material.Metal,
		}, m)
		if transparency then
			pr.Transparency = transparency
		end
		table.insert(bodyParts, { p = pr, cf = cf })
		return pr
	end

	local chassis = add("Chassis", Vector3.new(4.0, 1.5, 9.0), CFrame.new(0, 1.75, 0), body, Enum.Material.Metal)
	m.PrimaryPart = chassis
	add("Hood", Vector3.new(3.9, 0.5, 1.5), CFrame.new(0, 2.75, -3.75), body, Enum.Material.Metal)
	add("BumperF", Vector3.new(4.1, 0.55, 0.4), CFrame.new(0, 1.3, -4.6), trim, Enum.Material.Metal)
	add("BumperR", Vector3.new(4.1, 0.55, 0.4), CFrame.new(0, 1.3, 4.6), trim, Enum.Material.Metal)
	-- cabin frame: pillars, roof, lower panels, glass
	for _, px in ipairs({ -1.85, 1.85 }) do
		add("PillarF" .. px, Vector3.new(0.3, 3.8, 0.3), CFrame.new(px, 4.4, -3.1), dark, Enum.Material.Metal)
		add("PillarM" .. px, Vector3.new(0.3, 3.8, 0.3), CFrame.new(px, 4.4, 0.3), dark, Enum.Material.Metal)
		add("PillarR" .. px, Vector3.new(0.3, 3.8, 0.3), CFrame.new(px, 4.4, 3.7), dark, Enum.Material.Metal)
	end
	add("Roof", Vector3.new(4.1, 0.3, 7.2), CFrame.new(0, 6.45, 0.3), body, Enum.Material.Metal)
	add("PanelL", Vector3.new(0.16, 1.3, 6.9), CFrame.new(-1.95, 3.15, 0.3), body, Enum.Material.Metal)
	add("PanelR", Vector3.new(0.16, 1.3, 6.9), CFrame.new(1.95, 3.15, 0.3), body, Enum.Material.Metal)
	add("GlassL", Vector3.new(0.12, 2.4, 6.9), CFrame.new(-1.95, 5.05, 0.3), glassC, Enum.Material.Glass, 0.55)
	add("GlassR", Vector3.new(0.12, 2.4, 6.9), CFrame.new(1.95, 5.05, 0.3), glassC, Enum.Material.Glass, 0.55)
	add("Windshield", Vector3.new(3.7, 2.3, 0.12), CFrame.new(0, 4.9, -3.18), glassC, Enum.Material.Glass, 0.4)
	add("RearGlass", Vector3.new(3.7, 2.0, 0.12), CFrame.new(0, 4.9, 3.78), glassC, Enum.Material.Glass, 0.5)
	-- interior: dash, wheel, six seats
	add("Dash", Vector3.new(3.5, 0.55, 0.7), CFrame.new(0, 3.35, -2.8), trim, Enum.Material.Metal)
	add("Steering", Vector3.new(0.85, 0.12, 0.85), CFrame.new(-1.0, 3.75, -2.45) * CFrame.Angles(1.15, 0, 0), trim, Enum.Material.Metal)
	local seatRows = { -1.9, 0.1, 2.1 }
	for _, rz in ipairs(seatRows) do
		for _, sx in ipairs({ -1.0, 1.0 }) do
			add("SeatBase" .. sx .. "_" .. rz, Vector3.new(1.35, 0.55, 1.25), CFrame.new(sx, 2.95, rz), Color3.fromRGB(40, 34, 30), Enum.Material.Fabric)
			add("SeatBack" .. sx .. "_" .. rz, Vector3.new(1.35, 1.75, 0.22), CFrame.new(sx, 3.95, rz + 0.68), Color3.fromRGB(40, 34, 30), Enum.Material.Fabric)
		end
	end
	-- where a character's HumanoidRootPart ends up per seat (2 columns x 3 rows)
	local seats = {}
	for _, rz in ipairs(seatRows) do
		table.insert(seats, CFrame.new(-1.0, 4.3, rz))
		table.insert(seats, CFrame.new(1.0, 4.3, rz))
	end
	-- two doors on the left (-X) side, hinged at their front edges
	local doors = {}
	for _, dz in ipairs({ -1.55, 1.05 }) do
		local dp = add("Door" .. dz, Vector3.new(0.16, 3.5, 2.4), CFrame.new(-2.06, 4.25, dz), Color3.fromRGB(30, 34, 38), Enum.Material.Glass, 0.3)
		table.insert(doors, { p = dp, hinge = CFrame.new(-2.06, 4.25, dz - 1.2), closed = CFrame.new(-2.06, 4.25, dz) })
	end
	-- lights: heads/spot beam, tails, brake glow, interior dome
	add("HeadL", Vector3.new(0.7, 0.35, 0.14), CFrame.new(-1.35, 2.05, -4.55), Color3.fromRGB(255, 244, 205), Enum.Material.Neon)
	add("HeadR", Vector3.new(0.7, 0.35, 0.14), CFrame.new(1.35, 2.05, -4.55), Color3.fromRGB(255, 244, 205), Enum.Material.Neon)
	add("TailL", Vector3.new(0.7, 0.35, 0.14), CFrame.new(-1.35, 2.05, 4.55), Color3.fromRGB(190, 30, 22), Enum.Material.Neon)
	add("TailR", Vector3.new(0.7, 0.35, 0.14), CFrame.new(1.35, 2.05, 4.55), Color3.fromRGB(190, 30, 22), Enum.Material.Neon)
	local spot = Instance.new("SpotLight")
	spot.Name = "HeadBeam"
	spot.Face = Enum.NormalId.Back
	spot.Angle = 68
	spot.Brightness = 2.2
	spot.Range = 130
	spot.Color = Color3.fromRGB(255, 244, 214)
	spot.Shadows = false
	spot.Enabled = true
	spot.Parent = chassis
	local brakeHolder = add("BrakeHolder", Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, 2.1, 4.75), Color3.new())
	brakeHolder.Transparency = 1
	local brake = Instance.new("PointLight")
	brake.Name = "BrakeGlow"
	brake.Range = 15
	brake.Brightness = 0
	brake.Color = Color3.fromRGB(255, 40, 25)
	brake.Shadows = false
	brake.Parent = brakeHolder
	local domeHolder = add("DomeHolder", Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, 5.5, 0.3), Color3.new())
	domeHolder.Transparency = 1
	local dome = Instance.new("PointLight")
	dome.Name = "CabinLight"
	dome.Range = 11
	dome.Brightness = 0.9
	dome.Color = Color3.fromRGB(255, 226, 170)
	dome.Shadows = false
	dome.Parent = domeHolder

	-- wheels: FL, FR, RL, RR (radius 1.05, cylinder axis turned onto the axle)
	local wheels = {}
	local wheelCFs = {}
	for i, w in ipairs({ { -2.15, -3.0, true }, { 2.15, -3.0, true }, { -2.15, 3.0, false }, { 2.15, 3.0, false } }) do
		local wp = part({
			Name = "Wheel" .. i,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1.5, 2.1, 2.1),
			Color = Color3.fromRGB(15, 15, 15),
			Material = Enum.Material.Rubber,
		}, m)
		wheels[#wheels + 1] = { p = wp, lx = w[1], lz = w[2], front = w[3], spin = 0 }
		wheelCFs[#wheelCFs + 1] = wp.CFrame
	end

	-- skid smoke: two invisible anchors chasing the rear wheels
	local smokeAnchors = {}
	for i = 1, 2 do
		local a = part({ Name = "BB_SkidAnchor" .. i, Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1 }, m)
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "BB_SkidSmoke"
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(140, 138, 132))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.4) })
		pe.Lifetime = NumberRange.new(0.5, 1.1)
		pe.Speed = NumberRange.new(1, 4)
		pe.SpreadAngle = Vector2.new(25, 25)
		pe.Acceleration = Vector3.new(0, 3, 0)
		pe.Rate = 0
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		pe.Parent = a
		smokeAnchors[#smokeAnchors + 1] = { anchor = a, emitter = pe }
	end

	return {
		model = m,
		chassis = chassis,
		bodyParts = bodyParts,
		doors = doors,
		seats = seats,
		wheels = wheels,
		wheelCFs = wheelCFs,
		smokeAnchors = smokeAnchors,
		brake = brake,
		rollParts = nil, -- filled at crash time
	}
end

-- tall dark silhouette with two red eyes (the ambush at the trail's end)
local function buildMonster(parent)
	local m = Instance.new("Model")
	m.Name = "BB_IntroMonster"
	m.Parent = parent
	local skin = Color3.fromRGB(9, 9, 11)
	local function mp(name, size, cf, color, material)
		local p = part({ Name = name, Size = size, CFrame = cf, Color = color or skin, Material = material or Enum.Material.SmoothPlastic }, m)
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		return p
	end
	mp("Torso", Vector3.new(1.7, 2.7, 0.9), CFrame.new(0, 3.3, 0))
	mp("Head", Vector3.new(1.0, 1.1, 1.0), CFrame.new(0, 5.2, 0))
	mp("EyeL", Vector3.new(0.16, 0.16, 0.08), CFrame.new(-0.24, 5.3, -0.5), Color3.fromRGB(255, 40, 26), Enum.Material.Neon)
	mp("EyeR", Vector3.new(0.16, 0.16, 0.08), CFrame.new(0.24, 5.3, -0.5), Color3.fromRGB(255, 40, 26), Enum.Material.Neon)
	mp("ArmL", Vector3.new(0.42, 3.6, 0.42), CFrame.new(-1.15, 3.1, 0) * CFrame.Angles(0, 0, 0.22))
	mp("ArmR", Vector3.new(0.42, 3.6, 0.42), CFrame.new(1.15, 3.1, 0) * CFrame.Angles(0, 0, -0.22))
	mp("LegL", Vector3.new(0.5, 2.2, 0.5), CFrame.new(-0.45, 1.1, 0))
	mp("LegR", Vector3.new(0.5, 2.2, 0.5), CFrame.new(0.45, 1.1, 0))
	return m
end

-- ===================== routes =====================
-- Arrival: down the side road (plaza-local x -14..14 runs north from the main
-- road), a right-hand drift through the crossing, then a brake to the curb in
-- front of the station door (the team spawns around x~20, z~1430 on the
-- sidewalk). Drive: east out of the plaza, south over the station fields, along
-- the causeway road (built by MapBuilder) to the park, east around the parked
-- patrol car, through the gate (opening x -10..10 at z 300) and down the "road"
-- trail to the crash point near the ranger station. `v` targets are studs/s.
local ARRIVE = {
	{ p = Vector3.new(4, 0, 1566), v = 0 },
	{ p = Vector3.new(4, 0, 1520), v = 46 },
	{ p = Vector3.new(4, 0, 1484), v = 48 },
	{ p = Vector3.new(5, 0, 1470), v = 46, drift = true },
	{ p = Vector3.new(8, 0, 1458), v = 42, drift = true },
	{ p = Vector3.new(13, 0, 1450), v = 37, drift = true },
	{ p = Vector3.new(19, 0, 1446.5), v = 33, drift = true },
	{ p = Vector3.new(25, 0, 1444), v = 29 },
	{ p = Vector3.new(30, 0, 1442.5), v = 16 },
	{ p = Vector3.new(34, 0, 1441.8), v = 6 },
	{ p = Vector3.new(36, 0, 1441.5), v = 0 },
}
local DRIVE = {
	{ p = Vector3.new(60, 0, 1444), v = 30 },
	{ p = Vector3.new(95, 0, 1445), v = 34 },
	{ p = Vector3.new(114, 0, 1441), v = 34 },
	{ p = Vector3.new(118, 0, 1424), v = 30 },
	{ p = Vector3.new(117, 0, 1380), v = 45 },
	{ p = Vector3.new(115, 0, 1300), v = 52 },
	{ p = Vector3.new(113, 0, 1180), v = 55 },
	{ p = Vector3.new(110, 0, 1082), v = 58 },
	{ p = Vector3.new(95.7, 0, 998), v = 72 },
	{ p = Vector3.new(81.4, 0, 916), v = 75 },
	{ p = Vector3.new(67.1, 0, 834), v = 75 },
	{ p = Vector3.new(52.9, 0, 752), v = 75 },
	{ p = Vector3.new(38.6, 0, 670), v = 72 },
	{ p = Vector3.new(24.3, 0, 588), v = 66 },
	{ p = Vector3.new(10, 0, 506), v = 52 },
	{ p = Vector3.new(0, 0, 452), v = 40 },
	{ p = Vector3.new(2, 0, 430), v = 30 },
	{ p = Vector3.new(8, 0, 398), v = 24 },
	{ p = Vector3.new(9, 0, 360), v = 20 },
	{ p = Vector3.new(9, 0, 322), v = 18 },
	{ p = Vector3.new(5, 0, 302), v = 16 },
	{ p = Vector3.new(0, 0, 272), v = 20 },
	{ p = Vector3.new(6, 0, 230), v = 22 },
	{ p = Vector3.new(14, 0, 190), v = 22 },
	{ p = Vector3.new(20, 0, 160), v = 20 },
	{ p = Vector3.new(28, 0, 138), v = 14 },
	{ p = Vector3.new(38, 0, 118), v = 9 },
	{ p = Vector3.new(44, 0, 106), v = 0 },
}

-- ===================== validation =====================
local terrainRay = RaycastParams.new()
terrainRay.FilterType = Enum.RaycastFilterType.Include
terrainRay.FilterDescendantsInstances = { workspace.Terrain }

-- Ground height under (x, z), or nil when there is no solid surface in range.
local function groundAt(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -200, 0), terrainRay)
	if hit and hit.Position.Y > -8 and hit.Position.Y < 40 then
		return hit.Position.Y
	end
	return nil
end

-- The van must never spawn off the map or underground: every waypoint of both
-- routes needs solid ground under it. Returns false when the cinematic cannot
-- run safely (the caller then skips straight to the forest spawn).
local function validateRoutes()
	local bad = 0
	for _, list in ipairs({ ARRIVE, DRIVE }) do
		for _, wp in ipairs(list) do
			if not groundAt(wp.p.X, wp.p.Z) then
				bad += 1
			end
		end
	end
	if bad > 0 then
		warn(("[BlackBor] IntroCut: %d route waypoint(s) have no solid ground — cinematic skipped"):format(bad))
		return false
	end
	return true
end

-- ===================== the simulation =====================
local function newVanState(van, route)
	return {
		van = van,
		route = route,
		rSeg = 2, -- steering toward waypoint 2 (waypoint 1 is the spawn)
		pos = route[1].p,
		dir = Vector3.new(0, 0, -1),
		speed = 0,
		prevSpeed = 0,
		dirRate = 0,
		slip = 0,
		steer = 0,
		suspY = 0,
		suspV = 0,
		pitch = 0,
		roll = 0,
		doorT = 0,
		doorTarget = 0,
		mode = "run", -- run | idle | wreck | wrecked
		wreckT = 0,
		wreckFrom = nil,
		wreckTo = nil,
		finished = false,
		arrived = false,
		skidOn = false,
		onSkid = nil,
		onWrecked = nil,
	}
end

local function yawOf(dir)
	return math.atan2(-dir.X, -dir.Z)
end

-- rotate `dir` toward `target` by at most maxStep (no NaN on opposite vectors)
local function smoothTurn(dir, target, maxStep)
	local dot = math.clamp(dir:Dot(target), -1, 1)
	local ang = math.acos(dot)
	if ang < 0.0008 or ang <= maxStep then
		return target
	end
	local axis = dir:Cross(target)
	if axis.Magnitude < 0.0008 then
		axis = dir:Cross(Vector3.new(0, 1, 0))
		if axis.Magnitude < 0.0008 then
			axis = Vector3.new(1, 0, 0)
		end
	end
	return CFrame.fromAxisAngle(axis.Unit, maxStep):VectorToWorldSpace(dir)
end

local function stepVan(st, dt)
	local van = st.van

	-- ---- roll-over interpolation (the crash): nothing else moves ----
	if st.mode == "wreck" and st.wreckFrom and st.wreckTo then
		st.wreckT = math.min(1, st.wreckT + dt / 1.6)
		local k = st.wreckT
		k = k * k * (3 - 2 * k)
		local hop = math.sin(k * math.pi) * 1.15
		local cf = st.wreckFrom:Lerp(st.wreckTo, k) * CFrame.new(0, hop, 0)
		for _, e in ipairs(van.rollParts) do
			e.p.CFrame = cf * e.cf
		end
		if st.wreckT >= 1 then
			st.mode = "wrecked"
			if st.onWrecked then
				st.onWrecked()
			end
		end
		return
	end
	if st.mode == "wrecked" then
		return
	end

	-- ---- route following ----
	if st.mode == "run" and not st.arrived then
		local dest = st.route[st.rSeg]
		if dest then
			local dV = dest.v - st.speed
			local rate = dV > 0 and 24 or 40
			st.speed += math.clamp(dV, -rate * dt, rate * dt)
			st.speed = math.max(0, st.speed)
			local toWp = dest.p - st.pos
			local dist = toWp.Magnitude
			if dist < 1.4 then
				if st.rSeg >= #st.route then
					st.speed = 0
					st.arrived = true
				else
					st.rSeg += 1
				end
			else
				local dir = toWp.Unit
				st.pos += dir * st.speed * dt
				local prevDir = st.dir
				st.dir = smoothTurn(st.dir, dir, 1.6 * dt)
				local crossY = prevDir:Cross(st.dir).Y
				st.dirRate = st.dirRate * 0.8 + (crossY / math.max(dt, 0.001)) * 0.2
			end
		else
			st.arrived = true
			st.speed = 0
		end
	end

	-- ---- slip / drift / steer ----
	local dest = st.route[st.rSeg]
	local drifting = st.mode == "run" and dest ~= nil and dest.drift == true and st.speed > 10
	local slipTarget = drifting and -0.4 or 0
	st.slip += (slipTarget - st.slip) * math.min(1, dt * 2.4)
	local steerTarget = math.clamp(-st.slip * 0.85 + math.clamp(st.dirRate * 0.22, -0.35, 0.35), -0.5, 0.5)
	st.steer += (steerTarget - st.steer) * math.min(1, dt * 6)

	-- ---- suspension: raycast wheel contacts, spring-damper body ----
	local yaw = yawOf(st.dir)
	local baseNoSlip = CFrame.new(st.pos.X, st.suspY, st.pos.Z) * CFrame.Angles(0, yaw, 0)
	local heights = {}
	local sum = 0
	for i, w in ipairs(van.wheels) do
		local anchor = baseNoSlip * CFrame.new(w.lx, 0, w.lz)
		local gy = groundAt(anchor.Position.X, anchor.Position.Z)
		if not gy then
			gy = st.suspY - 1.5
		end
		heights[i] = gy
		sum += gy
	end
	local targetY = sum / 4
	st.suspV += ((targetY - st.suspY) * 30 - st.suspV * 8.5) * dt
	st.suspY += st.suspV * dt
	local front = (heights[1] + heights[2]) / 2
	local rear = (heights[3] + heights[4]) / 2
	local left = (heights[1] + heights[3]) / 2
	local right = (heights[2] + heights[4]) / 2
	local accelLong = (st.speed - st.prevSpeed) / math.max(dt, 0.001)
	local pitchT = math.atan2(front - rear, 6.0) * 0.8 + math.clamp(accelLong * 0.0035, -0.08, 0.08)
	local rollT = math.atan2(right - left, 4.3) * 0.55 + math.clamp(-st.dirRate * math.clamp(st.speed, 0, 70) * 0.0042, -0.13, 0.13)
	st.pitch += (pitchT - st.pitch) * math.min(1, dt * 6)
	st.roll += (rollT - st.roll) * math.min(1, dt * 6)
	st.prevSpeed = st.speed

	-- ---- compose the body CFrame and write every part ----
	local bodyCF = CFrame.new(st.pos.X, st.suspY, st.pos.Z) * CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(0, st.slip, 0)
		* CFrame.Angles(st.pitch, 0, 0)
		* CFrame.Angles(0, 0, st.roll)
	for _, e in ipairs(van.bodyParts) do
		e.p.CFrame = bodyCF * e.cf
	end
	-- doors swing on their hinges
	st.doorT += (st.doorTarget - st.doorT) * math.min(1, dt * 3.2)
	for _, d in ipairs(van.doors) do
		d.p.CFrame = bodyCF * (d.hinge * CFrame.Angles(0, -1.3 * st.doorT, 0) * CFrame.new(0, 0, 1.2))
	end
	-- wheels stay on the ground, steer, and spin with speed (+ rear slip spin).
	-- A Part cylinder's native axle is along X (same convention cyl() relies on),
	-- so no extra tilt is needed: yaw orients the wheel, spin rolls it on its axle.
	for i, w in ipairs(van.wheels) do
		local aCF = bodyCF * CFrame.new(w.lx, 0, w.lz)
		local gy = heights[i]
		local steer = w.front and st.steer or 0
		w.spin -= (st.speed / 1.05 + (w.front and 0 or math.abs(st.slip) * st.speed * 0.45)) * dt
		local wcf = CFrame.new(aCF.Position.X, gy + 1.05, aCF.Position.Z)
			* CFrame.Angles(0, yaw + steer, 0)
			* CFrame.Angles(w.spin, 0, 0)
		w.p.CFrame = wcf
		van.wheelCFs[i] = wcf
	end
	-- brake glow while decelerating hard
	local braking = st.mode == "run" and dest ~= nil and dest.v < st.speed - 3
	van.brake.Brightness = braking and 3 or 0

	-- ---- skid smoke + cue on the rear wheels ----
	local wantSmoke = math.abs(st.slip) > 0.15 and st.speed > 12
	for i, s in ipairs(van.smokeAnchors) do
		s.anchor.CFrame = van.wheelCFs[i + 2] * CFrame.new(0, 0.4, 0)
		s.emitter.Rate = wantSmoke and 55 or 0
	end
	if wantSmoke and not st.skidOn then
		st.skidOn = true
		if st.onSkid then
			st.onSkid(true)
		end
	elseif not wantSmoke and st.skidOn then
		st.skidOn = false
		if st.onSkid then
			st.onSkid(false)
		end
	end
end

-- ===================== boarding =====================
-- One player: turn to the van, walk to the door, climb in over the sill and
-- weld to the chassis. The character is anchored only while the scripted walk
-- runs; afterwards it is a real welded passenger — never deleted, never hidden,
-- never teleported without the climb animation.
local function boardOne(p, i, van, st)
	local c = p.Character
	if not (c and c.Parent) then
		return false
	end
	local root = c:FindFirstChild("HumanoidRootPart")
	local hum = c:FindFirstChildOfClass("Humanoid")
	if not (root and hum) then
		return false
	end
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	local bodyCF = van.chassis.CFrame
	local seatLocal = van.seats[math.min(i, #van.seats)]
	local seatCF = bodyCF * seatLocal
	local doorZ = (i % 2 == 1) and -1.55 or 1.05
	local standCF = bodyCF * CFrame.new(-4.4, 0, doorZ)
	local gy = groundAt(standCF.Position.X, standCF.Position.Z) or st.suspY
	local standPos = Vector3.new(standCF.Position.X, gy + 3.0, standCF.Position.Z)
	local from = root.CFrame
	local flatFrom = Vector3.new(from.X, 0, from.Z)
	local flatStand = Vector3.new(standPos.X, 0, standPos.Z)
	local walkDir = flatStand - flatFrom
	local dist = walkDir.Magnitude
	local dur = math.clamp(dist / 7.5, 0.7, 3.2)
	-- 1) turn to the van and walk to its open door
	local steps = 12
	for s = 1, steps do
		if not (c.Parent and root.Parent) then
			return false
		end
		local t = s / steps
		local k = t * t * (3 - 2 * t)
		local pos = from.Position:Lerp(standPos, k)
		local lookT
		if walkDir.Magnitude > 0.5 then
			lookT = flatFrom + walkDir.Unit * 5
		else
			lookT = flatFrom + Vector3.new(0, 0, 1) * 5
		end
		lookT = Vector3.new(lookT.X, pos.Y, lookT.Z)
		lookT = lookT:Lerp(Vector3.new(van.chassis.Position.X, pos.Y, van.chassis.Position.Z), k)
		root.CFrame = CFrame.lookAt(pos, lookT)
		task.wait(dur / steps)
	end
	if not (c.Parent and root.Parent) then
		return false
	end
	root.CFrame = CFrame.lookAt(standPos, Vector3.new(van.chassis.Position.X, standPos.Y, van.chassis.Position.Z))
	task.wait(0.3) -- a beat at the open door
	-- 2) climb: door -> over the sill -> above the seat -> onto the seat
	local sill = bodyCF * CFrame.new(-2.5, 3.5, doorZ)
	local above = seatCF.Position + Vector3.new(0, 2.3, 0)
	local legs = { { standPos, sill.Position }, { sill.Position, above }, { above, seatCF.Position } }
	for _, leg in ipairs(legs) do
		for s = 1, 7 do
			if not (c.Parent and root.Parent) then
				return false
			end
			local t = s / 7
			local k = t * t * (3 - 2 * t)
			local pos = leg[1]:Lerp(leg[2], k)
			local lean = math.sin(k * math.pi) * 22
			local lookDir = seatCF.Position - pos
			if lookDir.Magnitude < 0.4 then
				lookDir = van.chassis.CFrame.LookVector
			end
			root.CFrame = CFrame.lookAt(pos, pos + Vector3.new(lookDir.X, 0, lookDir.Z)) * CFrame.Angles(math.rad(-lean), 0, 0)
			task.wait(0.07)
		end
	end
	if not (c.Parent and root.Parent) then
		return false
	end
	root.CFrame = seatCF
	-- 3) weld to the chassis first, then release the anchor: a rigid, visible
	--    passenger that follows the van through the drive, the crash, everything
	local weld = Instance.new("WeldConstraint")
	weld.Name = "SeatWeld"
	weld.Part0 = van.chassis
	weld.Part1 = root
	weld.Parent = root
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	-- interior camera anchor (chassis-local eye position) for the client
	p:SetAttribute("CutSeatPos", seatLocal.Position + Vector3.new(0, 1.35, -0.15))
	p:SetAttribute("CutSeated", true)
	return true
end

-- Last-resort seating if the animated walk ever fails: still welded, still
-- visible, never left standing on the road.
local function forceSeat(p, i, van, st)
	local c = p.Character
	if not (c and c.Parent) then
		return
	end
	local root = c:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local seatLocal = van.seats[math.min(i, #van.seats)]
	c:PivotTo(van.chassis.CFrame * seatLocal)
	for _, d in ipairs(c:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end
	if not root:FindFirstChild("SeatWeld") then
		local weld = Instance.new("WeldConstraint")
		weld.Name = "SeatWeld"
		weld.Part0 = van.chassis
		weld.Part1 = root
		weld.Parent = root
	end
	local hum = c:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	end
	p:SetAttribute("CutSeatPos", seatLocal.Position + Vector3.new(0, 1.35, -0.15))
	p:SetAttribute("CutSeated", true)
end

-- The park gate slides open (west) and stops colliding; MapBuilder.reset puts
-- it back for the next match.
local function openGate(map)
	local gate = map.gate
	if not (gate and map.gateOpenCF) then
		return
	end
	gate.CanCollide = false
	if map.gateSound then
		pcall(function()
			map.gateSound:Play()
		end)
	end
	task.spawn(function()
		local t = 0
		while t < 1.5 and gate.Parent do
			t += 0.05
			gate.CFrame = gate.CFrame:Lerp(map.gateOpenCF, 0.1)
			task.wait(0.05)
		end
		if gate.Parent then
			gate.CFrame = map.gateOpenCF
		end
	end)
end

-- The burning wreck: fire, smoke and a settling glow where the van rolled over.
local function startWreckFire(van, st)
	local fireAnchor = part({
		Name = "BB_WreckFireAnchor",
		Size = Vector3.new(0.4, 0.4, 0.4),
		Transparency = 1,
		CFrame = (st.wreckTo or van.chassis.CFrame) * CFrame.new(0, 4.6, 0.4),
	}, van.model)
	local fe = Instance.new("ParticleEmitter")
	fe.Name = "BB_WreckFire"
	fe.Texture = "rbxasset://textures/particles/fire_main.dds"
	fe.Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(200, 60, 20))
	fe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0.3) })
	fe.Lifetime = NumberRange.new(0.5, 1.1)
	fe.Speed = NumberRange.new(2, 5)
	fe.SpreadAngle = Vector2.new(25, 25)
	fe.Acceleration = Vector3.new(0, 9, 0)
	fe.Rate = 90
	fe.LightEmission = 1
	fe.Parent = fireAnchor
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "BB_WreckSmoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(40, 40, 40))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 7) })
	smoke.Lifetime = NumberRange.new(2, 4)
	smoke.Speed = NumberRange.new(2, 4)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.Acceleration = Vector3.new(2, 6, 0)
	smoke.Rate = 14
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	smoke.Parent = fireAnchor
	local flash = Instance.new("PointLight")
	flash.Name = "BB_WreckFlash"
	flash.Range = 46
	flash.Brightness = 6
	flash.Color = Color3.fromRGB(255, 150, 60)
	flash.Shadows = false
	flash.Parent = fireAnchor
	task.delay(6, function()
		if flash.Parent then
			flash.Brightness = 2.2
		end
	end)
end

-- ===================== the cinematic =====================
function IntroCut.play(ctx)
	task.spawn(function()
		local map, R, team, place = ctx.map, ctx.R, ctx.team, ctx.placeInForest
		if not (map and team and #team > 0) then
			return
		end

		-- 0) freeze the team where they stand on the plaza in front of the station
		for _, p in ipairs(team) do
			p:SetAttribute("Cutscene", true)
			local c = p.Character
			if c then
				local hum = c:FindFirstChildOfClass("Humanoid")
				if hum then
					hum.WalkSpeed = 0
					hum.JumpPower = 0
				end
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
					end
				end
			end
		end
		local function setPhase(name)
			for _, p in ipairs(team) do
				p:SetAttribute("CutPhase", name)
			end
		end
		local function clearAttrs()
			for _, p in ipairs(team) do
				p:SetAttribute("Cutscene", nil)
				p:SetAttribute("CutPhase", nil)
				p:SetAttribute("CutSeatPos", nil)
				p:SetAttribute("CutSeated", nil)
				p:SetAttribute("CutForest", nil)
			end
		end
		local function bailOut()
			for i, p in ipairs(team) do
				place(p, i)
			end
			clearAttrs()
			for _, p in ipairs(team) do
				if ctx.onAwake then
					task.spawn(ctx.onAwake, p)
				end
			end
			fire(R, "end")
		end

		-- 1) BEAT — the hotel window blows out across the road
		task.wait(1.5)
		Explosion.explode(ctx, Vector3.new(46, 26, 1478), {
			radius = 13,
			power = 0.5,
			debris = 10,
			scorch = false,
			debrisColor = Color3.fromRGB(150, 195, 205),
			debrisMaterial = Enum.Material.Glass,
		})
		fire(R, "explode")
		task.wait(2.3)

		-- 2) BEAT — the van. Validate the ground under every waypoint first: no
		--    spawn off the map, no spawn underground, no spawn floating in the air.
		if not validateRoutes() then
			bailOut()
			return
		end
		local van = buildVan(workspace)
		local st = newVanState(van, ARRIVE)
		-- client-facing state: the cabin camera reads Speed for its vibration, the
		-- audio layer mirrors Skid; both are plain replicated attributes
		van.model:SetAttribute("Speed", 0)
		van.model:SetAttribute("Skid", false)
		local spawnGround = groundAt(ARRIVE[1].p.X, ARRIVE[1].p.Z)
		if not spawnGround then
			van.model:Destroy()
			warn("[BlackBor] IntroCut: no ground at the van spawn — cinematic skipped")
			bailOut()
			return
		end
		st.suspY = spawnGround
		-- post-spawn position check: the surface under the van must still be the
		-- surface we validated against (one correction, never a physics mask)
		local g2 = groundAt(st.pos.X, st.pos.Z)
		if not g2 or math.abs(g2 - st.suspY) > 3 then
			van.model:Destroy()
			warn("[BlackBor] IntroCut: van spawn ground mismatch — cinematic skipped")
			bailOut()
			return
		end

		st.onSkid = function(on)
			fire(R, "skid", on)
		end
		fire(R, "car")
		fire(R, "engine", true)
		setPhase("arrive")

		-- the simulation loop: one frame per task.wait, position triggers inside
		local lastT = os.clock()
		local gateOpened = false
		local forestCued = false
		task.spawn(function()
			while van.model.Parent and not st.finished do
				local nowT = os.clock()
				local dt = math.clamp(nowT - lastT, 0.001, 0.1)
				lastT = nowT
				local ok, err = pcall(stepVan, st, dt)
				if not ok then
					warn("[BlackBor] IntroCut simulation error: " .. tostring(err))
					st.finished = true
					break
				end
				local z = st.pos.Z
				if not gateOpened and z < 368 then
					gateOpened = true
					openGate(map)
				end
			if not forestCued and z < 430 then
				forestCued = true
				fire(R, "forest", true)
			end
			van.model:SetAttribute("Speed", math.abs(st.speed))
			van.model:SetAttribute("Skid", st.skidOn == true)
			task.wait()
		end
	end)

		-- 3) wait for the drift + brake to finish at the curb
		local guard = 0
		while van.model.Parent and not st.arrived and not st.finished and guard < 900 do
			guard += 1
			task.wait(0.1)
		end
		if st.finished or not van.model.Parent then
			return
		end
		task.wait(0.8)

		-- 4) BEAT — boarding: doors open, the team walks over and climbs in
		setPhase("board")
		fire(R, "board")
		st.mode = "idle"
		st.doorTarget = 1
		task.wait(0.9)
		local seated = 0
		for i, p in ipairs(team) do
			task.spawn(function()
				task.wait(0.45 * (i - 1))
				local ok = boardOne(p, i, van, st)
				if not ok then
					forceSeat(p, i, van, st)
				end
				seated += 1
			end)
		end
		guard = 0
		while seated < #team and guard < 500 do
			guard += 1
			task.wait(0.15)
		end
		task.wait(0.5)
		st.doorTarget = 0
		task.wait(1.3)

		-- 5) BEAT — the drive into the forest: real route, real ground, no cuts
		setPhase("drive")
		st.route = DRIVE
		st.rSeg = 1
		st.speed = 0
		st.mode = "run"
		st.arrived = false
		guard = 0
		while van.model.Parent and not st.arrived and not st.finished and guard < 1600 do
			guard += 1
			task.wait(0.1)
		end
		if st.finished or not van.model.Parent then
			return
		end
		task.wait(1.0)

		-- 6) BEAT — the ambush: the silhouette steps onto the trail, then it hits
		setPhase("crash")
		st.mode = "idle"
		for _, s in ipairs(van.smokeAnchors) do
			s.emitter.Rate = 0
		end
		local mon = buildMonster(workspace)
		local fwd = st.dir
		local monPos = st.pos + fwd * 16
		local monG = groundAt(monPos.X, monPos.Z) or st.suspY
		mon:PivotTo(CFrame.lookAt(Vector3.new(monPos.X, monG, monPos.Z), Vector3.new(st.pos.X, monG, st.pos.Z)))
		fire(R, "chase")
		task.wait(0.8)
		for _ = 1, 2 do
			if not mon.Parent then
				break
			end
			monPos = monPos - fwd * 3.0
			local mg = groundAt(monPos.X, monPos.Z) or monG
			mon:PivotTo(CFrame.lookAt(Vector3.new(monPos.X, mg, monPos.Z), Vector3.new(st.pos.X, mg, st.pos.Z)))
			task.wait(0.5)
		end
		Explosion.explode(ctx, st.pos + fwd * 3.5 + Vector3.new(0, 2.2, 0), {
			radius = 26,
			power = 1.15,
			debris = 12,
			scorch = true,
		})
		fire(R, "crash")
		-- roll-over: every part interpolates into the wreck pose (a hop, then the
		-- roof down) — the welded passengers ride along, still visible
		local yawAtCrash = yawOf(st.dir)
		local bodyCF = CFrame.new(st.pos.X, st.suspY, st.pos.Z) * CFrame.Angles(0, yawAtCrash, 0)
		st.wreckFrom = bodyCF
		local wreckG = groundAt(st.pos.X, st.pos.Z) or st.suspY
		st.wreckTo = CFrame.new(st.pos.X, wreckG + 2.05, st.pos.Z) * CFrame.Angles(0, yawAtCrash, 0) * CFrame.Angles(0, 0, math.rad(150))
		local rollParts = {}
		for _, e in ipairs(van.bodyParts) do
			rollParts[#rollParts + 1] = e
		end
		for _, w in ipairs(van.wheels) do
			rollParts[#rollParts + 1] = { p = w.p, cf = CFrame.new(w.lx, 1.05, w.lz) }
		end
		for _, d in ipairs(van.doors) do
			rollParts[#rollParts + 1] = { p = d.p, cf = d.closed }
		end
		van.rollParts = rollParts
		st.mode = "wreck"
		st.wreckT = 0
		st.onWrecked = function()
			startWreckFire(van, st)
		end
		task.wait(2.0)
		if mon.Parent then
			mon:Destroy()
		end
		task.wait(2.6)

		-- 7) BEAT — fade to black; the survivors wake up in the forest
		fire(R, "fade")
		task.wait(2.3)
		for i, p in ipairs(team) do
			local c = p.Character
			if c then
				local root = c:FindFirstChild("HumanoidRootPart")
				local weld = root and root:FindFirstChild("SeatWeld")
				if weld then
					weld:Destroy()
				end
			end
			place(p, i)
		end
		task.wait(0.6)
		fire(R, "end")
		st.finished = true
		fire(R, "engine", false)
		fire(R, "skid", false)
		fire(R, "forest", false)
		clearAttrs()
		for _, p in ipairs(team) do
			if ctx.onAwake then
				task.spawn(ctx.onAwake, p)
			end
		end
		-- the burnt wreck stays as scenery for a while, then is cleaned up
		task.delay(90, function()
			if van.model.Parent then
				van.model:Destroy()
			end
		end)
	end)
end

return IntroCut
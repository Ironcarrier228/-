-- IntroCut (ModuleScript, ServerScriptService.Main.IntroCut)
-- v0.9.4: the match-start cinematic. While the team is still standing in the lobby:
--   1. a window on the station facade explodes (debris, dust, camera shake),
--   2. a car comes down the south road and stops in front of the station,
--   3. the team boards it,
--   4. a monster silhouette picks them up and chases,
--   5. it catches the car — the car rolls over and burns,
--   6. fade to black; the survivors wake up in the forest (the match spawn).
-- Everything is built in code; client cues ride R.Fx as "cut_*" kinds (see
-- Effects.client.luau for the shake/fade director). The burnt wreck stays behind
-- as scenery; the monster and the burst props are cleaned up.

local IntroCut = {}

local function fire(R, kind, a)
	pcall(function()
		R.Fx:FireAllClients("cut_" .. kind, a)
	end)
end

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- one-shot debris + dust burst at a world position
local function burst(parent, pos, color, count, size)
	local anchor = part({
		Name = "BB_CutBurstAnchor",
		Size = Vector3.new(0.2, 0.2, 0.2),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CFrame = CFrame.new(pos),
	}, parent)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "BB_CutBurst"
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(color)
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, size * 0.15) })
	pe.Lifetime = NumberRange.new(0.4, 1.0)
	pe.Speed = NumberRange.new(6, 20)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Acceleration = Vector3.new(0, -26, 0)
	pe.Rate = count * 6
	pe.Enabled = true
	pe.Parent = anchor
	task.delay(0.35, function()
		if pe.Parent then
			pe.Rate = 0
			pe.Enabled = false
		end
	end)
	task.delay(3, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
	for _ = 1, count do
		local s = 0.2 + math.random() * 0.45
		local d = part({
			Name = "BB_CutDebris",
			Size = Vector3.new(s, s * 0.7, s * 1.3),
			Color = color,
			Material = Enum.Material.WoodPlanks,
			CFrame = CFrame.new(pos) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
		}, parent)
		d.Anchored = false -- velocity does nothing on an anchored part
		d.CanCollide = true
		d.AssemblyLinearVelocity = Vector3.new((math.random() - 0.5) * 20, 6 + math.random() * 12, (math.random() - 0.5) * 20)
		task.delay(8, function()
			if d.Parent then
				d:Destroy()
			end
		end)
	end
end

-- stylised code VAN (v0.9.4.2: ~1.8x bigger so a whole team fits inside and the
-- climb-in reads on camera); front faces local -Z so CFrame.lookAt drives it nose-first
local function buildCar(parent)
	local m = Instance.new("Model")
	m.Name = "BB_IntroCar"
	m.Parent = parent
	local body = Color3.fromRGB(52, 58, 62)
	local dark = Color3.fromRGB(22, 24, 26)
	local chassis = part({ Name = "Chassis", Size = Vector3.new(4.0, 1.6, 8.0), CFrame = CFrame.new(0, 1.6, 0), Color = body, Material = Enum.Material.Metal }, m)
	part({ Name = "Cabin", Size = Vector3.new(3.7, 3.4, 5.4), CFrame = CFrame.new(0, 4.1, 0.5), Color = dark, Material = Enum.Material.Metal }, m)
	part({ Name = "Windshield", Size = Vector3.new(3.3, 1.7, 0.16), CFrame = CFrame.new(0, 4.4, -2.28), Color = Color3.fromRGB(130, 160, 170), Material = Enum.Material.Glass, Transparency = 0.35 }, m)
	local wheels = {}
	for _, wx in ipairs({ -2.0, 2.0 }) do
		for _, wz in ipairs({ -2.8, 2.8 }) do
			local w = part({
				Name = "Wheel",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(1.6, 1.9, 1.9),
				CFrame = CFrame.new(wx, 0.95, wz) * CFrame.Angles(0, 0, math.pi / 2),
				Color = Color3.fromRGB(14, 14, 14),
				Material = Enum.Material.Rubber,
			}, m)
			w.CanCollide = false
			wheels[#wheels + 1] = w
		end
	end
	part({ Name = "HeadL", Size = Vector3.new(0.7, 0.4, 0.14), CFrame = CFrame.new(-1.3, 1.7, -4.05), Color = Color3.fromRGB(255, 240, 190), Material = Enum.Material.Neon }, m)
	part({ Name = "HeadR", Size = Vector3.new(0.7, 0.4, 0.14), CFrame = CFrame.new(1.3, 1.7, -4.05), Color = Color3.fromRGB(255, 240, 190), Material = Enum.Material.Neon }, m)
	part({ Name = "TailL", Size = Vector3.new(0.7, 0.4, 0.14), CFrame = CFrame.new(-1.3, 1.7, 4.05), Color = Color3.fromRGB(200, 30, 20), Material = Enum.Material.Neon }, m)
	part({ Name = "TailR", Size = Vector3.new(0.7, 0.4, 0.14), CFrame = CFrame.new(1.3, 1.7, 4.05), Color = Color3.fromRGB(200, 30, 20), Material = Enum.Material.Neon }, m)
	local glow = Instance.new("PointLight")
	glow.Name = "HeadGlow"
	glow.Range = 30
	glow.Brightness = 1.8
	glow.Color = Color3.fromRGB(255, 238, 190)
	glow.Shadows = false
	glow.Parent = chassis
	-- seat anchors (car-local, for the HumanoidRootPart): two columns, three rows
	local seats = {
		CFrame.new(-0.95, 2.9, -1.5),
		CFrame.new(0.95, 2.9, -1.5),
		CFrame.new(-0.95, 2.9, 0.3),
		CFrame.new(0.95, 2.9, 0.3),
		CFrame.new(-0.95, 2.9, 2.1),
		CFrame.new(0.95, 2.9, 2.1),
	}
	return m, wheels, seats
end

-- tall dark silhouette with two red eyes
local function buildMonster(parent)
	local m = Instance.new("Model")
	m.Name = "BB_IntroMonster"
	m.Parent = parent
	local skin = Color3.fromRGB(9, 9, 11)
	part({ Name = "Torso", Size = Vector3.new(1.7, 2.7, 0.9), CFrame = CFrame.new(0, 3.3, 0), Color = skin }, m)
	part({ Name = "Head", Size = Vector3.new(1.0, 1.1, 1.0), CFrame = CFrame.new(0, 5.2, 0), Color = skin }, m)
	part({ Name = "EyeL", Size = Vector3.new(0.16, 0.16, 0.08), CFrame = CFrame.new(-0.24, 5.3, -0.5), Color = Color3.fromRGB(255, 40, 26), Material = Enum.Material.Neon }, m)
	part({ Name = "EyeR", Size = Vector3.new(0.16, 0.16, 0.08), CFrame = CFrame.new(0.24, 5.3, -0.5), Color = Color3.fromRGB(255, 40, 26), Material = Enum.Material.Neon }, m)
	part({ Name = "ArmL", Size = Vector3.new(0.42, 3.6, 0.42), CFrame = CFrame.new(-1.15, 3.1, 0) * CFrame.Angles(0, 0, 0.22), Color = skin }, m)
	part({ Name = "ArmR", Size = Vector3.new(0.42, 3.6, 0.42), CFrame = CFrame.new(1.15, 3.1, 0) * CFrame.Angles(0, 0, -0.22), Color = skin }, m)
	part({ Name = "LegL", Size = Vector3.new(0.5, 2.2, 0.5), CFrame = CFrame.new(-0.45, 1.1, 0), Color = skin }, m)
	part({ Name = "LegR", Size = Vector3.new(0.5, 2.2, 0.5), CFrame = CFrame.new(0.45, 1.1, 0), Color = skin }, m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	return m
end

local function seatCF(seats, i)
	return seats[math.min(i, #seats)]
end

function IntroCut.play(ctx)
	task.spawn(function()
		local map, R, team, place = ctx.map, ctx.R, ctx.team, ctx.placeInForest
		if not (map and team and #team > 0) then
			return
		end
		-- freeze the team where they stand in the lobby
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

		-- BEAT 1 — across the road, an upper window of the BLACK PINE HOTEL blows
		-- out (the team spawns on the plaza facing +Z, the hotel facade is at
		-- world z≈1478 with its window grid starting at y=14 — visible from spawn)
		task.wait(1.5)
		local winPos = Vector3.new(46, 26, 1478)
		burst(map.root, winPos, Color3.fromRGB(255, 186, 84), 14, 0.55)
		burst(map.root, winPos, Color3.fromRGB(122, 122, 118), 10, 1.5)
		fire(R, "explode")
		task.wait(1.9)

		-- BEAT 2 — the car comes down the side road (plaza-local x -14..14 runs
		-- north-south in front of the station) and pulls up to the curb at the door
		local car, wheels, seats = buildCar(workspace)
		local path = {
			Vector3.new(6, 0, 1650),
			Vector3.new(6, 0, 1520),
			Vector3.new(14, 0, 1440),
		}
		local carPos = path[1]
		car:PivotTo(CFrame.lookAt(carPos, carPos + Vector3.new(0, 0, -1)))
		fire(R, "car")
		local seg, speed = 1, 38
		local guard = 0
		while seg < #path and guard < 600 do
			guard += 1
			task.wait(0.05)
			local target = path[seg + 1]
			local dir = target - carPos
			if dir.Magnitude < 2.5 then
				seg += 1
			else
				carPos += dir.Unit * speed * 0.05
				car:PivotTo(CFrame.lookAt(carPos, carPos + dir.Unit))
				for _, w in ipairs(wheels) do
					w.CFrame = w.CFrame * CFrame.Angles(0, -0.5, 0)
				end
			end
		end
		task.wait(1.0)

		-- BEAT 3 — the team boards: they step out beside the van's door and climb
		-- in one by one (an arc over the sill), so the chase cam shows them getting
		-- in instead of blinking into seats
		fire(R, "board")
		task.wait(1.1)
		for i, p in ipairs(team) do
			task.spawn(function()
				local c = p.Character
				if not c then
					return
				end
				task.wait(0.3 * (i - 1))
				if not c.Parent then
					return
				end
				-- 1) standing on the ground at the door side
				local doorCF = car:GetPivot() * CFrame.new(3.8, 2.6, 1.0) * CFrame.Angles(0, math.pi / 2, 0)
				c:PivotTo(doorCF)
				task.wait(0.5)
				if not c.Parent then
					return
				end
				-- 2) climb: door -> over the sill -> seat
				local seat = car:GetPivot() * seatCF(seats, i)
				local from = c:GetPivot()
				local mid = from:Lerp(seat, 0.5) + Vector3.new(0, 1.8, 0)
				for _, leg in ipairs({ { from, mid }, { mid, seat } }) do
					for t = 0.2, 1.01, 0.2 do
						if not c.Parent then
							return
						end
						c:PivotTo(leg[1]:Lerp(leg[2], t))
						task.wait(0.06)
					end
				end
				c:PivotTo(seat)
			end)
		end
		task.wait(3.4)

		-- BEAT 4 — the silhouette appears behind: the car whips around and flees
		-- EAST along the main road (the side road dead-ends into the CINEMA, the
		-- main road runs open from x=-110 to x=110)
		local mon = buildMonster(workspace)
		local startCF = car:GetPivot()
		local fleeCF = CFrame.lookAt(carPos, carPos + Vector3.new(1, 0, 0))
		local turn = 0
		while turn < 1 do
			turn += 0.1
			task.wait(0.05)
			car:PivotTo(startCF:Lerp(fleeCF, math.min(1, turn)))
		end
		local dir = fleeCF.LookVector
		local gap = 26
		local monPos = carPos - dir * gap
		mon:PivotTo(CFrame.lookAt(monPos, monPos + dir))
		fire(R, "chase")
		speed = 36
		local ct, guard2 = 0, 0
		while gap > 4 and guard2 < 400 do
			guard2 += 1
			ct += 0.05
			task.wait(0.05)
			if ct > 1.5 then
				speed = math.max(9, speed - 12 * 0.05) -- the engine is dying
			end
			carPos += dir * speed * 0.05
			car:PivotTo(CFrame.lookAt(carPos, carPos + dir))
			for _, w in ipairs(wheels) do
				w.CFrame = w.CFrame * CFrame.Angles(0, -0.6, 0)
			end
			for i, p in ipairs(team) do
				local c = p.Character
				if c then
					c:PivotTo(car:GetPivot() * seatCF(seats, i))
				end
			end
			gap = math.max(2.5, gap - (36 - speed) * 0.05)
			monPos = carPos - dir * gap
			mon:PivotTo(CFrame.lookAt(monPos, monPos + dir))
		end

		-- BEAT 5 — it catches the car: roll-over and fire
		fire(R, "crash")
		mon:PivotTo(car:GetPivot() * CFrame.new(0, 0.5, 6))
		-- a Model has no CFrame property to tween: roll it frame by frame instead
		task.spawn(function()
			local from = car:GetPivot()
			local to = from * CFrame.Angles(0, 0, math.rad(158)) * CFrame.new(0, -1.1, 0)
			local t = 0
			while t < 1.7 do
				t += 0.05
				task.wait(0.05)
				if car.Parent then
					car:PivotTo(from:Lerp(to, math.min(1, t / 1.7)))
				end
			end
			if car.Parent then
				car:PivotTo(to)
			end
		end)
		local fireAnchor = part({ Name = "BB_WreckFireAnchor", Size = Vector3.new(0.4, 0.4, 0.4), Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CFrame = car:GetPivot() * CFrame.new(0, 5.2, 0.3) }, car)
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
			if fireAnchor.Parent then
				flash.Brightness = 2.2 -- settles into a steady wreck glow
			end
		end)

		-- BEAT 6 — fade to black; the survivors wake up in the forest
		task.wait(2.6)
		fire(R, "fade")
		task.wait(2.4)
		for i, p in ipairs(team) do
			place(p, i)
		end
		task.wait(0.7)
		fire(R, "end")
		for _, p in ipairs(team) do
			p:SetAttribute("Cutscene", nil)
			if ctx.onAwake then
				task.spawn(ctx.onAwake, p)
			end
		end
		mon:Destroy()
		-- the burning wreck stays where it crashed as scenery for a while, then is cleaned up
		task.delay(90, function()
			if car.Parent then
				car:Destroy()
			end
		end)
	end)
end

return IntroCut
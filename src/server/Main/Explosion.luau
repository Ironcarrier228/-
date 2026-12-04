-- Explosion (ModuleScript, ServerScriptService.Main.Explosion)
-- v0.9.5: the server-authoritative explosion system. One call produces:
--   * world effects every player sees (bright flash, fireball, shockwave ring,
--     volumetric smoke, sparks, physical debris chunks, a scorch mark on the
--     ground, optional lingering fire),
--   * real physics: unanchored world parts inside the radius take an impulse
--     that falls off with distance (light props fly, heavy ones barely move),
--   * optional damage to player humanoids with the same falloff,
--   * one "cut_boom" cue per explosion — the clients turn it into a screen
--     flash, a camera shake and a distance-delayed boom sound.
-- Everything temporary is cleaned through Debris; the map itself and the
-- cutscene car are excluded from impulses so an explosion can never wreck the
-- world or the story vehicles. Particle counts and chunk counts are capped.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")

local Explosion = {}

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function emitter(props, parent)
	local pe = Instance.new("ParticleEmitter")
	for k, v in pairs(props) do
		pe[k] = v
	end
	pe.Enabled = true
	pe.Parent = parent
	return pe
end

-- eased 0->1 helpers
local function smooth(t)
	return t * t * (3 - 2 * t)
end

function Explosion.explode(ctx, pos, opts)
	opts = opts or {}
	local radius = opts.radius or 24
	local power = opts.power or 1
	local parent = (ctx and ctx.map and ctx.map.root) or workspace
	task.spawn(function()
		local t0 = os.clock()

		-- ---------- 1. flash + light ----------
		local flashAnchor = part({
			Name = "BB_BoomFlash",
			Size = Vector3.new(0.4, 0.4, 0.4),
			Transparency = 1,
			CFrame = CFrame.new(pos),
		}, parent)
		local flash = Instance.new("PointLight")
		flash.Name = "BB_BoomLight"
		flash.Range = radius * 2.6
		flash.Brightness = 9 * power
		flash.Color = Color3.fromRGB(255, 232, 180)
		flash.Shadows = false
		flash.Parent = flashAnchor
		task.spawn(function()
			local t = 0
			while t < 0.35 and flash.Parent do
				t += 0.05
				flash.Brightness = math.max(0, 9 * power * (1 - t / 0.35))
				task.wait(0.05)
			end
		end)
		Debris:AddItem(flashAnchor, 1.2)

		-- ---------- 2. fireball + smoke core ----------
		local fireball = part({
			Name = "BB_BoomFire",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1.5, 1.5, 1.5),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(255, 190, 90),
			Material = Enum.Material.Neon,
			Transparency = 0.15,
		}, parent)
		local smokeCore = part({
			Name = "BB_BoomSmokeCore",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(70, 66, 62),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.45,
		}, parent)
		task.spawn(function()
			local t = 0
			while t < 0.9 and fireball.Parent do
				t += 0.05
				local k = math.min(1, t / 0.4)
				local s = 1.5 + (radius * 1.45 - 1.5) * smooth(k)
				if fireball.Parent then
					fireball.Size = Vector3.new(s, s, s)
					fireball.Transparency = math.min(0.95, 0.15 + t * 1.5)
					fireball.Color = fireball.Color:Lerp(Color3.fromRGB(160, 60, 25), math.min(1, t * 2.2))
				end
				local k2 = math.min(1, t / 0.8)
				local s2 = 1 + (radius * 1.15 - 1) * smooth(k2)
				if smokeCore.Parent then
					smokeCore.Size = Vector3.new(s2, s2, s2)
					smokeCore.Transparency = 0.45 + k2 * 0.5
				end
				task.wait(0.05)
			end
		end)
		Debris:AddItem(fireball, 1.6)
		Debris:AddItem(smokeCore, 3)

		-- ---------- 3. shockwave ----------
		local wave = part({
			Name = "BB_BoomWave",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(2, 2, 2),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(235, 235, 230),
			Material = Enum.Material.Neon,
			Transparency = 0.72,
		}, parent)
		task.spawn(function()
			local t = 0
			while t < 0.5 and wave.Parent do
				t += 0.05
				local s = 2 + (radius * 2.7 - 2) * smooth(math.min(1, t / 0.5))
				wave.Size = Vector3.new(s, s, s)
				wave.Transparency = 0.72 + math.min(0.28, t * 0.6)
				task.wait(0.05)
			end
		end)
		Debris:AddItem(wave, 1)

		-- ---------- 4. smoke plume + sparks ----------
		local plumeAnchor = part({ Name = "BB_BoomSmokeAnchor", Size = Vector3.new(0.3, 0.3, 0.3), Transparency = 1, CFrame = CFrame.new(pos) }, parent)
		local smoke = emitter({
			Name = "BB_BoomSmoke",
			Texture = "rbxasset://textures/particles/smoke_main.dds",
			Color = ColorSequence.new(Color3.fromRGB(58, 55, 52), Color3.fromRGB(120, 116, 110)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 9) }),
			Lifetime = NumberRange.new(2.5, 5.5),
			Speed = NumberRange.new(5, 13),
			SpreadAngle = Vector2.new(30, 30),
			Acceleration = Vector3.new(0, 5, 0),
			Rate = 70,
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) }),
			LightEmission = 0,
		}, plumeAnchor)
		task.delay(0.8, function()
			if smoke.Parent then
				smoke.Rate = 0
			end
		end)
		Debris:AddItem(plumeAnchor, 9)

		local sparkAnchor = part({ Name = "BB_BoomSparkAnchor", Size = Vector3.new(0.3, 0.3, 0.3), Transparency = 1, CFrame = CFrame.new(pos) }, parent)
		local sparks = emitter({
			Name = "BB_BoomSparks",
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(Color3.fromRGB(255, 226, 140), Color3.fromRGB(255, 120, 40)),
			Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0.1) }),
			Lifetime = NumberRange.new(0.25, 0.85),
			-- NumberRange is not arithmetic in Luau: scale the bounds, not the range
			Speed = NumberRange.new(18 * power, 48 * power),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -34, 0),
			Rate = 420,
			LightEmission = 1,
		}, sparkAnchor)
		task.delay(0.14, function()
			if sparks.Parent then
				sparks.Rate = 0
				sparks.Enabled = false
			end
		end)
		Debris:AddItem(sparkAnchor, 2.5)

		-- ---------- 5. physical debris chunks (capped) ----------
		local chunkCount = math.clamp(opts.debris or 10, 0, 14)
		local chunkColor = opts.debrisColor or Color3.fromRGB(64, 58, 52)
		for _ = 1, chunkCount do
			local s = 0.25 + math.random() * 0.5
			local dirA = math.random() * math.pi * 2
			local off = Vector3.new(math.cos(dirA), 0, math.sin(dirA)) * (0.4 + math.random() * 1.2)
			local d = Instance.new("Part")
			d.Name = "BB_BoomDebris"
			d.Size = Vector3.new(s, s * (0.6 + math.random() * 0.7), s * (0.9 + math.random() * 0.8))
			d.Color = chunkColor
			d.Material = opts.debrisMaterial or Enum.Material.Concrete
			d.CFrame = CFrame.new(pos + off + Vector3.new(0, 0.3 + math.random() * 0.8, 0))
				* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
			d.Anchored = false
			d.CanCollide = true
			d.AssemblyLinearVelocity = Vector3.new(
				math.cos(dirA) * (9 + math.random() * 17),
				7 + math.random() * 14,
				math.sin(dirA) * (9 + math.random() * 17)
			) * math.max(0.5, math.sqrt(power))
			d.AssemblyAngularVelocity = Vector3.new(
				(math.random() - 0.5) * 22,
				(math.random() - 0.5) * 22,
				(math.random() - 0.5) * 22
			)
			d.Parent = parent
			Debris:AddItem(d, 10 + math.random() * 6)
		end

		-- ---------- 6. scorch mark on the surface ----------
		if opts.scorch ~= false then
			local rayP = RaycastParams.new()
			rayP.FilterType = Enum.RaycastFilterType.Include
			rayP.FilterDescendantsInstances = { workspace.Terrain }
			local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -60, 0), rayP)
			local groundY = hit and hit.Position.Y or (pos.Y - 1)
			local scorch = part({
				Name = "BB_BoomScorch",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.14, radius * 1.05, radius * 1.05),
				CFrame = CFrame.new(pos.X, groundY + 0.09, pos.Z) * CFrame.Angles(0, 0, math.pi / 2),
				Color = Color3.fromRGB(16, 14, 12),
				Material = Enum.Material.Slate,
				Transparency = 0.35,
			}, parent)
			scorch.CanCollide = false
			Debris:AddItem(scorch, 75)
		end

		-- ---------- 7. lingering fire (optional, e.g. the crash) ----------
		if opts.fire then
			local fireAnchor = part({ Name = "BB_BoomFireAnchor", Size = Vector3.new(0.3, 0.3, 0.3), Transparency = 1, CFrame = CFrame.new(pos) }, parent)
			emitter({
				Name = "BB_BoomFirePlume",
				Texture = "rbxasset://textures/particles/fire_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(200, 60, 20)),
				Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0.3) }),
				Lifetime = NumberRange.new(0.5, 1.1),
				Speed = NumberRange.new(2, 5),
				SpreadAngle = Vector2.new(24, 24),
				Acceleration = Vector3.new(0, 9, 0),
				Rate = 70,
				LightEmission = 1,
			}, fireAnchor)
			Debris:AddItem(fireAnchor, opts.fireLife or 18)
		end

		-- ---------- 8. physics: push nearby unanchored world parts ----------
		local exclude = {}
		if ctx and ctx.map and ctx.map.root then
			table.insert(exclude, ctx.map.root)
		end
		if ctx and ctx.team then
			for _, pl in ipairs(ctx.team) do
				if pl.Character then
					table.insert(exclude, pl.Character)
				end
			end
		end
		local van = workspace:FindFirstChild("BB_IntroCar")
		if van then
			table.insert(exclude, van)
		end
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = exclude
		op.MaxParts = 60
		local reach = radius * 1.7
		local bounds = workspace:GetPartBoundsInRadius(pos, reach, op)
		for _, bp in ipairs(bounds) do
			if bp and bp.Parent and not bp.Anchored and bp:IsA("BasePart") then
				local delta = bp.Position - pos
				local dist = delta.Magnitude
				if dist <= reach then
					local fall = math.clamp(1 - dist / reach, 0.12, 1)
					if delta.Magnitude < 0.05 then
						delta = Vector3.new(math.random() - 0.5, 1, math.random() - 0.5)
					end
					pcall(function()
						bp:ApplyImpulse(delta.Unit * (520 * power * fall))
						bp:ApplyAngularImpulse(Vector3.new(
							(math.random() - 0.5) * 60 * fall,
							(math.random() - 0.5) * 60 * fall,
							(math.random() - 0.5) * 60 * fall
						))
					end)
					-- pre-authorised breakables only (attribute tag), never the map itself
					if opts.breakTag and bp:GetAttribute(opts.breakTag) then
						bp:Destroy()
					end
				end
			end
		end

		-- ---------- 9. damage with distance falloff ----------
		local dmg = opts.damage or 0
		if dmg > 0 then
			for _, pl in ipairs(Players:GetPlayers()) do
				local c = pl.Character
				local root = c and c:FindFirstChild("HumanoidRootPart")
				local hum = c and c:FindFirstChildOfClass("Humanoid")
				if root and hum and hum.Health > 0 then
					local dist = (root.Position - pos).Magnitude
					if dist <= radius * 1.35 then
						local fall = math.clamp(1 - dist / (radius * 1.35), 0, 1)
						pcall(function()
							hum:TakeDamage(dmg * fall)
						end)
					end
				end
			end
		end

		-- ---------- 10. one cue for every client (flash / shake / delayed sound) ----------
		if ctx and ctx.R then
			pcall(function()
				ctx.R.Fx:FireAllClients("cut_boom", {
					pos = pos,
					power = power,
					radius = radius,
				})
			end)
		end
		if opts.debug then
			print(("[BlackBor] explosion r=%d p=%.2f at %s (%.2fs)"):format(radius, power, tostring(pos), os.clock() - t0))
		end
	end)
end

return Explosion
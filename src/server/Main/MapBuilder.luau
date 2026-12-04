-- MapBuilder (ModuleScript, ServerScriptService.Main.MapBuilder)
-- Builds the lobby station and the park from Terrain and simple modular parts.
-- All art here is placeholder-quality modular geometry made in code; replace the
-- marked models with your own MeshParts later if you want (see README).

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Audio = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Audio"))

local MapBuilder = {}

local terrain = workspace.Terrain
local rng = Random.new(20261203) -- fixed seed: the forest layout is the same every match

-- ===================== helpers =====================
local C = {
	wood = Color3.fromRGB(92, 70, 52), woodDark = Color3.fromRGB(60, 46, 36), plank = Color3.fromRGB(120, 96, 70),
	concrete = Color3.fromRGB(110, 112, 108), metal = Color3.fromRGB(80, 84, 88), rust = Color3.fromRGB(112, 70, 48),
	roof = Color3.fromRGB(56, 60, 58), tent = Color3.fromRGB(70, 92, 78), paper = Color3.fromRGB(225, 215, 190),
	pine = Color3.fromRGB(34, 56, 40), pine2 = Color3.fromRGB(28, 48, 36), bark = Color3.fromRGB(70, 54, 42),
	birch = Color3.fromRGB(210, 210, 200), leaf = Color3.fromRGB(64, 84, 50), rock = Color3.fromRGB(88, 90, 92),
	warm = Color3.fromRGB(255, 200, 130), red = Color3.fromRGB(200, 60, 50),
}

local partMade = 0
local function part(props, parent)
	-- v0.9.7.4: the map is thousands of parts; on slow machines a single build
	-- thread can exhaust Roblox's per-thread execution budget. One yield per 400
	-- parts keeps the build moving without a measurable wall-clock cost.
	partMade += 1
	if partMade % 400 == 0 then
		task.wait()
	end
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

local function box(parent, size, cf, color, material, name)
	return part({ Name = name or "Part", Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.SmoothPlastic }, parent)
end

local function deco(p)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function cyl(parent, height, radius, cf, color, material)
	return part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, radius * 2, radius * 2), CFrame = cf * CFrame.Angles(0, 0, math.pi / 2), Color = color, Material = material or Enum.Material.SmoothPlastic }, parent)
end

local function folder(name, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function light(parent, range, brightness, color, kind)
	local l = Instance.new(kind or "PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color or C.warm
	l.Shadows = false
	l.Parent = parent
	return l
end

local function surfaceText(p, face, text, size, color, bg)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face or Enum.NormalId.Front
	sg.CanvasSize = size or Vector2.new(400, 200)
	sg.LightInfluence = 1
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = bg and 0 or 1
	l.BackgroundColor3 = bg or Color3.new(0, 0, 0)
	l.TextColor3 = color or Color3.fromRGB(30, 30, 30)
	l.Font = Enum.Font.SpecialElite
	l.TextScaled = true
	l.TextWrapped = true
	l.Text = text
	l.Parent = sg
	return l
end

-- newer materials: fall back if an engine build does not know the name (never crash the map)
local function mat(name, fallback)
	local ok, m = pcall(function()
		return Enum.Material[name]
	end)
	return ok and m or fallback
end
local M_LEAF = mat("LeafyGrass", Enum.Material.Grass)
local M_ROOF = mat("RoofShingles", Enum.Material.Slate)
local M_PLASTER = mat("Plaster", Enum.Material.SmoothPlastic)

-- a cylinder between two points (for curved trunks and branches)
local function limb(parent, a, b, radius, color, material)
	local len = (b - a).Magnitude
	if len < 0.05 then
		return nil
	end
	return part({ Name = "Limb", Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, radius * 2, radius * 2), CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0), Color = color, Material = material or Enum.Material.Wood }, parent)
end

-- v0.7 houses: a pitched roof (two wedges rising to a ridge along local X) with fascia, ridge cap
-- and overhang. cf = centre of the roof base (eave height); the wedges' triangular ends close the gables.
local function gableRoof(parent, cf, length, depth, rise, color)
	color = color or Color3.fromRGB(70, 52, 44)
	for _, side in ipairs({ -1, 1 }) do
		local w = part({ Name = "RoofSlope", Shape = Enum.PartType.Wedge, Size = Vector3.new(length, rise, depth / 2), CFrame = cf * CFrame.Angles(0, side == 1 and math.pi or 0, 0) * CFrame.new(0, rise / 2, -depth / 4), Color = color, Material = M_ROOF }, parent)
		w.CastShadow = true
		-- fascia board along the eave
		deco(box(parent, Vector3.new(length + 0.2, 0.5, 0.3), cf * CFrame.new(0, 0.1, side * (depth / 2 + 0.1)), Color3.fromRGB(46, 34, 28), Enum.Material.Wood))
	end
	deco(box(parent, Vector3.new(length + 0.4, 0.5, 0.9), cf * CFrame.new(0, rise + 0.1, 0), Color3.fromRGB(40, 32, 28), Enum.Material.Wood, "RidgeCap"))
end

-- a window fixed on the outside of a wall: frame, cross bars, dark glass, sill and shutters.
-- cf: centre of the window, its -Z (front) pointing away from the wall
local function windowDeco(parent, cf, w, h, lit)
	local frameC = Color3.fromRGB(64, 46, 34)
	local glass = deco(box(parent, Vector3.new(w, h, 0.1), cf * CFrame.new(0, 0, -0.05), lit and Color3.fromRGB(255, 196, 120) or Color3.fromRGB(24, 30, 36), lit and Enum.Material.Neon or Enum.Material.Glass, "WindowPane"))
	glass.Transparency = lit and 0.35 or 0.1
	for _, sp in ipairs({ { w + 0.6, 0.3, 0, h / 2 + 0.15 }, { w + 0.6, 0.3, 0, -h / 2 - 0.15 }, { 0.3, h, -w / 2 - 0.15, 0 }, { 0.3, h, w / 2 + 0.15, 0 }, { 0.15, h, 0, 0 }, { w, 0.15, 0, 0 } }) do
		deco(box(parent, Vector3.new(sp[1], sp[2], 0.25), cf * CFrame.new(sp[3], sp[4], -0.15), frameC, Enum.Material.Wood))
	end
	deco(box(parent, Vector3.new(w + 1, 0.25, 0.6), cf * CFrame.new(0, -h / 2 - 0.35, -0.3), frameC, Enum.Material.Wood)) -- sill
	for _, sx in ipairs({ -1, 1 }) do -- shutters
		local sh = deco(box(parent, Vector3.new(w / 2, h + 0.2, 0.15), cf * CFrame.new(sx * (w * 0.75 + 0.35), 0, -0.1) * CFrame.Angles(0, sx * 0.25, 0), Color3.fromRGB(52, 70, 58), Enum.Material.WoodPlanks))
		for k = -1, 1 do
			deco(box(parent, Vector3.new(w / 2 - 0.2, 0.08, 0.05), sh.CFrame * CFrame.new(0, k * h / 3, -0.09), Color3.fromRGB(38, 52, 42), Enum.Material.Wood))
		end
	end
	if lit then
		light(glass, 14, 0.8, Color3.fromRGB(255, 180, 110))
	end
end

-- v0.8: a small wooden house on stilts (vertical board walls, frame posts, gable plank roof,
-- Z-brace door and shutters, wall lanterns, a wraparound porch with railings, side stairs,
-- barrels and a crate). cf = centre of the floor top; the door faces -Z.
-- opt: w, d (house), wallH, porch (porch width), height (ground -> floor top), lit, stairsSide (-1/1)
local function stiltHouse(parent, cf, opt)
	opt = opt or {}
	local w, d, wallH = opt.w or 12, opt.d or 10, opt.wallH or 7.4
	local p, H = opt.porch or 2.8, opt.height or 4
	local m = model(opt.name or "StiltHouse", parent)
	local board = Color3.fromRGB(104, 78, 56)
	local boardDark = Color3.fromRGB(70, 52, 38)
	local frame = Color3.fromRGB(58, 42, 30)
	local roofC = Color3.fromRGB(66, 50, 40)
	local x0, x1 = -(w / 2 + p), w / 2 + p -- deck extents (porch on front and both sides)
	local z0, z1 = -(d / 2 + p), d / 2
	local at = function(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	-- deck + joists + skirt boards
	box(m, Vector3.new(x1 - x0, 0.5, z1 - z0), at((x0 + x1) / 2, -0.25, (z0 + z1) / 2), board, Enum.Material.WoodPlanks, "Deck")
	for _, z in ipairs({ z0 + 0.2, z1 - 0.2 }) do
		deco(box(m, Vector3.new(x1 - x0 + 0.2, 0.7, 0.3), at((x0 + x1) / 2, -0.75, z), frame, Enum.Material.Wood))
	end
	for _, x in ipairs({ x0 + 0.2, x1 - 0.2 }) do
		deco(box(m, Vector3.new(0.3, 0.7, z1 - z0), at(x, -0.75, (z0 + z1) / 2), frame, Enum.Material.Wood))
	end
	-- stilts with X bracing
	local sxs = { x0 + 0.4, 0, x1 - 0.4 }
	local szs = { z0 + 0.4, z1 - 0.4 }
	for _, sx in ipairs(sxs) do
		for _, sz in ipairs(szs) do
			local sl = H + 1.2 + (opt.sink or 0)
			box(m, Vector3.new(0.8, sl, 0.8), at(sx, -sl / 2 - 0.3, sz), frame, Enum.Material.Wood, "Stilt")
		end
	end
	if H > 2 then
		for i = 1, #sxs - 1 do
			for _, sz in ipairs(szs) do
				local a = cf * Vector3.new(sxs[i], -0.6, sz)
				local b = cf * Vector3.new(sxs[i + 1], -H + 0.4, sz)
				local c2 = cf * Vector3.new(sxs[i], -H + 0.4, sz)
				local d2 = cf * Vector3.new(sxs[i + 1], -0.6, sz)
				for _, pr in ipairs({ { a, b }, { c2, d2 } }) do
					local len = (pr[2] - pr[1]).Magnitude
					deco(box(m, Vector3.new(0.25, 0.4, len), CFrame.lookAt((pr[1] + pr[2]) / 2, pr[2]), boardDark, Enum.Material.Wood, "Brace"))
				end
			end
		end
	end
	-- walls: vertical boards (WoodPlanks turned 90 degrees) with frame posts and beams
	local function wall(cx, cz, len, alongX, h, yBase)
		yBase = yBase or 0
		if alongX then
			return box(m, Vector3.new(h, len, 0.4), at(cx, yBase + h / 2, cz) * CFrame.Angles(0, 0, math.pi / 2), board, Enum.Material.WoodPlanks, "Wall")
		end
		return box(m, Vector3.new(0.4, h, len), at(cx, yBase + h / 2, cz), board, Enum.Material.WoodPlanks, "Wall")
	end
	local dw, dh = 3.4, 6.2
	-- front wall with a door gap in the middle
	local side = (w - dw) / 2
	wall(-(dw / 2 + side / 2), -d / 2, side, true, wallH)
	wall(dw / 2 + side / 2, -d / 2, side, true, wallH)
	wall(0, -d / 2, dw, true, wallH - dh, dh)
	wall(0, d / 2, w, true, wallH)
	wall(-w / 2, 0, d, false, wallH)
	wall(w / 2, 0, d, false, wallH)
	-- vertical batten strips on the side walls (the board look)
	for _, sx in ipairs({ -1, 1 }) do
		for k = -2, 2 do
			deco(box(m, Vector3.new(0.12, wallH - 0.4, 0.25), at(sx * (w / 2 + 0.25), wallH / 2, k * d / 5.2), boardDark, Enum.Material.Wood))
		end
	end
	box(m, Vector3.new(w + 0.2, 0.3, d + 0.2), at(0, wallH + 0.15, 0), boardDark, Enum.Material.WoodPlanks, "Ceiling")
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			box(m, Vector3.new(0.9, wallH + 0.3, 0.9), at(sx * w / 2, wallH / 2, sz * d / 2), frame, Enum.Material.Wood, "Post")
		end
	end
	for _, y in ipairs({ 0.35, wallH - 0.2 }) do -- sill and top beams
		deco(box(m, Vector3.new(w + 0.6, 0.5, 0.25), at(0, y, -d / 2 - 0.3), frame, Enum.Material.Wood))
		deco(box(m, Vector3.new(w + 0.6, 0.5, 0.25), at(0, y, d / 2 + 0.3), frame, Enum.Material.Wood))
		deco(box(m, Vector3.new(0.25, 0.5, d + 0.6), at(-w / 2 - 0.3, y, 0), frame, Enum.Material.Wood))
		deco(box(m, Vector3.new(0.25, 0.5, d + 0.6), at(w / 2 + 0.3, y, 0), frame, Enum.Material.Wood))
	end
	-- door frame and a REAL hinged door (v0.9): closed by default, tagged BB_Door for the
	-- server Doors module (ProximityPrompt open/close with creak, wobble, kick-through physics)
	for _, sx in ipairs({ -1, 1 }) do
		deco(box(m, Vector3.new(0.35, dh, 0.6), at(sx * (dw / 2 + 0.05), dh / 2, -d / 2), frame, Enum.Material.Wood))
	end
	deco(box(m, Vector3.new(dw + 0.8, 0.4, 0.6), at(0, dh + 0.1, -d / 2), frame, Enum.Material.Wood))
	local hingeCF = at(-dw / 2 + 0.2, 0, -d / 2 + 0.15)
	local pw, ph = dw - 0.4, dh - 0.3
	local door = box(m, Vector3.new(pw, ph, 0.25), hingeCF * CFrame.new(pw / 2, ph / 2 + 0.1, 0), board, Enum.Material.WoodPlanks, "Door")
	door:SetAttribute("BB_Door", true)
	door:SetAttribute("BB_OpenAngle", -100)
	-- invisible hinge anchor read by the server-side door system
	local hingePart = box(m, Vector3.new(0.5, 0.5, 0.5), hingeCF, Color3.new(), nil, "DoorHinge")
	hingePart.Transparency = 1
	hingePart.CanCollide = false
	hingePart.CanQuery = false
	hingePart.CanTouch = false
	hingePart.CastShadow = false
	-- Z-brace deco is parented to the door so it swings with it (part hierarchy)
	for _, y in ipairs({ -ph * 0.35, ph * 0.35 }) do
		deco(box(door, Vector3.new(pw - 0.5, 0.35, 0.12), CFrame.new(0, y, -0.18), boardDark, Enum.Material.Wood))
	end
	deco(box(door, Vector3.new(0.35, math.sqrt((pw - 0.6) ^ 2 + (ph * 0.7) ^ 2), 0.12), CFrame.new(0, 0, -0.18) * CFrame.Angles(0, 0, -math.atan2(pw - 0.6, ph * 0.7)), boardDark, Enum.Material.Wood))
	-- metal handle (both faces) and hinge straps on the frame side
	deco(box(door, Vector3.new(0.5, 0.22, 0.14), CFrame.new(pw / 2 - 0.45, -0.2, -0.19), Color3.fromRGB(50, 50, 54), Enum.Material.Metal))
	deco(box(door, Vector3.new(0.5, 0.22, 0.14), CFrame.new(pw / 2 - 0.45, -0.2, 0.19), Color3.fromRGB(50, 50, 54), Enum.Material.Metal))
	for _, y in ipairs({ ph * 0.2, ph * 0.8 }) do
		deco(box(m, Vector3.new(0.55, 0.28, 0.3), hingeCF * CFrame.new(0.1, y, 0), Color3.fromRGB(60, 60, 64), Enum.Material.Metal, "HingeStrap"))
	end
	-- windows with closed Z-brace shutters on the back, open ones on the sides
	local function shutterWindow(wcf, ww, wh)
		deco(box(m, Vector3.new(ww + 0.6, wh + 0.6, 0.2), wcf * CFrame.new(0, 0, -0.1), frame, Enum.Material.Wood))
		for _, sx in ipairs({ -1, 1 }) do
			local scf = wcf * CFrame.new(sx * ww / 4, 0, -0.3)
			deco(box(m, Vector3.new(wh, ww / 2 - 0.05, 0.18), scf * CFrame.Angles(0, 0, math.pi / 2), board, Enum.Material.WoodPlanks))
			for _, y in ipairs({ -wh * 0.33, wh * 0.33 }) do
				deco(box(m, Vector3.new(ww / 2 - 0.2, 0.25, 0.08), scf * CFrame.new(0, y, -0.12), boardDark, Enum.Material.Wood))
			end
			deco(box(m, Vector3.new(0.22, wh * 0.78, 0.08), scf * CFrame.new(0, 0, -0.12) * CFrame.Angles(0, 0, sx * math.atan2(ww / 2 - 0.4, wh * 0.66)), boardDark, Enum.Material.Wood))
		end
	end
	shutterWindow(at(0, 4.2, d / 2 + 0.2) * CFrame.Angles(0, math.pi, 0), 3, 2.6)
	shutterWindow(at(-(w / 2 - 1.8), 4.2, -d / 2 - 0.2), 2.4, 2.4)
	for _, sx in ipairs({ -1, 1 }) do
		windowDeco(m, at(sx * (w / 2 + 0.25), 4.2, 0) * CFrame.Angles(0, sx * -math.pi / 2, 0), 2.8, 2.4, opt.lit)
	end
	-- gable roof with closed gable ends
	local rise, rd, rl = 3.4, d + 2 * p * 0.75, w + 2.2
	gableRoof(m, at(0, wallH + 0.3, 0), rl, rd, rise, roofC)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sgn in ipairs({ 0, 1 }) do
			local g = part({ Name = "Gable", Shape = Enum.PartType.Wedge, Size = Vector3.new(0.4, rise, d / 2), CFrame = at(sx * w / 2, wallH + 0.3, 0) * CFrame.Angles(0, sgn == 1 and math.pi or 0, 0) * CFrame.new(0, rise / 2 - 0.05, -d / 4), Color = board, Material = Enum.Material.WoodPlanks }, m)
			g.CanCollide = false
		end
	end
	-- porch roof posts at the deck corners
	for _, sx in ipairs({ x0 + 0.3, x1 - 0.3 }) do
		box(m, Vector3.new(0.6, wallH + 0.3, 0.6), at(sx, wallH / 2, z0 + 0.3), frame, Enum.Material.Wood, "PorchPost")
	end
	-- railings around the porch, with a gap for the stairs
	local ss = opt.stairsSide or -1
	local function railRun(a, b, gapFrom, gapTo)
		local dir = b - a
		local len = dir.Magnitude
		local n = math.max(1, math.floor(len / 0.7))
		local function inGap(t)
			if not gapFrom then
				return false
			end
			return t >= gapFrom and t <= gapTo
		end
		for i = 0, n do
			local t = i / n
			if not inGap(t * len) then
				local pt = a:Lerp(b, t)
				local thick = (i % 4 == 0) and 0.4 or 0.16
				deco(box(m, Vector3.new(thick, 2.6, thick), at(pt.X, 1.3, pt.Z), (i % 4 == 0) and frame or boardDark, Enum.Material.Wood, "Baluster"))
			end
		end
		local segs = gapFrom and { { 0, gapFrom }, { gapTo, len } } or { { 0, len } }
		for _, sg in ipairs(segs) do
			if sg[2] - sg[1] > 0.3 then
				local pa, pb = a + dir.Unit * sg[1], a + dir.Unit * sg[2]
				local mid = (pa + pb) / 2
				for _, y in ipairs({ 2.7, 0.35 }) do
					local r = box(m, Vector3.new(0.3, 0.3, sg[2] - sg[1]), CFrame.lookAt(cf * Vector3.new(mid.X, y, mid.Z), cf * Vector3.new(pb.X, y, pb.Z)), frame, Enum.Material.Wood, "Rail")
					r.CanCollide = y > 1
				end
			end
		end
	end
	local fx0, fx1, fz = x0 + 0.15, x1 - 0.15, z0 + 0.15
	railRun(Vector3.new(fx0, 0, fz), Vector3.new(fx1, 0, fz))
	-- side rails; the stairs side gets the gap right after the front corner
	local sideGap = { 0.4, p + 0.2 }
	railRun(Vector3.new(fx0, 0, fz), Vector3.new(fx0, 0, z1 - 0.15), ss == -1 and sideGap[1] or nil, ss == -1 and sideGap[2] or nil)
	railRun(Vector3.new(fx1, 0, fz), Vector3.new(fx1, 0, z1 - 0.15), ss == 1 and sideGap[1] or nil, ss == 1 and sideGap[2] or nil)
	-- stairs down the side (along X), v0.9: individual treads with nosing strips, balusters,
	-- stringers, hand rails and solid end posts; an intermediate landing for long rises
	local steps = math.max(1, math.ceil(H / 0.75))
	local rise1 = H / steps
	local td = 1.05
	local sxEdge = ss == -1 and x0 or x1
	local szMid = z0 + 0.55 + (p - 0.4) / 2
	local landAt = steps >= 8 and math.floor(steps / 2) or nil
	local landShift = landAt and 2 or 0
	local function treadX(i)
		local shift = (landAt and i > landAt) and landShift or 0
		return sxEdge + ss * ((i - 0.5) + shift) * td
	end
	for i = 1, steps do
		local y = -rise1 * i
		local x = treadX(i)
		box(m, Vector3.new(td, 0.3, p - 0.6), at(x, y + 0.15, szMid), board, Enum.Material.WoodPlanks, "StairStep")
		deco(box(m, Vector3.new(0.14, 0.08, p - 0.6), at(x + ss * (td / 2 - 0.07), y + 0.32, szMid), boardDark, Enum.Material.Wood, "StepNose"))
		for _, dz in ipairs({ -(p - 0.6) / 2 - 0.15, (p - 0.6) / 2 + 0.15 }) do
			deco(box(m, Vector3.new(0.16, 2.7, 0.16), at(x, y + 1.5, szMid + dz), frame, Enum.Material.Wood, "Baluster"))
		end
	end
	if landAt then -- intermediate landing between the two flights
		local lx = sxEdge + ss * (landAt + 1) * td
		box(m, Vector3.new(td * 2, 0.3, p - 0.4), at(lx, -rise1 * landAt + 0.15, szMid), board, Enum.Material.WoodPlanks, "StairLanding")
		for _, dz in ipairs({ -(p - 0.4) / 2 - 0.1, (p - 0.4) / 2 + 0.1 }) do
			deco(box(m, Vector3.new(td * 2, 0.5, 0.25), at(lx, -rise1 * landAt - 0.4, szMid + dz), frame, Enum.Material.Wood, "LandingBeam"))
		end
		if H - rise1 * landAt > 1.2 then -- support posts down to the ground
			for _, dz in ipairs({ -(p - 0.6) / 2, (p - 0.6) / 2 }) do
				box(m, Vector3.new(0.28, H - rise1 * landAt, 0.28), at(lx + ss * td * 0.8, -rise1 * landAt - (H - rise1 * landAt) / 2, szMid + dz), frame, Enum.Material.Wood, "LandingPost")
			end
		end
	end
	local function stairSeg(ax, ay, bx, by)
		local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		if len < 0.4 then
			return
		end
		for _, dz in ipairs({ -(p - 0.6) / 2 - 0.15, (p - 0.6) / 2 + 0.15 }) do
			local a = cf * Vector3.new(ax, ay, szMid + dz)
			local b = cf * Vector3.new(bx, by, szMid + dz)
			deco(box(m, Vector3.new(0.25, 0.7, len), CFrame.lookAt((a + b) / 2, b), frame, Enum.Material.Wood, "Stringer"))
			local ra, rb = a + Vector3.new(0, 3, 0), b + Vector3.new(0, 3, 0)
			deco(box(m, Vector3.new(0.22, 0.22, len), CFrame.lookAt((ra + rb) / 2, rb), frame, Enum.Material.Wood, "StairRail"))
		end
	end
	if landAt then
		stairSeg(sxEdge, -0.3, sxEdge + ss * landAt * td, -rise1 * landAt - 0.3)
		stairSeg(sxEdge + ss * (landAt + 2) * td, -rise1 * landAt - 0.3, sxEdge + ss * (steps + landShift) * td, -H - 0.3)
	else
		stairSeg(sxEdge, -0.3, sxEdge + ss * steps * td, -H - 0.3)
	end
	-- solid newel posts where the rails end (slim, so they never trap anyone)
	for _, dz in ipairs({ -(p - 0.6) / 2 - 0.15, (p - 0.6) / 2 + 0.15 }) do
		box(m, Vector3.new(0.3, 3, 0.3), at(sxEdge + ss * (steps + landShift) * td, -H + 1.2, szMid + dz), frame, Enum.Material.Wood, "RailPost")
	end
	-- wall lanterns beside the door (warm light)
	for _, sx in ipairs({ -1, 1 }) do
		local lcf = at(sx * (dw / 2 + 0.75), 5.4, -d / 2 - 0.45)
		deco(box(m, Vector3.new(0.15, 0.15, 0.7), lcf * CFrame.new(0, 0.55, 0.25), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		deco(box(m, Vector3.new(0.7, 0.12, 0.7), lcf * CFrame.new(0, 0.5, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		deco(box(m, Vector3.new(0.6, 0.12, 0.6), lcf * CFrame.new(0, -0.45, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		local glass = deco(box(m, Vector3.new(0.45, 0.8, 0.45), lcf, Color3.fromRGB(255, 190, 110), Enum.Material.Neon, "LanternGlass"))
		glass.Transparency = 0.15
		for _, cx in ipairs({ -1, 1 }) do
			for _, cz in ipairs({ -1, 1 }) do
				deco(box(m, Vector3.new(0.07, 0.85, 0.07), lcf * CFrame.new(cx * 0.27, 0, cz * 0.27), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
			end
		end
		if opt.lit ~= false then
			light(glass, 16, 1.1, Color3.fromRGB(255, 170, 90))
		end
	end
	-- barrels and a crate on the porch
	local function barrel(x, z)
		local bc = at(x, 1.3, z)
		cyl(m, 2.6, 0.95, bc, Color3.fromRGB(96, 66, 44), Enum.Material.WoodPlanks)
		for _, y in ipairs({ -0.85, 0, 0.85 }) do
			deco(cyl(m, 0.18, 1.0, bc * CFrame.new(0, y, 0), Color3.fromRGB(40, 40, 42), Enum.Material.Metal))
		end
	end
	local bx = -ss * (w / 2 + p - 1.3)
	barrel(bx, z0 + 1.3)
	barrel(bx, z0 + 3.4)
	local cr = box(m, Vector3.new(2, 2, 2), at(ss * (w / 2 - 1.6), 1, z0 + 1.3), Color3.fromRGB(120, 92, 62), Enum.Material.WoodPlanks, "Crate")
	for _, rz in ipairs({ 0.8, -0.8 }) do
		deco(box(m, Vector3.new(0.2, 2.6, 0.08), cr.CFrame * CFrame.new(0, 0, -1.02) * CFrame.Angles(0, 0, rz), Color3.fromRGB(80, 60, 40), Enum.Material.Wood))
	end
	return m
end

-- An interactable spot: a part with a ProximityPrompt. Kind/Id identify it on the server.
local function prompt(host, kind, id, action, object, holdKey)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "Prompt"
	pp.ActionText = action
	pp.ObjectText = object or ""
	pp.HoldDuration = Config.BaseHold[holdKey or kind] or 0
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.GamepadKeyCode = Enum.KeyCode.ButtonX
	pp:SetAttribute("Kind", kind)
	pp:SetAttribute("Id", id or "")
	pp:SetAttribute("HoldKey", holdKey or kind)
	pp.Parent = host
	return pp
end

local function groundY(x, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { terrain }
	local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), params)
	return hit and hit.Position.Y or 0
end
MapBuilder.groundY = groundY

-- Terrain calls never take the server down: a bad region becomes a warning in the Output.
local function safeFill(cf, size, material)
	local ok, err = pcall(function()
		if size.X ~= size.X or size.Y ~= size.Y or size.Z ~= size.Z then
			error("NaN size")
		end
		local p = cf.Position
		if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
			error("NaN position")
		end
		-- terrain works in 4-stud voxels: anything thinner raises "Extents cannot be empty"
		terrain:FillBlock(cf, Vector3.new(math.max(size.X, 4), math.max(size.Y, 4), math.max(size.Z, 4)), material)
	end)
	if not ok then
		warn("[BlackBor] terrain fill skipped (" .. tostring(err) .. ") at " .. tostring(cf.Position))
	end
end
MapBuilder.safeFill = safeFill

-- paint a path into the terrain (Ground material) through a list of XZ points
local function paintPath(points, width, material)
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local dist = flat.Magnitude
		if dist > 0.01 then
			-- the direction comes from the whole segment, so the last step (which sits ON point b)
			-- no longer looks at itself: that produced a NaN CFrame and "Extents cannot be empty"
			local dir = flat / dist
			local steps = math.max(1, math.floor(dist / 5))
			for s = 0, steps do
				local p = a:Lerp(b, s / steps)
				local from = Vector3.new(p.X, -2, p.Z)
				safeFill(CFrame.lookAt(from, from + dir), Vector3.new(math.max(width, 4), 4, 8), material or Enum.Material.Ground)
			end
		end
	end
end
local function nearAny(p, list, radius)
	for _, q in ipairs(list) do
		if (Vector3.new(p.X, 0, p.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < radius then
			return true
		end
	end
	return false
end

-- ===================== trees =====================
-- v0.6: 3D trees. A pine is a tapered trunk + stacked needle cones; each cone is five wedges
-- around the trunk (tall edge at the trunk, sloping outwards). Foliage has no collision.
local function cone(m, base, radius, height, color, spin)
	local n = 5
	local w = 2 * radius * math.tan(math.pi / n) * 1.08
	for k = 0, n - 1 do
		local a = spin + k * (2 * math.pi / n)
		local wdg = part({ Name = "Needles", Shape = Enum.PartType.Wedge, Size = Vector3.new(w, height, radius), CFrame = base * CFrame.Angles(0, a, 0) * CFrame.new(0, height / 2, -radius / 2), Color = color, Material = Enum.Material.Grass }, m)
		deco(wdg).CastShadow = k % 2 == 0
	end
end

local function glowShrooms(parent, pos)
	-- a few faintly glowing mushrooms at the roots
	for k = 1, rng:NextInteger(2, 4) do
		local p = pos + Vector3.new(rng:NextNumber(-2.2, 2.2), 0, rng:NextNumber(-2.2, 2.2))
		local hgt = rng:NextNumber(0.4, 0.8)
		deco(cyl(parent, hgt, 0.08, CFrame.new(p + Vector3.new(0, hgt / 2, 0)), Color3.fromRGB(200, 200, 180), Enum.Material.SmoothPlastic))
		local cap = deco(part({ Name = "GlowCap", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.25, 0.6) * rng:NextNumber(0.8, 1.4), CFrame = CFrame.new(p + Vector3.new(0, hgt, 0)), Color = Color3.fromRGB(110, 230, 210), Material = Enum.Material.Neon, Transparency = 0.15 }, parent))
		if k == 1 and rng:NextNumber() < 0.5 then
			light(cap, 7, 0.6, Color3.fromRGB(110, 230, 210))
		end
	end
end

local PINE_COLORS = { Color3.fromRGB(30, 54, 40), Color3.fromRGB(26, 46, 36), Color3.fromRGB(36, 60, 44), Color3.fromRGB(24, 42, 34) }
local function pine(parent, pos, scale)
	local m = model("Pine", parent)
	local h = 28 * scale
	-- trunk: thick lower part + thinner upper part, a root flare
	cyl(m, h * 0.55, 0.85 * scale, CFrame.new(pos + Vector3.new(0, h * 0.275, 0)), C.bark, Enum.Material.Wood)
	deco(cyl(m, h * 0.45, 0.55 * scale, CFrame.new(pos + Vector3.new(0, h * 0.775, 0)), C.bark, Enum.Material.Wood))
	deco(cyl(m, 0.8 * scale, 1.3 * scale, CFrame.new(pos + Vector3.new(0, 0.3, 0)), C.bark:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Wood))
	local base = PINE_COLORS[rng:NextInteger(1, #PINE_COLORS)]
	local tiers = 5
	for i = 1, tiers do
		local r = (7.6 - (i - 1) * 1.35) * scale
		local th = (7.2 - (i - 1) * 0.5) * scale
		local y = h * 0.2 + (i - 1) * h * 0.15
		-- higher tiers catch a little cold moonlight
		local col = base:Lerp(Color3.fromRGB(70, 96, 104), (i - 1) / tiers * 0.35):Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.12))
		cone(m, CFrame.new(pos + Vector3.new(0, y, 0)), r, th, col, rng:NextNumber(0, math.pi))
	end
	cone(m, CFrame.new(pos + Vector3.new(0, h * 0.2 + tiers * h * 0.15 - 1 * scale, 0)), 1.4 * scale, 4 * scale, base:Lerp(Color3.fromRGB(80, 104, 110), 0.35), 0)
	if rng:NextNumber() < 0.14 then
		glowShrooms(m, pos)
	end
	return m
end

-- v0.7 broadleaf tree: a curved trunk with a root flare, two branches and a big low-poly crown
-- made of tilted leaf blocks in several clumps (like the reference picture)
local LEAF_COLORS = { Color3.fromRGB(46, 98, 70), Color3.fromRGB(38, 84, 60), Color3.fromRGB(56, 108, 76), Color3.fromRGB(34, 74, 56) }
local function broadleaf(parent, pos, scale)
	local m = model("Broadleaf", parent)
	local h = 22 * scale
	local bark = Color3.fromRGB(82, 62, 58)
	local lean = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * 2.2 * scale
	local p0 = pos
	local p1 = pos + Vector3.new(0, h * 0.35, 0) + lean * 0.35
	local p2 = pos + Vector3.new(0, h * 0.68, 0) + lean
	local p3 = pos + Vector3.new(0, h * 0.86, 0) + lean * 0.6
	local trunk = limb(m, p0, p1, 0.9 * scale, bark)
	if trunk then
		trunk.Name = "Trunk"
	end
	deco(limb(m, p1, p2, 0.7 * scale, bark))
	deco(limb(m, p2, p3, 0.5 * scale, bark))
	for k = 0, 3 do -- root flare
		local a = k * math.pi / 2 + rng:NextNumber(-0.3, 0.3)
		deco(limb(m, pos + Vector3.new(math.cos(a), 0.1, math.sin(a)) * 1.6 * scale, pos + Vector3.new(0, 1.8 * scale, 0), 0.45 * scale, bark))
	end
	-- branches and crown clumps
	local centres = { p3 + Vector3.new(0, 2.5, 0) * scale }
	for k = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = k == 1 and p1 or p2
		local tip = from + out * rng:NextNumber(4, 6) * scale + Vector3.new(0, rng:NextNumber(3, 5) * scale, 0)
		deco(limb(m, from, tip, 0.3 * scale, bark))
		table.insert(centres, tip + Vector3.new(0, 1, 0) * scale)
	end
	for ci, c in ipairs(centres) do
		local base = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)]
		for k = 1, (ci == 1 and 9 or 6) do
			local sz = rng:NextNumber(3.6, 6.2) * scale
			local off = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(-2, 2.5), rng:NextNumber(-3, 3)) * scale * (ci == 1 and 1.2 or 0.9)
			-- tops a little lighter (moonlight), undersides darker
			local col = base:Lerp(off.Y > 0 and Color3.fromRGB(96, 140, 120) or Color3.fromRGB(14, 30, 22), math.abs(off.Y) / (3 * scale) * 0.4)
			local leaf = part({ Name = "Leaves", Size = Vector3.new(sz, sz * rng:NextNumber(0.7, 1), sz), CFrame = CFrame.new(c + off) * CFrame.Angles(rng:NextNumber(0, math.pi), rng:NextNumber(0, math.pi), rng:NextNumber(0, math.pi)), Color = col, Material = M_LEAF }, m)
			deco(leaf).CastShadow = k <= 2
		end
	end
	if rng:NextNumber() < 0.12 then
		glowShrooms(m, pos)
	end
	return m
end

local function deadTree(parent, pos, scale)
	local m = model("DeadTree", parent)
	local h = 16 * scale
	cyl(m, h, 0.7 * scale, CFrame.new(pos + Vector3.new(0, h / 2, 0)), Color3.fromRGB(58, 52, 48), Enum.Material.Wood)
	for i = 1, 3 do
		local a = rng:NextNumber(0, math.pi * 2)
		deco(box(m, Vector3.new(0.4, 0.4, 5) * scale, CFrame.new(pos + Vector3.new(0, h * (0.5 + i * 0.13), 0)) * CFrame.Angles(0.5, a, 0) * CFrame.new(0, 0, -2.2 * scale), Color3.fromRGB(58, 52, 48), Enum.Material.Wood))
	end
	return m
end

local function bush(parent, pos)
	local b = part({ Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.new(5, 3, 5) * rng:NextNumber(0.7, 1.3), CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)), Color = Color3.fromRGB(46, 66, 42), Material = Enum.Material.Grass }, parent)
	deco(b)
	return b
end

-- ===================== lighting =====================
local function setupLighting()
	-- v0.6: moonlit night. Future lighting is set in the place file (Lighting.Technology).
	Lighting.ClockTime = 0.6
	Lighting.Brightness = 1.4
	Lighting.Ambient = Color3.fromRGB(22, 26, 36)
	Lighting.OutdoorAmbient = Color3.fromRGB(48, 58, 78)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.55
	Lighting.ExposureCompensation = 0.15
	Lighting.GlobalShadows = true
	pcall(function()
		-- v0.9.6: Future technology gives soft shadow edges everywhere; the lobby's many
		-- local lights stay shadowless (see light()) so mobile cost does not explode.
		Lighting.Technology = Enum.Technology.Future
	end)
	pcall(function()
		Lighting.ShadowSoftness = 0.35
	end)
	local sky = Instance.new("Sky")
	sky.StarCount = 4500
	sky.CelestialBodiesShown = true
	sky.MoonAngularSize = 16
	sky.Parent = Lighting
	local atm = Instance.new("Atmosphere")
	atm.Density = 0.38
	atm.Offset = 0.1
	atm.Color = Color3.fromRGB(84, 100, 128)
	atm.Decay = Color3.fromRGB(32, 38, 56)
	atm.Glare = 0.7 -- the halo around the moon
	atm.Haze = 1.7
	atm.Parent = Lighting
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "Grade"
	cc.Saturation = -0.12
	cc.Contrast = 0.18
	cc.Brightness = 0.02
	cc.TintColor = Color3.fromRGB(205, 220, 245)
	cc.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.58 -- v0.9.6: was 0.85/30/0.95 — neon lamps bloomed into acid halos
	bloom.Size = 26
	bloom.Threshold = 1.05
	bloom.Parent = Lighting
	local dof = Instance.new("DepthOfFieldEffect")
	dof.FarIntensity = 0.14
	dof.FocusDistance = 45
	dof.InFocusRadius = 70
	dof.NearIntensity = 0
	dof.Parent = Lighting
	-- moonlit clouds that softly glow
	pcall(function()
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.62
		clouds.Density = 0.32
		clouds.Color = Color3.fromRGB(176, 190, 220)
		clouds.Parent = terrain
	end)
end

-- ===================== lobby =====================
-- A simple standing NPC made of parts (no external assets)
local function npc(parent, cf, name, shirt, pants)
	local m = model(name, parent)
	local skin = Color3.fromRGB(214, 176, 150)
	local torso = box(m, Vector3.new(2, 2, 1), cf * CFrame.new(0, 3, 0), shirt, Enum.Material.Fabric, "Torso")
	box(m, Vector3.new(1.2, 1.2, 1.2), cf * CFrame.new(0, 4.6, 0), skin, Enum.Material.SmoothPlastic, "Head")
	box(m, Vector3.new(1.4, 0.35, 1.4), cf * CFrame.new(0, 5.3, 0), Color3.fromRGB(60, 75, 50), Enum.Material.Fabric, "Cap")
	box(m, Vector3.new(1.6, 0.15, 0.5), cf * CFrame.new(0, 5.15, -0.75), Color3.fromRGB(60, 75, 50), Enum.Material.Fabric, "Visor")
	for _, x in ipairs({ -1.5, 1.5 }) do
		box(m, Vector3.new(1, 2, 1), cf * CFrame.new(x, 3, 0), shirt, Enum.Material.Fabric, "Arm")
	end
	for _, x in ipairs({ -0.5, 0.5 }) do
		box(m, Vector3.new(1, 2, 1), cf * CFrame.new(x, 1, 0), pants, Enum.Material.Fabric, "Leg")
	end
	local hum = Instance.new("Humanoid")
	hum.DisplayName = name
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 30
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = m
	m.PrimaryPart = torso
	return m
end

-- Hollow shelf unit facing local -Z. Returns the CFrames of the shelf tops (front centre).
local function cabinet(parent, cf, w, h, d, levels, color)
	local t = 0.25
	box(parent, Vector3.new(w, h, t), cf * CFrame.new(0, h / 2, d / 2 - t / 2), color, Enum.Material.Wood, "Back")
	for _, sx in ipairs({ -1, 1 }) do
		box(parent, Vector3.new(t, h, d), cf * CFrame.new(sx * (w / 2 - t / 2), h / 2, 0), color, Enum.Material.Wood, "Side")
	end
	box(parent, Vector3.new(w, t, d), cf * CFrame.new(0, h - t / 2, 0), color, Enum.Material.Wood, "Top")
	local tops = {}
	for i = 0, levels - 1 do
		local y = 0.3 + i * (h - 0.6) / levels
		box(parent, Vector3.new(w - 2 * t, t, d - t), cf * CFrame.new(0, y, -t / 2), color, Enum.Material.Wood, "Board")
		tops[#tops + 1] = cf * CFrame.new(0, y + t / 2, -t / 2)
	end
	return tops
end

-- books standing on a shelf top (small gaps between them, slight lean on some)
local function books(parent, top, width, depth)
	local x = -width / 2 + 0.25
	while x < width / 2 - 0.5 do
		local bw = rng:NextNumber(0.22, 0.42)
		local bh = rng:NextNumber(1.1, 1.65)
		local lean = rng:NextNumber() < 0.12 and 0.18 or 0
		deco(box(parent, Vector3.new(bw, bh, depth * rng:NextNumber(0.7, 0.85)), top * CFrame.new(x + bw / 2, bh / 2 + 0.02, 0.05) * CFrame.Angles(0, 0, lean), Color3.fromHSV(rng:NextNumber(0, 1), rng:NextNumber(0.25, 0.55), rng:NextNumber(0.25, 0.6)), Enum.Material.SmoothPlastic))
		x += bw + 0.03
		if rng:NextNumber() < 0.08 then
			x += 0.8
		end
	end
end

-- ===================== v0.8 lobby plaza =====================
-- A night city crossing in front of the station: roads with zebra and diagonal crossings, curbs
-- with yellow tactile strips, street lamps, traffic lights, lit buildings with billboards, a bus
-- stop, an abandoned truck and car, trees in planters and low fog. Not winter: wet asphalt.
-- P = the outer face of the station's south wall at floor level; +Z goes away from the station.
local function buildPlaza(L, P)
	local Z = model("Plaza", L)
	local function pt(x, y, z)
		return CFrame.new(P + Vector3.new(x, y, z))
	end
	safeFill(pt(0, -6, 80), Vector3.new(260, 12, 200), Enum.Material.Pavement)
	local asphalt = Color3.fromRGB(38, 40, 44)
	local walk = Color3.fromRGB(96, 96, 94)
	local curbC = Color3.fromRGB(150, 150, 146)
	local white = Color3.fromRGB(226, 228, 230)
	local yellow = Color3.fromRGB(230, 190, 40)
	local function slab(x0, x1, z0, z1, top, color, material, name)
		local th = 1
		return box(Z, Vector3.new(x1 - x0, th, z1 - z0), pt((x0 + x1) / 2, top - th / 2, (z0 + z1) / 2), color, material, name)
	end
	-- roads: main road along X (z 12..40), side road along Z (x -14..14, z 40..150)
	local road1 = slab(-110, 110, 12, 40, 0.2, asphalt, Enum.Material.Asphalt, "Road")
	road1.Reflectance = 0.04
	slab(-14, 14, 40, 150, 0.2, asphalt, Enum.Material.Asphalt, "Road").Reflectance = 0.04
	-- sidewalks (raised 0.4) and granite curbs
	slab(-110, 110, -2, 12, 0.6, walk, Enum.Material.Pavement, "Sidewalk")
	slab(-110, -14, 40, 54, 0.6, walk, Enum.Material.Pavement, "Sidewalk")
	slab(14, 110, 40, 54, 0.6, walk, Enum.Material.Pavement, "Sidewalk")
	slab(-28, -14, 54, 150, 0.6, walk, Enum.Material.Pavement, "Sidewalk")
	slab(14, 28, 54, 150, 0.6, walk, Enum.Material.Pavement, "Sidewalk")
	for _, c in ipairs({ { -110, 110, 11.7, 12.3 }, { -110, -14, 39.7, 40.3 }, { 14, 110, 39.7, 40.3 } }) do
		deco(box(Z, Vector3.new(c[2] - c[1], 0.62, 0.6), pt((c[1] + c[2]) / 2, 0.3, (c[3] + c[4]) / 2), curbC, Enum.Material.Granite, "Curb"))
	end
	for _, x in ipairs({ -14, 14 }) do
		deco(box(Z, Vector3.new(0.6, 0.62, 110), pt(x, 0.3, 95), curbC, Enum.Material.Granite, "Curb"))
	end
	-- paving seams on the sidewalks
	for x = -108, 108, 6 do
		deco(box(Z, Vector3.new(0.08, 0.02, 13.6), pt(x, 0.61, 5), Color3.fromRGB(70, 70, 70), Enum.Material.Concrete))
		if math.abs(x) > 16 then
			deco(box(Z, Vector3.new(0.08, 0.02, 13.6), pt(x, 0.61, 47), Color3.fromRGB(70, 70, 70), Enum.Material.Concrete))
		end
	end
	-- road paint: double yellow centre line, dashed lane lines, stop lines
	for _, seg in ipairs({ { -110, -34 }, { 34, 110 } }) do
		for _, dz in ipairs({ -0.25, 0.25 }) do
			deco(box(Z, Vector3.new(seg[2] - seg[1], 0.03, 0.22), pt((seg[1] + seg[2]) / 2, 0.215, 26 + dz), yellow, Enum.Material.SmoothPlastic))
		end
		for x = seg[1] + 2, seg[2] - 4, 7 do
			for _, lz in ipairs({ 19, 33 }) do
				deco(box(Z, Vector3.new(3.5, 0.03, 0.22), pt(x + 1.75, 0.215, lz), white, Enum.Material.SmoothPlastic))
			end
		end
	end
	for _, dx in ipairs({ -0.25, 0.25 }) do
		deco(box(Z, Vector3.new(0.22, 0.03, 88), pt(dx, 0.215, 106), yellow, Enum.Material.SmoothPlastic))
	end
	deco(box(Z, Vector3.new(0.6, 0.03, 14), pt(-33, 0.215, 33), white, Enum.Material.SmoothPlastic, "StopLine"))
	deco(box(Z, Vector3.new(0.6, 0.03, 14), pt(33, 0.215, 19), white, Enum.Material.SmoothPlastic, "StopLine"))
	deco(box(Z, Vector3.new(14, 0.03, 0.6), pt(-7, 0.215, 55), white, Enum.Material.SmoothPlastic, "StopLine"))
	-- zebra crossings: bars perpendicular to the walking direction
	local function zebra(a, b, width, y)
		local dir = (b - a)
		local len = dir.Magnitude
		local n = math.floor(len / 2.4)
		local cf0 = CFrame.lookAt(P + a, P + b)
		for i = 0, n - 1 do
			deco(box(Z, Vector3.new(width, 0.03, 1.3), cf0 * CFrame.new(0, y, -(i + 0.5) * len / n), white, Enum.Material.SmoothPlastic, "Zebra"))
		end
	end
	zebra(Vector3.new(-25, 0, 12.5), Vector3.new(-25, 0, 39.5), 7, 0.22)
	zebra(Vector3.new(25, 0, 12.5), Vector3.new(25, 0, 39.5), 7, 0.22)
	zebra(Vector3.new(-13.5, 0, 46), Vector3.new(13.5, 0, 46), 7, 0.22)
	-- the scramble: two diagonal crossings over the intersection
	zebra(Vector3.new(-13, 0, 13), Vector3.new(13, 0, 39), 5, 0.235)
	zebra(Vector3.new(13, 0, 13), Vector3.new(-13, 0, 39), 5, 0.25)
	-- yellow tactile strips where the crossings meet the curb
	local function tactile(cf, len)
		deco(box(Z, Vector3.new(len, 0.05, 1.2), cf, yellow, Enum.Material.DiamondPlate, "Tactile"))
	end
	for _, x in ipairs({ -25, 25 }) do
		tactile(pt(x, 0.63, 10.8), 7)
		tactile(pt(x, 0.63, 41.2), 7)
	end
	tactile(pt(-15.2, 0.63, 46) * CFrame.Angles(0, math.pi / 2, 0), 7)
	tactile(pt(15.2, 0.63, 46) * CFrame.Angles(0, math.pi / 2, 0), 7)
	for _, c in ipairs({ { -15, 10.8 }, { 15, 10.8 }, { -15, 41.2 }, { 15, 41.2 } }) do
		tactile(pt(c[1], 0.63, c[2]) * CFrame.Angles(0, math.pi / 4, 0), 3)
	end
	-- manholes, puddles (wet look), road arrows
	for _, mp in ipairs({ Vector3.new(-60, 0, 22), Vector3.new(48, 0, 30), Vector3.new(4, 0, 90) }) do
		deco(cyl(Z, 0.04, 1.3, pt(mp.X, 0.22, mp.Z), Color3.fromRGB(56, 54, 52), Enum.Material.DiamondPlate))
	end
	for _ = 1, 14 do
		local pd = deco(box(Z, Vector3.new(rng:NextNumber(3, 8), 0.02, rng:NextNumber(2, 5)), pt(rng:NextNumber(-100, 100), 0.215, rng:NextNumber(14, 38)) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color3.fromRGB(20, 22, 26), Enum.Material.Glass, "Puddle"))
		pd.Reflectance = 0.35
		pd.Transparency = 0.2
	end

	-- street lamps: pole, arm, a lamp head with a downward spot light
	local function streetLamp(x, z, faceX, cool)
		local pole = Color3.fromRGB(38, 40, 42)
		local base = pt(x, 0.6, z)
		cyl(Z, 15, 0.3, base * CFrame.new(0, 7.5, 0), pole, Enum.Material.Metal)
		deco(cyl(Z, 1.2, 0.55, base * CFrame.new(0, 0.6, 0), pole, Enum.Material.Metal))
		local armEnd = base * CFrame.new(faceX * 4.5, 14.6, 0)
		deco(box(Z, Vector3.new(5, 0.3, 0.3), base * CFrame.new(faceX * 2.3, 14.8, 0), pole, Enum.Material.Metal))
		deco(box(Z, Vector3.new(2.2, 0.5, 1.1), armEnd, pole, Enum.Material.Metal))
		local col = cool and Color3.fromRGB(200, 220, 255) or Color3.fromRGB(255, 214, 160)
		local lens = deco(box(Z, Vector3.new(1.8, 0.15, 0.8), armEnd * CFrame.new(0, -0.3, 0), col, Enum.Material.Neon, "LampLens"))
		local sp = light(lens, 46, 2.6, col, "SpotLight")
		sp.Face = Enum.NormalId.Bottom
		sp.Angle = 110
	end
	for _, x in ipairs({ -88, -56, 56, 88 }) do
		streetLamp(x, 10.6, 1, false)
		streetLamp(x, 41.6, -1, x > 0)
	end
	for _, z in ipairs({ 76, 112, 144 }) do
		streetLamp(-16, z, 1, true)
		streetLamp(16, z, -1, false)
	end
	streetLamp(-6, 2, 0.2, false) -- by the station door side
	-- traffic lights at the four corners; a loop cycles them (main road vs side road)
	local signals = { main = {}, side = {} }
	local function trafficLight(x, z, armDir, group)
		local pole = Color3.fromRGB(44, 46, 48)
		local base = pt(x, 0.6, z)
		cyl(Z, 13, 0.32, base * CFrame.new(0, 6.5, 0), pole, Enum.Material.Metal)
		local armLen = 10
		local armCF = base * CFrame.new(armDir.X * armLen / 2, 12.4, armDir.Z * armLen / 2)
		deco(box(Z, Vector3.new(math.abs(armDir.X) * armLen + 0.3, 0.35, math.abs(armDir.Z) * armLen + 0.3), armCF, pole, Enum.Material.Metal))
		local headPos = (base * CFrame.new(armDir.X * armLen, 11, armDir.Z * armLen)).Position
		-- the head faces the drivers coming towards it (along the arm's perpendicular)
		local faceDir = Vector3.new(armDir.Z, 0, -armDir.X)
		local hcf = CFrame.lookAt(headPos, headPos + faceDir)
		deco(box(Z, Vector3.new(1.4, 4, 1), hcf, Color3.fromRGB(26, 26, 28), Enum.Material.Metal, "SignalHead"))
		local lamps = {}
		for i, c in ipairs({ Color3.fromRGB(255, 40, 30), Color3.fromRGB(255, 180, 30), Color3.fromRGB(40, 255, 120) }) do
			local lp = deco(part({ Name = "Signal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 0.95, 0.95), CFrame = hcf * CFrame.new(0, 1.25 - (i - 1) * 1.25, -0.55) * CFrame.Angles(0, math.pi / 2, 0), Color = c, Material = Enum.Material.Neon }, Z))
			deco(box(Z, Vector3.new(1.1, 0.12, 0.5), hcf * CFrame.new(0, 1.25 - (i - 1) * 1.25 + 0.55, -0.75), Color3.fromRGB(26, 26, 28), Enum.Material.Metal))
			lamps[i] = { part = lp, color = c, glow = light(lp, 10, 1.2, c) }
		end
		-- pedestrian signal on the pole
		local ped = deco(box(Z, Vector3.new(1, 1.6, 0.8), base * CFrame.new(0, 7, 0), Color3.fromRGB(26, 26, 28), Enum.Material.Metal))
		local man = deco(box(Z, Vector3.new(0.6, 0.6, 0.05), ped.CFrame * CFrame.new(0, 0.3, -0.42), Color3.fromRGB(255, 60, 40), Enum.Material.Neon, "PedRed"))
		local go = deco(box(Z, Vector3.new(0.6, 0.6, 0.05), ped.CFrame * CFrame.new(0, -0.4, -0.42), Color3.fromRGB(60, 255, 140), Enum.Material.Neon, "PedGreen"))
		table.insert(signals[group], { lamps = lamps, red = man, green = go })
	end
	trafficLight(-16, 10.8, Vector3.new(0, 0, 1), "main")
	trafficLight(16, 41.2, Vector3.new(0, 0, -1), "main")
	trafficLight(-16, 41.2, Vector3.new(1, 0, 0), "side")
	trafficLight(16, 56, Vector3.new(-1, 0, 0), "side")
	local function setSignals(group, state) -- state 1 red, 2 yellow, 3 green
		for _, s in ipairs(signals[group]) do
			for i, l in ipairs(s.lamps) do
				local on = i == state
				l.part.Color = on and l.color or l.color:Lerp(Color3.new(0, 0, 0), 0.85)
				l.part.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
				l.glow.Enabled = on
			end
			-- pedestrians walk when the cars on the *other* road are stopped
			s.red.Material = state == 1 and Enum.Material.SmoothPlastic or Enum.Material.Neon
			s.green.Material = state == 1 and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end
	task.spawn(function()
		while Z.Parent do
			setSignals("main", 3)
			setSignals("side", 1)
			task.wait(9)
			setSignals("main", 2)
			task.wait(2)
			setSignals("main", 1)
			setSignals("side", 3)
			task.wait(9)
			setSignals("side", 2)
			task.wait(2)
		end
	end)

	-- buildings: block, ground-floor shop glass, window grid (some lit), roof parapet
	local function building(x0, x1, z0, z1, h, color, faceZ, shopText, shopColor)
		local b = model("Building", Z)
		box(b, Vector3.new(x1 - x0, h, z1 - z0), pt((x0 + x1) / 2, h / 2, (z0 + z1) / 2), color, Enum.Material.Concrete, "Block")
		local fz = faceZ < 0 and z0 or z1
		local w = x1 - x0
		local cx = (x0 + x1) / 2
		-- shop front
		local glass = deco(box(b, Vector3.new(w - 4, 7, 0.2), pt(cx, 4.6, fz + faceZ * 0.4), Color3.fromRGB(40, 50, 60), Enum.Material.Glass, "ShopGlass"))
		glass.Transparency = 0.25
		glass.Reflectance = 0.15
		local inside = deco(box(b, Vector3.new(w - 5, 6, 0.1), pt(cx, 4.6, fz + faceZ * 0.06), shopColor or Color3.fromRGB(60, 70, 60), Enum.Material.Neon, "ShopInside"))
		inside.Transparency = 0.55
		deco(box(b, Vector3.new(w - 2, 1.4, 1.6), pt(cx, 8.8, fz + faceZ * 0.8), Color3.fromRGB(30, 30, 32), Enum.Material.Metal, "Awning"))
		if shopText then
			local sign = deco(box(b, Vector3.new(math.min(w - 6, #shopText * 2.2), 1.8, 0.3), pt(cx, 10.6, fz + faceZ * 0.3), Color3.fromRGB(16, 16, 18), Enum.Material.SmoothPlastic, "ShopSign"))
			local t = surfaceText(sign, faceZ < 0 and Enum.NormalId.Front or Enum.NormalId.Back, shopText, Vector2.new(#shopText * 60, 80), shopColor or Color3.fromRGB(255, 220, 160))
			t.Font = Enum.Font.GothamBlack
			t.Parent.LightInfluence = 0
			light(sign, 14, 0.8, shopColor or Color3.fromRGB(255, 220, 160))
		end
		-- window grid
		for wx = x0 + 3, x1 - 3, 5 do
			for wy = 14, h - 5, 6 do
				local lit = rng:NextNumber() < 0.28
				local wc = lit and ({ Color3.fromRGB(255, 214, 150), Color3.fromRGB(190, 220, 255), Color3.fromRGB(255, 190, 120) })[rng:NextInteger(1, 3)] or Color3.fromRGB(22, 26, 32)
				local wp = deco(box(b, Vector3.new(2.6, 3.4, 0.15), pt(wx, wy, fz + faceZ * 0.08), wc, lit and Enum.Material.Neon or Enum.Material.Glass, "Window"))
				wp.Transparency = lit and 0.25 or 0
			end
		end
		for wy = 12, h - 4, 6 do -- floor lines
			deco(box(b, Vector3.new(w, 0.4, 0.35), pt(cx, wy, fz + faceZ * 0.18), color:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.Concrete))
		end
		deco(box(b, Vector3.new(w + 0.4, 1.4, z1 - z0 + 0.4), pt(cx, h + 0.7, (z0 + z1) / 2), color:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Concrete, "Parapet"))
		return b, fz
	end
	-- next to the station (blocks the way around it)
	building(-110, -40, -52, -2, 46, Color3.fromRGB(86, 84, 82), 1, "24H MARKET", Color3.fromRGB(120, 255, 170))
	building(40, 110, -52, -2, 60, Color3.fromRGB(74, 78, 86), 1, "PHARMACY", Color3.fromRGB(120, 220, 255))
	-- across the road
	building(-110, -28, 54, 150, 42, Color3.fromRGB(92, 86, 80), -1, "RAMEN", Color3.fromRGB(255, 170, 90))
	building(28, 110, 54, 150, 70, Color3.fromRGB(66, 70, 78), -1, "BLACK PINE HOTEL", Color3.fromRGB(255, 80, 70))
	building(-28, 28, 150, 176, 54, Color3.fromRGB(80, 80, 84), -1, "CINEMA", Color3.fromRGB(255, 210, 120))
	-- big billboards (screens and printed boards) with horror text
	local function billboard(cf, size, text, color, font, glow)
		local bb = box(Z, Vector3.new(size.X, size.Y, 0.6), cf, Color3.fromRGB(14, 14, 16), Enum.Material.SmoothPlastic, "Billboard")
		local frame = deco(box(Z, Vector3.new(size.X + 1, size.Y + 1, 0.4), cf * CFrame.new(0, 0, 0.3), Color3.fromRGB(30, 30, 32), Enum.Material.Metal))
		local _ = frame
		local t = surfaceText(bb, Enum.NormalId.Front, text, Vector2.new(size.X * 40, size.Y * 40), color, Color3.fromRGB(8, 8, 10))
		t.Font = font or Enum.Font.Creepster
		t.Parent.LightInfluence = 0
		t.Parent.Brightness = 1.6
		if glow then
			local sl = Instance.new("SurfaceLight")
			sl.Face = Enum.NormalId.Front
			sl.Range = 30
			sl.Brightness = 1.2
			sl.Color = color
			sl.Angle = 120
			sl.Parent = bb
		end
		return bb, t
	end
	-- the corner screen across the crossing (faces the station); it glitches between messages
	local _, screenText = billboard(pt(62, 38, 53.4), Vector2.new(30, 16), "THE FOREST REMEMBERS", Color3.fromRGB(255, 50, 40), Enum.Font.Creepster, true)
	billboard(pt(-70, 30, 53.4), Vector2.new(26, 12), "HAVE YOU SEEN THEM?\n14 MISSING SINCE 1987", Color3.fromRGB(240, 230, 210), Enum.Font.SpecialElite, true)
	billboard(pt(-75, 34, -1.4) * CFrame.Angles(0, math.pi, 0), Vector2.new(24, 10), "DON'T ANSWER THE RADIO", Color3.fromRGB(255, 220, 120), Enum.Font.SpecialElite, true)
	billboard(pt(75, 44, -1.4) * CFrame.Angles(0, math.pi, 0), Vector2.new(26, 12), "BLACK PINE NATIONAL PARK\nCLOSED", Color3.fromRGB(140, 255, 160), Enum.Font.GothamBlack, true)
	billboard(pt(0, 40, 149.4), Vector2.new(34, 12), "PROJECT MIRROR · 1987", Color3.fromRGB(200, 220, 255), Enum.Font.Code, true)
	local msgs = { "THE FOREST REMEMBERS", "IT KNOWS YOUR VOICE", "STAY ON THE PATH", "DON'T TRUST THE RADIO", "WHO CAME BACK?" }
	task.spawn(function()
		local i = 1
		while Z.Parent do
			task.wait(rng:NextNumber(4, 7))
			screenText.Text = "▓▒░ SIGNAL LOST ░▒▓"
			screenText.TextColor3 = Color3.fromRGB(220, 220, 220)
			task.wait(0.25)
			i = i % #msgs + 1
			screenText.Text = msgs[i]
			screenText.TextColor3 = Color3.fromRGB(255, 50, 40)
		end
	end)
	-- vertical neon hotel sign, one letter keeps dying
	local vs = box(Z, Vector3.new(3, 18, 1.2), pt(30, 30, 52.4), Color3.fromRGB(20, 20, 22), Enum.Material.Metal, "VerticalSign")
	local vt = surfaceText(vs, Enum.NormalId.Front, "M\nO\nT\nE\nL", Vector2.new(60, 360), Color3.fromRGB(255, 70, 60))
	vt.Font = Enum.Font.GothamBlack
	vt.Parent.LightInfluence = 0
	local vl = light(vs, 22, 1.2, Color3.fromRGB(255, 70, 60))
	task.spawn(function()
		while Z.Parent do
			task.wait(rng:NextNumber(1.5, 5))
			for _ = 1, rng:NextInteger(2, 4) do
				vt.Text = "M\nO\n \nE\nL"
				vl.Brightness = 0.4
				task.wait(0.08)
				vt.Text = "M\nO\nT\nE\nL"
				vl.Brightness = 1.2
				task.wait(0.12)
			end
		end
	end)

	-- bus stop on the far sidewalk
	local bs = model("BusStop", Z)
	local BS = pt(-58, 0.6, 50)
	box(bs, Vector3.new(12, 0.4, 4), BS * CFrame.new(0, 9, 0), Color3.fromRGB(40, 42, 44), Enum.Material.Metal, "Roof")
	for _, x in ipairs({ -5.8, 5.8 }) do
		box(bs, Vector3.new(0.3, 9, 0.3), BS * CFrame.new(x, 4.5, 1.6), Color3.fromRGB(40, 42, 44), Enum.Material.Metal)
	end
	local back = box(bs, Vector3.new(11.6, 7, 0.2), BS * CFrame.new(0, 4.5, 1.8), Color3.fromRGB(150, 180, 190), Enum.Material.Glass, "Glass")
	back.Transparency = 0.6
	box(bs, Vector3.new(8, 0.4, 1.4), BS * CFrame.new(0, 2, 0.9), Color3.fromRGB(70, 60, 50), Enum.Material.Wood, "Bench")
	local ad = deco(box(bs, Vector3.new(3.4, 5.4, 0.3), BS * CFrame.new(-4, 4.5, 1.6), Color3.fromRGB(240, 240, 230), Enum.Material.Neon, "AdPanel"))
	surfaceText(ad, Enum.NormalId.Front, "ROUTE 13\nBLACK PINE\n— NO SERVICE —", Vector2.new(170, 270), Color3.fromRGB(40, 20, 20))
	box(bs, Vector3.new(0.3, 10, 0.3), BS * CFrame.new(7.5, 5, -1), Color3.fromRGB(40, 42, 44), Enum.Material.Metal)
	local stopSign = deco(box(bs, Vector3.new(2.2, 2.2, 0.2), BS * CFrame.new(7.5, 9.6, -1), Color3.fromRGB(30, 80, 160), Enum.Material.SmoothPlastic))
	surfaceText(stopSign, Enum.NormalId.Front, "BUS", Vector2.new(100, 100), Color3.new(1, 1, 1)).Font = Enum.Font.GothamBlack

	-- an abandoned box truck across two lanes, hazard lights blinking
	local function wheel(m, cf)
		deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 3.2, 3.2), CFrame = cf, Color = Color3.fromRGB(22, 22, 22), Material = Enum.Material.Rubber }, m))
		deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.25, 1.6, 1.6), CFrame = cf, Color = Color3.fromRGB(150, 150, 150), Material = Enum.Material.Metal }, m))
	end
	local truck = model("AbandonedTruck", Z)
	local TC = pt(60, 0.2, 27) * CFrame.Angles(0, 0.32, 0)
	box(truck, Vector3.new(16, 9, 7.6), TC * CFrame.new(-3, 6.4, 0), Color3.fromRGB(210, 206, 196), Enum.Material.SmoothPlastic, "Cargo")
	local cargoSide = deco(box(truck, Vector3.new(14, 4, 0.1), TC * CFrame.new(-3, 6.8, -3.86), Color3.fromRGB(210, 206, 196), Enum.Material.SmoothPlastic))
	surfaceText(cargoSide, Enum.NormalId.Front, "PINEWOOD LOGISTICS", Vector2.new(700, 200), Color3.fromRGB(40, 70, 50)).Font = Enum.Font.GothamBlack
	box(truck, Vector3.new(6, 6, 7.4), TC * CFrame.new(8, 4.9, 0), Color3.fromRGB(40, 70, 110), Enum.Material.SmoothPlastic, "Cab")
	local ws = deco(box(truck, Vector3.new(0.2, 2.4, 6.6), TC * CFrame.new(11.05, 6.2, 0), Color3.fromRGB(30, 40, 50), Enum.Material.Glass))
	ws.Reflectance = 0.3
	deco(box(truck, Vector3.new(24, 1.2, 6.6), TC * CFrame.new(1, 1.6, 0), Color3.fromRGB(28, 28, 30), Enum.Material.Metal, "Chassis"))
	for _, wx in ipairs({ -8, -4.5, 8 }) do
		for _, wz in ipairs({ -3.2, 3.2 }) do
			wheel(truck, TC * CFrame.new(wx, 1.6, wz) * CFrame.Angles(0, math.pi / 2, 0))
		end
	end
	local hazards = {}
	for _, hp in ipairs({ CFrame.new(11.1, 3, -3), CFrame.new(11.1, 3, 3), CFrame.new(-11.1, 3, -3), CFrame.new(-11.1, 3, 3) }) do
		local hz = deco(box(truck, Vector3.new(0.2, 0.6, 0.9), TC * hp, Color3.fromRGB(255, 150, 30), Enum.Material.Neon, "Hazard"))
		table.insert(hazards, { p = hz, l = light(hz, 12, 1.4, Color3.fromRGB(255, 150, 30)) })
	end
	task.spawn(function()
		local on = true
		while Z.Parent do
			on = not on
			for _, h in ipairs(hazards) do
				h.p.Transparency = on and 0 or 0.85
				h.l.Enabled = on
			end
			task.wait(0.55)
		end
	end)
	-- a car left with its door open and headlights on
	local car = model("AbandonedCar", Z)
	local CC = pt(-46, 0.2, 17) * CFrame.Angles(0, math.pi + 0.15, 0)
	box(car, Vector3.new(11, 2.2, 5), CC * CFrame.new(0, 2.1, 0), Color3.fromRGB(120, 26, 30), Enum.Material.SmoothPlastic, "Body")
	box(car, Vector3.new(5.6, 1.9, 4.6), CC * CFrame.new(-0.6, 4.1, 0), Color3.fromRGB(120, 26, 30), Enum.Material.SmoothPlastic, "Cabin")
	local cw = deco(box(car, Vector3.new(5.7, 1.4, 4.7), CC * CFrame.new(-0.6, 4.2, 0), Color3.fromRGB(26, 32, 40), Enum.Material.Glass))
	cw.Reflectance = 0.25
	for _, wx in ipairs({ -3.6, 3.6 }) do
		for _, wz in ipairs({ -2.4, 2.4 }) do
			wheel(car, CC * CFrame.new(wx, 1.3, wz) * CFrame.Angles(0, math.pi / 2, 0))
		end
	end
	local door = deco(box(car, Vector3.new(3, 2.6, 0.2), CC * CFrame.new(0.6, 3, -2.5) * CFrame.new(-1.5, 0, 0) * CFrame.Angles(0, -1.0, 0) * CFrame.new(1.5, 0, 0), Color3.fromRGB(120, 26, 30), Enum.Material.SmoothPlastic, "OpenDoor"))
	local _d = door
	for _, hz in ipairs({ -1.6, 1.6 }) do
		local hl = deco(box(car, Vector3.new(0.2, 0.6, 1.1), CC * CFrame.new(5.55, 2.4, hz), Color3.fromRGB(255, 245, 220), Enum.Material.Neon, "Headlight"))
		local sp = light(hl, 40, 2.2, Color3.fromRGB(255, 240, 210), "SpotLight")
		sp.Face = Enum.NormalId.Right
		sp.Angle = 50
		deco(box(car, Vector3.new(0.2, 0.5, 1), CC * CFrame.new(-5.55, 2.6, hz), Color3.fromRGB(200, 20, 20), Enum.Material.Neon, "Taillight"))
	end

	-- trees in square planters (summer leaves, not winter)
	for _, tp in ipairs({ Vector3.new(-96, 0, 5), Vector3.new(-70, 0, 5), Vector3.new(-44, 0, 5), Vector3.new(46, 0, 5), Vector3.new(70, 0, 5), Vector3.new(96, 0, 5), Vector3.new(-96, 0, 47), Vector3.new(-36, 0, 47), Vector3.new(40, 0, 47), Vector3.new(96, 0, 47), Vector3.new(-21, 0, 90), Vector3.new(21, 0, 126) }) do
		local pc = pt(tp.X, 0.6, tp.Z)
		box(Z, Vector3.new(5, 1.4, 5), pc * CFrame.new(0, 0.7, 0), Color3.fromRGB(110, 108, 104), Enum.Material.Concrete, "Planter")
		deco(box(Z, Vector3.new(4.2, 0.2, 4.2), pc * CFrame.new(0, 1.35, 0), Color3.fromRGB(50, 38, 30), Enum.Material.Ground))
		broadleaf(Z, pc.Position + Vector3.new(0, 1.3, 0), rng:NextNumber(0.5, 0.62))
	end
	-- vending machines, trash bins and bollards
	for k, vx in ipairs({ -36.5, -32.8 }) do
		local vm = box(Z, Vector3.new(3.4, 7, 2.6), pt(vx, 4.1, 1.4), k == 1 and Color3.fromRGB(180, 30, 30) or Color3.fromRGB(30, 80, 160), Enum.Material.SmoothPlastic, "VendingMachine")
		local front = deco(box(Z, Vector3.new(2.6, 4.2, 0.1), vm.CFrame * CFrame.new(-0.2, 0.9, 1.31), Color3.fromRGB(235, 240, 245), Enum.Material.Neon))
		front.Transparency = 0.15
		light(front, 12, 0.9, Color3.fromRGB(220, 235, 255))
	end
	for _, bx in ipairs({ -30, 30, -80, 80 }) do
		cyl(Z, 2.6, 0.9, pt(bx, 1.9, 9.5), Color3.fromRGB(50, 60, 54), Enum.Material.Metal)
	end
	for x = -20, 20, 4 do
		if math.abs(x) > 8 then
			cyl(Z, 2.4, 0.35, pt(x, 1.8, 11), Color3.fromRGB(60, 60, 62), Enum.Material.Metal)
		end
	end
	-- low fog drifting over the crossing
	for k = 1, 5 do
		local mist = deco(box(Z, Vector3.new(rng:NextNumber(70, 120), 4, rng:NextNumber(20, 30)), pt(rng:NextNumber(-60, 60), 2, 20 + k * 22), Color3.fromRGB(170, 180, 195), Enum.Material.SmoothPlastic, "Mist"))
		mist.Transparency = 0.9
	end
	-- invisible walls keep everyone on the plaza
	for _, wl in ipairs({ { Vector3.new(2, 40, 160), Vector3.new(-111, 20, 75) }, { Vector3.new(2, 40, 160), Vector3.new(111, 20, 75) }, { Vector3.new(60, 40, 2), Vector3.new(0, 20, 151) }, { Vector3.new(2, 40, 100), Vector3.new(-29, 20, 100) }, { Vector3.new(2, 40, 100), Vector3.new(29, 20, 100) }, { Vector3.new(1.6, 40, 54), Vector3.new(-39, 20, -26) }, { Vector3.new(1.6, 40, 54), Vector3.new(39, 20, -26) } }) do
		local inv = box(Z, wl[1], pt(wl[2].X, wl[2].Y, wl[2].Z), Color3.new(), nil, "PlazaBound")
		inv.Transparency = 1
	end
	return Z
end

local function buildLobby(root)
	local L = model("Lobby", root)
	local O = Vector3.new(0, 0, 1400)
	local W, D, H = 72, 46, 22 -- v0.5: ceiling raised from 14 to 22 studs
	local function at(x, y, z)
		return CFrame.new(O + Vector3.new(x, y, z))
	end
	safeFill(CFrame.new(O + Vector3.new(30, -6, -10)), Vector3.new(360, 12, 280), Enum.Material.Grass)
	-- v0.5: the station is a concrete building: concrete wainscot, painted plaster, tiled concrete floor
	local panel = Color3.fromRGB(84, 86, 84)       -- lower concrete band
	local panelDark = Color3.fromRGB(52, 38, 30)   -- dark wood trim and furniture
	local wallpaper = Color3.fromRGB(112, 118, 106) -- old green-grey paint over plaster
	local concrete = Color3.fromRGB(122, 122, 116)
	-- v0.6 floor: old oak boards laid in staggered rows over a dark slab. Thin gaps between the
	-- boards show the dark slab, so every board reads on its own. Nothing overlaps.
	box(L, Vector3.new(W, 0.9, D), at(0, 0.45, 0), Color3.fromRGB(26, 20, 16), Enum.Material.Concrete, "FloorSlab")
	local boardTones = { Color3.fromRGB(104, 72, 48), Color3.fromRGB(92, 62, 42), Color3.fromRGB(116, 82, 54), Color3.fromRGB(84, 58, 40), Color3.fromRGB(98, 70, 50) }
	local BW, GAP = 1.6, 0.06
	local rowsN = math.floor(D / BW)
	local rowW = D / rowsN
	for r = 0, rowsN - 1 do
		local z = -D / 2 + (r + 0.5) * rowW
		local x = -W / 2 + rng:NextNumber(0, 5) - 5 -- start inside the wall: staggered joints
		while x < W / 2 do
			local len = rng:NextNumber(6, 13)
			local x0, x1 = math.max(x, -W / 2), math.min(x + len, W / 2)
			if x1 - x0 > 0.4 then
				local col = boardTones[rng:NextInteger(1, #boardTones)]:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.1))
				box(L, Vector3.new(x1 - x0 - GAP, 0.1, rowW - GAP), at((x0 + x1) / 2, 0.95, z), col, Enum.Material.Wood, "Floor")
			end
			x += len
		end
	end
	-- a long patterned runner from the door to the gathering spot
	local RUG = at(0, 0, 0)
	for _, layer in ipairs({
		{ Vector3.new(9, 0.04, 34), 1.02, Color3.fromRGB(96, 26, 24) },   -- outer red border
		{ Vector3.new(8, 0.04, 33), 1.06, Color3.fromRGB(176, 140, 82) },  -- gold band
		{ Vector3.new(7.2, 0.04, 32.2), 1.1, Color3.fromRGB(70, 22, 22) }, -- dark red field
	}) do
		deco(box(L, layer[1], RUG * CFrame.new(0, layer[2], 0), layer[3], Enum.Material.Fabric, "Runner"))
	end
	for k = -3, 3 do -- a row of diamonds down the middle
		deco(box(L, Vector3.new(2.4, 0.04, 2.4), RUG * CFrame.new(0, 1.14, k * 4.3) * CFrame.Angles(0, math.pi / 4, 0), k % 2 == 0 and Color3.fromRGB(176, 140, 82) or Color3.fromRGB(40, 60, 56), Enum.Material.Fabric, "RunnerMotif"))
	end
	-- ceiling: concrete slab with heavy cast beams
	box(L, Vector3.new(W, 1, D), at(0, H + 0.5, 0), concrete, Enum.Material.Concrete, "Ceiling")
	for x = -30, 30, 12 do
		box(L, Vector3.new(2, 2, D), at(x, H - 1, 0), Color3.fromRGB(108, 108, 102), Enum.Material.Concrete, "Beam")
	end
	-- walls: lower concrete band + upper painted plaster
	local function wall(size, cf)
		local lower = box(L, Vector3.new(size.X, 5, size.Z), cf * CFrame.new(0, -size.Y / 2 + 2.5, 0), panel, Enum.Material.Concrete)
		local upper = box(L, Vector3.new(size.X, size.Y - 5, size.Z), cf * CFrame.new(0, 2.5, 0), wallpaper, Enum.Material.Plaster)
		return lower, upper
	end
	-- v0.8: the south wall has a doorway (x 17..23) out to the night plaza
	local DOOR_X0, DOOR_X1, DOOR_H = 17, 23, 10
	-- v0.9.6: the hall's south wall gets a wide window onto the night plaza (opening x -16..-4,
	-- y 5.5..10.5). The wall is rebuilt from four bands around the opening instead of one slab.
	do
		local WX0, WX1, WY0, WY1 = -16, -4, 5.5, 10.5
		local segW, segC = DOOR_X0 + W / 2, (DOOR_X0 - W / 2) / 2 -- x -36..17
		box(L, Vector3.new(segW, WY0 - 1, 1), at(segC, (1 + WY0) / 2, D / 2), panel, Enum.Material.Concrete)
		box(L, Vector3.new(segW, H + 1 - WY1, 1), at(segC, (WY1 + H + 1) / 2, D / 2), wallpaper, Enum.Material.Plaster)
		box(L, Vector3.new(WX0 + W / 2, WY1 - WY0, 1), at((-W / 2 + WX0) / 2, (WY0 + WY1) / 2, D / 2), wallpaper, Enum.Material.Plaster)
		box(L, Vector3.new(DOOR_X0 - WX1, WY1 - WY0, 1), at((WX1 + DOOR_X0) / 2, (WY0 + WY1) / 2, D / 2), wallpaper, Enum.Material.Plaster)
		local sGlass = box(L, Vector3.new(WX1 - WX0, WY1 - WY0, 0.2), at((WX0 + WX1) / 2, (WY0 + WY1) / 2, D / 2 + 0.45), Color3.fromRGB(190, 210, 225), Enum.Material.Glass, "PlazaWindow")
		sGlass.Transparency = 0.93
		sGlass.CastShadow = false
		deco(box(L, Vector3.new(0.25, WY1 - WY0, 0.3), at((WX0 + WX1) / 2 - 3, (WY0 + WY1) / 2, D / 2 + 0.45), panelDark, Enum.Material.Wood))
		deco(box(L, Vector3.new(0.25, WY1 - WY0, 0.3), at((WX0 + WX1) / 2 + 3, (WY0 + WY1) / 2, D / 2 + 0.45), panelDark, Enum.Material.Wood))
		deco(box(L, Vector3.new(WX1 - WX0, 0.25, 0.3), at((WX0 + WX1) / 2, (WY0 + WY1) / 2, D / 2 + 0.45), panelDark, Enum.Material.Wood))
		box(L, Vector3.new(WX1 - WX0 + 1.4, 0.4, 1.7), at((WX0 + WX1) / 2, WY0 - 0.1, D / 2 - 0.5), panelDark, Enum.Material.Wood, "PlazaWindowSill")
		deco(box(L, Vector3.new(WX1 - WX0 + 1, 0.3, 0.3), at((WX0 + WX1) / 2, WY1 + 0.7, D / 2 - 0.75), Color3.fromRGB(40, 40, 40), Enum.Material.Metal))
		for _, cx in ipairs({ WX0 + 1.3, WX1 - 1.3 }) do -- cafe curtains
			deco(box(L, Vector3.new(2.4, WY1 - WY0 + 0.6, 0.18), at(cx, (WY0 + WY1) / 2 + 0.3, D / 2 - 0.72), Color3.fromRGB(120, 45, 40), Enum.Material.Fabric))
		end
	end
	wall(Vector3.new(W / 2 - DOOR_X1, H, 1), at((DOOR_X1 + W / 2) / 2, H / 2 + 1, D / 2))
	box(L, Vector3.new(DOOR_X1 - DOOR_X0, H - DOOR_H, 1), at((DOOR_X0 + DOOR_X1) / 2, (H + 1 + DOOR_H + 1) / 2, D / 2), wallpaper, M_PLASTER, "OverDoor")
	wall(Vector3.new(1, H, D), at(-W / 2, H / 2 + 1, 0))
	wall(Vector3.new(1, H, D), at(W / 2, H / 2 + 1, 0))
	-- north wall with windows onto the forest
	local WIN_LO, WIN_HI = 5, 14 -- window opening, studs above the floor slab
	local WIN_MID, WIN_H = (WIN_LO + WIN_HI) / 2, WIN_HI - WIN_LO
	box(L, Vector3.new(W, 4, 1), at(0, 3, -D / 2), panel, Enum.Material.Concrete)
	box(L, Vector3.new(W, H + 1 - WIN_HI, 1), at(0, (H + 1 + WIN_HI) / 2, -D / 2), wallpaper, Enum.Material.Plaster)
	for x = -W / 2 + 4, W / 2 - 4, 16 do
		box(L, Vector3.new(4, WIN_H, 1), at(x, WIN_MID, -D / 2), wallpaper, Enum.Material.Plaster)
	end
	local glass = box(L, Vector3.new(W, WIN_H, 0.2), at(0, WIN_MID, -D / 2 - 0.3), Color3.fromRGB(120, 150, 160), Enum.Material.Glass)
	glass.Transparency = 0.93
	glass.Color = Color3.fromRGB(190, 210, 225)
	glass.CastShadow = false
	box(L, Vector3.new(W, 0.4, 1.6), at(0, 5.1, -D / 2 + 0.6), panelDark, Enum.Material.Wood, "WindowSill")
	-- lights: three warm pendant lamps + stove glow
	for _, x in ipairs({ -22, 0, 22 }) do
		local LAMP_Y = 13
		deco(box(L, Vector3.new(0.15, H - LAMP_Y, 0.15), at(x, (H + LAMP_Y) / 2, 2), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		local shade = deco(cyl(L, 0.8, 1.4, at(x, LAMP_Y - 0.4, 2), Color3.fromRGB(40, 60, 45), Enum.Material.Metal))
		local bulb = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = at(x, LAMP_Y - 1, 2), Color = C.warm, Material = Enum.Material.Neon }, L))
		light(bulb, 48, 2.2, C.warm)
		local _ = shade
	end
	-- v0.9.6: the stove moved to the north-east corner — its old spot (30,·,17) is now
	-- the entrance vestibule. Brick hearth pad, a taller flue that reaches the new roof,
	-- glow faces +Z into the hall; the flicker loop lives in the animation section below.
	local _stove = box(L, Vector3.new(4, 5, 4), at(31, 3.5, -19), Color3.fromRGB(36, 36, 38), Enum.Material.Metal, "Stove")
	deco(cyl(L, 21, 0.6, at(31, 16.5, -19), Color3.fromRGB(36, 36, 38), Enum.Material.Metal))
	local glow = deco(box(L, Vector3.new(2, 1.4, 0.2), at(31, 2.8, -16.9), Color3.fromRGB(255, 120, 50), Enum.Material.Neon))
	local stoveLight = light(glow, 18, 1.3, Color3.fromRGB(255, 140, 70))
	deco(box(L, Vector3.new(6.5, 0.24, 6), at(31, 1.12, -19), Color3.fromRGB(96, 60, 48), Enum.Material.Brick, "HearthStone"))

	-- lounge: rug, sofa, armchairs, coffee table
	deco(box(L, Vector3.new(16, 0.1, 11), at(-14, 1.05, 12), Color3.fromRGB(120, 48, 40), Enum.Material.Fabric, "Rug"))
	local sofaC = Color3.fromRGB(70, 82, 60)
	box(L, Vector3.new(12, 1.6, 3.4), at(-14, 1.8, 19), sofaC, Enum.Material.Fabric, "Sofa")
	box(L, Vector3.new(12, 3, 1), at(-14, 3.2, 20.7), sofaC, Enum.Material.Fabric)
	for _, x in ipairs({ -20.5, -7.5 }) do
		box(L, Vector3.new(1, 2.4, 3.4), at(x, 2.2, 19), sofaC, Enum.Material.Fabric)
	end
	for _, x in ipairs({ -23, -5 }) do
		box(L, Vector3.new(3.6, 1.6, 3.6), at(x, 1.8, 11), sofaC, Enum.Material.Fabric, "Armchair")
		box(L, Vector3.new(3.6, 3, 0.8), at(x, 3.2, 9.3), sofaC, Enum.Material.Fabric)
	end
	box(L, Vector3.new(6, 0.4, 3.4), at(-14, 2.4, 13), panelDark, Enum.Material.Wood, "CoffeeTable")
	for _, dx in ipairs({ -2.6, 2.6 }) do
		for _, dz in ipairs({ -1.4, 1.4 }) do
			box(L, Vector3.new(0.3, 1.4, 0.3), at(-14 + dx, 1.6, 13 + dz), panelDark, Enum.Material.Wood)
		end
	end
	local mug = deco(cyl(L, 0.6, 0.3, at(-13, 2.9, 13), Color3.fromRGB(200, 60, 50), Enum.Material.SmoothPlastic))
	local _ = mug
	-- bookshelves (hollow, books standing on the boards), lockers, coat hooks with ranger hats
	for _, z in ipairs({ 1, 8.5 }) do
		local cf = at(-34.9, 1, z) * CFrame.Angles(0, -math.pi / 2, 0)
		for _, top in ipairs(cabinet(L, cf, 6.5, 9, 2.2, 4, panelDark)) do
			books(L, top, 6, 1.6)
		end
	end
	for i = 0, 3 do
		local lx = -30 + i * 2.8
		box(L, Vector3.new(2.6, 7, 2), at(lx, 4.5, 21.6), Color3.fromRGB(70, 84, 80), Enum.Material.DiamondPlate, "Locker")
		for v = 0, 2 do
			deco(box(L, Vector3.new(1.6, 0.12, 0.05), at(lx, 6.8 + v * 0.3, 20.57), Color3.fromRGB(40, 48, 46), Enum.Material.Metal))
		end
		deco(box(L, Vector3.new(0.12, 0.6, 0.08), at(lx + 0.9, 4.5, 20.56), Color3.fromRGB(170, 170, 160), Enum.Material.Metal))
	end
	for i = 0, 2 do
		deco(box(L, Vector3.new(0.3, 0.3, 0.8), at(-16 + i * 3, 8.5, 22.1), Color3.fromRGB(40, 40, 40), Enum.Material.Metal))
		deco(cyl(L, 0.5, 0.9, at(-16 + i * 3, 8.2, 21.6), Color3.fromRGB(70, 90, 60), Enum.Material.Fabric))
	end
	-- wall clock and potted plants
	local clock = deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 2.4, 2.4), CFrame = at(-2, 11.5, 22.3) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(230, 225, 210), Material = Enum.Material.SmoothPlastic }, L))
	deco(box(L, Vector3.new(0.12, 0.9, 0.05), at(-2, 11.75, 22.12), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic))
	deco(box(L, Vector3.new(0.6, 0.12, 0.05), at(-1.75, 11.5, 22.12), Color3.fromRGB(20, 20, 20), Enum.Material.SmoothPlastic))
	clock.Name = "Clock"
	for _, pos in ipairs({ Vector3.new(-34, 0, -19), Vector3.new(-20, 0, -20) }) do
		cyl(L, 2, 1.1, CFrame.new(O + pos + Vector3.new(0, 2, 0)), Color3.fromRGB(120, 70, 50), Enum.Material.Slate)
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), CFrame = CFrame.new(O + pos + Vector3.new(0, 4, 0)), Color = Color3.fromRGB(50, 90, 50), Material = Enum.Material.Grass }, L))
	end

	-- park map (west wall)
	-- v0.7: detailed park map board (drawn from the real trail data) in a carved frame
	local mapBoard = box(L, Vector3.new(0.4, 7, 13), at(-W / 2 + 0.8, 7.5, -12), Color3.fromRGB(226, 212, 176), Enum.Material.SmoothPlastic, "ParkMap")
	for _, fr in ipairs({ { Vector3.new(0.6, 0.5, 14), Vector3.new(0, 3.75, 0) }, { Vector3.new(0.6, 0.5, 14), Vector3.new(0, -3.75, 0) }, { Vector3.new(0.6, 8, 0.5), Vector3.new(0, 0, 6.75) }, { Vector3.new(0.6, 8, 0.5), Vector3.new(0, 0, -6.75) } }) do
		box(L, fr[1], mapBoard.CFrame * CFrame.new(fr[2]), Color3.fromRGB(60, 40, 28), Enum.Material.Wood, "MapFrame")
	end
	local mapLamp = deco(cyl(L, 0.8, 0.5, mapBoard.CFrame * CFrame.new(1.4, 4.6, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(40, 50, 44), Enum.Material.Metal))
	light(mapLamp, 10, 0.7, C.warm)
	do
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Right
		sg.CanvasSize = Vector2.new(1040, 560)
		sg.LightInfluence = 1
		sg.Parent = mapBoard
		local function f(props, parent)
			local o = Instance.new(props.Class or "Frame")
			props.Class = nil
			o.BorderSizePixel = 0
			for k, v in pairs(props) do
				o[k] = v
			end
			o.Parent = parent
			return o
		end
		local bg = f({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(226, 212, 176) }, sg)
		local g = Instance.new("UIGradient")
		g.Rotation = 35
		g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 235)), ColorSequenceKeypoint.new(0.6, Color3.fromRGB(235, 225, 200)), ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 170, 130)) })
		g.Parent = bg
		for _, inset in ipairs({ 10, 18 }) do
			local b = f({ Size = UDim2.new(1, -inset * 2, 1, -inset * 2), Position = UDim2.new(0, inset, 0, inset), BackgroundTransparency = 1 }, bg)
			local st = Instance.new("UIStroke")
			st.Color = Color3.fromRGB(90, 60, 40)
			st.Thickness = inset == 10 and 4 or 1.5
			st.Parent = b
		end
		local function txt(text, pos, size, font, color, xa, parent)
			return f({ Class = "TextLabel", Text = text, Position = pos, Size = size, Font = font, TextColor3 = color or Color3.fromRGB(50, 34, 24), TextScaled = true, TextWrapped = true, BackgroundTransparency = 1, TextXAlignment = xa or Enum.TextXAlignment.Center }, parent or bg)
		end
		txt("BLACK PINE NATIONAL PARK", UDim2.new(0, 30, 0, 26), UDim2.new(1, -60, 0, 52), Enum.Font.GrenzeGotisch, Color3.fromRGB(90, 30, 24))
		txt("Visitor map · Ranger Station No. 7 · est. 1961", UDim2.new(0, 30, 0, 78), UDim2.new(1, -60, 0, 22), Enum.Font.Merriweather)
		-- the map itself
		local mp = f({ Position = UDim2.new(0, 34, 0, 110), Size = UDim2.new(0, 560, 0, 420), BackgroundColor3 = Color3.fromRGB(170, 186, 140) }, bg)
		local ms = Instance.new("UIStroke")
		ms.Color = Color3.fromRGB(70, 50, 34)
		ms.Thickness = 2
		ms.Parent = mp
		local SX, SZ = 560 / 900, 420 / 760
		local function mpos(v)
			return (v.X + 450) * SX, (v.Z + 450) * SZ
		end
		local sw = Config.MapSwamp
		local sx0, sz0 = mpos(sw.center)
		local swamp = f({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, sx0, 0, sz0), Size = UDim2.new(0, sw.size.X * SX, 0, sw.size.Y * SZ), BackgroundColor3 = Color3.fromRGB(110, 150, 150) }, mp)
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(0.45, 0)
		sc.Parent = swamp
		local mr = Random.new(7)
		for _ = 1, 140 do -- little tree symbols
			local x, z = mr:NextNumber(-440, 440), mr:NextNumber(-440, 300)
			local px, pz = mpos(Vector3.new(x, 0, z))
			txt("♣", UDim2.new(0, px - 6, 0, pz - 6), UDim2.new(0, 12, 0, 12), Enum.Font.SourceSans, Color3.fromRGB(70, 100, 60), nil, mp)
		end
		for name, t in pairs(Config.Trails) do
			for k = 1, #t - 1 do
				local ax, az = mpos(t[k])
				local bx, bz = mpos(t[k + 1])
				local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
				f({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, (ax + bx) / 2, 0, (az + bz) / 2), Size = UDim2.new(0, len + 2, 0, name == "road" and 5 or 3), Rotation = math.deg(math.atan2(bz - az, bx - ax)), BackgroundColor3 = name == "road" and Color3.fromRGB(80, 80, 80) or Color3.fromRGB(150, 70, 40), BackgroundTransparency = (name == "detour" or name == "caveDetour") and 0.5 or 0 }, mp)
			end
		end
		local fy = select(2, mpos(Vector3.new(0, 0, 300)))
		f({ Position = UDim2.new(0, 0, 0, fy), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = Color3.fromRGB(160, 40, 30) }, mp)
		for idx, lm in ipairs(Config.MapLandmarks) do
			local px, pz = mpos(lm.pos)
			local dot = f({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, px, 0, pz), Size = UDim2.new(0, 20, 0, 20), BackgroundColor3 = Color3.fromRGB(140, 30, 24) }, mp)
			local dc = Instance.new("UICorner")
			dc.CornerRadius = UDim.new(1, 0)
			dc.Parent = dot
			txt(tostring(idx), UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Enum.Font.Merriweather, Color3.fromRGB(255, 240, 220), nil, dot)
		end
		txt("N ↑", UDim2.new(1, -46, 0, 6), UDim2.new(0, 40, 0, 26), Enum.Font.GrenzeGotisch, Color3.fromRGB(90, 30, 24), nil, mp)
		-- legend and rules
		local lx = 620
		txt("LEGEND", UDim2.new(0, lx, 0, 112), UDim2.new(0, 380, 0, 30), Enum.Font.GrenzeGotisch, Color3.fromRGB(90, 30, 24), Enum.TextXAlignment.Left)
		for idx, lm in ipairs(Config.MapLandmarks) do
			txt(idx .. "  " .. lm.name, UDim2.new(0, lx, 0, 116 + idx * 26), UDim2.new(0, 380, 0, 24), Enum.Font.Merriweather, nil, Enum.TextXAlignment.Left)
		end
		txt("— road    — trail    - - unlit path", UDim2.new(0, lx, 0, 352), UDim2.new(0, 380, 0, 22), Enum.Font.Merriweather, Color3.fromRGB(110, 60, 40), Enum.TextXAlignment.Left)
		txt("PARK RULES", UDim2.new(0, lx, 0, 386), UDim2.new(0, 380, 0, 28), Enum.Font.GrenzeGotisch, Color3.fromRGB(90, 30, 24), Enum.TextXAlignment.Left)
		txt("1. After 10 PM — marked trails only.\n2. Do not answer voices from the trees.\n3. If the birds go quiet, keep your light low.", UDim2.new(0, lx, 0, 418), UDim2.new(0, 390, 0, 108), Enum.Font.Kalam, Color3.fromRGB(60, 36, 24), Enum.TextXAlignment.Left)
	end

	-- v0.7: detailed MISSING posters (header, photo with a silhouette, details, tear-off strips)
	local people = { { "ILYIN A.", "1998", "Senior ranger, 52" }, { "SOKOLOVA N.", "2019", "Biologist, 31" }, { "GARIN P.", "2024", "Volunteer, 19" }, { "MELNIK Y.", "2025", "Hiker, 27" } }
	for i, pdata in ipairs(people) do
		local tilt = ({ -0.05, 0.04, -0.02, 0.06 })[i]
		local ph = box(L, Vector3.new(2.6, 3.4, 0.08), at(-30 + (i - 1) * 3.2, WIN_HI + 3.6, -D / 2 + 0.62) * CFrame.Angles(0, 0, tilt), Color3.fromRGB(232, 224, 204), Enum.Material.SmoothPlastic, "MissingPoster")
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.22, 0.22, 0.22), CFrame = ph.CFrame * CFrame.new(0, 1.55, 0.1), Color = Color3.fromRGB(190, 30, 30), Material = Enum.Material.SmoothPlastic }, L))
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Back
		sg.CanvasSize = Vector2.new(260, 340)
		sg.LightInfluence = 1
		sg.Parent = ph
		local function t2(text, y, h, font, color)
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Position = UDim2.new(0, 10, 0, y)
			l.Size = UDim2.new(1, -20, 0, h)
			l.Text = text
			l.Font = font
			l.TextScaled = true
			l.TextColor3 = color or Color3.fromRGB(30, 26, 24)
			l.Parent = sg
			return l
		end
		t2("MISSING", 6, 46, Enum.Font.GrenzeGotisch, Color3.fromRGB(170, 20, 20))
		local photo = Instance.new("Frame")
		photo.Position = UDim2.new(0.5, -60, 0, 56)
		photo.Size = UDim2.new(0, 120, 0, 130)
		photo.BackgroundColor3 = Color3.fromRGB(120, 118, 112)
		photo.BorderSizePixel = 0
		photo.Parent = sg
		local head = Instance.new("Frame")
		head.Position = UDim2.new(0.5, -22, 0, 20)
		head.Size = UDim2.new(0, 44, 0, 50)
		head.BackgroundColor3 = Color3.fromRGB(40, 38, 36)
		head.BorderSizePixel = 0
		head.Parent = photo
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(1, 0)
		hc.Parent = head
		local shoulders = Instance.new("Frame")
		shoulders.Position = UDim2.new(0.5, -46, 0, 76)
		shoulders.Size = UDim2.new(0, 92, 0, 70)
		shoulders.BackgroundColor3 = Color3.fromRGB(40, 38, 36)
		shoulders.BorderSizePixel = 0
		shoulders.Parent = photo
		local shc = Instance.new("UICorner")
		shc.CornerRadius = UDim.new(0.4, 0)
		shc.Parent = shoulders
		photo.ClipsDescendants = true
		t2(pdata[1], 192, 30, Enum.Font.Merriweather)
		t2(pdata[3] .. "\nLast seen: Black Pine, " .. pdata[2], 224, 42, Enum.Font.Merriweather, Color3.fromRGB(60, 50, 44))
		for k = 0, 5 do -- tear-off phone strips
			local strip = Instance.new("TextLabel")
			strip.BackgroundColor3 = Color3.fromRGB(220, 212, 190)
			strip.BorderSizePixel = 0
			strip.Position = UDim2.new(0, 12 + k * 40, 0, 276)
			strip.Size = UDim2.new(0, 34, 0, 60)
			strip.Rotation = 90
			strip.Text = "741-07"
			strip.Font = Enum.Font.Kalam
			strip.TextScaled = true
			strip.TextColor3 = Color3.fromRGB(40, 40, 40)
			strip.Visible = not (i == 3 and k == 2) -- someone took one
			strip.Parent = sg
		end
	end
	-- evidence board: cork in a wooden frame, a brass title plate, pinned notes and photos, red string
	local EB = at(8, 7.5, D / 2 - 0.75) -- local -Z (the front) faces into the room
	box(L, Vector3.new(15, 8, 0.3), EB, Color3.fromRGB(60, 42, 30), Enum.Material.Wood, "BoardFrame")
	local cork = box(L, Vector3.new(14, 7, 0.2), EB * CFrame.new(0, 0, -0.2), Color3.fromRGB(150, 112, 74), Enum.Material.Fabric, "EvidenceBoard")
	local plate = box(L, Vector3.new(6, 1.1, 0.12), EB * CFrame.new(0, 4.6, -0.1), Color3.fromRGB(160, 128, 64), Enum.Material.Metal, "TitlePlate")
	surfaceText(plate, Enum.NormalId.Front, "EVIDENCE", Vector2.new(360, 70), Color3.fromRGB(40, 26, 16))
	local notes = {
		{ "Birds go quiet —\nit is near.", -4.6, 1.6, -0.05 }, { "Light and noise\ndraw it in.", 1.6, 1.9, 0.06 },
		{ "Don't wear down\none trail.", -4.2, -1.7, 0.04 }, { "Dispatch always\nsays \"Pine\"?", 4.4, -1.5, -0.07 },
	}
	local pins = {}
	for _, n in ipairs(notes) do
		local note = box(L, Vector3.new(3.2, 2.2, 0.05), EB * CFrame.new(n[2], n[3], -0.33) * CFrame.Angles(0, 0, n[4]), Color3.fromRGB(232, 222, 196), Enum.Material.SmoothPlastic, "Note")
		surfaceText(note, Enum.NormalId.Front, n[1], Vector2.new(260, 180), Color3.fromRGB(40, 30, 25))
		local pin = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.3), CFrame = EB * CFrame.new(n[2], n[3] + 0.9, -0.42), Color = Color3.fromRGB(190, 30, 30), Material = Enum.Material.SmoothPlastic }, L))
		table.insert(pins, pin.Position)
	end
	for _, ph in ipairs({ { -1.2, -0.3, 0.1 }, { 1.2, -1.9, -0.12 } }) do
		box(L, Vector3.new(1.8, 2.2, 0.05), EB * CFrame.new(ph[1], ph[2], -0.33) * CFrame.Angles(0, 0, ph[3]), Color3.fromRGB(235, 235, 230), Enum.Material.SmoothPlastic, "Photo")
		deco(box(L, Vector3.new(1.5, 1.5, 0.04), EB * CFrame.new(ph[1], ph[2], -0.38) * CFrame.Angles(0, 0, ph[3]) * CFrame.new(0, 0.2, 0), Color3.fromRGB(50, 60, 55), Enum.Material.SmoothPlastic))
	end
	-- red string between the pins, a little in front of the notes
	for i = 1, #pins do
		local a2, b2 = pins[i], pins[i % #pins + 1]
		local off = (EB.LookVector) * 0.08
		deco(box(L, Vector3.new(0.05, 0.05, (b2 - a2).Magnitude), CFrame.lookAt((a2 + b2) / 2 + off, b2 + off), Color3.fromRGB(170, 20, 20), Enum.Material.SmoothPlastic))
	end
	local _cork = cork
	-- gathering spot — v0.9.6: moved onto the briefing dais (the team assembles before a match)
	local gather = deco(cyl(L, 0.1, 6, at(0, 2.28, -14), Color3.fromRGB(150, 120, 60), Enum.Material.Fabric))
	gather.Name = "GatherSpot"
	gather.Transparency = 1 -- v0.6: the runner rug marks the spot now
	-- ===== quartermaster's stall: counter, register, lamp, shelves with stock, pegboard, sign =====
	-- stall frame: local +Z points at the customers (west); the back shelves touch the east wall
	local SF = CFrame.new(O + Vector3.new(26.15, 0, -14.5)) * CFrame.Angles(0, math.rad(-90), 0)
	local wood, woodTop = Color3.fromRGB(86, 60, 42), Color3.fromRGB(128, 94, 64)
	-- counter: frame, front panels with trim, overhanging top
	local counter = box(L, Vector3.new(13, 3.4, 2.6), SF * CFrame.new(0, 2.7, 0), wood, Enum.Material.WoodPlanks, "ShopCounter")
	box(L, Vector3.new(13.8, 0.35, 3.4), SF * CFrame.new(0, 4.57, 0 + 0.1), woodTop, Enum.Material.Wood, "CounterTop")
	for i = -2, 2 do
		deco(box(L, Vector3.new(2.2, 2.2, 0.12), SF * CFrame.new(0 + i * 2.5, 2.7, 0 + 1.36), Color3.fromRGB(70, 50, 36), Enum.Material.Wood))
		deco(box(L, Vector3.new(2.4, 0.12, 0.14), SF * CFrame.new(0 + i * 2.5, 3.85, 0 + 1.37), C.warm:Lerp(wood, 0.6), Enum.Material.Wood))
	end
	deco(box(L, Vector3.new(13.2, 0.3, 0.2), SF * CFrame.new(0, 1.15, 0 + 1.4), Color3.fromRGB(50, 36, 28), Enum.Material.Wood, "Kickplate"))
	prompt(counter, "shop", "", "Shop", "Quartermaster", "read")
	-- on the counter: cash register, brass bell, ledger, oil lamp, jar of batteries
	local reg = box(L, Vector3.new(1.8, 1, 1.4), SF * CFrame.new(0 + 4, 5.25, 0 - 0.1), Color3.fromRGB(60, 62, 58), Enum.Material.Metal, "Register")
	deco(box(L, Vector3.new(1.6, 0.5, 0.1), SF * CFrame.new(0 + 4, 5.95, 0 + 0.3) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(30, 30, 30), Enum.Material.Glass))
	for k = 0, 3 do
		deco(box(L, Vector3.new(0.25, 0.1, 0.25), SF * CFrame.new(0 + 3.4 + k * 0.4, 5.8, 0 - 0.5), Color3.fromRGB(220, 210, 190), Enum.Material.SmoothPlastic))
	end
	local _ = reg
	deco(cyl(L, 0.08, 0.35, SF * CFrame.new(0 - 4.5, 4.8, 0 - 0.6), Color3.fromRGB(60, 50, 40), Enum.Material.Wood))
	deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = SF * CFrame.new(0 - 4.5, 5.05, 0 - 0.6), Color = Color3.fromRGB(200, 160, 70), Material = Enum.Material.Metal }, L))
	deco(box(L, Vector3.new(1.6, 0.2, 1.1), SF * CFrame.new(0 - 1.5, 4.85, 0 - 0.3) * CFrame.Angles(0, 0.2, 0), Color3.fromRGB(110, 40, 35), Enum.Material.Fabric))
	deco(box(L, Vector3.new(1.5, 0.05, 1), SF * CFrame.new(0 - 1.5, 4.98, 0 - 0.3) * CFrame.Angles(0, 0.2, 0), C.paper, Enum.Material.SmoothPlastic))
	local lampBase = deco(cyl(L, 0.15, 0.4, SF * CFrame.new(0 - 3, 4.83, 0 - 0.1), Color3.fromRGB(150, 120, 60), Enum.Material.Metal))
	local lampGlass = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.7, 0.9, 0.7), CFrame = SF * CFrame.new(0 - 3, 5.4, 0 - 0.1), Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, Transparency = 0.2 }, L))
	light(lampGlass, 20, 1.5, Color3.fromRGB(255, 190, 110))
	local _2 = lampBase
	deco(cyl(L, 0.9, 0.45, SF * CFrame.new(0 + 1.5, 5.2, 0 - 0.2), Color3.fromRGB(170, 200, 200), Enum.Material.Glass)).Transparency = 0.5
	for k = 0, 4 do
		deco(cyl(L, 0.5, 0.1, SF * CFrame.new(1.35 + (k % 3) * 0.15, 5.0, -0.3 + math.floor(k / 3) * 0.2), Color3.fromRGB(70, 160, 90), Enum.Material.SmoothPlastic))
	end
	-- back wall: two hollow shelf units with stock standing on the boards
	local stockColors = { Color3.fromRGB(70, 160, 90), Color3.fromRGB(200, 60, 50), Color3.fromRGB(230, 230, 225), Color3.fromRGB(80, 110, 150), Color3.fromRGB(190, 150, 70) }
	for _, ox in ipairs({ -3.9, 3.9 }) do
		local cf = SF * CFrame.new(0 + ox, 1, 0 - 8.4) * CFrame.Angles(0, math.pi, 0)
		for li, top in ipairs(cabinet(L, cf, 5, 9.5, 1.8, 4, Color3.fromRGB(70, 52, 38))) do
			local xx = -2.1
			local widths = { 0.75, 1.05, 0.5, 1.3 }
			while true do
				local kind = rng:NextInteger(1, 4)
				if xx + widths[kind] > 2.1 then
					break -- keep every item inside the cabinet walls
				end
				local col = stockColors[rng:NextInteger(1, #stockColors)]
				if kind == 1 then -- tin can
					deco(cyl(L, 0.9, 0.3, top * CFrame.new(xx + 0.3, 0.47, 0), col, Enum.Material.Metal))
					xx += 0.75
				elseif kind == 2 then -- box
					local bh = rng:NextNumber(0.8, 1.4)
					deco(box(L, Vector3.new(0.9, bh, 1), top * CFrame.new(xx + 0.45, bh / 2 + 0.02, 0), col, Enum.Material.SmoothPlastic))
					xx += 1.05
				elseif kind == 3 then -- bottle
					deco(cyl(L, 1.1, 0.18, top * CFrame.new(xx + 0.2, 0.57, 0), Color3.fromRGB(60, 90, 60), Enum.Material.Glass)).Transparency = 0.3
					xx += 0.5
				else -- folded blanket / map roll
					deco(box(L, Vector3.new(1.2, 0.5, 1.1), top * CFrame.new(xx + 0.6, 0.27, 0), col:Lerp(Color3.new(0.5, 0.45, 0.4), 0.5), Enum.Material.Fabric))
					xx += 1.3
				end
			end
			local _3 = li
		end
	end
	-- pegboard with flashlights and a hanging jacket between the units
	local peg = box(L, Vector3.new(2.6, 5, 0.2), SF * CFrame.new(0, 6.5, 0 - 9.2), Color3.fromRGB(150, 120, 85), Enum.Material.Wood, "Pegboard")
	local _4 = peg
	for k = 0, 2 do
		deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 0.36, 0.36), CFrame = SF * CFrame.new(0 - 1 + k, 7.2, 0 - 8.8) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(40, 40, 40), Material = Enum.Material.Metal }, L))
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.3), CFrame = SF * CFrame.new(0 - 1 + k, 6.55, 0 - 8.9), Color = Color3.fromRGB(250, 240, 200), Material = Enum.Material.Neon }, L))
	end
	deco(box(L, Vector3.new(2, 2.6, 0.4), SF * CFrame.new(0, 3.2, 0 - 8.75), Color3.fromRGB(230, 110, 40), Enum.Material.Fabric, "Jacket"))
	-- crates and a sack in front of the counter
	for k, off in ipairs({ Vector3.new(8.3, 0, 1.2), Vector3.new(8.5, 0, -1.4), Vector3.new(-4.5, 0, 3.4) }) do
		local cr = box(L, Vector3.new(2.2, 2.2, 2.2), SF * CFrame.new(0 + off.X, 2.1 + (k == 2 and 0 or 0), 0 + off.Z) * CFrame.Angles(0, k * 0.3, 0), Color3.fromRGB(120, 92, 60), Enum.Material.WoodPlanks, "Crate")
		local _5 = cr
	end
	deco(box(L, Vector3.new(2.3, 0.18, 2.3), SF * CFrame.new(0 + 8.3, 3.3, 0 + 1.2) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(90, 68, 44), Enum.Material.Wood))
	deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), CFrame = SF * CFrame.new(0 - 6.6, 2, 0 + 1.4), Color = Color3.fromRGB(150, 130, 90), Material = Enum.Material.Fabric }, L))
	-- hanging sign with two little lamps
	for _, sx in ipairs({ -3.2, 3.2 }) do
		deco(box(L, Vector3.new(0.08, H - 12.9, 0.08), SF * CFrame.new(0 + sx, (H + 12.9) / 2, 0 - 1), Color3.fromRGB(40, 40, 40), Enum.Material.Metal))
	end
	local shopSign = box(L, Vector3.new(7.4, 1.8, 0.25), SF * CFrame.new(0, 12, 0 - 1), Color3.fromRGB(60, 40, 28), Enum.Material.Wood, "ShopSign")
	surfaceText(shopSign, Enum.NormalId.Front, "SUPPLIES · CLASSES", Vector2.new(420, 100), Color3.fromRGB(240, 210, 150))
	for _, sx in ipairs({ -2.6, 2.6 }) do
		local b = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = SF * CFrame.new(0 + sx, 10.8, 0 - 1.2), Color = C.warm, Material = Enum.Material.Neon }, L))
		light(b, 12, 0.8, C.warm)
	end
	-- the quartermaster himself, standing behind the counter
	local keeper = npc(L, SF * CFrame.new(0, 1, 0 - 3.4) * CFrame.Angles(0, math.pi, 0), "Quartermaster Oleg", Color3.fromRGB(60, 75, 50), Color3.fromRGB(50, 46, 40))
	prompt(keeper.PrimaryPart, "talk", "oleg", "Talk", "Quartermaster Oleg", "read")
	deco(box(keeper, Vector3.new(2.05, 1.6, 0.15), keeper.PrimaryPart.CFrame * CFrame.new(0, -0.2, -0.58), Color3.fromRGB(110, 90, 60), Enum.Material.Fabric))
	deco(box(keeper, Vector3.new(1.3, 0.35, 0.1), keeper.PrimaryPart.CFrame * CFrame.new(0, 2.45, -0.62), Color3.fromRGB(90, 70, 50), Enum.Material.Fabric))
	-- decorations bought in the shop
	local decoF = folder("Decorations", L)
	box(L, Vector3.new(30, 0.5, 2), at(2, 16.4, -D / 2 + 1.6), panelDark, Enum.Material.Wood, "Shelf") -- above the windows
	local owl = deco(part({ Name = "Deco_Owl", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), CFrame = at(-6, 17.55, -D / 2 + 1.6), Color = Color3.fromRGB(120, 100, 80), Material = Enum.Material.Fabric, Transparency = 1 }, decoF))
	local radio = deco(box(decoF, Vector3.new(3, 2, 1.4), at(4, 17.65, -D / 2 + 1.6), Color3.fromRGB(110, 70, 40), Enum.Material.Wood, "Deco_Radio"))
	radio.Transparency = 1
	local lights = deco(box(decoF, Vector3.new(60, 0.3, 0.3), at(0, WIN_HI + 1.2, -D / 2 + 1.5), Color3.fromRGB(255, 210, 120), Enum.Material.Neon, "Deco_Lights"))
	lights.Transparency = 1

	-- ===== more interior detail =====
	-- baseboards and a chair rail around the hall
	for _, spec in ipairs({ { Vector3.new(DOOR_X0 + W / 2 - 1, 0.5, 0.2), at((DOOR_X0 - W / 2 + 1) / 2, 1.25, D / 2 - 0.6) }, { Vector3.new(W / 2 - 1 - DOOR_X1, 0.5, 0.2), at((DOOR_X1 + W / 2 - 1) / 2, 1.25, D / 2 - 0.6) }, { Vector3.new(0.2, 0.5, D - 2), at(-W / 2 + 0.6, 1.25, 0) } }) do
		deco(box(L, spec[1], spec[2], panelDark, Enum.Material.Wood))
		deco(box(L, spec[1] + Vector3.new(0, -0.3, 0), spec[2] * CFrame.new(0, 4.6, 0), Color3.fromRGB(120, 90, 60), Enum.Material.Wood))
	end
	-- window frames, mullions and curtains
	for x = -W / 2 + 12, W / 2 - 12, 16 do
		for _, dx in ipairs({ -6, 0, 6 }) do
			deco(box(L, Vector3.new(0.25, WIN_H, 0.3), at(x + dx, WIN_MID, -D / 2 + 0.2), panelDark, Enum.Material.Wood))
		end
		for _, wy in ipairs({ WIN_LO + 3, WIN_LO + 6 }) do
			deco(box(L, Vector3.new(12, 0.25, 0.3), at(x, wy, -D / 2 + 0.2), panelDark, Enum.Material.Wood))
		end
		deco(box(L, Vector3.new(13, 0.3, 0.3), at(x, WIN_HI + 0.8, -D / 2 + 0.9), Color3.fromRGB(40, 40, 40), Enum.Material.Metal)) -- curtain rod
		for _, dx in ipairs({ -5.4, 5.4 }) do
			deco(box(L, Vector3.new(1.6, WIN_H + 1, 0.2), at(x + dx, WIN_MID + 0.3, -D / 2 + 0.9), Color3.fromRGB(120, 45, 40), Enum.Material.Fabric))
		end
	end
	-- radio desk with a transceiver, headphones, maps and a chair (north-west corner)
	box(L, Vector3.new(7, 0.3, 3), at(-28, 3.6, -19.5), panelDark, Enum.Material.Wood, "RadioDesk")
	for _, dx in ipairs({ -3.2, 3.2 }) do
		box(L, Vector3.new(0.3, 2.6, 2.6), at(-28 + dx, 2.3, -19.5), panelDark, Enum.Material.Wood)
	end
	deco(box(L, Vector3.new(3, 1.4, 1.4), at(-29, 4.45, -20.2), Color3.fromRGB(60, 64, 60), Enum.Material.Metal, "Transceiver"))
	for k = 0, 3 do
		deco(cyl(L, 0.12, 0.16, at(-30.1 + k * 0.6, 4.4, -19.48) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(200, 200, 190), Enum.Material.Metal))
	end
	local dial = deco(box(L, Vector3.new(1.2, 0.5, 0.05), at(-29, 4.85, -19.48), Color3.fromRGB(255, 200, 110), Enum.Material.Neon))
	dial.Transparency = 0.3
	deco(box(L, Vector3.new(2.6, 0.05, 1.8), at(-26.3, 3.78, -19.3) * CFrame.Angles(0, 0.15, 0), C.paper, Enum.Material.SmoothPlastic))
	deco(cyl(L, 0.4, 0.3, at(-25.5, 3.95, -20.2), Color3.fromRGB(70, 70, 75), Enum.Material.Metal))
	box(L, Vector3.new(2, 0.3, 2), at(-28, 2.2, -17), Color3.fromRGB(90, 60, 45), Enum.Material.Wood, "Chair")
	box(L, Vector3.new(2, 2.4, 0.3), at(-28, 3.4, -16.1), Color3.fromRGB(90, 60, 45), Enum.Material.Wood)
	-- dining table with four chairs, mugs, a thermos and playing cards
	box(L, Vector3.new(7, 0.3, 4), at(6, 3.4, 9), Color3.fromRGB(110, 80, 56), Enum.Material.Wood, "Table")
	for _, dx in ipairs({ -3, 3 }) do
		for _, dz in ipairs({ -1.6, 1.6 }) do
			box(L, Vector3.new(0.3, 2.3, 0.3), at(6 + dx, 2.1, 9 + dz), panelDark, Enum.Material.Wood)
		end
	end
	for _, c in ipairs({ { -1.5, -3.1, 0 }, { 1.5, -3.1, 0 }, { -1.5, 3.1, math.pi }, { 1.5, 3.1, math.pi } }) do
		local ccf = at(6 + c[1], 2.2, 9 + c[2]) * CFrame.Angles(0, c[3], 0)
		box(L, Vector3.new(1.8, 0.25, 1.8), ccf, Color3.fromRGB(90, 60, 45), Enum.Material.Wood, "Chair")
		box(L, Vector3.new(1.8, 2.2, 0.25), ccf * CFrame.new(0, 1.2, -0.8), Color3.fromRGB(90, 60, 45), Enum.Material.Wood)
	end
	for k, off in ipairs({ Vector3.new(-2, 0, -1), Vector3.new(1.8, 0, 1.1), Vector3.new(2.4, 0, -1.2) }) do
		deco(cyl(L, 0.6, 0.3, at(6 + off.X, 3.86, 9 + off.Z), ({ Color3.fromRGB(200, 60, 50), Color3.fromRGB(230, 230, 220), Color3.fromRGB(60, 90, 140) })[k], Enum.Material.SmoothPlastic))
	end
	deco(cyl(L, 1.4, 0.35, at(4.6, 4.26, 9.2), Color3.fromRGB(60, 100, 70), Enum.Material.Metal))
	for k = 0, 4 do
		deco(box(L, Vector3.new(0.5, 0.03, 0.7), at(6.6 + k * 0.25, 3.57, 8.6) * CFrame.Angles(0, k * 0.35, 0), Color3.fromRGB(240, 235, 225), Enum.Material.SmoothPlastic))
	end
	-- notice board with pinned papers near the door
	local nb = box(L, Vector3.new(0.3, 4, 6), at(W / 2 - 0.7, 7, 2), Color3.fromRGB(150, 115, 80), Enum.Material.Fabric, "NoticeBoard")
	local _6 = nb
	for k = 0, 5 do
		deco(box(L, Vector3.new(0.05, rng:NextNumber(0.9, 1.4), rng:NextNumber(0.9, 1.3)), at(W / 2 - 0.88, 6.2 + (k % 2) * 1.6, 0 + math.floor(k / 2) * 2) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), 0, 0), C.paper:Lerp(Color3.fromRGB(255, 240, 160), rng:NextNumber(0, 0.4)), Enum.Material.SmoothPlastic))
	end
	-- first-aid cabinet and fire extinguisher
	local fa = box(L, Vector3.new(2, 2, 0.6), at(W / 2 - 0.85, 7, 10), Color3.fromRGB(235, 235, 230), Enum.Material.SmoothPlastic, "FirstAid")
	local _7 = fa
	deco(box(L, Vector3.new(0.05, 1.2, 0.35), at(W / 2 - 1.18, 7, 10), Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic))
	deco(box(L, Vector3.new(0.05, 0.35, 1.2), at(W / 2 - 1.18, 7, 10), Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic))
	deco(cyl(L, 2.2, 0.4, at(W / 2 - 1.2, 2.2, 12.5), Color3.fromRGB(200, 40, 40), Enum.Material.Metal))
	-- coat rack with boots below
	deco(cyl(L, 6, 0.15, at(-34, 4, -14), panelDark, Enum.Material.Wood))
	for k = 0, 2 do
		deco(box(L, Vector3.new(1.4, 2.6, 0.5), at(-34 + math.cos(k * 2.1) * 0.6, 5.6, -14 + math.sin(k * 2.1) * 0.6) * CFrame.Angles(0, k * 2.1, 0), ({ Color3.fromRGB(60, 80, 60), Color3.fromRGB(150, 70, 40), Color3.fromRGB(40, 40, 50) })[k + 1], Enum.Material.Fabric))
	end
	for k = 0, 2 do
		deco(box(L, Vector3.new(0.7, 0.8, 1.2), at(-33.8 + (k % 2) * 0.1, 1.4, -11.5 + k * 1), Color3.fromRGB(50, 40, 30), Enum.Material.Fabric))
	end
	-- wood pile and logs by the stove, side tables with lamps in the lounge
	for row = 0, 2 do
		for k = 0, 2 - row do -- v0.9.6: log pile follows the stove to the north-east corner
			deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 0.9, 0.9), CFrame = at(26.5 + k * 0.95 + row * 0.47, 1.45 + row * 0.8, -20.9) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(110, 80, 55), Material = Enum.Material.Wood }, L))
		end
	end
	for _, x in ipairs({ -31, -4.5 }) do
		box(L, Vector3.new(1.8, 2.6, 1.8), at(x, 2.3, 18), panelDark, Enum.Material.Wood, "SideTable")
		deco(cyl(L, 1, 0.15, at(x, 4.1, 18), Color3.fromRGB(150, 120, 60), Enum.Material.Metal))
		local shade = deco(cyl(L, 1, 0.6, at(x, 5, 18), Color3.fromRGB(230, 200, 150), Enum.Material.Fabric))
		shade.Transparency = 0.15
		light(shade, 14, 1.1, C.warm)
	end
	-- framed pictures and a deer-free trophy: an old ranger badge in a frame
	-- v0.9.6: pictures re-hung around the new plaza window (west of the door) and the vestibule
	for k, pos in ipairs({ at(-30, 10.5, D / 2 - 0.65), at(-22, 10.5, D / 2 - 0.65), at(25.5, 6.5, D / 2 - 0.65) }) do
		deco(box(L, Vector3.new(2.6, 2, 0.15), pos, panelDark, Enum.Material.Wood))
		deco(box(L, Vector3.new(2.2, 1.6, 0.05), pos * CFrame.new(0, 0, -0.1), ({ Color3.fromRGB(70, 90, 80), Color3.fromRGB(110, 100, 80), Color3.fromRGB(200, 170, 80) })[k], Enum.Material.SmoothPlastic))
	end

	-- ===== the view from the windows: grass, a lamp-lit path, layers of pines in mist, ridge, moon =====
	local view = folder("WindowView", L)
	safeFill(CFrame.new(O + Vector3.new(0, -6, -170)), Vector3.new(560, 12, 300), Enum.Material.Grass)
	for _ = 1, 240 do
		local p = O + Vector3.new(rng:NextNumber(-60, 60), 0, rng:NextNumber(-62, -27))
		if math.abs(p.X - math.sin((p.Z + 30) / -8) * 4) > 2.5 then
			for _2 = 1, 3 do
				local h = rng:NextNumber(1.4, 3.4)
				deco(box(view, Vector3.new(0.12, h, rng:NextNumber(0.5, 0.9)), CFrame.new(p + Vector3.new(rng:NextNumber(-0.7, 0.7), h / 2 - 0.1, rng:NextNumber(-0.7, 0.7))) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, math.pi), rng:NextNumber(-0.3, 0.3)), Color3.fromRGB(70, 92, 58):Lerp(Color3.fromRGB(120, 125, 80), rng:NextNumber(0, 0.5)), Enum.Material.Grass))
			end
		end
	end
	for ring = 1, 4 do
		for _ = 1, 20 + ring * 8 do
			local x = rng:NextNumber(-150 - ring * 30, 150 + ring * 30)
			local z = -52 - ring * 32 - rng:NextNumber(0, 28)
			if math.abs(x) > 10 or ring > 2 then
				pine(view, O + Vector3.new(x, 0, z), rng:NextNumber(0.95, 1.4) + ring * 0.15)
			end
		end
	end
	-- the path, an old lamp post, a fallen log and a few rocks
	for k = 0, 9 do
		deco(box(view, Vector3.new(3, 0.12, 4.2), CFrame.new(O + Vector3.new(math.sin(k * 0.5) * 4, 0.06, -30 - k * 4)) * CFrame.Angles(0, math.sin(k) * 0.3, 0), Color3.fromRGB(80, 68, 52), Enum.Material.Ground))
	end
	box(view, Vector3.new(0.4, 9, 0.4), CFrame.new(O + Vector3.new(9, 4.5, -42)), Color3.fromRGB(30, 30, 30), Enum.Material.Metal, "LampPost")
	deco(box(view, Vector3.new(1.6, 0.2, 0.2), CFrame.new(O + Vector3.new(8.3, 8.9, -42)), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
	local lampHead = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(O + Vector3.new(7.6, 8.4, -42)), Color = Color3.fromRGB(255, 210, 140), Material = Enum.Material.Neon }, view))
	light(lampHead, 30, 1.4, Color3.fromRGB(255, 200, 130))
	part({ Name = "FallenLog", Shape = Enum.PartType.Cylinder, Size = Vector3.new(14, 1.8, 1.8), CFrame = CFrame.new(O + Vector3.new(-16, 0.8, -46)) * CFrame.Angles(0, 0.4, 0), Color = Color3.fromRGB(70, 56, 44), Material = Enum.Material.Wood }, view)
	for k = 1, 6 do
		box(view, Vector3.new(rng:NextNumber(2, 5), rng:NextNumber(1.5, 3), rng:NextNumber(2, 4)), CFrame.new(O + Vector3.new(rng:NextNumber(-50, 50), 0.6, rng:NextNumber(-70, -38))) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.3, 0.3)), Color3.fromRGB(90, 92, 94), Enum.Material.Slate, "Rock" .. k)
	end
	-- low mist banks between the tree layers
	for k = 1, 6 do
		local mist = deco(box(view, Vector3.new(rng:NextNumber(140, 240), rng:NextNumber(6, 10), rng:NextNumber(30, 50)), CFrame.new(O + Vector3.new(rng:NextNumber(-80, 80), 2.5, -78 - k * 22)), Color3.fromRGB(170, 185, 200), Enum.Material.SmoothPlastic))
		mist.Transparency = 0.87
		mist.Name = "Mist"
	end
	-- a dark ridge and the moon
	for k = -3, 3 do
		local h = rng:NextNumber(70, 130)
		deco(part({ Name = "Ridge", Shape = Enum.PartType.Wedge, Size = Vector3.new(150, h, 80), CFrame = CFrame.new(O + Vector3.new(k * 140, h / 2 - 5, -340)) * CFrame.Angles(0, math.pi, 0), Color = Color3.fromRGB(26, 34, 48), Material = Enum.Material.SmoothPlastic }, view))
		deco(part({ Name = "Ridge", Shape = Enum.PartType.Wedge, Size = Vector3.new(150, h, 80), CFrame = CFrame.new(O + Vector3.new(k * 140, h / 2 - 5, -420)), Color = Color3.fromRGB(26, 34, 48), Material = Enum.Material.SmoothPlastic }, view))
	end
	local moon = deco(part({ Name = "Moon", Shape = Enum.PartType.Ball, Size = Vector3.new(34, 34, 34), CFrame = CFrame.new(O + Vector3.new(-90, 105, -470)), Color = Color3.fromRGB(225, 232, 240), Material = Enum.Material.Neon }, view))
	local _moon = moon
	-- the fire tower on the ridge, with a slow red beacon
	for _, x in ipairs({ -2, 2 }) do
		deco(box(view, Vector3.new(0.6, 40, 0.6), CFrame.new(O + Vector3.new(70 + x, 20, -235)), Color3.fromRGB(25, 25, 28), Enum.Material.Metal))
	end
	deco(box(view, Vector3.new(7, 4, 7), CFrame.new(O + Vector3.new(70, 42, -235)), Color3.fromRGB(25, 25, 28), Enum.Material.Metal))
	local beacon = deco(part({ Name = "TowerBeacon", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4), CFrame = CFrame.new(O + Vector3.new(70, 45, -235)), Color = Color3.fromRGB(255, 50, 40), Material = Enum.Material.Neon }, view))
	task.spawn(function()
		while beacon.Parent do
			beacon.Transparency = 0
			task.wait(0.6)
			beacon.Transparency = 0.9
			task.wait(2.2)
		end
	end)
	-- fireflies over the grass
	local flyHost = deco(box(view, Vector3.new(80, 3, 30), CFrame.new(O + Vector3.new(0, 3, -45)), Color3.new(), nil, "Fireflies"))
	flyHost.Transparency = 1
	local flies = Instance.new("ParticleEmitter")
	flies.Rate = 6
	flies.Lifetime = NumberRange.new(4, 7)
	flies.Speed = NumberRange.new(0.3, 1)
	flies.SpreadAngle = Vector2.new(180, 180)
	flies.Size = NumberSequence.new(0.18)
	flies.LightEmission = 1
	flies.Color = ColorSequence.new(Color3.fromRGB(220, 255, 140))
	flies.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(0.8, 0.2), NumberSequenceKeypoint.new(1, 1) })
	flies.Parent = flyHost
	local windowSpot = deco(box(L, Vector3.new(1, 1, 1), at(8, 0, -70), Color3.new(), nil, "WindowEventSpot"))
	windowSpot.Transparency = 1

	-- ===== v0.5: the concrete shell of the station (outside the interior walls, nothing overlaps) =====
	local shell = model("ConcreteShell", L)
	local SH = H + 3 -- outer walls rise above the roof as a parapet
	local outer = Color3.fromRGB(104, 104, 100)
	-- v0.9.6: OuterSouth split into four bands around the new plaza window (x -16..-4, y 5.5..10.5)
	do
		local SW0, SW1 = -W / 2 - 2, DOOR_X0 -- -38..17 outer span
		local sc, sw = (SW0 + SW1) / 2, SW1 - SW0
		box(shell, Vector3.new(sw, 6.5, 1), at(sc, 2.25, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
		box(shell, Vector3.new(sw, SH - 10.5, 1), at(sc, (10.5 + SH) / 2, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
		box(shell, Vector3.new(-16 - SW0, 5, 1), at((SW0 - 16) / 2, 8, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
		box(shell, Vector3.new(SW1 + 4, 5, 1), at((-4 + SW1) / 2, 8, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
		deco(box(shell, Vector3.new(13.6, 0.4, 1.6), at(-10, 5.3, D / 2 + 1.6), Color3.fromRGB(90, 90, 86), Enum.Material.Concrete, "OuterSill"))
		for _, fx in ipairs({ -16.4, -3.6 }) do
			deco(box(shell, Vector3.new(0.5, 6, 1.4), at(fx, 8, D / 2 + 1.4), Color3.fromRGB(70, 70, 66), Enum.Material.Concrete))
		end
		deco(box(shell, Vector3.new(13.6, 0.5, 1.4), at(-10, 10.8, D / 2 + 1.4), Color3.fromRGB(70, 70, 66), Enum.Material.Concrete))
	end
	box(shell, Vector3.new(W / 2 + 2 - DOOR_X1, SH + 1, 1), at((DOOR_X1 + W / 2 + 2) / 2, SH / 2 - 0.5, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
	box(shell, Vector3.new(DOOR_X1 - DOOR_X0, SH - DOOR_H - 1, 1), at((DOOR_X0 + DOOR_X1) / 2, (SH + DOOR_H + 1) / 2, D / 2 + 1), outer, Enum.Material.Concrete, "OuterSouth")
	-- the doorway: steel frame, two glass doors slid open, a lit sign and a lamp outside
	local DX = (DOOR_X0 + DOOR_X1) / 2
	for _, x in ipairs({ DOOR_X0 - 0.2, DOOR_X1 + 0.2 }) do
		box(shell, Vector3.new(0.6, DOOR_H, 2.6), at(x, 1 + DOOR_H / 2, D / 2 + 0.5), Color3.fromRGB(40, 42, 44), Enum.Material.Metal, "DoorFrame")
	end
	box(shell, Vector3.new(DOOR_X1 - DOOR_X0 + 1, 0.6, 2.6), at(DX, DOOR_H + 1.1, D / 2 + 0.5), Color3.fromRGB(40, 42, 44), Enum.Material.Metal, "DoorFrame")
	box(shell, Vector3.new(DOOR_X1 - DOOR_X0, 0.3, 2.6), at(DX, 0.85, D / 2 + 0.5), Color3.fromRGB(60, 60, 60), Enum.Material.DiamondPlate, "Threshold")
	for _, sx in ipairs({ -1, 1 }) do -- glass doors slid into the wall
		local gd = deco(box(shell, Vector3.new(3, DOOR_H - 0.6, 0.15), at(DX + sx * 4.4, 1 + DOOR_H / 2, D / 2 + 1.7), Color3.fromRGB(170, 200, 210), Enum.Material.Glass, "GlassDoor"))
		gd.Transparency = 0.6
	end
	local doorSign = deco(box(shell, Vector3.new(10, 1.8, 0.3), at(DX, DOOR_H + 2.6, D / 2 + 1.7), Color3.fromRGB(20, 26, 22), Enum.Material.SmoothPlastic, "StationSign"))
	local dst = surfaceText(doorSign, Enum.NormalId.Back, "RANGER STATION · BLACK PINE", Vector2.new(600, 100), Color3.fromRGB(200, 255, 200))
	dst.Font = Enum.Font.GothamBlack
	dst.Parent.LightInfluence = 0
	local doorLamp = deco(box(shell, Vector3.new(2, 0.3, 1), at(DX, DOOR_H + 1.6, D / 2 + 2.2), Color3.fromRGB(255, 225, 170), Enum.Material.Neon, "DoorLamp"))
	local dl = light(doorLamp, 24, 1.6, Color3.fromRGB(255, 220, 170), "SpotLight")
	dl.Face = Enum.NormalId.Bottom
	dl.Angle = 120
	local exitSign = deco(box(L, Vector3.new(2.4, 0.9, 0.2), at(DX, DOOR_H + 1.8, D / 2 - 0.7), Color3.fromRGB(30, 160, 70), Enum.Material.Neon, "ExitSign"))
	surfaceText(exitSign, Enum.NormalId.Front, "EXIT", Vector2.new(120, 45), Color3.new(1, 1, 1)).Font = Enum.Font.GothamBlack
	-- the night plaza outside the door
	local plazaP = O + Vector3.new(0, 0, D / 2 + 1.5)
	buildPlaza(L, plazaP)
	box(shell, Vector3.new(1, SH + 1, D + 2), at(-W / 2 - 1, SH / 2 - 0.5, 0), outer, Enum.Material.Concrete, "OuterWest")
	box(shell, Vector3.new(1, SH + 1, D + 2), at(W / 2 + 1, SH / 2 - 0.5, 0), outer, Enum.Material.Concrete, "OuterEast")
	-- north facade keeps the window openings
	box(shell, Vector3.new(W + 4, WIN_LO + 1, 1), at(0, WIN_LO / 2 - 0.5, -D / 2 - 1), outer, Enum.Material.Concrete, "OuterNorth")
	box(shell, Vector3.new(W + 4, SH - WIN_HI, 1), at(0, (SH + WIN_HI) / 2, -D / 2 - 1), outer, Enum.Material.Concrete, "OuterNorth")
	for x = -W / 2 + 4, W / 2 - 4, 16 do
		box(shell, Vector3.new(4, WIN_H, 1), at(x, WIN_MID, -D / 2 - 1), outer, Enum.Material.Concrete, "OuterPier")
	end
	for _, x in ipairs({ -W / 2 - 1, W / 2 + 1 }) do -- corner gaps between the facade slabs
		box(shell, Vector3.new(1, WIN_H, 1), at(x, WIN_MID, -D / 2 - 1), outer, Enum.Material.Concrete, "OuterPier")
	end
	-- window ledges outside, roof slab, a rusty vent and an antenna on the roof
	box(shell, Vector3.new(W + 4, 0.4, 1), at(0, WIN_LO - 0.2, -D / 2 - 2), Color3.fromRGB(90, 90, 86), Enum.Material.Concrete, "Ledge")
	box(shell, Vector3.new(W + 2, 1, D + 2), at(0, H + 1.5, 0), Color3.fromRGB(80, 80, 78), Enum.Material.Concrete, "Roof")
	-- v0.9.6: a pitched metal roof rises above the flat slab; the parapet hides the eaves and
	-- the ridge reads against the sky. The stove flue pierces the north slope into a brick stack.
	gableRoof(shell, at(0, H + 2, 0), W + 2, 40, 7, C.roof)
	box(shell, Vector3.new(2.6, 4, 2.6), at(31, 26, -19), Color3.fromRGB(122, 74, 58), Enum.Material.Brick, "ChimneyStack")
	deco(box(shell, Vector3.new(3.1, 0.35, 3.1), at(31, 28.2, -19), Color3.fromRGB(96, 96, 92), Enum.Material.Concrete, "ChimneyCap"))
	box(shell, Vector3.new(4, 3, 4), at(-20, H + 5.6, 8), C.rust, Enum.Material.CorrodedMetal, "RoofVent") -- v0.9.6: raised above the new pitched roof
	box(shell, Vector3.new(0.3, 16, 0.3), at(24, H + 10, -10), C.metal, Enum.Material.Metal, "Antenna")
	-- v0.9.6: red aircraft beacon on the mast top (blink loop lives in the animation section)
	local mastBeacon = deco(part({ Name = "MastBeacon", Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1), CFrame = at(24, H + 18.4, -10), Color = Color3.fromRGB(255, 50, 40), Material = Enum.Material.Neon }, shell))
	-- paved apron under and around the building: no terrain grass can poke through the floor
	safeFill(at(0, -6, 0), Vector3.new(W + 8, 12, D + 8), Enum.Material.Pavement)

	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(6, 1, 6)
	local spawnPos = plazaP + Vector3.new(DX, 1.1, 6)
	spawn.CFrame = CFrame.new(spawnPos)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = L
	-- ===== v0.8: освещение лобби — зал и площадь были слишком тёмными =====
	-- У всех ламп выключены тени (дешево для мобильных). Потолочные панели —
	-- между балками, люстра над ковром, бра на пилястрах и стене, фонари у двери,
	-- две столбовые лампы на площади по бокам от точки спавна.
	local WARM_PANEL = Color3.fromRGB(255, 242, 214)
	local function ceilingPanel(x, z)
		box(L, Vector3.new(3.4, 0.5, 1.6), at(x, 20.2, z), Color3.fromRGB(58, 60, 58), Enum.Material.Metal, "LampHousing")
		local panel = deco(box(L, Vector3.new(3, 0.25, 1.2), at(x, 19.9, z), WARM_PANEL, Enum.Material.Neon, "LampPanel"))
		light(panel, 38, 2.3, WARM_PANEL)
	end
	for _, x in ipairs({ -27, -9, 9, 27 }) do
		ceilingPanel(x, -11.5)
		ceilingPanel(x, 11.5)
	end
	local chandelier = deco(box(L, Vector3.new(2.2, 0.4, 8), at(0, 18.6, -6), WARM_PANEL, Enum.Material.Neon, "Chandelier"))
	light(chandelier, 44, 2, Color3.fromRGB(255, 236, 200))
	-- бра: северная стена по пилястрам (между окнами), южная — вдали от двери
	local function sconce(x, z)
		local shade = deco(box(L, Vector3.new(1.6, 0.7, 0.5), at(x, 9, z), Color3.fromRGB(255, 226, 170), Enum.Material.Neon, "Sconce"))
		light(shade, 18, 1.3, Color3.fromRGB(255, 220, 160))
	end
	for _, x in ipairs({ -32, -16, 16, 32 }) do
		sconce(x, -D / 2 + 0.9)
	end
	for _, x in ipairs({ -34, -18, -6, 12 }) do -- v0.9.6: shifted clear of the new plaza window (x -16..-4) and the clock pendulum (x -2)
		sconce(x, D / 2 - 0.9)
	end
	-- фонари на фасаде по бокам от стеклянных дверей (не пересекаются с ними)
	for _, sx in ipairs({ -6.5, 6.5 }) do
		local lantern = deco(box(L, Vector3.new(0.7, 1.1, 0.7), at(DX + sx, 9.5, D / 2 + 1.8), Color3.fromRGB(255, 228, 175), Enum.Material.Neon, "DoorLantern"))
		light(lantern, 24, 1.7, Color3.fromRGB(255, 215, 150))
	end
	-- подсветка фасада (на стене, вне проёма двери и вывески)
	for _, wx in ipairs({ -24, -8, 30 }) do
		local wash = deco(box(L, Vector3.new(1.2, 0.5, 0.5), at(wx, 10.5, D / 2 + 1.8), Color3.fromRGB(255, 235, 190), Enum.Material.Neon, "FacadeWash"))
		light(wash, 26, 1.5, Color3.fromRGB(255, 226, 175))
	end
	-- две столбовые лампы на площади по бокам от точки спавна (x=20)
	for _, lx in ipairs({ 6, 34 }) do
		local base = CFrame.new(O + Vector3.new(lx, 0, 30.5))
		box(L, Vector3.new(0.5, 13, 0.5), base * CFrame.new(0, 6.5, 0), Color3.fromRGB(38, 40, 42), Enum.Material.Metal, "PlazaLampPost")
		local head = deco(box(L, Vector3.new(2, 0.5, 1.2), base * CFrame.new(0, 13.2, 0), Color3.fromRGB(255, 226, 170), Enum.Material.Neon, "PlazaLampHead"))
		local sp = light(head, 44, 2.5, Color3.fromRGB(255, 224, 175), "SpotLight")
		sp.Face = Enum.NormalId.Bottom
		sp.Angle = 115
	end

	-- ===================== v0.9.6: lobby rebuild — vestibule, watch loft, briefing dais,
	-- west radio corridor, supplies arch, entrance porch and the "living lobby" passes.
	-- Everything here is procedural (see LOBBY_ASSETS.md); helpers and the warm palette
	-- are shared with the rest of the station. Zones:
	--   vestibule  x 10..36,  z 14..23  (entrance hall under the watch loft)
	--   loft       x 27.8..36, y 8.5..9.5, z 14..23 (stairs at x 24.2..27.6)
	--   dais       x -12..12, z -22..-10, top y 2.2 (briefing / game-choice zone)
	--   corridor   x -36..-22, z -23..-2 (radio room, west wall)
	-- =====================

	-- ===== entrance vestibule (half-wall partitions keep the hall's light and sightlines) =====
	local vestWood = Color3.fromRGB(74, 54, 40)
	local function vestHalfWall(size, cf) -- two-tone half wall + cap + slat railing on top
		box(L, Vector3.new(size.X, 2.5, size.Z), cf * CFrame.new(0, -size.Y / 2 + 1.25, 0), panel, Enum.Material.Concrete)
		box(L, Vector3.new(size.X, size.Y - 2.5, size.Z), cf * CFrame.new(0, 1.25, 0), wallpaper, Enum.Material.Plaster)
		deco(box(L, size + Vector3.new(0.24, 0.26, 0.24), cf * CFrame.new(0, size.Y / 2 + 0.13, 0), vestWood, Enum.Material.WoodPlanks, "VestCap"))
		local long = math.max(size.X, size.Z)
		local along = size.X >= size.Z
		for s = -long / 2 + 0.8, long / 2 - 0.8, 1.6 do
			local off = if along then CFrame.new(s, size.Y / 2 + 1.05, 0) else CFrame.new(0, size.Y / 2 + 1.05, s)
			deco(box(L, Vector3.new(0.14, 1.6, 0.14), cf * off, vestWood, Enum.Material.Wood))
		end
		deco(box(L, if along then Vector3.new(long, 0.14, 0.3) else Vector3.new(0.3, 0.14, long), cf * CFrame.new(0, size.Y / 2 + 1.9, 0), vestWood, Enum.Material.Wood, "VestRail"))
	end
	vestHalfWall(Vector3.new(6, 4.2, 0.6), at(13, 3.1, 14)) -- west of the opening (x 10..16)
	vestHalfWall(Vector3.new(14, 4.2, 0.6), at(29, 3.1, 14)) -- east of the opening (x 22..36); door path x 16..22
	vestHalfWall(Vector3.new(0.6, 4.2, 9), at(10, 3.1, 18.5)) -- return wall separating the lounge side
	-- checker tile floor (granite / warm concrete), laid over the boards
	local tileA, tileB = Color3.fromRGB(58, 58, 56), Color3.fromRGB(92, 88, 80)
	for ix = 0, 9 do
		for iz = 0, 3 do
			deco(box(L, Vector3.new(2.38, 0.08, 1.85), at(11.84 + ix * 2.48, 1.04, 15.5 + iz * 1.95),
				(ix + iz) % 2 == 0 and tileA or tileB, Enum.Material.Granite, "VestTile"))
		end
	end
	-- welcome mat under the door
	local vestMat = deco(box(L, Vector3.new(6, 0.12, 2.4), at(20, 1.06, 21.2), Color3.fromRGB(52, 30, 26), Enum.Material.Fabric, "WelcomeMat"))
	surfaceText(vestMat, Enum.NormalId.Top, "BLACK PINE RANGER STATION", Vector2.new(360, 70), Color3.fromRGB(196, 178, 140))
	-- coat hooks with hats and a jacket on the hall face of the partition
	for i, hx in ipairs({ 11.5, 13, 14.5 }) do
		deco(box(L, Vector3.new(0.12, 0.5, 0.4), at(hx, 4.3, 13.62), C.metal, Enum.Material.Metal, "CoatHook"))
		if i < 3 then
			deco(cyl(L, 0.5, 0.75, at(hx, 3.85, 13.5), ({ Color3.fromRGB(70, 90, 60), Color3.fromRGB(120, 90, 55) })[i], Enum.Material.Fabric, "RangerHat"))
		else
			deco(box(L, Vector3.new(1.5, 2.2, 0.35), at(hx, 3.1, 13.5), Color3.fromRGB(60, 80, 60), Enum.Material.Fabric, "PatrolJacket"))
		end
	end
	-- bench against the partition, umbrella stand in the east corner
	box(L, Vector3.new(4.6, 0.28, 1.25), at(13, 1.86, 15.1), vestWood, Enum.Material.WoodPlanks, "VestBench")
	for _, bx in ipairs({ 11.2, 14.8 }) do
		box(L, Vector3.new(0.28, 0.72, 1.0), at(bx, 1.36, 15.1), vestWood, Enum.Material.Wood)
	end
	deco(box(L, Vector3.new(4.6, 1.1, 0.2), at(13, 2.55, 14.62), vestWood, Enum.Material.Wood))
	deco(cyl(L, 1.3, 0.45, at(34.8, 1.65, 21.8), C.metal, Enum.Material.Metal, "UmbrellaStand"))
	for k = 0, 2 do
		deco(cyl(L, 2.6, 0.07, at(34.6 + k * 0.2, 2.6, 21.6 + k * 0.25), ({ Color3.fromRGB(40, 60, 90), Color3.fromRGB(90, 40, 40), Color3.fromRGB(40, 70, 50) })[k + 1], Enum.Material.Fabric, "Umbrella"))
	end
	-- station directory on a stand in the hall, facing visitors (custom SurfaceGui)
	do
		box(L, Vector3.new(0.3, 3.2, 0.3), at(12.8, 2.6, 12.6), vestWood, Enum.Material.Wood, "DirPost")
		deco(box(L, Vector3.new(1.3, 0.2, 0.9), at(12.8, 1.1, 12.6), vestWood, Enum.Material.Wood, "DirFoot"))
		local dirBoard = box(L, Vector3.new(4.6, 3.2, 0.18), at(12.8, 5.6, 12.6), Color3.fromRGB(46, 34, 26), Enum.Material.WoodPlanks, "Directory")
		local sgDir = Instance.new("SurfaceGui")
		sgDir.Face = Enum.NormalId.Back -- faces the hall (visitors walking in see it)
		sgDir.CanvasSize = Vector2.new(340, 240)
		sgDir.LightInfluence = 1
		sgDir.Parent = dirBoard
		local dTop = Instance.new("TextLabel")
		dTop.Size = UDim2.new(1, -16, 0, 40)
		dTop.Position = UDim2.new(0, 8, 0, 6)
		dTop.BackgroundTransparency = 1
		dTop.Font = Enum.Font.GrenzeGotisch
		dTop.TextScaled = true
		dTop.TextColor3 = Color3.fromRGB(236, 220, 178)
		dTop.Text = "STATION DIRECTORY"
		dTop.Parent = sgDir
		local dBody = Instance.new("TextLabel")
		dBody.Size = UDim2.new(1, -20, 1, -56)
		dBody.Position = UDim2.new(0, 10, 0, 48)
		dBody.BackgroundTransparency = 1
		dBody.Font = Enum.Font.Merriweather
		dBody.TextScaled = true
		dBody.TextWrapped = true
		dBody.TextYAlignment = Enum.TextYAlignment.Top
		dBody.TextXAlignment = Enum.TextXAlignment.Left
		dBody.TextColor3 = Color3.fromRGB(214, 200, 168)
		dBody.Text = "Waiting hall — behind you\nSupplies & classes — east aisle\nRadio room — west corridor\nWatch loft — stairs by the door\nEntrance — this vestibule"
		dBody.Parent = sgDir
	end
	-- potted plant and a wall lamp in the vestibule
	deco(cyl(L, 1.5, 0.85, at(33.8, 1.75, 15.2), Color3.fromRGB(120, 70, 50), Enum.Material.Slate, "VestPot"))
	deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(2.8, 2.8, 2.8), CFrame = at(33.8, 3.7, 15.2), Color = Color3.fromRGB(50, 90, 50), Material = Enum.Material.LeafyGrass }, L))
	local vestLamp = deco(box(L, Vector3.new(1.1, 0.5, 0.35), at(30, 4.4, 13.55), Color3.fromRGB(255, 226, 170), Enum.Material.Neon, "VestLamp"))
	light(vestLamp, 14, 1.0, Color3.fromRGB(255, 220, 160))
	ceilingPanel(21, 18.5) -- vestibule + stair head
	ceilingPanel(26, 21.6)

	-- ===== watch loft above the vestibule, reached by a stair along the east wall =====
	local loftWood = Color3.fromRGB(96, 70, 48)
	box(L, Vector3.new(8.2, 1, 9), at(31.9, 9, 18.5), concrete, Enum.Material.Concrete, "LoftFloor")
	for p = 0, 4 do
		deco(box(L, Vector3.new(8.2, 0.12, 1.68), at(31.9, 9.56, 14.94 + p * 1.8), loftWood, Enum.Material.WoodPlanks, "LoftBoard"))
	end
	for _, lp in ipairs({ { 28.4, 14.9 }, { 28.4, 22.4 }, { 35.4, 14.9 }, { 35.4, 22.4 } }) do
		box(L, Vector3.new(0.7, 7.5, 0.7), at(lp[1], 4.75, lp[2]), loftWood, Enum.Material.WoodPlanks, "LoftPost")
		deco(box(L, Vector3.new(1.1, 0.5, 1.1), at(lp[1], 1.25, lp[2]), Color3.fromRGB(96, 96, 92), Enum.Material.Slate, "LoftFoot"))
	end
	-- stair: 14 floating treads climbing north, west handrail, short east rail below the loft edge
	for k = 0, 13 do
		box(L, Vector3.new(3.4, 0.3, 0.62), at(25.9, 1 + (k + 1) * 0.6 - 0.15, 22.2 - k * 0.58), loftWood, Enum.Material.WoodPlanks, "LoftStep")
	end
	limb(L, Vector3.new(24.15, 1.05, 22.5), Vector3.new(24.15, 9.15, 14.35), 0.14, Color3.fromRGB(70, 52, 38), Enum.Material.Wood)
	limb(L, Vector3.new(27.65, 1.05, 22.5), Vector3.new(27.65, 6.6, 17.85), 0.14, Color3.fromRGB(70, 52, 38), Enum.Material.Wood)
	limb(L, Vector3.new(24.05, 2.5, 22.3), Vector3.new(24.05, 10.7, 14.5), 0.09, loftWood, Enum.Material.Wood)
	for _, k in ipairs({ 1, 4, 7, 10, 13 }) do
		deco(box(L, Vector3.new(0.15, 0.9, 0.15), at(24.05, 1 + (k + 1) * 0.6 + 0.45, 22.2 - k * 0.58), loftWood, Enum.Material.Wood, "StairBaluster"))
	end
	for _, k in ipairs({ 2, 5, 8 }) do
		deco(box(L, Vector3.new(0.15, 1.2, 0.15), at(27.7, 1 + (k + 1) * 0.6 + 0.6, 22.2 - k * 0.58), loftWood, Enum.Material.Wood, "StairBaluster"))
	end
	limb(L, Vector3.new(27.7, 2.5, 22.3), Vector3.new(27.7, 8.0, 17.9), 0.09, loftWood, Enum.Material.Wood)
	-- loft railings; the north-west corner stays open where the stair arrives
	for _, z in ipairs({ 16.2, 18, 19.8, 21.6 }) do
		deco(box(L, Vector3.new(0.16, 1.3, 0.16), at(27.85, 10.15, z), loftWood, Enum.Material.Wood, "LoftBaluster"))
	end
	deco(box(L, Vector3.new(0.2, 0.16, 7), at(27.85, 10.85, 19.5), loftWood, Enum.Material.Wood, "LoftRail"))
	for _, x in ipairs({ 28.6, 30.4, 32.2, 34, 35.6 }) do
		deco(box(L, Vector3.new(0.16, 1.3, 0.16), at(x, 10.15, 14.05), loftWood, Enum.Material.Wood, "LoftBaluster"))
	end
	deco(box(L, Vector3.new(8.4, 0.16, 0.2), at(31.9, 10.85, 14.05), loftWood, Enum.Material.Wood, "LoftRail"))
	-- lookout desk, stools, a telescope aimed at the entrance door, rug and plaque
	box(L, Vector3.new(3.4, 0.25, 1.5), at(31.6, 10.35, 21.9), loftWood, Enum.Material.WoodPlanks, "LoftDesk")
	for _, dlg in ipairs({ { 30.1, 21.3 }, { 33.1, 21.3 }, { 30.1, 22.5 }, { 33.1, 22.5 } }) do
		deco(box(L, Vector3.new(0.22, 0.66, 0.22), at(dlg[1], 9.89, dlg[2]), loftWood, Enum.Material.Wood))
	end
	deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 0.3, 0.3), CFrame = at(30.8, 10.62, 21.9) * CFrame.Angles(0, math.pi / 2, 0), Color = Color3.fromRGB(214, 200, 168), Material = mat("Paper", Enum.Material.SmoothPlastic) }, L))
	deco(box(L, Vector3.new(1.2, 0.16, 0.9), at(32.3, 10.56, 21.7), Color3.fromRGB(110, 40, 35), Enum.Material.Fabric, "Logbook"))
	local deskLamp = deco(box(L, Vector3.new(0.5, 0.5, 0.5), at(32.9, 10.85, 22.3), Color3.fromRGB(255, 214, 150), Enum.Material.Neon, "DeskLamp"))
	light(deskLamp, 12, 0.9, Color3.fromRGB(255, 205, 140))
	for _, sp in ipairs({ { 30.8, 20.7 }, { 32.4, 20.7 } }) do
		deco(cyl(L, 1.1, 0.55, at(sp[1], 10.11, sp[2]), loftWood, Enum.Material.Wood, "Stool"))
	end
	deco(box(L, Vector3.new(4.5, 0.08, 3.2), at(31.5, 9.6, 19.5), Color3.fromRGB(96, 30, 26), Enum.Material.Fabric, "LoftRug"))
	for _, foot in ipairs({ Vector3.new(34.6, 9.6, 14.95), Vector3.new(35.8, 9.6, 15.85), Vector3.new(35.0, 9.6, 16.1) }) do
		limb(L, Vector3.new(35.2, 10.85, 15.4), foot, 0.07, Color3.fromRGB(38, 38, 40), Enum.Material.Metal)
	end
	deco(part({ Name = "Telescope", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2.3, 0.42, 0.42), CFrame = CFrame.new(at(35.2, 10.95, 15.4).Position) * CFrame.Angles(0, -2.65, 0) * CFrame.Angles(0, 0, -0.1), Color = Color3.fromRGB(150, 122, 66), Material = Enum.Material.Metal }, L))
	local loftSign = deco(box(L, Vector3.new(3.6, 0.9, 0.15), at(30, 11.4, 14.0), Color3.fromRGB(60, 40, 28), Enum.Material.Wood, "LoftSign"))
	surfaceText(loftSign, Enum.NormalId.Back, "WATCH LOFT", Vector2.new(220, 55), Color3.fromRGB(214, 226, 190))
	-- pendant over the loft (cord clears the x=30 ceiling beam)
	deco(cyl(L, 8.5, 0.05, at(31.9, 18.25, 18.5), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
	deco(cyl(L, 1.2, 0.9, at(31.9, 13.6, 18.5), Color3.fromRGB(40, 60, 45), Enum.Material.Metal, "LoftShade"))
	local loftBulb = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = at(31.9, 12.75, 18.5), Color = C.warm, Material = Enum.Material.Neon }, L))
	light(loftBulb, 26, 1.6, C.warm)

	-- ===== briefing dais — the game-choice / assembly zone under the north windows =====
	local daisWood = Color3.fromRGB(88, 62, 44)
	box(L, Vector3.new(24, 1.2, 12), at(0, 1.6, -16), daisWood, Enum.Material.WoodPlanks, "DaisSlab")
	deco(box(L, Vector3.new(24.4, 0.26, 0.5), at(0, 2.33, -9.95), Color3.fromRGB(58, 40, 30), Enum.Material.Wood, "DaisTrim"))
	for _, sx in ipairs({ -12.05, 12.05 }) do
		deco(box(L, Vector3.new(0.5, 0.26, 12.4), at(sx, 2.33, -16), Color3.fromRGB(58, 40, 30), Enum.Material.Wood, "DaisTrim"))
	end
	for k = 0, 2 do -- three broad steps up from the hall
		box(L, Vector3.new(8, 0.4 * (k + 1), 0.9), at(0, 1.0 + 0.2 * (k + 1), -9.05 - k * 0.9), daisWood, Enum.Material.WoodPlanks, "DaisStep")
	end
	for _, sx in ipairs({ -12, 12 }) do -- side rails
		for _, z in ipairs({ -21, -19, -17, -15, -13, -11 }) do
			deco(box(L, Vector3.new(0.18, 1.25, 0.18), at(sx, 2.82, z), daisWood, Enum.Material.Wood, "DaisBaluster"))
		end
		deco(box(L, Vector3.new(0.22, 0.18, 11.4), at(sx, 3.52, -16), daisWood, Enum.Material.Wood, "DaisRail"))
	end
	for _, bx in ipairs({ -11.2, -5, 5, 11.2 }) do -- front balusters, opening aligned with the steps
		deco(box(L, Vector3.new(0.18, 1.25, 0.18), at(bx, 2.82, -10), daisWood, Enum.Material.Wood, "DaisBaluster"))
	end
	for _, sx in ipairs({ -8.1, 8.1 }) do
		deco(box(L, Vector3.new(7.6, 0.18, 0.22), at(sx, 3.52, -10), daisWood, Enum.Material.Wood, "DaisRail"))
	end
	-- lectern with the class board (mirrors the in-game class selection)
	box(L, Vector3.new(2, 2.4, 1.5), at(0, 3.4, -18.5), Color3.fromRGB(70, 50, 36), Enum.Material.WoodPlanks, "Lectern")
	local lecternBoard = box(L, Vector3.new(3.8, 3.4, 0.22), at(0, 6.3, -18.5), Color3.fromRGB(46, 34, 26), Enum.Material.WoodPlanks, "ClassBoard")
	do
		local sgCl = Instance.new("SurfaceGui")
		sgCl.Face = Enum.NormalId.Front -- faces the hall / arriving players
		sgCl.CanvasSize = Vector2.new(380, 340)
		sgCl.LightInfluence = 1
		sgCl.Parent = lecternBoard
		local cTop = Instance.new("TextLabel")
		cTop.Size = UDim2.new(1, -20, 0, 46)
		cTop.Position = UDim2.new(0, 10, 0, 8)
		cTop.BackgroundTransparency = 1
		cTop.Font = Enum.Font.GrenzeGotisch
		cTop.TextScaled = true
		cTop.TextColor3 = Color3.fromRGB(240, 214, 160)
		cTop.Text = "CHOOSE YOUR PATH"
		cTop.Parent = sgCl
		local lines = {}
		for _, c in ipairs(Config.Classes) do
			lines[#lines + 1] = (c.price > 0 and (c.name .. " — " .. c.price) or c.name)
		end
		local cBody = Instance.new("TextLabel")
		cBody.Size = UDim2.new(1, -24, 1, -118)
		cBody.Position = UDim2.new(0, 12, 0, 58)
		cBody.BackgroundTransparency = 1
		cBody.Font = Enum.Font.Merriweather
		cBody.TextScaled = true
		cBody.TextWrapped = true
		cBody.TextYAlignment = Enum.TextYAlignment.Top
		cBody.TextXAlignment = Enum.TextXAlignment.Left
		cBody.TextColor3 = Color3.fromRGB(216, 202, 170)
		cBody.Text = table.concat(lines, "\n")
		cBody.Parent = sgCl
		local cFoot = Instance.new("TextLabel")
		cFoot.Size = UDim2.new(1, -20, 0, 34)
		cFoot.Position = UDim2.new(0, 10, 1, -42)
		cFoot.BackgroundTransparency = 1
		cFoot.Font = Enum.Font.Merriweather
		cFoot.TextScaled = true
		cFoot.TextColor3 = Color3.fromRGB(178, 150, 110)
		cFoot.Text = "sign up at the supplies counter →"
		cFoot.Parent = sgCl
	end
	deco(cyl(L, 0.5, 0.35, at(0, 8.25, -18.5), Color3.fromRGB(40, 50, 44), Enum.Material.Metal, "LecternLampShade"))
	local lecternLamp = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = at(0, 8.0, -18.5), Color = C.warm, Material = Enum.Material.Neon }, L))
	light(lecternLamp, 12, 0.9, C.warm)
	-- pews facing the hall
	for _, px in ipairs({ -6.5, 6.5 }) do
		box(L, Vector3.new(5.5, 0.6, 1.4), at(px, 2.5, -13), Color3.fromRGB(70, 50, 36), Enum.Material.WoodPlanks, "PewBase")
		deco(box(L, Vector3.new(5.5, 0.3, 1.5), at(px, 2.95, -13), daisWood, Enum.Material.WoodPlanks, "PewSeat"))
		deco(box(L, Vector3.new(5.5, 1.3, 0.25), at(px, 3.55, -13.65), daisWood, Enum.Material.WoodPlanks, "PewBack"))
	end
	-- floor lamps at the dais corners
	for _, lx in ipairs({ -10.3, 10.3 }) do
		deco(cyl(L, 4.6, 0.12, at(lx, 4.5, -20.3), Color3.fromRGB(38, 38, 40), Enum.Material.Metal, "DaisLampPost"))
		local dShade = deco(cyl(L, 1.3, 0.85, at(lx, 7.2, -20.3), Color3.fromRGB(230, 200, 150), Enum.Material.Fabric, "DaisLampShade"))
		dShade.Transparency = 0.12
		light(dShade, 24, 1.5, Color3.fromRGB(255, 214, 160))
	end
	-- hanging zone sign over the dais steps
	for _, rx in ipairs({ -4.5, 4.5 }) do
		deco(cyl(L, 6.2, 0.05, at(rx, 19.4, -10.6), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
	end
	local daisSign = box(L, Vector3.new(11, 1.7, 0.22), at(0, 15.4, -10.6), Color3.fromRGB(58, 40, 28), Enum.Material.WoodPlanks, "DaisSign")
	surfaceText(daisSign, Enum.NormalId.Front, "BRIEFING · CHOOSE YOUR PATH", Vector2.new(560, 90), Color3.fromRGB(232, 210, 160))
	surfaceText(daisSign, Enum.NormalId.Back, "BRIEFING · CHOOSE YOUR PATH", Vector2.new(560, 90), Color3.fromRGB(232, 210, 160))

	-- ===== west corridor: the radio room behind a partition with an arched opening =====
	do
		local corrWood = Color3.fromRGB(74, 54, 40)
		box(L, Vector3.new(0.6, 3, 9), at(-22, 2.5, -18.5), panel, Enum.Material.Concrete, "CorrWallLow")
		box(L, Vector3.new(0.6, 4, 9), at(-22, 6, -18.5), wallpaper, Enum.Material.Plaster, "CorrWallUp")
		box(L, Vector3.new(0.6, 3, 6), at(-22, 2.5, -5), panel, Enum.Material.Concrete, "CorrWallLow")
		box(L, Vector3.new(0.6, 4, 6), at(-22, 6, -5), wallpaper, Enum.Material.Plaster, "CorrWallUp")
		box(L, Vector3.new(0.6, 2, 6.4), at(-22, 7, -11), wallpaper, Enum.Material.Plaster, "CorrHeader") -- over the opening z -14..-8
		deco(box(L, Vector3.new(0.95, 0.3, 9.4), at(-22, 8.15, -18.5), corrWood, Enum.Material.WoodPlanks, "CorrCap"))
		deco(box(L, Vector3.new(0.95, 0.3, 6.4), at(-22, 8.15, -5), corrWood, Enum.Material.WoodPlanks, "CorrCap"))
		deco(box(L, Vector3.new(0.95, 0.3, 6.8), at(-22, 8.15, -11), corrWood, Enum.Material.WoodPlanks, "CorrCap"))
		for _, jz in ipairs({ -14, -8 }) do -- arch jambs + lintel trim
			deco(box(L, Vector3.new(0.78, 5, 0.4), at(-22, 3.5, jz), corrWood, Enum.Material.Wood, "ArchJamb"))
		end
		deco(box(L, Vector3.new(0.78, 0.4, 6.8), at(-22, 6.2, -11), corrWood, Enum.Material.Wood, "ArchLintel"))
		deco(box(L, Vector3.new(0.7, 7, 0.7), at(-22, 4.5, -2), corrWood, Enum.Material.WoodPlanks, "CorrPost"))
		-- corridor runner, pendant, wall lamps
		deco(box(L, Vector3.new(4.5, 0.08, 16), at(-29, 1.04, -12.5), Color3.fromRGB(84, 26, 24), Enum.Material.Fabric, "CorrRunner"))
		deco(cyl(L, 9, 0.05, at(-28.5, 18, -12.5), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		deco(cyl(L, 1.4, 1.0, at(-28.5, 13, -12.5), Color3.fromRGB(40, 60, 45), Enum.Material.Metal, "CorrShade"))
		local corrBulb = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = at(-28.5, 12.5, -12.5), Color = C.warm, Material = Enum.Material.Neon }, L))
		light(corrBulb, 30, 1.7, C.warm)
		for _, lz in ipairs({ -17, -6 }) do
			local wl = deco(box(L, Vector3.new(0.35, 0.5, 1.2), at(-22.45, 5.5, lz), Color3.fromRGB(255, 226, 170), Enum.Material.Neon, "CorrLamp"))
			light(wl, 12, 0.9, Color3.fromRGB(255, 220, 160))
		end
		-- quartermaster's sideboard with maps and rations against the west wall
		local sbCf = at(-34.75, 1, -3.5) * CFrame.Angles(0, -math.pi / 2, 0)
		for li, top in ipairs(cabinet(L, sbCf, 3, 4.5, 1.4, 3, Color3.fromRGB(70, 52, 38))) do
			if li == 1 then
				deco(box(L, Vector3.new(2.2, 0.12, 1.0), top * CFrame.new(0, 0.08, 0), C.paper, Enum.Material.SmoothPlastic))
			else
				deco(box(L, Vector3.new(1.4, 0.9, 0.9), top * CFrame.new(0, 0.47, 0), Color3.fromRGB(120, 92, 60), Enum.Material.WoodPlanks))
			end
		end
		-- hanging "RADIO ROOM" sign at the corridor mouth (rods clear the x=-30 beam)
		for _, rx in ipairs({ -28.3, -23.7 }) do
			deco(cyl(L, 5.5, 0.05, at(rx, 19.75, -2.2), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		end
		local corrSign = box(L, Vector3.new(5.6, 1.5, 0.2), at(-26, 16.2, -2.2), Color3.fromRGB(58, 40, 28), Enum.Material.WoodPlanks, "CorrSign")
		surfaceText(corrSign, Enum.NormalId.Front, "RADIO ROOM", Vector2.new(300, 80), Color3.fromRGB(214, 226, 190))
	end

	-- ===== supplies aisle arch between the hall and the quartermaster's stall =====
	do
		local archWood = Color3.fromRGB(80, 58, 42)
		for _, az in ipairs({ -19.6, -9.4 }) do
			box(L, Vector3.new(0.55, 7, 0.55), at(18.5, 4.5, az), archWood, Enum.Material.WoodPlanks, "ArchPost")
			deco(box(L, Vector3.new(0.9, 0.5, 0.9), at(18.5, 1.25, az), Color3.fromRGB(96, 96, 92), Enum.Material.Slate, "ArchFoot"))
			deco(box(L, Vector3.new(0.9, 0.3, 0.9), at(18.5, 8.15, az), archWood, Enum.Material.Wood, "ArchCap"))
			deco(box(L, Vector3.new(0.4, 0.55, 0.9), at(18.5, 7.75, az + (az < -14 and 0.7 or -0.7)), archWood, Enum.Material.Wood, "ArchCorbel"))
		end
		box(L, Vector3.new(0.5, 0.9, 11.2), at(18.5, 8.6, -14.5), archWood, Enum.Material.WoodPlanks, "ArchHeader")
		deco(box(L, Vector3.new(2.6, 0.08, 10), at(22, 1.04, -14.5), Color3.fromRGB(38, 58, 44), Enum.Material.Fabric, "AisleRunner"))
		for _, rz in ipairs({ -16.5, -12.5 }) do
			deco(cyl(L, 0.8, 0.04, at(18.5, 7.85, rz), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
		end
		local aisleSign = box(L, Vector3.new(0.18, 1.4, 5.4), at(18.5, 6.9, -14.5), Color3.fromRGB(60, 40, 28), Enum.Material.Wood, "AisleSign")
		surfaceText(aisleSign, Enum.NormalId.Left, "SUPPLIES · CLASSES", Vector2.new(300, 76), Color3.fromRGB(236, 214, 160))
		surfaceText(aisleSign, Enum.NormalId.Right, "SUPPLIES", Vector2.new(160, 76), Color3.fromRGB(236, 214, 160))
	end

	-- ===== entrance porch: steps, granite columns, canopy, lantern, flag, planters, bench =====
	local porchStone = Color3.fromRGB(128, 126, 118)
	box(L, Vector3.new(16, 0.5, 2.2), at(20, 0.25, 25.9), Color3.fromRGB(112, 110, 104), Enum.Material.Cobblestone, "PorchStep")
	box(L, Vector3.new(16, 0.25, 2.2), at(20, 0.125, 28.1), Color3.fromRGB(112, 110, 104), Enum.Material.Cobblestone, "PorchStep")
	for _, cx in ipairs({ 12.6, 27.4 }) do
		deco(box(L, Vector3.new(1.9, 0.5, 1.9), at(cx, 0.25, 29.9), porchStone, Enum.Material.Granite, "PorchBase"))
		box(L, Vector3.new(1.3, 9.4, 1.3), at(cx, 5.2, 29.9), porchStone, Enum.Material.Granite, "PorchColumn")
		deco(box(L, Vector3.new(1.9, 0.5, 1.9), at(cx, 10.15, 29.9), porchStone, Enum.Material.Granite, "PorchCapital"))
		limb(L, at(cx, 8.9, 24.9).Position, at(cx, 10.0, 29.4).Position, 0.11, C.metal, Enum.Material.Metal)
	end
	box(L, Vector3.new(17.5, 0.5, 5.3), at(20, 10.5, 27.55), Color3.fromRGB(52, 58, 52), Enum.Material.Metal, "PorchCanopy")
	deco(box(L, Vector3.new(17.9, 1.0, 0.28), at(20, 10.35, 30.3), Color3.fromRGB(46, 38, 30), Enum.Material.Wood, "PorchFascia"))
	for _, bx in ipairs({ 14, 20, 26 }) do
		deco(box(L, Vector3.new(0.32, 0.4, 5.3), at(bx, 10.05, 27.55), Color3.fromRGB(74, 54, 40), Enum.Material.WoodPlanks, "PorchBeam"))
	end
	local porchSign = deco(box(L, Vector3.new(14, 1.5, 0.22), at(20, 10.35, 30.6), Color3.fromRGB(46, 34, 26), Enum.Material.WoodPlanks, "PorchSign"))
	surfaceText(porchSign, Enum.NormalId.Front, "BLACK PINE RANGER STATION · No. 7", Vector2.new(760, 84), Color3.fromRGB(238, 216, 166))
	-- hanging lantern under the canopy
	deco(cyl(L, 0.8, 0.05, at(20, 9.45, 27.5), Color3.fromRGB(30, 30, 30), Enum.Material.Metal))
	local porchLantern = deco(box(L, Vector3.new(0.85, 1.0, 0.85), at(20, 8.5, 27.5), Color3.fromRGB(255, 224, 168), Enum.Material.Neon, "PorchLantern"))
	light(porchLantern, 28, 1.8, Color3.fromRGB(255, 216, 158))
	deco(box(L, Vector3.new(1.1, 0.15, 1.1), at(20, 9.05, 27.5), Color3.fromRGB(38, 38, 40), Enum.Material.Metal, "LanternCap"))
	-- station number plaque beside the door
	local numPlaque = deco(box(L, Vector3.new(1.2, 1.6, 0.15), at(15.6, 7.5, 24.62), Color3.fromRGB(40, 52, 44), Enum.Material.Metal, "StationNumber"))
	surfaceText(numPlaque, Enum.NormalId.Front, "7", Vector2.new(70, 90), Color3.fromRGB(226, 232, 210))
	-- flag pole with a three-segment flag (waves in the animation pass below)
	deco(box(L, Vector3.new(1.6, 0.5, 1.6), at(31, 0.25, 29.4), porchStone, Enum.Material.Concrete, "FlagBase"))
	deco(cyl(L, 15, 0.16, at(31, 7.5, 29.4), C.metal, Enum.Material.Metal, "FlagPole"))
	deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = at(31, 15.25, 29.4), Color = Color3.fromRGB(190, 160, 80), Material = Enum.Material.Metal }, L))
	local flagSegs = {}
	for k = 0, 2 do
		flagSegs[k + 1] = deco(box(L, Vector3.new(2.3, 1.05, 0.06), at(32.2 + k * 2.3, 13.9, 29.4),
			({ Color3.fromRGB(38, 62, 46), Color3.fromRGB(58, 84, 60), Color3.fromRGB(38, 62, 46) })[k + 1], Enum.Material.Fabric, "FlagSegment"))
	end
	local flagEmblem = deco(box(L, Vector3.new(0.9, 0.9, 0.08), at(34.5, 13.9, 29.36), Color3.fromRGB(196, 208, 186), Enum.Material.Fabric, "FlagEmblem"))
	-- planters with fireflies flanking the porch, and a bench facing the plaza
	for _, px in ipairs({ 4, 32 }) do
		box(L, Vector3.new(3.2, 1.3, 3.2), at(px, 0.65, 26.8), Color3.fromRGB(80, 58, 42), Enum.Material.WoodPlanks, "PorchPlanter")
		deco(box(L, Vector3.new(3.6, 0.25, 3.6), at(px, 1.35, 26.8), Color3.fromRGB(64, 46, 34), Enum.Material.Wood, "PlanterRim"))
		deco(box(L, Vector3.new(2.8, 0.15, 2.8), at(px, 1.32, 26.8), Color3.fromRGB(48, 38, 28), Enum.Material.Ground, "PlanterSoil"))
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(2.4, 2.4, 2.4), CFrame = at(px, 2.5, 26.8), Color = Color3.fromRGB(46, 70, 42), Material = Enum.Material.LeafyGrass }, L))
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.5, 1.5, 1.5), CFrame = at(px + 0.9, 2.0, 26.2), Color = Color3.fromRGB(56, 80, 46), Material = Enum.Material.LeafyGrass }, L))
		local planterFlyHost = deco(box(L, Vector3.new(6, 4, 6), at(px, 2.8, 26.8), Color3.new(), nil, "PlanterFireflies"))
		planterFlyHost.Transparency = 1
		local pf = Instance.new("ParticleEmitter")
		pf.Rate = 2.5
		pf.Lifetime = NumberRange.new(4, 7)
		pf.Speed = NumberRange.new(0.3, 0.8)
		pf.SpreadAngle = Vector2.new(180, 180)
		pf.Size = NumberSequence.new(0.15)
		pf.LightEmission = 0.8
		pf.Color = ColorSequence.new(Color3.fromRGB(210, 250, 140))
		pf.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.2), NumberSequenceKeypoint.new(0.8, 0.3), NumberSequenceKeypoint.new(1, 1) })
		pf.Parent = planterFlyHost
	end
	box(L, Vector3.new(4.4, 0.3, 1.4), at(8.5, 1.55, 26.5), Color3.fromRGB(96, 70, 48), Enum.Material.WoodPlanks, "PorchBench")
	for _, bl in ipairs({ 6.7, 10.3 }) do
		box(L, Vector3.new(0.3, 1.4, 1.2), at(bl, 0.7, 26.5), Color3.fromRGB(70, 52, 38), Enum.Material.Wood)
	end
	deco(box(L, Vector3.new(4.4, 1.2, 0.24), at(8.5, 2.3, 25.9), Color3.fromRGB(96, 70, 48), Enum.Material.WoodPlanks, "PorchBenchBack"))

	-- ===== the living lobby: embers, dust, fan, pendulum, radio, flag, beacon, keeper =====
	-- stove embers + breathing firelight
	do
		local ember = Instance.new("ParticleEmitter")
		ember.Rate = 5
		ember.Lifetime = NumberRange.new(0.6, 1.4)
		ember.Speed = NumberRange.new(0.3, 1.0)
		ember.SpreadAngle = Vector2.new(180, 180)
		ember.Size = NumberSequence.new(0.16)
		ember.LightEmission = 0.6
		ember.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 170, 60)), ColorSequenceKeypoint.new(1, Color3.fromRGB(160, 40, 20)) })
		ember.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		ember.Parent = glow
		task.spawn(function()
			local t0 = os.clock()
			while glow.Parent do
				local t = os.clock() - t0
				stoveLight.Brightness = 1.15 + 0.3 * math.sin(t * 7.3) + 0.18 * math.sin(t * 13.7)
				task.wait(0.1)
			end
		end)
	end
	-- dust motes drifting in the lamplight (subtle, no light shafts, no masks)
	for _, dh in ipairs({
		{ Vector3.new(0, 7.5, -21), Vector3.new(56, 10, 2.6), 4 }, -- north window strip
		{ Vector3.new(-14, 7, 12), Vector3.new(14, 7, 8), 3 },     -- lounge
		{ Vector3.new(-29, 6, -12), Vector3.new(6, 9, 16), 3 },    -- radio corridor
	}) do
		local host = deco(box(L, dh[2], CFrame.new(dh[1]), Color3.new(), nil, "DustMotes"))
		host.Transparency = 1
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = dh[3]
		pe.Lifetime = NumberRange.new(6, 10)
		pe.Speed = NumberRange.new(0.12, 0.35)
		pe.SpreadAngle = Vector2.new(180, 180)
		pe.Size = NumberSequence.new(0.09)
		pe.LightEmission = 0.25
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 244, 220))
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.72), NumberSequenceKeypoint.new(0.8, 0.8), NumberSequenceKeypoint.new(1, 1) })
		pe.Parent = host
	end
	-- ceiling fan over the lounge (offset to x=-13 so the blade sweep clears the x=-18 beam)
	do
		local fanHub = CFrame.new(at(-13, 20.35, 14).Position)
		deco(cyl(L, 1.9, 0.09, at(-13, 21.55, 14), Color3.fromRGB(38, 38, 40), Enum.Material.Metal, "FanRod"))
		local fanHubPart = deco(cyl(L, 0.5, 0.45, at(-13, 20.45, 14), Color3.fromRGB(52, 44, 38), Enum.Material.Metal, "FanHub"))
		local fanLight = Instance.new("PointLight")
		fanLight.Range = 16
		fanLight.Brightness = 0.9
		fanLight.Color = Color3.fromRGB(255, 236, 200)
		fanLight.Shadows = false
		fanLight.Parent = fanHubPart
		local blades = {}
		for k = 0, 3 do
			blades[k + 1] = deco(box(L, Vector3.new(3.1, 0.09, 0.75), fanHub, Color3.fromRGB(84, 62, 44), Enum.Material.WoodPlanks, "FanBlade"))
		end
		task.spawn(function()
			local ang = 0
			while blades[1].Parent do
				ang += 0.12
				for k = 0, 3 do
					blades[k + 1].CFrame = fanHub * CFrame.Angles(0, ang + k * math.pi / 2, 0) * CFrame.new(1.85, 0, 0) * CFrame.Angles(0.14, 0, 0)
				end
				task.wait(0.05)
			end
		end)
	end
	-- wall clock pendulum (clock face stays; the bob swings under it)
	do
		local pivot = CFrame.new(at(-2, 11.5, 22.12).Position)
		local rod = deco(box(L, Vector3.new(0.09, 2.3, 0.05), pivot, Color3.fromRGB(60, 44, 30), Enum.Material.Wood, "PendulumRod"))
		local bob = deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 0.7, 0.7), CFrame = pivot, Color = Color3.fromRGB(178, 142, 66), Material = Enum.Material.Metal, Name = "PendulumBob" }, L))
		task.spawn(function()
			local t0 = os.clock()
			while rod.Parent do
				local th = 0.2 * math.sin((os.clock() - t0) * 2.4)
				rod.CFrame = pivot * CFrame.Angles(0, 0, th) * CFrame.new(0, -1.15, 0)
				bob.CFrame = pivot * CFrame.Angles(0, 0, th) * CFrame.new(0, -2.45, 0)
				task.wait(0.04)
			end
		end)
	end
	-- radio desk: dial glow breathes, status LEDs chase
	do
		local leds = {}
		for i = 0, 2 do
			leds[i + 1] = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.16, 0.16, 0.16), CFrame = at(-30 + i * 0.6, 4.95, -19.44), Color = ({ Color3.fromRGB(90, 250, 120), Color3.fromRGB(250, 200, 80), Color3.fromRGB(250, 90, 70) })[i + 1], Material = Enum.Material.Neon, Transparency = 0.7 }, L))
		end
		task.spawn(function()
			local t0 = os.clock()
			local idx = 0
			while dial.Parent do
				local t = os.clock() - t0
				dial.Transparency = 0.24 + 0.14 * math.sin(t * 5.1)
				idx = (idx + 1) % 3
				for i = 0, 2 do
					leds[i + 1].Transparency = i == idx and 0 or 0.75
				end
				task.wait(0.4)
			end
		end)
	end
	-- flag waves in the night wind (emblem rides the middle segment)
	task.spawn(function()
		local anchor = CFrame.new(at(31, 14.15, 29.4).Position)
		local t0 = os.clock()
		while flagSegs[1].Parent do
			local t = os.clock() - t0
			for k = 0, 2 do
				local wave = math.sin(t * 1.7 + k * 0.9) * 0.16
				flagSegs[k + 1].CFrame = anchor * CFrame.Angles(0, wave, 0) * CFrame.new(1.2 + k * 2.3 + math.sin(t * 2.3 + k) * 0.12, -0.25, 0)
			end
			local wave1 = math.sin(t * 1.7 + 0.9) * 0.16
			flagEmblem.CFrame = anchor * CFrame.Angles(0, wave1, 0) * CFrame.new(1.2 + 2.3 + math.sin(t * 2.3 + 1) * 0.12, -0.25, -0.06)
			task.wait(0.06)
		end
	end)
	-- mast beacon: slow red double-blink
	task.spawn(function()
		while mastBeacon.Parent do
			mastBeacon.Transparency = 0
			task.wait(0.16)
			mastBeacon.Transparency = 0.88
			task.wait(1.5)
			mastBeacon.Transparency = 0
			task.wait(0.16)
			mastBeacon.Transparency = 0.9
			task.wait(1.6)
		end
	end)
	-- the quartermaster is alive: head breathes and turns slowly
	do
		local headPart = keeper:FindFirstChild("Head")
		if headPart then
			local hb = headPart.Position
			task.spawn(function()
				local t0 = os.clock()
				while headPart.Parent do
					local t = os.clock() - t0
					headPart.CFrame = CFrame.new(hb + Vector3.new(0.03 * math.sin(t * 0.8), 0.05 * math.sin(t * 1.7), 0)) * CFrame.Angles(0, 0.14 * math.sin(t * 0.5), 0)
					task.wait(0.08)
				end
			end)
		end
	end

	return {
		model = L,
		spawnCF = CFrame.lookAt(spawnPos + Vector3.new(0, 3, 0), spawnPos + Vector3.new(0, 3, 30)),
		decorations = { Deco_Owl = owl, Deco_Radio = radio, Deco_Lights = lights },
		windowSpot = windowSpot,
		keeper = keeper,
	}
end

-- ===================== park =====================
-- ===================== трава =====================
-- v0.8: кустики травы — по две скрещенные тонкие пластины, случайный наклон,
-- поворот и оттенок. Расставляются вдоль обочин троп, редко по открытым лугам
-- парка и вокруг станции. Исключения: болото, площадь перед дверью, само здание
-- станции, коридор дороги и поляны у ключевых локаций. Кустики ничего не
-- блокируют: CanCollide/CanQuery/CanTouch выключены, тени нет — безопасно
-- для рейкастов, промптов и мобильной производительности.
local GRASS_TONES = {
	Color3.fromRGB(56, 90, 46),
	Color3.fromRGB(70, 104, 52),
	Color3.fromRGB(84, 116, 58),
	Color3.fromRGB(62, 86, 44),
}
local GRASS_SKIP_CIRCLES = {
	{ x = -185, z = -120, r = 105 }, -- болото
	{ x = -150, z = 170, r = 20 },   -- лагерь
	{ x = 210, z = -130, r = 20 },   -- вышка
	{ x = -332, z = 48, r = 20 },    -- деревня
	{ x = -320, z = -245, r = 18 },  -- пещера
	{ x = 96, z = 78, r = 12 },      -- генератор
}
-- минимальное расстояние от точки до ломаной (для коридора дороги)
local function distToPolyline(x, z, pts)
	local best = math.huge
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local dx, dz = b.X - a.X, b.Z - a.Z
		local len2 = dx * dx + dz * dz
		local t = 0
		if len2 > 0 then
			t = math.clamp(((x - a.X) * dx + (z - a.Z) * dz) / len2, 0, 1)
		end
		local px, pz = a.X + dx * t, a.Z + dz * t
		local d = math.sqrt((x - px) * (x - px) + (z - pz) * (z - pz))
		if d < best then
			best = d
		end
	end
	return best
end
local function grassBlocked(x, z)
	for _, c in ipairs(GRASS_SKIP_CIRCLES) do
		local dx, dz = x - c.x, z - c.z
		if dx * dx + dz * dz < c.r * c.r then
			return true
		end
	end
	-- асфальтовая дорога (весь коридор + отход)
	if distToPolyline(x, z, Config.Trails.road) < 8.5 then
		return true
	end
	-- ночная площадь перед дверью станции
	if x > -135 and x < 135 and z > 1400 and z < 1610 then
		return true
	end
	-- само здание станции
	if x > -42 and x < 42 and z > 1371 and z < 1429 then
		return true
	end
	return false
end
local function scatterGrass(parent)
	local g = folder("Grass", parent)
	local count = 0
	local function tuft(x, z, scale)
		if grassBlocked(x, z) then
			return
		end
		count += 1
		local y = groundY(x, z)
		local tone = GRASS_TONES[rng:NextInteger(1, #GRASS_TONES)]
		for _, cross in ipairs({ 0, math.rad(90) }) do
			local h = rng:NextNumber(1.1, 2.0) * scale
			local w = rng:NextNumber(0.9, 1.5) * scale
			local lean = rng:NextNumber(-0.14, 0.14)
			deco(part({
				Name = "GrassTuft",
				Size = Vector3.new(w, h, 0.12),
				CFrame = CFrame.new(x, y + h / 2 - 0.12, z)
					* CFrame.Angles(lean, rng:NextNumber(0, math.pi * 2) + cross, lean * 0.6),
				Color = tone,
				Material = M_LEAF,
			}, g))
		end
	end
	-- 1) обочины троп: кустик с вероятностью 55% на каждой 10-студовой точке,
	--    смещение от края тропы 1.5-6 studs в обе стороны
	local T = Config.Trails
	for _, entry in ipairs({ { T.road, 12 }, { T.toCamp, 7 }, { T.toTower, 7 }, { T.toSwamp, 7 },
		{ T.detour, 7 }, { T.toCave, 7 }, { T.caveDetour, 7 }, { T.oldRoad, 7 }, { T.toVillage, 7 } }) do
		local pts, w = entry[1], entry[2]
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local dist = flat.Magnitude
			if dist > 0.01 then
				local dir = flat / dist
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local steps = math.max(math.floor(dist / 10), 1)
				for s = 0, steps do
					if rng:NextNumber() < 0.55 then
						local p = a:Lerp(b, s / steps)
						for _, sgn in ipairs({ -1, 1 }) do
							if rng:NextNumber() < 0.5 then
								local off = w / 2 + 1.5 + rng:NextNumber(0, 4.5)
								tuft(p.X + side.X * off * sgn, p.Z + side.Z * off * sgn, rng:NextNumber(0.8, 1.2))
							end
						end
					end
				end
			end
		end
	end
	-- 2) редкий равномерный посев по открытым лугам
	local function field(x0, x1, z0, z1, step, chance)
		for x = x0, x1, step do
			for z = z0, z1, step do
				if rng:NextNumber() < chance then
					tuft(x + rng:NextNumber(-step / 2, step / 2), z + rng:NextNumber(-step / 2, step / 2), rng:NextNumber(0.75, 1.25))
				end
			end
		end
	end
	field(-430, 430, -430, 292, 34, 0.4)    -- луга внутри забора
	field(-55, 55, 306, 438, 30, 0.3)       -- у обочин за воротами
	field(-150, 210, 1252, 1528, 30, 0.4)   -- луг вокруг станции (площадь и здание исключены)
	return count
end

function MapBuilder.build()
	setupLighting()
	-- v0.9.7: StreamingEnabled is a place-level property (default.project.json sets it on
	-- Workspace). Writing it from a server script fails with "current thread cannot write",
	-- so the code never touches it anymore — enable it in Workspace properties instead.
	local root = folder("Map", workspace)
	local map = { root = root, spots = {}, containers = {}, zones = {}, prompts = {} }

	map.lobby = buildLobby(root)

	-- ground
	safeFill(CFrame.new(0, -6, 0), Vector3.new(900, 12, 900), Enum.Material.Grass)
	safeFill(CFrame.new(0, -6, 380), Vector3.new(120, 12, 120), Enum.Material.Grass)

	-- swamp: mud bed + shallow water
	local swampCF = CFrame.new(-185, 0, -120)
	safeFill(swampCF * CFrame.new(0, -6, 0), Vector3.new(172, 4, 152), Enum.Material.Mud)
	safeFill(swampCF * CFrame.new(0, -2, 0), Vector3.new(168, 4, 148), Enum.Material.Water)
	table.insert(map.zones, { name = "swamp", pos = swampCF.Position, radius = 90, fog = true })

	-- trails
	local T_ = Config.Trails -- shared with the minimap
	local road, toCamp, toTower, toSwamp = T_.road, T_.toCamp, T_.toTower, T_.toSwamp
	local detour, toCave, caveDetour, oldRoad = T_.detour, T_.toCave, T_.caveDetour, T_.oldRoad -- detour is unlit
	local allTrails = {}
	for _, t in ipairs({ road, toCamp, toTower, toSwamp, detour, toCave, caveDetour, oldRoad, T_.toVillage }) do
		paintPath(t, t == road and 12 or 7, t == road and Enum.Material.Asphalt or Enum.Material.Ground)
		for i = 1, #t - 1 do
			local a, b = t[i], t[i + 1]
			local n = math.floor((b - a).Magnitude / 8)
			for s = 0, n do
				table.insert(allTrails, a:Lerp(b, s / math.max(n, 1)))
			end
		end
	end
	map.trails = allTrails

	-- ===== Entrance: fence, sliding gate, guard booth, winch, patrol car =====
	local E = model("Entrance", root)
	-- v0.6: an old barbed-wire park fence (posts, rails, wires) instead of see-through metal walls.
	-- An invisible collider keeps the boundary solid.
	local fence = folder("Fence", E)
	local postC, wireC = Color3.fromRGB(78, 70, 60), Color3.fromRGB(70, 70, 72)
	for _, side in ipairs({ { -440, -10.5 }, { 10.5, 440 } }) do
		local x0, x1 = side[1], side[2]
		local len = x1 - x0
		local col = box(fence, Vector3.new(len, 12, 1), CFrame.new((x0 + x1) / 2, 6, 300), Color3.new(), nil, "FenceCollider")
		col.Transparency = 1
		col.CastShadow = false
		for k = 0, math.floor(len / 8) do
			local x = x0 + k * 8
			local lean = rng:NextNumber(-0.05, 0.05)
			box(fence, Vector3.new(0.5, 8.5, 0.5), CFrame.new(x, 4.1, 300) * CFrame.Angles(0, 0, lean), postC, Enum.Material.Wood, "FencePost")
			deco(box(fence, Vector3.new(0.12, 1.6, 0.12), CFrame.new(x, 9, 300.25) * CFrame.Angles(-0.6, 0, 0), wireC, Enum.Material.Metal)) -- outrigger
		end
		for _, wy in ipairs({ 1.6, 3.6, 5.6, 7.6, 9.4 }) do
			deco(box(fence, Vector3.new(len, 0.08, 0.08), CFrame.new((x0 + x1) / 2, wy, wy > 9 and 300.7 or 300), wireC, Enum.Material.Metal, "Wire"))
		end
		for k = 0, math.floor(len / 40) do -- weathered warning plates every 40 studs
			local plate = deco(box(fence, Vector3.new(2.2, 1.4, 0.08), CFrame.new(x0 + 4 + k * 40, 4.6, 299.7) * CFrame.Angles(0, 0, rng:NextNumber(-0.08, 0.08)), Color3.fromRGB(170, 140, 60), Enum.Material.CorrodedMetal))
			surfaceText(plate, Enum.NormalId.Front, "KEEP OUT\nPARK BOUNDARY", Vector2.new(200, 120), Color3.fromRGB(40, 20, 10))
		end
	end
	for _, x in ipairs({ -10.5, 10.5 }) do
		box(E, Vector3.new(1.2, 12, 1.2), CFrame.new(x, 6, 300), C.metal, Enum.Material.Metal, "GatePost")
		deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), CFrame = CFrame.new(x, 12.4, 300), Color = C.metal, Material = Enum.Material.Metal }, E))
	end
	-- the sliding gate: an invisible solid core + a frame with vertical bars, moved together as a model
	local gateModel = model("Gate", E)
	local gate = box(gateModel, Vector3.new(20, 10, 0.8), CFrame.new(0, 5, 300), Color3.new(), nil, "GateCore")
	gate.Transparency = 1
	local gateC = Color3.fromRGB(46, 62, 50)
	for _, gy in ipairs({ 0.6, 5, 9.6 }) do
		box(gateModel, Vector3.new(20, 0.6, 0.6), CFrame.new(0, gy, 300), gateC, Enum.Material.Metal, "GateRail")
	end
	for gx = -9.5, 9.5, 1.25 do
		box(gateModel, Vector3.new(0.22, 9.4, 0.22), CFrame.new(gx, 5.1, 300), gateC, Enum.Material.Metal, "GateBar")
	end
	for _, d in ipairs({ -1, 1 }) do -- diagonal braces
		deco(box(gateModel, Vector3.new(0.3, 10.6, 0.3), CFrame.new(d * 5, 5, 300.3) * CFrame.Angles(0, 0, d * 0.75), gateC, Enum.Material.Metal))
	end
	local gatePlate = deco(box(gateModel, Vector3.new(5, 1.6, 0.1), CFrame.new(0, 7.2, 299.55), Color3.fromRGB(170, 40, 30), Enum.Material.Metal))
	surfaceText(gatePlate, Enum.NormalId.Front, "CLOSED AT NIGHT", Vector2.new(300, 90), Color3.fromRGB(240, 230, 210))
	gateModel.PrimaryPart = gate
	map.gate = gate
	map.gateModel = gateModel
	map.gateClosedCF = gate.CFrame
	map.gateOpenCF = gate.CFrame * CFrame.new(-20, 0, 0)
	local gateSign = box(E, Vector3.new(10, 2, 0.2), CFrame.new(0, 11, 299.4), C.paper)
	surfaceText(gateSign, Enum.NormalId.Back, "BLACK PINE PARK · ENTRANCE", Vector2.new(400, 80))
	local booth = model("GuardBooth", E)
	local BO = Vector3.new(22, 0, 290)
	box(booth, Vector3.new(8, 0.5, 8), CFrame.new(BO + Vector3.new(0, 0.25, 0)), C.concrete, Enum.Material.Concrete)
	box(booth, Vector3.new(8, 8, 0.4), CFrame.new(BO + Vector3.new(0, 4, 4)), C.wood, Enum.Material.WoodPlanks)
	box(booth, Vector3.new(0.4, 8, 8), CFrame.new(BO + Vector3.new(4, 4, 0)), C.wood, Enum.Material.WoodPlanks)
	box(booth, Vector3.new(0.4, 3, 8), CFrame.new(BO + Vector3.new(-4, 1.5, 0)), C.wood, Enum.Material.WoodPlanks)
	box(booth, Vector3.new(8, 3, 0.4), CFrame.new(BO + Vector3.new(0, 1.5, -4)), C.wood, Enum.Material.WoodPlanks)
	box(booth, Vector3.new(9, 0.4, 9), CFrame.new(BO + Vector3.new(0, 8.2, 0)), C.roof, Enum.Material.CorrodedMetal)
	gableRoof(booth, CFrame.new(BO + Vector3.new(0, 8.4, 0)), 10, 10, 2.6, Color3.fromRGB(70, 54, 46))
	windowDeco(booth, CFrame.new(BO + Vector3.new(4.25, 5, 0)) * CFrame.Angles(0, -math.pi / 2, 0), 3, 2.4, false)
	local boothLamp = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = CFrame.new(BO + Vector3.new(0, 7.4, 0)), Color = Color3.fromRGB(60, 60, 60), Material = Enum.Material.Glass }, booth))
	map.boothLight = light(boothLamp, 18, 1.2, C.warm)
	map.boothLight.Enabled = false
	map.boothLamp = boothLamp
	local gatePanel = box(booth, Vector3.new(1.2, 1.8, 0.4), CFrame.new(BO + Vector3.new(-3.6, 4.5, -3.6)), C.metal, Enum.Material.Metal, "GatePanel")
	map.prompts.gatePanel = prompt(gatePanel, "gatePanel", "", "Open the gate", "Gate motor", "gate")
	local winch = model("Winch", E)
	local winchBase = box(winch, Vector3.new(3, 2, 3), CFrame.new(-14, 1, 292), C.metal, Enum.Material.Metal, "Base")
	cyl(winch, 3, 0.9, CFrame.new(-14, 2.8, 292) * CFrame.Angles(0, math.pi / 2, 0), C.rust, Enum.Material.CorrodedMetal)
	map.prompts.winch = prompt(winchBase, "winch", "", "Hold the winch", "Manual gate", "winch")
	map.winchCF = CFrame.new(-14, 3, 289)
	-- patrol car outside the gate
	local car = model("PatrolCar", E)
	local carBody = box(car, Vector3.new(7, 3, 14), CFrame.new(0, 2.3, 330), Color3.fromRGB(210, 210, 205), Enum.Material.SmoothPlastic, "Body")
	box(car, Vector3.new(6.6, 2.4, 7), CFrame.new(0, 5, 331), Color3.fromRGB(60, 70, 80), Enum.Material.Glass, "Cabin").Transparency = 0.55
	box(car, Vector3.new(7.1, 0.8, 3), CFrame.new(0, 3.4, 325), Color3.fromRGB(40, 90, 60), Enum.Material.SmoothPlastic)
	for _, wx in ipairs({ -3.4, 3.4 }) do
		for _, wz in ipairs({ 325, 335 }) do
			-- v0.9.5: real wheels — cyl() builds an upright disc, so cancel its inner
			-- 90° tilt to get a horizontal axle along X; named for the drive-off spin
			local wl = cyl(car, 1, 1.4, CFrame.new(wx, 1.4, wz) * CFrame.Angles(0, 0, -math.pi / 2), Color3.fromRGB(25, 25, 25), Enum.Material.Rubber)
			wl.Name = "Wheel"
		end
	end
	local beacon = deco(box(car, Vector3.new(3, 0.6, 1), CFrame.new(0, 6.5, 331), Color3.fromRGB(60, 80, 200), Enum.Material.Neon, "Beacon"))
	beacon.Transparency = 0.5
	for _, hx in ipairs({ -2.5, 2.5 }) do
		local hl = deco(box(car, Vector3.new(1.2, 0.8, 0.2), CFrame.new(hx, 3, 337.1), Color3.fromRGB(255, 250, 220), Enum.Material.Neon))
		local sl = light(hl, 60, 2, Color3.fromRGB(255, 245, 220), "SpotLight")
		sl.Face = Enum.NormalId.Back
		sl.Angle = 50
		sl.Enabled = false
	end
	car.PrimaryPart = carBody
	for _, d in ipairs(car:GetDescendants()) do
		if d:IsA("BasePart") and d ~= carBody then
			local w = Instance.new("WeldConstraint")
			w.Part0 = carBody
			w.Part1 = d
			w.Parent = d
			d.Anchored = false
		end
	end
	-- v0.6: the car sat in the road; lift it onto the surface
	local LIFT = 0.9
	car:PivotTo(car:GetPivot() + Vector3.new(0, LIFT, 0))
	map.car = car
	map.carStartCF = carBody.CFrame
	-- v0.9.8: seats sit 0.4 studs lower so a rider's whole body stays INSIDE the
	-- glass cabin (feet within the body volume, head under the roof line) — no
	-- head poking through the glass, no legs dangling under the car
	map.carSeats = { Vector3.new(-1.6, 3.8 + LIFT, 329), Vector3.new(1.6, 3.8 + LIFT, 329), Vector3.new(-1.6, 3.8 + LIFT, 333), Vector3.new(1.6, 3.8 + LIFT, 333), Vector3.new(-1.6, 3.8 + LIFT, 326), Vector3.new(1.6, 3.8 + LIFT, 326) }
	-- v0.9.7.3: the prompt is visible from match start. Before the tower signal the
	-- car is cold: pressing it explains how to call the car instead of showing
	-- nothing at all. towerSignal flips HoldKey/ActionText to the 1.5 s "Get in".
	map.prompts.car = prompt(carBody, "car", "", "The car is cold", "Evacuation", "")
	map.prompts.car.MaxActivationDistance = 12
	map.prompts.car.Enabled = true
	map.carEngine = Audio.make("BB_CarEngine", carBody, { Looped = true, RollOffMaxDistance = 200 })
	map.gateSound = Audio.make("BB_GateMotor", gate, { RollOffMaxDistance = 120 })
	map.startCF = CFrame.new(0, 4, 268) * CFrame.Angles(0, 0, 0)
	map.zones[#map.zones + 1] = { name = "entrance", pos = Vector3.new(0, 0, 300), radius = 45 }

	-- ===== Ranger station =====
	local S = model("RangerStation", root)
	local SO = Vector3.new(60, 0, 60)
	local function sat(x, y, z)
		return CFrame.new(SO + Vector3.new(x, y, z))
	end
	box(S, Vector3.new(48, 1, 30), sat(0, 0.5, 0), C.plank, Enum.Material.WoodPlanks, "Floor")
	box(S, Vector3.new(50, 0.6, 32), sat(0, 11.3, 0), C.roof, Enum.Material.CorrodedMetal, "Roof")
	-- outer walls with a front door gap (south) and windows
	box(S, Vector3.new(48, 10, 0.6), sat(0, 6, -15), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(21, 10, 0.6), sat(-13.5, 6, 15), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(21, 10, 0.6), sat(13.5, 6, 15), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(6, 3, 0.6), sat(0, 9.5, 15), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(0.6, 10, 30), sat(-24, 6, 0), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(0.6, 10, 30), sat(24, 6, 0), C.wood, Enum.Material.WoodPlanks)
	-- inner walls: archive (west, dark, door gap) and kitchen (east)
	box(S, Vector3.new(0.6, 10, 20), sat(-10, 6, -5), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(0.6, 10, 6), sat(-10, 6, 12), C.wood, Enum.Material.WoodPlanks)
	box(S, Vector3.new(0.6, 10, 18), sat(12, 6, -6), C.wood, Enum.Material.WoodPlanks)
	local archiveDoorWarn = deco(box(S, Vector3.new(1, 1, 1), sat(-10, 3, 7), Color3.new(), nil, "DarkWarning"))
	archiveDoorWarn.Transparency = 1
	archiveDoorWarn:SetAttribute("Radius", 12)
	archiveDoorWarn:SetAttribute("Text", "Cold air drifts out of the archive. There are no lights in there.")
	-- hall lamp (powered by generator)
	local hallBulb = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), CFrame = sat(2, 10, 0), Color = Color3.fromRGB(80, 80, 70), Material = Enum.Material.Glass }, S))
	map.stationLight = light(hallBulb, 34, 1.3, C.warm)
	map.stationLight.Enabled = false
	map.stationBulb = hallBulb
	-- map board with markers (random event: a marker vanishes)
	local board = box(S, Vector3.new(12, 7, 0.4), sat(0, 6, -14.5), C.paper, Enum.Material.SmoothPlastic, "StationMap")
	surfaceText(board, Enum.NormalId.Front, "PATROL MAP\ntower — north-east · swamp — north-west\nbunker — north, past the clearing · camp — west", Vector2.new(520, 300))
	map.mapMarkers = {}
	for i, off in ipairs({ Vector3.new(3, 1.5, 0), Vector3.new(-3, 2, 0), Vector3.new(0, -1.8, 0) }) do
		local mk = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6), CFrame = sat(0, 6, -14.2) * CFrame.new(off), Color = C.red, Material = Enum.Material.Neon }, S))
		map.mapMarkers[i] = mk
	end
	-- kitchen
	box(S, Vector3.new(8, 3.5, 3), sat(18, 2.75, -12), Color3.fromRGB(150, 150, 140), Enum.Material.SmoothPlastic, "KitchenCounter")
	-- table in hall
	box(S, Vector3.new(8, 0.4, 4), sat(2, 3.6, 4), C.woodDark, Enum.Material.Wood, "HallTable")
	map.respawnCF = sat(4, 4, 8)
	-- v0.7: a real cabin outside: pitched shingle roof, windows with shutters, porch, chimney, stone base
	gableRoof(S, sat(0, 11.6, 0), 52, 35, 7, Color3.fromRGB(66, 50, 44))
	for _, wx in ipairs({ -17, -3, 8, 18 }) do
		windowDeco(S, sat(wx, 6.5, -15.35), 3.6, 3.4, false)
	end
	for _, wx in ipairs({ -15, 15 }) do
		windowDeco(S, sat(wx, 6.5, 15.35) * CFrame.Angles(0, math.pi, 0), 3.6, 3.4, false)
	end
	for _, side in ipairs({ -1, 1 }) do
		for _, wz in ipairs({ -6, 6 }) do
			windowDeco(S, sat(side * 24.35, 6.5, wz) * CFrame.Angles(0, side * -math.pi / 2, 0), 3.2, 3.4, false)
		end
	end
	-- log-cabin corner posts and a stone skirting around the base
	for _, cx in ipairs({ -24.4, 24.4 }) do
		for _, cz in ipairs({ -15.4, 15.4 }) do
			box(S, Vector3.new(1, 11, 1), sat(cx, 5.5, cz), Color3.fromRGB(58, 42, 32), Enum.Material.Wood, "CornerPost")
		end
	end
	for _, sk in ipairs({ { Vector3.new(49.6, 1.2, 0.5), Vector3.new(0, 0.6, -15.6) }, { Vector3.new(49.6, 1.2, 0.5), Vector3.new(0, 0.6, 15.6) }, { Vector3.new(0.5, 1.2, 31.2), Vector3.new(-24.6, 0.6, 0) }, { Vector3.new(0.5, 1.2, 31.2), Vector3.new(24.6, 0.6, 0) } }) do
		deco(box(S, sk[1], sat(sk[2].X, sk[2].Y, sk[2].Z), Color3.fromRGB(92, 92, 90), Enum.Material.Cobblestone, "Skirting"))
	end
	-- porch at the front door: deck, steps, posts, rail, a small roof and an old lamp
	box(S, Vector3.new(12, 0.6, 6), sat(0, 0.7, 18.5), C.plank, Enum.Material.WoodPlanks, "Porch")
	box(S, Vector3.new(6, 0.3, 1.4), sat(0, 0.25, 22.2), C.plank, Enum.Material.WoodPlanks, "Step")
	for _, px in ipairs({ -5.6, 5.6 }) do
		box(S, Vector3.new(0.5, 7.4, 0.5), sat(px, 4.7, 21.2), Color3.fromRGB(58, 42, 32), Enum.Material.Wood, "PorchPost")
		deco(box(S, Vector3.new(0.3, 0.3, 5.6), sat(px, 3.2, 18.5), Color3.fromRGB(58, 42, 32), Enum.Material.Wood))
	end
	local porchRoof = box(S, Vector3.new(13, 0.4, 7), sat(0, 8.6, 18.6) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(66, 50, 44), M_ROOF, "PorchRoof")
	porchRoof.CastShadow = true
	local porchLamp = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = sat(3.6, 8.3, 15.9), Color = Color3.fromRGB(255, 190, 110), Material = Enum.Material.Neon }, S))
	light(porchLamp, 18, 0.9, Color3.fromRGB(255, 180, 100))
	-- stone chimney through the roof
	box(S, Vector3.new(2.6, 9, 2.6), sat(16, 15, -9), Color3.fromRGB(96, 94, 92), Enum.Material.Cobblestone, "Chimney")
	deco(box(S, Vector3.new(3.2, 0.5, 3.2), sat(16, 19.7, -9), Color3.fromRGB(70, 70, 70), Enum.Material.Concrete))
	map.zones[#map.zones + 1] = { name = "station", pos = SO, radius = 30, safe = true }
	-- generator shed
	local G = model("Generator", root)
	local GO = SO + Vector3.new(36, 0, 18)
	box(G, Vector3.new(10, 0.5, 8), CFrame.new(GO + Vector3.new(0, 0.25, 0)), C.concrete, Enum.Material.Concrete)
	box(G, Vector3.new(11, 0.4, 9), CFrame.new(GO + Vector3.new(0, 7, 0)), C.roof, Enum.Material.CorrodedMetal)
	gableRoof(G, CFrame.new(GO + Vector3.new(0, 7.2, 0)), 12, 10, 2.6, Color3.fromRGB(80, 60, 50))
	for _, x in ipairs({ -5, 5 }) do
		box(G, Vector3.new(0.5, 7, 0.5), CFrame.new(GO + Vector3.new(x, 3.5, -4)), C.woodDark, Enum.Material.Wood)
		box(G, Vector3.new(0.5, 7, 0.5), CFrame.new(GO + Vector3.new(x, 3.5, 4)), C.woodDark, Enum.Material.Wood)
	end
	local gen = box(G, Vector3.new(5, 3.5, 3), CFrame.new(GO + Vector3.new(0, 2.25, 0)), Color3.fromRGB(150, 60, 40), Enum.Material.Metal, "GeneratorBody")
	map.prompts.generator = prompt(gen, "generator", "", "Refuel the generator", "Needs a fuel can", "refuel")
	map.generatorHum = Audio.make("BB_Generator", gen, { Looped = true, RollOffMaxDistance = 140 })
	map.generatorStart = Audio.make("BB_GeneratorStart", gen, { RollOffMaxDistance = 200 })

	-- ===== Expedition camp =====
	local K = model("Camp", root)
	local KO = Vector3.new(-150, 0, 170)
	for i, a in ipairs({ 0.3, 2.2, 4.1 }) do
		local p = KO + Vector3.new(math.cos(a) * 12, 0, math.sin(a) * 12)
		local t = model("Tent" .. i, K)
		local cf = CFrame.lookAt(p, KO) * CFrame.new(0, 2.4, 0)
		local w1 = part({ Shape = Enum.PartType.Wedge, Size = Vector3.new(6, 4.8, 3.2), CFrame = cf * CFrame.new(0, 0, -1.6), Color = C.tent, Material = Enum.Material.Fabric }, t)
		local w2 = part({ Shape = Enum.PartType.Wedge, Size = Vector3.new(6, 4.8, 3.2), CFrame = cf * CFrame.new(0, 0, 1.6) * CFrame.Angles(0, math.pi, 0), Color = C.tent, Material = Enum.Material.Fabric }, t)
		w1.Reflectance = 0.05
		w2.Reflectance = 0.05
	end
	local fire = box(K, Vector3.new(3, 0.6, 3), CFrame.new(KO + Vector3.new(0, 0.3, 0)), Color3.fromRGB(40, 30, 25), Enum.Material.Slate, "Campfire")
	local ember = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 0.6, 1.6), CFrame = CFrame.new(KO + Vector3.new(0, 0.8, 0)), Color = Color3.fromRGB(255, 110, 40), Material = Enum.Material.Neon }, K))
	map.campfireLight = light(ember, 18, 0.8, Color3.fromRGB(255, 130, 60))
	map.campfire = ember
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Rate = 3
	smoke.Lifetime = NumberRange.new(4, 6)
	smoke.Speed = NumberRange.new(2, 3)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 90, 90))
	smoke.Parent = fire
	map.zones[#map.zones + 1] = { name = "camp", pos = KO, radius = 30 }

	-- ===== Fire tower =====
	local T = model("FireTower", root)
	local TO = Vector3.new(210, 0, -130)
	local cabY = 40
	for _, x in ipairs({ -5, 5 }) do
		for _, z in ipairs({ -5, 5 }) do
			box(T, Vector3.new(1, cabY, 1), CFrame.new(TO + Vector3.new(x, cabY / 2, z)), C.woodDark, Enum.Material.Wood)
		end
	end
	for y = 8, cabY - 4, 10 do
		deco(box(T, Vector3.new(11, 0.5, 0.5), CFrame.new(TO + Vector3.new(0, y, -5)) * CFrame.Angles(0, 0, 0.6), C.woodDark, Enum.Material.Wood))
		deco(box(T, Vector3.new(0.5, 0.5, 11), CFrame.new(TO + Vector3.new(5, y, 0)) * CFrame.Angles(0.6, 0, 0), C.woodDark, Enum.Material.Wood))
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	-- outside the cab floor edge (z = 7) and a bit taller, so you step off onto the floor
	ladder.Size = Vector3.new(2, cabY + 3, 2)
	ladder.CFrame = CFrame.new(TO + Vector3.new(0, (cabY + 3) / 2, 8.1))
	ladder.Color = C.metal
	ladder.Parent = T
	-- v0.9: ladder detail — rungs, side rails and a grab bar at the top (the TrussPart
	-- keeps the collision smooth, so climbing never catches between steps)
	for y = 1.5, cabY + 1, 1.5 do
		deco(box(T, Vector3.new(1.8, 0.16, 0.16), CFrame.new(TO + Vector3.new(0, y, 9.15)), C.metal, Enum.Material.Metal, "LadderRung"))
	end
	for _, sx in ipairs({ -1, 1 }) do
		deco(box(T, Vector3.new(0.16, cabY + 3, 0.34), CFrame.new(TO + Vector3.new(sx * 1.05, (cabY + 3) / 2, 9.05)), C.metal, Enum.Material.Metal, "LadderRail"))
	end
	deco(box(T, Vector3.new(2.4, 0.16, 0.16), CFrame.new(TO + Vector3.new(0, cabY + 2.6, 9.15)), C.metal, Enum.Material.Metal, "LadderGrabBar"))
	box(T, Vector3.new(14, 1, 14), CFrame.new(TO + Vector3.new(0, cabY + 0.5, 0)), C.plank, Enum.Material.WoodPlanks, "CabFloor")
	box(T, Vector3.new(14, 3, 0.4), CFrame.new(TO + Vector3.new(0, cabY + 2.5, -7)), C.wood, Enum.Material.WoodPlanks)
	box(T, Vector3.new(0.4, 3, 14), CFrame.new(TO + Vector3.new(-7, cabY + 2.5, 0)), C.wood, Enum.Material.WoodPlanks)
	box(T, Vector3.new(0.4, 3, 14), CFrame.new(TO + Vector3.new(7, cabY + 2.5, 0)), C.wood, Enum.Material.WoodPlanks)
	box(T, Vector3.new(5, 3, 0.4), CFrame.new(TO + Vector3.new(-4.5, cabY + 2.5, 7)), C.wood, Enum.Material.WoodPlanks)
	box(T, Vector3.new(5, 3, 0.4), CFrame.new(TO + Vector3.new(4.5, cabY + 2.5, 7)), C.wood, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -6.8, 6.8 }) do
		for _, z in ipairs({ -6.8, 6.8 }) do
			box(T, Vector3.new(0.6, 6, 0.6), CFrame.new(TO + Vector3.new(x, cabY + 4, z)), C.woodDark, Enum.Material.Wood)
		end
	end
	box(T, Vector3.new(16, 0.6, 16), CFrame.new(TO + Vector3.new(0, cabY + 7.3, 0)) * CFrame.Angles(0, math.pi / 4, 0), C.roof, Enum.Material.CorrodedMetal)
	local panel = box(T, Vector3.new(4, 3, 1.2), CFrame.new(TO + Vector3.new(0, cabY + 2.5, -6)), C.metal, Enum.Material.Metal, "TowerPanel")
	map.prompts.towerPanel = prompt(panel, "towerPanel", "", "Fit the antenna unit", "Tower console", "install")
	local journal = box(T, Vector3.new(1.4, 0.3, 1), CFrame.new(TO + Vector3.new(4, cabY + 1.6, -5)), C.paper, Enum.Material.SmoothPlastic, "DutyJournal")
	box(T, Vector3.new(3, 0.3, 2), CFrame.new(TO + Vector3.new(4, cabY + 1.3, -5)), C.woodDark, Enum.Material.Wood)
	map.prompts.journal = prompt(journal, "evidence", "recordTower", "Read the duty log", "Record", "read")
	local cabBulb = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.8, 0.8, 0.8), CFrame = CFrame.new(TO + Vector3.new(0, cabY + 6.4, 0)), Color = Color3.fromRGB(60, 60, 60), Material = Enum.Material.Glass }, T))
	map.towerLight = light(cabBulb, 20, 1, C.warm)
	map.towerLight.Enabled = false
	map.towerBulb = cabBulb
	local powerBox = box(T, Vector3.new(2.4, 3, 1.4), CFrame.new(TO + Vector3.new(-6, 1.5, 6)), C.metal, Enum.Material.Metal, "TowerPower")
	map.prompts.towerPower = prompt(powerBox, "towerPower", "", "Restore power", "Cable from the station", "power")
	map.towerSiren = Audio.make("BB_Siren", panel, { RollOffMaxDistance = 700, Volume = 1 })
	map.towerCab = TO + Vector3.new(0, cabY + 2, 0)
	map.towerBase = TO + Vector3.new(0, 2, 10)
	map.zones[#map.zones + 1] = { name = "towerCab", pos = map.towerCab, radius = 9, view = true }
	map.zones[#map.zones + 1] = { name = "tower", pos = TO, radius = 25 }

	-- ===== Swamp: boardwalks (two routes, one gets broken each match), hut, relay =====
	local W = model("Swamp", root)
	local function boardwalk(points, name)
		local f = folder(name, W)
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			local n = math.floor((b - a).Magnitude / 4)
			for s = 0, n - 1 do
				local p = a:Lerp(b, (s + 0.5) / n)
				local plank = box(f, Vector3.new(5, 0.5, 3.6), CFrame.lookAt(Vector3.new(p.X, 0.4, p.Z), Vector3.new(b.X, 0.4, b.Z)) * CFrame.Angles(0, 0, rng:NextNumber(-0.04, 0.04)), C.plank, Enum.Material.WoodPlanks, "Plank")
				plank:SetAttribute("Index", #f:GetChildren())
			end
		end
		return f
	end
	map.boardwalkA = boardwalk({ Vector3.new(-100, 0, -110), Vector3.new(-150, 0, -150), Vector3.new(-215, 0, -165) }, "BoardwalkNorth")
	map.boardwalkB = boardwalk({ Vector3.new(-100, 0, -110), Vector3.new(-160, 0, -85), Vector3.new(-195, 0, -80), Vector3.new(-220, 0, -140) }, "BoardwalkSouth")
	-- v0.8: the hut is a proper stilt house (porch, railings, stairs down to the boardwalk)
	local HO = Vector3.new(-197, 0, -74)
	local hut = stiltHouse(W, CFrame.new(HO + Vector3.new(0, 1.3, 0)), { name = "SwampHut", height = 1.3, sink = 3, lit = false, stairsSide = 1 })
	local hutWarn = deco(box(hut, Vector3.new(1, 1, 1), CFrame.new(HO + Vector3.new(0, 2, -9)), Color3.new(), nil, "DarkWarning"))
	hutWarn.Transparency = 1
	hutWarn:SetAttribute("Radius", 14)
	hutWarn:SetAttribute("Text", "The hut stands in the water. Something moves under the boards.")
	-- v0.8: the old village (three stilt houses around a cold fire pit), end of the west trail
	local VG = Vector3.new(-345, 0, 40)
	local village = model("OldVillage", root)
	for i, hp in ipairs({ Vector3.new(-16, 0, -4), Vector3.new(4, 0, -20), Vector3.new(14, 0, 8) }) do
		local at0 = VG + hp
		local gy = groundY(at0.X, at0.Z)
		local look = Vector3.new(VG.X, 0, VG.Z) - Vector3.new(at0.X, 0, at0.Z)
		local ang = math.atan2(-look.X, -look.Z) -- door (-Z) faces the fire pit
		stiltHouse(village, CFrame.new(at0.X, gy + 3.6, at0.Z) * CFrame.Angles(0, ang, 0), { name = "VillageHouse" .. i, height = 3.6, lit = i ~= 2, stairsSide = i == 3 and 1 or -1 })
	end
	local pit = model("FirePit", village)
	local py = groundY(VG.X, VG.Z)
	for k = 1, 10 do
		local a = k / 10 * math.pi * 2
		box(pit, Vector3.new(1.2, 0.8, 0.9), CFrame.new(VG.X + math.cos(a) * 2.4, py + 0.4, VG.Z + math.sin(a) * 2.4) * CFrame.Angles(0, -a, 0), C.rock, Enum.Material.Slate, "PitStone")
	end
	deco(cyl(pit, 0.2, 2, CFrame.new(VG.X, py + 0.1, VG.Z), Color3.fromRGB(40, 38, 36), Enum.Material.Sand))
	for k = 1, 3 do
		deco(part({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(3, 0.5, 0.5), CFrame = CFrame.new(VG.X, py + 0.4, VG.Z) * CFrame.Angles(0, k * 1.05, 0.15), Color = Color3.fromRGB(30, 26, 24), Material = Enum.Material.Wood }, pit))
	end
	local vWarn = deco(box(village, Vector3.new(1, 1, 1), CFrame.new(VG + Vector3.new(0, 2, 0)), Color3.new(), nil, "DarkWarning"))
	vWarn.Transparency = 1
	vWarn:SetAttribute("Radius", 22)
	vWarn:SetAttribute("Text", "A village that is not on any map. The doors are open. Nobody is home.")
	-- relay platform
	local R = model("Relay", W)
	local RO = Vector3.new(-228, 0, -165)
	box(R, Vector3.new(16, 1, 16), CFrame.new(RO + Vector3.new(0, 1, 0)), C.plank, Enum.Material.WoodPlanks)
	for _, x in ipairs({ -1.5, 1.5 }) do
		box(R, Vector3.new(0.6, 28, 0.6), CFrame.new(RO + Vector3.new(x, 15, 0)), C.metal, Enum.Material.Metal)
	end
	local relayBlink = deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(RO + Vector3.new(0, 29.5, 0)), Color = Color3.fromRGB(70, 30, 30), Material = Enum.Material.Neon }, R))
	map.relayBlink = relayBlink
	local bank = box(R, Vector3.new(3, 2.5, 2), CFrame.new(RO + Vector3.new(5, 2.75, 5)), Color3.fromRGB(60, 70, 60), Enum.Material.Metal, "BatteryBank")
	map.prompts.relayPower = prompt(bank, "relayPower", "", "Switch on the batteries", "Relay", "power")
	local rpanel = box(R, Vector3.new(3, 3, 1), CFrame.new(RO + Vector3.new(-4, 3, -6)), C.metal, Enum.Material.Metal, "RelayPanel")
	map.prompts.relayPanel = prompt(rpanel, "relayPanel", "", "Insert the fuse", "Relay", "install")
	map.zones[#map.zones + 1] = { name = "relay", pos = RO, radius = 14 }
	-- shortcut gate (old causeway) opened by the relay
	local sg = box(W, Vector3.new(12, 9, 0.8), CFrame.new(-262, 4.5, -200) * CFrame.Angles(0, math.rad(40), 0), Color3.fromRGB(70, 74, 70), Enum.Material.DiamondPlate, "ShortcutGate")
	map.shortcutGate = sg
	map.shortcutClosedCF = sg.CFrame
	local sgSign = deco(box(W, Vector3.new(7, 2, 0.1), sg.CFrame * CFrame.new(0, 2.4, -0.46), Color3.fromRGB(170, 140, 60), Enum.Material.CorrodedMetal))
	surfaceText(sgSign, Enum.NormalId.Front, "OLD CAUSEWAY\nopens when the swamp relay is on", Vector2.new(320, 110), Color3.fromRGB(40, 20, 10))
	local sgSign2 = deco(box(W, Vector3.new(7, 2, 0.1), sg.CFrame * CFrame.new(0, 2.4, 0.46), Color3.fromRGB(170, 140, 60), Enum.Material.CorrodedMetal))
	surfaceText(sgSign2, Enum.NormalId.Back, "OLD CAUSEWAY\nopens when the swamp relay is on", Vector2.new(320, 110), Color3.fromRGB(40, 20, 10))
	map.shortcutSigns = { sgSign, sgSign2 }
	for _, off in ipairs({ -1, 1 }) do
		box(W, Vector3.new(40, 9, 1), sg.CFrame * CFrame.new(off * 26, 0, 0), Color3.fromRGB(60, 50, 40), Enum.Material.WoodPlanks, "Palisade")
	end

	-- ===== Bunker =====
	local B = model("Bunker", root)
	local BUO = Vector3.new(-90, 0, -305)
	box(B, Vector3.new(26, 1, 18), CFrame.new(BUO + Vector3.new(0, 0.5, 0)), C.concrete, Enum.Material.Concrete, "Floor")
	box(B, Vector3.new(28, 1.5, 20), CFrame.new(BUO + Vector3.new(0, 9, 0)), C.concrete, Enum.Material.Concrete, "Roof")
	box(B, Vector3.new(26, 8, 1), CFrame.new(BUO + Vector3.new(0, 5, -9)), C.concrete, Enum.Material.Concrete)
	box(B, Vector3.new(1, 8, 18), CFrame.new(BUO + Vector3.new(-13, 5, 0)), C.concrete, Enum.Material.Concrete)
	box(B, Vector3.new(1, 8, 18), CFrame.new(BUO + Vector3.new(13, 5, 0)), C.concrete, Enum.Material.Concrete)
	box(B, Vector3.new(10.5, 8, 1), CFrame.new(BUO + Vector3.new(-7.75, 5, 9)), C.concrete, Enum.Material.Concrete)
	box(B, Vector3.new(10.5, 8, 1), CFrame.new(BUO + Vector3.new(7.75, 5, 9)), C.concrete, Enum.Material.Concrete)
	safeFill(CFrame.new(BUO + Vector3.new(0, 4, -14)), Vector3.new(34, 10, 10), Enum.Material.Ground)
	local door = box(B, Vector3.new(5, 8, 0.8), CFrame.new(BUO + Vector3.new(0, 5, 9)), Color3.fromRGB(70, 80, 70), Enum.Material.DiamondPlate, "Door")
	map.bunkerDoor = door
	map.bunkerDoorCF = door.CFrame
	map.prompts.bunkerDoor = prompt(door, "bunkerDoor", "", "Open the door", "Needs a key", "door")
	local console = box(B, Vector3.new(6, 3.5, 2), CFrame.new(BUO + Vector3.new(0, 2.75, -7)), Color3.fromRGB(70, 80, 70), Enum.Material.Metal, "Console")
	map.prompts.console = prompt(console, "console", "", "Tune 41.7", "Old transmitter", "console")
	map.prompts.console.Enabled = false
	local bunkerWarn = deco(box(B, Vector3.new(1, 1, 1), CFrame.new(BUO + Vector3.new(0, 3, 14)), Color3.new(), nil, "DarkWarning"))
	bunkerWarn.Transparency = 1
	bunkerWarn:SetAttribute("Radius", 14)
	bunkerWarn:SetAttribute("Text", "Pitch dark inside the bunker. Save your battery.")
	map.bunkerInside = BUO + Vector3.new(0, 3, 0)
	map.zones[#map.zones + 1] = { name = "bunker", pos = BUO, radius = 16, dark = true }

	-- ===== Ranger cave + hidden exit =====
	local V = model("RangerCave", root)
	local VO = Vector3.new(-330, 0, -250)
	for i = 1, 9 do
		local a = math.rad(200 + i * 18)
		box(V, Vector3.new(7, rng:NextNumber(8, 14), 7), CFrame.new(VO + Vector3.new(math.cos(a) * 11, 4, math.sin(a) * 11)) * CFrame.Angles(0, a, rng:NextNumber(-0.2, 0.2)), C.rock, Enum.Material.Slate)
	end
	box(V, Vector3.new(24, 2, 24), CFrame.new(VO + Vector3.new(0, 12, 0)), C.rock, Enum.Material.Slate, "Overhang")
	map.rangerSpot = CFrame.new(VO + Vector3.new(0, 3, -4))
	local caveWarn = deco(box(V, Vector3.new(1, 1, 1), CFrame.new(VO + Vector3.new(0, 2, 14)), Color3.new(), nil, "DarkWarning"))
	caveWarn.Transparency = 1
	caveWarn:SetAttribute("Radius", 16)
	caveWarn:SetAttribute("Text", "Someone is breathing quietly under the rock.")
	local X = model("HiddenExit", root)
	local exitPost = box(X, Vector3.new(1, 7, 1), CFrame.new(-395, 3.5, -333), C.woodDark, Enum.Material.Wood, "Post")
	local exitGate = box(X, Vector3.new(10, 6, 0.5), CFrame.new(-400, 3, -336) * CFrame.Angles(0, math.rad(-35), 0), Color3.fromRGB(70, 60, 45), Enum.Material.WoodPlanks, "OldGate")
	map.hiddenExitGate = exitGate
	map.prompts.hiddenExit = prompt(exitPost, "hiddenExit", "", "Take the old trail", "Hidden exit", "hiddenExit")
	map.prompts.hiddenExit.Enabled = false
	map.hiddenExitPos = exitPost.Position

	-- ===== Trap zones (false radio calls lead here) =====
	map.trapZones = {}
	local function trap(name, pos)
		local flare = deco(part({ Name = "Flare_" .. name, Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1), CFrame = CFrame.new(pos + Vector3.new(0, 1, 0)), Color = Color3.fromRGB(255, 80, 60), Material = Enum.Material.Neon, Transparency = 1 }, root))
		local l = light(flare, 26, 2, Color3.fromRGB(255, 90, 60))
		l.Enabled = false
		map.trapZones[name] = { pos = pos, flare = flare, light = l }
	end
	trap("ravine", Vector3.new(330, 0, 120))
	trap("clearing", Vector3.new(120, 0, -360))
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		box(root, Vector3.new(8, rng:NextNumber(6, 12), 5), CFrame.new(330 + math.cos(a) * 18, 3, 120 + math.sin(a) * 9) * CFrame.Angles(0, a, 0), C.rock, Enum.Material.Slate, "RavineRock")
	end

	-- ===== Park boundary =====
	for _, w in ipairs({ { Vector3.new(900, 60, 2), Vector3.new(0, 30, -445) }, { Vector3.new(2, 60, 900), Vector3.new(-445, 30, 0) }, { Vector3.new(2, 60, 900), Vector3.new(445, 30, 0) }, { Vector3.new(900, 60, 2), Vector3.new(0, 30, 445) } }) do
		local b = box(root, w[1], CFrame.new(w[2]), Color3.new(), nil, "Boundary")
		b.Transparency = 1
	end

	-- ===== Containers (contents decided per match) =====
	local function container(kind, name, size, cf, color, material)
		local p = box(root, size, cf, color, material, name)
		p:SetAttribute("ContainerType", kind)
		local pp = prompt(p, "container", tostring(#map.containers + 1), "Search", kind, "search")
		table.insert(map.containers, { part = p, prompt = pp })
		return p
	end
	container("Cabinet", "Cabinet", Vector3.new(4, 7, 2), sat(-6, 4.5, -13.6), C.woodDark, Enum.Material.Wood)
	container("Cabinet", "Cabinet", Vector3.new(4, 7, 2), sat(-21, 4.5, -10), C.woodDark, Enum.Material.Wood)  -- archive (dark)
	container("Crate", "ArchiveDrawer", Vector3.new(3, 4, 2), sat(-21, 3, 4), C.metal, Enum.Material.Metal)  -- archive
	container("Nightstand", "Nightstand", Vector3.new(2.4, 2.6, 2), sat(20, 2.3, 10), C.wood, Enum.Material.Wood)
	container("Table", "KitchenTable", Vector3.new(5, 0.4, 3), sat(17, 3.6, -4), C.woodDark, Enum.Material.Wood)
	container("Cabinet", "KitchenCupboard", Vector3.new(4, 6, 2), sat(22, 4, -13), Color3.fromRGB(150, 150, 140), Enum.Material.SmoothPlastic)
	container("Nightstand", "BoothNightstand", Vector3.new(2, 2.4, 2), CFrame.new(BO + Vector3.new(2.5, 1.7, 2.5)), C.wood, Enum.Material.Wood)
	container("Crate", "CampCrate", Vector3.new(3, 2.4, 3), CFrame.new(KO + Vector3.new(6, 1.2, -6)), C.plank, Enum.Material.WoodPlanks)
	container("Crate", "CampCrate2", Vector3.new(3, 2.4, 3), CFrame.new(KO + Vector3.new(-8, 1.2, 5)), C.plank, Enum.Material.WoodPlanks)
	container("Table", "CampTable", Vector3.new(5, 0.4, 3), CFrame.new(KO + Vector3.new(0, 2.6, 9)), C.woodDark, Enum.Material.Wood)
	container("Crate", "TowerCrate", Vector3.new(3, 2.4, 3), CFrame.new(TO + Vector3.new(7, 1.2, 9)), C.plank, Enum.Material.WoodPlanks)
	container("Crate", "TowerCabBox", Vector3.new(2.4, 1.6, 1.6), CFrame.new(TO + Vector3.new(-5, cabY + 1.8, 4)), C.metal, Enum.Material.Metal)
	container("Crate", "HutCrate", Vector3.new(3, 2.4, 3), CFrame.new(HO + Vector3.new(3, 2.5, -2)), C.plank, Enum.Material.WoodPlanks)
	container("Nightstand", "HutNightstand", Vector3.new(2, 2.4, 2), CFrame.new(HO + Vector3.new(-4, 2.5, -3)), C.wood, Enum.Material.Wood)
	container("Crate", "RelayCrate", Vector3.new(3, 2.4, 3), CFrame.new(RO + Vector3.new(-5, 2.7, 5)), C.metal, Enum.Material.Metal)
	container("Cabinet", "BunkerLocker", Vector3.new(3, 7, 2), CFrame.new(BUO + Vector3.new(10, 4.5, -7)), C.metal, Enum.Material.Metal)
	container("Crate", "BunkerCrate", Vector3.new(3, 2.4, 3), CFrame.new(BUO + Vector3.new(-9, 2.2, 4)), C.plank, Enum.Material.WoodPlanks)
	container("Crate", "GenCrate", Vector3.new(3, 2.4, 3), CFrame.new(GO + Vector3.new(3.5, 1.7, 2.5)), C.plank, Enum.Material.WoodPlanks)
	container("Crate", "CaveCrate", Vector3.new(3, 2.4, 3), CFrame.new(VO + Vector3.new(5, 1.2, -2)), C.plank, Enum.Material.WoodPlanks)

	-- Ground spots for loose batteries / quest items (chosen per match)
	map.spots.ground = {}
	for _, p in ipairs({ Vector3.new(30, 0, 200), Vector3.new(-60, 0, 110), Vector3.new(120, 0, -20), Vector3.new(160, 0, -70), Vector3.new(-20, 0, -60), Vector3.new(-70, 0, -95), Vector3.new(30, 0, -180), Vector3.new(-30, 0, -240), Vector3.new(-250, 0, -270), Vector3.new(-160, 0, -320) }) do
		table.insert(map.spots.ground, p)
	end
	-- quest item spot options (one is picked per match; all reachable)
	map.spots.fuel = { BO + Vector3.new(-2, 1.2, -2), KO + Vector3.new(10, 0.8, 2), GO + Vector3.new(-3, 0.9, -2) }
	map.spots.antenna = { KO + Vector3.new(-4, 0.8, -10), SO + Vector3.new(18, 4.2, -4), TO + Vector3.new(8, 0.8, -6) }
	map.spots.relayFuse = { HO + Vector3.new(0, 1.8, -2), RO + Vector3.new(6, 1.9, -5), Vector3.new(-150, 0.8, -150) }
	map.spots.bunkerKey = { SO + Vector3.new(-18, 1.4, -6), SO + Vector3.new(16, 3.9, -12), SO + Vector3.new(2, 4, 4) }
	map.spots.token = { HO + Vector3.new(-3, 1.8, 3), RO + Vector3.new(-6, 1.9, -6) }
	map.spots.photo = { KO + Vector3.new(4, 0.5, 4), KO + Vector3.new(-12, 0.5, 2), KO + Vector3.new(8, 0.5, -12), KO + Vector3.new(-3, 0.5, 14) }
	map.spots.recordArchive = SO + Vector3.new(-18, 1.3, 0)
	map.spots.recordBunker = BUO + Vector3.new(4, 4.7, -7)
	map.spots.tracksNearTent = KO + Vector3.new(14, 0, 4)

	-- ===== v0.9.5: the intro road — a causeway from the station fields to the park =====
	-- The opening cutscene drives: plaza -> south fields -> this road -> the park
	-- gate -> the "road" trail into the forest. Between the station fields (z >= 1080)
	-- and the park skirt (z <= 530) there is empty terrain, so the road is filled in
	-- as an asphalt causeway, top flush with the y=0 ground everywhere else.
	-- The waypoint list is raycast-validated here; IntroCut re-validates at play time
	-- and refuses to spawn the van anywhere without solid ground.
	do
		local RA = Vector3.new(110, 0, 1080)
		local RB = Vector3.new(0, 0, 450)
		local span = RB - RA
		local len = span.Magnitude
		local dir = span.Unit
		local n = math.max(1, math.floor(len / 14))
		for i = 0, n do
			local p = RA + dir * (len * i / n)
			-- top lands exactly on y=0 like every other pad (region -12..0): terrain is
			-- voxel-quantised, so a sliver above 0 would raise the road into a 4-stud wall
			local cf = CFrame.lookAt(Vector3.new(p.X, -6, p.Z), Vector3.new(p.X, -6, p.Z) + dir)
			safeFill(cf, Vector3.new(30, 12, 20), Enum.Material.Asphalt)
		end
		-- waypoints: city exit, causeway samples, park edge, gate, trail, crash point
		local pts = {
			Vector3.new(36, 0, 1441.5), Vector3.new(60, 0, 1444), Vector3.new(95, 0, 1445),
			Vector3.new(114, 0, 1441), Vector3.new(118, 0, 1424), Vector3.new(117, 0, 1380),
			Vector3.new(115, 0, 1300), Vector3.new(113, 0, 1180), Vector3.new(110, 0, 1082),
		}
		for i = 1, n - 1 do
			if i % 6 == 0 then -- roughly every 85 studs
				local p = RA + dir * (len * i / n)
				table.insert(pts, Vector3.new(p.X, 0, p.Z))
			end
		end
		for _, q in ipairs({
			Vector3.new(2, 0, 430), Vector3.new(8, 0, 398), Vector3.new(9, 0, 360),
			Vector3.new(9, 0, 322), Vector3.new(5, 0, 302), Vector3.new(0, 0, 272),
			Vector3.new(6, 0, 230), Vector3.new(14, 0, 190), Vector3.new(20, 0, 160),
			Vector3.new(28, 0, 138), Vector3.new(38, 0, 118), Vector3.new(44, 0, 106),
		}) do
			table.insert(pts, q)
		end
		-- dense samples for the tree-free driving corridor (used by the forest loop)
		local clearPts = {}
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local d = (b - a).Magnitude
			local steps = math.max(1, math.floor(d / 8))
			for s = 0, steps do
				local q = a:Lerp(b, s / steps)
				table.insert(clearPts, Vector3.new(q.X, 0, q.Z))
			end
		end
		map.introRoute = pts
		map.introRouteClear = clearPts
		map.introCrash = Vector3.new(44, 0, 106)
		map.introRoadA = RA
		map.introRoadB = RB
	end

	-- ===== Forest: trees avoiding trails and zones =====
	local keepClear = {}
	for _, z in ipairs(map.zones) do
		table.insert(keepClear, z.pos)
	end
	for _, p in ipairs({ SO, GO, KO, TO, HO, RO, BUO, VO, VG, Vector3.new(0, 0, 300), Vector3.new(-395, 0, -333), Vector3.new(330, 0, 120), Vector3.new(120, 0, -360) }) do
		table.insert(keepClear, p)
	end
	local forest = folder("Forest", root)
	local count = 0
	local treePos = {}
	for _ = 1, 1400 do
		if count >= 460 then
			break
		end
		local x = rng:NextNumber(-430, 430)
		local z = rng:NextNumber(-430, 295)
		local p = Vector3.new(x, 0, z)
		local inSwamp = math.abs(x + 185) < 80 and math.abs(z + 120) < 70
		if not inSwamp and not nearAny(p, allTrails, 9) and not nearAny(p, keepClear, 34)
			and not (map.introRouteClear and nearAny(p, map.introRouteClear, 10)) then
			local y = 0
			local roll = rng:NextNumber()
			if roll < 0.56 then -- v0.8: no birches any more
				pine(forest, Vector3.new(x, y, z), rng:NextNumber(0.8, 1.35))
			elseif roll < 0.88 then
				broadleaf(forest, Vector3.new(x, y, z), rng:NextNumber(0.8, 1.25))
			else
				deadTree(forest, Vector3.new(x, y, z), rng:NextNumber(0.8, 1.2))
			end
			if rng:NextNumber() < 0.35 then
				bush(forest, Vector3.new(x + rng:NextNumber(-5, 5), 0, z + rng:NextNumber(-5, 5)))
			end
			treePos[#treePos + 1] = p
			count += 1
		end
	end
	-- v0.9.4.2: the cutscene wake-up spot — the densest tree cluster, so the team
	-- wakes up IN the forest between trunks instead of in a clearing at its edge
	-- (the old map.startCF sat in a 34-stud keep-clear bubble by the south belt)
	local bestSpot, bestN = nil, -1
	for i = 1, #treePos do
		local a = treePos[i]
		local n = 0
		for j = 1, #treePos do
			if i ~= j and (treePos[j] - a).Magnitude < 22 then
				n += 1
			end
		end
		if n > bestN then
			bestN, bestSpot = n, a
		end
	end
	if bestSpot then
		-- don't stand inside a trunk (they are collidable): use the gap between
		-- bestSpot and its nearest neighbour, then nudge out of any closer trunk
		local nearest, nearestD = nil, math.huge
		for _, q in ipairs(treePos) do
			if q ~= bestSpot then
				local d = (q - bestSpot).Magnitude
				if d < nearestD then
					nearestD, nearest = d, q
				end
			end
		end
		local spot = nearest and ((bestSpot + nearest) / 2) or bestSpot
		for _ = 1, 6 do
			local moved = false
			for _, q in ipairs(treePos) do
				local d = spot - q
				local len = d.Magnitude
				if len < 3 then
					spot += (len > 0.01 and d.Unit or Vector3.new(1, 0, 0)) * (3 - len)
					moved = true
				end
			end
			if not moved then
				break
			end
		end
		local gy = groundY(spot.X, spot.Z)
		local p3 = Vector3.new(spot.X, gy, spot.Z)
		local look = Vector3.new(0, gy, 0)
		if (p3 - look).Magnitude < 3 then
			look += Vector3.new(0, 0, 1) -- lookAt needs a distinct target
		end
		map.forestCF = CFrame.lookAt(p3, look)
	end
	-- dead trees in the swamp
	for _ = 1, 24 do
		local x = -185 + rng:NextNumber(-75, 75)
		local z = -120 + rng:NextNumber(-65, 65)
		if not nearAny(Vector3.new(x, 0, z), { Vector3.new(-150, 0, -150), Vector3.new(-160, 0, -85), RO, HO }, 14) then
			deadTree(forest, Vector3.new(x, -4, z), rng:NextNumber(0.9, 1.2))
		end
	end

	-- ===== v0.9: границы карты и мир за ними =====
	-- Никакого "края мира": земля продолжается за игровую зону, естественные преграды
	-- (густые периметральные лесополосы, валуны, холмы) вместо невидимых стен, а дальние
	-- силуэты гряд скрывают горизонт. Коллайдер забора у южных ворот остаётся, но теперь
	-- он читается как настоящий забор, за которым начинается лес.
	local bound = folder("Boundary", root)
	-- 1) юбка terrain, чтобы у карты не было недоделанных краёв
	safeFill(CFrame.new(0, -6, 0), Vector3.new(1060, 12, 1060), Enum.Material.Grass)
	-- 2) мягкие холмы-валы вдоль каждой стороны (физичные, плавные)
	safeFill(CFrame.new(0, -2, 352), Vector3.new(940, 9, 84), Enum.Material.Grass)
	safeFill(CFrame.new(0, -2, -432), Vector3.new(940, 9, 64), Enum.Material.Grass)
	safeFill(CFrame.new(-432, -2, -60), Vector3.new(64, 9, 900), Enum.Material.Grass)
	safeFill(CFrame.new(432, -2, -60), Vector3.new(64, 9, 900), Enum.Material.Grass)
	-- v0.9.5: carve the gate driveway back through the south hill belt. The belt was
	-- filled after the v0.6 driveway pad, burying the patrol car and blocking the
	-- intro van's route to the gate. The Air fill removes the belt's top voxel layer
	-- (y 0..4) across a 32-stud grid-snapped corridor; the floor stays at y=0, so the
	-- van crosses flat and players walk gate->car without a 4-stud wall. The region
	-- sits strictly inside y 0..4.45 so no fill semantics can shave the y=0 floor.
	safeFill(CFrame.new(0, 2.25, 352), Vector3.new(28, 4.4, 92), Enum.Material.Air)
	-- v0.9.5: the v0.9 hill belts buried the v0.6 patrol car (built against a y=0
	-- surface). Re-snap it onto the real ground so it never sits "underground".
	do
		local carModel = map.car
		if carModel and carModel.PrimaryPart then
			local dy = groundY(0, 330) - 0.9 -- wheel bottoms sat 0.9 over the old y=0 reference
			carModel:PivotTo(carModel:GetPivot() + Vector3.new(0, dy, 0))
			map.carStartCF = carModel.PrimaryPart.CFrame
			for i, s in ipairs(map.carSeats) do
				map.carSeats[i] = s + Vector3.new(0, dy, 0)
			end
		end
	end
	-- v0.9.8: the evac car no longer waits at the gate from spawn. It stages on
	-- the forest road ~70 studs behind the gate, dark among the trees, and drives
	-- in when the tower signal goes out (init.server: carArriveDrive). The halt at
	-- the gate is remembered as carGateCF; carStartCF — where reset() puts the car
	-- back between matches — is now the staging spot, turned to face the gate.
	do
		local carModel = map.car
		if carModel and carModel.PrimaryPart then
			map.carGateCF = carModel.PrimaryPart.CFrame
			-- The staging spot sits on the same road axis (x = 0) as the gate, so
			-- the car keeps the road's layout: it stages ALREADY facing the gate
			-- (yaw π), which makes every arrival tween a pure translation — a 180°
			-- CFrame tween is slerp-ambiguous and could roll the car over. Seats
			-- stay absolute world positions near the gate; boarding only happens
			-- with the car halted at carGateCF, where they line up again.
			local stageY = carModel:GetPivot().Y + (groundY(0, 400) - groundY(0, 330))
			carModel:PivotTo(CFrame.new(0, stageY, 400) * CFrame.Angles(0, math.pi, 0))
			map.carStartCF = carModel.PrimaryPart.CFrame
		end
	end
	-- 3) густые лесополосы на холмах (заодно физическая преграда)
	local function beltTree(x, z, s)
		local y = groundY(x, z)
		local roll = rng:NextNumber()
		if roll < 0.62 then
			pine(bound, Vector3.new(x, y, z), s)
		elseif roll < 0.88 then
			broadleaf(bound, Vector3.new(x, y, z), s)
		else
			deadTree(bound, Vector3.new(x, y, z), s)
		end
	end
	for x = -448, 448, 11 do -- южная полоса: за забором, но перед подъездной дорожкой ворот
		if math.abs(x) > 26 then
			beltTree(x + rng:NextNumber(-3, 3), 305 + rng:NextNumber(0, 13), rng:NextNumber(0.9, 1.5))
		end
	end
	for x = -448, 448, 12 do -- север
		beltTree(x + rng:NextNumber(-4, 4), -434 + rng:NextNumber(0, 20), rng:NextNumber(0.9, 1.5))
	end
	for z = -440, 340, 12 do -- запад / восток
		beltTree(-434 + rng:NextNumber(0, 20), z + rng:NextNumber(-4, 4), rng:NextNumber(0.9, 1.5))
		beltTree(434 + rng:NextNumber(-20, 0), z + rng:NextNumber(-4, 4), rng:NextNumber(0.9, 1.5))
	end
	-- 4) валуны и поваленные брёвна между полосами
	for _ = 1, 40 do
		local side = rng:NextInteger(1, 4)
		local x, z
		if side == 1 then
			x, z = rng:NextNumber(-440, 440), 310 + rng:NextNumber(0, 40)
		elseif side == 2 then
			x, z = rng:NextNumber(-440, 440), -444 + rng:NextNumber(0, 24)
		elseif side == 3 then
			x, z = -444 + rng:NextNumber(0, 24), rng:NextNumber(-430, 330)
		else
			x, z = 444 + rng:NextNumber(-24, 0), rng:NextNumber(-430, 330)
		end
		local y = groundY(x, z)
		-- v0.9.5: keep the gate driveway, the parked patrol car and the van's berm
		-- crossing clear of boundary boulders
		if not (side == 1 and math.abs(x) < 30) then
			local rk = deco(box(bound, Vector3.new(rng:NextNumber(2, 5), rng:NextNumber(1.5, 3.5), rng:NextNumber(2, 5)), CFrame.new(x, y + 0.6, z) * CFrame.Angles(rng:NextNumber(-0.2, 0.2), rng:NextNumber(0, 6.28), rng:NextNumber(-0.2, 0.2)), C.rock, Enum.Material.Rock, "BoundaryRock"))
			rk.CastShadow = false
			if rng:NextNumber() < 0.4 then
				deco(cyl(bound, rng:NextNumber(5, 9), rng:NextNumber(0.4, 0.7), CFrame.new(x + rng:NextNumber(-4, 4), y + 0.5, z + rng:NextNumber(-4, 4)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.pi / 2), C.bark, Enum.Material.Wood, "BoundaryLog"))
			end
		end
	end
	-- 5) дальние силуэты-гряды (декор за юбкой): мир продолжается
	for k = 1, 56 do
		local a = (k / 56) * math.pi * 2 + rng:NextNumber(-0.05, 0.05)
		local r = rng:NextNumber(560, 760)
		local x, z = math.cos(a) * r, math.sin(a) * r - 60
		-- v0.9.5: keep the intro causeway corridor free of far-ridge silhouettes —
		-- the road crosses the ridge ring near (13, 570) and a wedge there would
		-- swallow the van; the gap reads as the pass the road was cut through
		if map.introRoadA then
			local pa = Vector3.new(x, 0, z)
			local ab = map.introRoadB - map.introRoadA
			local t = math.clamp((pa - map.introRoadA):Dot(ab) / ab:Dot(ab), 0, 1)
			if (pa - (map.introRoadA + ab * t)).Magnitude < 160 then
				continue
			end
		end
		local h = rng:NextNumber(46, 110)
		local ridge = part({
			Name = "FarRidge",
			Shape = Enum.PartType.Wedge,
			Size = Vector3.new(rng:NextNumber(140, 300), h, rng:NextNumber(70, 150)),
			CFrame = CFrame.new(x, h / 2 - 14, z) * CFrame.Angles(0, a + math.pi / 2 + rng:NextNumber(-0.4, 0.4), 0),
			Color = Color3.fromRGB(24, 34, 30):Lerp(Color3.fromRGB(38, 50, 44), rng:NextNumber()),
			Material = Enum.Material.Slate,
		}, bound)
		ridge.CanCollide = false
		ridge.CanQuery = false
		ridge.CanTouch = false
		ridge.CastShadow = false
	end

	-- grass: animated Terrain grass (also tick Terrain → Decoration in Studio, see README)
	pcall(function()
		terrain.Decoration = true
	end)
	pcall(function()
		terrain.GrassLength = 1
	end)
	pcall(function()
		terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(58, 78, 52))
	end)
	-- v0.8 grass: tall clumps of bent blades (a lower blade + a tilted tip), two-tone, wild flowers.
	-- Each clump's pivot sits on the ground, so the client can sway nearby clumps in the wind.
	pcall(function()
		workspace.GlobalWind = Vector3.new(7, 0, 4) -- moves Terrain grass, clouds and particles
	end)
	local grassF = folder("TallGrass", root)
	local bladeDark, bladeLight, bladeDry = Color3.fromRGB(46, 72, 42), Color3.fromRGB(104, 124, 66), Color3.fromRGB(140, 128, 80)
	local function clump(where, big)
		local c = model("Clump", grassF)
		for _ = 1, big and 11 or 7 do
			local h = rng:NextNumber(2.2, big and 5.2 or 3.4)
			local a = rng:NextNumber(0, math.pi * 2)
			local tilt = rng:NextNumber(0.04, 0.32)
			local wdt = rng:NextNumber(0.3, 0.55)
			local col = bladeDark:Lerp(bladeLight, rng:NextNumber(0, 0.75))
			if rng:NextNumber() < 0.12 then
				col = col:Lerp(bladeDry, 0.6)
			end
			local baseCF = CFrame.new(where + Vector3.new(rng:NextNumber(-0.6, 0.6), 0, rng:NextNumber(-0.6, 0.6))) * CFrame.Angles(0, a, 0) * CFrame.Angles(tilt, 0, 0)
			local h1 = h * 0.62
			-- lower blade: a thin box, then a wedge tip bent further over
			local low = deco(part({ Name = "Blade", Size = Vector3.new(0.06, h1, wdt), CFrame = baseCF * CFrame.new(0, h1 / 2 - 0.1, 0), Color = col, Material = Enum.Material.Grass }, c))
			local tipCF = baseCF * CFrame.new(0, h1 - 0.1, 0) * CFrame.Angles(tilt * 0.9 + 0.12, 0, 0)
			deco(part({ Name = "Blade", Shape = Enum.PartType.Wedge, Size = Vector3.new(0.06, h - h1, wdt), CFrame = tipCF * CFrame.new(0, (h - h1) / 2, 0), Color = col:Lerp(bladeLight, 0.2), Material = Enum.Material.Grass }, c))
			low.CastShadow = false
		end
		if rng:NextNumber() < 0.2 then -- a few wild flowers
			local fc = ({ Color3.fromRGB(220, 220, 235), Color3.fromRGB(150, 120, 200), Color3.fromRGB(230, 200, 90) })[rng:NextInteger(1, 3)]
			for _ = 1, rng:NextInteger(1, 3) do
				local fp = where + Vector3.new(rng:NextNumber(-0.8, 0.8), 0, rng:NextNumber(-0.8, 0.8))
				local fh = rng:NextNumber(1.6, 3)
				deco(box(c, Vector3.new(0.06, fh, 0.06), CFrame.new(fp + Vector3.new(0, fh / 2, 0)), bladeDark, Enum.Material.Grass))
				deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.34, 0.2, 0.34), CFrame = CFrame.new(fp + Vector3.new(0, fh, 0)), Color = fc, Material = Enum.Material.SmoothPlastic }, c))
			end
		end
		c.WorldPivot = CFrame.new(where)
		c:SetAttribute("Sway", rng:NextNumber(0, 6.28))
	end
	for _ = 1, 1300 do
		local base = allTrails[rng:NextInteger(1, #allTrails)]
		local p = base + Vector3.new(rng:NextNumber(-18, 18), 0, rng:NextNumber(-18, 18))
		local inSwamp = math.abs(p.X + 185) < 86 and math.abs(p.Z + 120) < 76
		if not inSwamp and not nearAny(p, allTrails, 4.5) and math.abs(p.X) < 430 and p.Z < 296 then
			clump(p, rng:NextNumber() < 0.5)
		end
	end

	-- v0.7 undergrowth: ferns, berry bushes, stumps, mossy rocks, mushrooms, fallen logs
	local under = folder("Undergrowth", root)
	local function fern(at)
		local f = model("Fern", under)
		for k = 1, 7 do
			local a = k * (math.pi * 2 / 7) + rng:NextNumber(-0.2, 0.2)
			local len = rng:NextNumber(2, 3.2)
			deco(part({ Name = "Frond", Shape = Enum.PartType.Wedge, Size = Vector3.new(0.9, 0.08, len), CFrame = CFrame.new(at + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, a, 0) * CFrame.Angles(0.45, 0, 0) * CFrame.new(0, 0, -len / 2), Color = Color3.fromRGB(44, 84, 48):Lerp(Color3.fromRGB(80, 110, 60), rng:NextNumber(0, 0.6)), Material = M_LEAF }, f))
		end
	end
	local function berryBush(at)
		local b = model("BerryBush", under)
		for _ = 1, 4 do
			local sz = rng:NextNumber(2.2, 3.4)
			deco(part({ Name = "Leaves", Size = Vector3.new(sz, sz * 0.8, sz), CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-1.2, 1.2), sz * 0.35, rng:NextNumber(-1.2, 1.2))) * CFrame.Angles(rng:NextNumber(0, 3), rng:NextNumber(0, 3), rng:NextNumber(0, 3)), Color = Color3.fromRGB(36, 70, 46):Lerp(Color3.fromRGB(60, 96, 60), rng:NextNumber(0, 0.6)), Material = M_LEAF }, b))
		end
		for _ = 1, 8 do
			deco(part({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.3, 0.3), CFrame = CFrame.new(at + Vector3.new(rng:NextNumber(-1.6, 1.6), rng:NextNumber(0.8, 2.2), rng:NextNumber(-1.6, 1.6))), Color = Color3.fromRGB(160, 30, 40), Material = Enum.Material.SmoothPlastic }, b))
		end
	end
	local function stump(at)
		local s0 = model("Stump", under)
		local r = rng:NextNumber(0.8, 1.3)
		cyl(s0, 1.4, r, CFrame.new(at + Vector3.new(0, 0.7, 0)), C.bark, Enum.Material.Wood)
		deco(cyl(s0, 0.05, r * 0.85, CFrame.new(at + Vector3.new(0, 1.42, 0)), Color3.fromRGB(150, 120, 86), Enum.Material.Wood)) -- cut rings
		deco(cyl(s0, 0.3, r * 1.02, CFrame.new(at + Vector3.new(0, 0.2, 0)), Color3.fromRGB(56, 84, 44), M_LEAF)) -- moss
	end
	local function mossyRock(at)
		local sz = rng:NextNumber(2, 4.5)
		local cf = CFrame.new(at + Vector3.new(0, sz * 0.25, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3))
		local r0 = box(under, Vector3.new(sz * 1.3, sz * 0.7, sz), cf, Color3.fromRGB(86, 88, 90), Enum.Material.Slate, "Rock")
		deco(box(under, Vector3.new(sz * 1.1, 0.2, sz * 0.8), r0.CFrame * CFrame.new(0, sz * 0.35, 0), Color3.fromRGB(58, 86, 46), M_LEAF, "Moss"))
	end
	local function log(at)
		local len = rng:NextNumber(8, 14)
		local a = rng:NextNumber(0, math.pi)
		local lg = part({ Name = "FallenLog", Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, 1.6, 1.6), CFrame = CFrame.new(at + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, a, 0), Color = Color3.fromRGB(70, 56, 46), Material = Enum.Material.Wood }, under)
		for k = -1, 1, 2 do
			deco(box(under, Vector3.new(len * 0.3, 0.2, 1.2), lg.CFrame * CFrame.new(k * len * 0.2, 0.75, 0), Color3.fromRGB(58, 86, 46), M_LEAF, "Moss"))
		end
	end
	local placed = 0
	for _ = 1, 900 do
		if placed >= 420 then
			break
		end
		local p = Vector3.new(rng:NextNumber(-430, 430), 0, rng:NextNumber(-430, 290))
		local inSwamp = math.abs(p.X + 185) < 86 and math.abs(p.Z + 120) < 76
		if not inSwamp and not nearAny(p, allTrails, 6) and not nearAny(p, keepClear, 24) then
			local roll = rng:NextNumber()
			if roll < 0.34 then
				fern(p)
			elseif roll < 0.55 then
				berryBush(p)
			elseif roll < 0.7 then
				stump(p)
			elseif roll < 0.86 then
				mossyRock(p)
			elseif roll < 0.95 then
				glowShrooms(under, p)
			else
				log(p)
			end
			placed += 1
		end
	end

	-- folders for runtime objects
	map.items = folder("Items", root)
	-- трава: кустики вдоль троп и по лугам (после всех зон и построек)
	scatterGrass(root)
	map.tracks = folder("Tracks", root)
	map.markers = folder("Markers", root)

	-- v0.9.7: the PBR pass that used to live here is GONE on purpose. Roblox locks
	-- SurfaceAppearance texture maps (ColorMap/NormalMap/RoughnessMap/MetalnessMap)
	-- to Plugin security — no runtime script may write them, and the attempt threw
	-- "The current thread cannot write 'ColorMap' (lacking capability Plugin)" which
	-- is exactly how MAP BUILD used to die while iterating Config.Textures. PBR
	-- textures must be authored in Studio at design time (place SurfaceAppearance
	-- objects on parts, or clone pre-made ones from the place); Config.Textures
	-- remains as the ID reference list for that workflow (see LOBBY_ASSETS.md §4).

	-- v0.9.5.1: intro-road validation runs HERE, at the very end of build(), so every
	-- terrain fill (plaza, lobby, fields, causeway, skirts) is in place first; running
	-- it mid-build produced false "no solid ground" warnings. IntroCut re-validates at
	-- play time and aborts the cinematic if a spawn point is ever unusable.
	if map.introRoute then
		local rayV = RaycastParams.new()
		rayV.FilterType = Enum.RaycastFilterType.Include
		rayV.FilterDescendantsInstances = { terrain }
		local bad = 0
		for _, q in ipairs(map.introRoute) do
			local hit = workspace:Raycast(Vector3.new(q.X, 60, q.Z), Vector3.new(0, -140, 0), rayV)
			if not hit or hit.Position.Y < -6 or hit.Position.Y > 30 then
				-- v0.9.7.4: terrain-only miss is not proof of void — filled pads and
				-- causeway slabs count too. Re-check against everything before calling
				-- the waypoint groundless (IntroCut still re-validates at play time).
				local hit2 = workspace:Raycast(Vector3.new(q.X, 60, q.Z), Vector3.new(0, -140, 0))
				if not hit2 or hit2.Position.Y < -6 or hit2.Position.Y > 30 then
					bad += 1
				end
			end
		end
		if bad > 0 then
			warn(("[BlackBor] intro road: %d/%d waypoint(s) without solid ground"):format(bad, #map.introRoute))
		end
	end

	-- persistent models (always streamed to clients)
	for _, m in ipairs({ map.lobby.model, E, S, T, R, B }) do
		if m:IsA("Model") then
			m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
	return map
end

-- ===================== per-match state =====================
function MapBuilder.reset(map)
	map.gateModel:PivotTo(map.gateClosedCF)
	map.gate.CanCollide = true
	map.bunkerDoor.CFrame = map.bunkerDoorCF
	map.bunkerDoor.CanCollide = true
	map.shortcutGate.CFrame = map.shortcutClosedCF
	map.shortcutGate.CanCollide = true
	map.shortcutGate.Transparency = 0
	for _, sgn in ipairs(map.shortcutSigns) do
		sgn.Transparency = 0
	end
	map.stationLight.Enabled = false
	map.stationBulb.Material = Enum.Material.Glass
	map.towerLight.Enabled = false
	map.towerBulb.Material = Enum.Material.Glass
	map.boothLight.Enabled = false
	map.relayBlink.Color = Color3.fromRGB(70, 30, 30)
	map.generatorHum:Stop()
	map.carEngine:Stop()
	map.car:PivotTo(map.carStartCF)
	map.car.PrimaryPart.Anchored = true
	for _, d in ipairs(map.car:GetDescendants()) do
		-- v0.9.5: a drive that was interrupted mid-tween leaves the wheels anchored
		-- out on the road; release them so the (restored) welds pull them home
		if d:IsA("BasePart") and d.Name == "Wheel" then
			d.Anchored = false
		end
		if d:IsA("SpotLight") then
			d.Enabled = false
		end
	end
	-- v0.9.8: the car stages on the forest road until the tower signal — its
	-- prompt goes live only when the car halts at the gate (init.server:
	-- finishArrival), so a cold prompt at the (now empty) gate would be a lie
	map.prompts.car.Enabled = false
	map.prompts.console.Enabled = false
	map.prompts.hiddenExit.Enabled = false
	for _, mk in ipairs(map.mapMarkers) do
		mk.Transparency = 0
	end
	for _, z in pairs(map.trapZones) do
		z.light.Enabled = false
		z.flare.Transparency = 1
	end
	for _, c in ipairs(map.containers) do
		c.prompt.Enabled = true
		c.part.Color = c.baseColor or c.part.Color
		c.baseColor = c.part.Color
		c.contents = nil
	end
	map.items:ClearAllChildren()
	map.tracks:ClearAllChildren()
	map.markers:ClearAllChildren()
	-- boardwalk: restore planks, then break one route
	for _, f in ipairs({ map.boardwalkA, map.boardwalkB }) do
		for _, p in ipairs(f:GetChildren()) do
			p.Transparency = 0
			p.CanCollide = true
		end
	end
	local broken = math.random() < 0.5 and map.boardwalkA or map.boardwalkB
	local planks = broken:GetChildren()
	local start = math.random(3, math.max(3, #planks - 6))
	for i = start, math.min(#planks, start + 3) do
		planks[i].Transparency = 1
		planks[i].CanCollide = false
	end
	map.brokenRoute = broken.Name
end

function MapBuilder.openShortcut(map)
	map.shortcutGate.CanCollide = false
	for _, sgn in ipairs(map.shortcutSigns) do
		sgn.Transparency = 1
	end
	TweenService:Create(map.shortcutGate, TweenInfo.new(3, Enum.EasingStyle.Quad), { CFrame = map.shortcutClosedCF * CFrame.new(0, -8.8, 0) }):Play()
end

function MapBuilder.tweenGate(map, open)
	map.gateSound:Play()
	-- tween a value and move the whole gate model (core + bars) with it
	local v = Instance.new("CFrameValue")
	v.Value = map.gate.CFrame
	v.Changed:Connect(function(cf)
		map.gateModel:PivotTo(cf)
	end)
	local tw = TweenService:Create(v, TweenInfo.new(2.4, Enum.EasingStyle.Sine), { Value = open and map.gateOpenCF or map.gateClosedCF })
	tw.Completed:Connect(function()
		v:Destroy()
	end)
	tw:Play()
	task.delay(open and 1.2 or 0, function()
		map.gate.CanCollide = not open
	end)
end

return MapBuilder

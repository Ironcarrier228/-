--[[
	Props.luau
	Модуль сборки из примитивов: стены, мебель, деревья, дороги, фонари.
	Все ресурсы процедурные — игра не зависит от Toolbox-моделей.
	Если владелец проекта добавит проверенные меши в Assets.luau (Meshes.*),
	 Landmarks/Forest смогут подставить их вместо примитивов.
]]

local Props = {}

-- Палитра (стиль: тёмный стилизованный лес)
Props.Palette = {
	Wood = Color3.fromRGB(92, 70, 48),
	WoodDark = Color3.fromRGB(62, 47, 32),
	WoodPlank = Color3.fromRGB(112, 88, 60),
	Metal = Color3.fromRGB(96, 100, 104),
	MetalDark = Color3.fromRGB(58, 61, 64),
	Concrete = Color3.fromRGB(106, 106, 100),
	Stone = Color3.fromRGB(92, 94, 92),
	Dirt = Color3.fromRGB(74, 60, 44),
	Mud = Color3.fromRGB(58, 50, 38),
	Grass = Color3.fromRGB(58, 84, 48),
	Road = Color3.fromRGB(66, 60, 52),
	Roof = Color3.fromRGB(70, 52, 44),
	Glass = Color3.fromRGB(160, 180, 190),
	Canvas = Color3.fromRGB(88, 96, 78),
	Paper = Color3.fromRGB(188, 176, 148),
	Bark = Color3.fromRGB(64, 48, 34),
	Pine = Color3.fromRGB(38, 62, 40),
	PineDark = Color3.fromRGB(30, 50, 34),
	Water = Color3.fromRGB(46, 62, 66),
	Blob = Color3.fromRGB(30, 30, 32),
}

local function mat(materialName)
	return Enum.Material[materialName]
end

-- Базовая деталь. props: Position, Size, Color, Material, Transparency, CanCollide, Anchored, Name, CFrame
function Props.Part(parent, props)
	local p = Instance.new("Part")
	p.Anchored = if props.Anchored == nil then true else props.Anchored
	p.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	p.CanTouch = false
	p.CanQuery = if props.CanQuery == nil then true else props.CanQuery
	p.Material = if props.Material then mat(props.Material) else mat("Plastic")
	p.Color = props.Color or Props.Palette.Wood
	p.Transparency = props.Transparency or 0
	p.Size = props.Size or Vector3.new(4, 1, 4)
	if props.CFrame then
		p.CFrame = props.CFrame
	elseif props.Position then
		p.Position = props.Position
	end
	p.Name = props.Name or "Prop"
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = if props.CastShadow == nil then true else props.CastShadow
	p.Parent = parent
	return p
end

function Props.Group(name, parent)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Стена с опциональным дверным проёмом.
-- room: {origin=Vector3 (ЦЕНТР ПОЛА), size=Vector3 (w,h,d), thickness, doorSide="N"/"S"/"E"/"W"/nil, doorWidth, doorHeight}
-- Стены ставятся от уровня пола вверх на h; перемычка над дверью — от doorH до h.
function Props.Walls(parent, room, wallColor, wallMaterial)
	local origin = room.origin
	local size = room.size
	local t = room.thickness or 0.5
	local doorSide = room.doorSide
	local doorW = room.doorWidth or 5
	local w, h, d = size.X, size.Y, size.Z
	-- проём не может быть выше стены
	local doorH = math.min(room.doorHeight or 7, h - 0.4)
	local walls = {}

	local function wallCFace(side)
		-- возвращает (позиция, размер) стены для стороны
		if side == "N" then
			return origin + Vector3.new(0, h / 2, d / 2), Vector3.new(w, h, t)
		elseif side == "S" then
			return origin + Vector3.new(0, h / 2, -d / 2), Vector3.new(w, h, t)
		elseif side == "E" then
			return origin + Vector3.new(w / 2, h / 2, 0), Vector3.new(t, h, d)
		else
			return origin + Vector3.new(-w / 2, h / 2, 0), Vector3.new(t, h, d)
		end
	end

	for _, side in ipairs({ "N", "S", "E", "W" }) do
		local c, s = wallCFace(side)
		if doorSide == side then
			-- две части по бокам от проёма + перемычка над дверью
			local isHorizontal = side == "N" or side == "S"
			local lateral = Vector3.new(c.X - origin.X, 0, c.Z - origin.Z)
			local span = isHorizontal and s.X or s.Z
			local sideW = (span - doorW) / 2
			if sideW > 0.2 then
				local off = doorW / 2 + sideW / 2
				if isHorizontal then
					walls[#walls + 1] = Props.Part(parent, {
						Position = c + Vector3.new(-off, 0, 0), Size = Vector3.new(sideW, h, s.Z),
						Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Wall_" .. side,
					})
					walls[#walls + 1] = Props.Part(parent, {
						Position = c + Vector3.new(off, 0, 0), Size = Vector3.new(sideW, h, s.Z),
						Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Wall_" .. side,
					})
				else
					walls[#walls + 1] = Props.Part(parent, {
						Position = c + Vector3.new(0, 0, -off), Size = Vector3.new(s.X, h, sideW),
						Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Wall_" .. side,
					})
					walls[#walls + 1] = Props.Part(parent, {
						Position = c + Vector3.new(0, 0, off), Size = Vector3.new(s.X, h, sideW),
						Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Wall_" .. side,
					})
				end
			end
			-- перемычка над дверью: отсчёт от уровня пола (origin), не от центра стены
			local lintelPos = origin + lateral + Vector3.new(0, doorH + (h - doorH) / 2, 0)
			local lintelSize = if isHorizontal then Vector3.new(doorW, h - doorH, s.Z) else Vector3.new(s.X, h - doorH, doorW)
			walls[#walls + 1] = Props.Part(parent, {
				Position = lintelPos, Size = lintelSize,
				Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Lintel",
			})
		else
			walls[#walls + 1] = Props.Part(parent, {
				Position = c, Size = s, Color = wallColor, Material = wallMaterial or "WoodPlanks", Name = "Wall_" .. side,
			})
		end
	end
	return walls
end

-- Пол
function Props.Floor(parent, origin, size, color, materialName)
	return Props.Part(parent, {
		Position = origin + Vector3.new(0, -0.15, 0),
		Size = Vector3.new(size.X, 0.3, size.Z),
		Color = color or Props.Palette.WoodDark,
		Material = materialName or "WoodPlanks",
		Name = "Floor",
	})
end

-- Двускатная крыша из двух наклонных плит.
function Props.GableRoof(parent, origin, width, depth, height, color)
	local roof = Props.Group("Roof", parent)
	local slabLen = math.sqrt((width / 2) ^ 2 + height ^ 2) + 0.8
	local angle = math.atan2(height, width / 2)
	for _, sign in ipairs({ -1, 1 }) do
		Props.Part(roof, {
			CFrame = CFrame.new(origin + Vector3.new(sign * width / 4, height / 2, 0))
				* CFrame.Angles(0, 0, sign * -angle)
				* CFrame.new(0, 0, 0),
			Size = Vector3.new(slabLen, 0.4, depth + 1.2),
			Color = color or Props.Palette.Roof,
			Material = "WoodPlanks",
			Name = "RoofSlab",
		})
	end
	return roof
end

function Props.Table(parent, position, w, d, h, color)
	local g = Props.Group("Table", parent)
	Props.Part(g, {
		Position = position + Vector3.new(0, h, 0), Size = Vector3.new(w, 0.3, d),
		Color = color or Props.Palette.WoodPlank, Material = "WoodPlanks", Name = "Top",
	})
	for _, ox in ipairs({ -1, 1 }) do
		for _, oz in ipairs({ -1, 1 }) do
			Props.Part(g, {
				Position = position + Vector3.new(ox * (w / 2 - 0.3), h / 2, oz * (d / 2 - 0.3)),
				Size = Vector3.new(0.4, h, 0.4), Color = Props.Palette.WoodDark, Name = "Leg",
				CanCollide = false,
			})
		end
	end
	return g
end

function Props.Crate(parent, position, size, color)
	-- size может быть числом (куб) или Vector3: нормализуем, иначе
	-- Vector3.new(0, <Vector3>, 0) упадёт в рантайме
	local s = size or Vector3.new(2.4, 2.4, 2.4)
	if type(s) == "number" then
		s = Vector3.new(s, s, s)
	end
	return Props.Part(parent, {
		Position = position + Vector3.new(0, s.Y / 2, 0),
		Size = s,
		Color = color or Props.Palette.Wood,
		Material = "WoodPlanks",
		Name = "Crate",
	})
end

function Props.Cabinet(parent, position, w, h, d, color)
	return Props.Part(parent, {
		Position = position + Vector3.new(0, h / 2, 0),
		Size = Vector3.new(w, h, d),
		Color = color or Props.Palette.WoodDark,
		Material = "Wood",
		Name = "Cabinet",
	})
end

function Props.Shelf(parent, position, w, d, h, color)
	local g = Props.Group("Shelf", parent)
	for i = 0, 2 do
		Props.Part(g, {
			Position = position + Vector3.new(0, 1 + i * (h / 2.6), 0),
			Size = Vector3.new(w, 0.25, d),
			Color = color or Props.Palette.Wood,
			Material = "WoodPlanks",
			Name = "ShelfBoard",
		})
	end
	Props.Part(g, {
		Position = position + Vector3.new(-w / 2 + 0.15, h / 2, 0), Size = Vector3.new(0.3, h, d),
		Color = Props.Palette.WoodDark, Name = "Side", CanCollide = false,
	})
	Props.Part(g, {
		Position = position + Vector3.new(w / 2 - 0.15, h / 2, 0), Size = Vector3.new(0.3, h, d),
		Color = Props.Palette.WoodDark, Name = "Side", CanCollide = false,
	})
	return g
end

-- Фонарь с точечным светом. Свет использовать ЭКОНОМНО (мало на карту).
function Props.Lantern(parent, position, color, range, brightness)
	local g = Props.Group("Lantern", parent)
	local glass = Props.Part(g, {
		Position = position, Size = Vector3.new(0.6, 0.8, 0.6),
		Color = color or Color3.fromRGB(255, 214, 150), Material = "Neon", Name = "Glass",
		CanCollide = false, CastShadow = false,
	})
	g.PrimaryPart = glass
	local light = Instance.new("PointLight")
	light.Color = color or Color3.fromRGB(255, 200, 130)
	light.Range = range or 18
	light.Brightness = brightness or 0.7
	light.Shadows = false
	light.Parent = glass
	return g
end

-- Дорога/тропа по.waypoints (плоские сегменты, CanCollide=false).
function Props.Path(parent, waypoints, width, color, materialName, yOffset)
	local g = Props.Group("Path", parent)
	for i = 1, #waypoints - 1 do
		local a, b = waypoints[i], waypoints[i + 1]
		local mid = (a + b) / 2
		local delta = b - a
		local len = Vector3.new(delta.X, 0, delta.Z).Magnitude
		if len > 0.5 then
			local yaw = math.atan2(delta.X, delta.Z)
			Props.Part(g, {
				CFrame = CFrame.new(mid + Vector3.new(0, yOffset or 0.06, 0)) * CFrame.Angles(0, yaw, 0),
				Size = Vector3.new(width or 6, 0.12, len + (width or 6) * 0.4),
				Color = color or Props.Palette.Road,
				Material = materialName or "Slate",
				Name = "RoadSeg",
				CanCollide = false,
				CastShadow = false,
			})
		end
	end
	return g
end

-- Мостки над болотом.
function Props.Boardwalk(parent, waypoints, width)
	local g = Props.Group("Boardwalk", parent)
	for i = 1, #waypoints - 1 do
		local a, b = waypoints[i], waypoints[i + 1]
		local mid = (a + b) / 2
		local delta = b - a
		local len = Vector3.new(delta.X, 0, delta.Z).Magnitude
		if len > 0.5 then
			local yaw = math.atan2(delta.X, delta.Z)
			Props.Part(g, {
				CFrame = CFrame.new(mid + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, yaw, 0),
				Size = Vector3.new(width or 4, 0.3, len),
				Color = Props.Palette.Wood,
				Material = "WoodPlanks",
				Name = "Walkway",
			})
			-- перила-стойки
			local posts = math.max(2, math.floor(len / 8))
			for pi = 0, posts do
				local t = pi / posts
				local pp = a:Lerp(b, t)
				Props.Part(g, {
					Position = pp + Vector3.new(0, 0.4, 0), Size = Vector3.new(0.3, 2, 0.3),
					Color = Props.Palette.WoodDark, Name = "Post", CanCollide = false,
				})
			end
		end
	end
	return g
end

-- Простое дерево: ствол + 2–3 яруса крон (стилизованные «ёлки»).
function Props.Tree(parent, position, rng, scaleMul)
	local g = Props.Group("Tree", parent)
	local s = scaleMul or 1
	local trunkH = (7 + rng:NextNumber() * 4) * s
	Props.Part(g, {
		Position = position + Vector3.new(0, trunkH / 2, 0),
		Size = Vector3.new(0.9 * s, trunkH, 0.9 * s),
		Color = Props.Palette.Bark,
		Material = "Wood",
		Name = "Trunk",
	})
	local layers = 2 + rng:NextInteger(0, 1)
	local y = trunkH * 0.55
	for li = 1, layers do
		local t = li / layers
		local radius = (5.4 - 2.6 * t) * s * (0.9 + rng:NextNumber() * 0.25)
		local layerH = 3.4 * s
		Props.Part(g, {
			Position = position + Vector3.new(0, y + li * layerH * 0.72, 0),
			Size = Vector3.new(radius, layerH, radius),
			Color = if rng:NextNumber() < 0.5 then Props.Palette.Pine else Props.Palette.PineDark,
			Material = "Grass",
			Name = "Canopy",
			CanCollide = li == 1,
		})
	end
	return g
end

function Props.Bush(parent, position, rng)
	local s = 1.6 + rng:NextNumber() * 1.6
	return Props.Part(parent, {
		Position = position + Vector3.new(0, s / 2.4, 0),
		Size = Vector3.new(s * 1.4, s, s * 1.4),
		Color = Props.Palette.PineDark,
		Material = "Grass",
		Name = "Bush",
	})
end

function Props.Rock(parent, position, rng)
	local s = 1.3 + rng:NextNumber() * 2.8
	return Props.Part(parent, {
		Position = position + Vector3.new(0, s / 3, 0),
		Size = Vector3.new(s * 1.3, s * 0.7, s),
		Color = Props.Palette.Stone,
		Material = "Slate",
		Name = "Rock",
		CFrame = CFrame.new(position + Vector3.new(0, s / 3, 0))
			* CFrame.Angles(rng:NextNumber() * 0.4 - 0.2, rng:NextNumber() * 6.28, rng:NextNumber() * 0.4 - 0.2),
	})
end

-- Поваленное дерево (блокер маршрута).
function Props.FallenTree(parent, position, yaw)
	local g = Props.Group("FallenTree", parent)
	Props.Part(g, {
		CFrame = CFrame.new(position + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, yaw, math.rad(4)),
		Size = Vector3.new(2, 2, 19),
		Color = Props.Palette.Bark,
		Material = "Wood",
		Name = "Trunk",
	})
	Props.Part(g, {
		CFrame = CFrame.new(position + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, yaw + 0.7, 0),
		Size = Vector3.new(0.6, 0.6, 7.5),
		Color = Props.Palette.PineDark,
		Name = "Branch",
		CanCollide = false,
	})
	return g
end

-- Туманная склейка (плоские полупрозрачные плиты) для болота.
function Props.MistPatch(parent, position, size)
	return Props.Part(parent, {
		Position = position + Vector3.new(0, 2.5, 0),
		Size = size or Vector3.new(60, 5, 60),
		Color = Color3.fromRGB(150, 160, 165),
		Transparency = 0.82,
		Material = "SmoothPlastic",
		Name = "Mist",
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
end

-- Текстовая табличка на детали (SurfaceGui).
function Props.SurfaceLabel(parentPart, text, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Face = opts.Face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.PixelsPerStud or 24
	gui.Adornee = parentPart
	gui.Parent = parentPart

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = opts.Color or Color3.fromRGB(230, 226, 210)
	label.TextScaled = true
	label.Font = opts.Font or Enum.Font.GothamBold
	label.Parent = gui
	return gui
end

-- Табличка на столбе.
function Props.SignPost(parent, position, text, faceYaw)
	local g = Props.Group("SignPost", parent)
	Props.Part(g, {
		Position = position + Vector3.new(0, 2, 0), Size = Vector3.new(0.4, 4, 0.4),
		Color = Props.Palette.WoodDark, Name = "Post",
	})
	local board = Props.Part(g, {
		Position = position + Vector3.new(0, 3.4, 0), Size = Vector3.new(5, 1.6, 0.25),
		Color = Props.Palette.Wood, Material = "WoodPlanks", Name = "Board",
	})
	if faceYaw then
		board.CFrame = board.CFrame * CFrame.Angles(0, faceYaw, 0)
	end
	Props.SurfaceLabel(board, text, { PixelsPerStud = 16 })
	return g
end

-- Забор между двумя точками.
function Props.Fence(parent, a, b)
	local g = Props.Group("Fence", parent)
	local delta = b - a
	local len = Vector3.new(delta.X, 0, delta.Z).Magnitude
	if len < 0.5 then
		return g
	end
	local yaw = math.atan2(delta.X, delta.Z)
	local mid = (a + b) / 2
	Props.Part(g, {
		CFrame = CFrame.new(mid + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, yaw, 0),
		Size = Vector3.new(0.25, 0.25, len), Color = Props.Palette.WoodDark, Name = "Rail",
	})
	Props.Part(g, {
		CFrame = CFrame.new(mid + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, yaw, 0),
		Size = Vector3.new(0.25, 0.25, len), Color = Props.Palette.WoodDark, Name = "Rail2",
	})
	local posts = math.max(2, math.floor(len / 5))
	for i = 0, posts do
		local pp = a:Lerp(b, i / posts)
		Props.Part(g, {
			Position = pp + Vector3.new(0, 0.9, 0), Size = Vector3.new(0.3, 1.8, 0.3),
			Color = Props.Palette.Wood, Name = "FencePost", CanCollide = false,
		})
	end
	return g
end

return Props
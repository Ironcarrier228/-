--[[
	MapOverlay.luau
	Полноэкранная карта нацпарка «Чёрный бор»: зоны, тропы, ориентиры,
	машина эвакуации — всё рисуется из данных World.luau (не картинкой).
	Маркер игрока обновляется в реальном времени.
	Открывается клавишей M (действие «map») или из кнопки меню; закрывается
	M или кликом по затемнению.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))
local Widgets = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("Widgets"))

local THEME = Widgets.THEME

local MapOverlay = {}

local els = {}
local open = false

-- Мир 640x640 стадов -> 640x640 px: 1 px = 1 стада
local HALF = World.HalfSize or 320

local function pxX(x)
	return x + HALF
end
local function pxY(z)
	return HALF - z
end

local ZONE_COLORS = {
	swamp = Color3.fromRGB(74, 116, 96),
	sawmill = Color3.fromRGB(150, 106, 52),
	camp = Color3.fromRGB(86, 108, 140),
}

function MapOverlay.Init(gui)
	local screen = Widgets.make("Frame", {
		Name = "MapOverlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 40,
	}, gui)
	els.screen = screen

	-- клик по затемнению закрывает карту
	local dim = Widgets.make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(6, 8, 10),
		BackgroundTransparency = 0.45,
		Text = "",
		AutoButtonColor = false,
		ZIndex = 41,
	}, screen)
	dim.MouseButton1Click:Connect(MapOverlay.Close)

	local panel = Widgets.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(HALF * 2 + 24, HALF * 2 + 64),
		BackgroundColor3 = Color3.fromRGB(18, 22, 26),
		BorderSizePixel = 0,
		ZIndex = 42,
	}, screen)
	Widgets.round(panel, 10)
	Widgets.border(panel, THEME.Border or Color3.fromRGB(58, 66, 75), 1)

	Widgets.label(panel, "НАЦПАРК «ЧЁРНЫЙ БОР» — КАРТА ПАРКА", {
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.fromOffset(0, 8),
		Font = Enum.Font.GothamBold,
		TextColor3 = THEME.Accent or Color3.fromRGB(232, 179, 75),
		ZIndex = 43,
	})
	Widgets.label(panel, "M или клик по фону — закрыть · жёлтые точки — ориентиры, зелёная — машина эвакуации", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(0, HALF * 2 + 42),
		Font = Enum.Font.Gotham,
		TextColor3 = THEME.TextDim,
		ZIndex = 43,
	})

	-- поле карты
	local mapFrame = Widgets.make("Frame", {
		Position = UDim2.fromOffset(12, 40),
		Size = UDim2.fromOffset(HALF * 2, HALF * 2),
		BackgroundColor3 = Color3.fromRGB(24, 30, 26),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 43,
	}, panel)
	els.mapFrame = mapFrame

	-- зоны
	for _, zone in ipairs(World.Zones or {}) do
		local bounds = zone.bounds
		local minX, minZ, maxX, maxZ = bounds[1], bounds[2], bounds[3], bounds[4]
		local frame = Widgets.make("Frame", {
			Position = UDim2.fromOffset(pxX(minX), pxY(maxZ)),
			Size = UDim2.fromOffset((maxX - minX), (maxZ - minZ)),
			BackgroundColor3 = ZONE_COLORS[zone.id] or Color3.fromRGB(90, 90, 90),
			BackgroundTransparency = 0.65,
			BorderSizePixel = 0,
			ZIndex = 44,
		}, mapFrame)
		Widgets.label(frame, string.upper(zone.name or zone.id), {
			Size = UDim2.new(1, -8, 0, 16),
			Position = UDim2.fromOffset(4, 2),
			Font = Enum.Font.GothamMedium,
			TextColor3 = Color3.fromRGB(220, 226, 220),
			TextXAlignment = Enum.TextXAlignment.Left,
			ZIndex = 45,
		})
	end

	-- тропы
	for _, routeName in ipairs({ "RouteMain", "RouteSawmill", "RouteSwamp", "RouteBunker" }) do
		local route = World[routeName]
		if route then
			for i = 1, #route - 1 do
				local a, b = route[i], route[i + 1]
				local ax, ay = pxX(a.X), pxY(a.Z)
				local bx, by = pxX(b.X), pxY(b.Z)
				local dx, dy = bx - ax, by - ay
				local len = math.sqrt(dx * dx + dy * dy)
				if len > 1 then
					Widgets.make("Frame", {
						AnchorPoint = Vector2.new(0, 0.5),
						Position = UDim2.fromOffset(ax, ay),
						Size = UDim2.fromOffset(len, 3),
						Rotation = math.deg(math.atan2(dy, dx)),
						BackgroundColor3 = Color3.fromRGB(120, 104, 78),
						BackgroundTransparency = 0.25,
						BorderSizePixel = 0,
						ZIndex = 44,
					}, mapFrame)
				end
			end
		end
	end

	-- ориентиры
	for id, landmark in pairs(World.Landmarks or {}) do
		local pos = landmark.pos
		Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(pxX(pos.X), pxY(pos.Z)),
			Size = UDim2.fromOffset(10, 10),
			BackgroundColor3 = THEME.Accent or Color3.fromRGB(232, 179, 75),
			BorderSizePixel = 0,
			ZIndex = 46,
		}, mapFrame)
		Widgets.label(mapFrame, landmark.name or id, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromOffset(pxX(pos.X), pxY(pos.Z) + 7),
			Size = UDim2.fromOffset(130, 14),
			Font = Enum.Font.GothamMedium,
			TextColor3 = Color3.fromRGB(226, 230, 232),
			ZIndex = 46,
		})
	end

	-- машина эвакуации
	Widgets.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(pxX(World.CarPos.X), pxY(World.CarPos.Z)),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.fromRGB(120, 200, 120),
		BorderSizePixel = 0,
		ZIndex = 46,
	}, mapFrame)

	-- маркер игрока
	els.player = Widgets.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(8, 8),
		BackgroundColor3 = Color3.fromRGB(245, 245, 245),
		BorderSizePixel = 0,
		ZIndex = 47,
	}, mapFrame)

	RunService.RenderStepped:Connect(function()
		if not open then
			return
		end
		local char = Players.LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and els.player then
			els.player.Position = UDim2.fromOffset(
				math.clamp(pxX(hrp.Position.X), 0, HALF * 2),
				math.clamp(pxY(hrp.Position.Z), 0, HALF * 2))
		end
	end)
end

function MapOverlay.Open()
	if els.screen then
		open = true
		els.screen.Visible = true
	end
end

function MapOverlay.Close()
	open = false
	if els.screen then
		els.screen.Visible = false
	end
end

function MapOverlay.Toggle()
	if open then
		MapOverlay.Close()
	else
		MapOverlay.Open()
	end
end

return MapOverlay
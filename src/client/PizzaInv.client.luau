--!nonstrict
-- ============================================================================
-- BLACKBOR · v0.9.8 — the pizza-slice inventory
-- ============================================================================
-- The interface the player asked for: an inventory shaped as a whole pizza.
-- Every item the player carries becomes one pizza slice; the active item
-- glows. Under the pie — a caption legend (RU by default, RU-safe
-- SourceSans). Opens and closes with I / gamepad L1 / the pizza button the
-- client script puts on the HUD.
--
-- Pure client-side: all data comes from player attributes the server already
-- keeps (Spares, Medkits, Carry, Found, Lang), so there is nothing to sync.
-- Client.client.luau wires the keys/buttons to this script through the shared
-- state on U (see the wiring note at the bottom).
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locales = require(Shared:WaitForChild("Locales"))
local Theme = require(Shared:WaitForChild("Theme"))

-- ===================== language =====================
-- RU is the default everywhere; the server mirrors the saved language into the
-- "Lang" attribute, so this script never needs a remote call.
local function lang()
	return player:GetAttribute("Lang") == "en" and "en" or "ru"
end
local function L(key, ...)
	return Locales.get(lang(), key, ...)
end

-- ===================== item model =====================
-- Slice order around the pie — stable, so the layout never jumps when counts
-- change. Objectives (Found) come last, in the order given here.
local SLICE_KINDS = {
	"spareBattery", "medkit", "bunkerKey", "antenna", "fuelCan", "relayFuse",
	"generator", "towerPanel", "radioRelay", "records",
}
-- slice tints — one warm family, toppings differ so a glance tells slices apart
local TOPPING_COLORS = {
	Color3.fromRGB(208, 62, 52),  -- pepperoni
	Color3.fromRGB(96, 168, 96),  -- basil
	Color3.fromRGB(122, 92, 210), -- mystery
	Color3.fromRGB(232, 148, 60), -- cheddar burst
	Color3.fromRGB(190, 80, 70),  -- blood sausage (it is the forest, after all)
	Color3.fromRGB(240, 224, 150),-- extra cheese
}

-- counts the player actually carries, in slot order
local function collectItems()
	local list = {}
	local seen = {}
	local spares = player:GetAttribute("Spares") or 0
	if spares > 0 then
		table.insert(list, { key = "spareBattery", count = spares, tint = TOPPING_COLORS[3] })
		seen.spareBattery = true
	end
	local meds = player:GetAttribute("Medkits") or 0
	if meds > 0 then
		table.insert(list, { key = "medkit", count = meds, tint = TOPPING_COLORS[1] })
		seen.medkit = true
	end
	local carry = player:GetAttribute("Carry") or ""
	for key in string.gmatch(carry, "[^,]+") do
		if Config.Items[key] and not seen[key] then
			table.insert(list, { key = key, count = 1, tint = TOPPING_COLORS[(#list % #TOPPING_COLORS) + 1] })
			seen[key] = true
		end
	end
	local found = player:GetAttribute("Found") or ""
	for key in string.gmatch(found, "[^,]+") do
		if not seen[key] then
			table.insert(list, { key = key, count = 1, tint = TOPPING_COLORS[(#list % #TOPPING_COLORS) + 1] })
			seen[key] = true
		end
	end
	table.sort(list, function(a, b)
		local ia, ib = 99, 99
		for i, k in ipairs(SLICE_KINDS) do
			if k == a.key then
				ia = i
			end
			if k == b.key then
				ib = i
			end
		end
		return ia < ib
	end)
	return list
end

-- ===================== pie-vector drawing =====================
-- A slice is built from plain frames: a rounded-square cheese body (the
-- UICorner radii give the rounded-crust look at any scale), a capsule crust
-- bar on the outer rim, a sauce hint and two toppings. The whole slice frame
-- is rotated to its angle on the pie. No meshes, no images — crisp vectors
-- (as the request asked) that stay readable on phones.

local function pieSlice(parent, size, tint)
	local body = Instance.new("Frame")
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromOffset(size * 0.94, size * 0.94)
	body.BackgroundColor3 = Theme.Color.cheese
	body.BorderSizePixel = 0
	body.Parent = parent
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0.2, 0)
	bc.Parent = body
	-- crust: a capsule along the outer edge (top of the unrotated slice)
	local crust = Instance.new("Frame")
	crust.AnchorPoint = Vector2.new(0.5, 0)
	crust.Position = UDim2.new(0.5, 0, -0.06, 0)
	crust.Size = UDim2.new(0.98, 0, 0.18, 0)
	crust.BackgroundColor3 = Theme.Color.crust
	crust.BorderSizePixel = 0
	crust.Parent = body
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(1, 0)
	cc.Parent = crust
	-- sauce hint, a third of the way in from the tip
	local sauce = Instance.new("Frame")
	sauce.AnchorPoint = Vector2.new(0.5, 0.5)
	sauce.Position = UDim2.new(0.5, 0, 0.7, 0)
	sauce.Size = UDim2.new(0.46, 0, 0.26, 0)
	sauce.BackgroundColor3 = Theme.Color.sauce
	sauce.BackgroundTransparency = 0.3
	sauce.BorderSizePixel = 0
	sauce.Parent = body
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0.5, 0)
	sc.Parent = sauce
	-- two toppings
	for i = 1, 2 do
		local top = Instance.new("Frame")
		top.AnchorPoint = Vector2.new(0.5, 0.5)
		top.Position = UDim2.new(0.5, (i == 1 and -0.2 or 0.18), 0.52 + (i == 1 and -0.06 or 0.05), 0)
		top.Size = UDim2.fromOffset(size * 0.14, size * 0.14)
		top.BackgroundColor3 = tint or Theme.Color.sauce
		top.BorderSizePixel = 0
		top.Parent = body
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(1, 0)
		tc.Parent = top
	end
	return body
end

-- ===================== the panel =====================
local gui = Instance.new("ScreenGui")
gui.Name = "PizzaInvGui"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 30
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(560, 470)
panel.BackgroundColor3 = Color3.fromRGB(24, 20, 18)
panel.BackgroundTransparency = 0.08
panel.BorderSizePixel = 0
panel.Parent = gui
local pc = Instance.new("UICorner")
pc.CornerRadius = UDim.new(0.06, 0)
pc.Parent = panel
local stroke = Instance.new("UIStroke")
stroke.Color = Theme.Color.crust
stroke.Thickness = 2
stroke.Transparency = 0.25
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.AnchorPoint = Vector2.new(0.5, 0)
title.Position = UDim2.new(0.5, 0, 0, 10)
title.Size = UDim2.new(1, -60, 0, 34)
title.BackgroundTransparency = 1
title.Font = Enum.Font.SourceSansBold
title.TextSize = 24
title.TextColor3 = Theme.Color.cheese
title.TextStrokeTransparency = 0.6
title.Text = ""
title.Parent = panel

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0)
closeBtn.Position = UDim2.new(1, -10, 0, 10)
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.BackgroundColor3 = Theme.Color.sauce
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.SourceSansBold
closeBtn.TextSize = 18
closeBtn.Text = "✕"
closeBtn.TextColor3 = Color3.fromRGB(255, 236, 214)
closeBtn.AutoButtonColor = true
closeBtn.Parent = panel
local cbCorner = Instance.new("UICorner")
cbCorner.CornerRadius = UDim.new(0.4, 0)
cbCorner.Parent = closeBtn

-- the pie: a plate disc with slices around the rim
local pie = Instance.new("Frame")
pie.AnchorPoint = Vector2.new(0.5, 0.5)
pie.Position = UDim2.new(0.5, 0, 0.42, 0)
pie.Size = UDim2.fromOffset(330, 330)
pie.BackgroundTransparency = 1
pie.Parent = panel

local plate = Instance.new("Frame")
plate.AnchorPoint = Vector2.new(0.5, 0.5)
plate.Position = UDim2.fromScale(0.5, 0.5)
plate.Size = UDim2.fromOffset(320, 320)
plate.BackgroundColor3 = Color3.fromRGB(34, 28, 24)
plate.BorderSizePixel = 0
plate.Parent = pie
local plCorner = Instance.new("UICorner")
plCorner.CornerRadius = UDim.new(1, 0)
plCorner.Parent = plate

-- legend under the pie: one caption per slice, wrapping in rows of three
local legend = Instance.new("Frame")
legend.AnchorPoint = Vector2.new(0.5, 1)
legend.Position = UDim2.new(0.5, 0, 1, -34)
legend.Size = UDim2.new(1, -40, 0, 120)
legend.BackgroundTransparency = 1
legend.Parent = panel
local legendLayout = Instance.new("UIListLayout")
legendLayout.FillDirection = Enum.FillDirection.Horizontal
legendLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
legendLayout.VerticalAlignment = Enum.VerticalAlignment.Center
legendLayout.Wrapping = Enum.TextWrapping.Wrap
legendLayout.SortOrder = Enum.SortOrder.LayoutOrder
legendLayout.Padding = UDim.new(0, 6)
legendLayout.Parent = legend

-- the brand line — Creepster, Latin-only by design (Theme font policy)
local brand = Instance.new("TextLabel")
brand.AnchorPoint = Vector2.new(0.5, 0)
brand.Position = UDim2.new(0.5, 0, 1, -24)
brand.Size = UDim2.new(1, -24, 0, 20)
brand.BackgroundTransparency = 1
brand.Font = Enum.Font.Creepster
brand.TextSize = 17
brand.TextColor3 = Theme.Color.cheese
brand.TextTransparency = 0.35
brand.Text = "Blackbor Pizzeria"
brand.Parent = panel

-- ===================== state =====================
local slices = {}
local pulseConn = nil

local function clearSlices()
	for _, s in ipairs(slices) do
		if s.widget and s.widget.Parent then
			s.widget:Destroy()
		end
	end
	for _, d in ipairs(legend:GetChildren()) do
		if d:IsA("TextLabel") then
			d:Destroy()
		end
	end
	slices = {}
end

-- one slice: the wedge + a count badge; the caption lives in the legend below
local function buildSlice(item, index, total)
	local angle = (index / total) * 360 -- clockwise from the top
	local rad = math.rad(angle - 90)
	local SIZE = 96
	local cx = 165 + math.cos(rad) * 92
	local cy = 165 + math.sin(rad) * 92
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromOffset(cx, cy)
	holder.Size = UDim2.fromOffset(SIZE, SIZE)
	holder.BackgroundTransparency = 1
	holder.Parent = pie
	-- the body is a square frame rotated so its crust bar faces outward:
	-- crust sits at the TOP of the unrotated frame, so rotate by angle (0° = up)
	local body = pieSlice(holder, SIZE, item.tint)
	body.Rotation = angle
	if item.count > 1 then
		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.new(0.5, math.cos(rad) * 40, 0.5, math.sin(rad) * 40)
		badge.Size = UDim2.fromOffset(24, 24)
		badge.BackgroundColor3 = Theme.Color.crust
		badge.BorderSizePixel = 0
		badge.Parent = holder
		local bc2 = Instance.new("UICorner")
		bc2.CornerRadius = UDim.new(1, 0)
		bc2.Parent = badge
		local bt = Instance.new("TextLabel")
		bt.Size = UDim2.fromScale(1, 1)
		bt.BackgroundTransparency = 1
		bt.Font = Enum.Font.SourceSansBold
		bt.TextSize = 15
		bt.TextColor3 = Color3.fromRGB(255, 240, 220)
		bt.Text = "x" .. item.count
		bt.Parent = badge
	end
	-- legend caption
	local cap = Instance.new("TextLabel")
	cap.Size = UDim2.fromOffset(160, 26)
	cap.BackgroundTransparency = 1
	cap.Font = Enum.Font.SourceSans
	cap.TextSize = 15
	cap.TextColor3 = Color3.fromRGB(235, 224, 205)
	cap.TextStrokeTransparency = 0.55
	cap.Text = L("item." .. item.key .. (item.count > 1 and ".name" or ""))
	cap.LayoutOrder = index
	cap.Parent = legend
	return { widget = holder, body = body, item = item }
end

local function refresh()
	clearSlices()
	local items = collectItems()
	if #items == 0 then
		title.Text = L("inv.empty")
		return
	end
	title.Text = L("inv.title")
	for i, item in ipairs(items) do
		table.insert(slices, buildSlice(item, i, #items))
	end
end

-- the slice "in hand" (Carry first, else the medkit) breathes — the active
-- slot readout the request asked for
local function startPulse()
	if pulseConn then
		return
	end
	local t = 0
	pulseConn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		local k = (math.sin(t * 3.2) + 1) * 0.5
		local carryKey = (player:GetAttribute("Carry") or ""):match("[^,]+")
		for _, s in ipairs(slices) do
			if s.item.key == carryKey or (not carryKey and s.item.key == "medkit") then
				s.body.BackgroundTransparency = 0.14 * (1 - k)
				local glow = s.widget:FindFirstChildOfClass("UIStroke")
				if not glow then
					glow = Instance.new("UIStroke")
					glow.Color = Theme.Color.cheese
					glow.Thickness = 2.5
					glow.Parent = s.widget
				end
				glow.Transparency = 0.25 + 0.45 * (1 - k)
			end
		end
	end)
end

-- ===================== open/close =====================
local function open()
	refresh()
	gui.Enabled = true
	panel.Size = UDim2.fromOffset(500, 410)
	TweenService:Create(panel, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(560, 470) }):Play()
	startPulse()
end

local function close()
	if pulseConn then
		pulseConn:Disconnect()
		pulseConn = nil
	end
	TweenService:Create(panel, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.fromOffset(500, 410) }):Play()
	task.delay(0.15, function()
		if gui.Enabled then
			gui.Enabled = false
		end
	end)
end

local function toggle()
	if gui.Enabled then
		close()
	else
		open()
	end
end

closeBtn.MouseButton1Click:Connect(close)

-- ===================== wiring =====================
-- Client.client.luau owns the HUD and the keybinds. It publishes its U table
-- into a shared registry (ReplicatedStorage.BBShared) and, on load, hands over
-- the pizza button + the I-key hook. This script registers itself there the
-- same way, so either order of the two scripts starting works.
local REGISTRY = ReplicatedStorage:FindFirstChild("BBShared")
if not REGISTRY then
	REGISTRY = Instance.new("Folder")
	REGISTRY.Name = "BBShared"
	REGISTRY.Parent = ReplicatedStorage
end
local api = { toggle = toggle, refresh = refresh, open = open, close = close }
local registry = REGISTRY:FindFirstChild("PizzaInv")
if not registry then
	registry = Instance.new("ObjectValue")
	registry.Name = "PizzaInv"
	registry.Parent = REGISTRY
end
registry.Value = api

-- keep the pie in sync with attribute changes while the panel is open
for _, attr in ipairs({ "Spares", "Medkits", "Carry", "Found", "Lang" }) do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if gui.Enabled then
			refresh()
		end
	end)
end
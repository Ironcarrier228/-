-- Client (LocalScript, StarterPlayer.StarterPlayerScripts.Client)
-- UI, input, camera, local flashlight and atmosphere for "Black Pine".
-- The client only shows things and sends requests; the server decides everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local ProximityPromptService = game:GetService("ProximityPromptService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Audio = require(Shared:WaitForChild("Audio"))
local Locales = require(Shared:WaitForChild("Locales")) -- v0.9.8: RU/EN interface text
local Theme = require(Shared:WaitForChild("Theme"))     -- v0.9.8: RU-safe typography + pizza palette
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local R = {}
for _, n in ipairs({ "Lobby", "Profile", "Match", "Notify", "Radio", "Fx", "Ending", "Intro", "Request" }) do
	R[n] = Remotes:WaitForChild(n)
end
	local camera = workspace.CurrentCamera
	local U = {} -- v0.8: rarely used helpers live here (keeps the script under the local-variable limit)

-- ===================== state =====================
local profile = nil
local lobbyData = nil
local matchData = nil
local settings = table.clone(Config.DefaultSettings)
settings.binds = {}
U.lang = (settings.lang or "ru") -- v0.9.8: active interface language, synced from the profile
local inEnding = false
local applyGraphics -- defined below
local warned = {}     -- dark-place warnings already shown this match
local radioLog = {}
local evidenceSeen = {}
local touchUI = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local function status()
	return player:GetAttribute("Status") or "lobby"
end
local function inMatch()
	local s = status()
	return s ~= "lobby" and matchData ~= nil and matchData.active
end
local function myClass()
	return Config.class(player:GetAttribute("Class") or (profile and profile.lastClass) or "Novice")
end

-- ===================== sound =====================
local groups = {}
for _, n in ipairs({ "Master", "Music", "Scare" }) do
	local g = Instance.new("SoundGroup")
	g.Name = "BB_" .. n
	g.Parent = SoundService
	groups[n] = g
end
groups.Music.Parent = groups.Master
groups.Scare.Parent = groups.Master

local function sound2D(name, looped, group)
	local s = Audio.make(name, SoundService, { Looped = looped or false })
	s.SoundGroup = group or (Config.ScareSounds[name] and groups.Scare) or groups.Master
	return s
end
local function playOnce(name, speed)
	local s = sound2D(name, false)
	if speed then
		s.PlaybackSpeed = speed
	end
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(15, function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end
local ambForest = sound2D("BB_AmbForest", true)
local ambLobby = sound2D("BB_AmbLobby", true)
local birds = sound2D("BB_Birds", true)
local heartbeat = sound2D("BB_Heartbeat", true)
local breath = sound2D("BB_Breath", true)
local staticLoop = sound2D("BB_RadioStatic", true)
local lobbyMusic = sound2D("BB_LobbyMusic", true, groups.Music) -- v0.9.6: loops while in the lobby
local endingMusic = nil

local function applyAudioSettings()
	groups.Master.Volume = settings.master
	groups.Music.Volume = settings.music
	groups.Scare.Volume = settings.scare
	UserInputService.MouseDeltaSensitivity = settings.sens
end

-- ===================== UI helpers =====================
local WARM = Color3.fromRGB(240, 210, 160)
local COLD = Color3.fromRGB(170, 200, 215)
local RED = Color3.fromRGB(230, 90, 80)
local GOOD = Color3.fromRGB(140, 210, 140)
local PANEL = Color3.fromRGB(14, 11, 11)
-- v0.6 fonts: gothic blackletter titles, an old-book serif for text, handwriting for hints
-- v0.9.8 typography: SourceSans for ALL functional text — it is the only
-- family guaranteed to carry Cyrillic, and the interface is RU-first now.
-- Decorative fonts (Creepster/SpecialElite) stay on Latin-only brand lines.
local FONT = Enum.Font.SourceSans
local FONT_B = Enum.Font.SourceSansBold
local TITLE = Enum.Font.Creepster -- v0.8: scratchy horror titles (closest built-in to the sample)
local HAND = Enum.Font.Kalam
local BLOOD = Color3.fromRGB(170, 34, 28)
local BONE = Color3.fromRGB(226, 214, 190)
local TONE = { info = COLD, good = GOOD, warn = WARM, bad = RED }

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function round(o, r)
	make("UICorner", { CornerRadius = r or UDim.new(0, 10) }, o)
	return o
end
local function stroke(o, color, t)
	return make("UIStroke", { Color = color or Color3.fromRGB(70, 85, 90), Thickness = t or 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, o)
end
local function label(parent, props)
	local base = { BackgroundTransparency = 1, Font = FONT, TextColor3 = COLD, TextScaled = true, TextWrapped = true, Text = "" }
	for k, v in pairs(props) do
		if k ~= "MaxSize" then
			base[k] = v
		end
	end
	local l = make("TextLabel", base, parent)
	if base.TextScaled then
		make("UITextSizeConstraint", { MaxTextSize = props.MaxSize or 22, MinTextSize = 9 }, l)
	end
	return l
end
local function button(parent, props, onClick)
	local base = { BackgroundColor3 = Color3.fromRGB(40, 52, 54), Font = FONT_B, TextColor3 = Color3.new(1, 1, 1), TextScaled = true, AutoButtonColor = true, Text = "" }
	for k, v in pairs(props) do
		if k ~= "MaxSize" then
			base[k] = v
		end
	end
	local b = make("TextButton", base, parent)
	round(b, UDim.new(0, 8))
	make("UITextSizeConstraint", { MaxTextSize = props.MaxSize or 20, MinTextSize = 9 }, b)
	make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, b)
	-- v0.8: every button grows a little on hover and presses in on click
	local bs = make("UIScale", { Scale = 1 }, b)
	b.MouseEnter:Connect(function()
		TweenService:Create(bs, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(bs, TweenInfo.new(0.14), { Scale = 1 }):Play()
	end)
	if onClick then
		b.Activated:Connect(function()
			playOnce("BB_UIClick")
			bs.Scale = 0.93
			TweenService:Create(bs, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			onClick()
		end)
	end
	return b
end

local gui = make("ScreenGui", { Name = "BlackBorUI", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui"))
local uiScale = make("UIScale", {}, gui)
local function rescale()
	local vp = camera.ViewportSize
	uiScale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 760), 0.62, 1.3)
end
rescale()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

-- ===================== toasts =====================
local toastHolder = make("Frame", { Size = UDim2.new(0, 560, 0, 220), Position = UDim2.new(0.5, -280, 0, 92), BackgroundTransparency = 1, ZIndex = 20 }, gui)
make("UIListLayout", { Padding = UDim.new(0, 5), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, toastHolder)
local toastN = 0
local function toast(text, tone)
	toastN += 1
	local f = round(make("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = PANEL, BackgroundTransparency = 0.15, LayoutOrder = toastN, ZIndex = 20 }, toastHolder))
	stroke(f, TONE[tone] or COLD)
	local l = label(f, { Size = UDim2.new(1, -16, 1, -6), Position = UDim2.new(0, 8, 0, 3), Text = text, TextColor3 = TONE[tone] or COLD, ZIndex = 21, MaxSize = 18 })
	task.delay(4.5, function()
		TweenService:Create(f, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		task.wait(0.55)
		f:Destroy()
	end)
	local frames = {}
	for _, c in ipairs(toastHolder:GetChildren()) do
		if c:IsA("Frame") then
			table.insert(frames, c)
		end
	end
	if #frames > 5 then
		frames[1]:Destroy()
	end
end

-- ===================== key bindings =====================
local function bindOf(action)
	local v = settings.binds and settings.binds[action]
	if v and Enum.KeyCode[v] then
		return Enum.KeyCode[v]
	end
	for _, a in ipairs(Config.Actions) do
		if a.key == action then
			return Enum.KeyCode[a.default]
		end
	end
	return nil
end
function U.padOf(action)
	for _, a in ipairs(Config.Actions) do
		if a.key == action and a.pad then
			return Enum.KeyCode[a.pad]
		end
	end
	return nil
end
U.KEY_NAMES = { LeftControl = "Ctrl", RightControl = "R.Ctrl", LeftShift = "Shift", RightShift = "R.Shift", LeftAlt = "Alt", ButtonL3 = "L3 (press left stick)", ButtonR3 = "R3 (press right stick)", ButtonX = "X", ButtonY = "Y", ButtonB = "B", ButtonA = "A", ButtonL1 = "LB/L1", ButtonR1 = "RB/R1", DPadUp = "D-pad ↑", DPadDown = "D-pad ↓", DPadLeft = "D-pad ←", DPadRight = "D-pad →" }
local function keyName(kc)
	if not kc then
		return "—"
	end
	return U.KEY_NAMES[kc.Name] or kc.Name
end

function U.saveSettings()
	R.Request:FireServer("settings", settings)
end
local saveScheduled = false
local function saveSettingsSoon()
	if saveScheduled then
		return
	end
	saveScheduled = true
	task.delay(1.2, function()
		saveScheduled = false
		U.saveSettings()
	end)
end

-- ===================== menus (X, Escape, gamepad B) =====================
local menus = {}
local openMenuName = nil
local shiftLockOn = false
local shiftLockWanted = false
local function setShiftLock(on) end -- defined later

local backdrop = make("Frame", { Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(6, 3, 3), BackgroundTransparency = 0.25, Visible = false, ZIndex = 25, Active = true }, gui)
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(20, 6, 6), Color3.fromRGB(70, 10, 10)), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(0.6, 0.35), NumberSequenceKeypoint.new(1, 0) }) }, backdrop)
local mists = {}
for i = 1, 2 do
	local m = make("Frame", { Size = UDim2.new(2, 0, 0.5, 0), Position = UDim2.new(-0.5, 0, 0.45 + i * 0.12, 0), BackgroundColor3 = Color3.fromRGB(170, 160, 150), BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 26 }, backdrop)
	local g = make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.9), NumberSequenceKeypoint.new(0.5, 0.82), NumberSequenceKeypoint.new(0.75, 0.92), NumberSequenceKeypoint.new(1, 1) }) }, m)
	mists[i] = g
end
task.spawn(function()
	local t = 0
	while true do
		t += task.wait(0.05)
		if backdrop.Visible then
			mists[1].Offset = Vector2.new(math.sin(t * 0.12) * 0.25, 0)
			mists[2].Offset = Vector2.new(math.cos(t * 0.09) * 0.3, 0)
		end
	end
end)

local function closeMenus()
	backdrop.Visible = false
	for _, m in pairs(menus) do
		m.frame.Visible = false
	end
	openMenuName = nil
	-- give control back to the character
	if shiftLockWanted then
		setShiftLock(true)
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

local function openMenu(name)
	backdrop.Visible = menus[name] ~= nil and name ~= "dialog"
	for n, m in pairs(menus) do
		m.frame.Visible = (n == name)
	end
	openMenuName = name
	if menus[name] and menus[name].onOpen then
		menus[name].onOpen()
	end
	-- free the mouse while a menu is open
	if shiftLockOn then
		shiftLockWanted = true
		setShiftLock(false)
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

local function toggleMenu(name)
	if openMenuName == name then
		closeMenus()
	else
		openMenu(name)
	end
end

local function newMenu(name, title, w, h)
	w, h = w or 640, h or 480
	local frame = make("Frame", { Name = name, Size = UDim2.new(0, w, 0, h), Position = UDim2.new(0.5, -w / 2, 0.5, -h / 2), BackgroundColor3 = Color3.fromRGB(16, 13, 12), BackgroundTransparency = 0.02, BorderSizePixel = 0, Visible = false, ZIndex = 30, Active = true }, gui)
	round(frame, UDim.new(0, 4))
	stroke(frame, Color3.fromRGB(90, 26, 22), 2)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 150, 150)) }, frame)
	-- header bar
	local head = make("Frame", { Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = Color3.fromRGB(70, 14, 12), BorderSizePixel = 0, ZIndex = 31 }, frame)
	round(head, UDim.new(0, 4))
	make("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(130, 24, 20), Color3.fromRGB(30, 8, 8)) }, head)
	label(head, { Size = UDim2.new(1, -110, 0, 44), Position = UDim2.new(0, 20, 0, 7), Text = title, Font = TITLE, TextColor3 = BONE, TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 32, MaxSize = 34 })
	label(head, { Size = UDim2.new(0, 220, 0, 14), Position = UDim2.new(1, -290, 1, -17), Text = "BLACK PINE PARK · FILE " .. string.upper(name), Font = FONT, TextColor3 = Color3.fromRGB(200, 150, 140), TextTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 32, MaxSize = 11 })
	button(frame, { Size = UDim2.new(0, 46, 0, 42), Position = UDim2.new(1, -56, 0, 8), Text = "✕", BackgroundColor3 = Color3.fromRGB(30, 10, 10), ZIndex = 33 }, closeMenus)
	local body = make("ScrollingFrame", { Size = UDim2.new(1, -32, 1, -76), Position = UDim2.new(0, 16, 0, 68), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = Color3.fromRGB(140, 40, 34), AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), ZIndex = 31 }, frame)
	make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, body)
	make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) }, body)
	local home = frame.Position
	menus[name] = { frame = frame, body = body }
	-- v0.8 open animation: the window pops up from 85% size with a slight overshoot and slides up
	local ms = make("UIScale", { Scale = 1 }, frame)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			frame.Position = home + UDim2.new(0, 0, 0, 30)
			ms.Scale = 0.85
			TweenService:Create(frame, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = home }):Play()
			TweenService:Create(ms, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
			backdrop.BackgroundTransparency = 1
			TweenService:Create(backdrop, TweenInfo.new(0.25), { BackgroundTransparency = 0.25 }):Play()
		end
	end)
	return menus[name]
end

-- small brass rivets in the four corners of a plate
local function rivets(f, z, inset, color)
	inset = inset or 5
	for _, c in ipairs({ { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } }) do
		local r = make("Frame", { Size = UDim2.new(0, 6, 0, 6), AnchorPoint = Vector2.new(c[1], c[2]), Position = UDim2.new(c[1], c[1] == 0 and inset or -inset, c[2], c[2] == 0 and inset or -inset), BackgroundColor3 = color or Color3.fromRGB(150, 118, 70), BorderSizePixel = 0, ZIndex = z or 33 }, f)
		round(r, UDim.new(1, 0))
		make("UIGradient", { Rotation = 45, Color = ColorSequence.new(Color3.fromRGB(255, 240, 200), Color3.fromRGB(90, 60, 30)) }, r)
	end
end
-- an engraved plate: dark wood gradient, brass edge, inner hairline border, rivets
local function plate(f, z, edge)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(205, 195, 190)), ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 135, 130)) }) }, f)
	stroke(f, edge or Color3.fromRGB(96, 70, 40), 1.5)
	local inner = make("Frame", { Size = UDim2.new(1, -8, 1, -8), Position = UDim2.new(0, 4, 0, 4), BackgroundTransparency = 1, ZIndex = z or 33 }, f)
	round(inner, UDim.new(0, 3))
	make("UIStroke", { Color = Color3.fromRGB(70, 50, 34), Thickness = 1, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, inner)
	rivets(f, z)
	return f
end

local function row(parent, h, order)
	local r = round(make("Frame", { Size = UDim2.new(1, -8, 0, h), BackgroundColor3 = Color3.fromRGB(36, 28, 24), LayoutOrder = order or 0, ZIndex = 32 }, parent), UDim.new(0, 4))
	plate(r, 33)
	return r
end

GuiService.MenuOpened:Connect(function()
	if openMenuName then
		closeMenus()
	end
end)

-- ===================== lobby UI =====================
local lobbyUI = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = true }, gui)
-- roster (left)
local teamPanel = make("Frame", { Size = UDim2.new(0, 300, 0, 330), Position = UDim2.new(0, 18, 0, 120), BackgroundColor3 = Color3.fromRGB(10, 8, 8), BackgroundTransparency = 0.2, BorderSizePixel = 0 }, lobbyUI)
round(teamPanel, UDim.new(0, 4))
teamPanel.BackgroundColor3 = Color3.fromRGB(30, 24, 21)
teamPanel.BackgroundTransparency = 0.08
plate(teamPanel, 1)
label(teamPanel, { Size = UDim2.new(1, -24, 0, 32), Position = UDim2.new(0, 14, 0, 6), Text = "Rangers on duty", Font = TITLE, TextColor3 = BONE, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 26 })
local teamList = make("Frame", { Size = UDim2.new(1, -24, 1, -90), Position = UDim2.new(0, 14, 0, 42), BackgroundTransparency = 1 }, teamPanel)
make("UIListLayout", { Padding = UDim.new(0, 4) }, teamList)
local lobbyStatus = label(teamPanel, { Size = UDim2.new(1, -24, 0, 38), Position = UDim2.new(0, 14, 1, -44), Text = "Connecting to the station…", TextColor3 = WARM, MaxSize = 16 })
-- logo (top centre)
local titleLabel = label(lobbyUI, { Size = UDim2.new(0, 620, 0, 80), Position = UDim2.new(0.5, -310, 0, 6), Text = "BLACK PINE", Font = TITLE, TextColor3 = BLOOD, TextStrokeTransparency = 0.3, TextStrokeColor3 = Color3.new(0, 0, 0), MaxSize = 72 })
label(lobbyUI, { Size = UDim2.new(0, 520, 0, 24), Position = UDim2.new(0.5, -260, 0, 82), Text = "the forest remembers", Font = FONT, TextColor3 = BONE, MaxSize = 20 })
task.spawn(function()
	while true do
		task.wait(math.random(30, 80) / 10)
		for _ = 1, math.random(1, 3) do
			titleLabel.TextTransparency = 0.6
			task.wait(0.05)
			titleLabel.TextTransparency = 0
			task.wait(0.07)
		end
	end
end)

-- v0.8 main menu: a row of big tiles along the bottom centre (PLAY is the big red one).
-- Hover: the tile grows, lifts and glows; click: a quick press-in. Bottom-left: key hints.
-- Bottom-right: mini-cards of open parties with a green JOIN button.
local strip = make("Frame", { Name = "MainMenu", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, lobbyUI)
make("Frame", { Name = "BottomShade", Size = UDim2.new(1, 0, 0, 260), Position = UDim2.new(0, 0, 1, -260), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, BackgroundTransparency = 0 }, strip):SetAttribute("Deco", true)
make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.25) }) }, strip.BottomShade)
local coinsLabel = label(strip, { Size = UDim2.new(0, 300, 0, 30), Position = UDim2.new(1, -320, 0, 18), Text = "", TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.4, MaxSize = 22 })
local stripList = make("Frame", { Name = "Tiles", Size = UDim2.new(0, 760, 0, 150), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), BackgroundTransparency = 1 }, strip)
make("UIListLayout", { Padding = UDim.new(0, 12), FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Bottom }, stripList)
local function menuItem(order, title, sub, big, onClick, icon)
	local w, h = big and 190 or 128, big and 132 or 112
	local b = make("TextButton", { Size = UDim2.new(0, w, 0, h), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, LayoutOrder = order }, stripList)
	local inner = make("Frame", { Size = UDim2.fromScale(1, 1), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), BackgroundColor3 = big and Color3.fromRGB(96, 14, 12) or Color3.fromRGB(22, 18, 17), BackgroundTransparency = big and 0.05 or 0.15, BorderSizePixel = 0 }, b)
	round(inner, UDim.new(0, 6))
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 110, 110)) }, inner)
	local edge = stroke(inner, big and Color3.fromRGB(200, 50, 40) or Color3.fromRGB(90, 70, 52), 1.5)
	local sc = make("UIScale", { Scale = 1 }, inner)
	local ic = label(inner, { Size = UDim2.new(1, 0, 0, big and 46 or 38), Position = UDim2.new(0, 0, 0, 10), Text = icon or "✦", TextColor3 = big and Color3.fromRGB(255, 210, 200) or BONE, ZIndex = 3, MaxSize = big and 40 or 32 })
	local t = label(inner, { Size = UDim2.new(1, -12, 0, big and 40 or 30), Position = UDim2.new(0, 6, 1, big and -70 or -58), Text = string.upper(title), Font = TITLE, TextColor3 = big and Color3.fromRGB(255, 236, 226) or BONE, TextStrokeTransparency = 0.4, ZIndex = 3, MaxSize = big and 40 or 28 })
	label(inner, { Size = UDim2.new(1, -12, 0, 16), Position = UDim2.new(0, 6, 1, -24), Text = sub, Font = HAND, TextColor3 = Color3.fromRGB(196, 176, 160), ZIndex = 3, MaxSize = 13 })
	local bar = make("Frame", { Size = UDim2.new(0, 0, 0, 3), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -3), BackgroundColor3 = Color3.fromRGB(235, 60, 46), BorderSizePixel = 0, ZIndex = 4 }, inner)
	local baseColor, baseEdge = t.TextColor3, edge.Color
	local fast = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	b.MouseEnter:Connect(function()
		playOnce("BB_UIClick", 1.6)
		TweenService:Create(sc, fast, { Scale = 1.08 }):Play()
		TweenService:Create(inner, fast, { Position = UDim2.new(0.5, 0, 1, -8) }):Play()
		TweenService:Create(bar, TweenInfo.new(0.2), { Size = UDim2.new(0.8, 0, 0, 3) }):Play()
		TweenService:Create(edge, TweenInfo.new(0.15), { Color = Color3.fromRGB(240, 80, 60), Thickness = 2.5 }):Play()
		TweenService:Create(ic, TweenInfo.new(0.2), { Rotation = -8 }):Play()
		t.TextColor3 = Color3.fromRGB(255, 120, 100)
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(sc, TweenInfo.new(0.18), { Scale = 1 }):Play()
		TweenService:Create(inner, TweenInfo.new(0.18), { Position = UDim2.fromScale(0.5, 1) }):Play()
		TweenService:Create(bar, TweenInfo.new(0.18), { Size = UDim2.new(0, 0, 0, 3) }):Play()
		TweenService:Create(edge, TweenInfo.new(0.18), { Color = baseEdge, Thickness = 1.5 }):Play()
		TweenService:Create(ic, TweenInfo.new(0.2), { Rotation = 0 }):Play()
		t.TextColor3 = baseColor
	end)
	b.Activated:Connect(function()
		playOnce("BB_UIClick")
		sc.Scale = 0.94
		TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1.08 }):Play()
		onClick()
	end)
	return b
end
menuItem(3, "Play", "alone or with your crew", true, function()
	toggleMenu("play")
end, "▶")
menuItem(1, "Classes", "roles · Second Life", false, function()
	toggleMenu("classes")
end, "🎒")
menuItem(2, "Shop", "cosmetics", false, function()
	toggleMenu("shop")
end, "🪙")
menuItem(4, "Settings", "graphics · sound", false, function()
	toggleMenu("settings")
end, "⚙")
menuItem(5, "Controls", "keys and gamepad", false, function()
	toggleMenu("controls")
end, "🎮")
local partyChip = label(strip, { Size = UDim2.new(0, 300, 0, 40), Position = UDim2.new(1, -320, 0, 50), Text = "", TextColor3 = GOOD, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.4, MaxSize = 16 })
-- key hints (bottom left)
do
	local hints = make("Frame", { Name = "KeyHints", Size = UDim2.new(0, 260, 0, 150), Position = UDim2.new(0, 22, 1, -170), BackgroundTransparency = 1 }, strip)
	make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom }, hints)
	for i, kv in ipairs({ { "SHIFT", "Sprint" }, { "CTRL", "Crouch" }, { "E", "Interact" }, { "V", "Shift lock" }, { "K", "All controls" } }) do
		local r = make("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = i }, hints)
		local key = make("TextLabel", { Size = UDim2.new(0, 64, 1, 0), BackgroundColor3 = Color3.fromRGB(230, 226, 220), BackgroundTransparency = 0.05, Text = kv[1], Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Color3.fromRGB(20, 20, 20) }, r)
		round(key, UDim.new(0, 4))
		label(r, { Size = UDim2.new(1, -76, 1, 0), Position = UDim2.new(0, 76, 0, 0), Text = kv[2], Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(230, 230, 230), TextXAlignment = Enum.TextXAlignment.Left, TextStrokeTransparency = 0.5, MaxSize = 15 })
	end
end
-- party mini-cards (bottom right); filled by renderLobby
local partyCards = make("Frame", { Name = "PartyCards", Size = UDim2.new(0, 250, 0, 330), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -24), BackgroundTransparency = 1 }, strip)
make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, HorizontalAlignment = Enum.HorizontalAlignment.Right }, partyCards)
-- if the server never answers, say so instead of leaving dead buttons
task.delay(12, function()
	if lobbyData == nil then
		lobbyStatus.Text = "The server is not responding. Press F9 → Server and send a screenshot."
		lobbyStatus.TextColor3 = RED
		toast("Server not responding: open F9 → Server and send a screenshot to the developer.", "bad")
	end
end)

local SIZE_NAMES = { "Solo", "Duo", "Trio", "Squad of 4", "Squad of 5", "Squad of 6" }
local playMenu = newMenu("play", "Start a run", 600, 560)
local function myParty()
	for _, pt in ipairs(lobbyData and lobbyData.parties or {}) do
		for _, n in ipairs(pt.members) do
			if n == player.DisplayName then
				return pt
			end
		end
	end
	return nil
end
local function renderPlay()
	for _, c in ipairs(playMenu.body:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local order = 0
	local function head(text)
		order += 1
		label(playMenu.body, { Size = UDim2.new(1, -8, 0, 30), Text = text, Font = TITLE, TextColor3 = BONE, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, ZIndex = 32, MaxSize = 26 })
	end
	local mine = myParty()
	if mine then
		head("Your party")
		order += 1
		local r = row(playMenu.body, 96, order)
		label(r, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.new(0, 12, 0, 6), Text = SIZE_NAMES[mine.size] .. "  ·  " .. #mine.members .. " / " .. mine.size .. (mine.countdown and ("  ·  departing in " .. mine.countdown .. "…") or "  ·  waiting for players"), TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 18 })
		local seats = {}
		for k = 1, mine.size do
			seats[k] = mine.members[k] or "· empty ·"
		end
		label(r, { Size = UDim2.new(1, -24, 0, 22), Position = UDim2.new(0, 12, 0, 34), Text = table.concat(seats, "   |   "), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 15 })
		button(r, { Size = UDim2.new(0, 150, 0, 32), Position = UDim2.new(0, 12, 1, -38), Text = "Leave party", BackgroundColor3 = Color3.fromRGB(110, 30, 26), ZIndex = 33 }, function()
			R.Request:FireServer("leaveParty")
		end)
		if mine.hostId == player.UserId and not mine.countdown then
			button(r, { Size = UDim2.new(0, 200, 0, 32), Position = UDim2.new(0, 172, 1, -38), Text = "Start now with " .. #mine.members, BackgroundColor3 = Color3.fromRGB(60, 110, 70), ZIndex = 33 }, function()
				R.Request:FireServer("startNow")
			end)
		end
	end
	head("Create a party")
	order += 1
	local grid = make("Frame", { Size = UDim2.new(1, -8, 0, 236), BackgroundTransparency = 1, LayoutOrder = order, ZIndex = 32 }, playMenu.body)
	for n = 1, 6 do
		local col, rowi = (n - 1) % 3, math.floor((n - 1) / 3)
		local card = button(grid, { Size = UDim2.new(1 / 3, -10, 0, 110), Position = UDim2.new(col / 3, 5, 0, rowi * 120), Text = "", BackgroundColor3 = n == 1 and Color3.fromRGB(34, 52, 36) or Color3.fromRGB(42, 22, 20), ZIndex = 33 }, function()
			R.Request:FireServer("createParty", n)
			toast(n == 1 and "Solo run: the truck leaves in 3 seconds…" or ("Party created: waiting for " .. (n - 1) .. " more."), "info")
		end)
		stroke(card, n == 1 and Color3.fromRGB(80, 140, 90) or Color3.fromRGB(110, 36, 30), 1.5)
		label(card, { Size = UDim2.new(1, -12, 0, 50), Position = UDim2.new(0, 6, 0, 4), Text = tostring(n), Font = TITLE, TextColor3 = n == 1 and GOOD or BONE, ZIndex = 34, MaxSize = 48 })
		label(card, { Size = UDim2.new(1, -12, 0, 22), Position = UDim2.new(0, 6, 0, 54), Text = SIZE_NAMES[n], Font = FONT, TextColor3 = BONE, ZIndex = 34, MaxSize = 18 })
		label(card, { Size = UDim2.new(1, -12, 0, 20), Position = UDim2.new(0, 6, 0, 80), Text = string.rep("● ", n), Font = FONT, TextColor3 = Color3.fromRGB(190, 70, 60), ZIndex = 34, MaxSize = 16 })
	end
	head("Open parties")
	local any = false
	for _, pt in ipairs(lobbyData and lobbyData.parties or {}) do
		if pt ~= mine and #pt.members < pt.size then
			any = true
			order += 1
			local r = row(playMenu.body, 50, order)
			label(r, { Size = UDim2.new(1, -200, 1, -8), Position = UDim2.new(0, 12, 0, 4), Text = pt.host .. "'s " .. SIZE_NAMES[pt.size] .. "  ·  " .. #pt.members .. " / " .. pt.size, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 17 })
			button(r, { Size = UDim2.new(0, 160, 0, 36), Position = UDim2.new(1, -172, 0, 7), Text = "Join", BackgroundColor3 = Color3.fromRGB(60, 110, 70), ZIndex = 33 }, function()
				R.Request:FireServer("joinParty", pt.id)
			end)
		end
	end
	if not any then
		order += 1
		label(playMenu.body, { Size = UDim2.new(1, -8, 0, 26), Text = "No open parties yet — create one, friends will see it here.", TextColor3 = Color3.fromRGB(150, 140, 130), LayoutOrder = order, ZIndex = 32, MaxSize = 15 })
	end
	order += 1
	label(playMenu.body, { Size = UDim2.new(1, -8, 0, 40), Text = "Solo departs right away. A party departs when it is full. One team plays the forest at a time on this server.", TextColor3 = Color3.fromRGB(150, 140, 130), LayoutOrder = order, ZIndex = 32, MaxSize = 14 })
end
playMenu.onOpen = renderPlay
local function renderLobby()
	if not lobbyData then
		return
	end
	for _, c in ipairs(teamList:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	for i, t in ipairs(lobbyData.team) do
		local f = round(make("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = Color3.fromRGB(28, 34, 36), LayoutOrder = i }, teamList), UDim.new(0, 6))
		local cls = Config.class(t.class)
		make("Frame", { Size = UDim2.new(0, 6, 1, -8), Position = UDim2.new(0, 4, 0, 4), BackgroundColor3 = cls.color, BorderSizePixel = 0 }, f)
		label(f, { Size = UDim2.new(0.6, -14, 1, -6), Position = UDim2.new(0, 16, 0, 3), Text = t.name .. " · " .. cls.name, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 16 })
		label(f, { Size = UDim2.new(0.4, -8, 1, -6), Position = UDim2.new(0.6, 0, 0, 3), Text = t.party and "in a party" or "in the hall", TextColor3 = t.party and GOOD or Color3.fromRGB(150, 150, 150), TextXAlignment = Enum.TextXAlignment.Right, MaxSize = 14 })
	end
	local s = ""
	if lobbyData.phase ~= "lobby" and #lobbyData.inMatch > 0 then
		s = "A team is in the forest (" .. #lobbyData.inMatch .. "). Next run in ~" .. math.ceil((lobbyData.matchTimeLeft or 0) / 60) .. " min."
	else
		s = "Press PLAY on the right to start."
		local mine = myParty()
		if mine and mine.countdown then
			s = "Your party departs in " .. mine.countdown .. " s"
		elseif mine then
			s = "In a party: " .. #mine.members .. " / " .. mine.size
		end
	end
	lobbyStatus.Text = s
	lobbyStatus.TextColor3 = WARM
	local mineP = myParty()
	if mineP then
		partyChip.Text = SIZE_NAMES[mineP.size] .. "  ·  " .. #mineP.members .. " / " .. mineP.size .. (mineP.countdown and ("\nDeparting in " .. mineP.countdown .. "…") or "\nWaiting for the crew")
	else
		partyChip.Text = ""
	end
	-- v0.8 party mini-cards (bottom right): name + mode, "n/size" with member dots, JOIN
	for _, c in ipairs(partyCards:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local shownCards = 0
	for _, pt in ipairs(lobbyData.parties or {}) do
		if shownCards < 3 then
			shownCards += 1
			local isMine = mineP ~= nil and pt.id == mineP.id
			local full = #pt.members >= pt.size
			local card = make("Frame", { Size = UDim2.new(1, 0, 0, 76), BackgroundColor3 = Color3.fromRGB(14, 14, 16), BackgroundTransparency = 0.12, LayoutOrder = shownCards }, partyCards)
			round(card, UDim.new(0, 6))
			stroke(card, isMine and Color3.fromRGB(90, 200, 110) or Color3.fromRGB(70, 70, 76), 1.2)
			label(card, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.new(0, 12, 0, 8), Text = (isMine and "Your party" or (pt.host .. "'s party")), Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(240, 240, 240), TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 15 })
			label(card, { Size = UDim2.new(1, -24, 0, 14), Position = UDim2.new(0, 12, 0, 27), Text = string.upper(SIZE_NAMES[pt.size] or "") .. (pt.countdown and ("  ·  LEAVING IN " .. pt.countdown) or ""), Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(160, 160, 166), TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 11 })
			label(card, { Size = UDim2.new(0, 40, 0, 20), Position = UDim2.new(0, 12, 1, -28), Text = #pt.members .. "/" .. pt.size, Font = Enum.Font.GothamBold, TextColor3 = Color3.fromRGB(230, 230, 230), TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 15 })
			for k = 1, pt.size do
				local dot = make("Frame", { Size = UDim2.new(0, 9, 0, 9), Position = UDim2.new(0, 54 + (k - 1) * 13, 1, -22), BackgroundColor3 = k <= #pt.members and Color3.fromRGB(90, 220, 120) or Color3.fromRGB(60, 60, 64), BorderSizePixel = 0 }, card)
				round(dot, UDim.new(1, 0))
			end
			local canJoin = not isMine and not full and lobbyData.phase == "lobby"
			local btn = button(card, { Size = UDim2.new(0, 78, 0, 30), Position = UDim2.new(1, -88, 1, -38), Text = isMine and "LEAVE" or (full and "FULL" or "JOIN"), Font = Enum.Font.GothamBlack, BackgroundColor3 = isMine and Color3.fromRGB(150, 40, 34) or (canJoin and Color3.fromRGB(46, 170, 80) or Color3.fromRGB(60, 60, 64)), MaxSize = 15 }, function()
				if isMine then
					R.Request:FireServer("leaveParty")
				elseif canJoin then
					R.Request:FireServer("joinParty", pt.id)
				end
			end)
			btn.AutoButtonColor = canJoin or isMine
		end
	end
	if not mineP then
		local add = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = 10 }, partyCards)
		button(add, { Size = UDim2.fromScale(1, 1), Text = "+  CREATE A PARTY", Font = Enum.Font.GothamBold, BackgroundColor3 = Color3.fromRGB(24, 24, 28), MaxSize = 14 }, function()
			openMenu("play")
		end)
	end
	if openMenuName == "play" then
		renderPlay()
	end
end

-- ===================== classes menu =====================
local classesMenu = newMenu("classes", "Classes & Second Life", 720, 560)
local function renderClasses()
	for _, c in ipairs(classesMenu.body:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local chosen = nil
	for _, t in ipairs(lobbyData and lobbyData.team or {}) do
		if t.userId == player.UserId then
			chosen = t.class
		end
	end
	do
		local sl = Config.SecondLife
		local r = row(classesMenu.body, 92, 0)
		stroke(r, Color3.fromRGB(220, 180, 90), 2)
		label(r, { Size = UDim2.new(0.6, 0, 0, 26), Position = UDim2.new(0, 16, 0, 6), Text = "♥ " .. sl.name .. "  ·  " .. sl.price .. " coins", Font = FONT_B, TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		label(r, { Size = UDim2.new(1, -200, 0, 54), Position = UDim2.new(0, 16, 0, 32), Text = sl.desc, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 33, MaxSize = 14 })
		local owned = profile and profile.secondLife
		local can = profile and profile.coins >= sl.price
		button(r, { Size = UDim2.new(0, 160, 0, 40), Position = UDim2.new(1, -172, 0.5, -20), Text = owned and "Owned" or ("Buy · " .. sl.price), BackgroundColor3 = owned and Color3.fromRGB(60, 90, 60) or (can and Color3.fromRGB(150, 110, 50) or Color3.fromRGB(70, 70, 70)), ZIndex = 33 }, (not owned) and function()
			R.Request:FireServer("buy", sl.key)
		end or nil)
	end
	for i, c in ipairs(Config.Classes) do
		local owned = profile and profile.classes[c.key]
		local r = row(classesMenu.body, 118, i)
		if chosen == c.key then
			stroke(r, c.color, 2.5)
		end
		make("Frame", { Size = UDim2.new(0, 8, 1, -12), Position = UDim2.new(0, 6, 0, 6), BackgroundColor3 = c.color, BorderSizePixel = 0, ZIndex = 33 }, r)
		label(r, { Size = UDim2.new(0.6, 0, 0, 26), Position = UDim2.new(0, 22, 0, 6), Text = c.name .. (c.price > 0 and ("  ·  " .. c.price .. " coins") or "  ·  free"), Font = FONT_B, TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		local ab = c.ability and ("Ability: " .. c.ability.name .. (c.ability.oncePerMatch and " (once per run)" or (" (cooldown " .. c.ability.cooldown .. " s)"))) or "No ability"
		label(r, { Size = UDim2.new(1, -200, 0, 80), Position = UDim2.new(0, 22, 0, 32), Text = c.desc .. "\n" .. ab .. "\nLimit: " .. c.limit, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 33, MaxSize = 14 })
		local text, color, action
		if chosen == c.key then
			text, color = "Selected", Color3.fromRGB(60, 90, 60)
		elseif owned then
			text, color, action = "Select", Color3.fromRGB(60, 110, 70), function()
				R.Request:FireServer("class", c.key)
			end
		else
			local can = profile and profile.coins >= c.price
			text, color, action = "Buy · " .. c.price, can and Color3.fromRGB(150, 110, 50) or Color3.fromRGB(70, 70, 70), function()
				R.Request:FireServer("buy", c.key)
			end
		end
		button(r, { Size = UDim2.new(0, 160, 0, 40), Position = UDim2.new(1, -172, 0.5, -20), Text = text, BackgroundColor3 = color, ZIndex = 33 }, action)
	end
end
classesMenu.onOpen = renderClasses

-- ===================== shop menu =====================
local shopMenu = newMenu("shop", "Station shop (in-game coins only)", 700, 540)
local function renderShop()
	for _, c in ipairs(shopMenu.body:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	if not profile then
		return
	end
	local order = 0
	local function header(text)
		order += 1
		label(shopMenu.body, { Size = UDim2.new(1, -8, 0, 28), Text = text, Font = FONT_B, TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, ZIndex = 32 })
	end
	local function item(name, desc, price, owned, equipped, onBuy, onEquip)
		order += 1
		local r = row(shopMenu.body, 58, order)
		label(r, { Size = UDim2.new(1, -200, 0, 24), Position = UDim2.new(0, 12, 0, 4), Text = name, Font = FONT_B, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		label(r, { Size = UDim2.new(1, -200, 0, 24), Position = UDim2.new(0, 12, 0, 28), Text = desc, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 13, TextColor3 = Color3.fromRGB(150, 170, 175) })
		local text, color, cb
		if equipped then
			text, color = "Equipped", Color3.fromRGB(60, 90, 60)
		elseif owned and onEquip then
			text, color, cb = "Equip", Color3.fromRGB(60, 110, 70), onEquip
		elseif owned then
			text, color = "Owned", Color3.fromRGB(60, 90, 60)
		else
			text, color, cb = price .. " coins", profile.coins >= price and Color3.fromRGB(150, 110, 50) or Color3.fromRGB(70, 70, 70), onBuy
		end
		button(r, { Size = UDim2.new(0, 160, 0, 40), Position = UDim2.new(1, -172, 0.5, -20), Text = text, BackgroundColor3 = color, ZIndex = 33 }, cb)
	end
	header("Special")
	local sl = Config.SecondLife
	item(sl.name, sl.desc, sl.price, profile.secondLife, false, function()
		R.Request:FireServer("buy", sl.key)
	end)
	header("Classes")
	for _, c in ipairs(Config.Classes) do
		if c.price > 0 then
			item(c.name, c.ability and c.ability.name or "", c.price, profile.classes[c.key], false, function()
				R.Request:FireServer("buy", c.key)
			end)
		end
	end
	for _, kind in ipairs({ { "flash", "Flashlight" }, { "jacket", "Clothing" }, { "deco", "Lobby decorations" } }) do
		header(kind[2])
		for _, cos in ipairs(Config.Cosmetics) do
			if cos.kind == kind[1] then
				local owned = profile.cosmetics[cos.key]
				local equipped = profile.equipped[cos.kind] == cos.key
				item(cos.name, cos.kind == "deco" and "Everyone in the lobby sees it while you're here" or "Cosmetic only", cos.price, owned, equipped, function()
					R.Request:FireServer("buy", cos.key)
				end, cos.kind ~= "deco" and function()
					R.Request:FireServer("equip", cos.key)
				end or nil)
			end
		end
	end
end
shopMenu.onOpen = renderShop

-- ===================== settings menu =====================
local settingsMenu = newMenu("settings", "Settings", 600, 520)
function U.renderSettings()
	for _, c in ipairs(settingsMenu.body:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	local order = 0
	local function slider(name, key, lo, hi, step)
		order += 1
		local r = row(settingsMenu.body, 46, order)
		label(r, { Size = UDim2.new(0.45, 0, 1, -8), Position = UDim2.new(0, 12, 0, 4), Text = name, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		local val = label(r, { Size = UDim2.new(0, 80, 1, -8), Position = UDim2.new(1, -170, 0, 4), Text = "", ZIndex = 33 })
		local function refresh()
			val.Text = (hi <= 1 and lo >= 0) and (math.floor(settings[key] * 100 + 0.5) .. "%") or string.format("%.1f", settings[key])
		end
		refresh()
		button(r, { Size = UDim2.new(0, 40, 0, 34), Position = UDim2.new(1, -220, 0, 6), Text = "−", ZIndex = 33 }, function()
			settings[key] = math.clamp(settings[key] - step, lo, hi)
			refresh()
			applyAudioSettings()
			saveSettingsSoon()
		end)
		button(r, { Size = UDim2.new(0, 40, 0, 34), Position = UDim2.new(1, -86, 0, 6), Text = "+", ZIndex = 33 }, function()
			settings[key] = math.clamp(settings[key] + step, lo, hi)
			refresh()
			applyAudioSettings()
			saveSettingsSoon()
		end)
	end
	local function toggle(name, key, onText, offText, values)
		order += 1
		local r = row(settingsMenu.body, 46, order)
		label(r, { Size = UDim2.new(0.55, 0, 1, -8), Position = UDim2.new(0, 12, 0, 4), Text = name, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		local b
		local function txt()
			local on = values and settings[key] == values[1] or (not values and settings[key])
			return on and onText or offText
		end
		b = button(r, { Size = UDim2.new(0, 160, 0, 34), Position = UDim2.new(1, -172, 0, 6), Text = txt(), ZIndex = 33 }, function()
			if values then
				settings[key] = settings[key] == values[1] and values[2] or values[1]
			else
				settings[key] = not settings[key]
			end
			b.Text = txt()
			saveSettingsSoon()
			if key == "gfx" then
				applyGraphics()
			end
		end)
	end
	slider("Master volume", "master", 0, 1, 0.1)
	slider("Ending music", "music", 0, 1, 0.1)
	slider("Jump-scare volume", "scare", 0, 1, 0.1)
	slider("Camera sensitivity", "sens", 0.2, 3, 0.2)
		toggle("Head bob", "headBob", "On", "Off")
		toggle("Camera shake", "shake", "On", "Off")
		toggle("Sprint", "sprintToggle", "Toggle", "Hold")
		toggle("Graphics", "gfx", "High", "Low (phones)", { "high", "low" })
		-- v0.9.8: interface language (RU default, RU-safe typography). The menu
		-- re-renders on open, so the label never needs a live update.
		local langRow = row(settingsMenu.body, 46, order)
		label(langRow, { Size = UDim2.new(0.55, 0, 1, -8), Position = UDim2.new(0, 12, 0, 4), Text = "Interface language", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		button(langRow, { Size = UDim2.new(0, 200, 0, 34), Position = UDim2.new(1, -212, 0, 6), Text = settings.lang == "en" and "English" or "Русский", ZIndex = 33 }, function()
			settings.lang = settings.lang == "en" and "ru" or "en"
			U.saveSettings()
		end)
end
settingsMenu.onOpen = U.renderSettings

-- ===================== controls menu (with rebinding) =====================
local controlsMenu = newMenu("controls", "Controls", 700, 560)
local waitingRebind = nil
local function renderControls()
	for _, c in ipairs(controlsMenu.body:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local order = 0
	local function line(action, pc, pad, rebind)
		order += 1
		local r = row(controlsMenu.body, 40, order)
		label(r, { Size = UDim2.new(0.42, 0, 1, -8), Position = UDim2.new(0, 12, 0, 4), Text = action, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 16 })
		if rebind then
			button(r, { Size = UDim2.new(0, 150, 0, 32), Position = UDim2.new(0.44, 0, 0, 4), Text = waitingRebind == rebind and "Press a key…" or pc, BackgroundColor3 = waitingRebind == rebind and Color3.fromRGB(150, 110, 50) or Color3.fromRGB(40, 52, 54), ZIndex = 33, MaxSize = 15 }, function()
				waitingRebind = rebind
				renderControls()
			end)
		else
			label(r, { Size = UDim2.new(0, 150, 1, -8), Position = UDim2.new(0.44, 0, 0, 4), Text = pc, ZIndex = 33, MaxSize = 15 })
		end
		label(r, { Size = UDim2.new(0.3, -8, 1, -8), Position = UDim2.new(0.7, 0, 0, 4), Text = pad or "—", ZIndex = 33, MaxSize = 13, TextColor3 = Color3.fromRGB(150, 170, 175) })
	end
	order += 1
	label(controlsMenu.body, { Size = UDim2.new(1, -8, 0, 40), Text = "PC: click a key to rebind it. Right column: gamepad. On phones every action is an on-screen button on the right.", LayoutOrder = order, ZIndex = 32, MaxSize = 14, TextColor3 = WARM })
	line("Move", "W A S D", "Left stick", nil)
	line("Jump", "Space", "A", nil)
	line("Interact (hold)", "E", "X", nil)
	for _, a in ipairs(Config.Actions) do
		line(a.name, keyName(bindOf(a.key)), a.pad and keyName(Enum.KeyCode[a.pad]) or nil, a.key)
	end
	line("Pick a signal", "1–5 (after G)", "D-pad → then A", nil)
	line("Close menu", "Esc or ✕", "B", nil)
	order += 1
	local r = row(controlsMenu.body, 46, order)
	button(r, { Size = UDim2.new(0, 220, 0, 36), Position = UDim2.new(0, 6, 0, 5), Text = "Reset to defaults", ZIndex = 33 }, function()
		settings.binds = {}
		saveSettingsSoon()
		renderControls()
	end)
end
controlsMenu.onOpen = function()
	waitingRebind = nil
	renderControls()
end

function U.tryRebind(kc)
	local action = waitingRebind
	waitingRebind = nil
	if kc == Enum.KeyCode.Escape then
		renderControls()
		return
	end
	if table.find(Config.ReservedKeys, kc.Name) then
		toast("Key " .. keyName(kc) .. " is reserved (movement, interact, signals) — pick another one.", "warn")
		renderControls()
		return
	end
	settings.binds = settings.binds or {}
	-- conflict: swap with the action that already used this key
	for _, a in ipairs(Config.Actions) do
		if a.key ~= action and bindOf(a.key) == kc then
			local old = bindOf(action)
			settings.binds[a.key] = old and old.Name or nil
			toast("«" .. a.name .. "» was on " .. keyName(kc) .. " — swapped: it is now " .. keyName(old) .. ".", "warn")
		end
	end
	settings.binds[action] = kc.Name
	saveSettingsSoon()
	renderControls()
end

-- ===================== journal =====================
local journalMenu = newMenu("journal", "Journal: evidence and radio", 660, 520)
function U.renderJournal()
	for _, c in ipairs(journalMenu.body:GetChildren()) do
		if c:IsA("Frame") or c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local order = 0
	for id, ev in pairs(Config.Evidence) do
		order += 1
		local r = row(journalMenu.body, 64, order)
		local found = evidenceSeen[id]
		label(r, { Size = UDim2.new(1, -20, 0, 22), Position = UDim2.new(0, 10, 0, 4), Text = found and ev.name or "??? — not found", Font = FONT_B, TextColor3 = found and WARM or Color3.fromRGB(110, 110, 110), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33 })
		label(r, { Size = UDim2.new(1, -20, 0, 34), Position = UDim2.new(0, 10, 0, 26), Text = found and ev.text or "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 33, MaxSize = 14 })
	end
	order += 1
	label(journalMenu.body, { Size = UDim2.new(1, -8, 0, 28), Text = "Radio", Font = FONT_B, TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, ZIndex = 32 })
	for i = #radioLog, 1, -1 do
		order += 1
		label(journalMenu.body, { Size = UDim2.new(1, -8, 0, 36), Text = "📻 " .. radioLog[i], TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order, ZIndex = 32, MaxSize = 14 })
	end
end
journalMenu.onOpen = U.renderJournal

-- ===================== signals =====================
U.signalMenu = newMenu("signals", "Signal your team", 420, 380)
for i, s in ipairs(Config.Signals) do
	if not s.hidden then
		local r = row(U.signalMenu.body, 48, i)
		button(r, { Size = UDim2.new(1, -12, 1, -8), Position = UDim2.new(0, 6, 0, 4), Text = i .. "  ·  " .. s.text, BackgroundColor3 = Color3.fromRGB(40, 52, 54), TextColor3 = s.color, ZIndex = 33 }, function()
			R.Request:FireServer("signal", i)
			closeMenus()
		end)
	end
end

-- ===================== dialogue with the quartermaster =====================
local DIALOG = {
	oleg = {
		name = "Quartermaster Oleg",
		start = "start",
		nodes = {
			start = { text = "Evening. Don't stand by that window too long — things look back. What do you need?",
				options = { { "Show me your gear.", "@classes" }, { "What's out there in the forest?", "forest" }, { "Any advice before I go?", "advice" }, { "Who are you?", "who" }, { "Goodbye.", "@close" } } },
			forest = { text = "Black Pine took four rangers in twenty years. Ilyin was the first. Folks say the birds go quiet right before it shows itself.",
				options = { { "Who was Ilyin?", "ilyin" }, { "What is \"it\"?", "it" }, { "Let's talk about something else.", "start" } } },
			ilyin = { text = "Ilyin went out on patrol in '98 and never came back. If you ever find a photo of him out there… keep it. He never forgot a face.",
				options = { { "I'll keep an eye out.", "start" } } },
			it = { text = "Nine studs of wrong proportions — a skull for a head, eyes like cold lanterns, arms hanging past its knees. It doesn't chase what it can't hear or see — so keep your light low and your feet quiet.",
				options = { { "Noted.", "start" } } },
			advice = { text = "A battery gives you two minutes of light. Don't wear down the same trail. And if a radio call doesn't end with \"Pine\" — it isn't us.",
				options = { { "How do I start a run?", "run" }, { "What if someone goes down?", "down" }, { "Thanks.", "start" } } },
			run = { text = "Hit PLAY. Go solo, or make a party and wait for your crew. When the party is full, the truck leaves.",
				options = { { "Got it.", "advice" } } },
			down = { text = "Pick them up — hold E over them. A medkit makes it quicker. Lose them for too long and the forest drags them off… they usually turn up at the station.",
				options = { { "Usually?", "usually" }, { "Okay.", "advice" } } },
			usually = { text = "Usually.", options = { { "…", "start" } } },
			who = { text = "Oleg. Quartermaster. I sell what keeps you alive, and I buy nothing that came out of those woods.",
				options = { { "Show me what you sell.", "@classes" }, { "Back.", "start" } } },
		},
	},
}
local dialogFrame = round(make("Frame", { Name = "dialog", Size = UDim2.new(0, 820, 0, 270), Position = UDim2.new(0.5, -410, 1, -300), BackgroundColor3 = PANEL, BackgroundTransparency = 0.05, Visible = false, ZIndex = 30, Active = true }, gui), UDim.new(0, 14))
stroke(dialogFrame, Color3.fromRGB(110, 34, 28), 2)
U.dialogName = label(dialogFrame, { Size = UDim2.new(1, -90, 0, 36), Position = UDim2.new(0, 20, 0, 8), Text = "", Font = TITLE, TextColor3 = BLOOD, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31, MaxSize = 30 })
button(dialogFrame, { Size = UDim2.new(0, 40, 0, 36), Position = UDim2.new(1, -52, 0, 8), Text = "✕", BackgroundColor3 = Color3.fromRGB(110, 30, 26), ZIndex = 31 }, function()
	closeMenus()
end)
local dialogText = label(dialogFrame, { Size = UDim2.new(1, -40, 0, 66), Position = UDim2.new(0, 20, 0, 46), Text = "", TextColor3 = BONE, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 31, MaxSize = 20 })
local dialogOptions = make("Frame", { Size = UDim2.new(1, -40, 0, 140), Position = UDim2.new(0, 20, 0, 118), BackgroundTransparency = 1, ZIndex = 31 }, dialogFrame)
make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, dialogOptions)
menus.dialog = { frame = dialogFrame, body = dialogOptions }
local dialogState = { id = nil, node = nil, typing = 0, choices = {} }

local showNode -- forward
local function choose(target)
	playOnce("BB_UIClick")
	if target == "@close" then
		closeMenus()
	elseif target == "@classes" then
		openMenu("classes")
	else
		showNode(target)
	end
end
showNode = function(nodeKey)
	local d = DIALOG[dialogState.id]
	local node = d and d.nodes[nodeKey]
	if not node then
		return
	end
	dialogState.node = nodeKey
	dialogState.typing += 1
	local myTyping = dialogState.typing
	for _, c in ipairs(dialogOptions:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end
	dialogState.choices = {}
	-- typewriter effect
	task.spawn(function()
		for i = 1, #node.text, 2 do
			if dialogState.typing ~= myTyping or not dialogFrame.Visible then
				return
			end
			dialogText.Text = string.sub(node.text, 1, i)
			task.wait(0.012)
		end
		dialogText.Text = node.text
	end)
	for i, opt in ipairs(node.options) do
		dialogState.choices[i] = opt[2]
		local b = button(dialogOptions, { Size = UDim2.new(1, 0, 0, 24), Text = i .. ".  " .. opt[1], TextXAlignment = Enum.TextXAlignment.Left, BackgroundColor3 = Color3.fromRGB(34, 26, 24), TextColor3 = WARM, LayoutOrder = i, ZIndex = 32, MaxSize = 17 }, function()
			choose(opt[2])
		end)
		local _ = b
	end
end
function U.openDialog(id)
	if not DIALOG[id] then
		return
	end
	openMenu("dialog")
	dialogState.id = id
	U.dialogName.Text = DIALOG[id].name
	showNode(DIALOG[id].start)
end

-- ===================== HUD =====================
local hud = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, gui)
-- quests (top right)
-- v0.6 quest card (top right): only the CURRENT step is shown big, with a Russian translation and
-- a hint. Finished steps are ticked off; the next one appears when the current one is done.
local QUEST_RU = {
	power = "Дай свет на станцию", tower = "Пожарная вышка", evac = "Эвакуация", relay = "Ретранслятор на болоте",
	photos = "Фото экспедиции", archive = "Тёмный архив", token = "Жетон спасения", silence = "Тишина в эфире", debt = "Лесной долг",
}
-- v0.8: plain text, no card. Right-aligned lines with a soft dark outline so they read on any scene.
local questPanel = make("Frame", { Size = UDim2.new(0, 420, 0, 80), Position = UDim2.new(1, -440, 0, 18), BackgroundTransparency = 1 }, hud)
local questFlash = nil -- the current task title, flashed when a new step unlocks
-- v0.7 fix: the list layout used to arrange the plate's rivets and inner border too, so the card
-- stretched to the full screen height and pushed the text out of sight
local questList = make("Frame", { Name = "Content", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, ZIndex = 2 }, questPanel)
make("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Right }, questList)
-- the plate follows the height of its text (no automatic sizing on the plate itself)
questList:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	questPanel.Size = UDim2.new(0, 420, 0, math.max(60, questList.AbsoluteSize.Y / math.max(uiScale.Scale, 0.01)))
end)
local lastStepKey = nil
local function qtext(parent, text, color, font, size, order, extra)
	local props = { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = text, TextColor3 = color, Font = font, TextScaled = false, TextSize = size, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Right, LayoutOrder = order, TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.35 }
	for k, v in pairs(extra or {}) do
		props[k] = v
	end
	return label(parent, props)
end
function U.renderQuests()
	for _, c in ipairs(questList:GetChildren()) do
		if c:IsA("TextLabel") or (c:IsA("Frame") and c.Name == "QLine") then
			c:Destroy()
		end
	end
	if not matchData then
		return
	end
	local order = 0
	local function nexto()
		order += 1
		return order
	end
	local mins = math.floor((matchData.timeLeft or 0) / 60)
	qtext(questList, "🌙 Until dawn: " .. mins .. " min  ·  до рассвета " .. mins .. " мин", Color3.fromRGB(150, 165, 180), FONT, 13, nexto())
	-- the current main quest and its current step
	local main, _step, stepIndex = nil, nil, 0
	for _, q in ipairs(matchData.quests) do
		if q.main and q.status ~= "done" then
			main = q
			for k, st in ipairs(q.stages) do
				if not st.done then
					_step, stepIndex = st, k
					break
				end
			end
			break
		end
	end
	if main then
		qtext(questList, "CURRENT TASK  ·  ТЕКУЩАЯ ЗАДАЧА", BLOOD, FONT_B, 12, nexto(), { Font = Enum.Font.GothamBold })
		questFlash = qtext(questList, string.upper(main.title), BONE, TITLE, 34, nexto())
		qtext(questList, QUEST_RU[main.id] or "", Color3.fromRGB(190, 170, 150), FONT, 14, nexto(), { TextTransparency = 0.15 })
		for k, st in ipairs(main.stages) do
			if st.done then
				qtext(questList, "✓  " .. st.text, Color3.fromRGB(110, 150, 110), FONT, 13, nexto(), { TextTransparency = 0.25 })
			elseif k == stepIndex then
				qtext(questList, st.text .. "  ◀", Color3.fromRGB(255, 220, 140), FONT_B, 20, nexto())
				if st.ru then
					qtext(questList, st.ru, BONE, FONT, 16, nexto())
				end
				if st.hint then
					qtext(questList, st.hint .. "  💡", Color3.fromRGB(190, 205, 170), HAND, 15, nexto())
				end
				qtext(questList, "follow the yellow marker on the map  ◆", Color3.fromRGB(200, 180, 110), FONT, 11, nexto(), { TextTransparency = 0.3 })
			end
		end
		local left = #main.stages - stepIndex
		if left > 0 then
			qtext(questList, "🔒 " .. left .. " more step" .. (left > 1 and "s" or "") .. " unlock after this one  ·  ещё шагов: " .. left, Color3.fromRGB(130, 120, 110), FONT, 12, nexto())
		end
		-- flash the card when a new step appears
		local key = main.id .. ":" .. stepIndex
		if lastStepKey and key ~= lastStepKey then
			playOnce("BB_UIClick", 0.8)
			toast("✓ Step done — next task unlocked!  ·  Готово! Новая задача.", "good")
			if questFlash then
				questFlash.TextColor3 = Color3.fromRGB(255, 220, 120)
				TweenService:Create(questFlash, TweenInfo.new(1.6), { TextColor3 = BONE }):Play()
			end
		end
		lastStepKey = key
	end
	-- optional quests: title + the current step in both languages
	local shown = 0
	for _, q in ipairs(matchData.quests) do
		if not q.main and q.status ~= "done" and shown < 3 then
			if shown == 0 then
				qtext(questList, "OPTIONAL  ·  ПО ЖЕЛАНИЮ", Color3.fromRGB(140, 160, 170), FONT_B, 12, nexto(), { Font = Enum.Font.GothamBold })
			end
			shown += 1
			local cur = nil
			for _, st in ipairs(q.stages) do
				if not st.done then
					cur = st
					break
				end
			end
			qtext(questList, (q.secret and "✦ " or "◇ ") .. q.title .. "  ·  " .. (QUEST_RU[q.id] or ""), COLD, FONT_B, 14, nexto())
			if cur then
				qtext(questList, "    " .. cur.text .. (cur.ru and ("\n    " .. cur.ru) or ""), Color3.fromRGB(150, 150, 150), FONT, 12, nexto())
			end
		end
	end
end

-- ===================== forest map (top left) =====================
-- North-up round map that scrolls with you: painted forest, the swamp, trails, landmarks,
-- your teammates and a pulsing marker on the current objective.
local MAP_R = 118          -- radius in pixels
local MAP_S = 0.62         -- pixels per stud
local WORLD = 900          -- the park is 900 x 900 studs centred on 0,0
local mapRoot = make("Frame", { Name = "ForestMap", Size = UDim2.new(0, MAP_R * 2 + 20, 0, MAP_R * 2 + 44), Position = UDim2.new(0, 12, 0, 10), BackgroundTransparency = 1 }, hud)
-- outer brass ring
local ring = make("Frame", { Size = UDim2.new(0, MAP_R * 2 + 16, 0, MAP_R * 2 + 16), Position = UDim2.new(0, 2, 0, 2), BackgroundColor3 = Color3.fromRGB(40, 30, 22) }, mapRoot)
round(ring, UDim.new(1, 0))
make("UIGradient", { Rotation = 35, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(200, 160, 90)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 64, 36)), ColorSequenceKeypoint.new(1, Color3.fromRGB(170, 130, 70)) }) }, ring)
stroke(ring, Color3.fromRGB(20, 14, 10), 2)
-- v0.9.5: the map window really clips now (the 558px canvas used to spill over the
-- 236px ring), and rotation gets a dedicated pivot: GuiObject.Rotation spins around
-- an object's CENTER, not its AnchorPoint, so the canvas hangs off a 0x0 pivot pinned
-- to the window centre — rotating the pivot spins the world around the player exactly.
local clip = make("Frame", { Size = UDim2.new(0, MAP_R * 2, 0, MAP_R * 2), Position = UDim2.new(0, 10, 0, 10), BackgroundColor3 = Color3.fromRGB(14, 26, 20), ClipsDescendants = true }, mapRoot)
round(clip, UDim.new(1, 0))
local pivot = make("Frame", { Size = UDim2.new(0, 0, 0, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 1 }, clip)
local canvas = make("Frame", { Size = UDim2.new(0, WORLD * MAP_S, 0, WORLD * MAP_S), BackgroundColor3 = Color3.fromRGB(22, 40, 30), BorderSizePixel = 0, ZIndex = 1 }, pivot)
make("UIGradient", { Rotation = 60, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 160, 150)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 140, 140)) }) }, canvas)
-- v0.9: ROTATING map. The canvas spins around the player's own map point (smoothly, no
-- snapping at the ±180 wrap), the player arrow stays centered and always points up —
-- the world counter-rotates around them. Zoom is a UIScale on the canvas: nothing is
-- ever rebuilt, so the map stays cheap on mobile and PC alike.
local mapRot = 0
local mapTargetRot = 0 -- last valid yaw bearing (pitch never feeds it)
local mapZoomIdx = math.clamp(Config.Minimap.DefaultIndex or 2, 1, #Config.Minimap.Sizes)
local mapZoom = Config.Minimap.Sizes[mapZoomIdx]
local zoomScale = make("UIScale", { Scale = mapZoom }, canvas)
local function toMap(x, z)
	return (x + WORLD / 2) * MAP_S, (z + WORLD / 2) * MAP_S
end
local function mapDot(parent, x, z, size, color, transp, z_)
	local mx, mz = toMap(x, z)
	local d = make("Frame", { Size = UDim2.new(0, size, 0, size), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, mx, 0, mz), BackgroundColor3 = color, BackgroundTransparency = transp or 0, BorderSizePixel = 0, ZIndex = z_ or 1 }, parent)
	round(d, UDim.new(1, 0))
	return d
end
local function mapLine(a, b, width, color, transp, z_)
	local ax, az = toMap(a.X, a.Z)
	local bx, bz = toMap(b.X, b.Z)
	local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	return make("Frame", { Size = UDim2.new(0, len + width * 0.6, 0, width), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, (ax + bx) / 2, 0, (az + bz) / 2), Rotation = math.deg(math.atan2(bz - az, bx - ax)), BackgroundColor3 = color, BackgroundTransparency = transp or 0, BorderSizePixel = 0, ZIndex = z_ or 2 }, canvas)
end
do
	local mr = Random.new(1998)
	-- swamp
	local sw = Config.MapSwamp
	local swx, swz = toMap(sw.center.X, sw.center.Z)
	local swamp = make("Frame", { Size = UDim2.new(0, sw.size.X * MAP_S, 0, sw.size.Y * MAP_S), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, swx, 0, swz), BackgroundColor3 = Color3.fromRGB(36, 70, 72), BackgroundTransparency = 0.1, BorderSizePixel = 0, ZIndex = 1 }, canvas)
	round(swamp, UDim.new(0.45, 0))
	for _ = 1, 26 do -- reeds
		mapDot(canvas, sw.center.X + mr:NextNumber(-70, 70), sw.center.Z + mr:NextNumber(-60, 60), 3, Color3.fromRGB(120, 150, 110), 0.3, 2)
	end
	-- painted forest: clusters of dark crowns, kept off the trails
	local trailPts = {}
	for _, t in pairs(Config.Trails) do
		for i = 1, #t - 1 do
			for k = 0, 10 do
				table.insert(trailPts, t[i]:Lerp(t[i + 1], k / 10))
			end
		end
	end
	for _ = 1, 520 do
		local x, z = mr:NextNumber(-440, 440), mr:NextNumber(-440, 300)
		local ok = math.abs(x - sw.center.X) > 80 or math.abs(z - sw.center.Z) > 70
		if ok then
			for _, p in ipairs(trailPts) do
				if math.abs(p.X - x) < 12 and math.abs(p.Z - z) < 12 then
					ok = false
					break
				end
			end
		end
		if ok then
			local sz = mr:NextNumber(5, 10)
			mapDot(canvas, x + 1.5, z + 1.5, sz, Color3.fromRGB(8, 16, 12), 0.35, 1) -- shadow
			mapDot(canvas, x, z, sz, Color3.fromRGB(26, 58, 38):Lerp(Color3.fromRGB(50, 84, 56), mr:NextNumber(0, 1)), 0, 1)
		end
	end
	-- trails: the road wide and grey, the unlit detour dashed
	for name, t in pairs(Config.Trails) do
		for i = 1, #t - 1 do
			if name == "road" then
				mapLine(t[i], t[i + 1], 7, Color3.fromRGB(70, 72, 74), 0, 3)
				mapLine(t[i], t[i + 1], 1, Color3.fromRGB(200, 190, 120), 0.4, 4)
			elseif name == "detour" or name == "caveDetour" then
				local n = 12
				for k = 0, n - 1, 2 do
					mapLine(t[i]:Lerp(t[i + 1], k / n), t[i]:Lerp(t[i + 1], (k + 1) / n), 3, Color3.fromRGB(150, 120, 90), 0.25, 3)
				end
			else
				mapLine(t[i], t[i + 1], 4, Color3.fromRGB(170, 140, 100), 0, 3)
			end
		end
	end
	-- park fence along the south edge
	mapLine(Vector3.new(-440, 0, 300), Vector3.new(440, 0, 300), 2, Color3.fromRGB(160, 50, 40), 0.2, 3)
	-- landmarks
	for _, lm in ipairs(Config.MapLandmarks) do
		local mx, mz = toMap(lm.pos.X, lm.pos.Z)
		local badge = make("Frame", { Size = UDim2.new(0, 20, 0, 20), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, mx, 0, mz), BackgroundColor3 = Color3.fromRGB(30, 22, 16), ZIndex = 5 }, canvas)
		round(badge, UDim.new(1, 0))
		stroke(badge, Color3.fromRGB(200, 160, 90), 1.2)
		label(badge, { Size = UDim2.fromScale(1, 1), Text = lm.icon, ZIndex = 6, MaxSize = 13, TextColor3 = BONE })
		label(canvas, { Size = UDim2.new(0, 110, 0, 14), AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0, mx, 0, mz + 11), Text = lm.name, Font = HAND, TextColor3 = Color3.fromRGB(230, 215, 180), TextStrokeTransparency = 0.3, ZIndex = 6, MaxSize = 12 })
	end
end
-- moon-fog vignette over the map edge
do
	local fogRing = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(6, 10, 14), BorderSizePixel = 0, ZIndex = 8 }, clip)
make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.18, 0.85), NumberSequenceKeypoint.new(0.82, 0.85), NumberSequenceKeypoint.new(1, 0.1) }) }, fogRing)
local fogRing2 = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(6, 10, 14), BorderSizePixel = 0, ZIndex = 8 }, clip)
make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.18, 0.85), NumberSequenceKeypoint.new(0.82, 0.85), NumberSequenceKeypoint.new(1, 0.1) }) }, fogRing2)
end
-- player arrow (always in the centre), north mark, caption
-- v0.7: "you" = a view cone (where you look) + a bold chevron, built from frames so it turns reliably
local me = make("Frame", { Size = UDim2.new(0, 140, 0, 140), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, ZIndex = 10 }, clip)
do
	local L = 62
	for a = -28, 28, 7 do -- a fan of soft beams = the view cone
		local r = math.rad(a)
		local beam = make("Frame", { Size = UDim2.new(0, 5, 0, L), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.sin(r) * L / 2, 0.5, -math.cos(r) * L / 2), Rotation = a, BackgroundColor3 = Color3.fromRGB(255, 236, 170), BorderSizePixel = 0, ZIndex = 10 }, me)
		make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.78), NumberSequenceKeypoint.new(1, 0.45) }) }, beam)
	end
	local disc = make("Frame", { Size = UDim2.new(0, 16, 0, 16), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.fromRGB(230, 60, 46), BorderSizePixel = 0, ZIndex = 11 }, me)
	round(disc, UDim.new(1, 0))
	stroke(disc, Color3.fromRGB(255, 250, 235), 2)
	for _, sgn in ipairs({ -1, 1 }) do -- chevron tip in front of the disc
		make("Frame", { Size = UDim2.new(0, 4, 0, 13), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, sgn * 3.6, 0.5, -13), Rotation = -sgn * 32, BackgroundColor3 = Color3.fromRGB(255, 250, 235), BorderSizePixel = 0, ZIndex = 12 }, me)
	end
end
-- v0.9: the north mark orbits the rim (the map rotates, north stays true)
local northMark = label(clip, { Size = UDim2.new(0, 18, 0, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, MAP_R, 0, 12), Text = "N", Font = TITLE, TextColor3 = Color3.fromRGB(240, 90, 70), TextStrokeTransparency = 0, MaxSize = 18, BackgroundTransparency = 1, ZIndex = 9 })
label(mapRoot, { Size = UDim2.new(1, -60, 0, 18), Position = UDim2.new(0, 30, 1, -20), Text = "Black Pine Park · map", Font = HAND, TextColor3 = Color3.fromRGB(220, 200, 160), TextStrokeTransparency = 0.4, MaxSize = 15 })
-- v0.9: zoom buttons (mouse click and touch alike)
local function setZoom(idx)
	mapZoomIdx = math.clamp(idx, 1, #Config.Minimap.Sizes)
	mapZoom = Config.Minimap.Sizes[mapZoomIdx]
end
local zoomOutBtn = make("TextButton", { Name = "ZoomOut", Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(0, 6, 1, -26), Text = "-", TextColor3 = Color3.fromRGB(220, 200, 160), BackgroundColor3 = Color3.fromRGB(30, 22, 16), BackgroundTransparency = 0.2, Font = TITLE, TextScaled = true, BorderSizePixel = 0, ZIndex = 12, Active = true }, mapRoot)
round(zoomOutBtn, UDim.new(1, 0))
local zoomInBtn = make("TextButton", { Name = "ZoomIn", Size = UDim2.new(0, 24, 0, 24), Position = UDim2.new(1, -30, 1, -26), Text = "+", TextColor3 = Color3.fromRGB(220, 200, 160), BackgroundColor3 = Color3.fromRGB(30, 22, 16), BackgroundTransparency = 0.2, Font = TITLE, TextScaled = true, BorderSizePixel = 0, ZIndex = 12, Active = true }, mapRoot)
round(zoomInBtn, UDim.new(1, 0))
zoomOutBtn.Activated:Connect(function()
	setZoom(mapZoomIdx - 1)
end)
zoomInBtn.Activated:Connect(function()
	setZoom(mapZoomIdx + 1)
end)
local objMark = label(canvas, { Size = UDim2.new(0, 22, 0, 22), AnchorPoint = Vector2.new(0.5, 0.5), Text = "◆", TextColor3 = Color3.fromRGB(255, 214, 80), TextStrokeTransparency = 0, ZIndex = 9, Visible = false, MaxSize = 22 })
local objEdge = label(clip, { Size = UDim2.new(0, 18, 0, 18), AnchorPoint = Vector2.new(0.5, 0.5), Text = "◆", TextColor3 = Color3.fromRGB(255, 214, 80), TextStrokeTransparency = 0, ZIndex = 11, Visible = false, MaxSize = 18 })
local mateDots = {}
function U.updateMap(root, dt)
	if not root then
		return
	end
	local p = root.Position
	local mx, mz = toMap(p.X, p.Z)
	-- v0.9.5: smooth rotation around the player's map point (shortest arc, never snaps).
	-- Yaw only — the pitch component of LookVector is dropped, so looking up/down
	-- never spins the map; straight up/down keeps the last valid bearing.
	local lv = camera.CFrame.LookVector
	local flat = Vector3.new(lv.X, 0, lv.Z)
	if flat.Magnitude > 0.05 then
		mapTargetRot = -math.deg(math.atan2(flat.X, -flat.Z))
	end
	-- GuiObject.Rotation grows CLOCKWISE on screen (y-down), so the world turns by
	-- -bearing: facing east (+90) rotates the map -90 and puts +X (east) up.
	-- The shortest-arc lerp keeps the 0/360 wrap smooth; mapRot is re-wrapped each
	-- frame so it never accumulates.
	local diff = (mapTargetRot - mapRot + 540) % 360 - 180
	mapRot += diff * math.min(1, (dt or 0.016) * (Config.Minimap.RotateLerp or 10))
	mapRot = (mapRot + 180) % 360 - 180 -- bounded, no per-frame drift
	local cw = WORLD * MAP_S
	local pax, paz = mx / cw, mz / cw -- the player's point as a fraction of the canvas
	canvas.AnchorPoint = Vector2.new(pax, paz)
	canvas.Position = UDim2.new(0, 0, 0, 0) -- the player point sits on the pivot centre
	pivot.Rotation = mapRot
	-- v0.9.3: zoomScale is a UIScale — it only has Scale; zoom pivots around canvas.AnchorPoint
	zoomScale.Scale = mapZoom
	-- the arrow keeps pointing up: it IS the view-direction indicator now.
	-- The north mark orbits the rim: rotating by θ (clockwise, y-down) moves the
	-- north direction (0,-1) to (sinθ, -cosθ).
	local th = math.rad(mapRot)
	northMark.Position = UDim2.new(0, MAP_R + math.sin(th) * (MAP_R - 12), 0, MAP_R - math.cos(th) * (MAP_R - 12))
	-- objective marker: on the map when it is close, pinned to the rim when it is far
	local obj = matchData and matchData.objective
	local pulse = 0.25 + 0.25 * math.sin(os.clock() * 5)
	local objType = typeof(obj)
	if objType == "Vector3" then
		local ox, oz = toMap(obj.X, obj.Z)
		local dx, dz = ox - mx, oz - mz
		local dist = math.sqrt(dx * dx + dz * dz)
		objMark.Position = UDim2.new(0, ox, 0, oz)
		objMark.TextTransparency = pulse
		local visR = (MAP_R - 14) / mapZoom -- canvas px that still fit inside the clip
		objMark.Visible = dist <= visR
		objEdge.Visible = dist > visR
		if objEdge.Visible then
			-- objEdge lives on the (non-rotating) clip: the canvas-space offset has
			-- to be turned by mapRot itself (clockwise, y-down) so the pin sits at
			-- the true screen bearing; the pin is unscaled, so the rim radius needs
			-- no mapZoom factor.
			local rr = math.rad(mapRot)
			local rx = dx * math.cos(rr) - dz * math.sin(rr)
			local rz = dx * math.sin(rr) + dz * math.cos(rr)
			local k = (MAP_R - 12) / dist
			objEdge.Position = UDim2.new(0, MAP_R + rx * k, 0, MAP_R + rz * k)
			objEdge.TextTransparency = pulse
		end
	else
		objMark.Visible, objEdge.Visible = false, false
	end
	-- teammates
	local seen = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local r = pl ~= player and pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
		if r and pl:GetAttribute("Status") ~= "lobby" then
			seen[pl] = true
			local d = mateDots[pl]
			if not d then
				d = mapDot(canvas, 0, 0, 9, Color3.fromRGB(120, 200, 255), 0, 9)
				stroke(d, Color3.new(0, 0, 0), 1)
				mateDots[pl] = d
			end
			local ax, az = toMap(r.Position.X, r.Position.Z)
			d.Position = UDim2.new(0, ax, 0, az)
			-- v0.8: a downed teammate pulses red on the map ("help him")
			if pl:GetAttribute("Status") == "downed" then
				local sz = 12 + math.sin(os.clock() * 6) * 4
				d.Size = UDim2.new(0, sz, 0, sz)
				d.BackgroundColor3 = Color3.fromRGB(255, 50, 40)
				d.ZIndex = 12
			else
				d.Size = UDim2.new(0, 9, 0, 9)
				d.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
				d.ZIndex = 9
			end
		end
	end
	for pl, d in pairs(mateDots) do
		if not seen[pl] then
			d:Destroy()
			mateDots[pl] = nil
		end
	end
end

-- controls reminder at the bottom for the first minute of a run
U.controlsHint = label(hud, { Size = UDim2.new(0, 760, 0, 24), Position = UDim2.new(0.5, -380, 1, -40), Text = "", Font = FONT, TextColor3 = BONE, TextStrokeTransparency = 0.4, MaxSize = 16 })
local hintUntil = 0

-- compass (top centre)
local compass = round(make("Frame", { Size = UDim2.new(0, 420, 0, 34), Position = UDim2.new(0.5, -210, 0, 12), BackgroundColor3 = PANEL, BackgroundTransparency = 0.35, ClipsDescendants = true }, hud), UDim.new(0, 8))
local compassLetters = {}
for deg, name in pairs({ [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }) do
	compassLetters[deg] = label(compass, { Size = UDim2.new(0, 40, 1, 0), Text = name, Font = FONT_B, TextColor3 = deg % 90 == 0 and WARM or COLD, MaxSize = 16 })
end
local radioMark = label(compass, { Size = UDim2.new(0, 24, 1, 0), Text = "▼", TextColor3 = Color3.fromRGB(120, 220, 160), Visible = false, MaxSize = 18 })
local radioMarkUntil = 0
local radioBearing = 0
local radioText = label(hud, { Size = UDim2.new(0, 420, 0, 20), Position = UDim2.new(0.5, -210, 0, 48), Text = "", TextColor3 = Color3.fromRGB(120, 220, 160), MaxSize = 15 })

-- status (bottom left)
local statusPanel = round(make("Frame", { Size = UDim2.new(0, 280, 0, 118), Position = UDim2.new(0, 16, 1, -134), BackgroundColor3 = PANEL, BackgroundTransparency = 0.35 }, hud))
local function bar(y, color, name)
	local holder = round(make("Frame", { Size = UDim2.new(1, -90, 0, 10), Position = UDim2.new(0, 80, 0, y), BackgroundColor3 = Color3.fromRGB(35, 40, 42) }, statusPanel), UDim.new(1, 0))
	local fill = round(make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0 }, holder), UDim.new(1, 0))
	label(statusPanel, { Size = UDim2.new(0, 70, 0, 16), Position = UDim2.new(0, 8, 0, y - 3), Text = name, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 13 })
	return fill
end
U.healthFill = bar(12, Color3.fromRGB(190, 80, 70), "Health")
local staminaFill = bar(32, Color3.fromRGB(150, 180, 190), "Stamina")
U.batteryFill = bar(52, Color3.fromRGB(230, 210, 120), "Flashlight")
U.invLabel = label(statusPanel, { Size = UDim2.new(1, -16, 0, 40), Position = UDim2.new(0, 8, 0, 70), Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, MaxSize = 14 })

-- v0.9.8: the pizza-slice inventory button — the whole interface lives in
-- PizzaInv.client.luau (own client script; it reads the shared language).
-- Wrapped in a do-block: the main chunk sits at the Roblox 200-register cap,
-- so nothing new may live at top level.
do
	local pizzaBtn = make("TextButton", {
		Name = "PizzaBtn", AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0, 56, 0, 56),
		Position = UDim2.new(1, -12, 0, 46), BackgroundColor3 = Theme.Color.cheese, BackgroundTransparency = 0.1,
		Font = Enum.Font.SourceSansBold, TextSize = 26, TextColor3 = Theme.Color.crust, Text = "I", ZIndex = 22,
	}, hud)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.3, 0)
	c.Parent = pizzaBtn
	local s = Instance.new("UIStroke")
	s.Color = Theme.Color.crust
	s.Thickness = 2
	s.Transparency = 0.3
	s.Parent = pizzaBtn
	U.pizzaBtn = pizzaBtn
	pizzaBtn.Activated:Connect(function()
		local reg = ReplicatedStorage:FindFirstChild("BBShared")
		local holder = reg and reg:FindFirstChild("PizzaInv")
		local api = holder and holder.Value
		if api and api.toggle then
			api.toggle()
		end
	end)
end
-- ability (bottom centre-left)
local abilityLabel = label(hud, { Size = UDim2.new(0, 260, 0, 22), Position = UDim2.new(0, 16, 1, -160), Text = "", TextColor3 = WARM, TextXAlignment = Enum.TextXAlignment.Left, MaxSize = 15 })
-- radio subtitle
local subtitle = label(hud, { Size = UDim2.new(0, 760, 0, 44), Position = UDim2.new(0.5, -380, 1, -170), Text = "", TextColor3 = Color3.fromRGB(190, 220, 200), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, MaxSize = 18 })
-- team (left)
local teamHud = make("Frame", { Size = UDim2.new(0, 240, 0, 160), Position = UDim2.new(0, 16, 0, 296), BackgroundTransparency = 1 }, hud) -- below the map
make("UIListLayout", { Padding = UDim.new(0, 2) }, teamHud)
-- downed / out overlay
local statusOverlay = label(gui, { Size = UDim2.new(0, 700, 0, 60), Position = UDim2.new(0.5, -350, 0.62, 0), Text = "", TextColor3 = RED, Visible = false, MaxSize = 24, ZIndex = 15 })
-- red edge for danger / hits
local vignette = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(120, 0, 0), BackgroundTransparency = 1, ZIndex = 1 }, gui)
make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, ZIndex = 40 }, gui)
-- cinematic overlay
local overlay = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Visible = false, ZIndex = 50, Active = true }, gui)
local ovTitle = label(overlay, { Size = UDim2.new(0.8, 0, 0, 60), Position = UDim2.new(0.1, 0, 0.16, 0), Text = "", Font = Enum.Font.SpecialElite, TextColor3 = WARM, ZIndex = 51, MaxSize = 46 })
local ovText = label(overlay, { Size = UDim2.new(0.66, 0, 0, 110), Position = UDim2.new(0.17, 0, 0.28, 0), Text = "", ZIndex = 51, MaxSize = 21 })
local ovNotes = label(overlay, { Size = UDim2.new(0.66, 0, 0, 210), Position = UDim2.new(0.17, 0, 0.47, 0), Text = "", TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 51, MaxSize = 16, TextColor3 = Color3.fromRGB(170, 190, 195) })

-- crosshair: dot + four ticks; they spread apart when you aim at something you can use
local crosshair = make("Frame", { Size = UDim2.new(0, 40, 0, 40), Position = UDim2.new(0.5, -20, 0.5, -20), BackgroundTransparency = 1, ZIndex = 12 }, gui) -- v0.6: lobby too
local dot = round(make("Frame", { Size = UDim2.new(0, 4, 0, 4), Position = UDim2.new(0.5, -2, 0.5, -2), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.15, BorderSizePixel = 0, ZIndex = 12 }, crosshair), UDim.new(1, 0))
local ticks = {}
for i, dir in ipairs({ Vector2.new(0, -1), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(1, 0) }) do
	local vertical = dir.X == 0
	ticks[i] = { dir = dir, frame = make("Frame", { Size = vertical and UDim2.new(0, 2, 0, 7) or UDim2.new(0, 7, 0, 2), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.25, BorderSizePixel = 0, ZIndex = 12 }, crosshair) }
end
local crossSpread = 6
local promptsShown = 0

-- mobile buttons
local mobile = {}
local function mobileButton(name, text, x, y, onDown, onUp)
	local b = make("TextButton", { Name = name, Size = UDim2.new(0, 66, 0, 66), Position = UDim2.new(1, x, 1, y), BackgroundColor3 = PANEL, BackgroundTransparency = 0.3, Text = text, TextColor3 = Color3.new(1, 1, 1), Font = FONT_B, TextScaled = true, Visible = touchUI, ZIndex = 10 }, gui)
	round(b, UDim.new(1, 0))
	stroke(b)
	make("UITextSizeConstraint", { MaxTextSize = 15 }, b)
	b.MouseButton1Down:Connect(onDown)
	if onUp then
		b.MouseButton1Up:Connect(onUp)
		b.MouseLeave:Connect(onUp)
	end
	mobile[name] = b
	return b
end

-- ===================== actions =====================
local sprintHeld, crouchOn = false, false
local function sendMove()
	R.Request:FireServer("move", { sprint = sprintHeld, crouch = crouchOn })
end
local function setSprint(on)
	if sprintHeld ~= on then
		sprintHeld = on
		sendMove()
	end
end
function U.toggleCrouch()
	crouchOn = not crouchOn
	sendMove()
end

-- Shift Lock (own implementation so it works on PC, phone and gamepad)
setShiftLock = function(on)
	shiftLockOn = on
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if on then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		if hum then
			hum.AutoRotate = false
		end
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		if hum then
			hum.AutoRotate = true
			hum.CameraOffset = Vector3.zero
		end
	end
	if mobile.ShiftLock then
		mobile.ShiftLock.BackgroundColor3 = on and Color3.fromRGB(60, 110, 70) or PANEL
	end
end
function U.toggleShiftLock()
	if openMenuName then
		return
	end
	if inMatch() then
		toast("The forest is first-person — Shift Lock works in the lobby (third-person).", "info")
		return
	end
	shiftLockWanted = not shiftLockOn
	setShiftLock(not shiftLockOn)
end

local ACTIONS = {
	Flashlight = function()
		-- v0.9.4.1: the torch is a match tool only — no flashlight in the lobby
		if inMatch() then
			R.Request:FireServer("flash")
		end
	end,
	Battery = function()
		R.Request:FireServer("battery")
	end,
	Radio = function()
		R.Request:FireServer("radio")
	end,
	Ability = function()
		R.Request:FireServer("ability")
	end,
	UseItem = function()
		R.Request:FireServer("useItem")
	end,
	Signals = function()
		if inMatch() then
			toggleMenu("signals")
		end
	end,
	ShiftLock = U.toggleShiftLock,
	Journal = function()
		if inMatch() then
			toggleMenu("journal")
		end
	end,
	Controls = function()
		toggleMenu("controls")
	end,
	Settings = function()
		toggleMenu("settings")
	end,
	Crouch = U.toggleCrouch,
}

mobileButton("Sprint", "Sprint", -150, -250, function()
	if settings.sprintToggle then
		setSprint(not sprintHeld)
	else
		setSprint(true)
	end
end, function()
	if not settings.sprintToggle then
		setSprint(false)
	end
end)
mobileButton("Crouch", "Crouch", -78, -322, ACTIONS.Crouch)
mobileButton("Flash", "Flashlight", -222, -322, ACTIONS.Flashlight)
mobileButton("Battery", "Battery", -294, -250, ACTIONS.Battery)
mobileButton("Radio", "Radio", -150, -394, ACTIONS.Radio)
mobileButton("Ability", "Ability", -222, -394, ACTIONS.Ability)
mobileButton("UseItem", "Medkit", -294, -322, ACTIONS.UseItem)
mobileButton("Signals", "Signal", -78, -394, ACTIONS.Signals)
mobileButton("ShiftLock", "Shift Lock", -78, -466, ACTIONS.ShiftLock)
mobileButton("Journal", "Journal", -150, -466, ACTIONS.Journal)
mobileButton("Menu", "Menu", -222, -466, function()
	toggleMenu("settings")
end)

local function lookupAction(kc)
	for _, a in ipairs(Config.Actions) do
		if bindOf(a.key) == kc or (a.pad and U.padOf(a.key) == kc) then
			return a.key
		end
	end
	return nil
end

UserInputService.InputBegan:Connect(function(input, processed)
	local kc = input.KeyCode
	-- rebinding captures the next key
	if waitingRebind and input.UserInputType == Enum.UserInputType.Keyboard then
		U.tryRebind(kc)
		return
	end
	-- closing menus: Escape (also when the Roblox menu eats it) or gamepad B
	if openMenuName and (kc == Enum.KeyCode.Escape or kc == Enum.KeyCode.ButtonB) then
		closeMenus()
		return
	end
	if processed then
		return
	end
	if openMenuName == "dialog" then
		local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5 })[kc]
		if n and dialogState.choices[n] then
			choose(dialogState.choices[n])
			return
		end
	end
	if openMenuName == "signals" then
		local n = ({ [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5 })[kc]
		if n then
			R.Request:FireServer("signal", n)
			closeMenus()
			return
		end
	end
	-- v0.9.8: I / gamepad L1 — the pizza-slice inventory (PizzaInv.client.luau,
	-- reached through the BBShared registry so either script may start first)
	if kc == Enum.KeyCode.I or kc == Enum.KeyCode.ButtonL1 then
		local reg = ReplicatedStorage:FindFirstChild("BBShared")
		local holder = reg and reg:FindFirstChild("PizzaInv")
		local api = holder and holder.Value
		if api and api.toggle then
			api.toggle()
		end
		return
	end
	local action = lookupAction(kc)
	if not action then
		return
	end
	if action == "Sprint" then
		if settings.sprintToggle then
			setSprint(not sprintHeld)
		else
			setSprint(true)
		end
	elseif ACTIONS[action] then
		ACTIONS[action]()
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if lookupAction(input.KeyCode) == "Sprint" and not settings.sprintToggle then
		setSprint(false)
	end
end)

-- ===================== prompts: class hold times, hide your own revive prompt =====================
local function holdFor(prompt)
	local key = prompt:GetAttribute("HoldKey")
	local base = Config.BaseHold[key] or prompt.HoldDuration
	local cls = myClass()
	if (key == "revive" or key == "reviveMedkit") and cls.reviveMult then
		base *= cls.reviveMult
	elseif (key == "install" or key == "power" or key == "refuel" or key == "generator" or key == "tune" or key == "relayTune") and cls.repairMult then
		base *= cls.repairMult
	end
	if key == "revive" and (player:GetAttribute("Medkits") or 0) > 0 then
		base = math.min(base, Config.BaseHold.reviveMedkit * (cls.reviveMult or 1))
	end
	return base
end
local hooked = setmetatable({}, { __mode = "k" })
ProximityPromptService.PromptHidden:Connect(function()
	promptsShown = math.max(0, promptsShown - 1)
end)
ProximityPromptService.PromptShown:Connect(function(prompt)
	promptsShown += 1
	prompt.HoldDuration = holdFor(prompt)
	if prompt:GetAttribute("OwnerId") == player.UserId then
		prompt.Enabled = false
	end
	if not hooked[prompt] then
		hooked[prompt] = true
		prompt:GetAttributeChangedSignal("HoldKey"):Connect(function()
			prompt.HoldDuration = holdFor(prompt)
		end)
	end
end)

-- ===================== local flashlight =====================
local flashPart = make("Part", { Name = "LocalFlash", Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false }, camera)
local localSpot = make("SpotLight", { Face = Enum.NormalId.Front, Range = Config.FlashRange, Angle = 30, Brightness = Config.FlashBrightness, Shadows = true, Enabled = false }, flashPart)
-- v0.7: a wide, dim spill around the bright hotspot, like a real torch
local spillSpot = make("SpotLight", { Face = Enum.NormalId.Front, Range = Config.FlashRange * 0.7, Angle = 75, Brightness = Config.FlashBrightness * 0.35, Shadows = false, Enabled = false }, flashPart)
U.fillLight = make("PointLight", { Range = 8, Brightness = 0.3, Enabled = false, Shadows = false }, flashPart)

-- v0.7: a detailed flashlight held in the right hand (first-person view model, local only)
local viewModel = make("Model", { Name = "FlashlightViewModel" }, nil)
local function vmPart(size, cf, color, material, shape)
	local p = make("Part", { Size = size, CFrame = cf, Color = color, Material = material or Enum.Material.Metal, Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }, viewModel)
	if shape then
		p.Shape = shape
	end
	return p
end
local VM_AXIS = CFrame.Angles(0, math.rad(90), 0) -- cylinders lie along X; turn them to point along -Z
vmPart(Vector3.new(1.3, 0.22, 0.22), VM_AXIS, Color3.fromRGB(32, 34, 36), Enum.Material.Metal, Enum.PartType.Cylinder)
vmPart(Vector3.new(0.38, 0.34, 0.34), CFrame.new(0, 0, -0.76) * VM_AXIS, Color3.fromRGB(44, 46, 48), Enum.Material.Metal, Enum.PartType.Cylinder) -- head
vmPart(Vector3.new(0.06, 0.38, 0.38), CFrame.new(0, 0, -0.96) * VM_AXIS, Color3.fromRGB(150, 150, 140), Enum.Material.Metal, Enum.PartType.Cylinder) -- bezel ring
local vmLens = vmPart(Vector3.new(0.04, 0.3, 0.3), CFrame.new(0, 0, -0.99) * VM_AXIS, Color3.fromRGB(255, 240, 200), Enum.Material.Neon, Enum.PartType.Cylinder)
for k = 0, 4 do -- rubber grip rings
	vmPart(Vector3.new(0.06, 0.24, 0.24), CFrame.new(0, 0, 0.05 + k * 0.12) * VM_AXIS, Color3.fromRGB(18, 18, 18), Enum.Material.Rubber, Enum.PartType.Cylinder)
end
vmPart(Vector3.new(0.1, 0.06, 0.18), CFrame.new(0, 0.13, -0.25), Color3.fromRGB(150, 40, 30), Enum.Material.SmoothPlastic) -- switch
vmPart(Vector3.new(0.08, 0.26, 0.26), CFrame.new(0, 0, 0.66) * VM_AXIS, Color3.fromRGB(60, 62, 64), Enum.Material.Metal, Enum.PartType.Cylinder) -- tail cap
vmPart(Vector3.new(0.05, 0.4, 0.05), CFrame.new(0, -0.22, 0.7), Color3.fromRGB(90, 30, 26), Enum.Material.Fabric) -- wrist strap
-- a gloved hand around the grip
vmPart(Vector3.new(0.42, 0.36, 0.5), CFrame.new(0.02, -0.05, 0.2), Color3.fromRGB(46, 40, 34), Enum.Material.Fabric)
vmPart(Vector3.new(0.5, 0.42, 1.2), CFrame.new(0.06, -0.1, 0.95), Color3.fromRGB(60, 76, 58), Enum.Material.Fabric) -- sleeve
local vmOffsets = {}
for _, p in ipairs(viewModel:GetChildren()) do
	vmOffsets[p] = p.CFrame -- parts were built around the origin, pointing along -Z
end
local vmSway = CFrame.new()
local lastCamCF = camera.CFrame

-- ===================== graphics =====================
applyGraphics = function()
	local low = settings.gfx == "low"
	localSpot.Shadows = not low
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ParticleEmitter") then
			d.Enabled = not low
		end
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Enabled = not low
	end
end

-- ===================== local animations (only if IDs are configured) =====================
local animTracks = {}
local function setupAnimations(character)
	animTracks = {}
	local hum = character:WaitForChild("Humanoid", 10)
	local animator = hum and hum:WaitForChild("Animator", 10)
	if not animator then
		return
	end
	for key, id in pairs(Config.Animations) do
		if id and id ~= 0 then
			local a = Instance.new("Animation")
			a.AnimationId = "rbxassetid://" .. tostring(id)
			local ok, track = pcall(function()
				return animator:LoadAnimation(a)
			end)
			if ok and track then
				animTracks[key] = track
			end
		end
	end
end
U.POSE_ANIM = { sprint = "Run", crouch = "Crouch", tired = "Tired", downed = "Downed" }
player:GetAttributeChangedSignal("Pose"):Connect(function()
	local want = U.POSE_ANIM[player:GetAttribute("Pose") or ""]
	for key, track in pairs(animTracks) do
		if key == want then
			if not track.IsPlaying then
				track:Play(0.25)
			end
		elseif track.IsPlaying and key ~= "Revive" then
			track:Stop(0.25)
		end
	end
end)
player.CharacterAdded:Connect(function(c)
	task.spawn(setupAnimations, c)
	crouchOn = false
	sprintHeld = false
	if shiftLockOn then
		task.wait(0.5)
		setShiftLock(true)
	end
end)
if player.Character then
	task.spawn(setupAnimations, player.Character)
end

-- ===================== remote handlers =====================
R.Profile.OnClientEvent:Connect(function(p)
	profile = p
	if p.settings then
		for k, v in pairs(p.settings) do
			settings[k] = v
		end
	end
	applyAudioSettings()
	applyGraphics()
	coinsLabel.Text = "Coins: " .. p.coins
	-- v0.9.8: the profile carries the interface language — push it to the
	-- replicated copy so the pizza inventory (and any late UI) reads the right one
	U.lang = settings.lang
	do
		local reg = ReplicatedStorage:FindFirstChild("BBShared")
		local holder = reg and reg:FindFirstChild("PizzaInv")
		local api = holder and holder.Value
		if api and api.refresh then
			api.refresh()
		end
	end
	if openMenuName == "shop" then
		renderShop()
	elseif openMenuName == "classes" then
		renderClasses()
	end
end)

R.Lobby.OnClientEvent:Connect(function(d)
	lobbyData = d
	renderLobby()
	if openMenuName == "classes" then
		renderClasses()
	end
end)

R.Match.OnClientEvent:Connect(function(d)
	matchData = d
	for _, id in ipairs(d.evidence or {}) do
		evidenceSeen[id] = true
	end
	U.renderQuests()
	for _, c in ipairs(teamHud:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	for i, t in ipairs(d.team or {}) do
		local st = ({ active = "", downed = Locales.forPlayer(player, "hud.map.downed"), out = Locales.forPlayer(player, "hud.map.out"), holding = Locales.forPlayer(player, "hud.map.holding"), boarding = Locales.forPlayer(player, "hud.map.boarding"), boarded = Locales.forPlayer(player, "hud.map.boarded") })[t.status] or ""
		label(teamHud, { Size = UDim2.new(1, 0, 0, 20), Text = t.name .. " · " .. Config.class(t.class).name .. st, TextColor3 = t.status == "downed" and RED or COLD, TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = i, MaxSize = 15 })
	end
end)

R.Notify.OnClientEvent:Connect(function(text, tone)
	toast(text, tone)
	if tone == "bad" or tone == "warn" then
		playOnce("BB_UIError")
	end
end)

R.Radio.OnClientEvent:Connect(function(text, kind)
	table.insert(radioLog, text)
	if #radioLog > 20 then
		table.remove(radioLog, 1)
	end
	playOnce("BB_RadioStatic")
	subtitle.Text = "📻 " .. text
	subtitle.BackgroundTransparency = 0.5
	local my = text
	task.delay(9, function()
		if subtitle.Text == "📻 " .. my then
			subtitle.Text = ""
			subtitle.BackgroundTransparency = 1
		end
	end)
end)

-- shake & effects
local shakeUntil, shakePower = 0, 0
local function shake(power, seconds)
	if not settings.shake then
		return
	end
	shakePower = power
	shakeUntil = os.clock() + seconds
end

-- track highlighting
local trackHighlights = {}
local markUntil, markPos, markRadius = 0, nil, 0
U.signalMarkers = {}

R.Fx.OnClientEvent:Connect(function(kind, a)
	if kind == "pickup" then
		playOnce("BB_Pickup")
	elseif kind == "search" then
		playOnce("BB_Search")
	elseif kind == "flashClick" then
		playOnce("BB_FlashClick")
	elseif kind == "batterySwap" then
		playOnce("BB_BatterySwap")
	elseif kind == "hit" then
		shake(1.2, 0.5)
		vignette.BackgroundTransparency = 0.4
		TweenService:Create(vignette, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
		playOnce("BB_Downed", 1.3)
	elseif kind == "downed" then
		if a == player then
			playOnce("BB_Downed")
			shake(1, 0.6)
		end
	elseif kind == "revived" then
		if a == player then
			playOnce("BB_Revive")
		end
	elseif kind == "scare" then
		playOnce("BB_Sting")
		shake(0.8, 0.7)
	elseif kind == "openMenu" then
		openMenu(a)
	elseif kind == "dialog" then
		U.openDialog(a)
	elseif kind == "evidence" then
		evidenceSeen[a.id] = true
		playOnce("BB_Pickup")
		toast("Evidence: " .. a.name .. " (" .. a.by .. ")", "good")
		toast(a.text, "info")
	elseif kind == "radio" then
		if a.jammed then
			playOnce("BB_RadioStatic")
			radioText.Text = "Static. The relay is jamming the radio."
		else
			playOnce("BB_RadioBeep")
			radioBearing = a.bearing
			radioMarkUntil = os.clock() + 9
			local dirs = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
			local idx = (math.floor(((a.bearing % 360) + 22.5) / 45) % 8) + 1
			radioText.Text = "Target bearing: " .. dirs[idx] .. (a.dist and (", ~" .. a.dist .. " m") or "")
		end
		task.delay(9, function()
			if os.clock() >= radioMarkUntil - 0.1 then
				radioText.Text = ""
			end
		end)
	elseif kind == "tracks" then
		markUntil = os.clock() + a.duration
		markPos = a.pos
		markRadius = a.radius
	elseif kind == "signal" then
		local sig = nil
		for _, s in ipairs(Config.Signals) do
			if s.key == a.key then
				sig = s
			end
		end
		if sig then
			playOnce("BB_Signal")
			toast(a.from .. ": " .. sig.text, (sig.key == "Monster" or sig.key == "Help") and "bad" or "info")
			if a.pos then
				local anchor = make("Part", { Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2), Position = a.pos + Vector3.new(0, 4, 0) }, workspace)
				local bb = make("BillboardGui", { Size = UDim2.new(0, 160, 0, 40), AlwaysOnTop = true, MaxDistance = 300 }, anchor)
				label(bb, { Size = UDim2.fromScale(1, 1), Text = "◉ " .. sig.text, TextColor3 = sig.color, Font = FONT_B, MaxSize = 18 })
				table.insert(U.signalMarkers, anchor)
				task.delay(8, function()
					anchor:Destroy()
				end)
			end
		end
	end
end)

R.Intro.OnClientEvent:Connect(function(classKey)
	closeMenus()
	warned = {}
	evidenceSeen = {}
	radioLog = {}
	overlay.Visible = true
	overlay.BackgroundTransparency = 0
	ovNotes.Text = ""
	local cls = Config.class(classKey)
	for _, line in ipairs({ "Black Pine National Park. 01:12.", "Four rangers never came back from patrol.", "No signal. The car is past the gate. The gate is locked.", "Stay together. The forest remembers." }) do
		ovTitle.Text = ""
		ovText.Text = line
		ovText.TextTransparency = 1
		TweenService:Create(ovText, TweenInfo.new(0.6), { TextTransparency = 0 }):Play()
		task.wait(1.8)
	end
	ovTitle.Text = cls.name
	ovTitle.TextColor3 = cls.color
	ovText.Text = cls.desc
	task.wait(2.4)
	TweenService:Create(overlay, TweenInfo.new(1.4), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(ovTitle, TweenInfo.new(1.4), { TextTransparency = 1 }):Play()
	TweenService:Create(ovText, TweenInfo.new(1.4), { TextTransparency = 1 }):Play()
	task.wait(1.5)
	overlay.Visible = false
	ovTitle.TextTransparency = 0
	ovText.TextTransparency = 0
	toast("First task — start the generator at the ranger station. Your radio (" .. keyName(bindOf("Radio")) .. ") points the way.", "info")
	toast("Controls — " .. keyName(bindOf("Controls")) .. ". Team signals — " .. keyName(bindOf("Signals")) .. ".", "info")
end)

local SHOTS = {
	signal = { CFrame.lookAt(Vector3.new(30, 14, 300), Vector3.new(0, 3, 340)), CFrame.lookAt(Vector3.new(20, 30, 380), Vector3.new(0, 3, 480)) },
	onestays = { CFrame.lookAt(Vector3.new(-30, 10, 270), Vector3.new(-14, 3, 292)), CFrame.lookAt(Vector3.new(-10, 18, 250), Vector3.new(0, 3, 330)) },
	wrongvoice = { CFrame.lookAt(Vector3.new(0, 20, 380), Vector3.new(0, 3, 460)), CFrame.lookAt(Vector3.new(0, 8, 470), Vector3.new(0, 3, 520)) },
	silence = { CFrame.lookAt(Vector3.new(-90, 30, -250), Vector3.new(-90, 3, -305)), CFrame.lookAt(Vector3.new(-60, 70, -200), Vector3.new(-90, 0, -305)) },
	debt = { CFrame.lookAt(Vector3.new(-370, 10, -300), Vector3.new(-400, 3, -336)), CFrame.lookAt(Vector3.new(-390, 20, -310), Vector3.new(-440, 3, -360)) },
	dawn = { CFrame.lookAt(Vector3.new(210, 50, -100), Vector3.new(0, 0, 0)), CFrame.lookAt(Vector3.new(210, 80, -60), Vector3.new(0, 0, 100)) },
}

-- v0.9.7: evacuation-ride camera state + logic. Stored on U (the helper table
-- from v0.8) instead of fresh top-level locals: this script's main chunk sits
-- right at Roblox's 200-local-register limit — adding three top-level locals in
-- v0.9.7 is what made the compiler die on `riseTiles` ("Out of local registers
-- ... exceeded limit 200"). Fields on U cost zero main-chunk registers.
-- v0.9.8: ride camera rewrite, from the field report "the character vanishes and
-- the camera zooms in after boarding". Causes found in the old code: (1) the
-- blend lerped the camera in a straight line — straight THROUGH the car body,
-- so the screen filled with cabin interior and the rider "disappeared"; (2) the
-- FOV was pinned to 70 here and in the movement-feel branch — a visible zoom
-- lurch the moment the player sat down. New behaviour: an arcing blend over the
-- roof, a comfortable over-the-rear-seat view (the rider stays visible through
-- the glass), smooth follow while driving, geometry pull-in, ZERO FOV changes,
-- and a soft 0.7 s hand-back on exit.
U.carCam = { active = false, blendIn = 0, exitT = 0, body = nil, from = nil, ctrl = nil, fromLook = nil, params = nil }

function U.updateCarCam(dt, playing, st, root, hum)
	local carCam = U.carCam
	local seatedNow = playing and st == "boarded" and not inEnding
	if seatedNow then
		if not (carCam.body and carCam.body.Parent) then
			local mapF = workspace:FindFirstChild("Map")
			local carM = mapF and mapF:FindFirstChild("PatrolCar")
			carCam.body = carM and carM.PrimaryPart
		end
		local body = carCam.body
		if body and body.Parent then
			-- body-relative pose: floats just above the rear deck, under the roof
			-- line, looking down the road ahead through the cabin glass
			local desiredPos = (body.CFrame * CFrame.new(0, 3.35, -6.4)).Position
			local desiredLook = (body.CFrame * CFrame.new(0, 2.6, 8)).Position
			if not carCam.active then
				carCam.active = true
				carCam.blendIn = 0
				carCam.exitT = 0
				carCam.from = camera.CFrame.Position
				carCam.fromLook = camera.CFrame.Position + camera.CFrame.LookVector * 40
				carCam.ctrl = (carCam.from + desiredPos) * 0.5 + Vector3.new(0, 7.5, 0)
				camera.CameraType = Enum.CameraType.Scriptable
			end
			if carCam.blendIn < 0.9 then
				-- quadratic bezier over the roof; the look point rotates from the
				-- launch orientation to the ride orientation — no snap, no sweep
				-- through the body
				carCam.blendIn += dt
				local t = math.clamp(carCam.blendIn / 0.9, 0, 1)
				t = t * t * (3 - 2 * t)
				local a = carCam.from:Lerp(carCam.ctrl, t)
				local b = carCam.ctrl:Lerp(desiredPos, t)
				camera.CFrame = CFrame.lookAt(a:Lerp(b, t), carCam.fromLook:Lerp(desiredLook, t))
			else
				camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(desiredPos, desiredLook), math.min(1, dt * 6))
			end
			-- never let geometry slide between the camera and the car
			local camPos = camera.CFrame.Position
			local toLook = desiredLook - camPos
			if toLook.Magnitude > 1.5 then
				if not carCam.params then
					carCam.params = RaycastParams.new()
					carCam.params.FilterType = Enum.RaycastFilterType.Exclude
				end
				carCam.params.FilterDescendantsInstances = { body }
				local hit = workspace:Raycast(camPos, toLook, carCam.params)
				if hit and (hit.Position - camPos).Magnitude < toLook.Magnitude - 0.6 then
					local safe = math.max(1.2, (hit.Position - camPos).Magnitude - 0.5)
					camera.CFrame = CFrame.lookAt(camPos, camPos + toLook.Unit * safe)
				end
			end
			-- v0.9.8: the FOV is NEVER touched here — no zoom on boarding, ever
		end
	elseif carCam.active then
		carCam.exitT += dt
		if root and root.Parent and carCam.exitT < 0.7 then
			local back = CFrame.lookAt(
				(root.CFrame * CFrame.new(0, 2.4, 7.5)).Position,
				root.Position + Vector3.new(0, 1.4, 0)
			)
			camera.CFrame = camera.CFrame:Lerp(back, math.min(1, dt * 7))
		else
			carCam.active = false
			carCam.body = nil
			camera.CameraType = Enum.CameraType.Custom
			if hum then
				camera.CameraSubject = hum
			end
		end
	end
end

R.Ending.OnClientEvent:Connect(function(d)
	inEnding = true
	-- v0.9.8: the "onestays" ending names the holder — localize the %s in place
	if d.key == "onestays" and d.text then
		d.text = Locales.forPlayer(player, "ending.onestays", d.holderName or "Someone")
	end
	U.carCam.active = false -- the ride camera must not fight the ending shot
	closeMenus()
	hud.Visible = false
	heartbeat:Stop()
	staticLoop:Stop()
	local music = d.tone == "good" and "BB_EndGood" or (d.tone == "mystery" and "BB_EndMystery" or (d.tone == "bittersweet" and "BB_EndMystery" or "BB_EndBad"))
	if endingMusic then
		endingMusic:Destroy()
	end
	endingMusic = sound2D(music, false, groups.Music)
	endingMusic:Play()
	local shot = SHOTS[d.key] or SHOTS.dawn
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = shot[1]
	TweenService:Create(camera, TweenInfo.new(Config.EndingSeconds, Enum.EasingStyle.Sine), { CFrame = shot[2] }):Play()
	overlay.Visible = true
	overlay.BackgroundTransparency = 1
	TweenService:Create(overlay, TweenInfo.new(2.5), { BackgroundTransparency = 0.3 }):Play()
	ovTitle.Text = d.title
	ovTitle.TextColor3 = d.tone == "good" and GOOD or (d.tone == "bad" and RED or WARM)
	ovText.Text = d.text
	local notes = {}
	table.insert(notes, table.concat(d.fates, "\n"))
	table.insert(notes, "")
	table.insert(notes, "Evidence (" .. #d.evidence .. "): " .. (#d.evidence > 0 and table.concat(d.evidence, ", ") or "none"))
	table.insert(notes, "Teammates revived: " .. d.revives .. " · Side goals: " .. d.sideDone)
	local tl = d.threatLog
	table.insert(notes, "The forest remembered: noise " .. tl.noise .. " · light " .. tl.light .. " · worn trails " .. tl.paths .. " · splitting up " .. tl.split)
	table.insert(notes, "")
	table.insert(notes, "Reward: +" .. d.coins .. " coins")
	ovNotes.Text = table.concat(notes, "\n")
	for _, l in ipairs({ ovTitle, ovText, ovNotes }) do
		l.TextTransparency = 1
		TweenService:Create(l, TweenInfo.new(2.2), { TextTransparency = 0 }):Play()
	end
	task.wait(Config.EndingSeconds - 0.6)
	TweenService:Create(overlay, TweenInfo.new(0.6), { BackgroundTransparency = 0 }):Play()
	task.wait(0.9)
	camera.CameraType = Enum.CameraType.Custom
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		camera.CameraSubject = hum
	end
	inEnding = false
	overlay.Visible = false
	matchData = nil
end)

-- ===================== per-frame =====================
local bobT = 0
local stepT = 0
-- v0.9: stair-surface detection (hoisted params: one cheap raycast per step, no churn)
local stepExclude = {}
local stepParams = RaycastParams.new()
stepParams.FilterType = Enum.RaycastFilterType.Exclude
stepParams.FilterDescendantsInstances = stepExclude
local rustleSound = nil
local nextWindowEvent = os.clock() + math.random(90, 200)
local baseDensity = nil
local baseColor = nil
local darkSpots = {}
local darkScanAt = 0

function U.findMonster()
	local mapF = workspace:FindFirstChild("Map")
	return mapF and mapF:FindFirstChild("Stooped")
end

RunService.RenderStepped:Connect(function(dt)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local st = status()
	local playing = inMatch()
	local active = st == "active" or st == "holding"

	-- v0.9.7: ride camera (state + logic on U, see U.carCam / U.updateCarCam)
	U.updateCarCam(dt, playing, st, root, hum)

	-- mode switching
	lobbyUI.Visible = not playing and not inEnding
	hud.Visible = playing and not inEnding and player:GetAttribute("Cutscene") ~= true
	if playing then
		U.updateMap(root, dt)
		if hintUntil == 0 then
			hintUntil = os.clock() + 60
		end
		U.controlsHint.Text = os.clock() < hintUntil and string.format("[%s] sprint / бег   ·   [%s] flashlight / фонарь   ·   [E] use / действие   ·   [%s] radio / рация", keyName(bindOf("Sprint")), keyName(bindOf("Flashlight")), keyName(bindOf("Radio"))) or ""
	else
		hintUntil = 0
	end
	for name, b in pairs(mobile) do
		b.Visible = touchUI and not inEnding and player:GetAttribute("Cutscene") ~= true and (playing or name == "Menu" or name == "ShiftLock")
	end
	if playing then
		if not ambForest.IsPlaying then
			ambForest:Play()
			birds:Play()
			ambLobby:Stop()
		end
		if lobbyMusic.IsPlaying then -- v0.9.6: lobby music only while no match is running
			lobbyMusic:Stop()
		end
	else
		if not ambLobby.IsPlaying then
			ambLobby:Play()
			ambForest:Stop()
			birds:Stop()
			staticLoop:Stop()
			heartbeat:Stop()
			breath:Stop()
		end
		if not lobbyMusic.IsPlaying then
			lobbyMusic:Play()
		end
	end

	-- shift lock: face where the camera looks
	if shiftLockOn and hum and root and not openMenuName then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude > 0.01 and st ~= "downed" then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + look.Unit)
		end
	end

	-- crosshair (lobby and forest)
	do
		local aimed = promptsShown > 0
		if not aimed then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { character or workspace.Terrain, camera }
			local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 12, params)
			if hit and hit.Instance and (hit.Instance:FindFirstChildOfClass("ProximityPrompt") or (hit.Instance.Parent and hit.Instance.Parent:FindFirstChildOfClass("ProximityPrompt"))) then
				aimed = true
			end
		end
		local target = aimed and 15 or 6
		crossSpread += (target - crossSpread) * math.min(1, dt * 14)
		for _, t in ipairs(ticks) do
			t.frame.Position = UDim2.new(0.5, t.dir.X * crossSpread, 0.5, t.dir.Y * crossSpread)
			t.frame.BackgroundColor3 = aimed and WARM or Color3.new(1, 1, 1)
		end
		dot.BackgroundColor3 = aimed and WARM or Color3.new(1, 1, 1)
		crosshair.Visible = not openMenuName and not inEnding and player:GetAttribute("Cutscene") ~= true and (not playing or st == "active" or st == "holding")
	end

	-- local flashlight: held in the right hand, follows the camera with a little sway; aim up, down, anywhere
	-- v0.9.4.2: no torch in the lobby AND none in hand until it is picked up in the
	-- forest — the view model only appears once the HasFlash attribute is set
	local hasTorch = player:GetAttribute("HasFlash") == true
	local flashOn = playing and hasTorch and player:GetAttribute("Flash") == true and active
	local showVM = not inEnding and settings.gfx ~= "off" and player:GetAttribute("Cutscene") ~= true and playing and hasTorch
	if showVM then
		local camCF = camera.CFrame
		local delta = lastCamCF:ToObjectSpace(camCF)
		local rx, ry = delta:ToEulerAnglesYXZ()
		vmSway = vmSway:Lerp(CFrame.Angles(math.clamp(-rx * 1.5, -0.12, 0.12), math.clamp(-ry * 1.5, -0.12, 0.12), 0), math.min(1, dt * 10))
		local moving = root and root.AssemblyLinearVelocity.Magnitude > 2
		local bob = moving and CFrame.new(math.sin(os.clock() * 9) * 0.025, math.abs(math.cos(os.clock() * 9)) * 0.03, 0) or CFrame.new()
		local base = camCF * CFrame.new(0.85, -0.78, -1.5) * vmSway * bob * CFrame.Angles(math.rad(2), math.rad(4), 0)
		for p, off in pairs(vmOffsets) do
			p.CFrame = base * off
		end
		viewModel.Parent = camera
		vmLens.Material = flashOn and Enum.Material.Neon or Enum.Material.Glass
		vmLens.Color = flashOn and Color3.fromRGB(255, 240, 200) or Color3.fromRGB(70, 74, 80)
		-- light from the lens, aimed where you look (a touch behind the crosshair, so it feels hand-held)
		flashPart.CFrame = CFrame.lookAt(vmLens.Position, camCF.Position + camCF.LookVector * 40)
		lastCamCF = camCF
	else
		viewModel.Parent = nil
		flashPart.CFrame = camera.CFrame
		lastCamCF = camera.CFrame
	end
	localSpot.Enabled = flashOn
	spillSpot.Enabled = flashOn
	U.fillLight.Enabled = flashOn
	spillSpot.Color = localSpot.Color
	-- no mouse arrow in the middle of the screen during a run (the crosshair is enough)
	UserInputService.MouseIconEnabled = not (playing and not openMenuName and not inEnding)
	local cos = profile and Config.cosmetic(profile.equipped.flash)
	localSpot.Color = cos and cos.color or WARM
	if character then
		local att = character:FindFirstChild("BB_FlashAtt", true)
		if att and att:FindFirstChild("Flash") then
			att.Flash.Brightness = 0 -- you see your own camera light instead
		end
	end

	if playing then
		-- bars
		local maxSt = player:GetAttribute("StaminaMax") or 100
		U.healthFill.Size = UDim2.new(math.clamp((player:GetAttribute("Health") or 100) / Config.MaxHealth, 0, 1), 0, 1, 0)
		staminaFill.Size = UDim2.new(math.clamp((player:GetAttribute("Stamina") or 100) / maxSt, 0, 1), 0, 1, 0)
		staminaFill.BackgroundColor3 = player:GetAttribute("Exhausted") and RED or Color3.fromRGB(150, 180, 190)
		U.batteryFill.Size = UDim2.new(math.clamp((player:GetAttribute("Battery") or 0) / Config.BatterySeconds, 0, 1), 0, 1, 0)
		-- v0.9.8: the old text inventory label is retired — the pizza inventory
		-- (PizzaInv.client.luau, key I) owns the inventory UI now
		U.invLabel.Visible = false
		local cls = myClass()
		if cls.ability then
			local left = player:GetAttribute("AbilityLeft") or 0
			local used = player:GetAttribute("AbilityUsed")
			abilityLabel.Text = cls.ability.name .. " [" .. keyName(bindOf("Ability")) .. "]" .. (used and " — used" or (left > 0 and (" — " .. left .. " s") or " — ready"))
			abilityLabel.TextColor3 = (used or left > 0) and Color3.fromRGB(120, 120, 120) or WARM
		else
			abilityLabel.Text = ""
		end
		-- compass
		local look = camera.CFrame.LookVector
		local yaw = math.deg(math.atan2(look.X, -look.Z))
		for deg, l in pairs(compassLetters) do
			local d = ((deg - yaw + 540) % 360) - 180
			l.Position = UDim2.new(0.5, d * 2.2 - 20, 0, 0)
			l.Visible = math.abs(d) < 100
		end
		if os.clock() < radioMarkUntil then
			local d = ((radioBearing - yaw + 540) % 360) - 180
			radioMark.Visible = math.abs(d) < 100
			radioMark.Position = UDim2.new(0.5, d * 2.2 - 12, 0, 0)
		else
			radioMark.Visible = false
		end
		-- downed / out overlay
		if st == "downed" then
			statusOverlay.Text = "You are down (" .. (player:GetAttribute("BleedLeft") or 0) .. "s). Call for help (" .. keyName(bindOf("Signals")) .. "). Get up yourself — " .. keyName(bindOf("UseItem")) .. ((player:GetAttribute("Tokens") or 0) > 0 and " (token)" or (player:GetAttribute("SecondLife") and " (second life)" or " — nothing to use"))
			statusOverlay.Visible = true
		elseif st == "out" then
			statusOverlay.Text = "Dragged into the dark… You'll wake up at the station."
			statusOverlay.Visible = true
		elseif st == "holding" then
			statusOverlay.Text = Locales.forPlayer(player, "hud.holdingWinch")
			statusOverlay.TextColor3 = WARM
			statusOverlay.Visible = true
		else
			statusOverlay.Visible = false
			statusOverlay.TextColor3 = RED
		end
	else
		statusOverlay.Visible = false
	end

	-- movement feel: head bob, FOV, footsteps, breathing
	-- v0.9.8: while boarding/seated the FOV is left ALONE — the old code lerped
	-- it to 70 (or hard-set 70) the moment the player stopped moving, which read
	-- as an unexpected zoom right after climbing in
	if playing and active and hum and root and not inEnding and st ~= "boarding" and st ~= "boarded" then
		local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
		local running = speed > Config.WalkSpeed + 2
		local target = running and 76 or 70
		camera.FieldOfView += (target - camera.FieldOfView) * math.min(1, dt * 5)
		local offset = shiftLockOn and Vector3.new(1.7, 0.4, 0) or Vector3.zero
		if crouchOn then
			offset += Vector3.new(0, -1.2, 0)
		end
		if speed > 1.5 and hum.FloorMaterial ~= Enum.Material.Air then
			bobT += dt * (running and 12 or 7.5)
			if settings.headBob then
				local amp = running and 0.16 or 0.07
				offset += Vector3.new(math.cos(bobT * 0.5) * amp * 0.6, math.abs(math.sin(bobT)) * amp, 0)
			end
			stepT -= dt
			if stepT <= 0 then
				stepT = running and 0.32 or (crouchOn and 0.7 or 0.5)
				-- v0.9: wooden stairs and decks get their own footstep sound
				local onStairs = false
				table.clear(stepExclude)
				table.insert(stepExclude, character)
				local hit = workspace:Raycast(root.Position, Vector3.new(0, -3.4, 0), stepParams)
				if hit and hit.Instance then
					local hn = hit.Instance.Name
					onStairs = hn == "StairStep" or hn == "StairLanding" or hn == "Deck"
				end
				if onStairs then
					local s = playOnce("BB_StairStep", 0.9 + math.random() * 0.25)
					s.Volume = s.Volume * (crouchOn and 0.4 or 1)
				else
					local s = playOnce("BB_Footstep", 0.85 + math.random() * 0.3)
					s.Volume = s.Volume * (crouchOn and 0.4 or 1)
				end
			end
		end
		if os.clock() < shakeUntil then
			local p = shakePower * (shakeUntil - os.clock())
			offset += Vector3.new((math.random() - 0.5) * p, (math.random() - 0.5) * p, 0)
		end
		hum.CameraOffset = hum.CameraOffset:Lerp(offset, math.min(1, dt * 10))
		if player:GetAttribute("Exhausted") then
			if not breath.IsPlaying then
				breath:Play()
			end
		elseif breath.IsPlaying then
			breath:Stop()
		end
	elseif hum and not inEnding and st ~= "boarding" and st ~= "boarded" then
		hum.CameraOffset = shiftLockOn and Vector3.new(1.7, 0.4, 0) or Vector3.zero
		if camera.FieldOfView ~= 70 then
			camera.FieldOfView = 70
		end
	end

	-- danger cues: birds fall silent, static, rustling grass, heartbeat
	local monsterModel = U.findMonster()
	local danger = 0
	local mdist = math.huge
	local mstate = monsterModel and monsterModel:GetAttribute("State") or "hidden"
	if playing and root and monsterModel and monsterModel.PrimaryPart and mstate ~= "hidden" then
		mdist = (monsterModel.PrimaryPart.Position - root.Position).Magnitude
		if mstate == "chase" or mstate == "lose" then
			danger = math.clamp(1 - mdist / Config.Monster.DangerRange, 0, 1)
		end
	end
	local tier = workspace:GetAttribute("ThreatTier") or 0
	local birdTarget = (tier >= 2 or mdist < 120) and 0 or (Config.SoundVolume.BB_Birds * (tier == 1 and 0.5 or 1))
	birds.Volume += (birdTarget - birds.Volume) * math.min(1, dt * 0.8)
	if playing and (mdist < 80 or tier >= 3) then
		if not staticLoop.IsPlaying then
			staticLoop:Play()
		end
		staticLoop.Volume = 0.05 + 0.25 * math.clamp(1 - mdist / 80, 0, 1)
	elseif staticLoop.IsPlaying then
		staticLoop:Stop()
	end
	if playing and monsterModel and monsterModel.PrimaryPart and mdist < 45 and mstate ~= "observe" then
		if not rustleSound then
			rustleSound = Audio.make("BB_Rustle", monsterModel.PrimaryPart, { Looped = true, RollOffMaxDistance = 50 })
			rustleSound.SoundGroup = groups.Master
			rustleSound:Play()
		end
	elseif rustleSound then
		rustleSound:Destroy()
		rustleSound = nil
	end
	if danger > 0.02 and active then
		if not heartbeat.IsPlaying then
			heartbeat:Play()
		end
		heartbeat.PlaybackSpeed = 0.9 + danger * 0.6
		vignette.BackgroundTransparency = math.max(vignette.BackgroundTransparency - dt, 1 - danger * 0.35)
	else
		if heartbeat.IsPlaying then
			heartbeat:Stop()
		end
		if vignette.BackgroundTransparency < 1 then
			vignette.BackgroundTransparency = math.min(1, vignette.BackgroundTransparency + dt * 0.8)
		end
	end

	-- zone atmosphere: swamp fog, the view from the fire tower, dark-place warnings
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm then
		baseDensity = baseDensity or atm.Density
		local want = baseDensity
		if playing and root then
			if (root.Position - Vector3.new(-185, 0, -120)).Magnitude < 90 then
				want = baseDensity + 0.15
			elseif (root.Position - Vector3.new(210, 42, -130)).Magnitude < 10 then
				want = baseDensity * 0.55
			end
		elseif not playing then
			want = 0.22
		end
		if settings.gfx == "low" then
			want *= 0.85
		end
		atm.Density += (want - atm.Density) * math.min(1, dt * 0.7)
		baseColor = baseColor or atm.Color
		local wantColor = playing and baseColor or Color3.fromRGB(80, 98, 128)
		atm.Color = atm.Color:Lerp(wantColor, math.min(1, dt * 0.7))
	end
	if playing and root then
		-- the list of warning spots is refreshed rarely (cheap on phones, works with streaming)
		if os.clock() > darkScanAt then
			darkScanAt = os.clock() + 5
			darkSpots = {}
			local mapF = workspace:FindFirstChild("Map")
			if mapF then
				for _, d in ipairs(mapF:GetDescendants()) do
					if d.Name == "DarkWarning" and d:IsA("BasePart") then
						table.insert(darkSpots, d)
					end
				end
			end
		end
		for _, d in ipairs(darkSpots) do
			if not warned[d] and d.Parent and (d.Position - root.Position).Magnitude < (d:GetAttribute("Radius") or 12) then
				warned[d] = true
				playOnce("BB_Whisper")
				toast(d:GetAttribute("Text") or "It's dark ahead.", "warn")
				shake(0.15, 0.4)
			end
		end
	end

	-- tracks: the Tracker sees fresh ones; "Mark Tracks" shows all nearby for the team
	if playing and root and (os.clock() % 0.5) < dt then
		local mapF = workspace:FindFirstChild("Map")
		local tracks = mapF and mapF:FindFirstChild("Tracks")
		local want = {}
		local cls = myClass()
		local nowT = workspace:GetServerTimeNow()
		if tracks then
			for _, t in ipairs(tracks:GetChildren()) do
				local fresh = cls.seesTracks and (nowT - (t:GetAttribute("T") or 0)) < 25 and (t.Position - root.Position).Magnitude < cls.seesTracks
				local marked = os.clock() < markUntil and markPos and (t.Position - markPos).Magnitude < markRadius
				if fresh or marked then
					want[t] = true
				end
			end
		end
		local n = 0
		for t in pairs(want) do
			n += 1
			if n <= 50 and not trackHighlights[t] then
				trackHighlights[t] = make("Highlight", { Adornee = t, FillColor = Color3.fromRGB(150, 220, 120), FillTransparency = 0.4, OutlineTransparency = 0.6, DepthMode = Enum.HighlightDepthMode.Occluded }, t)
			end
		end
		for t, h in pairs(trackHighlights) do
			if not want[t] or not t.Parent then
				h:Destroy()
				trackHighlights[t] = nil
			end
		end
	end

	-- rare event seen from the lobby window
	if not playing and os.clock() > nextWindowEvent then
		nextWindowEvent = os.clock() + math.random(150, 300)
		local mapF = workspace:FindFirstChild("Map")
		local spot = mapF and mapF:FindFirstChild("WindowEventSpot", true)
		if spot then
			local fig = make("Part", { Anchored = true, CanCollide = false, Size = Vector3.new(1.6, 8, 1), Color = Color3.fromRGB(15, 15, 15), Material = Enum.Material.SmoothPlastic, CFrame = spot.CFrame * CFrame.new(math.random(-30, 30), 4, 0) }, workspace)
			task.delay(4, function()
				TweenService:Create(fig, TweenInfo.new(1.5), { Transparency = 1 }):Play()
				task.wait(1.6)
				fig:Destroy()
			end)
		end
	end
end)

-- initial state
applyAudioSettings()
renderLobby()

-- ===================== v0.8 additions =====================
-- Blood on the screen at low health, the solo "try again / back to lobby" choice, camera lean when
-- running and strafing, slower/faster walk animations while crouching/sprinting, swaying tall grass,
-- and the menu tiles rising in after the title screen.
do
	-- ---------- blood streaks (all built from frames and gradients: no image assets) ----------
	local blood = make("CanvasGroup", { Name = "BloodScreen", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 1, ZIndex = 14, Visible = false }, gui)
	local dark, red = Color3.fromRGB(70, 0, 0), Color3.fromRGB(140, 8, 8)
	local function edge(size, pos, rot)
		local f = make("Frame", { Size = size, Position = pos, BackgroundColor3 = dark, BorderSizePixel = 0 }, blood)
		make("UIGradient", { Rotation = rot, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.55, 0.7), NumberSequenceKeypoint.new(1, 1) }) }, f)
	end
	edge(UDim2.new(1, 0, 0.32, 0), UDim2.new(0, 0, 0, 0), 90)
	edge(UDim2.new(1, 0, 0.3, 0), UDim2.new(0, 0, 0.7, 0), -90)
	edge(UDim2.new(0.25, 0, 1, 0), UDim2.new(0, 0, 0, 0), 0)
	edge(UDim2.new(0.25, 0, 1, 0), UDim2.new(0.75, 0, 0, 0), 180)
	local streaks = {}
	local rnd = Random.new(1987)
	for i = 1, 26 do
		-- drips run down from the top edge, more of them near the corners
		local side = i % 2 == 0 and rnd:NextNumber(0, 0.3) or rnd:NextNumber(0.7, 1)
		if i % 5 == 0 then
			side = rnd:NextNumber(0.3, 0.7)
		end
		local w = rnd:NextInteger(5, 20)
		local h = rnd:NextNumber(0.12, 0.55)
		local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.new(0, w, 0, 0), Position = UDim2.new(side, 0, 0, -4), BackgroundColor3 = red:Lerp(dark, rnd:NextNumber(0, 0.6)), BorderSizePixel = 0 }, blood)
		round(f, UDim.new(1, 0))
		make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 0.9) }) }, f)
		-- a drop at the end of the streak
		local drop = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, w + 4, 0, w + 6), Position = UDim2.new(0.5, 0, 1, -2), BackgroundColor3 = f.BackgroundColor3, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, f)
		round(drop, UDim.new(1, 0))
		streaks[i] = { f = f, h = h, speed = rnd:NextNumber(0.6, 1.4) }
	end
	for _ = 1, 10 do -- splatter blobs in the corners
		local cx = rnd:NextNumber() < 0.5 and rnd:NextNumber(-0.04, 0.12) or rnd:NextNumber(0.88, 1.04)
		local cy = rnd:NextNumber() < 0.5 and rnd:NextNumber(-0.04, 0.15) or rnd:NextNumber(0.85, 1.04)
		local s = rnd:NextInteger(40, 140)
		local b = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, s, 0, s * rnd:NextNumber(0.6, 1)), Position = UDim2.fromScale(cx, cy), Rotation = rnd:NextNumber(0, 180), BackgroundColor3 = dark:Lerp(red, rnd:NextNumber(0, 0.5)), BorderSizePixel = 0 }, blood)
		round(b, UDim.new(1, 0))
		make("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(0.5, 0.15), NumberSequenceKeypoint.new(1, 0.9) }) }, b)
	end
	local level = 0
	RunService.RenderStepped:Connect(function(dt)
		local st = status()
		local want = 0
		if inMatch() and not inEnding then
			local hp = player:GetAttribute("Health") or 100
			if st == "downed" then
				want = 1
			elseif st == "active" or st == "holding" then
				want = math.clamp((55 - hp) / 45, 0, 1)
			end
		end
		level += (want - level) * math.min(1, dt * 2.5)
		blood.Visible = level > 0.01
		if blood.Visible then
			local beat = level > 0.55 and (math.sin(os.clock() * 7.5) * 0.5 + 0.5) * 0.18 or 0
			blood.GroupTransparency = math.clamp(1 - level * 0.92 + beat, 0, 1)
			for _, s in ipairs(streaks) do
				local target = s.h * (0.35 + 0.65 * level)
				local cur = s.f.Size.Y.Scale
				s.f.Size = UDim2.new(0, s.f.Size.X.Offset, cur + (target - cur) * math.min(1, dt * 0.6 * s.speed), 0)
			end
		end
	end)

	-- ---------- solo death: try again or go back to the lobby ----------
	local soloScreen = make("Frame", { Name = "SoloDown", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Visible = false, ZIndex = 40, Active = true }, gui)
	local soloTitle = label(soloScreen, { Size = UDim2.new(0, 800, 0, 110), Position = UDim2.new(0.5, -400, 0.3, 0), Text = "YOU DIDN'T MAKE IT", Font = TITLE, TextColor3 = Color3.fromRGB(200, 20, 20), TextTransparency = 1, ZIndex = 41, MaxSize = 90 })
	local soloSub = label(soloScreen, { Size = UDim2.new(0, 700, 0, 30), Position = UDim2.new(0.5, -350, 0.3, 112), Text = "Nobody is coming for you. The forest keeps what it takes.  ·  Никто не придёт.", Font = FONT, TextColor3 = BONE, TextTransparency = 1, ZIndex = 41, MaxSize = 18 })
	local soloBtns = make("Frame", { Size = UDim2.new(0, 520, 0, 60), Position = UDim2.new(0.5, -260, 0.3, 170), BackgroundTransparency = 1, ZIndex = 41 }, soloScreen)
	local function soloChoice(kind)
		soloScreen.Visible = false
		R.Request:FireServer(kind)
	end
	button(soloBtns, { Size = UDim2.new(0.5, -8, 1, 0), Text = "TRY AGAIN", Font = TITLE, BackgroundColor3 = Color3.fromRGB(130, 20, 16), ZIndex = 42, MaxSize = 30 }, function()
		soloChoice("soloRetry")
	end)
	button(soloBtns, { Size = UDim2.new(0.5, -8, 1, 0), Position = UDim2.new(0.5, 8, 0, 0), Text = "BACK TO LOBBY", Font = TITLE, BackgroundColor3 = Color3.fromRGB(40, 40, 44), ZIndex = 42, MaxSize = 30 }, function()
		soloChoice("soloLobby")
	end)
	R.Fx.OnClientEvent:Connect(function(kind)
		if kind ~= "soloDown" then
			return
		end
		task.delay(1.5, function()
			if status() ~= "downed" then
				return
			end
			soloScreen.Visible = true
			soloScreen.BackgroundTransparency = 1
			soloTitle.TextTransparency, soloSub.TextTransparency = 1, 1
			TweenService:Create(soloScreen, TweenInfo.new(1.2), { BackgroundTransparency = 0.35 }):Play()
			TweenService:Create(soloTitle, TweenInfo.new(1.4), { TextTransparency = 0 }):Play()
			TweenService:Create(soloSub, TweenInfo.new(2), { TextTransparency = 0.1 }):Play()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
	end)
	player:GetAttributeChangedSignal("Status"):Connect(function()
		if status() ~= "downed" then
			soloScreen.Visible = false
		end
	end)
	RunService.RenderStepped:Connect(function()
		if soloScreen.Visible then -- keep the mouse free for the buttons
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end
	end)

	-- ---------- camera lean: tilt into strafes, a small sway while running ----------
	-- (IIFE: keeps `roll` out of the main chunk's 200-local register budget)
	;(function()
	local roll = 0
	RunService:BindToRenderStep("BB_CamLean", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local character = player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local want = 0
		if inMatch() and hum and root and settings.headBob ~= false then
			local v = root.AssemblyLinearVelocity
			local side = camera.CFrame.RightVector:Dot(v)
			want = -math.clamp(side / 16, -1, 1) * math.rad(2.2)
			local flat = (v * Vector3.new(1, 0, 1)).Magnitude
			if flat > Config.WalkSpeed + 2 then
				want += math.sin(os.clock() * 6) * math.rad(0.9)
			end
		end
		roll += (want - roll) * math.min(1, dt * 8)
		if math.abs(roll) > 0.0005 then
			camera.CFrame = camera.CFrame * CFrame.Angles(0, 0, roll)
		end
	end)
	end)()

	-- ---------- animation speed follows the pose (sneaky crouch walk, faster sprint) ----------
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, pl in ipairs(Players:GetPlayers()) do
				local hum = pl.Character and pl.Character:FindFirstChildOfClass("Humanoid")
				local animator = hum and hum:FindFirstChildOfClass("Animator")
				if animator then
					local pose = pl:GetAttribute("Pose")
					local sp = pose == "crouch" and 0.55 or (pose == "sprint" and 1.25 or (pose == "downed" and 0.3 or 1))
					for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
						local n = string.lower(tr.Name)
						if (n:find("walk") or n:find("run")) and math.abs(tr.Speed - sp) > 0.05 then
							tr:AdjustSpeed(sp)
						end
					end
				end
			end
		end
	end)

	-- ---------- tall grass sways in the wind and bends away from players ----------
	-- (IIFE: keeps clumps/near/acc out of the main chunk's register budget)
	;(function()
	local clumps = {}   -- model -> base pivot
	local near = {}
	task.spawn(function()
		while true do
			task.wait(1)
			local mapF = workspace:FindFirstChild("Map")
			local grass = mapF and mapF:FindFirstChild("TallGrass")
			local focus = camera.CFrame.Position
			table.clear(near)
			if grass and inMatch() then
				for _, c in ipairs(grass:GetChildren()) do
					if c:IsA("Model") then
						local base = clumps[c]
						if not base then
							base = c:GetPivot()
							clumps[c] = base
						end
						if (base.Position - focus).Magnitude < 55 then
							table.insert(near, c)
						end
					end
				end
			end
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.05 or #near == 0 then
			return
		end
		acc = 0
		local t = os.clock()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local wind = workspace.GlobalWind
		local wdir = wind.Magnitude > 0.1 and wind.Unit or Vector3.new(1, 0, 0)
		for _, c in ipairs(near) do
			local base = clumps[c]
			if base and c.Parent then
				local ph = c:GetAttribute("Sway") or 0
				local gust = math.sin(t * 1.7 + ph) * 0.07 + math.sin(t * 0.6 + ph * 0.5) * 0.04
				local push = wdir * gust
				if root then
					local d = Vector3.new(base.Position.X - root.Position.X, 0, base.Position.Z - root.Position.Z)
					local m = d.Magnitude
					if m < 3.5 and m > 0.01 then
						push += d.Unit * (1 - m / 3.5) * 0.45
					end
				end
				-- tilt around the root: lean the clump towards push (small angles)
				c:PivotTo(base * CFrame.Angles(push.Z, 0, -push.X))
			end
		end
	end)
	end)()

	-- ---------- menu tiles rise in once the title screen is gone ----------
	-- (IIFE: riseTiles leaves the main chunk's register budget entirely)
	;(function()
	local function riseTiles()
		local tiles = lobbyUI:FindFirstChild("MainMenu") and lobbyUI.MainMenu:FindFirstChild("Tiles")
		if not tiles then
			return
		end
		local home = tiles.Position
		tiles.Position = home + UDim2.new(0, 0, 0, 200)
		TweenService:Create(tiles, TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = home }):Play()
	end
	if player:GetAttribute("IntroDone") then
		riseTiles()
	else
		player:GetAttributeChangedSignal("IntroDone"):Connect(riseTiles)
	end
	end)()
end

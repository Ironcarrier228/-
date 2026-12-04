-- Black Pine v0.9.4: the title flow. Lives in StarterPlayerScripts (v0.9.4.1: it
-- used to sit in ReplicatedFirst, which never ran in some Studio sessions — the
-- disclaimer, title and loading screen were simply skipped). Stages:
--   1) a horror-content WARNING ("это хоррор-игра") with an acknowledge button,
--   2) then the title with a LOADING bar,
--   3) then a PLAY button; clicking it fades out and sets LocalPlayer "IntroDone",
--      which lets the server drop the team into the match-start cutscene.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

-- v0.9.8: the title tips are localized (RU default). The decorative fonts
-- (Creepster/SpecialElite/Special Elite) carry Latin glyphs only, so any RU
-- text uses the SourceSans family — see Theme.luau's font policy.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locales = require(Shared:WaitForChild("Locales"))

local player = Players.LocalPlayer
while not player do
	task.wait(0.05)
	player = Players.LocalPlayer
end
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local gui = Instance.new("ScreenGui")
gui.Name = "TitleScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 100
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local bg = Instance.new("Frame")
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.new(0, 0, 0)
bg.BorderSizePixel = 0
bg.Parent = gui

-- a faint red haze behind the title
local haze = Instance.new("Frame")
haze.AnchorPoint = Vector2.new(0.5, 0.5)
haze.Position = UDim2.fromScale(0.5, 0.42)
haze.Size = UDim2.fromScale(0.9, 0.5)
haze.BackgroundColor3 = Color3.fromRGB(90, 0, 0)
haze.BorderSizePixel = 0
haze.BackgroundTransparency = 1
haze.Parent = bg
local hg = Instance.new("UIGradient")
hg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 1) })
hg.Parent = haze

local function text(props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.TextScaled = true
	l.TextTransparency = 1
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = bg
	return l
end

local top = text({ Text = "PROJECT MIRROR  ·  1987", Font = Enum.Font.SpecialElite, TextColor3 = Color3.fromRGB(150, 140, 130), Position = UDim2.fromScale(0.5, 0.25), Size = UDim2.fromScale(0.5, 0.035) })
local title = text({ Text = "BLACK PINE", Font = Enum.Font.Creepster, TextColor3 = Color3.fromRGB(196, 16, 16), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromScale(0.8, 0.22) })
local ts = Instance.new("UIStroke")
ts.Color = Color3.fromRGB(40, 0, 0)
ts.Thickness = 3
ts.Transparency = 1
ts.Parent = title
local sub = text({ Text = "THE FOREST REMEMBERS", Font = Enum.Font.Creepster, TextColor3 = Color3.fromRGB(150, 20, 20), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromScale(0.5, 0.06) })
local loadText = text({ Text = "ЗАГРУЗКА ЛЕСА… 0%", Font = Enum.Font.SourceSans, TextColor3 = Color3.fromRGB(120, 120, 120), Position = UDim2.fromScale(0.5, 0.68), Size = UDim2.fromScale(0.4, 0.03) })
local tip = text({ Text = "", Font = Enum.Font.SpecialElite, TextColor3 = Color3.fromRGB(110, 110, 110), Position = UDim2.fromScale(0.5, 0.93), Size = UDim2.fromScale(0.6, 0.025) })
-- v0.9.8: tips come from Locales (RU default); the profile's Lang attribute may
-- not have arrived yet at title-build time — the default covers that case
local tipLang = player:GetAttribute("Lang") == "en" and "en" or "ru"
local tips = {}
for i = 1, 4 do
	tips[i] = Locales.get(tipLang, "title.tip" .. i)
end
tip.Text = tips[math.random(1, #tips)]
tip.Font = tipLang == "en" and Enum.Font.SpecialElite or Enum.Font.SourceSans

-- loading bar
local barBg = Instance.new("Frame")
barBg.AnchorPoint = Vector2.new(0.5, 0.5)
barBg.Position = UDim2.fromScale(0.5, 0.74)
barBg.Size = UDim2.fromScale(0.36, 0.012)
barBg.BackgroundColor3 = Color3.fromRGB(30, 26, 24)
barBg.BorderSizePixel = 0
barBg.BackgroundTransparency = 1
barBg.Parent = bg
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(150, 20, 16)
barFill.BorderSizePixel = 0
barFill.Parent = barBg
local barCorner = Instance.new("UICorner")
barCorner.CornerRadius = UDim.new(0.5, 0)
barCorner.Parent = barBg

-- ===================== buttons =====================
local function button(labelText, posY, onPick)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.fromScale(0.5, posY)
	b.Size = UDim2.fromScale(0.34, 0.055)
	b.BackgroundColor3 = Color3.fromRGB(58, 12, 10)
	b.BorderSizePixel = 0
	b.Text = labelText
	b.Font = Enum.Font.SourceSansBold -- RU-safe (buttons read "ИГРАТЬ" / "ПОНЯТНО — Я ГОТОВ")
	b.TextColor3 = Color3.fromRGB(226, 214, 190)
	b.TextScaled = true
	b.AutoButtonColor = false
	b.Parent = bg
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = b
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(120, 24, 20)
	s.Thickness = 2
	s.Parent = b
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromRGB(96, 20, 16) }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.15), { BackgroundColor3 = Color3.fromRGB(58, 12, 10) }):Play()
	end)
	b.Activated:Connect(onPick)
	return b
end

-- ===================== stage 1: the warning =====================
local warn = Instance.new("Frame")
warn.Size = UDim2.fromScale(1, 1)
warn.BackgroundColor3 = Color3.fromRGB(8, 4, 4)
warn.BorderSizePixel = 0
warn.Parent = bg
-- v0.9.7: no DisplayOrder here — warn is a CHILD of bg, and children draw above their
-- parent regardless; later siblings (the labels) already stack on top. Assigning the
-- property was a no-op that some Studio builds reject outright.

local warnStripe = Instance.new("Frame")
warnStripe.AnchorPoint = Vector2.new(0.5, 0.5)
warnStripe.Position = UDim2.fromScale(0.5, 0.3)
warnStripe.Size = UDim2.fromScale(0.62, 0.004)
warnStripe.BackgroundColor3 = Color3.fromRGB(150, 20, 16)
warnStripe.BorderSizePixel = 0
warnStripe.Parent = warn

-- v0.9.8: "ВНИМАНИЕ" in Creepster rendered as tofu (Latin-only glyphs) — the
-- warning is functional text, so it gets the RU-safe SourceSans family
local warnTitle = text({ Text = "ВНИМАНИЕ", Font = Enum.Font.SourceSansBold, TextColor3 = Color3.fromRGB(196, 16, 16), Position = UDim2.fromScale(0.5, 0.2), Size = UDim2.fromScale(0.6, 0.1) })
warnTitle.TextTransparency = 0
warnTitle.Parent = warn
local warnBody = text({
	Text = "ЭТО ХОРРОР-ИГРА.\nТемнота, тишина перед бурей, скримеры, громкие звуки и психологическое давление.\nНе рекомендуется детям и впечатлительным.\n\nTHIS IS A HORROR GAME: darkness, jumpscares, loud sounds and\npsychological pressure. Player discretion advised.",
	Font = Enum.Font.SourceSans, -- v0.9.8: RU-safe (the body is mixed RU/EN)
	TextColor3 = Color3.fromRGB(190, 180, 170),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(0.72, 0.3),
})
warnBody.TextTransparency = 0
warnBody.Parent = warn

local warnBtn = button("ПОНЯТНО — Я ГОТОВ", 0.72, function() end)
warnBtn.Parent = warn

-- ===================== stage 2: loading, then PLAY =====================
local playBtn = button("ИГРАТЬ", 0.82, function() end)
playBtn.Visible = false

local function tween(o, t, props)
	local tw = TweenService:Create(o, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

local stage = "warn"
local loadDone = false

local function startLoading()
	if stage ~= "warn" then
		return
	end
	stage = "loading"
	tween(warn, 0.6, { BackgroundTransparency = 1 })
	tween(warnStripe, 0.6, { BackgroundTransparency = 1 })
	tween(warnTitle, 0.5, { TextTransparency = 1 })
	tween(warnBody, 0.5, { TextTransparency = 1 })
	tween(warnBtn, 0.4, { BackgroundTransparency = 1 })
	task.delay(0.7, function()
		warn:Destroy()
	end)
	tween(top, 0.8, { TextTransparency = 0 })
	tween(title, 0.9, { TextTransparency = 0 })
	tween(ts, 0.9, { Transparency = 0.25 })
	tween(sub, 0.9, { TextTransparency = 0 })
	tween(haze, 1.2, { BackgroundTransparency = 0.55 })
	tween(loadText, 0.6, { TextTransparency = 0 })
	tween(barBg, 0.6, { BackgroundTransparency = 0 })
	tween(tip, 1.2, { TextTransparency = 0 })
	task.spawn(function()
		for i = 1, 28 do
			task.wait(0.1)
			local pct = math.floor((i / 28) * 100)
			barFill.Size = UDim2.fromScale(i / 28, 1)
			loadText.Text = "ЗАГРУЗКА ЛЕСА… " .. pct .. "%"
		end
		loadDone = true
		loadText.Text = "ЛЕС ГОТОВ"
		playBtn.Visible = true
		playBtn.BackgroundTransparency = 0
	end)
end

local function startGame()
	if stage ~= "loading" or not loadDone then
		return
	end
	stage = "done"
	local cover = Instance.new("Frame")
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Color3.new(0, 0, 0)
	cover.BorderSizePixel = 0
	cover.BackgroundTransparency = 1
	-- v0.9.7: cover is created last under bg, so it already draws on top — no DisplayOrder.
	cover.Parent = bg
	tween(cover, 1.0, { BackgroundTransparency = 0 })
	task.delay(1.1, function()
		player:SetAttribute("IntroDone", true)
	end)
	task.delay(1.6, function()
		gui:Destroy()
	end)
end

warnBtn.Activated:Connect(startLoading)
playBtn.Activated:Connect(startGame)
UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then
		return
	end
	if stage == "warn" and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		startLoading()
	elseif stage == "loading" and loadDone and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space) then
		startGame()
	end
end)

gui.Parent = player:WaitForChild("PlayerGui")
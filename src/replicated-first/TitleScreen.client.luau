-- Black Pine v0.8: the title screen. Runs from ReplicatedFirst, so it shows before anything else
-- loads: black screen, a big red title, "PRESS ANY KEY TO CONTINUE". It waits for the game to
-- load, then for a key / click / tap, then fades out. Sets LocalPlayer attribute "IntroDone".
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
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
local press = text({ Text = "PRESS ANY KEY TO CONTINUE", Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(200, 200, 200), Position = UDim2.fromScale(0.5, 0.8), Size = UDim2.fromScale(0.4, 0.03) })
local loading = text({ Text = "LOADING THE FOREST…", Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(120, 120, 120), Position = UDim2.fromScale(0.5, 0.8), Size = UDim2.fromScale(0.3, 0.025) })
local tip = text({ Text = "", Font = Enum.Font.SpecialElite, TextColor3 = Color3.fromRGB(110, 110, 110), Position = UDim2.fromScale(0.5, 0.93), Size = UDim2.fromScale(0.6, 0.025) })
local tips = {
	"If the radio speaks with a friend's voice, ask where they are.",
	"Stay on the lit trails. The forest learns from your mistakes.",
	"Count your team. Then count again.",
	"A battery lasts longer than you think. A night lasts longer than that.",
}
tip.Text = tips[math.random(1, #tips)]

gui.Parent = player:WaitForChild("PlayerGui")

local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

-- fade in: small text, then the title slams in, then the haze
task.wait(0.4)
tween(top, 1.2, { TextTransparency = 0.1 })
task.wait(0.7)
title.Size = UDim2.fromScale(0.95, 0.27)
tween(title, 0.9, { TextTransparency = 0, Size = UDim2.fromScale(0.8, 0.22) }, Enum.EasingStyle.Back)
tween(ts, 0.9, { Transparency = 0.2 })
tween(haze, 2, { BackgroundTransparency = 0.2 })
task.wait(0.6)
tween(sub, 1.2, { TextTransparency = 0.05 })
tween(tip, 1.5, { TextTransparency = 0.2 })
tween(loading, 0.8, { TextTransparency = 0.2 })

-- flicker the title now and then, like a dying bulb
local alive = true
task.spawn(function()
	while alive do
		task.wait(math.random(15, 45) / 10)
		for _ = 1, math.random(1, 3) do
			if not alive then
				break
			end
			title.TextTransparency = 0.6
			title.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.01, 0.4)
			task.wait(0.05)
			title.TextTransparency = 0
			title.Position = UDim2.fromScale(0.5, 0.4)
			task.wait(0.08)
		end
	end
end)

if not game:IsLoaded() then
	game.Loaded:Wait()
end
task.wait(0.5)
tween(loading, 0.3, { TextTransparency = 1 })

-- "PRESS ANY KEY" pulses until something is pressed
local pulse = true
task.spawn(function()
	while pulse do
		tween(press, 0.9, { TextTransparency = 0.05 }, Enum.EasingStyle.Sine)
		task.wait(0.95)
		if not pulse then
			break
		end
		tween(press, 0.9, { TextTransparency = 0.7 }, Enum.EasingStyle.Sine)
		task.wait(0.95)
	end
end)

local pressed = false
local conn = UserInputService.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if t == Enum.UserInputType.Keyboard or t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Gamepad1 then
		pressed = true
	end
end)
while not pressed do
	RunService.RenderStepped:Wait()
end
conn:Disconnect()
pulse = false
alive = false

-- fade out: the title rises and burns away, then the black lifts
tween(press, 0.3, { TextTransparency = 1 })
tween(tip, 0.3, { TextTransparency = 1 })
tween(top, 0.6, { TextTransparency = 1 })
tween(sub, 0.6, { TextTransparency = 1 })
tween(title, 1, { TextTransparency = 1, Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.9, 0.25) })
tween(ts, 1, { Transparency = 1 })
tween(haze, 1, { BackgroundTransparency = 1 })
task.wait(0.8)
player:SetAttribute("IntroDone", true)
tween(bg, 1.2, { BackgroundTransparency = 1 })
task.wait(1.3)
gui:Destroy()

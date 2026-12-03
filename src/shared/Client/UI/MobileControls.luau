--[[
	MobileControls.luau
	Мобильное управление: джойстик (виртуальный стик слева), кнопки действий справа.
	Крупные зоны нажатия для больших пальцев; всё отключается, если устройство не
	мобильное (и можно включить вручную в настройках).

	Кнопки: бег (hold), присед (toggle), фонарь, аптечка, Shift Lock (тап),
	сигналы (колесо), взаимодействие — через стандартный ProximityPrompt.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local InputManager = require(Shared:WaitForChild("Client"):WaitForChild("Input"):WaitForChild("InputManager"))
local Widgets = require(script.Parent.Widgets)
local Signals = require(Shared:WaitForChild("Signals"))
local Classes = require(Shared:WaitForChild("Classes"))

local MobileControls = {}

local gui = nil
local player = Players.LocalPlayer

local THEME = Widgets.THEME

local root = nil

local function isTouchDevice()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- ===== Джойстик =====
local function createJoystick(parent)
	local base = Widgets.make("TextButton", {
		Name = "Joystick",
		Size = UDim2.fromOffset(140, 140),
		Position = UDim2.new(0, 40, 1, -180),
		AnchorPoint = Vector2.new(0, 1),
		BackgroundColor3 = THEME.Bg,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
	}, parent)
	Widgets.round(base, 70)
	Widgets.border(base, THEME.Border, 1)

	local knob = Widgets.make("Frame", {
		Size = UDim2.fromOffset(64, 64),
		Position = UDim2.new(0.5, -32, 0.5, -32),
		BackgroundColor3 = THEME.BgLight,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
	}, base)
	Widgets.round(knob, 32)

	local activeTouch = nil
	local basePos = nil

	base.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			activeTouch = input
			basePos = Vector2.new(base.AbsolutePosition.X + base.AbsoluteSize.X / 2, base.AbsolutePosition.Y + base.AbsoluteSize.Y / 2)
			knob.Position = UDim2.new(0.5, -32, 0.5, -32)
		end
	end)

	local moveConn = nil
	local endConn = nil

	local function handleMove(pos)
		local offset = Vector2.new(pos.X - basePos.X, pos.Y - basePos.Y)
		local radius = 70
		if offset.Magnitude > radius then
			offset = offset.Unit * radius
		end
		knob.Position = UDim2.new(0.5, -32 + offset.X, 0.5, -32 + offset.Y)
		-- передаём направление в контроллер персонажа
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum and offset.Magnitude > 8 then
			local cam = workspace.CurrentCamera
			if cam then
				local look = cam.CFrame.LookVector
				local right = cam.CFrame.RightVector
				local flatLook = Vector3.new(look.X, 0, look.Z).Unit
				local flatRight = Vector3.new(right.X, 0, right.Z).Unit
				local dir = flatLook * (-offset.Y / radius) + flatRight * (offset.X / radius)
				if dir.Magnitude > 1 then
					dir = dir.Unit
				end
				hum:Move(dir, true)
			end
		end
	end

	local function stop()
		activeTouch = nil
		knob.Position = UDim2.new(0.5, -32, 0.5, -32)
		if moveConn then
			moveConn:Disconnect()
			moveConn = nil
		end
		if endConn then
			endConn:Disconnect()
			endConn = nil
		end
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:Move(Vector3.new(), false)
		end
	end

	base.InputChanged:Connect(function(input)
		if activeTouch and input == activeTouch then
			handleMove(input.Position)
		end
	end)
	base.InputEnded:Connect(function(input)
		if input == activeTouch then
			stop()
		end
	end)
end

-- ===== Кнопки =====
local function makeButton(parent, text, size, offset, color, onPress, holdType)
	local btn = Widgets.make("TextButton", {
		Size = size,
		AnchorPoint = Vector2.new(1, 1),
		Position = offset,
		BackgroundColor3 = color or THEME.BgLight,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Text = text,
		Font = Enum.Font.GothamMedium,
		TextColor3 = THEME.Text,
		TextScaled = true,
		AutoButtonColor = true,
	}, parent)
	Widgets.round(btn, math.min(size.X.Scale * size.Y.Scale, 0.5) * 1000 > 20 and 18 or 14)
	Widgets.border(btn, THEME.Border, 1)

	if holdType == "press" then
		btn.MouseButton1Down:Connect(onPress)
	elseif holdType == "hold" then
		btn.MouseButton1Down:Connect(function()
			onPress(true)
		end)
		btn.MouseButton1Up:Connect(function()
			onPress(false)
		end)
	else
		btn.MouseButton1Click:Connect(onPress)
	end
	return btn
end

function MobileControls.Init(parentGui)
	gui = parentGui
	root = Widgets.make("ScreenGui", {
		Name = "MobileControls",
		ResetOnSpawn = false,
		DisplayOrder = 10,
	}, gui)

	-- джойстик
	createJoystick(root)

	-- кнопки действий (справа)
	makeButton(root, "БЕГ", UDim2.fromOffset(84, 84),
		UDim2.new(1, -30, 1, -200), THEME.BgLight, function(on)
			InputManager.SetSprint(on)
		end, "hold")

	makeButton(root, "ПРИСЕД", UDim2.fromOffset(70, 70),
		UDim2.new(1, -130, 1, -110), THEME.BgLight, function()
			InputManager.ToggleCrouch()
		end)

	makeButton(root, "ФОНАРЬ", UDim2.fromOffset(70, 70),
		UDim2.new(1, -30, 1, -300), THEME.BgLight, function()
			ClientState.Fire("FlashlightToggle", not ClientState.battery.active)
		end)

	makeButton(root, "АПТЕЧКА", UDim2.fromOffset(70, 70),
		UDim2.new(1, -130, 1, -200), THEME.BgLight, function()
			ClientState.Fire("UseMedkit")
		end)

	makeButton(root, "ЗАМКА КАМЕРЫ", UDim2.fromOffset(70, 70),
		UDim2.new(1, -30, 1, -390), THEME.BgLight, function()
			InputManager.ToggleShiftLock()
		end)

	-- способность класса (подпись обновляется при смене профиля)
	local abilityBtn = makeButton(root, "СПОСОБНОСТЬ", UDim2.fromOffset(84, 84),
		UDim2.new(1, -224, 1, -110), THEME.BgLight, function()
			local profile = ClientState.profile or {}
			local classId = profile.equippedClass
			if classId then
				local classDef = Classes.Get(classId)
				if classDef.ability then
					ClientState.Fire("ActivateAbility", classDef.ability.id)
				end
			end
		end)
	ClientState.events.ProfileUpdated:Connect(function()
		local profile = ClientState.profile or {}
		local classId = profile.equippedClass
		local name = ""
		if classId then
			local classDef = Classes.Get(classId)
			if classDef.ability then
				name = classDef.ability.name
			end
		end
		abilityBtn.Text = name ~= "" and name or "СПОСОБНОСТЬ"
		abilityBtn.Visible = name ~= ""
	end)

	-- колесо сигналов
	local signalWheel = MobileControls.BuildSignalWheel(root)
	makeButton(root, "СИГНАЛЫ", UDim2.fromOffset(70, 70),
		UDim2.new(1, -130, 1, -300), THEME.BgLight, function()
			MobileControls.ShowSignalWheel(signalWheel)
		end)

	-- показывать только на тач-устройствах (или в режиме предпросмотра)
	root.Enabled = isTouchDevice()
	UserInputService.TouchEnabledChanged:Connect(function()
		root.Enabled = isTouchDevice() or false
	end)
end

-- Колесо быстрых сигналов (голос без микрофона)
function MobileControls.BuildSignalWheel(parent)
	local wheel = Widgets.make("Frame", {
		Name = "SignalWheel",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -140),
		Size = UDim2.fromOffset(220, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
	}, parent)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 6),
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, wheel)

	local order = 0
	for _, sig in ipairs(Signals.List) do
		order += 1
		local btn = Widgets.button(wheel, sig.text, {
			Size = UDim2.new(1, 0, 0, 40),
			Height = 40,
			Color = THEME.Bg,
			LayoutOrder = order,
		})
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("SendSignal", sig.id)
			wheel.Visible = false
		end)
	end
	return wheel
end

function MobileControls.ShowSignalWheel(wheel)
	if not wheel then
		return
	end
	wheel.Visible = not wheel.Visible
end

return MobileControls
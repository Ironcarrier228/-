--[[
	UIManager.luau
	Стек окон, Escape-закрытие, тосты, блокировка игрового ввода на время меню.
	Правила из ТЗ: каждое меню закрывается крестиком, Escape и (на мобильных)
	тапом по крестику/фоновой области; после закрытия управление возвращается.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))

local UIManager = {}

local gui = nil
local stack = {} -- стек открытых окон {window,...}
local toastFeed = nil
local onInputBlocked = nil -- callback(bool) — блокировка игрового ввода

function UIManager.Init(parentGui, inputBlocker)
	gui = parentGui
	onInputBlocked = inputBlocker

	-- корневой контейнер тостов (справа под квест-трекером)
	toastFeed = Instance.new("Frame")
	toastFeed.Name = "ToastFeed"
	toastFeed.AnchorPoint = Vector2.new(1, 0)
	toastFeed.Position = UDim2.new(1, -16, 0, 210)
	toastFeed.Size = UDim2.new(0, 320, 1, -260)
	toastFeed.BackgroundTransparency = 1
	toastFeed.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = toastFeed

	-- Escape (ПК) / кнопка View (геймпад): закрыть верхнее окно
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		local isEscape = input.KeyCode == Enum.KeyCode.Escape
		local isGamepadView = input.UserInputType == Enum.UserInputType.Gamepad1
			and (input.KeyCode == Enum.KeyCode.ButtonSelect or input.KeyCode == Enum.KeyCode.Back)
		if (isEscape or isGamepadView) and not gameProcessed then
			if #stack > 0 then
				UIManager.CloseTop()
			end
		end
	end)

	-- клик мимо окна (на мобильных) — закрыть
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			-- фоновое закрытие только для окон с prop closeOnBackground
			for _, window in ipairs(stack) do
				if window.closeOnBackground then
					local pos = input.Position
					local f = window.frame
					local inside = pos.X >= f.AbsolutePosition.X and pos.X <= f.AbsolutePosition.X + f.AbsoluteSize.X
						and pos.Y >= f.AbsolutePosition.Y and pos.Y <= f.AbsolutePosition.Y + f.AbsoluteSize.Y
					if not inside then
						UIManager.CloseTop()
					end
				end
			end
		end
	end)

	ClientState.events.Toast:Connect(function(text, kind, duration)
		UIManager.Toast(text, kind, duration)
	end)
end

-- Зарегистрировать окно в менеджере (кнопка X вызывает CloseWindow).
function UIManager.Register(window, opts)
	opts = opts or {}
	window.closeOnBackground = opts.closeOnBackground
	window.api.Hide = function()
		window.frame.Visible = false
		for i, w in ipairs(stack) do
			if w == window then
				table.remove(stack, i)
				break
			end
		end
		if #stack == 0 and onInputBlocked then
			onInputBlocked(false)
		end
		if opts.onClose then
			opts.onClose()
		end
	end
	window.api.Show = function()
		if window.frame.Visible then
			return
		end
		window.frame.Visible = true
		table.insert(stack, window)
		if onInputBlocked then
			onInputBlocked(true)
		end
	end
	return window
end

function UIManager.IsOpen()
	return #stack > 0
end

function UIManager.CloseTop()
	local top = stack[#stack]
	if top then
		top.api.Hide()
	end
end

function UIManager.CloseAll()
	while #stack > 0 do
		stack[#stack].api.Hide()
	end
end

-- Тосты (уведомления)
local KIND_COLORS = {
	info = Color3.fromRGB(210, 210, 200),
	success = Color3.fromRGB(140, 200, 120),
	error = Color3.fromRGB(220, 100, 90),
	warn = Color3.fromRGB(226, 180, 90),
	lore = Color3.fromRGB(170, 160, 210),
	danger = Color3.fromRGB(230, 90, 80),
}

local toastCounter = 0

function UIManager.Toast(text, kind, duration)
	if not toastFeed then
		return
	end
	toastCounter += 1
	local color = KIND_COLORS[kind] or KIND_COLORS.info

	local frame = Instance.new("Frame")
	frame.Name = "Toast"
	frame.Size = UDim2.new(1, 0, 0, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.BackgroundColor3 = Color3.fromRGB(26, 28, 32)
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.LayoutOrder = toastCounter
	frame.Parent = toastFeed

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 1.4
	stroke.Transparency = 0.35
	stroke.Parent = frame

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 7)
	pad.PaddingBottom = UDim.new(0, 7)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = frame

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Gotham
	label.TextScaled = false
	label.TextSize = 14
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextColor3 = color
	label.Text = text
	label.Parent = frame

	task.delay(duration or 4, function()
		if frame and frame.Parent then
			frame:Destroy()
		end
	end)
end

return UIManager
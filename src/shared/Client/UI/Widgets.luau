--[[
	Widgets.luau
	Фабрика UI-элементов: фреймы, кнопки, переключатели, слайдеры, окна.
	Всё создаётся кодом — никаких ассетов и Toolbox-моделей.
	Читаемость: крупные зоны нажатия (мобильные), адаптивные размеры через Scale.
]]

local UserInputService = game:GetService("UserInputService")

local Widgets = {}

local THEME = {
	Bg = Color3.fromRGB(24, 26, 30),
	BgLight = Color3.fromRGB(34, 37, 43),
	Panel = Color3.fromRGB(30, 33, 39),
	Text = Color3.fromRGB(226, 224, 214),
	TextDim = Color3.fromRGB(150, 150, 145),
	Accent = Color3.fromRGB(122, 168, 96),
	Danger = Color3.fromRGB(200, 80, 70),
	Warn = Color3.fromRGB(214, 168, 84),
	Border = Color3.fromRGB(58, 62, 70),
}

Widgets.THEME = THEME

function Widgets.make(className, props, parent)
	local inst = Instance.new(className)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Widgets.round(frame, px)
	Widgets.make("UICorner", { CornerRadius = UDim.new(0, px or 8) }, frame)
	return frame
end

function Widgets.border(frame, color, thickness)
	Widgets.make("UIStroke", {
		Color = color or THEME.Border,
		Thickness = thickness or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, frame)
	return frame
end

function Widgets.padding(frame, px)
	Widgets.make("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	}, frame)
	return frame
end

function Widgets.label(parent, text, props)
	props = props or {}
	local lbl = Widgets.make("TextLabel", {
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.new(1, 0, 0, 22),
		Font = props.Font or Enum.Font.Gotham,
		TextScaled = props.TextScaled ~= false,
		Text = text,
		TextColor3 = props.Color or THEME.Text,
		TextXAlignment = props.XAlignment or Enum.TextXAlignment.Left,
		TextYAlignment = props.YAlignment or Enum.TextYAlignment.Center,
		TextWrapped = props.Wrapped ~= false,
		LayoutOrder = props.LayoutOrder,
	}, parent)
	if props.Size == nil then
		lbl.Size = UDim2.new(1, 0, 0, 22)
	end
	return lbl
end

function Widgets.button(parent, text, props)
	props = props or {}
	local btn = Widgets.make("TextButton", {
		Size = props.Size or UDim2.new(1, 0, 0, props.Height or 40),
		BackgroundColor3 = props.Color or THEME.BgLight,
		BackgroundTransparency = props.Transparency or 0,
		Font = Enum.Font.GothamMedium,
		TextScaled = true,
		TextColor3 = props.TextColor or THEME.Text,
		Text = text,
		AutoButtonColor = true,
		LayoutOrder = props.LayoutOrder,
	}, parent)
	Widgets.round(btn, props.Radius or 6)
	if props.Border ~= false then
		Widgets.border(btn, props.BorderColor or THEME.Border)
	end
	btn.MouseButton1Click:Connect(props.OnClick or function() end)
	return btn
end

-- Тумблер (вкл/выкл) с подписью.
function Widgets.toggle(parent, text, initialValue, OnChanged)
	local holder = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		LayoutOrder = 0,
	}, parent)
	Widgets.label(holder, text, { Size = UDim2.new(0.7, 0, 1, 0) })
	local track = Widgets.make("TextButton", {
		Size = UDim2.new(0, 56, 0, 28),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		BackgroundColor3 = initialValue and THEME.Accent or THEME.BgLight,
		Text = "",
		AutoButtonColor = false,
	}, holder)
	Widgets.round(track, 14)
	local knob = Widgets.make("Frame", {
		Size = UDim2.new(0, 22, 0, 22),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = initialValue and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		BackgroundColor3 = Color3.fromRGB(235, 235, 230),
	}, track)
	Widgets.round(knob, 11)

	local state = initialValue and true or false
	track.MouseButton1Click:Connect(function()
		state = not state
		track.BackgroundColor3 = state and THEME.Accent or THEME.BgLight
		knob.Position = state and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		if OnChanged then
			OnChanged(state)
		end
	end)
	return {
		Set = function(_, value)
			state = value and true or false
			track.BackgroundColor3 = state and THEME.Accent or THEME.BgLight
			knob.Position = state and UDim2.new(1, -25, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		end,
		Get = function()
			return state
		end,
	}
end

-- Слайдер с перетаскиванием (мышь/тап) и числовым значением.
function Widgets.slider(parent, text, min, max, initialValue, OnChanged)
	local holder = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		LayoutOrder = 0,
	}, parent)
	local lbl = Widgets.label(holder, text, { Size = UDim2.new(1, 0, 0, 20) })
	local track = Widgets.make("TextButton", {
		Size = UDim2.new(1, -8, 0, 10),
		Position = UDim2.new(0, 4, 0, 30),
		BackgroundColor3 = THEME.BgLight,
		Text = "",
		AutoButtonColor = false,
	}, holder)
	Widgets.round(track, 5)
	local fill = Widgets.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = THEME.Accent,
	}, track)
	Widgets.round(fill, 5)

	local value = initialValue
	local function render()
		local t = (value - min) / math.max(max - min, 0.0001)
		fill.Size = UDim2.fromScale(t, 1)
		lbl.Text = text .. ": " .. tostring(math.floor(value * 100) / 100)
	end
	local function setValue(v, fire)
		value = math.clamp(v, min, max)
		render()
		if fire and OnChanged then
			OnChanged(value)
		end
	end
	setValue(initialValue, false)

	-- перетаскивание
	local dragConn = nil
	local function updateFrom(screenPos)
		local rel = (screenPos.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1)
		setValue(min + math.clamp(rel, 0, 1) * (max - min), true)
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			updateFrom(input.Position)
			if dragConn then
				dragConn:Disconnect()
			end
			dragConn = UserInputService.InputChanged:Connect(function(moveInput)
				if moveInput.UserInputType == Enum.UserInputType.MouseMovement or moveInput.UserInputType == Enum.UserInputType.Touch then
					updateFrom(moveInput.Position)
				end
			end)
			local endedConn
			endedConn = UserInputService.InputEnded:Connect(function(endInput)
				if endInput.UserInputType == Enum.UserInputType.MouseButton1 or endInput.UserInputType == Enum.UserInputType.Touch then
					if dragConn then
						dragConn:Disconnect()
						dragConn = nil
					end
					if endedConn then
						endedConn:Disconnect()
					end
				end
			end)
		end
	end)

	return {
		Set = function(_, v)
			setValue(v, false)
		end,
		Get = function()
			return value
		end,
	}
end

function Widgets.scrollingList(parent, props)
	props = props or {}
	local scroll = Widgets.make("ScrollingFrame", {
		Size = props.Size or UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = THEME.Border,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
	}, parent)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, props.Padding or 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
	}, scroll)
	return scroll
end

--[[
	Окно (меню). Закрытие: крестик, Escape (через UIManager), кнопка на мобильных.
	props: title, size (UDim2), position, onClose
]]
function Widgets.window(parentGui, props)
	props = props or {}
	local frame = Widgets.make("Frame", {
		Name = "Window_" .. (props.title or "Menu"),
		Size = props.Size or UDim2.fromOffset(460, 420),
		Position = props.Position or UDim2.fromScale(0.5, 0.5),
		AnchorPoint = props.Anchor or Vector2.new(0.5, 0.5),
		BackgroundColor3 = THEME.Bg,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = props.ZIndex or 10,
	}, parentGui)
	Widgets.round(frame, 10)
	Widgets.border(frame, THEME.Border, 1.5)

	-- заголовок + крестик
	local titleBar = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = THEME.Panel,
		BorderSizePixel = 0,
	}, frame)
	Widgets.round(titleBar, 10)
	Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.new(0, 0, 1, -12),
		BackgroundColor3 = THEME.Panel,
		BorderSizePixel = 0,
	}, titleBar)
	Widgets.label(titleBar, props.title or "", {
		Size = UDim2.new(1, -110, 1, 0),
		Position = UDim2.new(0, 14, 0, 0),
		Font = Enum.Font.GothamBold,
		XAlignment = Enum.TextXAlignment.Left,
	})
	local closeBtn = Widgets.button(titleBar, "X", {
		Size = UDim2.fromOffset(44, 36),
		Position = UDim2.new(1, -50, 0, 4),
		Color = THEME.Danger,
		TextColor = Color3.fromRGB(240, 240, 235),
	})
	closeBtn.TextSize = 20

	local content = Widgets.make("Frame", {
		Size = UDim2.new(1, -24, 1, -58),
		Position = UDim2.new(0, 12, 0, 50),
		BackgroundTransparency = 1,
	}, frame)

	local window = { frame = frame, content = content, closeBtn = closeBtn }

	local api = {}
	api.Show = function()
		frame.Visible = true
	end
	api.Hide = function()
		frame.Visible = false
		if props.onClose then
			props.onClose()
		end
	end
	api.SetTitle = function(text)
		titleBar:FindFirstChildOfClass("TextLabel").Text = text
	end
	closeBtn.MouseButton1Click:Connect(function()
		if props.onRequestClose then
			props.onRequestClose()
		else
			api.Hide()
		end
	end)
	window.api = api
	return window
end

Widgets.THEME = THEME
Widgets.getColor = function(name)
	return THEME[name] or THEME.Text
end

return Widgets
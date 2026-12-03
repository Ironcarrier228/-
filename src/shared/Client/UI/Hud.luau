--[[
	Hud.luau
	Игровой интерфейс:
	- трекер заданий (справа вверху): название, этапы, статусы;
	- компас с фазой матча, таймером и пеленгом цели (если снят);
	- батарея фонаря, аптечки, выносливость;
	- прогресс каналов (спасение/настройка/механизм);
	- оверлеи: поверженность, угроза (виньетка), рация-субтитры.
	Читаемость: крупные шрифты, адаптивные отступы, без мелкого текста.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local Config = require(Shared:WaitForChild("Config"))
local Widgets = require(script.Parent.Widgets)
local Signals = require(Shared:WaitForChild("Signals"))
local Classes = require(Shared:WaitForChild("Classes"))

local Hud = {}

local gui = nil
local player = Players.LocalPlayer

local els = {}

local THEME = Widgets.THEME

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function Hud.Init(parentGui)
	gui = parentGui

	-- ===== Трекер заданий (право-верх) =====
	els.questFrame = Widgets.make("Frame", {
		Name = "QuestTracker",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.new(0, 300, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Bg,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	Widgets.round(els.questFrame, 8)
	Widgets.border(els.questFrame, THEME.Border, 1)
	Widgets.padding(els.questFrame, 10)

	els.questTitle = Widgets.label(els.questFrame, "ЗАДАНИЯ", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = THEME.TextDim,
	})
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = Enum.FillDirection.Vertical,
	}, els.questFrame)

	-- ===== Компас/фаза (верх-центр) =====
	els.compass = Widgets.make("Frame", {
		Name = "PhaseBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(0, 420, 0, 34),
		BackgroundColor3 = THEME.Bg,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	Widgets.round(els.compass, 8)

	els.phaseText = Widgets.label(els.compass, "", {
		Size = UDim2.new(1, -120, 1, 0),
		Position = UDim2.new(0, 10, 0, 0),
		Font = Enum.Font.GothamMedium,
		XAlignment = Enum.TextXAlignment.Left,
	})
	els.timerText = Widgets.label(els.compass, "", {
		Size = UDim2.new(0, 100, 1, 0),
		Position = UDim2.new(1, -110, 0, 0),
		Font = Enum.Font.GothamBold,
		XAlignment = Enum.TextXAlignment.Right,
	})
	-- маркер цели на компасе
	els.objectiveMarker = Widgets.make("Frame", {
		Name = "ObjectiveMarker",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0, 4, 0, 34),
		BackgroundColor3 = THEME.Accent,
		BorderSizePixel = 0,
		Visible = false,
	}, els.compass)
	els.objectiveLabel = Widgets.label(els.compass, "", {
		Size = UDim2.new(1, -20, 0, 14),
		Position = UDim2.new(0, 10, 1, 2),
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		Visible = false,
	})

	-- ===== Рация-субтитры (низ-лево) =====
	els.radioBox = Widgets.make("Frame", {
		Name = "RadioBox",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -96),
		Size = UDim2.new(0, 340, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Bg,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	Widgets.round(els.radioBox, 8)
	Widgets.padding(els.radioBox, 8)
	els.radioLabel = Widgets.label(els.radioBox, "", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.Gotham,
		TextWrapped = true,
		XAlignment = Enum.TextXAlignment.Left,
		YAlignment = Enum.TextYAlignment.Top,
		Color = Color3.fromRGB(170, 200, 170),
	})

	-- ===== Круглые индикаторы: HP / стамина / фонарь (лево-верх) =====
	-- Круг = UICorner(1,0) + ClipsDescendants: заполнение поднимается снизу.
	-- UIAspectRatioConstraint держит круглым на любых экранах и телефоне.
	els.statusBar = Widgets.make("Frame", {
		Name = "StatusBar",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0, 16, 0, 16),
		Size = UDim2.new(0, 280, 0, 112),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 12),
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, els.statusBar)
	-- масштаб кластера под размер экрана: на телефоне индикаторы меньше,
	-- на десктопе — полный размер (круги остаются круглыми за счёт
	-- UIAspectRatioConstraint внутри каждого индикатора)
	els.statusScale = Widgets.make("UIScale", { Scale = 1 }, els.statusBar)
	local function rescale()
		local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize
		if not vp then
			return
		end
		local k = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.68, 1.05)
		els.statusScale.Scale = k
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	local function circleIndicator(order, fillColor, caption)
		local box = Widgets.make("Frame", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(64, 86),
			BackgroundTransparency = 1,
		}, els.statusBar)
		local circle = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 0),
			Size = UDim2.fromOffset(60, 60),
			BackgroundColor3 = Color3.fromRGB(26, 30, 36),
			BackgroundTransparency = 0.15,
			ClipsDescendants = true,
		}, box)
		Widgets.make("UIAspectRatioConstraint", { AspectRatio = 1 }, circle)
		Widgets.make("UICorner", { CornerRadius = UDim.new(1, 0) }, circle)
		Widgets.make("UIStroke", { Color = Color3.fromRGB(70, 78, 88), Thickness = 1.5 }, circle)
		local fill = Widgets.make("Frame", {
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, 0),
			Size = UDim2.new(1, 0, 0, 0),
			BackgroundColor3 = fillColor,
			BorderSizePixel = 0,
		}, circle)
		local txt = Widgets.make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "--",
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = Color3.fromRGB(245, 245, 245),
			ZIndex = 2,
		}, circle)
		Widgets.label(box, caption, {
			Position = UDim2.new(0, 0, 0, 64),
			Size = UDim2.new(1, 0, 0, 16),
			Font = Enum.Font.GothamMedium,
			TextSize = 12,
			Color = THEME.TextDim,
		})
		return fill, txt
	end

	els.hpFill, els.hpText = circleIndicator(1, Color3.fromRGB(196, 64, 52), "HP")
	els.stamFill, els.stamText = circleIndicator(2, Color3.fromRGB(178, 205, 86), "стамина")
	els.batFill, els.batText = circleIndicator(3, Color3.fromRGB(116, 176, 236), "фонарь")
	els.medkitText = Widgets.make("TextLabel", {
		LayoutOrder = 4,
		Size = UDim2.fromOffset(96, 60),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = THEME.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	}, els.statusBar)
	els.abilityText = Widgets.make("TextLabel", {
		LayoutOrder = 5,
		Size = UDim2.fromOffset(120, 60),
		BackgroundTransparency = 1,
		Text = "",
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(180, 200, 160),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
	}, els.statusBar)

	-- ===== Прогресс канала (центр) =====
	els.channel = Widgets.make("Frame", {
		Name = "ChannelProgress",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.62, 0),
		Size = UDim2.new(0, 360, 0, 44),
		BackgroundColor3 = THEME.Bg,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Visible = false,
	}, gui)
	Widgets.round(els.channel, 8)
	els.channelText = Widgets.label(els.channel, "", {
		Size = UDim2.new(1, -16, 0, 20),
		Position = UDim2.new(0, 8, 0, 4),
		Font = Enum.Font.GothamMedium,
		XAlignment = Enum.TextXAlignment.Center,
	})
	els.channelTrack = Widgets.make("Frame", {
		Size = UDim2.new(1, -16, 0, 8),
		Position = UDim2.new(0, 8, 0, 28),
		BackgroundColor3 = THEME.BgLight,
		BorderSizePixel = 0,
	}, els.channel)
	Widgets.round(els.channelTrack, 4)
	els.channelFill = Widgets.make("Frame", {
		Size = UDim2.new(0, 0, 1, 0),
		BackgroundColor3 = THEME.Accent,
		BorderSizePixel = 0,
	}, els.channelTrack)
	Widgets.round(els.channelFill, 4)

	-- ===== Оверлей поверженности =====
	els.downedOverlay = Widgets.make("Frame", {
		Name = "DownedOverlay",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(120, 20, 16),
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 5,
	}, gui)
	local downedGrad = Widgets.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 0.6),
		}),
	}, els.downedOverlay)
	_ = downedGrad
	els.downedText = Widgets.label(els.downedOverlay, "", {
		Size = UDim2.new(1, 0, 0, 60),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.42, 0),
		Font = Enum.Font.GothamBold,
		XAlignment = Enum.TextXAlignment.Center,
		Color = Color3.fromRGB(255, 220, 210),
		ZIndex = 6,
	})
	els.downedSub = Widgets.label(els.downedOverlay, "Товарищ может поднять вас. Аптечка — мгновенно.", {
		Size = UDim2.new(1, 0, 0, 30),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
		Font = Enum.Font.Gotham,
		XAlignment = Enum.TextXAlignment.Center,
		Color = Color3.fromRGB(240, 200, 190),
		ZIndex = 6,
	})

	-- ===== Виньетка угрозы =====
	els.dangerVignette = Widgets.make("Frame", {
		Name = "DangerVignette",
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundColor3 = Color3.fromRGB(10, 10, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, gui)
	Widgets.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.35, 1),
			NumberSequenceKeypoint.new(0.65, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}, els.dangerVignette)

	-- ===== Сигналы команды (низ-право, отдельная лента) =====
	els.signalFeed = Widgets.make("Frame", {
		Name = "SignalFeed",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -110),
		Size = UDim2.new(0, 260, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
	}, els.signalFeed)

	Hud.WireEvents()
end

-- ===== События =====
function Hud.WireEvents()
	ClientState.events.QuestsUpdated:Connect(Hud.UpdateQuests)
	ClientState.events.MatchStateChanged:Connect(Hud.UpdateMatchState)
	ClientState.events.BatteryChanged:Connect(Hud.UpdateBattery)
	ClientState.events.HealthChanged:Connect(Hud.UpdateHealth)
	ClientState.events.InventoryChanged:Connect(Hud.UpdateInventory)
	ClientState.events.StaminaChanged:Connect(function(value)
		value = math.clamp(value, 0, 1)
		if els.stamFill then
			els.stamFill.Size = UDim2.new(1, 0, 0, math.floor(value * 60))
			els.stamText.Text = tostring(math.floor(value * 100))
		end
	end)
	ClientState.events.MedkitChanged:Connect(function(count)
		if els.medkitText then
			els.medkitText.Text = ("Аптечки: %d\nЛКМ — перевязка (+40 HP)").format(count)
		end
	end)
	ClientState.events.ChannelProgress:Connect(function(id, progress, text)
		if not els.channel then
			return
		end
		els.channel.Visible = true
		els.channelText.Text = text or ""
		els.channelFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
	end)
	ClientState.events.ChannelEnd:Connect(function(id, success)
		if els.channel then
			els.channel.Visible = false
			els.channelFill.Size = UDim2.fromScale(0, 1)
		end
	end)
	ClientState.events.Downed:Connect(Hud.OnDowned)
	ClientState.events.DangerChanged:Connect(Hud.OnDanger)
	ClientState.events.RadioMessage:Connect(Hud.OnRadio)
	ClientState.events.SignalBroadcast:Connect(Hud.OnSignal)

	-- компас: обновление маркера цели
	task.spawn(function()
		while true do
			task.wait(0.12)
			Hud.UpdateCompassMarker()
		end
	end)
end

function Hud.UpdateQuests(quests)
	if not (els.questFrame and quests) then
		return
	end
	local hasContent = (quests.main and #quests.main > 0) or (quests.side and #quests.side > 0)
	els.questFrame.Visible = ClientState.matchState == "Running" and hasContent

	-- очистка старых строк
	for _, child in ipairs(els.questFrame:GetChildren()) do
		if (child:IsA("Frame") and child.Name == "QuestRow") or (child:IsA("TextLabel") and child.Name == "SideHeader") then
			child:Destroy()
		end
	end

	local order = 0
	local function renderQuest(q, isSide)
		if q.visible == false then
			return
		end
		local row = Widgets.make("Frame", {
			Name = "QuestRow",
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = order,
		}, els.questFrame)
		order += 1

		local statusColor = THEME.Text
		local statusMark = ""
		if q.status == "done" then
			statusColor = THEME.Accent
			statusMark = " [ВЫПОЛНЕНО]"
		elseif q.status == "active" then
			statusColor = Color3.fromRGB(240, 236, 220)
			statusMark = isSide and "" or " [ТЕКУЩЕЕ]"
		else
			statusColor = THEME.TextDim
		end

		Widgets.label(row, q.title .. statusMark, {
			Size = UDim2.new(1, 0, 0, 18),
			Font = Enum.Font.GothamBold,
			Color = statusColor,
		})
		for _, st in ipairs(q.stages or {}) do
			local mark = st.done and "✓ " or "• "
			Widgets.label(row, mark .. st.text, {
				Size = UDim2.new(1, 0, 0, 16),
				Position = UDim2.new(0, 10, 0, 0),
				Font = Enum.Font.Gotham,
				Color = st.done and THEME.Accent or THEME.TextDim,
				TextScaled = false,
			})
		end
		if q.status == "active" and q.hint then
			Widgets.label(row, "— " .. q.hint, {
				Size = UDim2.new(1, 0, 0, 15),
				Font = Enum.Font.Gotham,
				Color = THEME.TextDim,
				TextScaled = false,
			})
		end
	end

	for _, q in ipairs(quests.main or {}) do
		renderQuest(q, false)
	end
	if quests.side and #quests.side > 0 then
		local header = Widgets.label(els.questFrame, "ПОБОЧНЫЕ ЦЕЛИ", {
			Size = UDim2.new(1, 0, 0, 16),
			Font = Enum.Font.GothamBold,
			Color = THEME.TextDim,
			LayoutOrder = order,
		})
		header.Name = "SideHeader"
		order += 1
		for _, q in ipairs(quests.side) do
			renderQuest(q, true)
		end
	end
end

function Hud.UpdateMatchState(state, phaseText, timeLeft)
	if not els.compass then
		return
	end
	local inMatch = state == "Running" or state == "Countdown"
	els.compass.Visible = inMatch
	els.statusBar.Visible = inMatch
	els.phaseText.Text = phaseText or ""
	if state == "Running" then
		els.timerText.Text = formatTime(timeLeft)
	elseif state == "Countdown" then
		els.timerText.Text = formatTime(timeLeft)
	else
		els.timerText.Text = ""
	end
	if state ~= "Running" then
		els.questFrame.Visible = false
	end
end

function Hud.UpdateBattery(charges, active, secondsLeft)
	if not els.batFill then
		return
	end
	local chargeMax = Config.Flashlight.ChargeSeconds or 120
	local frac = 0
	if active then
		frac = math.clamp(secondsLeft / chargeMax, 0, 1)
	end
	local color = THEME.TextDim
	if charges <= 0 and not active then
		color = THEME.Danger
	elseif active and frac <= 0.15 then
		color = THEME.Danger
	elseif active and frac <= 0.35 then
		color = THEME.Warn
	else
		color = Color3.fromRGB(190, 220, 170)
	end
	-- в круге показываем процент текущего заряда или число запасных зарядов
	els.batText.Text = active and tostring(math.floor(frac * 100)) or tostring(charges)
	els.batText.TextColor3 = color
	if els.batFill then
		els.batFill.Size = UDim2.new(1, 0, 0, math.floor(frac * 60))
	end
end

function Hud.UpdateHealth(value)
	if not els.hpFill then
		return
	end
	value = math.clamp(value, 0, 1)
	els.hpFill.Size = UDim2.new(1, 0, 0, math.floor(value * 60))
	els.hpText.Text = tostring(math.floor(value * 100))
	if value > 0.5 then
		els.hpFill.BackgroundColor3 = Color3.fromRGB(196, 64, 52)
	elseif value > 0.25 then
		els.hpFill.BackgroundColor3 = Color3.fromRGB(210, 110, 60)
	else
		els.hpFill.BackgroundColor3 = Color3.fromRGB(220, 60, 50)
	end
end

function Hud.UpdateInventory(items)
	if not els.medkitText then
		return
	end
	els.medkitText.Text = "Аптечки: " .. tostring(items and items.medkit or 0)
	Hud.UpdateAbilityHint()
end

function Hud.UpdateAbilityHint()
	if not els.abilityText then
		return
	end
	local profile = ClientState.profile or {}
	local classId = profile.equippedClass
	if classId then
		local classDef = Classes.Get(classId)
		if classDef.ability then
			els.abilityText.Text = "Способность [G]: " .. classDef.ability.name
			return
		end
	end
	els.abilityText.Text = ""
end

function Hud.OnDowned(targetPlayer, downed, bleedoutLeft)
	if not els.downedOverlay then
		return
	end
	local me = player
	if targetPlayer == me then
		if downed then
			els.downedOverlay.Visible = true
			els.downedText.Text = "ВЫ ПАЛИ — " .. formatTime(bleedoutLeft or 0)
		else
			els.downedOverlay.Visible = false
		end
	end
end

function Hud.OnDanger(tier, heartbeat)
	if not els.dangerVignette then
		return
	end
	local targetTransparency = 1
	if tier == 1 then
		targetTransparency = 0.92
	elseif tier == 2 then
		targetTransparency = 0.85
	elseif tier == 3 then
		targetTransparency = 0.78
	end
	if ClientState.settings.lowFx then
		targetTransparency = 1
	end
	-- плавное изменение
	task.spawn(function()
		if els.dangerVignette then
			els.dangerVignette.BackgroundTransparency = targetTransparency
		end
	end)
end

local radioFadeToken = 0

function Hud.OnRadio(text, kind, fromName, jammed)
	if not els.radioBox then
		return
	end
	radioFadeToken += 1
	local myToken = radioFadeToken
	local prefix = ""
	if fromName then
		prefix = "[" .. fromName .. "] "
	end
	if jammed then
		-- помехи: текст «плывёт»
		text = string.rep("▓", 3) .. " … " .. text
	end
	els.radioBox.Visible = true
	els.radioLabel.Text = prefix .. text
	els.radioLabel.TextColor3 = kind == "fake" and Color3.fromRGB(210, 140, 130) or Color3.fromRGB(170, 200, 170)
	task.delay(7, function()
		if myToken == radioFadeToken and els.radioBox then
			els.radioBox.Visible = false
		end
	end)
end

local signalCounter = 0

function Hud.OnSignal(fromName, signalId, color)
	if not els.signalFeed then
		return
	end
	signalCounter += 1
	local def = Signals.ById[signalId]
	local text = fromName .. ": " .. (def and def.text or signalId)
	local label = Widgets.label(els.signalFeed, text, {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamMedium,
		Color = color or THEME.Text,
		LayoutOrder = signalCounter,
		XAlignment = Enum.TextXAlignment.Right,
	})
	-- рамка вокруг сигнала
	local holder = Widgets.make("Frame", {
		BackgroundTransparency = 0.35,
		BackgroundColor3 = THEME.Bg,
		Size = UDim2.new(1, 0, 0, 24),
		LayoutOrder = signalCounter,
	}, els.signalFeed)
	Widgets.round(holder, 6)
	label.Parent = holder
	label.Size = UDim2.new(1, -12, 1, 0)
	label.Position = UDim2.new(0, 6, 0, 0)
	task.delay(5, function()
		if holder and holder.Parent then
			holder:Destroy()
		end
	end)
end

-- Маркер цели на компасе (относительно взгляда камеры).
function Hud.UpdateCompassMarker()
	if not els.objectiveMarker then
		return
	end
	local obj = ClientState.objective
	if not obj or os.clock() > (obj.untilTime or 0) then
		els.objectiveMarker.Visible = false
		els.objectiveLabel.Visible = false
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- курс камеры в градусах (0 = север/+Z, по часовой)
	local lv = camera.LookVector
	local camHeading = math.deg(math.atan2(lv.X, lv.Z))
	if camHeading < 0 then
		camHeading += 360
	end
	local rel = (obj.bearingDeg - camHeading) % 360
	if rel > 180 then
		rel -= 360
	end
	-- показываем маркер, если цель в пределах ±90° от взгляда
	if math.abs(rel) <= 90 then
		els.objectiveMarker.Visible = true
		els.objectiveLabel.Visible = true
		local x = 0.5 + (rel / 180) * 0.5
		els.objectiveMarker.Position = UDim2.new(x, 0, 0, 0)
		els.objectiveLabel.Text = string.format("%s · ~%d м · %s°", obj.label or "цель", obj.distance or 0, tostring(math.floor(obj.bearingDeg + 0.5)))
	else
		els.objectiveMarker.Visible = false
		els.objectiveLabel.Visible = true
		els.objectiveLabel.Text = string.format("%s · ~%d м", obj.label or "цель", obj.distance or 0)
	end
end

return Hud
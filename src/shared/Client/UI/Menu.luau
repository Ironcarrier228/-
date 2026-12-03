--[[
	Menu.luau
	Лобби-меню: классы (стойки в лобби + кнопка), магазин, настройки, управление,
	пульт команды (ready/класс/старт), журнал улик/записей, финальный экран концовки.

	Правила: каждое окно закрывается крестиком / Escape / кнопкой на мобильных;
	после закрытия управление игроком возвращается (UIManager + InputManager).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local Widgets = require(script.Parent.Widgets)
local UIManager = require(script.Parent.UIManager)
local InputManager = require(Shared:WaitForChild("Client"):WaitForChild("Input"):WaitForChild("InputManager"))
local Bindings = require(Shared:WaitForChild("Bindings"))
local Classes = require(Shared:WaitForChild("Classes"))
local Config = require(Shared:WaitForChild("Config"))
local Endings = require(Shared:WaitForChild("Endings"))
local Signals = require(Shared:WaitForChild("Signals"))
local UserInputService = game:GetService("UserInputService")

local Menu = {}

local gui = nil
local wins = {} -- [name] = window
local journalData = { clues = {}, records = {}, diaries = {} }

local THEME = Widgets.THEME

local function getProfile()
	return ClientState.profile or {}
end

-- ===== Вспомогательное: строка-карточка класса =====
local function makeClassCard(parent, classDef, opts)
	opts = opts or {}
	local card = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = THEME.Panel,
		BorderSizePixel = 0,
	}, parent)
	Widgets.round(card, 8)
	Widgets.border(card, opts.selected and THEME.Accent or THEME.Border, opts.selected and 2 or 1)

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = card

	Widgets.label(card, classDef.name .. (classDef.price and classDef.price > 0 and ("  ·  " .. classDef.price .. " шишек") or ""), {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = classDef.color or THEME.Text,
	})
	Widgets.label(card, classDef.description, {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		TextScaled = false,
	})
	if classDef.ability then
		Widgets.label(card, "Способность: " .. classDef.ability.name, {
			Size = UDim2.new(1, 0, 0, 16),
			Font = Enum.Font.GothamMedium,
			Color = Color3.fromRGB(180, 200, 160),
			TextScaled = false,
		})
		Widgets.label(card, classDef.ability.description, {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Font = Enum.Font.Gotham,
			Color = THEME.TextDim,
			TextScaled = false,
		})
	end

	local btn = Widgets.button(card, opts.buttonText or "Выбрать", {
		Size = UDim2.new(1, 0, 0, 36),
		Height = 36,
	})
	return card, btn
end

-- ===================== ОКНО: Классы =====================
function Menu.SetupClasses()
	local window = Widgets.window(gui, { title = "Выбор класса", Size = UDim2.fromOffset(480, 480) })
	wins.classes = window

	local list = Widgets.scrollingList(window.content)

	local header = Widgets.label(list, "Классы покупаются за заработанные шишки. Выбор бесплатный после покупки.", {
		Size = UDim2.new(1, 0, 0, 30),
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		TextScaled = false,
	})

	function window.Refresh()
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") or child:IsA("TextLabel") then
				if child ~= header then
					child:Destroy()
				end
			end
		end
		local profile = getProfile()
		local equipped = profile.equippedClass

		local _, btn = makeClassCard(list, Classes.Free, {
			selected = equipped == nil or equipped == Classes.FreeId,
			buttonText = (equipped == nil or equipped == Classes.FreeId) and "Выбран" or "Выбрать «Новобранца»",
		})
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("SelectClass", Classes.FreeId)
		end)

		for _, classDef in ipairs(Classes.List) do
			local owned = profile.ownedClasses and profile.ownedClasses[classDef.id]
			local isSelected = equipped == classDef.id
			local canBuy = not owned
			local _, btn2 = makeClassCard(list, classDef, {
				selected = isSelected,
				buttonText = isSelected and "Выбран"
					or (owned and "Выбрать" or ("Купить · " .. classDef.price .. " шишек")),
			})
			btn2.MouseButton1Click:Connect(function()
				if owned then
					ClientState.Fire("SelectClass", classDef.id)
				else
					ClientState.Fire("BuyItem", "class", classDef.id)
				end
			end)
			_ = canBuy
		end
	end

	ClientState.events.ProfileUpdated:Connect(function()
		if window.frame.Visible then
			window.Refresh()
		end
	end)
	window.Refresh()
	return window
end

-- ===================== ОКНО: Магазин =====================
function Menu.SetupShop()
	local window = Widgets.window(gui, { title = "Магазин", Size = UDim2.fromOffset(480, 500) })
	wins.shop = window

	local list = Widgets.scrollingList(window.content)

	local currencyLabel = Widgets.label(list, "", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = Color3.fromRGB(220, 200, 150),
	})

	local currencyLabel2 = Widgets.label(list, "", {
		Size = UDim2.new(1, 0, 0, 18),
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		TextScaled = false,
	})

	Widgets.label(list, "Раскраски фонаря", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = THEME.TextDim,
	})
	for _, id in ipairs(Config.Shop.Cosmetics.FlashlightSkins) do
		local row = Widgets.make("Frame", {
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundColor3 = THEME.Panel,
			BorderSizePixel = 0,
		}, list)
		Widgets.round(row, 6)
		Widgets.label(row, id, {
			Size = UDim2.new(0.6, 0, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Font = Enum.Font.Gotham,
		})
		local price = Config.Shop.CosmeticPrices[id] or 250
		local btn = Widgets.button(row, "Купить · " .. price, {
			Size = UDim2.fromOffset(130, 28),
			Position = UDim2.new(1, -138, 0.5, -14),
			Height = 28,
		})
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("BuyItem", "cosmetic", id)
		end)
	end

	Widgets.label(list, "Украшения лобби", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = THEME.TextDim,
	})
	for _, id in ipairs(Config.Shop.Cosmetics.LobbyDecor) do
		local row = Widgets.make("Frame", {
			Size = UDim2.new(1, 0, 0, 36),
			BackgroundColor3 = THEME.Panel,
			BorderSizePixel = 0,
		}, list)
		Widgets.round(row, 6)
		Widgets.label(row, id, {
			Size = UDim2.new(0.6, 0, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Font = Enum.Font.Gotham,
		})
		local price = Config.Shop.DecorPrices[id] or 180
		local btn = Widgets.button(row, "Поставить · " .. price, {
			Size = UDim2.fromOffset(130, 28),
			Position = UDim2.new(1, -138, 0.5, -14),
			Height = 28,
		})
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("BuyItem", "decor", id)
		end)
	end

	-- Честный раздел Robux
	Widgets.label(list, "Жетон спасения (Robux)", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = THEME.TextDim,
	})
	Widgets.label(list, "Одноразовое спасение за матч. НЕ обязательно: жетоны честно выдаются за прохождение — улики, серии матчей и концовки. Покупка не открывает и не закрывает концовки.", {
		Size = UDim2.new(1, 0, 0, 48),
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		TextScaled = false,
	})
	local robuxBtn = Widgets.button(list, "Купить жетон за Robux", {
		Size = UDim2.new(1, 0, 0, 36),
	})
	robuxBtn.MouseButton1Click:Connect(function()
		ClientState.Fire("RequestRobuxPurchase", "RescueToken")
	end)

	function window.Refresh()
		local profile = getProfile()
		currencyLabel.Text = "Шишки: " .. tostring(profile.currency or 0)
		currencyLabel2.Text = "Жетоны спасения: " .. tostring(profile.tokens or 0)
	end

	ClientState.events.ProfileUpdated:Connect(function()
		if window.frame.Visible then
			window.Refresh()
		end
	end)
	window.Refresh()
	return window
end

-- ===================== ОКНО: Настройки =====================
function Menu.SetupSettings()
	local window = Widgets.window(gui, { title = "Настройки", Size = UDim2.fromOffset(460, 460) })
	wins.settings = window

	local list = Widgets.scrollingList(window.content)

	local function send()
		ClientState.Fire("UpdateSettings", ClientState.settings)
	end

	Widgets.slider(list, "Громкость", 0, 1, getProfile().settings and getProfile().settings.masterVolume or 1, function(v)
		ClientState.settings.masterVolume = v
		send()
	end)
	Widgets.slider(list, "Звуки", 0, 1, getProfile().settings and getProfile().settings.sfxVolume or 0.9, function(v)
		ClientState.settings.sfxVolume = v
		send()
	end)
	Widgets.slider(list, "Громкость пугающих событий", 0, 1, getProfile().settings and getProfile().settings.scaryVolume or 0.7, function(v)
		ClientState.settings.scaryVolume = v
		send()
	end)
	Widgets.toggle(list, "Тряска камеры", getProfile().settings and getProfile().settings.cameraShake ~= false, function(v)
		ClientState.settings.cameraShake = v
		send()
	end)
	Widgets.toggle(list, "Покачивание камеры", getProfile().settings and getProfile().settings.cameraBob ~= false, function(v)
		ClientState.settings.cameraBob = v
		send()
	end)
	Widgets.toggle(list, "Упрощённые эффекты (слабые устройства)", getProfile().settings and getProfile().settings.lowFx == true, function(v)
		ClientState.settings.lowFx = v
		send()
	end)
	Widgets.slider(list, "Чувствительность", 0.2, 3, getProfile().settings and getProfile().settings.sensitivity or 1, function(v)
		ClientState.settings.sensitivity = v
		ClientState.Fire("UpdateSettings", ClientState.settings)
	end)

	return window
end

-- ===================== ОКНО: Управление =====================
function Menu.SetupControls()
	local window = Widgets.window(gui, { title = "Управление", Size = UDim2.fromOffset(500, 500) })
	wins.controls = window

	local list = Widgets.scrollingList(window.content)
	Widgets.label(list, "Нажмите «Назначить», затем клавишу. Конфликты подсвечиваются.", {
		Size = UDim2.new(1, 0, 0, 30),
		Font = Enum.Font.Gotham,
		Color = THEME.TextDim,
		TextScaled = false,
	})

	local rows = {}
	for _, def in ipairs(Bindings.List) do
		local row = Widgets.make("Frame", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = THEME.Panel,
			BorderSizePixel = 0,
		}, list)
		Widgets.round(row, 6)
		Widgets.label(row, def.name, {
			Size = UDim2.new(0.45, 0, 1, 0),
			Position = UDim2.new(0, 10, 0, 0),
			Font = Enum.Font.GothamMedium,
		})
		local keyLabel = Widgets.label(row, "", {
			Size = UDim2.new(0.3, 0, 1, 0),
			Position = UDim2.new(0.45, 0, 0, 0),
			Font = Enum.Font.GothamBold,
			Color = THEME.Accent,
			XAlignment = Enum.TextXAlignment.Center,
		})
		local btn = Widgets.button(row, "Назначить", {
			Size = UDim2.fromOffset(100, 32),
			Position = UDim2.new(1, -108, 0.5, -16),
			Height = 32,
		})
		rows[def.id] = { keyLabel = keyLabel, btn = btn }

		btn.MouseButton1Click:Connect(function()
			keyLabel.Text = "Нажмите клавишу…"
			btn.Text = "Ожидание"
			InputManager.CaptureNextKey(function(keyCode)
				local conflict = InputManager.FindConflict(keyCode, def.id)
				if conflict then
					keyLabel.Text = "Занято: " .. Bindings.ById[conflict].name
					btn.Text = "Назначить"
					UIManager.Toast("Клавиша уже занята действием «" .. Bindings.ById[conflict].name .. "». Выберите другую.", "warn", 5)
					return
				end
				ClientState.Fire("UpdateBinding", def.id, keyCode.Name)
				keyLabel.Text = keyCode.Name
				btn.Text = "Назначить"
			end)
		end)
	end

	function window.Refresh()
		for id, row in pairs(rows) do
			local key = ClientState.GetBinding(id)
			row.keyLabel.Text = key and key.Name or "?"
		end
	end

	ClientState.events.ProfileUpdated:Connect(function()
		if window.frame.Visible then
			window.Refresh()
		end
	end)
	window.Refresh()
	return window
end

-- ===================== ОКНО: Журнал (улики/записи/дневники) =====================
function Menu.SetupJournal()
	local window = Widgets.window(gui, { title = "Журнал экспедиции", Size = UDim2.fromOffset(480, 480) })
	wins.journal = window

	local list = Widgets.scrollingList(window.content)

	function window.Refresh()
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") or child:IsA("TextLabel") then
				child:Destroy()
			end
		end

		Widgets.label(list, "НАЙДЕННЫЕ УЛИКИ", {
			Size = UDim2.new(1, 0, 0, 20),
			Font = Enum.Font.GothamBold,
			Color = THEME.TextDim,
		})
		if #journalData.clues == 0 then
			Widgets.label(list, "Пока пусто. Улики спрятаны в домиках, на станциях и в деревне.", {
				Size = UDim2.new(1, 0, 0, 24),
				Font = Enum.Font.Gotham,
				Color = THEME.TextDim,
				TextScaled = false,
			})
		end
		for _, text in ipairs(journalData.clues) do
			Widgets.label(list, "• " .. text, {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Font = Enum.Font.Gotham,
				TextScaled = false,
				Color = Color3.fromRGB(200, 195, 180),
			})
		end

		Widgets.label(list, "ЗАПИСИ БУНКЕРА", {
			Size = UDim2.new(1, 0, 0, 20),
			Font = Enum.Font.GothamBold,
			Color = THEME.TextDim,
		})
		if #journalData.records == 0 then
			Widgets.label(list, "Пока пусто. Записи хранятся в архиве под бункером.", {
				Size = UDim2.new(1, 0, 0, 24),
				Font = Enum.Font.Gotham,
				Color = THEME.TextDim,
				TextScaled = false,
			})
		end
		for _, text in ipairs(journalData.records) do
			Widgets.label(list, "• " .. text, {
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Font = Enum.Font.Gotham,
				TextScaled = false,
				Color = Color3.fromRGB(200, 195, 180),
			})
		end
	end

	window.Refresh()
	return window
end

-- ===================== ОКНО: диалог с NPC =====================
-- Аккуратное скруглённое окно с заголовком. Кнопки — через общий список действий
-- (расширяется добавлением строки в actions ниже). Кнопка «Магазин» закрывает
-- диалог и открывает окно магазина; после закрытия ввод разблокирован (UIManager).
function Menu.SetupNpc()
	local window = Widgets.window(gui, {
		title = "Смотритель Карп",
		Size = UDim2.fromOffset(400, 300),
	})
	wins.npc = window

	Widgets.label(window.content, "— Собирайте пробы в бору, новобранец. Я приму любую, а вы купите себе класс.", {
		Size = UDim2.new(1, 0, 0, 44),
		Font = Enum.Font.Gotham,
		TextScaled = false,
		TextWrapped = true,
		Color = THEME.TextDim,
		TextSize = 13,
	})

	local list = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 1, -52),
		Position = UDim2.new(0, 0, 0, 52),
		BackgroundTransparency = 1,
	}, window.content)
	Widgets.make("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)

	local actions = {
		{ text = "Поговорить" },
		{ text = "Магазин", open = "shop" },
		{ text = "Задание", open = "journal" },
		{ text = "Выбрать класс", open = "classes" },
	}
	for order, act in ipairs(actions) do
		local btn = Widgets.button(list, act.text, { Height = 44, LayoutOrder = order })
		btn.MouseButton1Click:Connect(function()
			local target = act.open and wins[act.open] or nil
			window.Hide()
			if target then
				target.Show()
			end
		end)
	end
	return window
end

-- ===================== ОКНО: Команда/лобби =====================
function Menu.SetupTeam()
	local window = Widgets.window(gui, { title = "Команда", Size = UDim2.fromOffset(460, 460) })
	wins.team = window

	local list = Widgets.scrollingList(window.content)

	local statusLabel = Widgets.label(list, "", {
		Size = UDim2.new(1, 0, 0, 24),
		Font = Enum.Font.GothamBold,
		Color = THEME.Accent,
	})
	local readyBtn = Widgets.button(list, "Готов", { Size = UDim2.new(1, 0, 0, 40) })
	readyBtn.MouseButton1Click:Connect(function()
		ClientState.Fire("SetReady", not ClientState.IsReady())
	end)

	local classBtn = Widgets.button(list, "Класс: —", { Size = UDim2.new(1, 0, 0, 40) })
	classBtn.MouseButton1Click:Connect(function()
		if wins.classes then
			wins.classes.api.Show()
		end
	end)

	Widgets.label(list, "Игроки", {
		Size = UDim2.new(1, 0, 0, 20),
		Font = Enum.Font.GothamBold,
		Color = THEME.TextDim,
	})
	local playerList = Widgets.make("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, list)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, playerList)

	function window.Refresh()
		local profile = getProfile()
		local inLobby = ClientState.matchState == "Lobby" or ClientState.matchState == "Results"
		readyBtn.Visible = inLobby
		classBtn.Visible = inLobby
		statusLabel.Text = inLobby and "Соберитесь у стойки классов. Все готовы — старт." or "Идёт матч. Ждите результатов."
		readyBtn.Text = ClientState.IsReady() and "Отменить готовность" or "Готов"

		local classId = profile.equippedClass
		local classDef = classId and Classes.Get(classId) or Classes.Free
		classBtn.Text = "Класс: " .. (classDef and classDef.name or "—")

		for _, child in ipairs(playerList:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local order = 0
		for _, p in ipairs(ClientState.lobbyPlayers or {}) do
			local row = Widgets.make("Frame", {
				Size = UDim2.new(1, 0, 0, 30),
				BackgroundColor3 = THEME.Panel,
				BorderSizePixel = 0,
			}, playerList)
			Widgets.round(row, 6)
			local readyMark = p.ready and " ✓ готов" or ""
			Widgets.label(row, p.name .. readyMark, {
				Size = UDim2.new(0.6, 0, 1, 0),
				Position = UDim2.new(0, 10, 0, 0),
				Font = Enum.Font.GothamMedium,
				Color = p.ready and THEME.Accent or THEME.Text,
			})
			local cd = p.classId and Classes.Get(p.classId) or Classes.Free
			Widgets.label(row, cd and cd.name or "—", {
				Size = UDim2.new(0.35, 0, 1, 0),
				Position = UDim2.new(0.62, 0, 0, 0),
				Font = Enum.Font.Gotham,
				Color = THEME.TextDim,
				XAlignment = Enum.TextXAlignment.Right,
			})
			order += 1
		end
		_ = order
	end

	ClientState.events.LobbyUpdated:Connect(function()
		if window.frame.Visible then
			window.Refresh()
		end
	end)
	ClientState.events.ProfileUpdated:Connect(function()
		if window.frame.Visible then
			window.Refresh()
		end
	end)
	window.Refresh()
	return window
end

-- ===================== ОКНО: Концовка =====================
function Menu.SetupEnding()
	local window = Widgets.window(gui, { title = "Финал", Size = UDim2.fromOffset(520, 500) })
	wins.ending = window
	window.closeOnBackground = false

	local list = Widgets.scrollingList(window.content)

	function window.ShowEnding(endingId, lines, totals)
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("Frame") or child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		local title = "Финал"
		local ending = Endings.ById and Endings.ById[endingId]
		if ending then
			title = ending.name or title
		end
		Widgets.label(list, title, {
			Size = UDim2.new(1, 0, 0, 28),
			Font = Enum.Font.GothamBold,
			Color = THEME.Accent,
		})
		if lines then
			for _, line in ipairs(lines) do
				Widgets.label(list, line, {
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					Font = Enum.Font.Gotham,
					TextScaled = false,
					Color = Color3.fromRGB(215, 210, 195),
				})
			end
		end
		if totals then
			Widgets.label(list, string.format("Вышек запущено: %d · Заданий: %d/%d", totals.towersOnline or 0, totals.mainDone or 0, totals.mainTotal or 0), {
				Size = UDim2.new(1, 0, 0, 20),
				Font = Enum.Font.Gotham,
				Color = THEME.TextDim,
				TextScaled = false,
			})
		end
		window.api.Show()
	end

	return window
end

-- ===================== Пульт в лобби (постоянная панель) =====================
function Menu.SetupLobbyHud()
	local panel = Widgets.make("Frame", {
		Name = "LobbyPanel",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -14),
		Size = UDim2.new(0, 480, 0, 40),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	Widgets.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, panel)

	local function lobbyButton(text, onClick)
		local b = Widgets.button(panel, text, {
			Size = UDim2.new(0, 90, 0, 36),
			Height = 36,
		})
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	lobbyButton("Команда", function()
		if wins.team then
			wins.team.api.Show()
		end
	end)
	lobbyButton("Классы", function()
		if wins.classes then
			wins.classes.api.Show()
		end
	end)
	lobbyButton("Магазин", function()
		if wins.shop then
			wins.shop.api.Show()
		end
	end)
	lobbyButton("Настройки", function()
		if wins.settings then
			wins.settings.api.Show()
		end
	end)
	lobbyButton("Управление", function()
		if wins.controls then
			wins.controls.api.Show()
		end
	end)
	lobbyButton("Журнал", function()
		if wins.journal then
			wins.journal.api.Show()
		end
	end)

	-- Комнаты 1-5: группы лобби, каждая комната стартует свой матч
	local Players = game:GetService("Players")
	local roomRow = Widgets.make("Frame", {
		Name = "RoomRow",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
	}, panel)
	Widgets.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, roomRow)
	local roomBtns = {}
	for id = 1, 5 do
		local btn = Widgets.button(roomRow, tostring(id), {
			Size = UDim2.new(0, 52, 0, 32),
		})
		btn.LayoutOrder = id
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("JoinRoom", id)
		end)
		roomBtns[id] = btn
	end

	local readyBtn = Widgets.button(panel, "Готов", {
		Size = UDim2.new(0, 110, 0, 36),
		Height = 36,
	})
	readyBtn.MouseButton1Click:Connect(function()
		ClientState.Fire("SetReady", not ClientState.IsReady())
	end)

	function panel.Refresh()
		local inLobby = ClientState.matchState == "Lobby" or ClientState.matchState == "Results"
		panel.Visible = inLobby
		if inLobby then
			local ready = ClientState.IsReady()
			readyBtn.Text = ready and "Отменить" or "Готов"
			readyBtn.BackgroundColor3 = ready and THEME.Accent or THEME.BgLight

			local list = ClientState.lobbyPlayers or {}
			local counts = {}
			local myRoom = 1
			for _, p in ipairs(list) do
				counts[p.room or 1] = (counts[p.room or 1] or 0) + 1
				if p.name == Players.LocalPlayer.Name then
					myRoom = p.room or 1
				end
			end
			for id = 1, 5 do
				roomBtns[id].Text = string.format("%d · %d", id, counts[id] or 0)
				roomBtns[id].BackgroundColor3 = (id == myRoom) and THEME.Accent or THEME.BgLight
			end
		end
	end

	ClientState.events.MatchStateChanged:Connect(panel.Refresh)
	ClientState.events.ProfileUpdated:Connect(panel.Refresh)
	panel.Refresh()
end

-- ===================== Колесо сигналов (ПК) =====================
function Menu.SetupSignalWheel()
	local wheel = Widgets.make("Frame", {
		Name = "SignalWheelPC",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -24, 0.5, 0),
		Size = UDim2.fromOffset(240, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
	}, gui)
	Widgets.make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, wheel)

	-- авто-скрытие через 6 секунд
	local hideToken = 0
	local function scheduleHide()
		hideToken += 1
		local myToken = hideToken
		task.delay(6, function()
			if myToken == hideToken then
				wheel.Visible = false
			end
		end)
	end

	local order = 0
	for _, sig in ipairs(Signals.List) do
		order += 1
		local btn = Widgets.button(wheel, string.format("%s  [%s]", sig.text, sig.key), {
			Size = UDim2.new(1, 0, 0, 38),
			Height = 38,
			Color = THEME.Bg,
			LayoutOrder = order,
		})
		btn.MouseButton1Click:Connect(function()
			ClientState.Fire("SendSignal", sig.id)
			wheel.Visible = false
		end)
	end

	-- открытие колеса по бинду "signals"
	InputManager.ActionBegan:Connect(function(action)
		if action == "signals" then
			wheel.Visible = not wheel.Visible
			if wheel.Visible then
				scheduleHide()
			end
		end
	end)

	-- Escape закрывает колесо (требование «каждое меню закрывается»)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if input.KeyCode == Enum.KeyCode.Escape and not gameProcessed and wheel.Visible then
			wheel.Visible = false
		end
	end)

	-- при открытии любого окна меню колесо скрывается
	ClientState.events.OpenMenu:Connect(function()
		wheel.Visible = false
	end)

	-- хоткеи 1-5
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or UIManager.IsOpen() then
			return
		end
		if not ClientState.IsInMatch() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			for _, sig in ipairs(Signals.List) do
				if sig.key == input.KeyCode.Name or tonumber(sig.key) then
					-- сравниваем номер клавиши
					local num = tonumber(sig.key)
					local keyCodeNum = tonumber(tostring(input.KeyCode):gsub("Enum.KeyCode.", ""))
					_ = keyCodeNum
					if num then
						-- маппинг цифровых клавиш
						local digitMap = {
							Digit1 = 1, Digit2 = 2, Digit3 = 3, Digit4 = 4, Digit5 = 5,
							Keypad1 = 1, Keypad2 = 2, Keypad3 = 3, Keypad4 = 4, Keypad5 = 5,
						}
						if digitMap[input.KeyCode.Name] == num then
							ClientState.Fire("SendSignal", sig.id)
							wheel.Visible = false
						end
					end
				end
			end
		end
	end)

	function Menu.ToggleSignalWheel()
		wheel.Visible = not wheel.Visible
	end

	return wheel
end

-- ===================== Инициализация =====================
function Menu.Init(parentGui)
	gui = parentGui

	Menu.SetupTeam()
	Menu.SetupClasses()
	Menu.SetupShop()
	Menu.SetupNpc()
	Menu.SetupSettings()
	Menu.SetupControls()
	Menu.SetupJournal()
	Menu.SetupEnding()
	Menu.SetupLobbyHud()
	Menu.SetupSignalWheel()

	-- регистрируем окна в менеджере (Escape/крестик/фон)
	for name, window in pairs(wins) do
		UIManager.Register(window, { closeOnBackground = true })
	end

	-- экран концовки
	ClientState.events.Ending:Connect(function(endingId, lines, totals)
		if wins.ending then
			wins.ending.ShowEnding(endingId, lines, totals)
		end
	end)

	-- сервер может попросить открыть конкретное меню (стойка классов)
	ClientState.events.OpenMenu:Connect(function(menuName)
		local w = wins[menuName]
		if w then
			w.api.Show()
		end
	end)

	-- заполнение журнала
	ClientState.events.Toast:Connect(function(text, kind)
		if kind == "lore" then
			journalData.clues[#journalData.clues + 1] = text
			if wins.journal and wins.journal.frame.Visible then
				wins.journal.Refresh()
			end
		end
	end)
end

return Menu
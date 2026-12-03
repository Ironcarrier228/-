--[[
	EventService.luau
	Случайные атмосферные события и редкие скримеры.

	Принципы:
	- события меняют ДЕТАЛИ прохождения, но не делают задания невыполнимыми;
	- скримеры редкие (бюджет на матч) и уместные: силуэт между деревьев,
	  глаза в окне, голос из пустой рации, задержка отражения (упрощённо);
	- громкость скримеров и тряска камеры настраиваются клиентом (профиль);
	- ложные сообщения рации ведут к концовке «Не тот голос».
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))
local Towers = require(Shared:WaitForChild("Towers"))

local EventService = {}

local ctx = nil
local scheduleTimer = 0
local activeTempParts = {} -- временные детали (следы, глаза...) {part, until}
local fakeSafehouseSent = false

function EventService.Init(context)
	ctx = context
	ctx.services.Event = EventService
end

function EventService.StartMatch()
	scheduleTimer = 20
	fakeSafehouseSent = false
	for _, entry in ipairs(activeTempParts) do
		if entry.part then
			entry.part:Destroy()
		end
	end
	activeTempParts = {}
end

function EventService.StopMatch()
	for _, entry in ipairs(activeTempParts) do
		if entry.part then
			entry.part:Destroy()
		end
	end
	activeTempParts = {}
end

local function getLivingPlayers()
	local list = {}
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and not ps.downed and player.Character then
			list[#list + 1] = player
		end
	end
	return list
end

local function tempPart(props, lifetime)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Name = props.Name or "EventPart"
	p.Size = props.Size or Vector3.new(1, 1, 1)
	p.Color = props.Color or Color3.fromRGB(20, 20, 20)
	p.Material = if props.Material then Enum.Material[props.Material] else Enum.Material.Neon
	p.Transparency = props.Transparency or 0
	p.CFrame = props.CFrame or CFrame.new()
	p.CastShadow = false
	p.Parent = workspace:FindFirstChild("BlackBorWorld") or workspace
	table.insert(activeTempParts, { part = p, untilTime = os.clock() + lifetime })
	return p
end

-- Очистка просроченных временных деталей.
local function cleanupTemp()
	local now = os.clock()
	for i = #activeTempParts, 1, -1 do
		local entry = activeTempParts[i]
		if now >= entry.untilTime then
			if entry.part then
				entry.part:Destroy()
			end
			if entry.onExpire then
				entry.onExpire()
			end
			table.remove(activeTempParts, i)
		end
	end
end

-- ===== Скримеры =====
function EventService.CanScare()
	if not ctx.match then
		return false
	end
	if ctx.match.scareCount >= Config.Scare.MaxPerMatch then
		return false
	end
	if os.clock() - (ctx.match.lastScareTime or 0) < Config.Scare.MinGapSeconds then
		return false
	end
	return true
end

function EventService.MarkScare()
	if ctx.match then
		ctx.match.scareCount += 1
		ctx.match.lastScareTime = os.clock()
	end
end

-- Силуэт между деревьев: позиция в 45–80 стадах от случайного игрока.
function EventService.RequestSilhouette()
	if not EventService.CanScare() then
		return false
	end
	local players = getLivingPlayers()
	if #players == 0 then
		return false
	end
	local rng = ctx.rng
	local player = players[rng:NextInteger(1, #players)]
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return false
	end
	local angle = rng:NextNumber() * math.pi * 2
	local dist = rng:NextNumber(Config.Scare.MinPlayerDistance, Config.Scare.MinPlayerDistance + 35)
	local pos = hrp.Position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
	pos = Vector3.new(MathUtil.Clamp(pos.X, -300, 300), 0, MathUtil.Clamp(pos.Z, -300, 300))
	pos = Vector3.new(pos.X, 0, pos.Z)

	-- тёмная фигура (простая, исчезает)
	local figure = tempPart({
		Name = "ScareSilhouette",
		Size = Vector3.new(1.6, 8, 1),
		Color = Color3.fromRGB(8, 8, 10),
		Material = "Slate",
		CFrame = CFrame.new(pos + Vector3.new(0, 4, 0)),
	}, 1.7)

	EventService.MarkScare()
	for _, p in pairs(ctx.match.players) do
		if ctx.remotes.ScareEvent and p.Parent then
			ctx.remotes.ScareEvent:FireClient(p, "silhouette", { pos = figure.Position })
		end
	end
	return true
end

-- Глаза в окне деревенского дома.
function EventService.EyesInWindow()
	if not EventService.CanScare() then
		return
	end
	local windows = ctx.world.windows
	local key, win = nil, nil
	-- выбрать случайное окно деревни
	local options = {}
	for k, w in pairs(windows) do
		if k == "house1" or k == "house2" or k == "radioShack" then
			options[#options + 1] = { k, w }
		end
	end
	if #options > 0 then
		local pick = options[ctx.rng:NextInteger(1, #options)]
		key, win = pick[1], pick[2]
	end
	if not win then
		return
	end
	EventService.MarkScare()

	-- две тусклые точки в окне
	local cf = win.CFrame
	tempPart({
		Name = "EyesInWindow",
		Size = Vector3.new(0.22, 0.22, 0.1),
		Color = Color3.fromRGB(190, 196, 178),
		Material = "Neon",
		CFrame = cf * CFrame.new(-0.3, 0.1, -0.15),
	}, 3)
	tempPart({
		Name = "EyesInWindow",
		Size = Vector3.new(0.22, 0.22, 0.1),
		Color = Color3.fromRGB(190, 196, 178),
		Material = "Neon",
		CFrame = cf * CFrame.new(0.3, 0.1, -0.15),
	}, 3)

	for _, p in pairs(ctx.match.players) do
		if ctx.remotes.ScareEvent and p.Parent then
			ctx.remotes.ScareEvent:FireClient(p, "eyes", { windowKey = key })
		end
	end
end

-- Свет в пустом доме (не скример, атмосферное событие).
function EventService.LightInEmptyHouse()
	local windows = ctx.world.windows
	local options = {}
	for k, w in pairs(windows) do
		if k ~= "booth" then
			options[#options + 1] = { k, w }
		end
	end
	if #options == 0 then
		return
	end
	local pick = options[ctx.rng:NextInteger(1, #options)]
	local win = pick[2]
	local original = { color = win.Color, transparency = win.Transparency, material = win.Material }
	win.Color = Color3.fromRGB(255, 214, 150)
	win.Material = Enum.Material.Neon
	win.Transparency = 0.1
	task.delay(4 + ctx.rng:NextNumber() * 3, function()
		if win and win.Parent then
			win.Color = original.color
			win.Material = original.material
			win.Transparency = original.transparency
		end
	end)
end

-- Новые следы рядом с палаткой лагеря.
function EventService.NewTracksNearCamp()
	local info = ctx.world.interact.campTracks
	if not info then
		return
	end
	local rng = ctx.rng
	for i = 1, 5 do
		local pos = info.pos + Vector3.new(rng:NextNumber(-6, 6), 0.06, rng:NextNumber(-6, 6))
		tempPart({
			Name = "FreshTracks",
			Size = Vector3.new(0.7, 0.08, 1.1),
			Color = Color3.fromRGB(38, 30, 22),
			Material = "Mud",
			CFrame = CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0),
		}, 30)
	end
end

-- Сообщение рации с неправильным именем игрока.
function EventService.RadioFakeName()
	local players = getLivingPlayers()
	if #players == 0 then
		return
	end
	local victim = players[ctx.rng:NextInteger(1, #players)]
	local texts = {
		"Вызов всем: " .. victim.Name .. ", ответьте. Повторяю: " .. victim.Name .. ", приём.",
		"База вызывает " .. victim.Name .. ". Вы покинули периметр. Вернитесь немедленно.",
		"Проверка связи. Как вас зовут, " .. victim.Name .. "? Мы не слышим ответ.",
	}
	ctx.services.Signal.SendRadio(nil, texts[ctx.rng:NextInteger(1, #texts)], "fake")
	ctx.match.flags.deception = (ctx.match.flags.deception or 0) + 1
end

-- Метка на карте станции исчезает.
function EventService.MapMarkGone()
	local info = ctx.world.interact.stationMap
	if not (info and info.gui) then
		return
	end
	local label = info.gui:FindFirstChildOfClass("TextLabel")
	if label and label.Text:find("Вышка") then
		label.Text = label.Text:gsub("Вышка — север", "Вышка — ???")
		ctx.services.Signal.SendRadio(nil, "Кажется, на карте станции кто-то стёр отметку вышки...", "lore")
	end
end

-- Голос из пустой рации (редко, пугает, но не мешает целям).
function EventService.RadioVoice()
	local lines = {
		"...идите сюда... тут тихо…",
		"...мы уже близко... держите свет...",
		"...не верьте тем, кто зовёт по имени...",
	}
	ctx.services.Signal.SendRadio(nil, lines[ctx.rng:NextInteger(1, #lines)], "fake")
end

-- Ложный «безопасный дом» — ведёт к концовке «Не тот голос».
function EventService.FireFakeSafehouse()
	if fakeSafehouseSent then
		return
	end
	fakeSafehouseSent = true
	ctx.match.flags.trapArmed = true
	ctx.match.flags.trapDeadline = os.clock() + 240
	ctx.services.Signal.SendRadio(
		nil,
		"Внимание всем вышкам. Точка сбора: радиосарай в старой деревне. Там безопасно. Повторяю: радиосарай, деревня.",
		"fake"
	)
	ctx.match.flags.deception = (ctx.match.flags.deception or 0) + 1
	if ctx.services.Ending then
		ctx.services.Ending.OnTrapArmed()
	end
end

-- Сирена лесопилки (вызов эвакуации).
function EventService.StartSiren()
	local info = ctx.world.interact.towerSawmill
	if info and info.siren then
		info.siren.Color = Color3.fromRGB(255, 60, 40)
	end
	for _, p in pairs(ctx.match.players) do
		if ctx.remotes.ScareEvent and p.Parent then
			ctx.remotes.ScareEvent:FireClient(p, "siren", { duration = 20 })
		end
	end
	task.delay(21, function()
			if info and info.siren and info.siren.Parent then
			info.siren.Color = Color3.fromRGB(150, 60, 50)
		end
	end)
end

-- Подсказка о смотрителе (если ещё не найден).
function EventService.KeeperHint()
	if not (ctx.match.flags.keeperFound == false) then
		return
	end
	local spot = ctx.match.placement and ctx.match.placement.keeperSpot
	if not spot then
		return
	end
	local hints = {
		["village.attic"] = "В радиовещании повисла пауза... будто кто-то шуршит на чердаке.",
		["bunker.bedroom"] = "Из бункера доносится скрип дверцы. Кто-то был внутри.",
		["swamp.shack"] = "На болоте хижина. Там кто-то двигает доски.",
	}
	if hints[spot] then
		ctx.services.Signal.SendRadio(nil, hints[spot], "lore")
	end
end

-- ===== Плановый тик событий =====
function EventService.Update(dt)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	cleanupTemp()

	scheduleTimer -= dt
	if scheduleTimer > 0 then
		return
	end
	scheduleTimer = 18 + ctx.rng:NextNumber() * 14

	local threat = ctx.services.Threat.Get()
	local elapsed = ctx.match.elapsed or 0
	if elapsed < 45 then
		return -- первые секунды — тишина
	end

	-- вероятность события растёт с угрозой
	local chance = 0.22 + threat / 250
	if ctx.rng:NextNumber() > chance then
		return
	end

	local rng = ctx.rng
	local roll = rng:NextNumber()

	if roll < 0.16 then
		EventService.RequestSilhouette()
	elseif roll < 0.26 then
		EventService.EyesInWindow()
	elseif roll < 0.42 then
		EventService.LightInEmptyHouse()
	elseif roll < 0.54 then
		EventService.NewTracksNearCamp()
	elseif roll < 0.68 then
		EventService.RadioFakeName()
	elseif roll < 0.76 then
		EventService.MapMarkGone()
	elseif roll < 0.86 then
		EventService.RadioVoice()
	else
		EventService.KeeperHint()
	end

	-- ложный «безопасный дом» — после вызова помощи/запуска вышек и с конца 6-й минуты
	if (not fakeSafehouseSent) and elapsed > 360 then
		if ctx.match.flags.helpCalled or anyTowerOnline() then
			if (ctx.match.flags.deception or 0) >= 1 or rng:NextNumber() < 0.5 then
				EventService.FireFakeSafehouse()
			end
		end
	end
end

function anyTowerOnline()
	if ctx.services.Tower then
		for _, def in ipairs(Towers.List) do
			if ctx.services.Tower.IsOnline(def.id) then
				return true
			end
		end
	end
	return false
end

return EventService
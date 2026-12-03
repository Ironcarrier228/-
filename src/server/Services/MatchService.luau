--[[
	MatchService.luau
	Машина состояний матча: Lobby -> Countdown -> Running -> Results -> Lobby.
	Телепортация команды, таймер, расчёт и выдача наград (один раз за матч),
	общие рассылки (состояние, тосты, квесты).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local World = require(Shared:WaitForChild("World"))
local Classes = require(Shared:WaitForChild("Classes"))
local Endings = require(Shared:WaitForChild("Endings"))
local Towers = require(Shared:WaitForChild("Towers"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local MatchService = {}

local ctx = nil
local elapsed = 0
local proximityScanTimer = 0
local speedTickTimer = 0
local stateBroadcastTimer = 0

function MatchService.Init(context)
	ctx = context
	ctx.services.Match = MatchService
end

function MatchService.GetState()
	return ctx.match and ctx.match.state or "Lobby"
end

local function newMatchTable()
	return {
		state = "Lobby",
		seed = 0,
		elapsed = 0,
		timeLeft = Config.Match.HardTimeoutSeconds,
		players = {},
		placement = {},
		towers = {},
		flags = {
			journalFound = false,
			powerOn = false,
			helpCalled = false,
			carReady = false,
			trapArmed = false,
			trapDeadline = 0,
			radioJamUntil = 0,
			keeperFound = false,
			keeperEscorted = false,
			recordsFound = 0,
			cluesFound = 0,
			openedShortcut = false,
			bunkerDiscovered = false,
			deception = 0,
		},
		blockages = {},
		scareCount = 0,
		lastScareTime = 0,
		endingId = nil,
	}
end

function MatchService.EnsureLobbyState()
	if not ctx.match then
		ctx.match = newMatchTable()
	end
end

-- ===== Комнаты (1..5): группа игроков лобби, стартующая свой матч =====
local rooms = {}
for i = 1, 5 do
	rooms[i] = { players = {} }
end

function MatchService.RoomOf(player)
	for id, room in pairs(rooms) do
		if room.players[player] then
			return id
		end
	end
	return 1
end

function MatchService.JoinRoom(player, id)
	if type(id) ~= "number" or id < 1 or id > #rooms or id % 1 ~= 0 then
		return false
	end
	for _, room in pairs(rooms) do
		room.players[player] = nil
	end
	rooms[id].players[player] = true
	if ctx and ctx.services.Lobby then
		ctx.services.Lobby.BroadcastLobby()
	end
	return true
end

function MatchService.RoomPlayers(id)
	local list = {}
	local room = rooms[id]
	if not room then
		return list
	end
	for player in pairs(room.players) do
		if player.Parent then
			list[#list + 1] = player
		else
			room.players[player] = nil
		end
	end
	return list
end

function MatchService.RoomCounts()
	local t = {}
	for id, room in pairs(rooms) do
		local n = 0
		for player in pairs(room.players) do
			if player.Parent then
				n += 1
			else
				room.players[player] = nil
			end
		end
		t[id] = n
	end
	return t
end

function MatchService.ForgetPlayer(player)
	for _, room in pairs(rooms) do
		room.players[player] = nil
	end
end

-- ===== Countdown =====
function MatchService.StartCountdown(extraSeconds, roomId)
	if MatchService.GetState() ~= "Lobby" then
		return
	end
	MatchService.EnsureLobbyState()
	local match = ctx.match
	match.state = "Countdown"
	match.pendingRoom = roomId or match.pendingRoom or 1

	local countdown = Config.Match.CountdownSeconds + (extraSeconds or 0)
	MatchService.BroadcastState(countdown)
	task.spawn(function()
		while countdown > 0 and match.state == "Countdown" do
			task.wait(1)
			countdown -= 1
			MatchService.BroadcastState(countdown)
		end
		if match.state == "Countdown" then
			MatchService.StartMatch()
		end
	end)
end

-- ===== Старт матча =====
function MatchService.OnPlayerCharacterAdded(player)
	-- сброс состояния при респавне/входе (например, после bleedout)
	local match = ctx.match
	if not match then
		return
	end
	local ps = match.players and match.players[player]
	if not ps then
		return
	end
	ps.downed = false
	ps.bleedoutEnd = 0
	ps.boarded = false
	ps.noiseHoldUntil = 0
	local char = player.Character
	local hum = char and char:FindFirstChild("Humanoid")
	if hum then
		hum:SetAttribute("Downed", false)
		hum.WalkSpeed = Config.Movement.WalkSpeed
		hum.JumpPower = 50
	end
end

function MatchService.StartMatch()
	local match = newMatchTable()
	match.state = "Running"
	match.seed = math.random(1, 2 ^ 31 - 1)
	ctx.rng = Random.new(match.seed)
	ctx.match = match
	elapsed = 0

	-- игроки запущенной комнаты и их классы
	local roomId = match.pendingRoom or 1
	local roomPlayers = MatchService.RoomPlayers(roomId)
	Log.Info("match.start", "Match started, seed=%d, room=%d, players=%d", match.seed, roomId, #roomPlayers)

	for _, player in ipairs(roomPlayers) do
		local profile = ctx.services.Data.Get(player)
		local classId = profile and profile.equippedClass or nil
		local classDef = Classes.Get(classId)
		match.players[player] = {
			class = classId or Classes.FreeId,
			classDef = classDef,
			ready = true,
			downed = false,
			bleedoutEnd = 0,
			invulnUntil = 0,
			charges = Config.Flashlight.ChargesAtStart,
			flashlightOn = false,
			chargeElapsed = 0,
			inventory = { medkit = 1 },
			flags = { hasFuel = false, hasPart = false, hasJournal = false },
			clues = 0,
			records = 0,
			rescues = 0,
			abilityUses = {},
			noiseHoldUntil = 0,
			boarded = false,
			leftBehind = false,
			rewarded = false,
		}
	end

	-- при респавне во время матча сбрасываем downed/скорость
	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterAdded:Connect(function()
			MatchService.OnPlayerCharacterAdded(player)
		end)
	end

	-- точка спавна матча
	if ctx.world and ctx.world.matchSpawn then
		ctx.world.matchSpawn.Enabled = true
	end
	if ctx.world and ctx.world.lobby and ctx.world.lobby.spawn then
		ctx.world.lobby.spawn.Enabled = false
	end
	if ctx.world and ctx.world.respawnSpawn then
		ctx.world.respawnSpawn.Enabled = true
	end

	-- телепортация команды
	local spawnPos = World.MatchSpawn
	local index = 0
	for player in pairs(match.players) do
		index += 1
		local char = player.Character
		if char then
			local offset = Vector3.new((index % 3 - 1) * 4, 0, math.floor(index / 3) * 4)
			local ok, err = pcall(function()
				char:PivotTo(CFrame.new(spawnPos + offset))
			end)
			if not ok then
				Log.Error("match.teleport", "Teleport failed: %s", tostring(err))
			end
		end
	end

	-- рандомизация мира (поваленные деревья меняют безопасные маршруты)
	ctx.services.Map.ApplyMatchRandomization(ctx)

	-- запуск сервисов матча
	ctx.services.Threat.StartMatch()
	ctx.services.Quest.StartMatch()
	ctx.services.Tower.StartMatch()
	ctx.services.Item.StartMatch(ctx.rng)
	ctx.services.Rescue.StartMatch()
	ctx.services.Event.StartMatch()
	ctx.services.Keeper.StartMatch()
	ctx.services.Signal.StartMatch()
	ctx.services.Ending.StartMatch()
	ctx.services.Ability.StopMatch()

	MatchService.BroadcastState(Config.Match.HardTimeoutSeconds)
	ctx.services.Match.BroadcastToast(nil,
		"Бор принял вас. Найдите дневник смотрителей. Фонарь берегите: свет его привлекает.", "lore", 8)

	MatchService.StartLoop()
end

-- ===== Главный цикл матча =====
function MatchService.StartLoop()
	task.spawn(function()
		local last = os.clock()
		while ctx.match and ctx.match.state == "Running" do
			local t = os.clock()
			local dt = MathUtil.Clamp(t - last, 0, 0.5)
			last = t
			elapsed += dt
			ctx.match.elapsed = elapsed
			ctx.match.timeLeft = math.max(0, Config.Match.HardTimeoutSeconds - elapsed)

			-- авторитарная скорость: клиент лишь выражает намерение (атрибуты)
			speedTickTimer -= dt
			if speedTickTimer <= 0 then
				speedTickTimer = 0.5
				for player in pairs(ctx.match.players) do
					if player.Parent then
						local ps = ctx.match.players[player]
						local char = player.Character
						local hum = char and char:FindFirstChild("Humanoid")
						if hum and not ps.downed and not ps.boarded then
							local crouching = player:GetAttribute("Crouching") == true
							local wantSprint = player:GetAttribute("WantSprint") == true
							-- выносливость считает сервер (HUD читает атрибут Stamina)
							local mv = Config.Movement
							local stamina = ps.stamina or mv.StaminaMax
							local moving = hum.MoveDirection.Magnitude > 0.1
							if wantSprint and not crouching and moving then
								stamina -= mv.SprintDrainPerSec * 0.5
							else
								stamina += mv.StaminaRegenPerSec * 0.5
							end
							if stamina <= mv.FatigueAt then
								ps.fatigued = true
							elseif stamina >= mv.RecoverAt then
								ps.fatigued = false
							end
							if stamina < 0 then
								stamina = 0
							elseif stamina > mv.StaminaMax then
								stamina = mv.StaminaMax
							end
							ps.stamina = stamina
							hum:SetAttribute("Stamina", stamina / mv.StaminaMax)
							if crouching then
								hum.WalkSpeed = mv.CrouchSpeed
							elseif wantSprint and not ps.fatigued then
								hum.WalkSpeed = mv.SprintSpeed
							else
								hum.WalkSpeed = mv.WalkSpeed
							end
						end
					end
				end
			end

			-- сервисы
			local ok, err = pcall(function()
				ctx.services.Threat.Update(dt)
				ctx.services.Threat.ScanPlayers(dt)
				ctx.services.Monster.Update(dt)
				ctx.services.Rescue.Update(dt)
				ctx.services.Event.Update(dt)
				ctx.services.Ending.Update(dt)
				ctx.services.Keeper.Update(dt)
			end)
			if not ok then
				Log.Error("match.loop", "Update error: %s", tostring(err))
			end

			-- близость/квест-проверки раз в 2 секунды
			proximityScanTimer -= dt
			if proximityScanTimer <= 0 then
				proximityScanTimer = 2
				for player in pairs(ctx.match.players) do
					if player.Parent then
						local ps = ctx.match.players[player]
						if not ps.downed then
							ctx.services.Quest.CheckProximity(player)
						end
					end
				end
			end

			-- рассылка состояния раз в 5 секунд
			stateBroadcastTimer -= dt
			if stateBroadcastTimer <= 0 then
				stateBroadcastTimer = 5
				MatchService.BroadcastState(ctx.match.timeLeft)
			end

			-- жёсткий таймаут: эвакуационное окно закрылось
			if ctx.match.timeLeft <= 0 then
				ctx.services.Ending.Resolve("failed", nil, "вышло время")
				break
			end

			task.wait(0.25)
		end
	end)
end

-- ===== Завершение матча =====
function MatchService.FinishMatch(endingId, byPlayer)
	local match = ctx.match
	if not match or match.state ~= "Running" then
		return
	end
	match.state = "Results"
	match.endingId = endingId

	MatchService.StopMatchServices()

	-- награды
	MatchService.CalculateAndGrantRewards(endingId, byPlayer)

	MatchService.BroadcastState(0)
	MatchService.BroadcastToast(nil,
		(MatchService.GetEndingTitle(endingId)) .. " Матч завершён.", "info", 8)

	-- возврат в лобби
	task.delay(Config.Match.PostMatchLobbySeconds, function()
		MatchService.ReturnToLobby()
	end)
end

function MatchService.StopMatchServices()
	ctx.services.Channel.InterruptAll()
	ctx.services.Monster.StopMatch()
	ctx.services.Ending.StopMatch()
	ctx.services.Keeper.StopMatch()
	ctx.services.Item.StopMatch()
	ctx.services.Tower.StopMatch()
	ctx.services.Event.StopMatch()
	ctx.services.Rescue.StopMatch()
	ctx.services.Quest.StopMatch()
	ctx.services.Signal.StopMatch()
	ctx.services.Threat.StartMatch() -- сброс угроз
	ctx.services.Map.ClearMatchDynamic(ctx)
end

function MatchService.GetEndingTitle(endingId)
	local ending = Endings.ById[endingId] or Endings.Failed
	return "«" .. ending.title .. "»"
end

-- ===== Награды =====
function MatchService.CalculateAndGrantRewards(endingId, byPlayer)
	local match = ctx.match
	local progress = ctx.services.Quest.GetTeamProgress()
	local towersOnline = 0
	for _, def in ipairs(Towers.List) do
		if match.towers[def.id] and match.towers[def.id].online then
			towersOnline += 1
		end
	end

	for player, ps in pairs(match.players) do
		if not ps.rewarded then
			ps.rewarded = true
			if player.Parent then
				local lines = {}
				local total = 0
				local function add(text, amount)
					lines[#lines + 1] = { text = text, amount = amount }
					total += amount
				end

				add("Участие в матче", Config.Rewards.MatchBase)
				if progress.mainDone > 0 then
					add("Задания команды (" .. progress.mainDone .. "/" .. progress.mainTotal .. ")", progress.mainDone * Config.Rewards.ObjectiveBonus)
				end
				if towersOnline > 0 then
					add("Вышки в строю (" .. towersOnline .. ")", towersOnline * Config.Rewards.TowerOnlineBonus)
				end
				if ps.clues > 0 then
					add("Улики (" .. ps.clues .. ")", ps.clues * Config.Rewards.ClueBonus)
				end
				if ps.records > 0 then
					add("Записи бункера (" .. ps.records .. ")", ps.records * Config.Rewards.RecordBonus)
				end
				if ps.rescues > 0 then
					add("Спасения товарищей (" .. ps.rescues .. ")", ps.rescues * Config.Rewards.RescueBonus)
				end
				if endingId ~= Endings.FailedId and not ps.leftBehind then
					add("Концовка " .. MatchService.GetEndingTitle(endingId), Config.Rewards.EndingBonus)
				end

				-- жетоны: шанс за улики + серия матчей
				local tokensEarned = 0
				for _ = 1, ps.clues do
					if ctx.rng:NextNumber() < Config.Rewards.TokenChancePerClue then
						tokensEarned += 1
					end
				end
				local profile = ctx.services.Data.Get(player)
				if profile then
					local since = profile.stats.matchesSinceToken or 0
					if since + 1 >= Config.Rewards.TokenPerMatches then
						tokensEarned += 1
						ctx.services.Data.ConsumeMatchesSinceToken(player)
					end
				end

				-- выдача
				ctx.services.Data.AddCurrency(player, total, "match:" .. tostring(endingId))
				if tokensEarned > 0 then
					ctx.services.Data.AddTokens(player, tokensEarned, "match")
					lines[#lines + 1] = { text = "Жетоны спасения", amount = tokensEarned }
				end
				if ps.clues > 0 then
					ctx.services.Data.AddClueStat(player, ps.clues)
				end
				if ps.rescues > 0 then
					ctx.services.Data.AddRescueStat(player, ps.rescues)
				end
				ctx.services.Data.RecordMatch(player, endingId)

				match.rewardLines = match.rewardLines or {}
				match.rewardLines[player] = lines
			end
		end
	end
	match.totals = {
		towersOnline = towersOnline,
		mainDone = progress.mainDone,
		mainTotal = progress.mainTotal,
		endingId = endingId,
	}
end
function MatchService.GetRewardLines()
	local match = ctx.match or {}
	return match.rewardLines or {}, match.totals or {}
end

-- ===== Возврат в лобби =====
function MatchService.ReturnToLobby()
	local match = ctx.match
	if match and match.state ~= "Results" and match.state ~= "Running" then
		return
	end

	-- телепорт в лобби
	if ctx.world and ctx.world.lobby then
		if ctx.world.lobby.spawn then
			ctx.world.lobby.spawn.Enabled = true
		end
		if ctx.world.matchSpawn then
			ctx.world.matchSpawn.Enabled = false
		end
		if ctx.world.respawnSpawn then
			ctx.world.respawnSpawn.Enabled = false
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		if char then
			local hum = char:FindFirstChild("Humanoid")
			if hum then
				hum:SetAttribute("Downed", false)
				hum:SetAttribute("Boarded", false)
				hum.WalkSpeed = Config.Movement.WalkSpeed
				hum.JumpPower = 50
			end
			pcall(function()
				char:PivotTo(World.LobbySpawn + Vector3.new(math.random(-6, 6), 0, math.random(-6, 6)))
			end)
		end
	end

	-- сброс состояния матча в лобби
	ctx.match = newMatchTable()
	elapsed = 0
	if ctx.services.Lobby then
		ctx.services.Lobby.OnLobbyReset()
	end
	MatchService.BroadcastState(0)
end

-- ===== Рассылки =====
function MatchService.BroadcastState(timeLeft)
	if not ctx.remotes.MatchState then
		return
	end
	local state = MatchService.GetState()
	local phaseText = "Сбор в лобби"
	if state == "Countdown" then
		phaseText = "Выход в бор: " .. tostring(math.ceil(timeLeft or 0))
	elseif state == "Running" then
		if ctx.match and ctx.match.flags.carReady then
			phaseText = "Эвакуация: машина у въезда"
		elseif ctx.match and ctx.match.flags.helpCalled then
			phaseText = "Помощь вызвана"
		else
			phaseText = "Исследование парка"
		end
	elseif state == "Results" then
		phaseText = "Матч завершён"
	end
	-- во время матча состояние получают только игроки запущенной комнаты:
	-- остальные комнаты остаются в лобби-состоянии клиента
	local audience = nil
	local match = ctx.match
	if (state == "Countdown" or state == "Running" or state == "Results")
		and match and match.pendingRoom then
		audience = MatchService.RoomPlayers(match.pendingRoom)
	end
	if audience then
		for _, player in ipairs(audience) do
			if player.Parent then
				ctx.remotes.MatchState:FireClient(player, state, phaseText, math.floor(timeLeft or 0))
			end
		end
	else
		ctx.remotes.MatchState:FireClients(state, phaseText, math.floor(timeLeft or 0))
	end
end

function MatchService.BroadcastToast(player, text, kind, duration)
	if not ctx.remotes.Toast then
		return
	end
	if player then
		if player.Parent then
			ctx.remotes.Toast:FireClient(player, text, kind or "info", duration or 4)
		end
	else
		ctx.remotes.Toast:FireClients(text, kind or "info", duration or 4)
	end
end

function MatchService.BroadcastQuests()
	if not ctx.remotes.QuestsUpdate then
		return
	end
	ctx.remotes.QuestsUpdate:FireClients(ctx.services.Quest.GetSnapshot())
end

-- Игрок вышел во время матча.
function MatchService.OnPlayerRemoving(player)
	if ctx.match and ctx.match.state == "Running" then
		ctx.match.players[player] = nil
		-- если никого не осталось — провал
		local remaining = 0
		for _ in pairs(ctx.match.players) do
			remaining += 1
		end
		if remaining == 0 then
			ctx.services.Ending.Resolve("failed", nil, "команда потеряна")
		end
	end
end

return MatchService
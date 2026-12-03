--[[
	QuestService.luau
	Ведёт состояние заданий матча: основная цепочка + побочные цели.
	Сервер — единственный источник истины: клиент только отображает snapshot.
	Этапы завершаются по игровым событиям (находки, вышки, вызов помощи...).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Quests = require(Shared:WaitForChild("Quests"))
local Config = require(Shared:WaitForChild("Config"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local QuestService = {}

local ctx = nil
local state = nil -- активное состояние заданий матча

function QuestService.Init(context)
	ctx = context
	ctx.services.Quest = QuestService
	ctx.signals.QuestChanged = Signal.new()
end

function QuestService.StartMatch()
	state = {
		main = {},
		side = {},
		order = 0,
	}
	QuestService.CreateGeneratorPrompt()
	for _, def in ipairs(Quests.MainChain) do
		state.main[def.id] = {
			id = def.id,
			title = def.title,
			hint = def.hint,
			stages = {},
			status = "locked", -- locked | active | done
		}
		for _, st in ipairs(def.stages) do
			table.insert(state.main[def.id].stages, { id = st.id, text = st.text, done = false })
		end
	end
	state.main[Quests.MainChain[1].id].status = "active"

	for _, def in ipairs(Quests.SideQuests) do
		state.side[def.id] = {
			id = def.id,
			title = def.title,
			hint = def.hint,
			stages = {},
			visible = not def.hidden,
		}
		for _, st in ipairs(def.stages) do
			table.insert(state.side[def.id].stages, { id = st.id, text = st.text, done = false })
		end
	end
	QuestService.Broadcast()
end

local darkRoomWarned = {} -- [player] = { [roomId] = true }

function QuestService.StopMatch()
	darkRoomWarned = {}
	if state and state.generatorPrompt then
		state.generatorPrompt:Destroy()
	end
	state = nil
end

-- ===== Генератор станции (задание «Электричество») =====
function QuestService.CreateGeneratorPrompt()
	local interact = ctx.world and ctx.world.interact
	local genInfo = interact and interact.generator
	if not (genInfo and genInfo.part) then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Запустить генератор"
	prompt.ObjectText = "Генератор станции"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = genInfo.part
	prompt.Triggered:Connect(function(player)
		QuestService.OnGeneratorAttempt(player)
	end)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	state.generatorPrompt = prompt
end

function QuestService.OnGeneratorAttempt(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	if ctx.match.flags.powerOn then
		return
	end
	if not ps.flags.hasFuel then
		ctx.services.Match.BroadcastToast(player, "Генератор сухой. Нужна канистра топлива.", "error", 5)
		return
	end
	if ctx.services.Channel.IsActive(player) then
		return
	end

	local genInfo = ctx.world.interact.generator
	local duration = Config.Tower.PowerChannelTime
	if ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.repairSpeedMultiplier then
		duration = duration / ps.classDef.modifiers.repairSpeedMultiplier
	end

	local ok, err = ctx.services.Channel.Start(player, {
		duration = duration,
		text = "Запуск генератора...",
		anchor = genInfo.pos,
		anchorRadius = 5,
		tag = "generator",
		onDone = function()
			ps.flags.hasFuel = false
			ctx.match.flags.powerOn = true
			if genInfo.part then
				-- лампа генераторной загорается
				local light = ctx.world.interact.generatorLight
				if light then
					light.Brightness = 0.8
				end
			end
			QuestService.OnPowerOn(player)
			ctx.services.Match.BroadcastToast(nil, "Генератор станции работает. Свет есть — но он заметен издалека.", "success", 6)
			ctx.services.Threat.ReportNoise(genInfo.pos, 0.5, player)
		end,
	})
	if not ok then
		ctx.services.Match.BroadcastToast(player, err or "Сейчас нельзя.", "error")
	end
end

-- ===== Проверка близости: бункер открыт, машина достигнута =====
-- Предупреждение о тёмном помещении: короткая атмосферная реплика +
-- лёгкий рост интереса (лес чувствует, что пришёл в его комнату).

local DARK_ROOMS = {
	{ id = "bunker", radius = 22, text = "Ступени вниз уходят в темноту. Возьми фонарь — но помни, чем больше света, тем лес заметнее." },
	{ id = "attic", radius = 16, text = "Сквозь доски тянет холодом. На чердаке темно, и пыли здесь не место." },
	{ id = "warehouse", radius = 18, text = "Внутри лесопилки сумрачно даже днём. Станки молчат, но бор — нет." },
}

function QuestService.CheckDarkRoomWarning(player, position)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local warned = darkRoomWarned[player]
	if not warned then
		warned = {}
		darkRoomWarned[player] = warned
	end
	local spots = ctx.world and ctx.world.spots
	if not spots then
		return
	end
	local roomAnchors = {
		bunker = ctx.world.interact and ctx.world.interact.bunker and ctx.world.interact.bunker.pos,
		attic = spots["village.attic"] and spots["village.attic"].pos,
		warehouse = spots["sawmill.warehouse"] and spots["sawmill.warehouse"].pos,
	}
	for _, room in ipairs(DARK_ROOMS) do
		local anchor = roomAnchors[room.id]
		if anchor and not warned[room.id] then
			if (position - anchor).Magnitude < room.radius then
				warned[room.id] = true
				ctx.services.Match.BroadcastToast(player, room.text, "warn", 6)
				ctx.services.Threat.Add(4)
			end
		end
	end
end

function QuestService.CheckProximity(player)
	if not (ctx.match and ctx.match.state == "Running" and state) then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or not player.Character then
		return
	end
	local hrp = player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local interact = ctx.world.interact

	if not ctx.match.flags.bunkerDiscovered and interact.bunker then
		if (hrp.Position - interact.bunker.pos).Magnitude < 30 then
			ctx.match.flags.bunkerDiscovered = true
			QuestService.OnBunkerDiscovered()
			ctx.services.Match.BroadcastToast(player, "Бетонный короб за соснами... Это бункер архива. Внутри тихо.", "lore", 6)
		end
	end

	-- Тёмные комнаты: атмосферное предупреждение заранее (один раз на игрока).
	QuestService.CheckDarkRoomWarning(player, hrp.Position)

	if ctx.match.flags.carReady and not ps.boarded then
		local car = interact.car
		if car and (hrp.Position - car.pos).Magnitude < 28 then
			QuestService.OnCarReached(player)
		end
	end
end

-- Отметить этап выполненным (автоматически активирует следующее задание).
function QuestService.MarkStage(questId, stageId)
	if not state then
		return
	end
	local quest = state.main[questId] or state.side[questId]
	if not quest then
		Log.Warn("quest.mark", "Unknown quest %s", tostring(questId))
		return
	end
	for _, st in ipairs(quest.stages) do
		if st.id == stageId and not st.done then
			st.done = true
		end
	end
	-- все этапы выполнены?
	local allDone = true
	for _, st in ipairs(quest.stages) do
		if not st.done then
			allDone = false
			break
		end
	end
	if allDone and quest.status ~= "done" then
		quest.status = "done"
		QuestService.AdvanceMain()
	end
	QuestService.Broadcast()
end

-- Перейти к следующему активному основному заданию.
function QuestService.AdvanceMain()
	if not state then
		return
	end
	for _, def in ipairs(Quests.MainChain) do
		local q = state.main[def.id]
		if q.status ~= "done" then
			q.status = "active"
			return
		end
	end
end

-- Активная цель (для компаса/пеленга): возвращает {questId, stageId} или nil.
function QuestService.GetActiveTarget()
	if not state then
		return nil
	end
	for _, def in ipairs(Quests.MainChain) do
		local q = state.main[def.id]
		if q.status == "active" then
			for _, st in ipairs(q.stages) do
				if not st.done then
					return { questId = def.id, stageId = st.id }
				end
			end
		end
	end
	return nil
end

-- Счётчики прогресса для наград (использует MatchService).
function QuestService.GetTeamProgress()
	if not state then
		return { mainDone = 0, mainTotal = 0 }
	end
	local done, total = 0, 0
	for _, def in ipairs(Quests.MainChain) do
		total += 1
		if state.main[def.id].status == "done" then
			done += 1
		end
	end
	return { mainDone = done, mainTotal = total }
end

-- ===== Событийные хуки (вызываются другими сервисами) =====

function QuestService.OnJournalFound(player)
	if not (ctx.match and ctx.match.flags) then
		return
	end
	if ctx.match.flags.journalFound then
		return
	end
	ctx.match.flags.journalFound = true
	QuestService.MarkStage("journal", "find_journal")
	QuestService.SendRadioFlavor(Quests.JournalText)
end

function QuestService.OnFuelFound(player)
	QuestService.MarkStage("power", "find_fuel")
end

function QuestService.OnPowerOn(player)
	QuestService.MarkStage("power", "start_generator")
end

function QuestService.OnPartFound(player)
	QuestService.MarkStage("part", "find_part")
end

function QuestService.OnPartInstalled(towerId, player)
	QuestService.MarkStage("part", "install_part")
end

function QuestService.OnPanelReached(towerId, player)
	QuestService.MarkStage("tune", "reach_panel")
end

function QuestService.OnSignalTuned(towerId, player)
	QuestService.MarkStage("tune", "tune_signal")
end

function QuestService.OnHelpCalled(player)
	QuestService.MarkStage("call", "call_help")
end

function QuestService.OnCarReached(player)
	QuestService.MarkStage("escape", "reach_car")
end

function QuestService.OnCarBoarded(player)
	QuestService.MarkStage("escape", "board_car")
end

function QuestService.OnClueFound(player)
	local ps = ctx.match.players[player]
	if not ps then
		return
	end
	ps.clues += 1
	ctx.match.flags.cluesFound = (ctx.match.flags.cluesFound or 0) + 1
	if state and state.side.clues then
		state.side.clues.stages[1].text = string.format(
			"Соберите улики (%d/%d)",
			ctx.match.flags.cluesFound,
			Config.Quests.CluesTotal
		)
	end
	QuestService.Broadcast()
end

function QuestService.OnRecordFound(player)
	local ps = ctx.match.players[player]
	if not ps then
		return
	end
	ps.records += 1
	ctx.match.flags.recordsFound = (ctx.match.flags.recordsFound or 0) + 1
	if state and state.side.records then
		state.side.records.stages[1].text = string.format(
			"Найдите записи в бункере (%d/%d)",
			ctx.match.flags.recordsFound,
			Config.Quests.RecordsNeeded
		)
		if not state.side.records.visible then
			state.side.records.visible = true
		end
	end
	-- бункер открыт — показываем побочку
	if state and state.side.records and not state.side.records.visible then
		state.side.records.visible = true
	end
	QuestService.Broadcast()
end

function QuestService.OnBunkerDiscovered()
	if state and state.side.records then
		state.side.records.visible = true
		QuestService.Broadcast()
	end
end

function QuestService.OnKeeperFound(player)
	ctx.match.flags.keeperFound = true
	if state and state.side.keeper then
		state.side.keeper.visible = true
		state.side.keeper.stages[1].done = true
		state.side.keeper.stages[1].text = "Смотритель найден"
		QuestService.MarkStage("keeper", "find_keeper")
	end
	QuestService.Broadcast()
end

function QuestService.OnKeeperEscorted(player)
	ctx.match.flags.keeperEscorted = true
	QuestService.MarkStage("keeper", "escort_keeper")
end

-- Рация с сюжетным сообщением (используется как подача текста, не задание).
function QuestService.SendRadioFlavor(text)
	if ctx.services.Signal then
		ctx.services.Signal.SendRadio(nil, text, "lore")
	end
end

-- Snapshot для клиента.
function QuestService.GetSnapshot()
	if not state then
		return { main = {}, side = {} }
	end
	local function packQuest(q)
		local stages = {}
		for _, st in ipairs(q.stages) do
			stages[#stages + 1] = { id = st.id, text = st.text, done = st.done }
		end
		return {
			id = q.id,
			title = q.title,
			hint = q.hint,
			status = q.status or "active",
			visible = q.visible ~= false,
			stages = stages,
		}
	end
	local main = {}
	for _, def in ipairs(Quests.MainChain) do
		main[#main + 1] = packQuest(state.main[def.id])
	end
	local side = {}
	for _, def in ipairs(Quests.SideQuests) do
		local q = state.side[def.id]
		if q.visible then
			side[#side + 1] = packQuest(q)
		end
	end
	return { main = main, side = side }
end

function QuestService.Broadcast()
	if ctx.services.Match then
		ctx.services.Match.BroadcastQuests()
	end
end

return QuestService
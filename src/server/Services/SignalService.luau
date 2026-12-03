--[[
	SignalService.luau
	Командные сигналы и рация:
	- быстрые сигналы («Сюда», «Нужна батарейка», «Монстр рядом», «Подожди», «Нашёл предмет»)
	  с серверными кулдаунами;
	- сообщения рации (включая ложные — см. EventService) с помехами при глушении;
	- пеленг для Радиста (точный) и отметка следов для Следопыта (командная);
	- риск: рядом с монстром рация Радиста может давать ложный пеленг.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Signals = require(Shared:WaitForChild("Signals"))
local World = require(Shared:WaitForChild("World"))
local Towers = require(Shared:WaitForChild("Towers"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))

local SignalService = {}

local ctx = nil
local lastPerPlayer = {} -- [player] = os.clock
local lastGlobal = 0

function SignalService.Init(context)
	ctx = context
	ctx.services.Signal = SignalService
end

function SignalService.StartMatch()
	lastPerPlayer = {}
	lastGlobal = 0
end

function SignalService.StopMatch()
	lastPerPlayer = {}
	lastGlobal = 0
end

-- ===== Командные сигналы =====
function SignalService.SendSignal(player, signalId)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local def = Signals.ById[signalId]
	if not def then
		return
	end
	local ps = ctx.match.players[player]
	if not ps then
		return
	end
	local t = os.clock()
	if (lastPerPlayer[player] or 0) + Signals.Cooldowns.PerPlayer > t then
		return
	end
	if lastGlobal + Signals.Cooldowns.Global > t then
		return
	end
	lastPerPlayer[player] = t
	lastGlobal = t

	for _, target in pairs(ctx.match.players) do
		if ctx.remotes.SignalBroadcast and target.Parent then
			ctx.remotes.SignalBroadcast:FireClient(target, player.Name, signalId, def.color)
		end
	end
end

-- ===== Рация =====
function SignalService.SendRadio(player, text, kind)
	if not ctx.match then
		return
	end
	local jammed = (ctx.match.flags.radioJamUntil or 0) > os.clock()
	local fromName = player and player.Name or nil
	for _, target in pairs(ctx.match.players) do
		if ctx.remotes.RadioMessage and target.Parent then
			ctx.remotes.RadioMessage:FireClient(target, text, kind or "lore", fromName, jammed)
		end
	end
end

-- ===== Пеленг к активной цели =====
-- Позиция активной цели по этапу задания.
function SignalService.GetObjectivePos()
	if not (ctx.match and ctx.match.state == "Running") then
		return nil, nil
	end
	local target = ctx.services.Quest.GetActiveTarget()
	if not target then
		return nil, nil
	end
	local placement = ctx.match.placement or {}
	local interact = ctx.world.interact
	local pos = nil
	local label = nil

	local function spotPos(key)
		local s = key and ctx.world.spots[key]
		return s and s.pos or nil
	end

	if target.stageId == "find_journal" then
		pos = spotPos(placement.journal)
		label = "дневник"
	elseif target.stageId == "find_fuel" then
		pos = spotPos(placement.fuel)
		label = "топливо"
	elseif target.stageId == "start_generator" then
		pos = interact.generator and interact.generator.pos
		label = "генератор"
	elseif target.stageId == "find_part" then
		pos = spotPos(placement.part)
		label = "деталь"
	elseif target.stageId == "install_part" or target.stageId == "reach_panel" or target.stageId == "tune_signal" then
		pos = interact.towerMain and interact.towerMain.panel and interact.towerMain.panel.pos
		label = "вышка"
	elseif target.stageId == "call_help" then
		-- любая вышка с вызовом помощи
		for _, def in ipairs(Towers.List) do
			if def.effects.callForHelp and ctx.services.Tower.IsOnline(def.id) then
				pos = ctx.world.interact[def.id] and ctx.world.interact[def.id].panel and ctx.world.interact[def.id].panel.pos
				label = def.name
				break
			end
		end
		if not pos then
			pos = interact.towerMain and interact.towerMain.panel and interact.towerMain.panel.pos
			label = "вышка"
		end
	elseif target.stageId == "reach_car" or target.stageId == "board_car" then
		pos = World.CarPos
		label = "машина"
	end
	return pos, label
end

-- Точный пеленг для Радиста; ложный — если монстр рядом.
function SignalService.RequestBearing(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end

	local pos, label = SignalService.GetObjectivePos()
	if not pos then
		if ctx.remotes.ObjectiveUpdate and player.Parent then
			ctx.remotes.ObjectiveUpdate:FireClient(player, nil, nil, nil)
		end
		return
	end

	local bearing = MathUtil.BearingDeg(hrp.Position, pos)
	local distance = MathUtil.Dist2D(hrp.Position, pos)

	-- риск Радиста: монстр рядом — рация врёт
	local monsterPos = ctx.services.Monster.GetRootPosition and ctx.services.Monster.GetRootPosition()
	if monsterPos then
		local md = MathUtil.Dist2D(hrp.Position, monsterPos)
		if md < 60 then
			local towardMonster = MathUtil.BearingDeg(hrp.Position, monsterPos)
			bearing = MathUtil.RoundTo(towardMonster + (ctx.rng:NextNumber() - 0.5) * 50, 15)
			distance = MathUtil.Dist2D(hrp.Position, monsterPos)
		end
	end

	if ctx.remotes.ObjectiveUpdate and player.Parent then
		ctx.remotes.ObjectiveUpdate:FireClient(player, label, MathUtil.RoundTo(bearing, 15), math.floor(distance / 5) * 5)
	end
end

-- Способность Следопыта: отметить направление команды на 12 секунд.
function SignalService.MarkTracksForTeam(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local pos, label = SignalService.GetObjectivePos()
	if not pos then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local bearing = MathUtil.BearingDeg(hrp.Position, pos)
	local distance = MathUtil.Dist2D(hrp.Position, pos)
	for _, target in pairs(ctx.match.players) do
		if ctx.remotes.ObjectiveUpdate and target.Parent then
			ctx.remotes.ObjectiveUpdate:FireClient(target, label, MathUtil.RoundTo(bearing, 10), math.floor(distance / 10) * 10)
		end
	end
	task.delay(12, function()
		for _, target in pairs(ctx.match.players) do
			if ctx.remotes.ObjectiveUpdate and target.Parent then
				ctx.remotes.ObjectiveUpdate:FireClient(target, nil, nil, nil)
			end
		end
	end)
end

return SignalService
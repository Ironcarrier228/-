--[[
	EndingService.luau
	Концовки матча и эвакуация. Все концовки привязаны к реально выполненным
	условиям; ни одна не зависит от платного класса или Robux.

	«Сигнал принят»   — вызвана помощь (вышка/сирена), команда добралась до машины.
	«Один остаётся»   — пока машина едет, кто-то удерживает механизм станции
	                   (механизм доступен, если станция запитана).
	«Не тот голос»    — команда отвечает на ложную рацию в радиосарае деревни.
	«Тишина в эфире»  — 3 записи бункера + настройка старой частоты в бункере.
	«Лесной долг»     — смотритель найдён и выведен к скрытым воротам (KeeperService).
	Провал            — все пали / таймаут без эвакуации.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local Endings = require(Shared:WaitForChild("Endings"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local EndingService = {}

local ctx = nil
local resolved = false
local carPrompt = nil
local mechanismPrompt = nil
local bunkerPrompt = nil
local trapPrompt = nil
local departTimer = 0

local function toast(player, text, kind, dur)
	if ctx.remotes.Toast and player and player.Parent then
		ctx.remotes.Toast:FireClient(player, text, kind or "info", dur or 4)
	end
end

local function toastTeam(text, kind, dur)
	if ctx.services.Match then
		ctx.services.Match.BroadcastToast(nil, text, kind or "info", dur or 5)
	end
end

function EndingService.Init(context)
	ctx = context
	ctx.services.Ending = EndingService
end

function EndingService.StartMatch()
	resolved = false
	departTimer = 0
	EndingService.CreatePrompts()
end

function EndingService.StopMatch()
	EndingService.RemovePrompts()
end

local function makePrompt(part, actionText, objectText, maxDist, onTrigger)
	if not part then
		return nil
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = maxDist or 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = part
	prompt.Triggered:Connect(onTrigger)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	return prompt
end

function EndingService.CreatePrompts()
	EndingService.RemovePrompts()
	local interact = ctx.world.interact

	-- машина эвакуации
	local car = interact.car
	if car then
		carPrompt = makePrompt(car.seat, "Сесть в машину", "Машина эвакуации", 12, function(player)
			EndingService.OnBoardCar(player)
		end)
	end

	-- механизм станции («Один остаётся»)
	if interact.mechanism then
		mechanismPrompt = makePrompt(interact.mechanism.part, "Удержать механизм", "Механизм станции", 9, function(player)
			EndingService.OnHoldMechanism(player)
		end)
		-- до evac-фазы механизм неактивен: промпт висит, но обработчик проверяет условия
	end

	-- радиостанция бункера («Тишина в эфире»)
	if interact.bunkerRadio then
		bunkerPrompt = makePrompt(interact.bunkerRadio.part, "Настроить старую частоту", "Радиостанция бункера", 9, function(player)
			EndingService.OnBunkerRadio(player)
		end)
	end

	-- радиосарай деревни (ловушка «Не тот голос») — промпт появится при trapArmed
	if interact.villageRadio then
		trapPrompt = makePrompt(interact.villageRadio.part, "Ответить на вызов", "Рация", 9, function(player)
			EndingService.OnTrapRadio(player)
		end)
		trapPrompt.Enabled = false
	end
end

function EndingService.RemovePrompts()
	for _, prompt in ipairs({ carPrompt, mechanismPrompt, bunkerPrompt, trapPrompt }) do
		if prompt then
			prompt:Destroy()
		end
	end
	carPrompt, mechanismPrompt, bunkerPrompt, trapPrompt = nil, nil, nil, nil
end

-- ===== Вызов помощи (хук из TowerService) =====
function EndingService.OnHelpCalled()
	if trapPrompt then
		-- ловушка вооружается только когда команда уже «на подъёме»
	end
	if carPrompt then
		carPrompt.ActionText = "Сесть в машину"
	end
	-- обновить подсказку о механизме
	if mechanismPrompt then
		mechanismPrompt.ActionText = "Удержать механизм (уйти от бора)"
	end
end

function EndingService.OnTrapArmed()
	if trapPrompt then
		trapPrompt.Enabled = true
	end
	toastTeam("По рации: точка сбора — радиосарай в старой деревне. Прислушайтесь...", "info", 6)
end

-- ===== Машина =====
function EndingService.OnBoardCar(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not (ctx.match.flags.carReady) then
		toast(player, "Машина ещё не готова. Сначала вызовите помощь с вышки.", "error", 5)
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	if ps.boarded then
		toast(player, "Вы уже в машине.", "info")
		return
	end
	if ctx.services.Channel.IsActive(player) then
		return
	end

	ps.boarded = true
	ctx.services.Quest.OnCarBoarded(player)
	toastTeam(player.Name .. " в машине. (" .. EndingService.BoardedCount() .. " в кузове)", "success")

	-- посадить игрока в кабину (простая телепортация)
	local car = ctx.world.interact.car
	if car and car.seat and player.Character then
		player.Character:PivotTo(car.seat.CFrame * CFrame.new(0, 0.4, 0))
	end

	if departTimer == 0 then
		departTimer = Config.Match.DepartWaitSeconds
	end

	-- заблокировать управление в машине (до отъезда)
	local char = player.Character
	local hum = char and char:FindFirstChild("Humanoid")
	if hum then
		hum:SetAttribute("Boarded", true)
		hum.WalkSpeed = 0
		hum.JumpPower = 0
	end
end

function EndingService.BoardedCount()
	local n = 0
	for _, ps in pairs(ctx.match.players) do
		if ps.boarded then
			n += 1
		end
	end
	return n
end

function EndingService.AliveCount()
	local n = 0
	for _, ps in pairs(ctx.match.players) do
		if not ps.downed then
			n += 1
		end
	end
	return n
end

-- Тик эвакуации: отъезд, когда все живые в машине или вышло время ожидания.
function EndingService.Update(dt)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not (ctx.match.flags.carReady) then
		return
	end
	if departTimer == 0 then
		return
	end

	departTimer -= dt

	-- все живые в машине?
	local allAliveBoarded = true
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and not ps.downed and not ps.boarded then
			allAliveBoarded = false
			break
		end
	end

	if allAliveBoarded or departTimer <= 0 then
		-- кто не сел — остался в бору
		for _, ps in pairs(ctx.match.players) do
			if not ps.boarded then
				ps.leftBehind = true
			end
		end
		EndingService.Resolve("signal", nil, "эвакуация")
	end
end

-- ===== Механизм станции («Один остаётся») =====
function EndingService.OnHoldMechanism(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not (ctx.match.flags.carReady) then
		toast(player, "Механизм имеет смысл только когда помощь уже вызвана.", "info", 5)
		return
	end
	if not (ctx.match.flags.powerOn) then
		toast(player, "Механизм обесточен. Запустите генератор станции.", "error", 5)
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed or ps.boarded then
		return
	end
	if EndingService.BoardedCount() < 1 then
		toast(player, "Сначала посадите в машину хотя бы одного товарища.", "info", 5)
		return
	end
	if ctx.services.Channel.IsActive(player) then
		return
	end

	local mech = ctx.world.interact.mechanism
	local ok, err = ctx.services.Channel.Start(player, {
		duration = 12,
		text = "Удержание механизма... (команда едет)",
		anchor = mech.pos,
		anchorRadius = 4,
		tag = "mechanism",
		onDone = function()
			EndingService.Resolve("stay", player)
		end,
	})
	if not ok then
		toast(player, err or "Сейчас нельзя.", "error")
	end
end

-- ===== Бункер: старая частота («Тишина в эфире») =====
function EndingService.OnBunkerRadio(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local records = ctx.match.flags.recordsFound or 0
	if records < Config.Quests.RecordsNeeded then
		toast(player, "Частота известна только по записям. Найдено записей: " .. records .. "/" .. Config.Quests.RecordsNeeded, "error", 5)
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	if ctx.services.Channel.IsActive(player) then
		return
	end
	local radio = ctx.world.interact.bunkerRadio
	local ok, err = ctx.services.Channel.Start(player, {
		duration = 15,
		text = "Настройка старой частоты...",
		anchor = radio.pos,
		anchorRadius = 5,
		tag = "frequency",
		onDone = function()
			EndingService.Resolve("silence", player)
		end,
	})
	if not ok then
		toast(player, err or "Сейчас нельзя.", "error")
	end
end

-- ===== Ловушка рации («Не тот голос») =====
function EndingService.OnTrapRadio(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not (ctx.match.flags.trapArmed) then
		toast(player, "Рация молчит. Пока что.", "info")
		return
	end
	if (ctx.match.flags.trapDeadline or 0) < os.clock() then
		ctx.match.flags.trapArmed = false
		if trapPrompt then
			trapPrompt.Enabled = false
		end
		toast(player, "Эфир затих. Слишком поздно для этих голосов.", "info", 5)
		return
	end
	-- ловушка срабатывает: затемнение, концовка
	toastTeam("Голос в рации замолк на полуслове. Из темноты нет ничего... пока не начинает что-то отвечать.", "danger", 4)
	task.delay(1.6, function()
		EndingService.Resolve("voice", player)
	end)
end

-- ===== Разрешение концовки =====
function EndingService.Resolve(endingId, byPlayer, reason)
	if resolved then
		return
	end
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	resolved = true

	local ending = Endings.ById[endingId] or Endings.Failed
	Log.Info("ending", "Match resolved: %s (%s)", tostring(ending and ending.title or endingId), tostring(reason or ""))

	ctx.services.Match.FinishMatch(endingId, byPlayer)

	-- эпilogue+награды клиенту
	local lines, totals = ctx.services.Match.GetRewardLines()
	for player in pairs(ctx.match.players) do
		if ctx.remotes.EndingResult and player.Parent then
			ctx.remotes.EndingResult:FireClient(player, endingId, lines[player] or {}, totals)
		end
	end
end

function EndingService.IsResolved()
	return resolved
end

return EndingService
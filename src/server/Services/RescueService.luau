--[[
	RescueService.luau
	Поверженные игроки, спасение и аптечки.

	Правила дизайна:
	- монстр НЕ убивает: игрок падает и может звать на помощь;
	- товарищ поднимает его каналом (риск: монстр слышит и приходит);
	- аптечка поднимает мгновенно (если включено в конфиге);
	- Медик быстрее поднимает и раз за матч может сделать это без аптечки;
	- сам себя поднимать нельзя (кроме сольного матча — иначе некитко);
	- если таймер bleeding истёк — респаун у въезда, команда теряет время.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local RescueService = {}

local ctx = nil
local revivePrompts = {} -- [player] = ProximityPrompt на поверженном
local allDownGraceUntil = 0

local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))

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

function RescueService.Init(context)
	ctx = context
	ctx.services.Rescue = RescueService
	ctx.signals.PlayerDowned = Signal.new()
	ctx.signals.PlayerRevived = Signal.new()
end

function RescueService.StartMatch()
	allDownGraceUntil = 0
end

function RescueService.StopMatch()
	for _, prompt in pairs(revivePrompts) do
		if prompt then
			prompt:Destroy()
		end
	end
	revivePrompts = {}
	allDownGraceUntil = 0
end

local function isDowned(player)
	local ps = ctx.match and ctx.match.players[player]
	return ps and ps.downed or false
end

function RescueService.IsDowned(player)
	return isDowned(player)
end

-- ===== Падение =====
function RescueService.DownPlayer(player, cause)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChild("Humanoid")
	if not hum then
		return
	end
	-- неуязвимость после подъёма
	if ps.invulnUntil and os.clock() < ps.invulnUntil then
		return
	end

	ps.downed = true
	ps.bleedoutEnd = os.clock() + Config.Movement.DownedBleedout
	ps.flashlightOn = false
	ctx.services.Item.BroadcastBattery(player)

	hum:SetAttribute("Downed", true)
	hum.WalkSpeed = Config.Movement.DownedSpeed

	-- промпт «Поднять» на поверженном
	RescueService.CreateRevivePrompt(player)

	ctx.signals.PlayerDowned:Fire(player, cause)
	RescueService.BroadcastDowned(player)
	toastTeam((player.Name) .. " повержен! Нужна помощь.", "danger", 6)

	-- все повержены — короткая передышка на спасение
	local aliveCount = 0
	for _, other in pairs(ctx.match.players) do
		if not other.downed then
			aliveCount += 1
		end
	end
	if aliveCount == 0 then
		allDownGraceUntil = os.clock() + 14
	end
end

function RescueService.CreateRevivePrompt(player)
	if revivePrompts[player] then
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Поднять"
	prompt.ObjectText = player.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = Config.Rescue.ReviveRange
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = hrp
	prompt.Triggered:Connect(function(otherPlayer)
		RescueService.StartReviveChannel(otherPlayer, player)
	end)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	revivePrompts[player] = prompt
end

function RescueService.RemoveRevivePrompt(player)
	local prompt = revivePrompts[player]
	if prompt then
		prompt:Destroy()
		revivePrompts[player] = nil
	end
end

-- ===== Канал подъёма =====
function RescueService.StartReviveChannel(rescuer, victim)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not isDowned(victim) then
		return
	end
	if isDowned(rescuer) then
		toast(rescuer, "Вы сами повержены. Ждите помощи.", "error")
		return
	end
	if rescuer == victim then
		-- сам себя не поднять (кроме сольного матча)
		local aliveCount = 0
		for _, other in pairs(ctx.match.players) do
			if not other.downed then
				aliveCount += 1
			end
		end
		if aliveCount <= 1 then
			toast(rescuer, "В одиночку — поднимите себя, аптечкой.", "info")
		else
			toast(rescuer, "Себя не поднимешь. Позовите товарищей.", "info")
		end
		return
	end

	local victimChar = victim.Character
	local victimHrp = victimChar and victimChar:FindFirstChild("HumanoidRootPart")
	if not victimHrp then
		return
	end

	local duration = Config.Rescue.ReviveTime
	local ps = ctx.match.players[rescuer]
	if ps and ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.reviveTimeMultiplier then
		duration = duration * ps.classDef.modifiers.reviveTimeMultiplier
	end

	local ok, err = ctx.services.Channel.Start(rescuer, {
		duration = duration,
		text = "Подъём " .. victim.Name .. "...",
		anchor = victimHrp.Position,
		anchorRadius = 5,
		tag = "revive",
		target = victim,
		onDone = function()
			RescueService.RevivePlayer(victim, rescuer, false)
		end,
		onInterrupt = function(_, reason)
			toast(rescuer, "Спасение прервано (" .. tostring(reason) .. ").", "info")
		end,
	})
	if not ok then
		toast(rescuer, err or "Сейчас нельзя.", "error")
	end
end

-- ===== Подъём =====
function RescueService.RevivePlayer(victim, rescuer, instant)
	if not isDowned(victim) then
		return
	end
local ps = ctx.match.players[victim]
local rescuerPs = ctx.match.players[rescuer]
ps.downed = false
ps.fatigued = false
ps.stamina = Config.Movement.StaminaMax
allDownGraceUntil = 0

	local char = victim.Character
	local hum = char and char:FindFirstChild("Humanoid")
	if hum then
		hum:SetAttribute("Downed", false)
		hum.Health = hum.MaxHealth
		hum.WalkSpeed = Config.Movement.WalkSpeed
	end
	ps.invulnUntil = os.clock() + Config.Rescue.InvulnAfterRevive

	RescueService.RemoveRevivePrompt(victim)
	RescueService.BroadcastDowned(victim)

	if rescuerPs then
		rescuerPs.rescues = (rescuerPs.rescues or 0) + 1
	end
	ctx.signals.PlayerRevived:Fire(victim, rescuer, instant)
	toastTeam(rescuer and (rescuer.Name .. " поднял(а) " .. victim.Name) or (victim.Name .. " пришёл в себя"), "success", 5)

	-- крик/шум: монстр может услышать спасение
	local victimChar = victim.Character
	if victimChar then
		ctx.services.Threat.ReportNoise(victimChar:GetPivot().Position, 0.45, rescuer)
	end
end

-- ===== Аптечка =====
function RescueService.TryUseMedkit(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return false
	end
	local ps = ctx.match.players[player]
	if not ps or (ps.inventory.medkit or 0) <= 0 then
		return false
	end

	-- цель: ближайший поверженный в радиусе (не я)
	local target = RescueService.GetNearestDowned(player, Config.Rescue.ReviveRange, true)
	if target then
		ps.inventory.medkit -= 1
		ctx.services.Item.BroadcastInventory(player)
		RescueService.RevivePlayer(target, player, Config.Rescue.MedkitReviveInstant)
		toast(player, "Аптечка использована: " .. target.Name .. " в строю.", "success")
		return true
	end

	-- сольный матч: можно поднять себя
	local aliveCount = 0
	for _, other in pairs(ctx.match.players) do
		if not other.downed then
			aliveCount += 1
		end
	end
	if aliveCount <= 1 and ps.downed and Config.Rescue.MedkitReviveInstant then
		ps.inventory.medkit -= 1
		ctx.services.Item.BroadcastInventory(player)
		RescueService.RevivePlayer(player, player, true)
		return true
	end

	-- самобинт: не в обмороке и HP не полно
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not ps.downed and hum and hum.MaxHealth > 0 and hum.Health < hum.MaxHealth then
		ps.inventory.medkit -= 1
		ctx.services.Item.BroadcastInventory(player)
		hum.Health = hum.MaxHealth
		toast(player, "Раны заббинтованы: здоровье восстановлено.", "success")
		return true
	end

	return false
end

function RescueService.GetNearestDowned(player, maxDist, excludeSelf)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return nil
	end
	local best, bestDist = nil, maxDist or math.huge
	for other, ps in pairs(ctx.match.players) do
		if ps.downed and (not excludeSelf or other ~= player) and other.Parent then
			local ochar = other.Character
			local ohrp = ochar and ochar:FindFirstChild("HumanoidRootPart")
			if ohrp then
				local d = MathUtil.Dist2D(hrp.Position, ohrp.Position)
				if d < bestDist then
					best, bestDist = other, d
				end
			end
		end
	end
	return best
end

-- ===== Тик bleeding / респаун / провал =====
function RescueService.Update(dt)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local now = os.clock()
	local anyDowned = false
	local aliveCount = 0

	for player, ps in pairs(ctx.match.players) do
		if player.Parent then
			if ps.downed then
				anyDowned = true
				local left = math.max(0, ps.bleedoutEnd - now)
				RescueService.BroadcastDowned(player, left)
				if left <= 0 then
					RescueService.OnBleedoutExpired(player)
				end
			else
				aliveCount += 1
			end
		end
	end

	-- все повержены: даём 14 секунд на спасение, потом провал
	if anyDowned and aliveCount == 0 then
		if allDownGraceUntil > 0 and now >= allDownGraceUntil then
			allDownGraceUntil = 0
			if ctx.services.Ending then
				ctx.services.Ending.Resolve("failed", nil, "все пали")
			end
		end
	end
end

function RescueService.OnBleedoutExpired(player)
	local ps = ctx.match.players[player]
	if not ps or not ps.downed then
		return
	end
	ps.downed = false
	RescueService.RemoveRevivePrompt(player)

	-- есть живые товарищи — респаун у въезда, команда теряет время
	local aliveCount = 0
	for _, other in pairs(ctx.match.players) do
		if other.Parent and not other.downed then
			aliveCount += 1
		end
	end

	if aliveCount == 0 then
		-- одиночка: матч провален
		if ctx.services.Ending then
			ctx.services.Ending.Resolve("failed", player, "нет сил ждать помощи")
		end
		return
	end

	ctx.services.Threat.Add(12)
	toastTeam(player.Name .. " не дождался помощи и уполз к въезду. Бор запомнил.", "warn", 5)
	ps.bleedoutEnd = 0

	-- респаун персонажа у точки матча
	task.spawn(function()
		local ok, err = pcall(function()
			player:LoadCharacter()
		end)
		if not ok then
			Log.Error("rescue.respawn", "Respawn failed: %s", tostring(err))
		end
	end)
	-- через момент — сброс состояния после респавна
	task.spawn(function()
		task.wait(2)
		local char = player.Character
		local hum = char and char:FindFirstChild("Humanoid")
		if hum then
			hum:SetAttribute("Downed", false)
			hum.WalkSpeed = Config.Movement.WalkSpeed
		end
		RescueService.BroadcastDowned(player)
	end)
end

function RescueService.BroadcastDowned(player, bleedoutLeft)
	local ps = ctx.match and ctx.match.players[player]
	if not ps then
		return
	end
	for other in pairs(ctx.match.players) do
		local remote = ctx.remotes.DownedState
		if remote and other.Parent then
			remote:FireClient(other, player, ps.downed, bleedoutLeft or (ps.downed and math.max(0, ps.bleedoutEnd - os.clock()) or 0))
		end
	end
end

-- Медик: способность «Экстренная помощь» — мгновенный подъём без аптечки.
function RescueService.EmergencyAid(medic)
	local target = RescueService.GetNearestDowned(medic, 9, true)
	if not target then
		toast(medic, "Рядом нет поверженных.", "info")
		return false
	end
	local ps = ctx.match.players[medic]
	if ps and ps.classDef and ps.classDef.ability and ps.classDef.ability.id == "emergencyAid" then
		if not TowerServiceCanUse(ps, "emergencyAid") then
			toast(medic, "Способность уже использована в этом матче.", "error")
			return false
		end
		TowerServiceConsume(ps, "emergencyAid")
	end
	RescueService.RevivePlayer(target, medic, true)
	toast(medic, "Экстренная помощь: " .. target.Name .. " поднят(а).", "success")
	return true
end

-- локальные обёртки, чтобы не тянуть TowerService в зависимости
function TowerServiceCanUse(ps, abilityId)
	local abilityDef = ps.classDef and ps.classDef.ability
	if not abilityDef or abilityDef.id ~= abilityId then
		return false
	end
	return (ps.abilityUses[abilityId] or 0) < (abilityDef.usesPerMatch or 1)
end

function TowerServiceConsume(ps, abilityId)
	ps.abilityUses[abilityId] = (ps.abilityUses[abilityId] or 0) + 1
end

return RescueService
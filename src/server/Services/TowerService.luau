--[[
	TowerService.luau
	Три вышки — три разные цели (см. Towers.luau):
	- пожарная вышка: обзор + вызов помощи, сигнал привлекает монстра;
	- ретранслятор болота: короткий путь + временные помехи рации;
	- вышка лесопилки: вызов эвакуации сиреной (громко!).

	Этапы каждой вышки: деталь -> питание панели -> настройка сигнала.
	Механик может закрыть этап «временной починкой» без предмета/топлива.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local Towers = require(Shared:WaitForChild("Towers"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local TowerService = {}

local ctx = nil
local promptsByTower = {} -- [towerId] = {install=..., panel=...}

local function toast(player, text, kind, dur)
	if ctx.remotes.Toast and player and player.Parent then
		ctx.remotes.Toast:FireClient(player, text, kind or "info", dur or 4)
	end
end

local function toastTeam(text, kind)
	if ctx.services.Match then
		ctx.services.Match.BroadcastToast(nil, text, kind or "info", 5)
	end
end

function TowerService.Init(context)
	ctx = context
	ctx.services.Tower = TowerService
end

function TowerService.StartMatch()
	-- сброс состояния вышек
	for _, def in ipairs(Towers.List) do
		ctx.match.towers[def.id] = { stage = 0, online = false, called = false }
	end
	TowerService.CreatePrompts()
end

function TowerService.StopMatch()
	for _, set in pairs(promptsByTower) do
		for _, prompt in pairs(set) do
			if prompt then
				prompt:Destroy()
			end
		end
	end
	promptsByTower = {}
end

local function makePrompt(part, actionText, objectText, onTrigger, maxDist)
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

function TowerService.CreatePrompts()
	TowerService.StopMatch()
	for _, def in ipairs(Towers.List) do
		local info = ctx.world.interact[def.id]
		if not info then
			Log.Error("tower.build", "No interact info for tower %s", def.id)
		else
			local installPrompt = makePrompt(
				info.install and info.install.part,
				"Установить деталь",
				def.name,
				function(player)
					TowerService.OnInstall(player, def.id)
				end
			)
			local panelPrompt = makePrompt(
				info.panel and info.panel.part,
				"Панель управления",
				def.name,
				function(player)
					TowerService.OnPanel(player, def.id)
				end
			)
			promptsByTower[def.id] = { install = installPrompt, panel = panelPrompt }
		end
	end
end

local function getTowerState(towerId)
	return ctx.match.towers[towerId]
end

local function repairDuration(base, player)
	local ps = ctx.match.players[player]
	if ps and ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.repairSpeedMultiplier then
		return base / ps.classDef.modifiers.repairSpeedMultiplier
	end
	return base
end

-- ===== Этап 1: установка детали =====
function TowerService.OnInstall(player, towerId)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	local tower = getTowerState(towerId)
	if not tower or tower.online then
		return
	end
	if tower.stage > 0 then
		toast(player, "Деталь уже установлена.", "info")
		return
	end

	local info = ctx.world.interact[towerId]
	local def = Towers.ById[towerId]

	local function finishInstall()
		tower.stage = 1
		ctx.services.Quest.OnPartInstalled(towerId, player)
		local set = promptsByTower[towerId]
		if set and set.panel then
			set.panel.ActionText = "Восстановить питание"
		end
		toastTeam(def.name .. ": деталь установлена.", "success")
		ctx.services.Threat.ReportNoise(info.install.pos, 0.35, player)
	end

	if ps.flags.hasPart then
		local ok, err = ctx.services.Channel.Start(player, {
			duration = repairDuration(Config.Tower.InstallerChannelTime, player),
			text = "Установка детали...",
			anchor = info.install.pos,
			anchorRadius = 5,
			tag = "install",
			onDone = function()
				ps.flags.hasPart = false
				finishInstall()
			end,
			onInterrupt = function(_, reason)
				if reason == "moved" then
					toast(player, "Вы прервали установку.", "info")
				end
			end,
		})
		if not ok then
			toast(player, err or "Сейчас нельзя.", "error")
		end
		return
	end

	-- Механик: временная починка без детали
	if ps.classDef and ps.classDef.id == "mechanic" and TowerService.CanUseAbility(ps, "fieldFix") then
		toast(player, "Использовать временную починку? (способность механика)", "info", 3)
		TowerService.FieldFix(player, towerId)
		finishInstall()
		return
	end

	toast(player, "Нужна деталь ретранслятора. Она где-то в деревне, на лесопилке, в лагере или на болоте.", "error", 5)
end

-- ===== Этапы 2–3: панель (питание, настройка) и вызов помощи =====
function TowerService.OnPanel(player, towerId)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	local tower = getTowerState(towerId)
	if not tower then
		return
	end
	local def = Towers.ById[towerId]
	local info = ctx.world.interact[towerId]

	-- первое касание панели = этап «добраться до панели»
	ctx.services.Quest.OnPanelReached(towerId, player)

	if tower.online then
		-- вызов помощи
		if tower.called then
			toast(player, "Помощь уже вызвана. Машина ждёт у въезда.", "info")
			return
		end
		if not (def.effects.callForHelp) then
			toast(player, "Эта вышка не может вызвать помощь.", "info")
			return
		end
		local ok, err = ctx.services.Channel.Start(player, {
			duration = Config.Tower.CallChannelTime,
			text = "Вызов помощи...",
			anchor = info.panel.pos,
			anchorRadius = 5,
			tag = "call",
			onDone = function()
				TowerService.CallForHelp(player, towerId)
			end,
		})
		if not ok then
			toast(player, err or "Сейчас нельзя.", "error")
		end
		return
	end

	if tower.stage == 0 then
		toast(player, "Сначала установите деталь в техщиток у основания.", "error", 5)
		return
	end

	if tower.stage == 1 then
		-- питание панели
		if not (ctx.match.flags.powerOn) then
			-- механик может выполнить временную починку питания
			if ps.classDef and ps.classDef.id == "mechanic" and TowerService.CanUseAbility(ps, "fieldFix") then
				TowerService.FieldFix(player, towerId)
				toast(player, "Временная починка питания выполнена.", "success")
				return
			end
			toast(player, "Нет питания. Запустите генератор станции смотрителей.", "error", 5)
			return
		end
		local ok, err = ctx.services.Channel.Start(player, {
			duration = repairDuration(Config.Tower.PowerChannelTime, player),
			text = "Восстановление питания панели...",
			anchor = info.panel.pos,
			anchorRadius = 5,
			tag = "power",
			onDone = function()
				tower.stage = 2
				local set = promptsByTower[towerId]
				if set and set.panel then
					set.panel.ActionText = "Настроить сигнал"
				end
				toastTeam(def.name .. ": питание панели восстановлено.", "success")
			end,
		})
		if not ok then
			toast(player, err or "Сейчас нельзя.", "error")
		end
		return
	end

	if tower.stage == 2 then
		-- настройка сигнала: шумит, монстр услышит
		local ok, err = ctx.services.Channel.Start(player, {
			duration = repairDuration(Config.Tower.TuneChannelTime, player),
			text = "Настройка сигнала (шумно!)...",
			anchor = info.panel.pos,
			anchorRadius = 5,
			tag = "tune",
			onDone = function()
				TowerService.Online(player, towerId)
			end,
			onInterrupt = function()
				toast(player, "Настройка сорвалась. Шум слышно было всем.", "info")
			end,
		})
		if not ok then
			toast(player, err or "Сейчас нельзя.", "error")
		else
			-- во время настройки вышка «шумит»: события шума
			task.spawn(function()
				for _ = 1, 4 do
					task.wait(Config.Tower.TuneChannelTime / 4)
					if ctx.services.Channel.GetTag(player) == "tune" then
						ctx.services.Threat.ReportNoise(info.panel.pos, 0.6, player)
					else
						break
					end
				end
			end)
		end
		return
	end
end

-- Вышка в строю.
function TowerService.Online(player, towerId)
	local tower = getTowerState(towerId)
	if not tower or tower.online then
		return
	end
	tower.online = true
	tower.stage = 3
	local def = Towers.ById[towerId]
	local info = ctx.world.interact[towerId]

	ctx.services.Quest.OnSignalTuned(towerId, player)
	ctx.services.Threat.Add(def.effects.threatOnOnline or 0)

	-- маяк загорается
	if info.beacon then
		info.beacon.Color = Color3.fromRGB(90, 220, 120)
	end

	toastTeam(def.name .. " в строю! Сигнал идёт.", "success", 6)
	ctx.signals.TowerOnline:Fire(towerId)

	-- эффекты вышки
	if def.effects.opensShortcut then
		ctx.services.Map.OpenShortcut(ctx)
		toastTeam("Короткий путь к бункеру открыт.", "success")
	end
	if def.effects.radioJamMinutes then
		ctx.match.flags.radioJamUntil = os.clock() + def.effects.radioJamMinutes * 60
		toastTeam("Ретранслятор глушит рацию на " .. def.effects.radioJamMinutes .. " мин.", "info", 6)
	end
	if def.effects.monsterLure and def.effects.monsterLure >= 0.5 and ctx.services.Monster then
		ctx.services.Monster.LureTo(info.panel and info.panel.pos or def.landmarkPos)
	end

	-- обновить текст промпта панели
	local set = promptsByTower[towerId]
	if set and set.panel then
		if def.effects.callForHelp then
			set.panel.ActionText = "Вызвать помощь"
		else
			set.panel.ActionText = "Сигнал активен"
		end
	end
	if set and set.install then
		set.install.ActionText = "Деталь установлена"
	end
end

-- Вызов помощи (машина готова).
function TowerService.CallForHelp(player, towerId)
	local tower = getTowerState(towerId)
	if not tower or not tower.online or tower.called then
		return
	end
	tower.called = true
	ctx.match.flags.helpCalled = true
	ctx.match.flags.carReady = true

	local def = Towers.ById[towerId]
	if def.effects.siren then
		-- сирена лесопилки: громко и притягивает монстра
		ctx.services.Threat.Add(Config.Threat.SirenBonus)
		if ctx.services.Event then
			ctx.services.Event.StartSiren()
		end
		toastTeam("Сирена лесопилки огласила бор. Машина готова у въезда. Теперь все на выход!", "warn", 7)
	else
		toastTeam("Сигнал принят. Машина готова у въезда в парк!", "success", 7)
	end
	ctx.services.Quest.OnHelpCalled(player)
	if ctx.services.Ending then
		ctx.services.Ending.OnHelpCalled()
	end
end

-- Способность механика: временная починка без детали/топлива.
function TowerService.FieldFix(player, towerId)
	local ps = ctx.match.players[player]
	if not ps then
		return false
	end
	if not TowerService.CanUseAbility(ps, "fieldFix") then
		return false
	end
	TowerService.ConsumeAbilityUse(ps, "fieldFix")
	local tower = getTowerState(towerId)
	if tower and tower.stage == 1 then
		-- питание без генератора станции
		tower.stage = 2
		local def = Towers.ById[towerId]
		local set = promptsByTower[towerId]
		if set and set.panel then
			set.panel.ActionText = "Настроить сигнал"
		end
		toast(player, def.name .. ": временная починка питания.", "success")
		return true
	end
	return true
end

function TowerService.CanUseAbility(ps, abilityId)
	local abilityDef = ps.classDef and ps.classDef.ability
	if not abilityDef or abilityDef.id ~= abilityId then
		return false
	end
	local uses = ps.abilityUses[abilityId] or 0
	return uses < (abilityDef.usesPerMatch or 1)
end

function TowerService.ConsumeAbilityUse(ps, abilityId)
	ps.abilityUses[abilityId] = (ps.abilityUses[abilityId] or 0) + 1
end

function TowerService.IsOnline(towerId)
	local t = ctx.match and ctx.match.towers[towerId]
	return t and t.online or false
end

function TowerService.AnyCallAvailable()
	for _, def in ipairs(Towers.List) do
		if def.effects.callForHelp and TowerService.IsOnline(def.id) then
			return true
		end
	end
	return false
end

return TowerService
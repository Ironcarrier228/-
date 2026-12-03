--[[
	ItemService.luau
	Контейнеры и лут матча + фонарь/батарейки/аптечки.

	Авторитетность:
	- сколько у игрока зарядов фонаря и аптечек — решает ТОЛЬКО сервер;
	- клиент управляет только визуальной частью света и просит включить/выключить;
	- каждый контейнер можно обыскать один раз за матч (без бесконечных батареек);
	- раскладка лута случайна за матч (батарейки, деталь, топливо, улики, записи).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local World = require(Shared:WaitForChild("World"))
local Quests = require(Shared:WaitForChild("Quests"))
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))

local ItemService = {}

local ctx = nil
local containers = {} -- [containerKey] = {pos, items={}, looted=false, anchor, prompt, name}
local folder = nil

local SPOT_NAMES = {
	["camp.crate"] = "Ящик снабжения",
	["camp.tent1"] = "Палатка №1",
	["camp.tent2"] = "Палатка №2",
	["station.kitchen"] = "Кухонный шкафчик",
	["station.archive"] = "Архивные стеллажи",
	["station.nightstand"] = "Тумбочка",
	["station.desk"] = "Стол смотрителя",
	["village.house1"] = "Деревенский дом",
	["village.house2"] = "Деревенский дом",
	["village.radioShack"] = "Радиосарай",
	["village.attic"] = "Чердак",
	["sawmill.toolshed"] = "Инструментальная будка",
	["sawmill.warehouse"] = "Склад лесопилки",
	["swamp.shack"] = "Болотная хижина",
	["tower.baseShed"] = "Сарай вышки",
	["bunker.locker"] = "Металлический шкаф",
	["bunker.shelf"] = "Стеллаж бункера",
	["bunker.desk"] = "Стол бункера",
	["bunker.crate"] = "Ящик бункера",
	["bunker.bedroom"] = "Койка",
	["entrance.booth"] = "Стойка будки",
}

local function toast(player, text, kind)
	if ctx.remotes.Toast and player and player.Parent then
		ctx.remotes.Toast:FireClient(player, text, kind or "info", 4)
	end
end

local function makeAnchor(pos, name)
	local anchor = Instance.new("Part")
	anchor.Name = name .. "_LootAnchor"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Anchored = true
	anchor.Position = pos + Vector3.new(0, 0.6, 0)
	anchor.Parent = folder
	return anchor
end

local function makePrompt(anchor, spotName, onTrigger)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Осмотреть"
	prompt.ObjectText = spotName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = anchor
	prompt.Triggered:Connect(onTrigger)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	return prompt
end

function ItemService.Init(context)
	ctx = context
	ctx.services.Item = ItemService
	folder = Instance.new("Folder")
	folder.Name = "MatchContainers"
	folder.Parent = workspace

	-- Тик расхода заряда фонаря (1 раз в секунду, только у игроков матча).
	task.spawn(function()
		while true do
			task.wait(1)
			ItemService.TickFlashlights(1)
		end
	end)
end

function ItemService.StartMatch(rng)
	ItemService.StopMatch()

	local placement = {
		batteries = {},
		medkits = {},
		part = nil,
		fuel = nil,
		journal = nil,
		clues = {},
		records = {},
		keeperSpot = nil,
	}

	-- 1) Батарейки: редко, число и места случайны
	local batteryCount = rng:NextInteger(Config.Flashlight.BatteryContainersMin, Config.Flashlight.BatteryContainersMax)
	local batterySpots = MathUtil.Sample(rng, World.ContainerCandidates.batterySpots, batteryCount)
	placement.batteries = batterySpots
	-- иногда батарейка просто на земле у тропы
	local groundSpots = {}
	if rng:NextNumber() < 0.6 then
		local route = World.RouteMain
		for gi = 1, rng:NextInteger(1, 2) do
			local wp = route[rng:NextInteger(1, #route)]
			groundSpots[#groundSpots + 1] = wp + Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
		end
	end
	placement.groundBatteries = groundSpots

	-- 2) Ключевые предметы: по одному, в случайных кандидатах
	placement.part = MathUtil.Pick(rng, World.ContainerCandidates.towerPartSpots)
	placement.fuel = MathUtil.Pick(rng, World.ContainerCandidates.fuelSpots)
	placement.journal = MathUtil.Pick(rng, World.ContainerCandidates.journalSpots)
	placement.clues = MathUtil.Sample(rng, World.ContainerCandidates.clueSpots, Config.Quests.CluesTotal)
	placement.records = MathUtil.Sample(rng, World.ContainerCandidates.recordSpots, Config.Quests.RecordsNeeded)
	placement.keeperSpot = MathUtil.Pick(rng, World.ContainerCandidates.keeperSpots)

	-- аптечки: 3–5 точек
	local medkitCount = rng:NextInteger(3, 5)
	local medkitPool = {}
	for _, list in ipairs({ World.ContainerCandidates.batterySpots, World.ContainerCandidates.clueSpots }) do
		for _, s in ipairs(list) do
			medkitPool[#medkitPool + 1] = s
		end
	end
	placement.medkits = MathUtil.Sample(rng, medkitPool, medkitCount)

	ctx.match.placement = placement

	-- 3) Собрать контейнеры: все кандидатные точки получают промпт, часть — с лутом
	local lootMap = {} -- spotKey -> {itemId,...}
	for _, s in ipairs(placement.batteries) do
		lootMap[s] = lootMap[s] or {}
		table.insert(lootMap[s], "battery")
	end
	for _, s in ipairs(placement.medkits) do
		lootMap[s] = lootMap[s] or {}
		table.insert(lootMap[s], "medkit")
	end
	if placement.part then
		lootMap[placement.part] = lootMap[placement.part] or {}
		table.insert(lootMap[placement.part], "towerPart")
	end
	if placement.fuel then
		lootMap[placement.fuel] = lootMap[placement.fuel] or {}
		table.insert(lootMap[placement.fuel], "fuelCan")
	end
	if placement.journal then
		lootMap[placement.journal] = lootMap[placement.journal] or {}
		table.insert(lootMap[placement.journal], "journal")
	end
	for _, s in ipairs(placement.clues) do
		lootMap[s] = lootMap[s] or {}
		table.insert(lootMap[s], "clue")
	end
	for _, s in ipairs(placement.records) do
		lootMap[s] = lootMap[s] or {}
		table.insert(lootMap[s], "record")
	end

	for spotKey, pos in pairs(ctx.world.spots) do
		local items = lootMap[spotKey] or {}
		local anchor = makeAnchor(pos.pos, SPOT_NAMES[spotKey] or spotKey)
		local record = {
			key = spotKey,
			pos = pos.pos,
			items = items,
			looted = {},
			anchor = anchor,
			name = SPOT_NAMES[spotKey] or spotKey,
		}
		record.prompt = makePrompt(anchor, record.name, function(player)
			ItemService.OnContainerLoot(player, record)
		end)
		containers[spotKey] = record
	end

	-- наземные батарейки
	for gi, gpos in ipairs(groundSpots) do
		local anchor = makeAnchor(gpos, "GroundBattery" .. gi)
		local record = {
			key = "ground." .. gi,
			pos = gpos,
			items = { "battery" },
			looted = {},
			anchor = anchor,
			name = "Что-то блестит в траве",
		}
		record.prompt = makePrompt(anchor, record.name, function(player)
			ItemService.OnContainerLoot(player, record)
		end)
		containers["ground." .. gi] = record
	end

	-- 4) Снаряжение игроков
	for player, ps in pairs(ctx.match.players) do
		ps.charges = Config.Flashlight.ChargesAtStart
		ps.flashlightOn = false
		ps.chargeElapsed = 0
		local capacity = 1
		if ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.medkitCapacity then
			capacity = ps.classDef.modifiers.medkitCapacity
		end
		ps.inventory = { medkit = math.min(1, capacity) }
		ItemService.BroadcastBattery(player)
		ItemService.BroadcastInventory(player)
	end
end

function ItemService.StopMatch()
	for _, record in pairs(containers) do
		if record.anchor then
			record.anchor:Destroy()
		end
	end
	containers = {}
	if folder then
		folder:ClearAllChildren()
	end
end

-- ===== Лут =====
function ItemService.OnContainerLoot(player, record)
	if not (ctx.match and ctx.match.state == "Running") then
		toast(player, "Сейчас нельзя обыскивать.", "error")
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	if record.looted[player] then
		toast(player, "Здесь уже пусто.", "info")
		return
	end

	if #record.items == 0 then
		record.looted[player] = true
		toast(player, record.name .. ": пусто. Только пыль и мошки.", "info")
		return
	end

	local itemId = record.items[1]

	if itemId == "battery" then
		if ps.charges >= Config.Flashlight.ChargeMax then
			toast(player, "Фонарь и так заряжен полностью. Батарейка останется здесь.", "info")
			return
		end
		ps.charges += 1
		record.looted[player] = true
		toast(player, "Батарейка! Заряд фонаря: " .. ps.charges, "success")
		ItemService.BroadcastBattery(player)
		ctx.signals.Noise:Fire(record.pos, 0.15, player) -- шуршание
		return
	end

	if itemId == "medkit" then
		local capacity = 1
		if ps.classDef and ps.classDef.modifiers and ps.classDef.modifiers.medkitCapacity then
			capacity = ps.classDef.modifiers.medkitCapacity
		end
		if (ps.inventory.medkit or 0) >= capacity then
			toast(player, "Руки заняты — аптечка останется здесь.", "info")
			return
		end
		ps.inventory.medkit = (ps.inventory.medkit or 0) + 1
		record.looted[player] = true
		toast(player, "Аптечка найдена.", "success")
		ItemService.BroadcastInventory(player)
		return
	end

	-- ключевые предметы забираются всегда
	table.remove(record.items, 1)
	record.looted[player] = true

	if itemId == "fuelCan" then
		ps.flags.hasFuel = true
		QuestServiceHook("OnFuelFound", player)
		toast(player, "Канистра топлива. Генератор станции скажет спасибо.", "success")
	elseif itemId == "towerPart" then
		ps.flags.hasPart = true
		QuestServiceHook("OnPartFound", player)
		toast(player, "Деталь ретранслятора! Отнесите её на вышку.", "success")
	elseif itemId == "journal" then
		QuestServiceHook("OnJournalFound", player)
		toast(player, "Дневник смотрителей. Это меняет дело.", "success")
	elseif itemId == "clue" then
		QuestServiceHook("OnClueFound", player)
		local text = Quests.ClueTexts[((ctx.match.flags.cluesFound or 1) - 1) % #Quests.ClueTexts + 1]
		toast(player, "Улика: " .. text, "lore", 8)
	elseif itemId == "record" then
		QuestServiceHook("OnRecordFound", player)
		local text = Quests.RecordTexts[((ctx.match.flags.recordsFound or 1) - 1) % #Quests.RecordTexts + 1]
		toast(player, "Запись бункера: " .. text, "lore", 8)
		if ctx.services.Quest and (ctx.match.flags.recordsFound or 0) >= Config.Quests.RecordsNeeded then
			toast(player, "Все записи собраны. Старую частоту можно настроить в бункере.", "success", 8)
		end
	end
	ctx.signals.Noise:Fire(record.pos, 0.12, player)
end

-- Мост к QuestService без жёсткой циклической зависимости при инициализации.
function QuestServiceHook(hookName, player)
	if ctx.services.Quest then
		ctx.services.Quest[hookName](ctx.services.Quest, player)
	end
end

-- ===== Фонарь =====
function ItemService.OnFlashlightToggle(player, wantOn)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	if wantOn then
		if ps.charges <= 0 then
			toast(player, "Батарейка села. Найдите новую — в шкафах и ящиках.", "error")
			return
		end
		if ps.flashlightOn then
			return
		end
		ps.flashlightOn = true
		-- свет — событие для «лесного слуха»
		ctx.services.Threat.Add(1.5)
	else
		ps.flashlightOn = false
	end
	ItemService.BroadcastBattery(player)
end

function ItemService.TickFlashlights(dt)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and ps.flashlightOn then
			ps.chargeElapsed = (ps.chargeElapsed or 0) + dt
			if ps.chargeElapsed >= Config.Flashlight.ChargeSeconds then
				ps.chargeElapsed = 0
				ps.charges = math.max(0, ps.charges - 1)
				if ps.charges <= 0 then
					ps.flashlightOn = false
					toast(player, "Фонарь погас. Темнота.", "error", 5)
				else
					toast(player, "Заряд сменён. Осталось: " .. ps.charges, "info", 4)
				end
			end
			ItemService.BroadcastBattery(player)
		end
	end
end

function ItemService.BroadcastBattery(player)
	local ps = ctx.match and ctx.match.players[player]
	if not ps then
		return
	end
	local remote = ctx.remotes.BatteryState
	if remote and player.Parent then
		local secondsLeft = 0
		if ps.flashlightOn then
			secondsLeft = math.max(0, Config.Flashlight.ChargeSeconds - (ps.chargeElapsed or 0))
		else
			secondsLeft = Config.Flashlight.ChargeSeconds
		end
		remote:FireClient(player, ps.charges, ps.flashlightOn, math.floor(secondsLeft))
	end
end

function ItemService.BroadcastInventory(player)
	local ps = ctx.match and ctx.match.players[player]
	if not ps then
		return
	end
	local remote = ctx.remotes.InventoryUpdate
	if remote and player.Parent then
		remote:FireClient(player, ps.inventory or {})
	end
end

-- ===== Аптечка (использование) =====
function ItemService.OnUseMedkit(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps then
		return
	end
	if (ps.inventory.medkit or 0) <= 0 then
		toast(player, "Аптечек нет. Ищите на точках снабжения.", "error")
		return
	end
	if ctx.services.Rescue then
		local used = ctx.services.Rescue.TryUseMedkit(player)
		if not used then
			toast(player, "Кому применять аптечку? Нужен повернутый товарищ рядом.", "info")
		end
	end
end

function ItemService.GetContainers()
	return containers
end

return ItemService
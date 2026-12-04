-- Main (Script, ServerScriptService.Main)
-- Server-authoritative game flow for "Black Pine": lobby, team, match, quests,
-- items, batteries, threat, monster, rescue, endings, rewards, shop, saving.
-- Children: DataService, MapBuilder, Threat, Monster (ModuleScripts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService") -- v0.9.8: wheel spin during the arrival drive
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local _Audio = require(Shared:WaitForChild("Audio"))
local Locales = require(Shared:WaitForChild("Locales")) -- v0.9.8: RU/EN player-facing text
-- диагностика рассинхрона: если Rojo/git отдали старый Config без v0.9-блока,
-- MapBuilder упадёт с непонятной ошибкой — говорим об этом прямо
if Config.Doors == nil or Config.Slip == nil or Config.Textures == nil then
	warn("[BlackBor] Config УСТАРЕЛ (нет v0.9-блока Doors/Slip/Textures). Сделай git pull + перезапусти rojo serve / переподключи Rojo в Studio — иначе карта не соберётся.")
end
local DataService = require(script:WaitForChild("DataService"))
local MapBuilder = require(script:WaitForChild("MapBuilder"))
local Threat = require(script:WaitForChild("Threat"))
local Monster = require(script:WaitForChild("Monster"))
-- v0.9 world systems (see docs/SYSTEMS.md): physical doors, weather, slip, blood, props
local Doors = require(script:WaitForChild("Doors"))
local WeatherSys = require(script:WaitForChild("Weather"))
local SlipSys = require(script:WaitForChild("Slip"))
local BloodSys = require(script:WaitForChild("Blood"))
local PropsSys = require(script:WaitForChild("Props"))
local IntroCut = require(script:WaitForChild("IntroCut"))

-- ===================== logging (no spam) =====================
local lastLog = {}
local function log(key, ...)
	local now = os.clock()
	if lastLog[key] and now - lastLog[key] < 30 then
		return
	end
	lastLog[key] = now
	warn("[BlackBor]", key, ...)
end

-- ===================== remotes =====================
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local R = {}
for _, n in ipairs({ "Lobby", "Profile", "Match", "Notify", "Radio", "Fx", "Ending", "Intro", "Request" }) do
	local e = Instance.new("RemoteEvent")
	e.Name = n
	e.Parent = remotes
	R[n] = e
end
remotes.Parent = ReplicatedStorage

local okMap, map = pcall(MapBuilder.build)
if not okMap then
	-- make the reason impossible to miss in the Output / F9 console
	warn("[BlackBor] MAP BUILD FAILED — send this line to the developer: " .. tostring(map))
	error(map)
end
local profiles = {}   -- [player] = { data, canSave }
local choices = {}    -- [player] = { class, ready }
local lastReq = {}    -- [player] = { [kind] = clock }
local match = nil
local lobbyPhase = "lobby" -- lobby | match | ending
local parties = {}        -- [id] = { id, size, host, members = {players}, countdownEnd }
local partyOf = {}        -- [player] = party id
local nextPartyId = 0
local monster = nil
local rangerModel = nil

local function now()
	return os.clock()
end

local function getRoot(player)
	local c = player.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end

local function getHum(player)
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

-- ===================== v0.9: world systems =====================
-- Each system is isolated: a failure in one logs a warning but never takes the server down.
local function startSystem(name, fn, ...)
	-- v0.9.7.4: each system starts on its OWN thread. Roblox kills a thread that
	-- never yields ("Script timeout: exhausted allowed execution time"); when that
	-- happened inline it took the whole main chunk with it — no match loop, no
	-- prompts, no players. Spawned, a timeout can only ever kill that one system.
	local args = { ... } -- '...' is not visible inside the spawned closure
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args))
		if not ok then
			warn("[BlackBor] system failed to start: " .. name .. " — " .. tostring(err))
		end
	end)
end
startSystem("Doors", Doors.start, map)
startSystem("Weather", WeatherSys.start, map, R)
startSystem("Props", PropsSys.start, map)
startSystem("Slip", SlipSys.start)
startSystem("Blood", BloodSys.start, map)

-- void guard: if a player ever ends up under the world (a gap in the new scenery, a
-- physics fling), send them back to the right spawn instead of falling forever.
-- The map edges themselves are natural scenery now — this is only a safety net.
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, p in ipairs(Players:GetPlayers()) do
			local root = getRoot(p)
			if root and root.Position.Y < -60 then
				local cf = (lobbyPhase == "match" and map.respawnCF) or (map.lobby and map.lobby.spawnCF)
				if cf then
					local hum = getHum(p)
					if hum then
						hum.PlatformStand = false
					end
					p:RequestStreamAroundAsync(cf.Position)
					if p.Character then
						p.Character:PivotTo(cf)
					end
				end
			end
		end
	end
end)

local function notify(player, text, tone)
	R.Notify:FireClient(player, text, tone or "info")
end

-- v0.9.8: localized notifications — the text is resolved per player's language
-- (Locales.forPlayer reads the "Lang" attribute the server keeps in sync)
local function notifyKey(player, key, tone, ...)
	notify(player, Locales.forPlayer(player, key, ...), tone or "info")
end

local function _notifyAll(text, tone)
	R.Notify:FireAllClients(text, tone or "info")
end

local function matchPlayers()
	local list = {}
	if match then
		for _, p in ipairs(match.order) do
			if match.players[p] then
				table.insert(list, p)
			end
		end
	end
	return list
end

local function notifyTeam(text, tone)
	for _, p in ipairs(matchPlayers()) do
		notify(p, text, tone)
	end
end

-- v0.9.8: team-wide localized notification
local function notifyTeamKey(key, tone, ...)
	for _, p in ipairs(matchPlayers()) do
		notifyKey(p, key, tone, ...)
	end
end

local function rateOk(player, kind, minGap)
	lastReq[player] = lastReq[player] or {}
	local t = lastReq[player][kind]
	if t and now() - t < minGap then
		return false
	end
	lastReq[player][kind] = now()
	return true
end

-- ===================== profiles =====================
local function sendProfile(player)
	local prof = profiles[player]
	if not prof then
		return
	end
	local d = prof.data
	R.Profile:FireClient(player, {
		coins = d.coins, classes = d.classes, cosmetics = d.cosmetics, equipped = d.equipped,
		secondLife = d.secondLife, settings = d.settings, stats = d.stats, canSave = prof.canSave,
	})
	player:SetAttribute("Coins", d.coins)
	player:SetAttribute("Lang", (d.settings and d.settings.lang) or Locales.Default) -- v0.9.8
end

local function saveProfile(player, release)
	local prof = profiles[player]
	if prof and prof.canSave then
		return DataService.save(player, prof.data, release)
	end
	return false
end

-- ===================== lobby =====================
local function updateDecorations()
	for key, part in pairs(map.lobby.decorations) do
		local owned = false
		for _, p in ipairs(Players:GetPlayers()) do
			local prof = profiles[p]
			if prof and prof.data.cosmetics[key] then
				owned = true
			end
		end
		part.Transparency = owned and 0 or 1
	end
end

local function lobbyPlayers()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if not (match and match.players[p]) then
			table.insert(list, p)
		end
	end
	return list
end

local function broadcastLobby()
	local team = {}
	for _, p in ipairs(lobbyPlayers()) do
		local ch = choices[p]
		if ch then
			table.insert(team, { name = p.DisplayName, userId = p.UserId, class = ch.class, party = partyOf[p] })
		end
	end
	local list = {}
	for id, pt in pairs(parties) do
		local names = {}
		for _, m in ipairs(pt.members) do
			table.insert(names, m.DisplayName)
		end
		table.insert(list, {
			id = id, size = pt.size, host = pt.host.DisplayName, hostId = pt.host.UserId, members = names,
			countdown = pt.countdownEnd and math.max(0, math.ceil(pt.countdownEnd - now())) or nil,
		})
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	local inMatch = {}
	for _, p in ipairs(matchPlayers()) do
		table.insert(inMatch, p.DisplayName)
	end
	R.Lobby:FireAllClients({
		phase = lobbyPhase,
		team = team,
		parties = list,
		inMatch = inMatch,
		matchTimeLeft = match and math.max(0, math.floor(match.endsAt - now())) or nil,
	})
end

local function leaveParty(player)
	local id = partyOf[player]
	if not id then
		return
	end
	partyOf[player] = nil
	local pt = parties[id]
	if not pt then
		return
	end
	local i = table.find(pt.members, player)
	if i then
		table.remove(pt.members, i)
	end
	pt.countdownEnd = nil
	if #pt.members == 0 then
		parties[id] = nil
	elseif pt.host == player then
		pt.host = pt.members[1]
	end
end

-- ===================== poses (procedural when no animation IDs) =====================
local baseHip = setmetatable({}, { __mode = "k" })

local function setPose(player, pose)
	if player:GetAttribute("Pose") == pose then
		return
	end
	player:SetAttribute("Pose", pose)
	local hum = getHum(player)
	if not hum then
		return
	end
	-- v0.9.3: Motor6D.C0 is read-only in the current client ("Property is read only"),
	-- so poses are expressed purely through HipHeight; the lying-down view is sold
	-- client-side by a camera roll (Effects.client.luau)
	baseHip[hum] = baseHip[hum] or hum.HipHeight
	local hip = baseHip[hum]
	local anim = Config.Animations
	if pose == "downed" and anim.Downed == 0 then
		hum.HipHeight = 0.2
	elseif pose == "crouch" and anim.Crouch == 0 then
		hum.HipHeight = hip * 0.55
	elseif pose == "sprint" and anim.Run == 0 then
		hum.HipHeight = hip
	elseif pose == "tired" and anim.Tired == 0 then
		hum.HipHeight = hip
	else
		hum.HipHeight = hip
	end
end

-- ===================== gear on the character =====================
local function equipGear(player)
	local character = player.Character
	local prof = profiles[player]
	if not character then
		return
	end
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if head and not head:FindFirstChild("BB_FlashAtt") then
		local att = Instance.new("Attachment")
		att.Name = "BB_FlashAtt"
		att.Position = Vector3.new(0.4, -0.2, -0.6)
		att.Parent = head
		local spot = Instance.new("SpotLight")
		spot.Name = "Flash"
		spot.Range = Config.FlashRange
		spot.Angle = 45
		spot.Brightness = Config.FlashBrightness
		spot.Shadows = true
		spot.Face = Enum.NormalId.Front
		spot.Enabled = false
		spot.Parent = att
	end
	local flashCos = prof and Config.cosmetic(prof.data.equipped.flash)
	local att = head and head:FindFirstChild("BB_FlashAtt")
	if att and att:FindFirstChild("Flash") then
		att.Flash.Color = flashCos and flashCos.color or Color3.fromRGB(255, 226, 170)
	end
	if torso and not character:FindFirstChild("BB_Vest") then
		local vest = Instance.new("Part")
		vest.Name = "BB_Vest"
		vest.Size = torso.Size + Vector3.new(0.12, -0.2, 0.12)
		vest.CFrame = torso.CFrame
		vest.CanCollide = false
		vest.CanQuery = false
		vest.CanTouch = false
		vest.Massless = true
		vest.Material = Enum.Material.Fabric
		local w = Instance.new("WeldConstraint")
		w.Part0 = torso
		w.Part1 = vest
		w.Parent = vest
		vest.Parent = character
	end
	local jacket = prof and Config.cosmetic(prof.data.equipped.jacket)
	local vest = character:FindFirstChild("BB_Vest")
	if vest then
		vest.Color = jacket and jacket.color or Color3.fromRGB(70, 80, 70)
	end
end

local function setFlash(player, ps, on)
	ps.flash = on and ps.charge > 0
	player:SetAttribute("Flash", ps.flash)
	local head = player.Character and player.Character:FindFirstChild("Head")
	local att = head and head:FindFirstChild("BB_FlashAtt")
	if att and att:FindFirstChild("Flash") then
		att.Flash.Enabled = ps.flash
	end
end

-- ===================== match state helpers =====================
local function newPS(player, class)
	local cls = Config.class(class)
	return {
		class = cls.key, status = "active", health = Config.MaxHealth,
		lang = (profiles[player] and profiles[player].data.settings.lang) or Locales.Default, -- v0.9.8
		stamina = Config.StaminaMax * (cls.staminaMult or 1), exhausted = false, lastSprint = 0,
		sprintReq = false, crouchReq = false, flash = false, hasFlash = false,
		charge = Config.BatterySeconds, spares = Config.StartSpareBatteries, medkits = 0, tokens = 0,
		carry = {}, abilityReadyAt = 0, abilityUsed = false, hiddenUntil = 0,
		downedAt = 0, outAt = 0, secondLifeUsed = false, lastRadio = -99, revives = 0, found = 0,
		revivingUntil = 0, lastPos = nil,
	}
end

local function syncPS(player, ps)
	player:SetAttribute("Status", ps.status)
	player:SetAttribute("Class", ps.class)
	player:SetAttribute("Health", math.floor(ps.health))
	player:SetAttribute("Stamina", math.floor(ps.stamina))
	player:SetAttribute("StaminaMax", Config.StaminaMax * (Config.class(ps.class).staminaMult or 1))
	player:SetAttribute("Exhausted", ps.exhausted)
	player:SetAttribute("HasFlash", ps.hasFlash)
	player:SetAttribute("Battery", math.floor(ps.charge))
	player:SetAttribute("Spares", ps.spares)
	player:SetAttribute("Medkits", ps.medkits)
	player:SetAttribute("Tokens", ps.tokens)
	player:SetAttribute("Carry", table.concat(ps.carry, ","))
	player:SetAttribute("AbilityLeft", math.max(0, math.ceil(ps.abilityReadyAt - now())))
	player:SetAttribute("AbilityUsed", ps.abilityUsed)
	player:SetAttribute("BleedLeft", ps.status == "downed" and math.max(0, math.ceil(Config.BleedOutSeconds - (now() - ps.downedAt))) or 0)
	player:SetAttribute("SecondLife", profiles[player] and profiles[player].data.secondLife and not ps.secondLifeUsed or false)
end

local function carryCount(ps)
	return #ps.carry
end

local function _hasItem(ps, key)
	return table.find(ps.carry, key) ~= nil
end

local function takeItem(ps, key)
	local i = table.find(ps.carry, key)
	if i then
		table.remove(ps.carry, i)
		return true
	end
	return false
end

-- ===================== items =====================
local ITEM_LOOK = {
	fuel = { size = Vector3.new(1.2, 1.6, 0.8), color = Color3.fromRGB(190, 40, 30), material = Enum.Material.Metal, text = "Fuel can" },
	antenna = { size = Vector3.new(1.6, 0.8, 1.2), color = Color3.fromRGB(120, 125, 130), material = Enum.Material.DiamondPlate, text = "Antenna unit" },
	relayFuse = { size = Vector3.new(0.5, 1.1, 0.5), color = Color3.fromRGB(220, 200, 120), material = Enum.Material.Glass, text = "Relay fuse" },
	bunkerKey = { size = Vector3.new(0.3, 0.1, 0.9), color = Color3.fromRGB(200, 170, 80), material = Enum.Material.Metal, text = "Bunker key" },
	token = { size = Vector3.new(0.15, 0.9, 0.9), color = Color3.fromRGB(230, 200, 120), material = Enum.Material.Metal, text = "Rescue token" },
	battery = { size = Vector3.new(0.4, 0.8, 0.4), color = Color3.fromRGB(70, 160, 90), material = Enum.Material.SmoothPlastic, text = "Battery" },
	medkit = { size = Vector3.new(1, 0.6, 0.8), color = Color3.fromRGB(230, 230, 230), material = Enum.Material.SmoothPlastic, text = "Medkit" },
	evidence = { size = Vector3.new(0.9, 0.08, 1.2), color = Color3.fromRGB(225, 215, 190), material = Enum.Material.SmoothPlastic, text = "Evidence" },
}

local function spawnItem(kind, id, pos)
	local look = ITEM_LOOK[kind] or ITEM_LOOK.evidence
	local p = Instance.new("Part")
	p.Name = "Item_" .. (id ~= "" and id or kind)
	p.Anchored = true
	p.CanCollide = false
	p.Size = look.size
	p.Color = look.color
	p.Material = look.material
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	p:SetAttribute("ItemKind", kind)
	if kind == "battery" or kind == "medkit" or kind == "token" then
		p:SetAttribute("Clue", "item")
	end
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "Prompt"
	pp.ActionText = kind == "evidence" and "Examine" or "Pick up"
	pp.ObjectText = kind == "evidence" and (Config.Evidence[id] and Config.Evidence[id].name or "Evidence") or look.text
	pp.HoldDuration = Config.BaseHold.pickup
	pp.MaxActivationDistance = 8
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.GamepadKeyCode = Enum.KeyCode.ButtonX
	pp:SetAttribute("Kind", kind == "evidence" and "evidence" or "item")
	pp:SetAttribute("Id", kind == "evidence" and id or kind)
	pp:SetAttribute("HoldKey", "pickup")
	pp.Parent = p
	p.Parent = map.items
	return p
end

-- ===================== quests (computed from match state) =====================
local function questList(m)
	local q = {}
	-- every stage: English text, Russian translation, hint (shown under the current step)
	local RU = {
		["Find a fuel can"] = { "Найди канистру с топливом", "Иди к жёлтому маркеру на карте (слева сверху). Подбери канистру — E." },
		["Refuel and start the generator"] = { "Заправь и запусти генератор", "Генератор — у станции смотрителей. Подойди и держи E." },
		["Find the antenna unit"] = { "Найди антенный блок", "Следуй за маркером на карте. Подобрать — E." },
		["Power the tower"] = { "Подай питание на вышку", "Щиток стоит у подножия пожарной вышки. Держи E." },
		["Climb to the console and fit the unit"] = { "Поднимись к пульту и установи блок", "Поднимись по лестнице вышки, у пульта держи E." },
		["Tune the signal"] = { "Настрой сигнал", "Держи E у пульта наверху вышки, пока сигнал не поймается." },
		["Open the gate: panel (needs the relay) or the manual winch"] = { "Открой ворота: пульт (нужен ретранслятор) или ручная лебёдка", "Один держит лебёдку (E), остальные проходят. Пульт в будке работает, только если включён ретранслятор." },
		["Everyone into the car"] = { "Все в машину", "Машина стоит за воротами. Сесть — E." },
		["Find the relay fuse"] = { "Найди предохранитель ретранслятора", "Ищи на болоте. Подобрать — E." },
		["Switch on the batteries"] = { "Включи батареи", "Батарейный шкаф рядом с ретранслятором. Держи E." },
		["Insert the fuse"] = { "Вставь предохранитель", "Подойди к ретранслятору и держи E." },
		["Tune the relay"] = { "Настрой ретранслятор", "Держи E у ретранслятора." },
		["Find the record in the station archive — no lights"] = { "Найди запись в архиве станции — без света", "Архив тёмный: выключи фонарь (F), иначе запись не найти." },
		["Find the token in the swamp"] = { "Найди жетон на болоте", "Жетон спасения даёт одно бесплатное самовозрождение." },
		["Open the bunker with the key"] = { "Открой бункер ключом", "Ключ — одна из улик. Бункер отмечен на карте." },
		["Tune 41.7 on the bunker console"] = { "Настрой 41.7 на пульте бункера", "Держи E у пульта в бункере." },
		["Convince the ranger to come with you"] = { "Уговори смотрителя пойти с тобой", "Подойди к нему и нажми E." },
		["Lead him to the old trail in the north-west"] = { "Отведи его к старой тропе на северо-западе", "Не убегай далеко: он идёт медленно." },
	}
	local function stage(text, done)
		local key = string.gsub(text, " %(%d/%d%)$", "")
		local tr = RU[key]
		local ru, hint = tr and tr[1], tr and tr[2]
		if not tr then
			local n = string.match(text, "%((%d/%d)%)$")
			if string.find(text, "photos", 1, true) then
				ru, hint = "Найди фото в лагере (" .. (n or "") .. ")", "Лагерь экспедиции отмечен на карте палаткой. Подобрать — E."
			elseif string.find(text, "records", 1, true) then
				ru, hint = "Собери записи (" .. (n or "") .. ")", "Записи — улики, разбросанные по лесу."
			end
		end
		return { text = text, done = done and true or false, ru = ru, hint = hint }
	end
	table.insert(q, { id = "power", title = "Power the station", main = true,
		stages = { stage("Find a fuel can", m.fuelFound), stage("Refuel and start the generator", m.generatorOn) },
		status = m.generatorOn and "done" or "active" })
	if m.generatorOn then
		table.insert(q, { id = "tower", title = "Fire tower", main = true,
			stages = { stage("Find the antenna unit", m.antennaFound or m.antennaInstalled), stage("Power the tower", m.towerPower),
				stage("Climb to the console and fit the unit", m.antennaInstalled), stage("Tune the signal", m.signalSent) },
			status = m.signalSent and "done" or "active" })
	end
	if m.signalSent then
		table.insert(q, { id = "evac", title = "Evacuation", main = true,
			stages = { stage("Open the gate: panel (needs the relay) or the manual winch", m.gateOpen), stage("Everyone into the car", false) },
			status = "active" })
	end
	table.insert(q, { id = "relay", title = "Swamp relay", main = false,
		stages = { stage("Find the relay fuse", m.relayFuseFound or m.relayFuseInstalled), stage("Switch on the batteries", m.relayPower),
			stage("Insert the fuse", m.relayFuseInstalled), stage("Tune the relay", m.relayOn) },
		status = m.relayOn and "done" or "active", hint = "Opens a shortcut and powers the gate, but jams the radio." })
	local photos = 0
	for _, id in ipairs(Config.Photos) do
		if m.evidence[id] then
			photos += 1
		end
	end
	table.insert(q, { id = "photos", title = "Expedition photos", main = false,
		stages = { stage(string.format("Find the photos at the camp (%d/3)", photos), photos >= 3) }, status = photos >= 3 and "done" or "active" })
	table.insert(q, { id = "archive", title = "The dark archive", main = false,
		stages = { stage("Find the record in the station archive — no lights", m.evidence.recordArchive) }, status = m.evidence.recordArchive and "done" or "active" })
	table.insert(q, { id = "token", title = "Rescue token", main = false,
		stages = { stage("Find the token in the swamp", m.tokenFound) }, status = m.tokenFound and "done" or "active" })
	local records = 0
	for _, id in ipairs(Config.Records) do
		if m.evidence[id] then
			records += 1
		end
	end
	if records > 0 then
		table.insert(q, { id = "silence", title = "Radio silence", main = false,
			stages = { stage(string.format("Collect the records (%d/3)", records), records >= 3), stage("Open the bunker with the key", m.bunkerOpen),
				stage("Tune 41.7 on the bunker console", false) }, status = "active" })
	end
	if m.rangerFound then
		table.insert(q, { id = "debt", title = "Forest debt", main = false, secret = true,
			stages = { stage("Convince the ranger to come with you", m.rangerFollowing), stage("Lead him to the old trail in the north-west", false) }, status = "active" })
	end
	return q
end

local function recordsCount(m)
	local n = 0
	for _, id in ipairs(Config.Records) do
		if m.evidence[id] then
			n += 1
		end
	end
	return n
end

-- Where the radio points: the current main objective
local function objectivePos(m)
	if m.rangerFollowing then
		return map.hiddenExitPos
	end
	if not m.fuelFound and m.itemParts.fuel then
		return m.itemParts.fuel.Position
	end
	if not m.generatorOn then
		return map.prompts.generator.Parent.Position
	end
	if not (m.antennaFound or m.antennaInstalled) and m.itemParts.antenna then
		return m.itemParts.antenna.Position
	end
	if not m.towerPower then
		return map.prompts.towerPower.Parent.Position
	end
	if not m.signalSent then
		return map.prompts.towerPanel.Parent.Position
	end
	return map.car.PrimaryPart.Position
end

local function broadcastMatch()
	if not match then
		return
	end
	local m = match
	local team = {}
	for _, p in ipairs(m.order) do
		local ps = m.players[p]
		if ps then
			table.insert(team, { name = p.DisplayName, userId = p.UserId, status = ps.status, class = ps.class, health = math.floor(ps.health) })
		end
	end
	local ev = {}
	for id in pairs(m.evidence) do
		table.insert(ev, id)
	end
	R.Match:FireAllClients({
		active = true, id = m.id, timeLeft = math.max(0, m.endsAt - now()), quests = questList(m), team = team, objective = objectivePos(m),
		evidence = ev, radioJamUntil = m.jamUntil, threatTier = m.threatTier,
	})
end

local function markDirty()
	if match then
		match.dirty = true
	end
end

-- ===================== threat events, radio =====================
local function threatEvent(key, pos)
	if match then
		match.threat:add(Config.Threat.Events[key] or 0, pos)
	end
end

local function radioAll(text, kind)
	if not match then
		return
	end
	table.insert(match.radioLog, { text = text, kind = kind })
	if #match.radioLog > 12 then
		table.remove(match.radioLog, 1)
	end
	match.lastCall = { text = text, fake = kind == "fake" }
	for _, p in ipairs(matchPlayers()) do
		R.Radio:FireClient(p, text, kind)
	end
end

-- v0.9.8: per-player localized radio line (the log keeps the English text as a
-- stable fallback for late-join sync; each client receives its own language)
local function radioKeyAll(key, kind)
	if not match then
		return
	end
	local m = match
	local enText = Locales.get("en", key)
	table.insert(m.radioLog, { text = enText, kind = kind })
	if #m.radioLog > 12 then
		table.remove(m.radioLog, 1)
	end
	m.lastCall = { text = enText, fake = kind == "fake" }
	for _, p in ipairs(matchPlayers()) do
		local ps = m.players[p]
		R.Radio:FireClient(p, Locales.get(ps and ps.lang or Locales.Default, key), kind)
	end
end

-- ===================== tracks =====================
local function dropTrack(pos, look)
	if not match then
		return
	end
	local t = Instance.new("Part")
	t.Name = "Track"
	t.Anchored = true
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	t.CastShadow = false
	t.Size = Vector3.new(0.9, 0.08, 1.6)
	t.Color = Color3.fromRGB(28, 24, 22)
	t.Material = Enum.Material.Mud
	t.Transparency = 0.25
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, -1)
	end
	t.CFrame = CFrame.lookAt(pos + Vector3.new(0, 0.05, 0), pos + Vector3.new(0, 0.05, 0) + flatLook.Unit)
	t:SetAttribute("Clue", "track")
	t:SetAttribute("T", workspace:GetServerTimeNow())
	t.Parent = map.tracks
	local all = map.tracks:GetChildren()
	if #all > 140 then
		all[1]:Destroy()
	end
end

-- ===================== downed / rescue =====================
local revivePrompts = {}

local function removeRevivePrompt(player)
	if revivePrompts[player] then
		revivePrompts[player]:Destroy()
		revivePrompts[player] = nil
	end
	local root = getRoot(player)
	local bb = root and root:FindFirstChild("HelpTag")
	if bb then
		bb:Destroy()
	end
end

-- v0.8: a red "HELP" tag over a downed player, visible through trees for teammates
local function addHelpTag(player, root)
	if not root or root:FindFirstChild("HelpTag") then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "HelpTag"
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.Size = UDim2.fromOffset(150, 58)
	bb.StudsOffset = Vector3.new(0, 4.2, 0)
	bb.MaxDistance = 600
	bb.ResetOnSpawn = false
	local t = Instance.new("TextLabel")
	t.Name = "Title"
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, 0, 34)
	t.Font = Enum.Font.Creepster
	t.Text = "HELP"
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(235, 40, 40)
	t.TextStrokeTransparency = 0.2
	t.Parent = bb
	local n = Instance.new("TextLabel")
	n.Name = "Who"
	n.BackgroundTransparency = 1
	n.Position = UDim2.fromOffset(0, 34)
	n.Size = UDim2.new(1, 0, 0, 20)
	n.Font = Enum.Font.GothamBold
	n.Text = player.DisplayName .. " · hold E"
	n.TextScaled = true
	n.TextColor3 = Color3.fromRGB(255, 225, 225)
	n.TextStrokeTransparency = 0.3
	n.Parent = bb
	bb.PlayerToHideFrom = player
	bb.Parent = root
end

local function standUp(player, ps, health)
	ps.status = "active"
	ps.health = health
	ps.downedAt = 0
	removeRevivePrompt(player)
	setPose(player, "stand")
	local hum = getHum(player)
	if hum then
		hum.WalkSpeed = Config.WalkSpeed
	end
	syncPS(player, ps)
	R.Fx:FireAllClients("revived", player)
	markDirty()
end

local function knockDown(player, ps)
	if ps.status ~= "active" and ps.status ~= "holding" then
		return
	end
	if ps.status == "holding" then
		match.winchHolder = nil
		if not match.gateElectric then
			match.gateOpen = false
			MapBuilder.tweenGate(map, false)
		end
	end
	ps.status = "downed"
	ps.health = 0
	ps.downedAt = now()
	setFlash(player, ps, false)
	setPose(player, "downed")
	local hum = getHum(player)
	if hum then
		hum.WalkSpeed = Config.DownedSpeed
	end
	local root = getRoot(player)
	if root then
		local pp = Instance.new("ProximityPrompt")
		pp.Name = "RevivePrompt"
		pp.ActionText = "Revive"
		pp.ObjectText = player.DisplayName
		pp.HoldDuration = Config.BaseHold.revive
		pp.MaxActivationDistance = 8
		pp.RequiresLineOfSight = false
		pp.KeyboardKeyCode = Enum.KeyCode.E
		pp.GamepadKeyCode = Enum.KeyCode.ButtonX
		pp:SetAttribute("Kind", "revive")
		pp:SetAttribute("Id", tostring(player.UserId))
		pp:SetAttribute("HoldKey", "revive")
		pp:SetAttribute("OwnerId", player.UserId)
		pp.Parent = root
		revivePrompts[player] = pp
		if #match.order > 1 then
			addHelpTag(player, root)
		end
	end
	syncPS(player, ps)
	R.Fx:FireAllClients("downed", player)
	for _, p in ipairs(matchPlayers()) do
		if p ~= player then
			R.Fx:FireClient(p, "signal", { from = player.DisplayName, key = "Help", pos = root and root.Position })
		end
	end
	-- v0.8: solo run -> nobody can carry you. Offer "try again" / "back to lobby".
	if match and #match.order == 1 then
		R.Fx:FireClient(player, "soloDown")
	end
	markDirty()
end

local function knockOut(player, ps)
	-- bled out: you are carried off, then wake up at the ranger station
	ps.status = "out"
	ps.outAt = now()
	removeRevivePrompt(player)
	local root = getRoot(player)
	if root then
		root.Anchored = true
		player.Character:PivotTo(CFrame.new(1500, 400, 1500))
	end
	threatEvent("knockout")
	syncPS(player, ps)
	notify(player, "Darkness… You were dragged into the woods. You'll wake up at the station.", "bad")
	notifyTeam(player.DisplayName .. " is missing. They'll wake up at the ranger station.", "bad")
	markDirty()
end

local function onAttack(player)
	if not match then
		return
	end
	local ps = match.players[player]
	if not ps or (ps.status ~= "active" and ps.status ~= "holding") then
		return
	end
	ps.health -= Config.MonsterDamage
	R.Fx:FireClient(player, "hit")
	if ps.health <= 0 then
		knockDown(player, ps)
	else
		syncPS(player, ps)
		notify(player, "You're hurt! Find a medkit or stay close to the team.", "bad")
	end
end

-- ===================== ranger NPC (secret ending) =====================
local function buildRanger()
	local model = Instance.new("Model")
	model.Name = "RangerIlyin"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CanCollide = false
	root.CFrame = map.rangerSpot
	root.Parent = model
	local function add(size, off, color, name)
		local p = Instance.new("Part")
		p.Name = name or "Part"
		p.Size = size
		p.CFrame = root.CFrame * off
		p.Color = color
		p.CanCollide = false
		p.Massless = true
		p.Parent = model
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		return p
	end
	add(Vector3.new(2, 2.2, 1), CFrame.new(0, 0.6, 0), Color3.fromRGB(70, 90, 60), "Torso")
	add(Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 2.3, 0), Color3.fromRGB(200, 170, 150), "Head")
	add(Vector3.new(1.4, 0.4, 1.4), CFrame.new(0, 2.95, 0), Color3.fromRGB(60, 75, 50), "Cap")
	for _, x in ipairs({ -0.5, 0.5 }) do
		add(Vector3.new(0.8, 2, 0.8), CFrame.new(x, -1.5, 0), Color3.fromRGB(50, 55, 45))
	end
	for _, x in ipairs({ -1.4, 1.4 }) do
		add(Vector3.new(0.6, 2, 0.6), CFrame.new(x, 0.5, 0), Color3.fromRGB(70, 90, 60))
	end
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 2.5
	hum.WalkSpeed = 13
	hum.DisplayName = "Ranger Ilyin"
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	hum.NameDisplayDistance = 25
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "Prompt"
	pp.ActionText = "Talk"
	pp.ObjectText = "Exhausted ranger"
	pp.HoldDuration = Config.BaseHold.ranger
	pp.MaxActivationDistance = 9
	pp.RequiresLineOfSight = false
	pp:SetAttribute("Kind", "ranger")
	pp:SetAttribute("Id", "")
	pp:SetAttribute("HoldKey", "ranger")
	pp.Parent = root
	model.PrimaryPart = root
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Parent = map.root
	root.Anchored = true
	return model
end

local function setPrompt(pp, action, object, holdKey)
	pp.ActionText = action
	if object then
		pp.ObjectText = object
	end
	if holdKey then
		pp:SetAttribute("HoldKey", holdKey)
		pp.HoldDuration = Config.BaseHold[holdKey] or 0
	end
end

-- ===================== match lifecycle =====================
local endMatch -- forward

local function resetPrompts()
	local P = map.prompts
	for key, pp in pairs(P) do
		pp.Enabled = true
	end
	-- v0.9.8: the car prompt belongs to the arrival scene — it goes live when the
	-- car halts at the gate (init.server: finishArrival), not at match start
	P.car.Enabled = false
	P.console.Enabled = false
	P.hiddenExit.Enabled = false
	setPrompt(P.generator, "Refuel the generator", "Needs a fuel can", "refuel")
	setPrompt(P.towerPanel, "Fit the antenna unit", "Tower console", "install")
	setPrompt(P.relayPanel, "Insert the fuse", "Relay", "install")
	setPrompt(P.winch, "Hold the winch", "Manual gate", "winch")
end

local function shuffle(t)
	for i = #t, 2, -1 do
		local j = math.random(1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

local function placeMatchItems(m)
	local function pick(list)
		return list[math.random(1, #list)]
	end
	m.itemParts = {}
	m.itemHome = {}
	for _, key in ipairs({ "fuel", "antenna", "relayFuse", "bunkerKey" }) do
		local pos = pick(map.spots[key])
		m.itemParts[key] = spawnItem(key, key, pos)
		m.itemHome[key] = pos
	end
	m.itemParts.token = spawnItem("token", "token", pick(map.spots.token))
	local photoSpots = shuffle(table.clone(map.spots.photo))
	for i, id in ipairs(Config.Photos) do
		spawnItem("evidence", id, photoSpots[i])
	end
	spawnItem("evidence", "recordArchive", map.spots.recordArchive)
	spawnItem("evidence", "recordBunker", map.spots.recordBunker)
	-- containers: a few batteries and medkits, the rest empty (never refilled)
	local contents = {}
	local nBat = math.random(6, 8)
	local nMed = math.random(2, 4)
	for _ = 1, nBat do
		table.insert(contents, "battery")
	end
	for _ = 1, nMed do
		table.insert(contents, "medkit")
	end
	while #contents < #map.containers do
		table.insert(contents, "empty")
	end
	shuffle(contents)
	for i, c in ipairs(map.containers) do
		c.contents = contents[i]
	end
	-- a few batteries simply lying on the ground
	local ground = shuffle(table.clone(map.spots.ground))
	for i = 1, math.random(2, 4) do
		spawnItem("battery", "battery", ground[i] + Vector3.new(0, 0.5, 0))
	end
end

local function members()
	local list = {}
	if not match or match.ended then
		return list
	end
	for _, p in ipairs(matchPlayers()) do
		local ps = match.players[p]
		local root = getRoot(p)
		if ps and root and (ps.status == "active" or ps.status == "downed" or ps.status == "holding") then
			local cls = Config.class(ps.class)
			local vel = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
			local inSafe = false
			if match.generatorOn and (root.Position - Vector3.new(60, 0, 60)).Magnitude < 22 then
				inSafe = true
			end
			table.insert(list, {
				player = p, pos = root.Position, look = root.CFrame.LookVector,
				sprinting = ps.sprinting, crouching = ps.crouchReq, moving = vel.Magnitude > 2,
				flash = ps.flash, noiseMult = ps.crouchReq and (cls.crouchNoiseMult or 1) or 1,
				reviving = ps.revivingUntil > now(), hidden = ps.crouchReq and ps.hiddenUntil > now(),
				downed = ps.status == "downed", safe = inSafe,
			})
		end
	end
	return list
end

local function sendToLobby(player)
	local ps = match and match.players[player]
	if ps then
		setFlash(player, ps, false)
	end
	removeRevivePrompt(player)
	setPose(player, "stand")
	player:SetAttribute("Status", "lobby")
	player:SetAttribute("Flash", false)
	player.CameraMode = Enum.CameraMode.Classic
	local root = getRoot(player)
	local hum = getHum(player)
	if root then
		root.Anchored = false
		for _, w in ipairs(root:GetChildren()) do
			if w.Name == "SeatWeld" then
				w:Destroy()
			end
		end
	end
	if hum then
		hum.WalkSpeed = 16
	end
	if player.Character then
		player.Character:PivotTo(map.lobby.spawnCF)
	end
end

-- v0.9.4.2: the flashlight is an item you PICK UP, not something handed to you —
-- one pickup lies at each player's wake-up spot in the forest
local function spawnFlashPickup(p, atCF)
	if not map then
		return
	end
	local old = map.root:FindFirstChild("BB_FlashPickup_" .. p.UserId, true)
	if old then
		old:Destroy()
	end
	local gy = MapBuilder.groundY(atCF.X, atCF.Z)
	local body = Instance.new("Part")
	body.Name = "BB_FlashPickup_" .. p.UserId
	body.Size = Vector3.new(0.34, 0.34, 1.15)
	body.Color = Color3.fromRGB(44, 48, 52)
	body.Material = Enum.Material.Metal
	body.CFrame = CFrame.new(atCF.X, gy + 0.22, atCF.Z) * CFrame.Angles(0, 0.6, 0)
	body.CanCollide = false
	body.Parent = map.root
	local lens = Instance.new("Part")
	lens.Name = "Lens"
	lens.Size = Vector3.new(0.4, 0.4, 0.12)
	lens.Color = Color3.fromRGB(255, 240, 200)
	lens.Material = Enum.Material.Neon
	lens.CFrame = body.CFrame * CFrame.new(0, 0, -0.62)
	lens.CanCollide = false
	lens.Parent = body
	local glow = Instance.new("PointLight")
	glow.Range = 6
	glow.Brightness = 0.7
	glow.Color = Color3.fromRGB(255, 235, 190)
	glow.Shadows = false
	glow.Parent = body
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Take flashlight"
	prompt.ObjectText = "Flashlight"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player)
		if player ~= p then
			return
		end
		local ps = match and match.players and match.players[player]
		if not ps or ps.hasFlash then
			return
		end
		ps.hasFlash = true
		syncPS(player, ps)
		if body.Parent then
			body:Destroy()
		end
		notify(player, "Flashlight picked up. [F] toggles it, battery drains while on.", "info")
		R.Fx:FireClient(player, "flashClick")
	end)
end

-- v0.9.4: put a player at the forest spawn — used immediately when the cutscene is
-- disabled, and by the cutscene itself once the car has crashed. v0.9.4.2: wakes up
-- inside the dense forest (map.forestCF), with the flashlight pickup at their feet.
local function placeInForest(p, i)
	local base = (map and map.forestCF) or CFrame.new(0, 4, 268)
	local cf = base * CFrame.new((i - 3.5) * 3, 0, 0)
	pcall(function()
		p:RequestStreamAroundAsync(cf.Position)
	end)
	local c = p.Character
	if c then
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
			end
		end
		c:PivotTo(cf)
	end
	local hum = getHum(p)
	if hum then
		hum.WalkSpeed = Config.WalkSpeed
		hum.JumpPower = 50
	end
	spawnFlashPickup(p, cf.Position + Vector3.new(1.6, 0, 1.1))
end

local function startMatch(team)
	local m = {
		id = HttpService:GenerateGUID(false),
		startT = now(), endsAt = now() + Config.MatchMinutes * 60,
		players = {}, order = {}, left = {}, ended = false,
		evidence = {}, evidenceBy = {}, radioLog = {}, rewarded = {},
		threat = Threat.new(), threatTier = 0, jamUntil = 0,
		falseTrust = 0, fake = nil, nextFake = now() + 360, lastCall = nil,
		events = {}, eventsDone = {}, boarded = {}, seatOf = {}, holderId = nil,
		-- v0.9.7.6: the evacuation scenario runs as an explicit state machine —
		-- idle -> arriving -> stopped -> entering -> driving -> arrived -> exiting -> done.
		-- Every transition prints a [CAR] line with the time since the tower signal.
		carState = "idle", carSignalAt = nil, fullBoardAt = nil,
		dirty = true,
	}
	match = m
	MapBuilder.reset(map)
	Doors.reset() -- broken/kicked doors are rebuilt closed for the new match
	placeMatchItems(m)
	if rangerModel then
		rangerModel:Destroy()
	end
	rangerModel = buildRanger()
	m.ranger = rangerModel
	resetPrompts()
	if not monster then
		monster = Monster.new(map.root, {
			members = members,
			threat = m.threat,
			groundY = MapBuilder.groundY,
			onAttack = onAttack,
			dropTrack = dropTrack,
			elevatedSpot = function(pos)
				if (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(map.towerCab.X, 0, map.towerCab.Z)).Magnitude < 12 then
					return map.towerCab + Vector3.new(4, -1.5, 4)
				end
				return nil
			end,
		})
	end
	monster.hooks.threat = m.threat
	monster:reset()
	-- random events for this match (details change, rules don't)
	local pool = shuffle({ "boothLight", "tentTracks", "markerVanish", "silhouette", "eyes" })
	for i = 1, 4 do
		m.events[pool[i]] = now() + math.random(240, 1100)
	end
	lobbyPhase = "match"
	for i, p in ipairs(team) do
		local ch = choices[p]
		local ps = newPS(p, ch and ch.class or "Novice")
		m.players[p] = ps
		table.insert(m.order, p)
		p.CameraMode = Enum.CameraMode.LockFirstPerson
		equipGear(p)
		local hum = getHum(p)
		if hum then
			hum.WalkSpeed = Config.WalkSpeed
			if Config.Intro and Config.Intro.Enabled then
				-- the cutscene owns movement until the crash; placeInForest restores it
				hum.JumpPower = 0
			end
		end
		syncPS(p, ps)
		setPose(p, "stand")
		local prof = profiles[p]
		if prof then
			prof.data.lastClass = ps.class
		end
	end
	-- v0.9.4: match-start cutscene — the team rides the crash intro into the forest;
	-- the class/text intro (R.Intro) is delivered when they wake up there.
	-- With Config.Intro.Enabled = false everyone is placed immediately instead.
	local function fireTextIntro(p)
		local ps = m.players[p]
		if ps then
			R.Intro:FireClient(p, ps.class)
		end
	end
	if Config.Intro and Config.Intro.Enabled then
		IntroCut.play({
			map = map,
			R = R,
			team = team,
			placeInForest = placeInForest,
			onAwake = fireTextIntro,
		})
	else
		for i, p in ipairs(team) do
			placeInForest(p, i)
			fireTextIntro(p)
		end
	end
	task.delay(12, function()
		if match == m and not m.ended then
			radioAll(Config.RadioReal[1], "real")
		end
	end)
	broadcastLobby()
	markDirty()
end

local function abortMatch()
	if match then
		match.ended = true
	end
	if monster then
		monster:hide()
	end
	match = nil
	lobbyPhase = "lobby"
	broadcastLobby()
end

-- ===================== endings & rewards =====================
endMatch = function(key, extra)
	local m = match
	if not m or m.ended then
		return
	end
	m.ended = true
	lobbyPhase = "ending"
	if monster then
		monster:hide()
	end
	local def = Config.Endings[key]
	local text = def.text
	if key == "onestays" then
		text = string.format(text, extra and extra.holderName or "Someone")
	end
	local evNames = {}
	for id in pairs(m.evidence) do
		table.insert(evNames, Config.Evidence[id].name)
	end
	local sideDone = 0
	for _, q in ipairs(questList(m)) do
		if not q.main and q.status == "done" then
			sideDone += 1
		end
	end
	local towers = (m.signalSent and 1 or 0) + (m.relayOn and 1 or 0)
	local fates = {}
	for _, p in ipairs(m.order) do
		local ps = m.players[p]
		if ps then
			local fate = "left with everyone"
			if key == "onestays" and m.holderId == p.UserId then
				fate = "stayed at the winch"
			elseif key == "wrongvoice" then
				fate = "vanished on the road"
			elseif key == "dawn" then
				fate = ps.status == "out" and "found unconscious at dawn" or "waited for dawn"
			elseif (key == "signal" or key == "onestays") and not m.boarded[p] then
				fate = "missed the car — reached the highway at dawn"
			end
			table.insert(fates, p.DisplayName .. " (" .. Config.class(ps.class).name .. ") — " .. fate)
		end
	end
	for _, p in ipairs(m.order) do
		local ps = m.players[p]
		local prof = profiles[p]
		if ps and prof and not m.rewarded[p.UserId] and prof.data.lastMatchId ~= m.id then
			m.rewarded[p.UserId] = true
			local rw = Config.Rewards
			local coins = rw.Participation + ps.found * rw.Evidence + ps.revives * rw.Revive + sideDone * rw.SideQuest + towers * rw.Tower + (rw.Ending[key] or 0)
			if key == "onestays" and m.holderId == p.UserId then
				coins += rw.HolderBonus
			end
			local d = prof.data
			d.coins += coins
			d.lastMatchId = m.id
			d.stats.matches += 1
			d.stats.evidence += ps.found
			d.stats.revives += ps.revives
			if key ~= "dawn" and key ~= "wrongvoice" then
				d.stats.escapes += 1
			end
			d.stats.endings[key] = true
			task.spawn(saveProfile, p, false)
			sendProfile(p)
			R.Ending:FireClient(p, {
				key = key, title = def.title, tone = def.tone, text = text, evidence = evNames,
				holderName = extra and extra.holderName, -- v0.9.8: client localizes the "onestays" %s
				fates = fates, coins = coins, revives = ps.revives, found = ps.found, sideDone = sideDone,
				threatLog = { noise = math.floor(m.threat.log.noise), light = math.floor(m.threat.log.light), paths = math.floor(m.threat.log.paths), split = math.floor(m.threat.log.split) },
			})
		end
	end
	task.delay(Config.EndingSeconds, function()
		for _, p in ipairs(m.order) do
			if m.players[p] and p.Parent then
				sendToLobby(p)
			end
		end
		if match == m then
			match = nil
		end
		lobbyPhase = "lobby"
		map.carEngine:Stop()
		broadcastLobby()
	end)
end

-- v0.9.7: where a rider steps out when the car halts. The spot is checked for
-- solid ground (a raycast, the car itself excluded) and sits a full body-width
-- clear of the hull, so the character can never land under or inside the car.
-- Returns the landing position and the side of the car it is on.
local function exitSpot(seatPos)
	local bb = map.car and map.car.PrimaryPart
	if not (bb and bb.Parent) then
		return nil, 1
	end
	local preferred = seatPos.X >= bb.Position.X and 1 or -1
	for _, sgn in ipairs({ preferred, -preferred }) do
		local x = bb.Position.X + sgn * 5.4
		local gy = MapBuilder.groundY(x, seatPos.Z)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { map.car }
		local hit = workspace:Raycast(Vector3.new(x, gy + 7, seatPos.Z), Vector3.new(0, -14, 0), params)
		if hit then
			return Vector3.new(x, hit.Position.Y + 3.15, seatPos.Z), sgn
		end
	end
	return nil, preferred
end

-- Everyone steps out next to their own door, in team order, with a short beat
-- between riders so the scene reads naturally. Welds come off first; control,
-- walk speed and jump are restored; no part is ever left anchored or hidden.
local function exitAllRiders(m)
	local bb = map.car and map.car.PrimaryPart
	if not (bb and bb.Parent) then
		return
	end
	for _, p in ipairs(m.order) do
		local ps = m.players[p]
		if m.boarded[p] and ps and (ps.status == "boarded" or ps.status == "boarding") then
			local c = p.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			local rr = c and c:FindFirstChild("HumanoidRootPart")
			local seatPos = (m.seatOf and m.seatOf[p]) or Vector3.new(bb.Position.X, bb.Position.Y + 2, bb.Position.Z)
			local spot, sgn = exitSpot(seatPos)
			if c and c.Parent and rr and rr.Parent then
				for _, w in ipairs(rr:GetChildren()) do
					if w.Name == "SeatWeld" then
						w:Destroy()
					end
				end
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") and d.Anchored then
						d.Anchored = false
					end
				end
				if spot then
					c:PivotTo(CFrame.lookAt(spot, Vector3.new(spot.X + sgn * 6, spot.Y, spot.Z)))
				end
			end
			ps.status = "active"
			if hum and hum.Parent == c then
				hum.WalkSpeed = Config.WalkSpeed
				hum.JumpPower = 50
			end
			syncPS(p, ps)
			notifyTeamKey("car.out", "good", p.DisplayName)
			task.wait(0.22)
		end
	end
end

-- v0.9.7.6: [CAR] timing diagnostics. Every stage of the evacuation prints one
-- line with the elapsed time since the tower signal, so a stall shows up in
-- Output as a missing line instead of a silently standing car.
local function carLog(stage, detail)
	local m = match
	local line = "[CAR] " .. stage
	if detail then
		line = line .. " | " .. detail
	end
	if m and m.carSignalAt then
		line = line .. (" | +%0.1fs since signal"):format(now() - m.carSignalAt)
	end
	print(line)
end

-- the ending choice used to live inline at the end of departCar; extracted so a
-- crashed drive can still reach the ending instead of stranding the match
local function evacEnding(m)
	if m.wrongEvac then
		endMatch("wrongvoice")
	elseif m.holderId and not m.gateElectric then
		local holder = Players:GetPlayerByUserId(m.holderId)
		endMatch("onestays", { holderName = holder and holder.DisplayName or "Someone" })
	else
		endMatch("signal")
	end
end

local function departCar()
	local m = match
	if not m or m.departing then
		return
	end
	m.departing = true
	m.carState = "driving"
	carLog("Driving started", "leaving the gate")
	map.prompts.car.Enabled = false
	notifyTeamKey("car.moving", "good")
	local body = map.car.PrimaryPart
	if not (body and body.Parent) then
		-- v0.9.7.6: no car to drive — never strand the match in "departing"
		warn("[CAR] departure failed: the car has no PrimaryPart — jumping to the ending")
		m.carState = "done"
		task.delay(0.1, function()
			if not m.ended then
				evacEnding(m)
			end
		end)
		return
	end
	-- v0.9.5: drive the real surface instead of one straight tween: sample the
	-- ground every 16 studs so the car climbs the hill belt and never floats or
	-- sinks; the wheels spin at the matching rate on their (now horizontal) axles.
	local z0 = body.Position.Z
	local pts = { body.CFrame }
	for k = 1, 10 do
		local z = z0 + 16 * k
		pts[#pts + 1] = CFrame.new(body.Position.X, MapBuilder.groundY(body.Position.X, z) + 2.3, z)
	end
	local wheels = {}
	for _, d in ipairs(map.car:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Wheel" then
			local weld = nil
			for _, w in ipairs(d:GetChildren()) do
				if w:IsA("WeldConstraint") and w.Part1 == d then
					weld = w
				end
			end
			wheels[#wheels + 1] = { part = d, rel = body.CFrame:Inverse() * d.CFrame, weld = weld }
			-- anchor the wheels while driving: the tween moves the body, our writes
			-- move the wheels, and anchored parts stay out of the weld solver's way
			d.Anchored = true
		end
	end
	local spin = 0
	task.spawn(function()
		local t = 0
		while t < 7 and body.Parent and not m.ended do
			t += 0.05
			task.wait(0.05)
			spin += 0.82 -- ~160 studs / 7 s over a 1.4-stud wheel radius
			for _, w in ipairs(wheels) do
				if w.part.Parent then
					w.part.CFrame = body.CFrame * w.rel * CFrame.Angles(spin, 0, 0)
				end
			end
		end
	end)
	-- v0.9.7.6: the drive + unload runs inside a pcall — if anything throws
	-- mid-scene the match still reaches its ending instead of a car that stands
	-- at the gate forever with m.departing already set.
	local driveT0 = now()
	local okDrive, driveErr = pcall(function()
		for i = 2, #pts do
			if m.ended or not body.Parent then
				break
			end
			local dur = 7 / (#pts - 1)
			-- v0.9.7: brake into the halt — accelerate out of the first segment,
			-- cruise through the middle, decelerate into the last, so the car
			-- actually comes to a stop instead of crawling off the last point
			local style, dirn = Enum.EasingStyle.Linear, Enum.EasingDirection.Out
			if i == 2 then
				style, dirn = Enum.EasingStyle.Quad, Enum.EasingDirection.In
			elseif i == #pts then
				style, dirn = Enum.EasingStyle.Quad, Enum.EasingDirection.Out
			end
			TweenService:Create(body, TweenInfo.new(dur, style, dirn), { CFrame = pts[i] }):Play()
			task.wait(dur)
			if not body.Parent then
				break
			end
		end
		-- settle: rebuild the wheel welds fresh at their final pose, then let physics own them
		for _, w in ipairs(wheels) do
			if w.weld and w.weld.Parent then
				w.weld:Destroy()
			end
			if w.part.Parent and body.Parent then
				local nw = Instance.new("WeldConstraint")
				nw.Part0 = body
				nw.Part1 = w.part
				nw.Parent = w.part
			end
			w.part.Anchored = false
		end
		-- v0.9.7: the ride ends at a halt. Everyone steps out next to their door,
		-- the engine cuts, and only then does the ending play.
		if not m.ended and body.Parent then
			m.carState = "arrived"
			carLog("Destination reached", ("~160 studs in %.1fs"):format(now() - driveT0))
			notifyTeamKey("car.madeIt", "good")
			task.wait(0.4)
			local riders = 0
			for _ in pairs(m.boarded) do
				riders += 1
			end
			m.carState = "exiting"
			carLog("Player exiting", riders .. " rider(s), 0.22 s stagger")
			exitAllRiders(m)
			map.carEngine:Stop()
		end
	end)
	if not okDrive then
		warn("[CAR] drive/unload failed: " .. tostring(driveErr) .. " — recovering straight to the ending")
	end
	m.carState = "done"
	carLog("Sequence completed")
	task.delay(0.9, function()
		if m.ended then
			return
		end
		evacEnding(m)
	end)
end

-- ===================== v0.9.8: the arrival scene =====================
-- The prompt goes live only here — the moment the car halts at the gate.

local function finishArrival()
	local m = match
	if not m or m.carArrived or m.ended then
		return
	end
	m.carArrived = true
	m.carState = "stopped"
	-- headlights on only now — the car has halted at the gate
	for _, d in ipairs(map.car:GetDescendants()) do
		if d:IsA("SpotLight") then
			d.Enabled = true
		end
	end
	map.prompts.car.Enabled = true
	map.prompts.car.ActionText = "Get in the car"
	map.prompts.car:SetAttribute("HoldKey", "car")
	map.prompts.car.HoldDuration = Config.BaseHold.car
	carLog("Arrival completed", "car halted at the gate — prompt live, hold E 1.5 s")
	notifyTeamKey("car.here", "good")
	if not m.gateOpen then
		notifyTeamKey("car.gateHint", "warn")
	end
	markDirty()
end

-- The car drives in from the forest staging spot to the halt at the gate:
-- forward along the road (it stages facing the gate), a swing of the body to
-- face the forest, then a short creep onto the stopping point. Same proven
-- ground-sampled tween approach as departCar; bounded (~6.5 s) and pcall'd —
-- any failure snaps the car to the halt and still runs finishArrival, so the
-- scenario can never stall in the middle of the approach.
local function carArriveDrive()
	local m = match
	if not m or m.carArrived or m.departing or m.carState ~= "arriving" then
		return
	end
	local body = map.car and map.car.PrimaryPart
	local target = map.carGateCF or map.carStartCF
	if not (body and body.Parent) then
		warn("[CAR] arrival failed: no car body — snapping to the gate halt")
		if map.car and target then
			map.car:PivotTo(target)
		end
		finishArrival()
		return
	end
	carLog("Arrival drive started", "forest road -> gate halt")
	-- v0.9.8: headlights stay OFF during the drive-in — the car arrives as a
	-- sound in the dark, not a light show; they come on with finishArrival
	map.carEngine:Play()
	local wheels = {}
	for _, d in ipairs(map.car:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Wheel" then
			local weld = nil
			for _, w in ipairs(d:GetChildren()) do
				if w:IsA("WeldConstraint") and w.Part1 == d then
					weld = w
				end
			end
			wheels[#wheels + 1] = { part = d, rel = body.CFrame:Inverse() * d.CFrame, weld = weld }
			d.Anchored = true
		end
	end
	local spinning = true
	local spin = 0
	local spinConn = nil
	local swingConn = nil
	task.spawn(function()
		spinConn = RunService.Heartbeat:Connect(function(dt)
			if not (body.Parent and not m.ended and m.carState == "arriving") then
				return
			end
			if spinning then
				spin += 42 * dt
			end
			-- wheels ALWAYS track the body (frozen spin angle while swinging),
			-- otherwise the in-place turn would leave them hanging in mid-air
			for _, w in ipairs(wheels) do
				if w.part.Parent then
					w.part.CFrame = body.CFrame * w.rel * CFrame.Angles(spin, 0, 0)
				end
			end
		end)
	end)
	local ok, err = pcall(function()
		local gy = MapBuilder.groundY
		-- phase A: forward along the road, still facing the gate (-Z)
		local back = CFrame.Angles(0, math.pi, 0)
		for z = 387, 348, -13 do
			if m.ended then
				return
			end
			TweenService:Create(body, TweenInfo.new(1.05, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = CFrame.new(0, gy(0, z) + 2.3, z) * back }):Play()
			task.wait(1.05)
		end
		-- phase B: swing in place to face the forest (+Z). Manual yaw on
		-- Heartbeat — a 180° CFrame tween is slerp-ambiguous (axis picks itself,
		-- the car could roll); a stepped yaw is deterministic.
		spinning = false
		local swingT = 0
		local swingBase = CFrame.new(0, gy(0, 348) + 2.3, 348)
		swingConn = RunService.Heartbeat:Connect(function(dt)
			swingT += dt
			local t = math.clamp(swingT / 0.7, 0, 1)
			t = t * t * (3 - 2 * t)
			if body.Parent then
				body.CFrame = swingBase * CFrame.Angles(0, math.pi * (1 - t), 0)
			end
			if t >= 1 and swingConn then
				swingConn:Disconnect()
				swingConn = nil
			end
		end)
		task.wait(0.75)
		spinning = true
		-- phase C: back onto the halt at the gate (the car faces the forest now,
		-- so the last few studs are a reverse into the stopping point — same as
		-- any car pulling up to a pick-up)
		TweenService:Create(body, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = target }):Play()
		task.wait(1.3)
		-- settle: fresh wheel welds at the final pose, physics takes over
		for _, w in ipairs(wheels) do
			if w.weld and w.weld.Parent then
				w.weld:Destroy()
			end
			if w.part.Parent and body.Parent then
				local nw = Instance.new("WeldConstraint")
				nw.Part0 = body
				nw.Part1 = w.part
				nw.Parent = w.part
			end
			w.part.Anchored = false
		end
	end)
	if spinConn then
		spinConn:Disconnect()
	end
	if swingConn then
		swingConn:Disconnect()
	end
	if not ok then
		warn("[CAR] arrival drive failed: " .. tostring(err) .. " — snapping to the gate halt")
		if body.Parent and target and not m.ended then
			body.CFrame = target
		end
		for _, w in ipairs(wheels) do
			if w.part.Parent then
				w.part.Anchored = false
			end
		end
	end
	finishArrival()
end

-- ===================== prompt validation =====================
local holdBegan = {}
local holdEventsSeen = 0
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, player)
	holdEventsSeen += 1
	holdBegan[player] = { prompt = prompt, t = now() }
	if match and prompt:GetAttribute("Kind") == "revive" then
		local ps = match.players[player]
		if ps then
			ps.revivingUntil = now() + Config.BaseHold.revive + 1
		end
	end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt, player)
	if match and match.players[player] then
		match.players[player].revivingUntil = 0
	end
end)

local function requiredHold(prompt, ps)
	local key = prompt:GetAttribute("HoldKey")
	local base = Config.BaseHold[key] or 0
	local cls = Config.class(ps.class)
	if (key == "revive" or key == "reviveMedkit") and cls.reviveMult then
		base *= cls.reviveMult
	elseif (key == "install" or key == "power" or key == "refuel" or key == "generator" or key == "tune" or key == "relayTune") and cls.repairMult then
		base *= cls.repairMult
	end
	if key == "revive" and ps.medkits > 0 then
		base = math.min(base, Config.BaseHold.reviveMedkit * (cls.reviveMult or 1))
	end
	return base
end

local function promptIsLegit(prompt, player, ps)
	local need = requiredHold(prompt, ps)
	if need > 0.5 and holdEventsSeen > 0 then
		local hb = holdBegan[player]
		if not hb or hb.prompt ~= prompt or now() - hb.t < need * 0.8 then
			return false
		end
	end
	holdBegan[player] = nil
	local root = getRoot(player)
	local host = prompt.Parent
	if root and host and host:IsA("BasePart") then
		if (root.Position - host.Position).Magnitude > prompt.MaxActivationDistance + 8 then
			return false
		end
	end
	return true
end


-- ===================== interactions =====================
local handlers = {}

handlers.item = function(player, ps, prompt)
	local m = match
	local part = prompt.Parent
	local kind = part:GetAttribute("ItemKind")
	local cls = Config.class(ps.class)
	if kind == "battery" then
		if ps.spares >= (cls.maxSpares or Config.MaxSpareBatteries) then
			notify(player, "You can't carry more batteries.", "warn")
			return
		end
		ps.spares += 1
		notify(player, "+1 battery", "good")
	elseif kind == "medkit" then
		if ps.medkits >= Config.MaxMedkits then
			notify(player, "You can't carry more medkits.", "warn")
			return
		end
		ps.medkits += 1
		notify(player, "+1 medkit", "good")
	elseif kind == "token" then
		ps.tokens += 1
		m.tokenFound = true
		notifyTeam(player.DisplayName .. " found the rescue token.", "good")
	else
		if carryCount(ps) >= (cls.carrySlots or 3) then
			notify(player, "Hands full: no free slots.", "warn")
			return
		end
		table.insert(ps.carry, kind)
		m[kind .. "Found"] = true
		m.itemParts[kind] = nil
		notifyTeam(player.DisplayName .. " found: " .. Config.Items[kind].name, "good")
	end
	R.Fx:FireClient(player, "pickup")
	part:Destroy()
	syncPS(player, ps)
	markDirty()
end

handlers.container = function(player, ps, prompt)
	local idx = tonumber(prompt:GetAttribute("Id"))
	local c = idx and map.containers[idx]
	if not c or not c.contents then
		return
	end
	local what = c.contents
	c.contents = nil -- searched once: never refills
	prompt.Enabled = false
	c.part.Color = c.part.Color:Lerp(Color3.new(0, 0, 0), 0.35)
	R.Fx:FireClient(player, "search")
	local cls = Config.class(ps.class)
	if what == "battery" then
		if ps.spares < (cls.maxSpares or Config.MaxSpareBatteries) then
			ps.spares += 1
			notify(player, "A battery inside. +1", "good")
		else
			spawnItem("battery", "battery", c.part.Position + Vector3.new(0, c.part.Size.Y / 2 + 0.5, 0))
			notify(player, "A battery, but your pockets are full — left it on top.", "warn")
		end
	elseif what == "medkit" then
		if ps.medkits < Config.MaxMedkits then
			ps.medkits += 1
			notify(player, "A medkit inside. +1", "good")
		else
			spawnItem("medkit", "medkit", c.part.Position + Vector3.new(0, c.part.Size.Y / 2 + 0.5, 0))
			notify(player, "A medkit, but you can't carry more — left it on top.", "warn")
		end
	else
		notify(player, "Empty.", "info")
	end
	syncPS(player, ps)
end

handlers.evidence = function(player, ps, prompt)
	local m = match
	local id = prompt:GetAttribute("Id")
	local ev = Config.Evidence[id]
	if not ev or m.evidence[id] then
		return
	end
	m.evidence[id] = true
	m.evidenceBy[id] = player.UserId
	ps.found += 1
	if prompt.Parent and prompt.Parent.Name:sub(1, 5) == "Item_" then
		prompt.Parent:Destroy()
	else
		prompt.Enabled = false
	end
	for _, p in ipairs(matchPlayers()) do
		R.Fx:FireClient(p, "evidence", { id = id, name = ev.name, text = ev.text, by = player.DisplayName })
	end
	if recordsCount(m) >= 3 and m.bunkerOpen then
		map.prompts.console.Enabled = true
	end
	markDirty()
end

handlers.generator = function(player, ps, prompt)
	local m = match
	if m.generatorOn then
		return
	end
	if not m.generatorFueled then
		local cls = Config.class(ps.class)
		if takeItem(ps, "fuel") then
			m.generatorFueled = true
		elseif ps.class == "Mechanic" and not ps.abilityUsed and cls.ability then
			notify(player, "Needs a fuel can. A Mechanic can use Quick Fix (Q).", "warn")
			return
		else
			notify(player, "The tank is empty. You need a fuel can.", "warn")
			return
		end
		setPrompt(prompt, "Start the generator", "Station", "generator")
		syncPS(player, ps)
		markDirty()
		return
	end
	m.generatorOn = true
	prompt.Enabled = false
	map.generatorStart:Play()
	task.delay(2.5, function()
		map.generatorHum:Play()
	end)
	map.stationLight.Enabled = true
	map.stationBulb.Material = Enum.Material.Neon
	threatEvent("generator", prompt.Parent.Position)
	notifyTeam("Generator running. The noise carries through the forest…", "warn")
	radioAll("Timber-7, we see light at the station. Now the fire tower to the north-east. Over, Pine.", "real")
	markDirty()
end

handlers.towerPower = function(player, ps, prompt)
	local m = match
	if m.towerPower then
		return
	end
	if not m.generatorOn then
		notify(player, "The cable is dead. Start the generator at the station first.", "warn")
		return
	end
	m.towerPower = true
	prompt.Enabled = false
	map.towerLight.Enabled = true
	map.towerBulb.Material = Enum.Material.Neon
	notifyTeam("Tower power restored.", "good")
	markDirty()
end

handlers.towerPanel = function(player, ps, prompt)
	local m = match
	if not m.antennaInstalled then
		if takeItem(ps, "antenna") then
			m.antennaInstalled = true
		else
			notify(player, "The console is missing the antenna unit." .. (ps.class == "Mechanic" and not ps.abilityUsed and " A Mechanic can use Quick Fix (Q)." or ""), "warn")
			return
		end
		setPrompt(prompt, "Tune the signal", "Tower console", "tune")
		syncPS(player, ps)
		markDirty()
		return
	end
	if not m.towerPower then
		notifyKey(player, "car.noPower", "warn")
		return
	end
	if m.signalSent then
		return
	end
	m.signalSent = true
	-- v0.9.8: explicit scenario states + [CAR] timing (see carLog). The car is no
	-- longer parked at the gate waiting: the signal starts the arrival drive from
	-- the forest staging spot — the approach IS the scene.
	m.carState = "arriving"
	m.carSignalAt = now()
	carLog("Signal sent", "the car starts its arrival drive")
	prompt.Enabled = false
	-- v0.9.5: the engine starts the moment the car pulls up
	map.carEngine:SetAttribute("Running", true)
	map.towerSiren:Play()
	threatEvent("towerSignal", prompt.Parent.Position)
	notifyTeamKey("car.signalSent", "warn")
	if m.falseTrust >= Config.FakeTrustToTrap then
		m.wrongEvac = true
		pcall(radioKeyAll, "radio.evacFake", "fake") -- a radio failure must not block the scene
	else
		pcall(radioKeyAll, "radio.evac", "real")
	end
	task.delay(1.0, function()
		if match ~= m or m.ended or m.carState ~= "arriving" then
			return -- match over, or the arrival already ran: never fire twice
		end
		carArriveDrive()
	end)
	markDirty()
end

handlers.relayPower = function(player, ps, prompt)
	local m = match
	if m.relayPower then
		return
	end
	m.relayPower = true
	prompt.Enabled = false
	map.relayBlink.Color = Color3.fromRGB(255, 70, 60)
	notifyTeamKey("relay.batteriesOn", "good")
	markDirty()
end

handlers.relayPanel = function(player, ps, prompt)
	local m = match
	if not m.relayFuseInstalled then
		if takeItem(ps, "relayFuse") then
			m.relayFuseInstalled = true
		else
			notify(player, "The socket is empty. You need the relay fuse." .. (ps.class == "Mechanic" and not ps.abilityUsed and " A Mechanic can use Quick Fix (Q)." or ""), "warn")
			return
		end
		setPrompt(prompt, "Tune the relay", "Relay", "relayTune")
		syncPS(player, ps)
		markDirty()
		return
	end
	if not m.relayPower then
		notify(player, "No power. Switch on the batteries on the platform.", "warn")
		return
	end
	if m.relayOn then
		return
	end
	m.relayOn = true
	prompt.Enabled = false
	m.jamUntil = now() + 60
	MapBuilder.openShortcut(map)
	threatEvent("relay", prompt.Parent.Position)
	notifyTeam("Relay online: the old causeway is open and the entrance gate has power. The radio will hiss for a minute.", "good")
	markDirty()
end

handlers.gatePanel = function(player, ps, prompt)
	local m = match
	if m.gateOpen and m.gateElectric then
		return
	end
	if not m.relayOn then
		notifyKey(player, "gate.motorDead", "warn")
		return
	end
	m.gateElectric = true
	m.gateOpen = true
	MapBuilder.tweenGate(map, true)
	notifyTeamKey("gate.openMotor", "good")
	markDirty()
end

handlers.winch = function(player, ps, prompt)
	local m = match
	if m.gateElectric then
		notifyKey(player, "winch.alreadyOpen", "info")
		return
	end
	if ps.status == "holding" then
		-- let go
		ps.status = "active"
		m.winchHolder = nil
		m.holderId = nil
		m.gateOpen = false
		MapBuilder.tweenGate(map, false)
		local hum = getHum(player)
		if hum then
			hum.WalkSpeed = Config.WalkSpeed
		end
		setPrompt(prompt, "Hold the winch")
		syncPS(player, ps)
		notifyTeamKey("winch.letGo", "warn", player.DisplayName)
		markDirty()
		return
	end
	if m.winchHolder then
		notifyKey(player, "winch.someoneHolding", "info")
		return
	end
	ps.status = "holding"
	m.winchHolder = player
	m.holderId = player.UserId
	m.gateOpen = true
	MapBuilder.tweenGate(map, true)
	local hum = getHum(player)
	if hum then
		hum.WalkSpeed = 0
	end
	setPrompt(prompt, "Let go of the winch")
	syncPS(player, ps)
	notifyTeamKey("winch.holder", "warn", player.DisplayName)
	markDirty()
end

handlers.car = function(player, ps, prompt)
	local m = match
	if m.carState == "arriving" then
		notifyKey(player, "car.enroute", "info")
		return
	end
	if not m.carArrived then
		-- the car is parked at its forest staging spot, out of sight — the only
		-- way to call it is the tower signal (v0.9.8: the car.cold text was
		-- written for the old "parked at the gate" layout and would lie)
		notifyKey(player, "car.callFirst", "info")
		return
	end
	if m.departing then
		notifyKey(player, "car.away", "warn")
		return
	end
	if not m.gateOpen then
		-- v0.9.7.6: say HOW to open it — a closed gate here used to read as
		-- "the car just stands there", which is exactly what testers reported
		notifyKey(player, "car.gateClosed", "warn")
		return
	end
	if ps.status ~= "active" then
		return
	end
	local seatIndex = 0
	for _ in pairs(m.boarded) do
		seatIndex += 1
	end
	local seat = map.carSeats[seatIndex + 1]
	local root = getRoot(player)
	if not seat or not root then
		return
	end
	m.boarded[player] = true
	m.seatOf[player] = seat
	ps.status = "boarding" -- actions lock while the climb-in plays
	ps.boardedAt = now() -- watchdog anchor: a stuck climb-in must not lock the team out
	m.carState = "entering"
	carLog("Player entering", player.DisplayName .. " -> seat " .. (seatIndex + 1) .. ", ~2 s climb-in, 6 s hard deadline")
	setFlash(player, ps, false)
	syncPS(player, ps)
	notifyTeamKey("car.gettingIn", "good", player.DisplayName)
	if not m.firstBoardAt then
		m.firstBoardAt = now()
	end
	markDirty()

	-- v0.9.7: fast, natural climb-in. The old scene took ~5 s (a beat at the
	-- door plus three 7-step legs) and could leave the character anchored or
	-- stranded when it was interrupted. Now: one brisk walk to the door, one
	-- arcing step-up onto the seat — under two seconds in total. No body part
	-- is ever hidden or made transparent: the character stays a fully visible
	-- object for the whole ride. Every exit path (success, interruption, the
	-- car leaving mid-climb, respawn) runs the same cleanup, so nothing is
	-- left anchored, welded or stuck in the door.
	task.spawn(function()
		local c = player.Character
		local hum = c and c:FindFirstChildOfClass("Humanoid")
		local r = c and c:FindFirstChild("HumanoidRootPart")
		local body = map.car and map.car.PrimaryPart
		local finished = false
		-- put the player back on their feet beside the door — used when the
		-- scene is interrupted or the car starts leaving mid-climb
		local function standUpNearDoor()
			if not (c and c.Parent) then
				return
			end
			local rr = c:FindFirstChild("HumanoidRootPart")
			if not (rr and rr.Parent) then
				return
			end
			local bb = map.car and map.car.PrimaryPart
			if bb and bb.Parent then
				local side = seat.X >= bb.Position.X and 1 or -1
				local ex = bb.Position.X + side * 5.4
				local gy = MapBuilder.groundY(ex, seat.Z)
				c:PivotTo(CFrame.lookAt(Vector3.new(ex, gy + 3.2, seat.Z), Vector3.new(ex + side * 6, gy + 3.2, seat.Z)))
			end
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
				end
			end
			if hum and hum.Parent == c then
				hum.WalkSpeed = Config.WalkSpeed
				hum.JumpPower = 50
			end
			ps.status = "active"
			syncPS(player, ps)
		end
		local function finish()
			if finished then
				return
			end
			finished = true
			if ps.status == "boarded" then
				return -- v0.9.7.6: the 6 s deadline recovery already seated this player
			end
			-- the car already left (or the match ended): stand by the door
			-- instead of welding onto a vehicle that is driving away
			if not m or m.ended or m.departing or ps.status ~= "boarding" then
				standUpNearDoor()
				return
			end
			if not (c and c.Parent and c:FindFirstChild("HumanoidRootPart") and body and body.Parent) then
				return
			end
			local rr = c.HumanoidRootPart
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = false
				end
			end
			c:PivotTo(CFrame.new(seat) * CFrame.Angles(0, math.pi, 0))
			if not rr:FindFirstChild("SeatWeld") then
				local w = Instance.new("WeldConstraint")
				w.Name = "SeatWeld"
				w.Part0 = body
				w.Part1 = rr
				w.Parent = rr
			end
			if hum and hum.Parent == c then
				hum.WalkSpeed = 0
				hum.JumpPower = 0
			end
			ps.status = "boarded"
			carLog("Player entered", ("%.1fs climb-in"):format(ps.boardedAt and (now() - ps.boardedAt) or 0))
			syncPS(player, ps)
			notifyTeamKey("car.in", "good", player.DisplayName)
			markDirty()
		end
		if not (c and hum and r and body) then
			finish()
			return
		end
		for _, d in ipairs(c:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		hum.WalkSpeed = 0
		hum.JumpPower = 0
		local seatCF = CFrame.new(seat) * CFrame.Angles(0, math.pi, 0)
		local side = seat.X >= body.Position.X and 1 or -1
		local ok, err = pcall(function()
			local alive = function()
				return c.Parent and r.Parent and not m.departing and not m.ended and ps.status == "boarding"
			end
			-- 1) turn to the car and walk up to its side — brisk, ~1 s at most
			local standX = body.Position.X + side * 4.8
			local gy = MapBuilder.groundY(standX, seat.Z)
			local standPos = Vector3.new(standX, gy + 3, seat.Z)
			local from = r.CFrame
			local flatFrom = Vector3.new(from.X, 0, from.Z)
			local flatStand = Vector3.new(standPos.X, 0, standPos.Z)
			local walkDir = flatStand - flatFrom
			local dist = walkDir.Magnitude
			local dur = math.clamp(dist / 10, 0.3, 1.1)
			local steps = 8
			for s = 1, steps do
				if not alive() then
					return
				end
				local t = s / steps
				local k = t * t * (3 - 2 * t)
				local pos = from.Position:Lerp(standPos, k)
				local lookT
				if walkDir.Magnitude > 0.5 then
					lookT = flatFrom + walkDir.Unit * 5
				else
					lookT = flatFrom + Vector3.new(0, 0, 1) * 5
				end
				lookT = Vector3.new(lookT.X, pos.Y, lookT.Z)
				lookT = lookT:Lerp(Vector3.new(body.Position.X, pos.Y, body.Position.Z), k)
				r.CFrame = CFrame.lookAt(pos, lookT)
				task.wait(dur / steps)
			end
			if not alive() then
				return
			end
			r.CFrame = CFrame.lookAt(standPos, Vector3.new(body.Position.X, standPos.Y, body.Position.Z))
			-- 2) one arcing step-up over the sill onto the seat (~0.45 s):
			--    stand -> above the seat -> settle down onto it, leaning in.
			--    The old version climbed in three separate 7-step legs; this is
			--    a single natural motion synced with the approach.
			local above = seatCF.Position + Vector3.new(0, 2.0, 0)
			local legs = { { standPos, above }, { above, seatCF.Position } }
			for _, leg in ipairs(legs) do
				for s = 1, 5 do
					if not alive() then
						return
					end
					local t = s / 5
					local k = t * t * (3 - 2 * t)
					local pos = leg[1]:Lerp(leg[2], k)
					local lean = math.sin(k * math.pi) * 26
					local lookDir = seatCF.Position - pos
					if lookDir.Magnitude < 0.4 then
						lookDir = Vector3.new(0, 0, 1)
					end
					r.CFrame = CFrame.lookAt(pos, pos + Vector3.new(lookDir.X, 0, lookDir.Z)) * CFrame.Angles(math.rad(-lean), 0, 0)
					task.wait(0.045)
				end
			end
			if alive() and c.Parent and r.Parent then
				r.CFrame = seatCF
			end
		end)
		if not ok then
			warn("[BlackBor] boarding animation failed: " .. tostring(err))
		end
		finish()
	end)
end

handlers.bunkerDoor = function(player, ps, prompt)
	local m = match
	if m.bunkerOpen then
		return
	end
	if not takeItem(ps, "bunkerKey") then
		notify(player, "Locked. The key must be somewhere in the ranger station.", "warn")
		return
	end
	m.bunkerOpen = true
	prompt.Enabled = false
	TweenService:Create(map.bunkerDoor, TweenInfo.new(2), { CFrame = map.bunkerDoorCF * CFrame.new(5.5, 0, 0) }):Play()
	map.bunkerDoor.CanCollide = false
	map.prompts.console.Enabled = true -- the console explains how many records are missing
	syncPS(player, ps)
	notifyTeam("The bunker is open.", "good")
	markDirty()
end

handlers.console = function(player, ps, prompt)
	local m = match
	local n = recordsCount(m)
	if n < 3 then
		notify(player, string.format("The frequency won't lock. You need every record (%d/3).", n), "warn")
		return
	end
	notifyTeam("The old frequency 41.7… The forest falls silent.", "good")
	endMatch("silence")
end

handlers.ranger = function(player, ps, prompt)
	local m = match
	m.rangerFound = true
	if m.rangerFollowing then
		return
	end
	if not m.evidence.photo2 then
		notify(player, "The ranger presses against the rock: \"I don't know you… You're not from here.\" Maybe find something about him?", "warn")
		markDirty()
		return
	end
	m.rangerFollowing = true
	m.rangerLeader = player
	prompt.Enabled = false
	m.ranger.PrimaryPart.Anchored = false
	pcall(function()
		m.ranger.PrimaryPart:SetNetworkOwner(nil)
	end)
	map.prompts.hiddenExit.Enabled = true
	notifyTeam("Ilyin recognises himself in the photo: \"There is a trail. An old one. Lead — I'll follow.\"", "good")
	radioAll("…khh… Timber-7… don't give him away… khh…", "fake")
	markDirty()
end

handlers.hiddenExit = function(player, ps, prompt)
	local m = match
	if not m.rangerFollowing then
		notify(player, "The trail is overgrown. Without someone who remembers it you can't get through.", "warn")
		return
	end
	local rp = m.ranger.PrimaryPart.Position
	if (rp - map.hiddenExitPos).Magnitude > 22 then
		notify(player, "Ilyin fell behind — wait for him.", "warn")
		return
	end
	endMatch("debt")
end

handlers.revive = function(player, ps, prompt)
	local m = match
	local target = Players:GetPlayerByUserId(tonumber(prompt:GetAttribute("Id")) or 0)
	local tps = target and m.players[target]
	if not tps or tps.status ~= "downed" or target == player then
		return
	end
	local health = Config.ReviveHealth
	if ps.medkits > 0 then
		ps.medkits -= 1
		health = Config.MaxHealth
	end
	ps.revives += 1
	ps.revivingUntil = 0
	standUp(target, tps, health)
	syncPS(player, ps)
	notifyTeam(player.DisplayName .. " revived " .. target.DisplayName .. ".", "good")
end

handlers.classStand = function() end
handlers.shop = function() end

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	local kind = prompt:GetAttribute("Kind")
	if kind == "classStand" or kind == "shop" then
		R.Fx:FireClient(player, "openMenu", "classes")
		return
	elseif kind == "talk" then
		R.Fx:FireClient(player, "dialog", prompt:GetAttribute("Id"))
		return
	end
	if not match or match.ended then
		return
	end
	local ps = match.players[player]
	if not ps then
		return
	end
	-- v0.9.7.2: never reject a press silently. The winch holder cannot leave yet
	-- (the gate needs their hands), and the car prompt needs a 1.5 s hold — say so.
	if ps.status == "holding" then
		if kind == "car" then
			notifyKey(player, "car.holdWinch", "warn")
			return
		end
		if kind ~= "winch" then
			return
		end
	end
	if not (ps.status == "active" or (ps.status == "holding" and kind == "winch")) then
		return
	end
	if not promptIsLegit(prompt, player, ps) then
		return
	end
	local h = handlers[kind]
	if h then
		local ok, err = pcall(h, player, ps, prompt)
		if not ok then
			log("handler_" .. tostring(kind), err)
		end
	end
end)

-- ===================== abilities & actions =====================
local function useAbility(player, ps)
	local m = match
	local cls = Config.class(ps.class)
	local ab = cls.ability
	if not ab then
		notify(player, "The Trainee has no special ability.", "info")
		return
	end
	if ab.oncePerMatch and ps.abilityUsed then
		notify(player, "Ability already used this run.", "warn")
		return
	end
	if now() < ps.abilityReadyAt then
		notify(player, string.format("Cooldown: %d s", math.ceil(ps.abilityReadyAt - now())), "info")
		return
	end
	local root = getRoot(player)
	if not root then
		return
	end
	local used = false
	if ab.key == "MarkTracks" then
		for _, p in ipairs(matchPlayers()) do
			R.Fx:FireClient(p, "tracks", { pos = root.Position, radius = ab.radius, duration = ab.duration })
		end
		notifyTeam(player.DisplayName .. " marked fresh tracks.", "info")
		used = true
	elseif ab.key == "FieldAid" then
		for _, p in ipairs(matchPlayers()) do
			local tps = m.players[p]
			local r2 = getRoot(p)
			if p ~= player and tps and tps.status == "downed" and r2 and (r2.Position - root.Position).Magnitude < ab.radius then
				standUp(p, tps, Config.MaxHealth)
				ps.revives += 1
				notifyTeam(player.DisplayName .. " used Field Aid.", "good")
				used = true
				break
			end
		end
		if not used then
			notify(player, "No downed teammates nearby.", "info")
		end
	elseif ab.key == "TempFix" then
		local near = function(prompt)
			return (prompt.Parent.Position - root.Position).Magnitude < ab.radius + 4
		end
		if near(map.prompts.towerPanel) and not m.antennaInstalled then
			m.antennaInstalled = true
			setPrompt(map.prompts.towerPanel, "Tune the signal", "Tower console", "tune")
			used = true
		elseif near(map.prompts.relayPanel) and not m.relayFuseInstalled then
			m.relayFuseInstalled = true
			setPrompt(map.prompts.relayPanel, "Tune the relay", "Relay", "relayTune")
			used = true
		elseif near(map.prompts.generator) and not m.generatorFueled then
			m.generatorFueled = true
			m.fuelFound = true
			setPrompt(map.prompts.generator, "Start the generator", "Station", "generator")
			used = true
		end
		if used then
			notifyTeam(player.DisplayName .. ": quick fix — no part needed.", "good")
		else
			notify(player, "Go to the tower console, the relay or the generator where a part is missing.", "info")
		end
	elseif ab.key == "FreqScan" then
		local call = m.lastCall
		if not call then
			notify(player, "Scan: the air is quiet so far.", "info")
		else
			notifyTeam(call.fake and "Frequency scan: the last call was FAKE. Don't go there." or "Frequency scan: the last call was real.", call.fake and "bad" or "good")
		end
		used = true
	elseif ab.key == "Hide" then
		ps.hiddenUntil = now() + ab.duration
		notify(player, "Crouch and stay still — it won't notice you for " .. ab.duration .. " s.", "info")
		used = true
	end
	if used then
		if ab.oncePerMatch then
			ps.abilityUsed = true
		else
			ps.abilityReadyAt = now() + (ab.cooldown or 30)
		end
		syncPS(player, ps)
		markDirty()
	end
end

local function useRadio(player, ps)
	local m = match
	local cls = Config.class(ps.class)
	local cd = cls.radioCooldown or Config.RadioCooldown
	if now() - ps.lastRadio < cd then
		return
	end
	ps.lastRadio = now()
	local root = getRoot(player)
	if not root then
		return
	end
	if now() < m.jamUntil then
		R.Fx:FireClient(player, "radio", { jammed = true })
		return
	end
	local target = objectivePos(m)
	local to = (target - root.Position) * Vector3.new(1, 0, 1)
	local bearing = math.deg(math.atan2(to.X, -to.Z))
	local spread = cls.precise and Config.RadioSpreadPrecise or Config.RadioSpread
	bearing += math.random(-spread, spread)
	local dist = cls.precise and math.floor(to.Magnitude / 10) * 10 or nil
	-- the Radio operator's set lies when the monster is close
	if cls.precise and monster and monster.state ~= "hidden" and (monster.root.Position - root.Position).Magnitude < 60 and math.random() < 0.5 then
		bearing = math.random(0, 359)
		dist = math.random(5, 40) * 10
	end
	R.Fx:FireClient(player, "radio", { bearing = bearing, dist = dist })
end

local function useItem(player, ps)
	if ps.status == "downed" then
		local prof = profiles[player]
		if ps.tokens > 0 then
			ps.tokens -= 1
			standUp(player, ps, Config.ReviveHealth)
			notifyTeam(player.DisplayName .. " got up using a rescue token.", "good")
		elseif prof and prof.data.secondLife and not ps.secondLifeUsed then
			ps.secondLifeUsed = true
			standUp(player, ps, Config.ReviveHealth)
			notifyTeam(player.DisplayName .. " used Second Life.", "good")
		else
			notify(player, "Nothing to get up with. Call for help (signals — G).", "warn")
		end
		syncPS(player, ps)
		return
	end
	if ps.status == "active" and ps.medkits > 0 and ps.health < Config.MaxHealth then
		ps.medkits -= 1
		ps.health = math.min(Config.MaxHealth, ps.health + Config.MedkitHeal)
		notify(player, "Medkit used.", "good")
		syncPS(player, ps)
	end
end

R.Request.OnServerEvent:Connect(function(player, kind, arg)
	if type(kind) ~= "string" then
		return
	end
	local prof = profiles[player]
	-- ---------- lobby / profile requests ----------
	if kind == "createParty" or kind == "joinParty" or kind == "leaveParty" or kind == "startNow" then
		if not rateOk(player, "party", 0.4) then
			return
		end
		if not choices[player] or not profiles[player] then
			notify(player, "Your profile is still loading, try again in a second.", "warn")
			return
		end
		if match and match.players[player] then
			return
		end
		if kind == "createParty" then
			if type(arg) ~= "number" or arg % 1 ~= 0 or arg < 1 or arg > Config.MaxTeam then
				return
			end
			leaveParty(player)
			nextPartyId += 1
			parties[nextPartyId] = { id = nextPartyId, size = arg, host = player, members = { player } }
			partyOf[player] = nextPartyId
		elseif kind == "joinParty" then
			local pt = type(arg) == "number" and parties[arg]
			if not pt or #pt.members >= pt.size or partyOf[player] == arg then
				return
			end
			leaveParty(player)
			if parties[arg] then
				table.insert(pt.members, player)
				partyOf[player] = arg
			end
		elseif kind == "leaveParty" then
			leaveParty(player)
		elseif kind == "startNow" then
			local pt = parties[partyOf[player] or -1]
			if pt and pt.host == player then
				pt.size = #pt.members -- start with whoever is here
			end
		end
		broadcastLobby()
		return
	elseif kind == "class" then
		if not rateOk(player, kind, 0.2) or type(arg) ~= "string" or not prof or not choices[player] then
			return
		end
		if prof.data.classes[arg] and Config.class(arg).key == arg then
			choices[player].class = arg
			broadcastLobby()
		end
		return
	elseif kind == "buy" then
		if not rateOk(player, kind, 0.5) or type(arg) ~= "string" or not prof then
			return
		end
		local d = prof.data
		local price, apply
		if arg == Config.SecondLife.key then
			if d.secondLife then
				return
			end
			price = Config.SecondLife.price
			apply = function()
				d.secondLife = true
			end
		else
			local cls = nil
			for _, c in ipairs(Config.Classes) do
				if c.key == arg then
					cls = c
				end
			end
			if cls then
				if d.classes[arg] then
					return
				end
				price = cls.price
				apply = function()
					d.classes[arg] = true
				end
			else
				local cos = Config.cosmetic(arg)
				if not cos or d.cosmetics[arg] then
					return
				end
				price = cos.price
				apply = function()
					d.cosmetics[arg] = true
				end
			end
		end
		if d.coins < price then
			notify(player, "Not enough coins.", "warn")
			return
		end
		d.coins -= price
		apply()
		notify(player, "Purchased.", "good")
		sendProfile(player)
		updateDecorations()
		task.spawn(saveProfile, player, false)
		return
	elseif kind == "equip" then
		if not rateOk(player, kind, 0.3) or type(arg) ~= "string" or not prof then
			return
		end
		local cos = Config.cosmetic(arg)
		if cos and prof.data.cosmetics[arg] and (cos.kind == "flash" or cos.kind == "jacket") then
			prof.data.equipped[cos.kind] = arg
			sendProfile(player)
			equipGear(player)
		end
		return
	elseif kind == "settings" then
		if not rateOk(player, kind, 1) or type(arg) ~= "table" or not prof then
			return
		end
		local s = prof.data.settings
		local function num(key, lo, hi)
			if type(arg[key]) == "number" and arg[key] == arg[key] then
				s[key] = math.clamp(arg[key], lo, hi)
			end
		end
		num("master", 0, 1)
		num("music", 0, 1)
		num("scare", 0, 1)
		num("sens", 0.2, 3)
		for _, k in ipairs({ "headBob", "shake", "sprintToggle" }) do
			if type(arg[k]) == "boolean" then
				s[k] = arg[k]
			end
		end
		if arg.gfx == "high" or arg.gfx == "low" then
			s.gfx = arg.gfx
		end
		-- v0.9.8: interface language — persisted with the profile and applied to
		-- the live match immediately (server notifications resolve per player)
		if arg.lang == "ru" or arg.lang == "en" then
			s.lang = arg.lang
			local ps = match and match.players[player]
			if ps then
				ps.lang = arg.lang
			end
			player:SetAttribute("Lang", arg.lang)
		end
		if type(arg.binds) == "table" then
			local binds, used = {}, {}
			for _, a in ipairs(Config.Actions) do
				local v = arg.binds[a.key]
				if type(v) == "string" and #v < 30 and not table.find(Config.ReservedKeys, v) and not used[v] then
					local ok = pcall(function()
						return Enum.KeyCode[v]
					end)
					if ok then
						binds[a.key] = v
						used[v] = true
					end
				end
			end
			s.binds = binds
		end
		return
	end

	-- ---------- v0.8 solo death choice ----------
	if kind == "soloRetry" or kind == "soloLobby" then
		local m = match
		local ps0 = m and not m.ended and m.players[player]
		if not ps0 or #m.order ~= 1 or ps0.status ~= "downed" or not rateOk(player, "solo", 1) then
			return
		end
		sendToLobby(player)
		abortMatch()
		if map.carEngine then
			map.carEngine:Stop()
		end
		if kind == "soloRetry" then
			task.delay(0.6, function()
				if not match and player.Parent then
					startMatch({ player })
				end
			end)
		end
		return
	end

	-- ---------- in-match requests ----------
	if kind == "move" and type(arg) == "table" and not (match and match.players[player]) then
		-- sprint in the lobby too (no stamina there)
		local hum = getHum(player)
		if hum and player:GetAttribute("Status") == "lobby" and rateOk(player, "lobbyMove", 0.05) then
			hum.WalkSpeed = (arg.sprint == true and arg.crouch ~= true) and 24 or 16
		end
		return
	end
	if not match or match.ended then
		return
	end
	local ps = match.players[player]
	if not ps then
		return
	end
	if kind == "move" then
		if not rateOk(player, kind, 0.05) or type(arg) ~= "table" then
			return
		end
		ps.sprintReq = arg.sprint == true
		ps.crouchReq = arg.crouch == true
	elseif kind == "flash" then
		if not rateOk(player, kind, 0.25) or (ps.status ~= "active" and ps.status ~= "holding") then
			return
		end
		-- v0.9.4.2: the torch is picked up in the forest, not issued with the gear
		if not ps.hasFlash then
			notify(player, "No flashlight yet — pick one up where you woke up.", "warn")
			return
		end
		if not ps.flash and ps.charge <= 0 then
			notify(player, "Battery dead. Swap it (B).", "warn")
			return
		end
		setFlash(player, ps, not ps.flash)
		R.Fx:FireClient(player, "flashClick")
	elseif kind == "battery" then
		if not rateOk(player, kind, 1) or ps.status == "out" then
			return
		end
		if ps.spares <= 0 then
			notify(player, "No spare batteries.", "warn")
			return
		end
		ps.spares -= 1
		ps.charge = Config.BatterySeconds
		R.Fx:FireClient(player, "batterySwap")
		syncPS(player, ps)
	elseif kind == "radio" then
		if not rateOk(player, kind, 1) or ps.status == "out" then
			return
		end
		useRadio(player, ps)
	elseif kind == "ability" then
		if not rateOk(player, kind, 0.5) or ps.status ~= "active" then
			return
		end
		useAbility(player, ps)
	elseif kind == "useItem" then
		if not rateOk(player, kind, 0.5) then
			return
		end
		useItem(player, ps)
	elseif kind == "signal" then
		if not rateOk(player, kind, Config.SignalCooldown) or type(arg) ~= "number" then
			return
		end
		local sig = Config.Signals[math.floor(arg :: number)]
		if not sig or sig.hidden or ps.status == "out" then
			return
		end
		local root = getRoot(player)
		for _, p in ipairs(matchPlayers()) do
			R.Fx:FireClient(p, "signal", { from = player.DisplayName, key = sig.key, pos = root and root.Position })
		end
	end
end)

-- ===================== per-tick match simulation =====================
local function tickPlayers(dt)
	local m = match
	for _, p in ipairs(matchPlayers()) do
		local ps = m.players[p]
		local hum = getHum(p)
		local root = getRoot(p)
		local cls = Config.class(ps.class)
		local maxSt = Config.StaminaMax * (cls.staminaMult or 1)
		if ps.status == "active" and hum and root then
			local moving = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude > 2
			local sprinting = ps.sprintReq and not ps.crouchReq and not ps.exhausted and moving and ps.stamina > 0
			ps.sprinting = sprinting
			if sprinting then
				ps.stamina = math.max(0, ps.stamina - Config.StaminaDrain * dt)
				ps.lastSprint = now()
				if ps.stamina <= 0 then
					ps.exhausted = true
				end
			elseif now() - ps.lastSprint > Config.StaminaRegenDelay then
				ps.stamina = math.min(maxSt, ps.stamina + Config.StaminaRegen * dt)
				if ps.exhausted and ps.stamina >= Config.ExhaustedUntil then
					ps.exhausted = false
				end
			end
			local speed = Config.WalkSpeed
			local pose = "stand"
			if ps.crouchReq then
				speed = Config.CrouchSpeed
				pose = "crouch"
			elseif sprinting then
				speed = Config.SprintSpeed
				pose = "sprint"
			elseif ps.exhausted then
				speed = Config.WalkSpeed - 2
				pose = "tired"
			end
			if ps.health < 40 then
				speed -= 1.5
			end
			hum.WalkSpeed = speed
			setPose(p, pose)
			-- simple speed sanity check (no teleport hacks)
			if ps.lastPos and (root.Position - ps.lastPos).Magnitude > 60 * dt + 12 and not root.Anchored then
				log("speed_" .. p.UserId, "moved too fast, pulled back", p.Name)
				root.CFrame = CFrame.new(ps.lastPos)
			end
			ps.lastPos = root.Position
			-- trap zone during a false radio call
			if m.fake and now() < m.fake.untilT and not m.fake.counted then
				local z = map.trapZones[m.fake.zone]
				if (root.Position - z.pos).Magnitude < 25 then
					m.fake.counted = true
					m.falseTrust += 1
					m.threat:add(Config.Threat.Events.trap, z.pos)
					z.light.Enabled = false
					z.flare.Transparency = 1
					R.Fx:FireClient(p, "scare", "trap")
					notifyTeam("Nobody here… The call was fake. The forest learned that you follow voices.", "bad")
				end
			end
		elseif ps.status == "downed" then
			ps.sprinting = false
			if now() - ps.downedAt > Config.BleedOutSeconds then
				knockOut(p, ps)
			end
		elseif ps.status == "out" then
			if now() - ps.outAt > Config.RespawnAfterKnockout then
				ps.status = "active"
				ps.health = 60
				ps.stamina = maxSt
				ps.exhausted = false
				ps.lastPos = nil
				if root then
					root.Anchored = false
				end
				pcall(function()
					p:RequestStreamAroundAsync(map.respawnCF.Position)
				end)
				if p.Character then
					p.Character:PivotTo(map.respawnCF)
				end
				setPose(p, "stand")
				notify(p, "You woke up at the ranger station.", "info")
				markDirty()
			end
		elseif ps.status == "holding" then
			ps.sprinting = false
			if hum then
				hum.WalkSpeed = 0
			end
			if root and (root.Position - map.winchCF.Position).Magnitude > 12 then
				-- moved away from the winch: it slips
				ps.status = "active"
				m.winchHolder = nil
				m.holderId = nil
				m.gateOpen = false
				MapBuilder.tweenGate(map, false)
				setPrompt(map.prompts.winch, "Hold the winch")
			end
		end
		-- flashlight battery drains only while the light is on
		if ps.flash then
			ps.charge = math.max(0, ps.charge - dt)
			if ps.charge <= 0 then
				setFlash(p, ps, false)
				notify(p, "The flashlight died: battery empty. Swap it (B).", "warn")
			end
		end
		syncPS(p, ps)
	end
end

local EVENT_RUN = {}
EVENT_RUN.boothLight = function(m)
	map.boothLight.Enabled = true
	map.boothLamp.Material = Enum.Material.Neon
	task.delay(70, function()
		map.boothLight.Enabled = false
		map.boothLamp.Material = Enum.Material.Glass
	end)
end
EVENT_RUN.tentTracks = function(m)
	local base = map.spots.tracksNearTent
	for i = 0, 8 do
		dropTrack(base + Vector3.new(i * 3, 0, -i * 2.2), Vector3.new(1, 0, -0.7))
	end
end
EVENT_RUN.markerVanish = function(m)
	local mk = map.mapMarkers[math.random(1, #map.mapMarkers)]
	mk.Transparency = 1
end
EVENT_RUN.silhouette = function(m)
	local list = members()
	if #list == 0 then
		return
	end
	local who = list[math.random(1, #list)]
	local mate = list[math.random(1, #list)].player
	local dir = who.look * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.1 then
		return
	end
	local pos = who.pos + dir.Unit * 75
	local y = MapBuilder.groundY(pos.X, pos.Z)
	local fig = Instance.new("Model")
	fig.Name = "Silhouette"
	local jacket = profiles[mate] and Config.cosmetic(profiles[mate].data.equipped.jacket)
	for _, spec in ipairs({ { Vector3.new(2, 2, 1), 3.5, Color3.fromRGB(20, 20, 20) }, { Vector3.new(2.1, 2, 1.1), 3.5, jacket and jacket.color or Color3.fromRGB(60, 60, 60) }, { Vector3.new(1, 1, 1), 5, Color3.fromRGB(20, 20, 20) }, { Vector3.new(1.8, 2, 1), 1.5, Color3.fromRGB(20, 20, 20) } }) do
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = spec[1]
		p.Color = spec[3]
		p.CFrame = CFrame.lookAt(Vector3.new(pos.X, y + spec[2], pos.Z), who.pos)
		p.Parent = fig
	end
	fig.Parent = map.markers
	task.delay(6, function()
		fig:Destroy()
	end)
end
EVENT_RUN.eyes = function(m)
	for _, mem in ipairs(members()) do
		local flatLook = mem.look * Vector3.new(1, 0, 1)
		if (mem.pos - Vector3.new(60, 0, 60)).Magnitude < 22 and m.threatTier >= 1 and flatLook.Magnitude > 0.1 then
			local pos = mem.pos + flatLook.Unit * 16 + Vector3.new(0, 3, 0)
			local eyes = Instance.new("Model")
			eyes.Name = "Eyes"
			for _, x in ipairs({ -0.35, 0.35 }) do
				local e = Instance.new("Part")
				e.Anchored = true
				e.CanCollide = false
				e.Size = Vector3.new(0.25, 0.15, 0.1)
				e.Material = Enum.Material.Neon
				e.Color = Color3.fromRGB(200, 208, 196)
				e.Transparency = 0.4
				e.CFrame = CFrame.lookAt(pos, mem.pos) * CFrame.new(x, 0, 0)
				e.Parent = eyes
			end
			eyes.Parent = map.markers
			R.Fx:FireClient(mem.player, "scare", "eyes")
			task.delay(2.5, function()
				eyes:Destroy()
			end)
			return true
		end
	end
	return false
end

local function tickWorld(dt)
	local m = match
	-- threat
	local list = members()
	local tier = m.threat:tick(dt, list)
	if tier ~= m.threatTier then
		m.threatTier = tier
		workspace:SetAttribute("ThreatTier", tier)
		markDirty()
	end
	-- ranger follows the leader
	if m.rangerFollowing and m.ranger and m.ranger.PrimaryPart then
		local leader = m.rangerLeader
		local lr = leader and leader.Parent and getRoot(leader)
		if not lr then
			for _, p in ipairs(matchPlayers()) do
				if m.players[p].status == "active" then
					m.rangerLeader = p
					lr = getRoot(p)
					break
				end
			end
		end
		if lr then
			local rh = m.ranger:FindFirstChildOfClass("Humanoid")
			local d = (lr.Position - m.ranger.PrimaryPart.Position).Magnitude
			if d > 80 then
				m.ranger:PivotTo(lr.CFrame * CFrame.new(0, 0, 6))
			elseif d > 7 and rh then
				rh:MoveTo(lr.Position)
			end
		end
	end
	-- tracks older than 2 minutes fade away
	local t = workspace:GetServerTimeNow()
	for _, tr in ipairs(map.tracks:GetChildren()) do
		if t - (tr:GetAttribute("T") or t) > 120 then
			tr:Destroy()
		end
	end
	-- radio schedule: real tips and false calls
	if not m.secondTip and now() - m.startT > 540 then
		m.secondTip = true
		radioAll(Config.RadioReal[2], "real")
	end
	if m.fake and now() > m.fake.untilT then
		local z = map.trapZones[m.fake.zone]
		z.light.Enabled = false
		z.flare.Transparency = 1
		m.fake = nil
	end
	if not m.fake and now() > m.nextFake and now() > m.jamUntil and not m.signalSent then
		local names = {}
		for _, p in ipairs(matchPlayers()) do
			table.insert(names, p.DisplayName)
		end
		local zones = { "ravine", "clearing" }
		local zone = zones[math.random(1, 2)]
		local idx = zone == "ravine" and 1 or 2
		local name = #names > 0 and names[math.random(1, #names)] or "Timber-7"
		radioAll(string.format(Config.RadioFake[idx], name), "fake")
		local z = map.trapZones[zone]
		z.light.Enabled = true
		z.flare.Transparency = 0
		m.fake = { zone = zone, untilT = now() + 100, counted = false }
		m.nextFake = now() + math.random(Config.FakeMessageEvery[1], Config.FakeMessageEvery[2])
	end
	-- random events
	for key, at in pairs(m.events) do
		if not m.eventsDone[key] and now() > at then
			local ok, res = pcall(EVENT_RUN[key], m)
			if not ok then
				log("event_" .. key, res)
			end
			if res ~= false then
				m.eventsDone[key] = true
			else
				m.events[key] = now() + 60
			end
		end
	end
	-- v0.9.7.6: the climb-in has a hard 6 s deadline, and the deadline RECOVERS
	-- instead of just dropping the status: a player whose scene thread died mid-
	-- climb used to fall back to "active" and still count as waiting, which parked
	-- the car in the 45 s failsafe — the "car stands for a minute" report. Now a
	-- timed-out climb either seats the player (character intact by the car) or
	-- puts them back at the door, and the scenario keeps moving.
	for _, p in ipairs(matchPlayers()) do
		local ps = m.players[p]
		if ps and ps.status == "boarding" and ps.boardedAt and now() - ps.boardedAt > 6 then
			local c = p.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			local rr = c and c:FindFirstChild("HumanoidRootPart")
			local bb = map.car and map.car.PrimaryPart
			local seat = m.seatOf and m.seatOf[p]
			if c and c.Parent and rr and rr.Parent and bb and bb.Parent and seat then
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = false
					end
				end
				c:PivotTo(CFrame.new(seat) * CFrame.Angles(0, math.pi, 0))
				if not rr:FindFirstChild("SeatWeld") then
					local w = Instance.new("WeldConstraint")
					w.Name = "SeatWeld"
					w.Part0 = bb
					w.Part1 = rr
					w.Parent = rr
				end
				if hum and hum.Parent == c then
					hum.WalkSpeed = 0
					hum.JumpPower = 0
				end
				ps.status = "boarded"
				warn(("[CAR] entering timed out for %s after 6 s — seated by recovery"):format(p.Name))
			else
				if c and c.Parent then
					for _, d in ipairs(c:GetDescendants()) do
						if d:IsA("BasePart") then
							d.Anchored = false
						end
					end
				end
				if hum and hum.Parent == c then
					hum.WalkSpeed = Config.WalkSpeed
					hum.JumpPower = 50
				end
				ps.status = "active"
				warn(("[CAR] entering timed out for %s after 6 s — back at the door (character unusable)"):format(p.Name))
			end
			ps.boardedAt = nil
			syncPS(p, ps)
		end
	end
	-- the car leaves when everyone who can board has boarded (or after a wait)
	if m.carArrived and m.firstBoardAt and not m.departing then
		local waiting = false
		for _, p in ipairs(matchPlayers()) do
			local ps = m.players[p]
			if ps.status == "boarding" or ((ps.status == "active" or ps.status == "downed") and not m.boarded[p]) then
				waiting = true
			end
		end
		if waiting then
			if now() - m.firstBoardAt > 45 then
				warn("[CAR] 45 s failsafe reached with the team incomplete — departing anyway")
				departCar() -- never leave the match stuck at the gate
			end
		else
			-- v0.9.7.6: one short beat after the last rider is in (the same-tick
			-- departure read as a glitch), then straight out — no other pauses.
			if not m.fullBoardAt then
				m.fullBoardAt = now()
				carLog("All riders aboard", "pulling out in 0.6 s")
				notifyTeamKey("car.allIn", "good")
			end
			if now() - m.fullBoardAt >= 0.6 then
				departCar()
			end
		end
	end
	-- dawn
	if now() > m.endsAt then
		endMatch("dawn")
	end
end

-- main loop
task.spawn(function()
	local last = now()
	local acc = 0
	while true do
		task.wait(0.2)
		local dt = now() - last
		last = now()
		local ok, err = pcall(function()
			-- parties: when a party is full it departs (one run at a time per server)
			local busy = match ~= nil or lobbyPhase ~= "lobby"
			local starting = nil
			for id, pt in pairs(parties) do
				for i = #pt.members, 1, -1 do
					if not pt.members[i].Parent then
						table.remove(pt.members, i)
					end
				end
				if #pt.members == 0 then
					parties[id] = nil
				elseif busy or #pt.members < pt.size then
					pt.countdownEnd = nil
				else
					pt.countdownEnd = pt.countdownEnd or (now() + (pt.size == 1 and 3 or 5))
					if now() >= pt.countdownEnd and not starting then
						starting = pt
					end
				end
			end
			if starting then
				parties[starting.id] = nil
				for _, p in ipairs(starting.members) do
					partyOf[p] = nil
				end
				startMatch(starting.members)
			end
			if match and not match.ended then
				tickPlayers(dt)
				tickWorld(dt)
			end
			acc += dt
			if acc >= 0.5 then
				acc = 0
				broadcastLobby()
				if match and match.dirty and not match.ended then
					match.dirty = false
					broadcastMatch()
				elseif match and not match.ended then
					-- timer refresh every few seconds even without changes
					match.tick = (match.tick or 0) + 1
					if match.tick % 6 == 0 then
						broadcastMatch()
					end
				end
			end
		end)
		if not ok then
			log("mainloop", err)
		end
	end
end)

-- ===================== join / leave / reconnect =====================
local function returnCarried(m, ps)
	for _, key in ipairs(ps.carry) do
		if m.itemHome[key] then
			m.itemParts[key] = spawnItem(key, key, m.itemHome[key])
			m[key .. "Found"] = false
		end
	end
	ps.carry = {}
end

local function onCharacter(player, character)
	local hum = character:WaitForChild("Humanoid", 10)
	if not hum then
		return
	end
	hum.BreakJointsOnDeath = false
	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	-- v0.7 fall damage: remember the fastest downward speed during a fall, hurt on landing
	local fallPeak = 0
	local fallTop = 0
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Freefall then
			fallPeak = 0
			fallTop = hrp and hrp.Position.Y or 0
			task.spawn(function()
				while hrp and hrp.Parent and hum:GetState() == Enum.HumanoidStateType.Freefall do
					fallPeak = math.max(fallPeak, -hrp.AssemblyLinearVelocity.Y)
					fallTop = math.max(fallTop, hrp.Position.Y)
					task.wait()
				end
			end)
		elseif new == Enum.HumanoidStateType.Landed then
			local speed = fallPeak
			fallPeak = 0
			local drop = hrp and (fallTop - hrp.Position.Y) or 0
			if drop < Config.FallMinDrop then
				return -- normal jumps and small ledges never hurt (v0.8)
			end
			local ps2 = match and not match.ended and match.players[player]
			if not ps2 or (ps2.status ~= "active" and ps2.status ~= "holding") or speed <= Config.FallSafeSpeed or speed > 400 then
				return -- lobby, downed, or a teleport (absurd speed)
			end
			local dmg = math.floor((speed - Config.FallSafeSpeed) * Config.FallDamagePerSpeed)
			if dmg <= 0 then
				return
			end
			ps2.health -= dmg
			R.Fx:FireClient(player, "hit")
			if ps2.health <= 0 then
				knockDown(player, ps2)
			else
				syncPS(player, ps2)
				notify(player, "Bad fall! -" .. dmg .. " health.", "bad")
			end
		end
	end)
	task.wait(0.2)
	player:SetAttribute("Pose", nil)
	local ps = match and not match.ended and match.players[player]
	if ps then
		-- respawned mid-match (fell, reset, rejoined): back at the ranger station
		if ps.status == "downed" or ps.status == "boarded" or ps.status == "boarding" then
			ps.status = "active"
			removeRevivePrompt(player)
		end
		ps.lastPos = nil
		equipGear(player)
		pcall(function()
			player:RequestStreamAroundAsync(map.respawnCF.Position)
		end)
		character:PivotTo(map.respawnCF)
		hum.WalkSpeed = Config.WalkSpeed
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		syncPS(player, ps)
	else
		equipGear(player)
		character:PivotTo(map.lobby.spawnCF)
		player:SetAttribute("Status", "lobby")
	end
end

local function onPlayerAdded(player)
	choices[player] = { class = "Novice" }
	player.DevEnableMouseLock = false -- we use our own Shift Lock (Shift / mobile button / R3)
	player:SetAttribute("Status", "lobby")
	player.CharacterAdded:Connect(function(c)
		onCharacter(player, c)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	local data, canSave = DataService.load(player)
	if not player.Parent or not data then
		return
	end
	profiles[player] = { data = data, canSave = canSave }
	if data.classes[data.lastClass] then
		choices[player].class = data.lastClass
	end
	sendProfile(player)
	updateDecorations()
	if not canSave then
		notify(player, "Saving unavailable: progress from this session will not be saved.", "warn")
	end
	-- reconnect into the match that is still running
	local m = match
	if m and not m.ended and m.left[player.UserId] then
		local ps = m.left[player.UserId]
		m.left[player.UserId] = nil
		ps.status = "active"
		ps.flash = false
		ps.sprintReq = false
		ps.lastPos = nil
		m.players[player] = ps
		table.insert(m.order, player)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
		syncPS(player, ps)
		notify(player, "You're back in the run. You are at the ranger station.", "info")
		markDirty()
	end
	broadcastLobby()
	if match and not match.ended then
		broadcastMatch()
	end
end

local function onPlayerRemoving(player)
	local prof = profiles[player]
	local m = match
	if m and m.players[player] then
		local ps = m.players[player]
		if not m.ended then
			returnCarried(m, ps)
			if ps.status == "holding" then
				m.winchHolder = nil
				m.holderId = nil
				if not m.gateElectric then
					m.gateOpen = false
					MapBuilder.tweenGate(map, false)
					setPrompt(map.prompts.winch, "Hold the winch")
				end
			end
			if m.rangerLeader == player then
				m.rangerLeader = nil
			end
			m.boarded[player] = nil
			m.left[player.UserId] = ps
			notifyTeam(player.DisplayName .. " disconnected. Their items went back to where they were found.", "warn")
		end
		m.players[player] = nil
		removeRevivePrompt(player)
		local any = false
		for _ in pairs(m.players) do
			any = true
		end
		if not any and not m.ended then
			abortMatch()
		end
		markDirty()
	end
	leaveParty(player)
	profiles[player] = nil
	choices[player] = nil
	lastReq[player] = nil
	holdBegan[player] = nil
	if prof and prof.canSave then
		DataService.save(player, prof.data, true)
	end
	updateDecorations()
	broadcastLobby()
end

print("[BlackBor] server ready — map built, " .. #map.containers .. " containers")
Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

game:BindToClose(function()
	local pending = 0
	for player, prof in pairs(profiles) do
		if prof.canSave then
			pending += 1
			task.spawn(function()
				DataService.save(player, prof.data, true)
				pending -= 1
			end)
		end
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait(0.2)
	end
end)

--[[
	KeeperService.luau
	Пропавший смотритель — секретная концовка «Лесной долг».

	Поток:
	1. за матч его положение выбирается случайно (чердак деревни / бункер / хижина);
	2. игрок находит его и помогает встать (канал);
	3. смотритель следует за ближайшим живым игроком (проводы);
	4. если монстр подошёл слишком близко — смотритель пугается и убегает
	   обратно (можно попытаться снова);
	5. у скрытых ворот (старая дорога, северо-запад) появляется канал «Открыть тропу» —
	   концовка «Лесной долг».
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local KeeperService = {}

local ctx = nil
local npc = nil -- {model, root, parts...}
local state = nil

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

function KeeperService.Init(context)
	ctx = context
	ctx.services.Keeper = KeeperService
end

function KeeperService.StartMatch()
	KeeperService.StopMatch()
	local spotKey = ctx.match.placement and ctx.match.placement.keeperSpot
	if not spotKey then
		return
	end
	local spot = ctx.world.spots[spotKey]
	if not spot then
		Log.Error("keeper.spot", "Unknown keeper spot %s", tostring(spotKey))
		return
	end
	state = {
		spotKey = spotKey,
		pos = spot.pos,
		found = false,
		escorting = false,
		follower = nil,
	}
	-- промпт «обыскать» (отдельный якорь, чтобы не спорить за место с лутом)
	local anchor = Instance.new("Part")
	anchor.Name = "KeeperFinderAnchor"
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Anchored = true
	anchor.Position = spot.pos + Vector3.new(2.2, 0.6, 0)
	anchor.Parent = workspace:FindFirstChild("BlackBorWorld")
	state.anchor = anchor

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Присмотреться"
	prompt.ObjectText = "Что-то не так с этим местом"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = anchor
	prompt.Triggered:Connect(function(player)
		KeeperService.OnFoundAttempt(player)
	end)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	state.prompt = prompt
end

function KeeperService.StopMatch()
	if npc and npc.model then
		npc.model:Destroy()
	end
	npc = nil
	if state and state.anchor then
		state.anchor:Destroy()
	end
	if state and state.gatePrompt then
		state.gatePrompt:Destroy()
	end
	state = nil
end

function KeeperService.IsFound()
	return state and state.found or false
end

-- ===== Найти смотрителя =====
function KeeperService.OnFoundAttempt(player)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	if not state or state.found then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	state.found = true
	if state.prompt then
		state.prompt:Destroy()
		state.prompt = nil
	end

	-- появляется сам смотритель
	KeeperService.BuildNpc(state.pos)

	ctx.services.Quest.OnKeeperFound(player)
	toastTeam("Команда нашла пропавшего смотрителя. Он жив. Но не один — он боится.", "success", 6)

	-- промпт помощи
	local hrpPart = npc.model.PrimaryPart
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Помочь встать"
	prompt.ObjectText = "Смотритель"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = hrpPart
	prompt.Triggered:Connect(function(otherPlayer)
		KeeperService.StartEscort(otherPlayer)
	end)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	state.helpPrompt = prompt

	-- промпт у скрытых ворот (активен только во время провод)
	KeeperService.CreateGatePrompt()
end

-- ===== NPC =====
function KeeperService.BuildNpc(pos)
	local g = Instance.new("Model")
	g.Name = "MissingKeeper"
	local brown = Color3.fromRGB(88, 78, 62)
	local skin = Color3.fromRGB(168, 148, 128)

	local function part(name, size, color, cf, collide)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = collide == true
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Fabric
		p.CFrame = cf
		p.Parent = g
		return p
	end

	part("Legs", Vector3.new(1, 1.8, 0.6), brown, CFrame.new(pos + Vector3.new(0, 0.9, 0)))
	part("Torso", Vector3.new(1.2, 1.4, 0.7), Color3.fromRGB(70, 82, 66), CFrame.new(pos + Vector3.new(0, 2.4, 0.15)) * CFrame.Angles(math.rad(14), 0, 0))
	part("Head", Vector3.new(0.7, 0.75, 0.7), skin, CFrame.new(pos + Vector3.new(0, 3.35, 0.35)))
	part("ArmL", Vector3.new(0.3, 1.3, 0.3), brown, CFrame.new(pos + Vector3.new(-0.75, 2.3, 0.1)))
	part("ArmR", Vector3.new(0.3, 1.3, 0.3), brown, CFrame.new(pos + Vector3.new(0.75, 2.3, 0.1)))

	g.PrimaryPart = g:FindFirstChild("Torso")
	g.Parent = workspace:FindFirstChild("BlackBorWorld") or workspace
	npc = { model = g, pos = pos }
end

-- ===== Проводы =====
function KeeperService.StartEscort(player)
	if not (state and state.found) or state.escorting then
		return
	end
	if ctx.services.Channel.IsActive(player) then
		return
	end
	local ok, err = ctx.services.Channel.Start(player, {
		duration = 4,
		text = "Помощь смотрителю встать...",
		anchor = npc and npc.model.PrimaryPart.Position or state.pos,
		anchorRadius = 6,
		tag = "keeper",
		onDone = function()
			state.escorting = true
			state.follower = player
			toastTeam("Смотритель идёт за вами. Ведите его к скрытым воротам на северо-западе.", "success", 7)
			ctx.services.Quest.MarkStage("keeper", "find_keeper")
		end,
	})
	if not ok then
		toast(player, err or "Сейчас нельзя.", "error")
	end
end

function KeeperService.CreateGatePrompt()
	local gateInfo = ctx.world.interact.hiddenGate
	if not gateInfo then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Открыть скрытую тропу"
	prompt.ObjectText = "Скрытые ворота"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = gateInfo.part
	prompt.Triggered:Connect(function(player)
		KeeperService.OnGateAttempt(player)
	end)
	if ctx.RegisterPrompt then
		ctx.RegisterPrompt(prompt)
	end
	state.gatePrompt = prompt
end

function KeeperService.OnGateAttempt(player)
	if not (state and state.escorting) then
		toast(player, "Смотритель не пойдёт сюда один.", "info")
		return
	end
	-- смотритель должен быть рядом с воротами
	local gatePos = ctx.world.interact.hiddenGate.pos
	local npcPos = npc and npc.model.PrimaryPart.Position
	if not npcPos or MathUtil.Dist2D(npcPos, gatePos) > 14 then
		toast(player, "Смотритель слишком далеко. Подзовите его.", "info")
		return
	end
	local ok, err = ctx.services.Channel.Start(player, {
		duration = 10,
		text = "Открытие скрытой тропы...",
		anchor = gatePos,
		anchorRadius = 6,
		tag = "gate",
		onDone = function()
			ctx.services.Quest.OnKeeperEscorted(player)
			if ctx.services.Ending then
				ctx.services.Ending.Resolve("debt", player)
			end
		end,
	})
	if not ok then
		toast(player, err or "Сейчас нельзя.", "error")
	end
end

-- ===== Тик провод: следование и страх монстра =====
function KeeperService.Update(dt)
	if not (state and state.escorting and npc and npc.model) then
		return
	end
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end

	-- монстр близко — смотритель убегает обратно
	local monsterPos = ctx.services.Monster.GetRootPosition and ctx.services.Monster.GetRootPosition()
	if monsterPos and MathUtil.Dist2D(monsterPos, npc.model.PrimaryPart.Position) < 25 then
		KeeperService.Flee()
		return
	end

	-- цель: ближайший живой игрок
	local bestPlayer, bestDist = nil, math.huge
	for player, ps in pairs(ctx.match.players) do
		if player.Parent and not ps.downed and player.Character then
			local hrp = player.Character:FindFirstChild("HumanoidRootPart")
			if hrp then
				local d = MathUtil.Dist2D(hrp.Position, npc.model.PrimaryPart.Position)
				if d < bestDist then
					bestDist, bestPlayer = d, player
				end
			end
		end
	end
	if not bestPlayer or bestDist < 5 then
		return -- стоит рядом
	end
	local targetHrp = bestPlayer.Character:FindFirstChild("HumanoidRootPart")
	if not targetHrp then
		return
	end

	-- движение к цели (прямо, с приземлением по земле)
	local cur = npc.model.PrimaryPart.Position
	local dir = targetHrp.Position - cur
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude > 0.5 then
		dir = dir.Unit
		local speed = 8.5
		local newPos = cur + dir * speed * dt
		-- простая проверка препятствий
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Blacklist
		params.FilterDescendantsInstances = { npc.model }
		local hit = workspace:Raycast(newPos + Vector3.new(0, 2, 0), dir * 2.5, params)
		if not hit then
			npc.model.PrimaryPart.CFrame = CFrame.new(newPos + Vector3.new(0, 2.4, 0))
				* CFrame.Angles(0, math.atan2(dir.X, dir.Z), 0)
			-- остальные части следует за torso: пересчитываем смещения
			KeeperService.SyncNpcParts(npc.model.PrimaryPart.Position)
		end
	end
end

-- Синхронизация остальных частей NPC относительно torso (PrimaryPart).
local offsets = nil
function KeeperService.SyncNpcParts(newPos)
	if not npc or not npc.model or not npc.model.PrimaryPart then
		return
	end
	if not offsets then
		offsets = {}
		local primaryPos = npc.model.PrimaryPart.Position
		for _, child in ipairs(npc.model:GetChildren()) do
			if child:IsA("BasePart") and child ~= npc.model.PrimaryPart then
				offsets[child] = child.Position - primaryPos
			end
		end
	end
	for part, off in pairs(offsets) do
		if part and part.Parent then
			part.CFrame = CFrame.new(newPos + off) * npc.model.PrimaryPart.CFrame.Rotation
		end
	end
end

function KeeperService.Flee()
	if not (state and npc and npc.model) then
		return
	end
	state.escorting = false
	state.follower = nil
	npc.model.PrimaryPart.CFrame = CFrame.new(state.pos + Vector3.new(0, 2.4, 0))
	KeeperService.SyncNpcParts(state.pos)
	offsets = nil
	toastTeam("Смотритель испугался монстра и убежал обратно в своё убежище. Он всё ещё там — попробуйте снова.", "warn", 6)
end

return KeeperService
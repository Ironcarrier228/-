--[[
	AbilityService.luau
	Активация способностей классов. Сервер проверяет: класс, использования
	за матч, кулдаун и дистанцию до цели (если способность целевая).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local MathUtil = require(Shared:WaitForChild("Util"):WaitForChild("MathUtil"))

local AbilityService = {}

local ctx = nil
local lastUse = {} -- [player] = { [abilityId] = os.clock }

local function toast(player, text, kind, dur)
	if ctx.remotes.Toast and player and player.Parent then
		ctx.remotes.Toast:FireClient(player, text, kind or "info", dur or 4)
	end
end

function AbilityService.Init(context)
	ctx = context
	ctx.services.Ability = AbilityService
end

function AbilityService.StopMatch()
	lastUse = {}
end

function AbilityService.Handle(player, abilityId)
	if not (ctx.match and ctx.match.state == "Running") then
		return
	end
	local ps = ctx.match.players[player]
	if not ps or ps.downed then
		return
	end
	local classDef = ps.classDef
	if not classDef or not classDef.ability then
		toast(player, "У вашего класса нет способности.", "info")
		return
	end
	if classDef.ability.id ~= abilityId then
		return
	end

	-- лимит использований за матч
	local uses = ps.abilityUses[abilityId] or 0
	if uses >= (classDef.ability.usesPerMatch or 1) then
		toast(player, "Способность закончилась на этот матч.", "info")
		return
	end
	-- кулдаун
	local t = os.clock()
	lastUse[player] = lastUse[player] or {}
	local last = lastUse[player][abilityId] or 0
	local cd = classDef.ability.cooldown or 0
	if t - last < cd then
		toast(player, string.format("Перезарядка: %d сек.", math.ceil(cd - (t - last))), "info")
		return
	end

	local ok = AbilityService.TryUse(player, ps, classDef.ability.id)
	if ok then
		lastUse[player][abilityId] = t
		ps.abilityUses[abilityId] = uses + 1
	end
end

function AbilityService.TryUse(player, ps, abilityId)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")

	if abilityId == "markTracks" then
		-- Следопыт: отметить направление цели команде
		ctx.services.Signal.MarkTracksForTeam(player)
		toast(player, "Следы отмечены: команда видит направление.", "success")
		return true
	end

	if abilityId == "emergencyAid" then
		-- Медик: мгновенный подъём без аптечки (1 раз за матч)
		return ctx.services.Rescue.EmergencyAid(player)
	end

	if abilityId == "fieldFix" then
		-- Механик: временная починка ближайшей вышки или генератора
		local interact = ctx.world.interact
		-- генератор станции
		if not ctx.match.flags.powerOn and interact.generator then
			local d = hrp and MathUtil.Dist2D(hrp.Position, interact.generator.pos) or math.huge
			if d < 14 then
				ctx.match.flags.powerOn = true
				ctx.services.Quest.OnPowerOn(player)
				if interact.generatorLight then
					interact.generatorLight.Brightness = 0.8
				end
				toast(player, "Генератор временно починен. Свет есть.", "success", 5)
				return true
			end
		end
		-- вышки
		local Towers = require(Shared:WaitForChild("Towers"))
		for _, def in ipairs(Towers.List) do
			local info = interact[def.id]
			if info and info.install then
				local d = hrp and MathUtil.Dist2D(hrp.Position, info.install.pos) or math.huge
				if d < 14 then
					ctx.services.Tower.FieldFix(player, def.id)
					return true
				end
			end
		end
		toast(player, "Рядом нет вышки или генератора для починки.", "info")
		return false
	end

	if abilityId == "ping" then
		-- Радист: точный пеленг (риск ложного у монстра — внутри SignalService)
		ctx.services.Signal.RequestBearing(player)
		toast(player, "Пеленг снят. Держите направление 30 секунд.", "success")
		return true
	end

	if abilityId == "holdBreath" then
		-- Тихий: 8 секунд без шума
		ps.noiseHoldUntil = os.clock() + 8
		toast(player, "Дыхание задержано: лес вас не слышит 8 секунд.", "success")
		return true
	end

	return false
end

return AbilityService
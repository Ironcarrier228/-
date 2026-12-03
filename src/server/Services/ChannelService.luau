--[[
	ChannelService.luau
	Универсальная система «каналов» с удержанием: спасение товарища,
	настройка вышки, удержание механизма, проводы смотрителя.

	Правила:
	- у игрока не может быть больше одного активного канала;
	- канал прерывается, если игрок ушёл от якоря, погиб, покинул матч
	  или канал отменили сервисом;
	- прогресс транслируется клиенту (ChannelProgress/ChannelEnd),
	  но решение о завершении принимает ТОЛЬКО сервер.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local ChannelService = {}

local ctx = nil
local channels = {} -- [player] = channelRecord
local nextId = 0

local function broadcast(player, name, ...)
	if not ctx then
		return
	end
	local remote = ctx.remotes[name]
	if remote and player and player.Parent then
		remote:FireClient(player, ...)
	end
end

function ChannelService.Init(context)
	ctx = context
	ctx.services.Channel = ChannelService
end

--[[
	opts: {
		duration = число (сек),
		text = строка для HUD,
		anchor = Vector3? (игрок должен оставаться рядом; по умолчанию — стартовая позиция),
		anchorRadius = число? (по умолчанию 5),
		allowMove = boolean? (канал не привязан к позиции),
		onStart = fn(player) -> ok, err?,   (доп. проверка перед стартом)
		onDone = fn(player),
		onInterrupt = fn(player, reason),
		tag = строка? ("revive"/"tune"/...),
		target = Player? (прогресс также виден этому игроку),
	}
]]
function ChannelService.Start(player, opts)
	if not player or not player.Parent then
		return false, "Нет игрока"
	end
	if channels[player] then
		return false, "Канал уже занят"
	end
	if opts.onStart then
		local ok, err = opts.onStart(player)
		if not ok then
			return false, err or "Нельзя начать"
		end
	end

	nextId += 1
	local char = player.Character
	local anchor = opts.anchor or (char and char:GetPivot().Position) or Vector3.zero
	local record = {
		id = nextId,
		tag = opts.tag or "generic",
		duration = math.max(0.5, opts.duration or 5),
		text = opts.text or "",
		anchor = anchor,
		anchorRadius = opts.anchorRadius or 5,
		allowMove = opts.allowMove == true,
		elapsed = 0,
		onDone = opts.onDone,
		onInterrupt = opts.onInterrupt,
		target = opts.target,
	}
	channels[player] = record

	broadcast(player, "ChannelProgress", record.id, 0, record.text)

	task.spawn(function()
		local tickRate = 0.15
		while channels[player] == record do
			task.wait(tickRate)
			record.elapsed += tickRate

			local reason
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChild("Humanoid")
			if not char or not player.Parent then
				reason = "gone"
			elseif not hrp or not hum or hum.Health <= 0 then
				reason = "dead"
			elseif hum:GetAttribute("Downed") then
				reason = "downed"
			elseif not record.allowMove and record.anchor then
				local drift = (hrp.Position - record.anchor).Magnitude
				if drift > record.anchorRadius then
					reason = "moved"
				end
			end

			if reason then
				ChannelService.Interrupt(player, reason)
				return
			end

			local progress = math.min(record.elapsed / record.duration, 1)
			broadcast(player, "ChannelProgress", record.id, progress, record.text)
			if record.target then
				broadcast(record.target, "ChannelProgress", record.id, progress, record.text)
			end

			if progress >= 1 then
				break
			end
		end

		if channels[player] == record then
			channels[player] = nil
			broadcast(player, "ChannelEnd", record.id, true)
			if record.target then
				broadcast(record.target, "ChannelEnd", record.id, true)
			end
			if record.onDone then
				local ok, err = pcall(record.onDone, player)
				if not ok then
					Log.Error("channel.done", "onDone error: %s", tostring(err))
				end
			end
		end
	end)

	return true
end

function ChannelService.Interrupt(player, reason)
	local record = channels[player]
	if not record then
		return
	end
	channels[player] = nil
	broadcast(player, "ChannelEnd", record.id, false, reason)
	if record.target then
		broadcast(record.target, "ChannelEnd", record.id, false, reason)
	end
	if record.onInterrupt then
		local ok, err = pcall(record.onInterrupt, player, reason)
		if not ok then
			Log.Error("channel.interrupt", "onInterrupt error: %s", tostring(err))
		end
	end
end

function ChannelService.IsActive(player)
	return channels[player] ~= nil
end

function ChannelService.GetTag(player)
	local record = channels[player]
	return record and record.tag or nil
end

-- Прервать все каналы (конец матча и т.п.).
function ChannelService.InterruptAll()
	for player in pairs(channels) do
		ChannelService.Interrupt(player, "match-end")
	end
end

function ChannelService.StopAll()
	table.clear(channels)
end

return ChannelService
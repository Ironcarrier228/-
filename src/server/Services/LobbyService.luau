--[[
	LobbyService.luau
	Лобби: готовность игроков, выбор классов, стойки с промптами,
	украшения лобби за покупки, список игроков.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))
local Classes = require(Shared:WaitForChild("Classes"))

local LobbyService = {}

local ctx = nil
local lobby = nil -- { ready = {}, firstReadyAt = 0, checkTimer = 0 }

function LobbyService.Init(context)
	ctx = context
	ctx.services.Lobby = LobbyService
	lobby = { ready = {}, firstReadyAt = 0, checkTimer = 0 }
end

-- Промпты на стойках классов (создаются один раз при старте сервера).
function LobbyService.SetupStands()
	local lobbyData = ctx.world and ctx.world.lobby
	if not lobbyData then
		return
	end
	local standFolder = Instance.new("Folder")
	standFolder.Name = "ClassStands"
	standFolder.Parent = ctx.world.lobby.model

	for classId, pos in pairs(lobbyData.standPositions) do
		local anchor = Instance.new("Part")
		anchor.Name = "StandPrompt_" .. classId
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.Transparency = 1
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.Anchored = true
		anchor.Position = pos
		anchor.Parent = standFolder

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Выбрать класс"
		prompt.ObjectText = "Стойка: " .. Classes.Get(classId).name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Parent = anchor
		prompt.Triggered:Connect(function(player)
			if ctx.remotes.OpenMenu and player.Parent then
				ctx.remotes.OpenMenu:FireClient(player, "classes")
			end
		end)
		if ctx.RegisterPrompt then
			ctx.RegisterPrompt(prompt)
		end
	end

	-- Продавец классов (фигуру строит Lobby.luau): тот же выбор классов
	local vp = lobbyData.vendorPos
	if vp then
		local anchor = Instance.new("Part")
		anchor.Name = "VendorPrompt"
		anchor.Size = Vector3.new(1, 1, 1)
		anchor.Transparency = 1
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.Anchored = true
		anchor.Position = vp + Vector3.new(0, 3, 0)
		anchor.Parent = standFolder

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Поговорить с продавцом"
		prompt.ObjectText = "Продавец: смотритель Карп — выбор класса"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Parent = anchor
		prompt.Triggered:Connect(function(player)
			if ctx.remotes.OpenMenu and player.Parent then
				ctx.remotes.OpenMenu:FireClient(player, "classes")
			end
		end)
		if ctx.RegisterPrompt then
			ctx.RegisterPrompt(prompt)
		end
	end
end

-- ===== Готовность =====
function LobbyService.OnSetReady(player, ready)
	if not ctx.match then
		return
	end
	if ctx.match.state ~= "Lobby" then
		return
	end
	local wasReady = lobby.ready[player]
	lobby.ready[player] = ready == true
	if ready and not wasReady then
		lobby.firstReadyAt = lobby.firstReadyAt or os.clock()
	end

	LobbyService.BroadcastLobby()

	-- вся комната готова — быстрый старт её матча
	local roomId = ctx.services.Match.RoomOf(player)
	if LobbyService.RoomAllReady(roomId) then
		if ctx.services.Match.GetState() == "Lobby" then
			ctx.services.Match.StartCountdown(6, roomId)
		end
	end
end

function LobbyService.AllReady()
	local count = 0
	local readyCount = 0
	for _, player in ipairs(Players:GetPlayers()) do
		count += 1
		if lobby.ready[player] then
			readyCount += 1
		end
	end
	return count >= Config.Match.MinPlayers and readyCount == count
end

-- Комната готова: есть игроки (не меньше MinPlayers) и все её члены готовы
function LobbyService.RoomAllReady(roomId)
	local members = ctx.services.Match.RoomPlayers(roomId)
	if #members < Config.Match.MinPlayers then
		return false
	end
	for _, player in ipairs(members) do
		if not lobby.ready[player] then
			return false
		end
	end
	return true
end

-- Фоновая проверка: старт по таймауту ожидания, если все готовы не собираются.
function LobbyService.Update(dt)
	if not ctx.match or ctx.match.state ~= "Lobby" then
		return
	end
	lobby.checkTimer += dt
	if lobby.checkTimer < 1 then
		return
	end
	lobby.checkTimer = 0

	if ctx.services.Match.GetState() ~= "Lobby" then
		return
	end

	-- каждая комната со всей готовой командой стартует отдельно
	for roomId = 1, 5 do
		if LobbyService.RoomAllReady(roomId) then
			ctx.services.Match.StartCountdown(3, roomId)
			return
		end
	end

	local readyCount = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if lobby.ready[player] then
			readyCount += 1
		end
	end
	if readyCount == 0 then
		lobby.firstReadyAt = 0
		return
	end
	lobby.firstReadyAt = lobby.firstReadyAt or os.clock()
	if os.clock() - lobby.firstReadyAt >= Config.Match.MaxLobbyWaitSeconds then
		-- запасной путь: стартует комната первого готового игрока
		local roomId = ctx.services.Match.RoomOf(Players:GetPlayers()[1])
		ctx.services.Match.StartCountdown(3, roomId)
	end
end

-- ===== Выбор класса =====
function LobbyService.OnSelectClass(player, classId)
	if ctx.match and ctx.match.state ~= "Lobby" then
		return
	end
	local profile = ctx.services.Data.Get(player)
	if not profile then
		return
	end
	if classId ~= Classes.FreeId and classId ~= nil then
		if not profile.ownedClasses[classId] then
			if ctx.remotes.Toast and player.Parent then
				ctx.remotes.Toast:FireClient(player, "Класс не куплен. Загляните в лавку.", "error")
			end
			return
		end
		profile.equippedClass = classId
	else
		profile.equippedClass = nil
	end
	ctx.services.Data.MarkDirty(player)
	ctx.services.Data.BroadcastProfile(player)
	LobbyService.BroadcastLobby()
end

-- ===== список игроков лобби =====
function LobbyService.BroadcastLobby()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local profile = ctx.services.Data.Get(player)
		list[#list + 1] = {
			name = player.Name,
			ready = lobby.ready[player] == true,
			classId = (profile and profile.equippedClass) or Classes.FreeId,
			room = ctx.services.Match and ctx.services.Match.RoomOf(player) or 1,
		}
	end
	local counts = ctx.services.Match and ctx.services.Match.RoomCounts() or nil
	if ctx.remotes.LobbyUpdate then
		ctx.remotes.LobbyUpdate:FireClients(list, counts)
	end
end

-- Сброс лобби после матча (готовность снята).
function LobbyService.OnLobbyReset()
	lobby.ready = {}
	lobby.firstReadyAt = nil
	LobbyService.BroadcastLobby()
end

function LobbyService.OnPlayerAdded(player)
	lobby.ready[player] = false
	LobbyService.BroadcastLobby()
	LobbyService.ApplyDecorations(player)
end

function LobbyService.OnPlayerRemoving(player)
	lobby.ready[player] = nil
	lobby.firstReadyAt = nil
	if ctx.services.Match and ctx.services.Match.ForgetPlayer then
		ctx.services.Match.ForgetPlayer(player)
	end
	LobbyService.BroadcastLobby()
end

-- ===== Украшения лобби (покупки) =====
function LobbyService.ApplyDecorations(player)
	local profile = ctx.services.Data.Get(player)
	local lobbyData = ctx.world and ctx.world.lobby
	if not (profile and lobbyData) then
		return
	end
	-- позиции decor вокруг места сбора
	local decorFolder = lobbyData.model:FindFirstChild("Decorations")
	if not decorFolder then
		decorFolder = Instance.new("Folder")
		decorFolder.Name = "Decorations"
		decorFolder.Parent = lobbyData.model
	end
	local basePos = lobbyData.gatheringPos
	local offsets = {
		decor_lantern = Vector3.new(6, 0, 4),
		decor_poster = Vector3.new(-6, 2.5, 6),
		decor_shelf = Vector3.new(6, 0, -6),
	}
	for decorId, offset in pairs(offsets) do
		if profile.lobbyDecor[decorId] then
			local name = "Decor_" .. decorId
			if not decorFolder:FindFirstChild(name .. "_" .. player.UserId) then
				local part = Instance.new("Part")
				part.Name = name .. "_" .. player.UserId
				part.Anchored = true
				part.CanCollide = false
				part.Size = decorId == "decor_poster" and Vector3.new(2.4, 1.8, 0.15) or Vector3.new(0.8, 1.2, 0.8)
				part.Position = basePos + offset
				if decorId == "decor_lantern" then
					part.Color = Color3.fromRGB(255, 210, 140)
					part.Material = Enum.Material.Neon
					local light = Instance.new("PointLight")
					light.Color = Color3.fromRGB(255, 200, 130)
					light.Range = 14
					light.Brightness = 0.5
					light.Parent = part
				elseif decorId == "decor_poster" then
					part.Color = Color3.fromRGB(170, 150, 120)
					part.Material = Enum.Material.Fabric
				else
					part.Color = Color3.fromRGB(92, 70, 48)
					part.Material = Enum.Material.WoodPlanks
				end
				part.Parent = decorFolder
			end
		end
	end
end

return LobbyService
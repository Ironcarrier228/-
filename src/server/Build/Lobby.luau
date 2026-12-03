--[[
	Lobby.luau
	Лобби: уютная, но тревожная лесная станция перед въездом в парк.
	Функции: стол с картой, стена фотографий пропавших смотрителей,
	доска улик, стойки выбора классов, место сбора команды, крыльцо
	с фонарями, вид на лес за окнами, редкие атмосферные огни вдали.

	Возвращает: { model, standPositions, gatheringPos, updatables, spawn }
]]

local Props = require(script.Parent.Props)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))
local Classes = require(Shared:WaitForChild("Classes"))

local Lobby = {}

local P = Props.Palette

-- Имена пропавших смотрителей (вымышленные, для атмосферы).
local MISSING_RANGERS = {
	"В. Гущин", "М. Отарова", "П. Лин", "С. Дорн", "А. Ветрова", "И. Мороз",
}

function Lobby.Build(parent)
	local result = {
		standPositions = {},
		updatables = {},
	}
	local origin = World.LobbyOrigin
	local g = Props.Group("LobbyStation", parent)

	-- Площадка: земля + дорожка
	Props.Part(g, {
		Position = origin + Vector3.new(0, -0.25, 0), Size = Vector3.new(240, 0.5, 240),
		Color = P.Grass, Material = "Grass", Name = "LobbyGround",
	})
	Props.Path(g, {
		origin + Vector3.new(0, 0, -34),
		origin + Vector3.new(0, 0, 18),
	}, 8, P.Dirt, "Slate")

	-- Дом станции: зал 40x26
	local hallOrigin = origin + Vector3.new(0, 0, 0)
	Props.Floor(g, hallOrigin, Vector3.new(40, 0, 26), P.WoodDark, "WoodPlanks")
	Props.Walls(g, {
		origin = hallOrigin, size = Vector3.new(40, 9, 26),
		doorSide = "S", doorWidth = 6, doorHeight = 7,
	}, P.Wood, "WoodPlanks")
	Props.GableRoof(g, hallOrigin + Vector3.new(0, 9, 0), 42, 28, 4)

	-- Оконная полоса на северной стене (вид на лес)
	for i = -2, 2 do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(i * 7, 5, 13.05), Size = Vector3.new(5, 2.6, 0.15),
			Color = P.Glass, Material = "Glass", Transparency = 0.4, Name = "LobbyWindow",
			CanCollide = false,
		})
	end

	-- Крыльцо с фонарями
	Props.Part(g, {
		Position = hallOrigin + Vector3.new(0, 0.1, -16), Size = Vector3.new(14, 0.4, 6),
		Color = P.WoodPlank, Material = "WoodPlanks", Name = "Porch",
	})
	Props.Lantern(g, hallOrigin + Vector3.new(-5.5, 3.4, -15), Color3.fromRGB(255, 205, 140), 20, 0.7)
	Props.Lantern(g, hallOrigin + Vector3.new(5.5, 3.4, -15), Color3.fromRGB(255, 205, 140), 20, 0.7)
	Props.SignPost(g, hallOrigin + Vector3.new(9, 0, -18), "СТАНЦИЯ У ВЪЕЗДА\n«ЧЁРНЫЙ БОР»", 0)

	-- Интерьер: два тёплых света (мало, но достаточно)
	Props.Lantern(g, hallOrigin + Vector3.new(-10, 6.5, 0), Color3.fromRGB(255, 210, 150), 30, 0.55)
	Props.Lantern(g, hallOrigin + Vector3.new(10, 6.5, 0), Color3.fromRGB(255, 210, 150), 30, 0.55)

	-- Длинный стол с картой парка
	local mapTable = Props.Table(g, hallOrigin + Vector3.new(0, 0, 2), 12, 5, 1.25)
	local mapTop = mapTable:FindFirstChild("Top")
	if mapTop then
		Props.SurfaceLabel(mapTop,
			"КАРТА НАЦПАРКА «ЧЁРНЫЙ БОР»\n\n"
				.. "Въезд — юг        Лагерь — юго-запад\n"
				.. "Станция — центр   Вышка — север\n"
				.. "Лесопилка — восток   Болото — запад\n\n"
				.. "Не сходите с троп после заката.",
			{ Face = Enum.NormalId.Top, PixelsPerStud = 13, Color = Color3.fromRGB(214, 204, 172) })
	end
	result.mapTable = mapTop

	-- Стена фотографий пропавших смотрителей (запад)
	local photoWallX = hallOrigin.X - 19.6
	for i, name in ipairs(MISSING_RANGERS) do
		local pz = hallOrigin.Z - 9 + (i - 1) * 3.6
		local frame = Props.Part(g, {
			Position = Vector3.new(photoWallX, 5, pz), Size = Vector3.new(0.2, 2.6, 2),
			Color = Color3.fromRGB(40, 42, 44), Material = "Metal", Name = "PhotoFrame",
			CanCollide = false,
		})
		Props.SurfaceLabel(frame, "ПРОПАЛ\n" .. name, {
			Face = Enum.NormalId.Right, PixelsPerStud = 20,
			Color = Color3.fromRGB(190, 190, 180),
		})
	end

	-- Доска улик (восток): пробковая доска + записи + «нити»
	local board = Props.Part(g, {
		Position = hallOrigin + Vector3.new(19.6, 5, 0), Size = Vector3.new(0.3, 5, 9),
		Color = Color3.fromRGB(150, 120, 84), Material = "Fabric", Name = "EvidenceBoard",
		CanCollide = false,
	})
	for i = 1, 7 do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(19.4, 4 + (i % 3) * 1.1, -3.2 + (i % 4) * 2.1),
			Size = Vector3.new(0.1, 0.9, 0.7),
			Color = if i % 2 == 0 then P.Paper else Color3.fromRGB(170, 90, 80),
			Name = "Note", CanCollide = false,
		})
	end
	Props.SurfaceLabel(board, "ДОСКА УЛИК", { Face = Enum.NormalId.Left, PixelsPerStud = 18 })

	-- Стойки выбора классов (южная стена, в ряд)
	local standY = 0
	local startX = -14
	for idx, class in ipairs(Classes.List) do
		local px = startX + (idx - 1) * 7
		local pz = hallOrigin.Z - 10
		local pedestal = Props.Part(g, {
			Position = Vector3.new(px, 1.1 + standY, pz), Size = Vector3.new(2.2, 2.2, 2.2),
			Color = P.WoodDark, Material = "Wood", Name = "ClassStand_" .. class.id,
		})
		Props.Part(g, {
			Position = Vector3.new(px, 2.35 + standY, pz), Size = Vector3.new(2.4, 0.3, 2.4),
			Color = class.color, Material = "Neon", Name = "StandTop", CanCollide = false,
			CastShadow = false,
		})
		Props.SurfaceLabel(pedestal, string.upper(class.name), { Face = Enum.NormalId.South, PixelsPerStud = 16 })
		result.standPositions[class.id] = Vector3.new(px, 1.4, pz - 2)
	end

	-- Место сбора команды: круг из брёвен у камина-очага (без огня — просто камни)
	local gatherPos = hallOrigin + Vector3.new(0, 0, -6)
	for i = 0, 5 do
		local a = i / 6 * math.pi * 2
		Props.Part(g, {
			CFrame = CFrame.new(gatherPos + Vector3.new(math.cos(a) * 4, 0.5, math.sin(a) * 4))
				* CFrame.Angles(0, a, math.rad(90)),
			Size = Vector3.new(1, 1, 3), Color = P.Bark, Name = "GatherLog",
		})
	end
	result.gatheringPos = gatherPos

	-- Лес вокруг площадки + далёкие атмосферные огни
	local rng = Random.new(4242)
	for i = 1, 46 do
		local a = rng:NextNumber() * math.pi * 2
		local r = 60 + rng:NextNumber() * 50
		local pos = origin + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if math.abs(pos.X - origin.X) > 26 or math.abs(pos.Z - origin.Z) > 26 then
			Props.Tree(g, pos, rng, 1.0 + rng:NextNumber() * 0.5)
		end
	end
	-- Редкие огни вдали (мерцают медленно — «что-то в лесу»)
	for i = 1, 2 do
		local a = rng:NextNumber() * math.pi * 2
		local farPos = origin + Vector3.new(math.cos(a) * 105, 2.5, math.sin(a) * 105)
		local light = Props.Part(g, {
			Position = farPos, Size = Vector3.new(0.4, 0.4, 0.4),
			Color = Color3.fromRGB(200, 160, 90), Material = "Neon", Name = "FarLight",
			CanCollide = false, CanQuery = false, CastShadow = false,
		})
		local seed = rng:NextNumber() * 10
		table.insert(result.updatables, function(_dt, elapsed)
			light.Transparency = (math.sin(elapsed * 0.35 + seed) > 0.55) and 0.15 or 0.95
		end)
	end

	-- SpawnLocation лобби
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "LobbySpawn"
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(World.LobbySpawn)
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.AllowTeamChangeOnTouch = false
	spawn.Enabled = true
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Parent = g

	-- Увеличенный масштаб станции («здания больше»): единый affine-скей
	-- вокруг LobbyOrigin. SpawnLocation НЕ масштабируется (точка спавна
	-- остаётся на World.LobbySpawn). Stand/gathering-позиции пересчитываются
	-- тем же преобразованием, чтобы промпты и место сбора остались на месте.
	local LOBBY_SCALE = 1.4
	do
		for _, d in ipairs(g:GetDescendants()) do
			if d:IsA("BasePart") and not d:IsA("SpawnLocation") then
				d.Size = d.Size * LOBBY_SCALE
				d.Position = origin + (d.Position - origin) * LOBBY_SCALE
			elseif d:IsA("PointLight") or d:IsA("SpotLight") then
				d.Range = d.Range * LOBBY_SCALE
			end
		end
		for classId, pos in pairs(result.standPositions) do
			result.standPositions[classId] = origin + (pos - origin) * LOBBY_SCALE
		end
		if result.gatheringPos then
			result.gatheringPos = origin + (result.gatheringPos - origin) * LOBBY_SCALE
		end
	end

	result.model = g
	result.spawn = spawn
	return result
end

return Lobby
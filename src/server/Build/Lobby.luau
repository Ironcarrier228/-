--[[
	Lobby.luau
	Лобби: дом станции у въезда в парк — обшитый досками сруб на сваях,
	с террасой-крыльцом с перилами, лестницей, тремя дверями на фасаде
	и стеновыми фонарями (стиль референса: приподнятый лесной сарай).
	Функции: стол с картой, стена фотографий пропавших смотрителей,
	доска улик, стойки выбора классов, место сбора команды, вид на лес
	за окнами, редкие атмосферные огни вдали.

	Возвращает: { model, standPositions, gatheringPos, updatables, spawn }
]]

local Props = require(script.Parent.Props)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))
local Classes = require(Shared:WaitForChild("Classes"))

local Lobby = {}

local P = Props.Palette

-- Высота пола/террасы над землёй: дом поднят на сваях (виден подвал).
local DECK = 2.4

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

	-- Площадка: земля + дорожка к лестнице крыльца
	Props.Part(g, {
		Position = origin + Vector3.new(0, -0.25, 0), Size = Vector3.new(240, 0.5, 240),
		Color = P.Grass, Material = "Grass", Name = "LobbyGround",
	})
	Props.Path(g, {
		origin + Vector3.new(0, 0, -44),
		origin + Vector3.new(2, 0, -32),
		origin + Vector3.new(14, 0, -26.5),
	}, 8, P.Dirt, "Slate")

	-- ===================== Дом: сруб на сваях =====================
	local hallOrigin = origin + Vector3.new(0, DECK, 0)

	-- Сваи под домом + укосины (виден открытый подвал)
	for _, px in ipairs({ -18, -12, -6, 0, 6, 12, 18 }) do
		for _, pz in ipairs({ -11, 0, 11 }) do
			Props.Part(g, {
				Position = origin + Vector3.new(px, DECK / 2, pz), Size = Vector3.new(0.55, DECK, 0.55),
				Color = P.WoodDark, Material = "Wood", Name = "Pile",
			})
		end
	end
	for i, px in ipairs({ -15, -3, 9, 17 }) do
		Props.Part(g, {
			CFrame = CFrame.new(origin + Vector3.new(px, DECK / 2, -11.3))
				* CFrame.Angles(0, 0, math.rad(if i % 2 == 0 then 45 else -45)),
			Size = Vector3.new(0.3, 4.4, 0.3),
			Color = P.WoodDark, Material = "Wood", Name = "Brace", CanCollide = false,
		})
	end

	-- Пол, стены (дверной проём на юг — главный вход), угловые столбы
	Props.Floor(g, hallOrigin, Vector3.new(40, 0, 26), P.WoodDark, "WoodPlanks")
	Props.Walls(g, {
		origin = hallOrigin, size = Vector3.new(40, 9, 26),
	 doorSide = "S", doorWidth = 6, doorHeight = 7,
	}, P.Wood, "WoodPlanks")
	for _, px in ipairs({ -20, 20 }) do
		for _, pz in ipairs({ -13, 13 }) do
			Props.Part(g, {
				Position = hallOrigin + Vector3.new(px, 4.5, pz), Size = Vector3.new(0.7, 9, 0.7),
				Color = P.WoodDark, Material = "Wood", Name = "CornerPost",
			})
		end
	end
	-- Цокольный обвес по периметру на уровне пола
	Props.Part(g, {
		Position = hallOrigin + Vector3.new(0, -0.35, 0), Size = Vector3.new(41, 0.5, 27),
		Color = P.WoodDark, Material = "Wood", Name = "Skirt", CanCollide = false,
	})

	-- ===================== Фасад: три двери + фонари =====================
	-- Центральная двойная дверь (главный вход, заполняет проём 6x7)
	for _, sign in ipairs({ -1, 1 }) do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 1.5, 3.5, -13.15), Size = Vector3.new(2.9, 7, 0.25),
			Color = P.Wood, Material = "WoodPlanks", Name = "FrontDoor",
		})
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 0.35, 3.4, -13.35), Size = Vector3.new(0.18, 0.5, 0.18),
			Color = Color3.fromRGB(60, 52, 40), Material = "Metal", Name = "DoorHandle", CanCollide = false,
		})
	end
	-- Боковые одинарные двери (закрытые, декоративные)
	for _, sign in ipairs({ -1, 1 }) do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 11, 2.9, -13.2), Size = Vector3.new(2.6, 5.8, 0.25),
			Color = P.Wood, Material = "WoodPlanks", Name = "SideDoor", CanCollide = false,
		})
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 11, 5.95, -13.2), Size = Vector3.new(3, 0.3, 0.35),
			Color = P.WoodDark, Material = "Wood", Name = "DoorLintel", CanCollide = false,
		})
	end
	-- Стеновые фонари между дверями (как на референсе)
	for _, px in ipairs({ -6.35, -16.2, 6.35, 16.2 }) do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(px, 5.3, -13.4), Size = Vector3.new(0.3, 0.3, 0.6),
			Color = Color3.fromRGB(50, 44, 36), Material = "Metal", Name = "LampBracket", CanCollide = false,
		})
		Props.Lantern(g, hallOrigin + Vector3.new(px, 5.1, -13.75), Color3.fromRGB(255, 205, 140), 18, 0.65)
	end

	-- ===================== Терраса-крыльцо =====================
	-- Передняя площадка + боковой крыльцо-улица вдоль восточной стены
	Props.Part(g, {
		Position = origin + Vector3.new(0, DECK - 0.2, -16.75), Size = Vector3.new(46, 0.4, 7.5),
		Color = P.WoodPlank, Material = "WoodPlanks", Name = "DeckFront",
	})
	Props.Part(g, {
		Position = origin + Vector3.new(22.5, DECK - 0.2, -4), Size = Vector3.new(5, 0.4, 18.5),
		Color = P.WoodPlank, Material = "WoodPlanks", Name = "DeckEast",
	})
	-- Сваи под террасой
	for px = -22, 22, 5.5 do
		Props.Part(g, {
			Position = origin + Vector3.new(px, DECK / 2, -19.9), Size = Vector3.new(0.45, DECK, 0.45),
			Color = P.WoodDark, Material = "Wood", Name = "DeckPile",
		})
	end
	for _, pz in ipairs({ -12, -6.7, -1.4, 3.9 }) do
		Props.Part(g, {
			Position = origin + Vector3.new(24.4, DECK / 2, pz), Size = Vector3.new(0.45, DECK, 0.45),
			Color = P.WoodDark, Material = "Wood", Name = "DeckPile",
		})
	end

	-- Перила: столбы + два горизонтальных rails по кромкам террасы
	local function railing(ax, az, bx, bz, gapA)
		-- gap — промежуток (проход/лестница) в координате вдоль линии
		local dx, dz = bx - ax, bz - az
		local len = math.sqrt(dx * dx + dz * dz)
		local steps = math.max(2, math.floor(len / 4))
		for i = 0, steps do
			local t = i / steps
			local px = ax + dx * t
			local pz = az + dz * t
			local inGap = gapA and (t > gapA[1] and t < gapA[2])
			if not inGap then
				Props.Part(g, {
					Position = origin + Vector3.new(px, DECK + 0.9, pz), Size = Vector3.new(0.22, 1.8, 0.22),
					Color = P.WoodDark, Material = "Wood", Name = "RailPost",
				})
			end
		end
		local function rail(y, thick)
			if gapA then
				-- два сегмента в обход пропуска
				local segs = { { 0, gapA[1] }, { gapA[2], 1 } }
				for _, seg in ipairs(segs) do
					local s, e = seg[1], seg[2]
					local mid = (s + e) / 2
					local segLen = (e - s) * len
					Props.Part(g, {
						CFrame = CFrame.new(origin + Vector3.new(ax + dx * mid, y, az + dz * mid))
							* CFrame.Angles(0, math.atan2(dx, dz) + math.rad(90), 0),
						Size = Vector3.new(segLen, thick, 0.16),
						Color = P.Wood, Material = "Wood", Name = "Rail", CanCollide = false,
					})
				end
			else
				Props.Part(g, {
					CFrame = CFrame.new(origin + Vector3.new((ax + bx) / 2, y, (az + bz) / 2))
						* CFrame.Angles(0, math.atan2(dx, dz) + math.rad(90), 0),
					Size = Vector3.new(len, thick, 0.16),
					Color = P.Wood, Material = "Wood", Name = "Rail", CanCollide = false,
				})
			end
		end
		rail(DECK + 1.7, 0.22)
		rail(DECK + 0.95, 0.14)
	end
	-- передняя кромка (пропуск под лестницу x 11..17.5 -> t по оси X)
	local frontLen = 45
	railing(-22.5, -20.3, 22.5, -20.3, { (11 + 22.5) / frontLen, (17.5 + 22.5) / frontLen })
	-- западный отворот
	railing(-22.8, -20.3, -22.8, -13.2)
	-- восточная кромка бокового крыльца + задний отворот
	railing(24.8, -13.2, 24.8, 5.2)
	railing(20.2, 5.2, 24.8, 5.2)

	-- Лестница на террасу (широкая, справа от центра, с боковыми перилами)
	local stairX = 14
	for i = 1, 4 do
		Props.Part(g, {
			Position = origin + Vector3.new(stairX, DECK - i * 0.6 - 0.15, -20.5 - (i - 1) * 1.1),
			Size = Vector3.new(6, 0.3, 1.1),
			Color = P.Wood, Material = "WoodPlanks", Name = "StairStep",
		})
	end
	for _, sign in ipairs({ -1, 1 }) do
		local sx = stairX + sign * 3.1
		-- косая боковина
		Props.Part(g, {
			CFrame = CFrame.new(origin + Vector3.new(sx, DECK / 2 + 0.1, -22.2))
				* CFrame.Angles(math.rad(-29), 0, 0),
			Size = Vector3.new(0.25, 0.6, 5.4),
			Color = P.WoodDark, Material = "Wood", Name = "StairStringer",
		})
		-- столбик + поручень у лестницы
		Props.Part(g, {
			Position = origin + Vector3.new(sx, DECK + 0.55, -20.4), Size = Vector3.new(0.22, 1.5, 0.22),
			Color = P.WoodDark, Material = "Wood", Name = "RailPost",
		})
		Props.Part(g, {
			Position = origin + Vector3.new(sx, 1.35, -24.2), Size = Vector3.new(0.22, 1.5, 0.22),
			Color = P.WoodDark, Material = "Wood", Name = "RailPost",
		})
		Props.Part(g, {
			CFrame = CFrame.new(origin + Vector3.new(sx, DECK / 2 + 1.15, -22.3))
				* CFrame.Angles(math.rad(-17), 0, 0),
			Size = Vector3.new(0.18, 0.18, 4.6),
			Color = P.Wood, Material = "Wood", Name = "StairRail", CanCollide = false,
		})
	end

	-- Реквизит на террасе: стол с мелочью слева, ящики справа
	Props.Table(g, origin + Vector3.new(-14, DECK, -17), 4.5, 1.7, 1.05)
	Props.Crate(g, origin + Vector3.new(-15.3, DECK + 1.05, -17), Vector3.new(0.9, 0.9, 0.9))
	Props.Crate(g, origin + Vector3.new(-13.9, DECK + 1.05, -16.8), Vector3.new(0.7, 0.7, 0.7))
	Props.Crate(g, origin + Vector3.new(17.6, DECK, -16.4), Vector3.new(2.2, 2.2, 2.2))
	Props.Crate(g, origin + Vector3.new(19.4, DECK + 2.2, -16.6), Vector3.new(1.4, 1.4, 1.4))
	Props.Lantern(g, origin + Vector3.new(-14, DECK + 1.6, -17), Color3.fromRGB(255, 205, 140), 14, 0.6)

	Props.SignPost(g, origin + Vector3.new(26, 0, -24), "СТАНЦИЯ У ВЪЕЗДА\n«ЧЁРНЫЙ БОР»", math.rad(-30))

	-- Продавец классов: прилавок + фигура смотрителя (промпт вешает LobbyService)
	local vendorPos = hallOrigin + Vector3.new(-16, 0, 4)
	result.vendorPos = vendorPos
	Props.Part(g, {
		Position = vendorPos + Vector3.new(0, 0.6, 0), Size = Vector3.new(3.2, 1.2, 1.4),
		Color = P.WoodDark, Material = "WoodPlanks", Name = "VendorCounter",
	})
	Props.Part(g, {
		Position = vendorPos + Vector3.new(0, 2.2, -0.2), Size = Vector3.new(1.6, 2.2, 0.9),
		Color = Color3.fromRGB(74, 82, 64), Material = "Fabric", Name = "VendorTorso",
	})
	Props.Part(g, {
		Position = vendorPos + Vector3.new(0, 3.7, -0.2), Size = Vector3.new(1.1, 1.1, 1.1),
		Color = Color3.fromRGB(196, 156, 124), Material = "SmoothPlastic", Name = "VendorHead",
	})
	Props.Part(g, {
		Position = vendorPos + Vector3.new(0, 4.35, -0.2), Size = Vector3.new(1.5, 0.25, 1.5),
		Color = P.WoodDark, Material = "Wood", Name = "VendorHat",
	})
	Props.Lantern(g, vendorPos + Vector3.new(1.5, 2.6, 0.5), Color3.fromRGB(255, 205, 140), 14, 0.6)

	-- ===================== Крыша =====================
	Props.GableRoof(g, hallOrigin + Vector3.new(0, 9, 0), 44, 30, 4.6, P.Roof)
	-- конёк
	Props.Part(g, {
		Position = hallOrigin + Vector3.new(0, 13.55, 0), Size = Vector3.new(44.6, 0.4, 1),
		Color = P.WoodDark, Material = "Wood", Name = "RidgeCap", CanCollide = false,
	})

	-- ===================== Окна (стекло вынесено на плоскость стены) =====================
	-- северная стена — вид на лес
	for i = -2, 2 do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(i * 7, 4.8, 13.3), Size = Vector3.new(5.4, 3, 0.2),
			Color = P.WoodDark, Material = "Wood", Name = "WindowFrame", CanCollide = false,
		})
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(i * 7, 4.8, 13.45), Size = Vector3.new(4.8, 2.4, 0.15),
			Color = P.Glass, Material = "Glass", Transparency = 0.4, Name = "LobbyWindow",
			CanCollide = false,
		})
	end
	-- фронтоны восток/запад
	for _, sign in ipairs({ -1, 1 }) do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 20.3, 5, 0), Size = Vector3.new(0.2, 2.6, 4.4),
			Color = P.WoodDark, Material = "Wood", Name = "WindowFrame", CanCollide = false,
		})
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(sign * 20.45, 5, 0), Size = Vector3.new(0.15, 2, 3.8),
			Color = P.Glass, Material = "Glass", Transparency = 0.4, Name = "LobbyWindow",
			CanCollide = false,
		})
	end

	-- ===================== Интерьер =====================
	-- Два тёплых света
	Props.Lantern(g, hallOrigin + Vector3.new(-10, 6.6, 0), Color3.fromRGB(255, 210, 150), 30, 0.55)
	Props.Lantern(g, hallOrigin + Vector3.new(10, 6.6, 0), Color3.fromRGB(255, 210, 150), 30, 0.55)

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
			Position = Vector3.new(photoWallX, DECK + 4.4, pz), Size = Vector3.new(0.2, 2.6, 2),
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
		Position = hallOrigin + Vector3.new(19.6, DECK + 4.6, 0), Size = Vector3.new(0.3, 5, 9),
		Color = Color3.fromRGB(150, 120, 84), Material = "Fabric", Name = "EvidenceBoard",
		CanCollide = false,
	})
	for i = 1, 7 do
		Props.Part(g, {
			Position = hallOrigin + Vector3.new(19.4, DECK + 3.4 + (i % 3) * 1.1, -3.2 + (i % 4) * 2.1),
			Size = Vector3.new(0.1, 0.9, 0.7),
			Color = if i % 2 == 0 then P.Paper else Color3.fromRGB(170, 90, 80),
			Name = "Note", CanCollide = false,
		})
	end
	Props.SurfaceLabel(board, "ДОСКА УЛИК", { Face = Enum.NormalId.Left, PixelsPerStud = 18 })

	-- Стойки выбора классов (южная стена, в ряд, впритык к входу не вплотную)
	local standY = DECK
	local startX = -16
	for idx, class in ipairs(Classes.List) do
		local px = startX + (idx - 1) * 6.4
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
		result.standPositions[class.id] = Vector3.new(px, DECK + 1.4, pz - 2)
	end

	-- Место сбора команды: круг из брёвен у очага (без огня — просто камни)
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

	-- ===================== Лес вокруг и огни вдали =====================
	local rng = Random.new(4242)
	for i = 1, 46 do
		local a = rng:NextNumber() * math.pi * 2
		local r = 60 + rng:NextNumber() * 50
		local pos = origin + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		if math.abs(pos.X - origin.X) > 28 or math.abs(pos.Z - origin.Z) > 28 then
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

	-- SpawnLocation лобби (внутри зала, над новым полом)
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

	result.model = g
	result.spawn = spawn
	return result
end

return Lobby
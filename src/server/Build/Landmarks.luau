--[[
	Landmarks.luau
	Сборка всех ориентиров карты из примитивов:
	въезд, лагерь, станция смотрителей, пожарная вышка, лесопилка,
	болото с ретранслятором, старая деревня, бункер, скрытые ворота.

	Контракт: функция BuildAll(parent, rng) возвращает world-таблицу:
		world.spots      — [key] = { pos = Vector3 } — кандидаты для лута/улик/смотрителя
		world.interact   — именованные интерактивные точки (генератор, панель, машина...)
		world.updatables — { fn(dt, elapsed) } — лёгкая покадровая анимация (огонь, сирена...)
		world.windows    — [houseKey] = BasePart — окна для событий «свет в пустом доме»
]]

local Props = require(script.Parent.Props)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))

local Landmarks = {}

local P = Props.Palette

local function spot(world, key, pos)
	world.spots[key] = { pos = pos }
end

-- ===================== Въезд =====================
local function buildEntrance(parent, rng, world)
	local g = Props.Group("Entrance", parent)
	local base = World.Landmarks.entrance.pos

	-- Будка охраны
	local booth = Props.Group("GuardBooth", g)
	booth.PrimaryPart = nil
	local boothPos = base + Vector3.new(-9, 0, -2)
	Props.Floor(booth, boothPos, Vector3.new(6, 0, 6), P.WoodDark, "WoodPlanks")
	Props.Walls(booth, { origin = boothPos + Vector3.new(0, 2, 0), size = Vector3.new(6, 4, 6), doorSide = "S" }, P.Wood, "WoodPlanks")
	Props.GableRoof(booth, boothPos + Vector3.new(0, 4, 0), 6.6, 6.6, 1.6)
	-- окно будки (север) — для событий
	local boothWindow = Props.Part(booth, {
		Position = boothPos + Vector3.new(0, 2.4, 3.05), Size = Vector3.new(2.4, 1.4, 0.15),
		Color = P.Glass, Material = "Glass", Transparency = 0.5, Name = "BoothWindow", CanCollide = false,
	})
	world.windows = world.windows or {}
	world.windows.booth = boothWindow
	-- стойка внутри (точка лута)
	Props.Table(booth, boothPos + Vector3.new(0, 0, 1.6), 4, 1.2, 1.1)
	spot(world, "entrance.booth", boothPos + Vector3.new(0, 0, 1.6))
	Props.Lantern(booth, boothPos + Vector3.new(2.2, 3.2, -2.2), Color3.fromRGB(255, 205, 140), 16, 0.6)

	-- Шлагбаум
	local barrierPos = base + Vector3.new(2, 0, 4)
	Props.Part(g, { Position = barrierPos + Vector3.new(0, 1, 0), Size = Vector3.new(0.6, 2, 0.6), Color = P.MetalDark, Name = "BarrierPost" })
	Props.Part(g, {
		CFrame = CFrame.new(barrierPos + Vector3.new(4.5, 1.8, 0)) * CFrame.Angles(0, 0, math.rad(-8)),
		Size = Vector3.new(10, 0.35, 0.35), Color = Color3.fromRGB(190, 70, 60), Name = "BarrierArm",
	})

	-- Табличка въезда
	Props.SignPost(g, base + Vector3.new(9, 0, 2), "НАЦПАРК «ЧЁРНЫЙ БОР»\nВъезд закрыт", 0)

	-- Патрульная машина = машина эвакуации
	local carModel = Props.Group("EvacCar", g)
	local carPos = World.CarPos
	local carYaw = math.rad(15)
	local bodyCF = CFrame.new(carPos + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, carYaw, 0)
	Props.Part(carModel, {
		CFrame = bodyCF, Size = Vector3.new(2.9, 1.3, 6.2),
		Color = Color3.fromRGB(70, 84, 96), Material = "Metal", Name = "CarBody",
	})
	Props.Part(carModel, {
		CFrame = bodyCF * CFrame.new(0, 1.15, -0.6), Size = Vector3.new(2.6, 1.1, 3),
		Color = Color3.fromRGB(58, 68, 78), Material = "Metal", Name = "CarCabin",
	})
	-- колёса
	for _, ox in ipairs({ -1.5, 1.5 }) do
		for _, oz in ipairs({ -2, 2 }) do
			Props.Part(carModel, {
				CFrame = bodyCF * CFrame.new(ox, -0.75, oz) * CFrame.Angles(0, 0, math.rad(90)),
				Size = Vector3.new(1.1, 0.5, 1.1), Color = Color3.fromRGB(28, 28, 30), Name = "Wheel",
				CanCollide = false,
			})
		end
	end
	-- фары (включаются в финале — см. EndingService)
	local headl = Props.Part(carModel, {
		CFrame = bodyCF * CFrame.new(0, 0.25, 3.12), Size = Vector3.new(2.2, 0.4, 0.15),
		Color = Color3.fromRGB(90, 88, 80), Material = "Plastic", Name = "Headlights", CanCollide = false,
	})
	-- мигалка (тёплая, не майами)
	local beacon = Props.Part(carModel, {
		CFrame = bodyCF * CFrame.new(0, 1.85, -0.6), Size = Vector3.new(1.2, 0.3, 0.5),
		Color = Color3.fromRGB(120, 60, 50), Material = "Neon", Name = "Beacon", CanCollide = false,
	})
	carModel.PrimaryPart = carModel:FindFirstChild("CarBody")

	world.interact.car = {
		pos = carPos + Vector3.new(0, 1.6, 0),
		seat = carModel:FindFirstChild("CarCabin"),
		model = carModel,
		headlights = headl,
		beacon = beacon,
	}

	-- Дорога от въезда к лагерю и дальше (основной тракт)
	Props.Path(g, {
		Vector3.new(0, 0, -300),
		Vector3.new(0, 0, -262),
		Vector3.new(-10, 0, -230),
		Vector3.new(-85, 0, -185),
		Vector3.new(-25, 0, -140),
		Vector3.new(55, 0, -70),
	}, 7, P.Road, "Slate")
	-- ответвление на вышку
	Props.Path(g, {
		Vector3.new(55, 0, -70),
		Vector3.new(32, 0, -5),
		Vector3.new(10, 0, 75),
	}, 5, P.Road, "Slate")
	-- дорога в деревню
	Props.Path(g, {
		Vector3.new(10, 0, 75),
		Vector3.new(55, 0, 145),
		Vector3.new(120, 0, 210),
	}, 4.5, P.Road, "Slate")

	Props.SignPost(g, Vector3.new(-20, 0, -140), "СТАРЫЙ ТРАКТ\nСТАНЦИЯ СМОТРИТЕЛЕЙ — 300 м", 0)
end

-- ===================== Лагерь экспедиции =====================
local function buildCamp(parent, rng, world)
	local g = Props.Group("Camp", parent)
	local base = World.Landmarks.camp.pos

	local function tent(name, pos, yaw)
		local t = Props.Group(name, g)
		local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		for _, sign in ipairs({ -1, 1 }) do
			Props.Part(t, {
				CFrame = cf * CFrame.new(sign * 1.5, 1.5, 0) * CFrame.Angles(0, 0, sign * math.rad(38)),
				Size = Vector3.new(3.6, 0.25, 5), Color = P.Canvas, Material = "Fabric", Name = "TentFlap",
			})
		end
		Props.Part(t, {
			CFrame = cf * CFrame.new(0, 1.2, -2.4), Size = Vector3.new(4.4, 2.6, 0.2),
			Color = P.Canvas, Material = "Fabric", Name = "TentBack",
		})
		return t
	end

	tent("Tent1", base + Vector3.new(-10, 0, -7), math.rad(20))
	spot(world, "camp.tent1", base + Vector3.new(-10, 0, -7))
	tent("Tent2", base + Vector3.new(7, 0, -10), math.rad(-35))
	spot(world, "camp.tent2", base + Vector3.new(7, 0, -10))
	tent("Tent3", base + Vector3.new(-4, 0, 10), math.rad(140))

	-- Костёр (затухающий): камни, дрова, огонь + тёплый свет
	local firePos = base + Vector3.new(0, 0, 0)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		Props.Part(g, {
			Position = firePos + Vector3.new(math.cos(a) * 1.6, 0.25, math.sin(a) * 1.6),
			Size = Vector3.new(0.8, 0.5, 0.8), Color = P.Stone, Material = "Slate", Name = "FireStone",
			CanCollide = false,
		})
	end
	for i = 0, 3 do
		Props.Part(g, {
			CFrame = CFrame.new(firePos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(math.rad(70), i * 1.6, 0),
			Size = Vector3.new(0.3, 0.3, 2.2), Color = P.WoodDark, Name = "Log", CanCollide = false,
		})
	end
	local flame = Props.Part(g, {
		Position = firePos + Vector3.new(0, 0.7, 0), Size = Vector3.new(0.9, 1.2, 0.9),
		Color = Color3.fromRGB(255, 150, 60), Material = "Neon", Name = "Flame",
		CanCollide = false, CanQuery = false, CastShadow = false,
	})
	local fireLight = Instance.new("PointLight")
	fireLight.Color = Color3.fromRGB(255, 160, 80)
	fireLight.Range = 24
	fireLight.Brightness = 1.1
	fireLight.Shadows = false
	fireLight.Parent = flame
	-- мерцание огня
	table.insert(world.updatables, function(_dt, elapsed)
		local flicker = 0.85 + 0.3 * math.sin(elapsed * 9.3) + 0.15 * math.sin(elapsed * 23.7)
		fireLight.Brightness = math.max(0.35, flicker)
		flame.Size = Vector3.new(0.9, 1.0 + 0.35 * flicker, 0.9)
	end)

	-- Ящик снабжения (точка лута)
	Props.Crate(g, base + Vector3.new(13, 0, 4), Vector3.new(3, 2.6, 2.4))
	spot(world, "camp.crate", base + Vector3.new(13, 0, 4))

	-- Стол и брёвна
	Props.Table(g, base + Vector3.new(4, 0, 6), 4, 1.6, 1.1)
	for _, off in ipairs({ Vector3.new(-3, 0, 9), Vector3.new(8, 0, 2) }) do
		Props.Part(g, {
			CFrame = CFrame.new(base + off + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0.4, math.rad(90)),
			Size = Vector3.new(1, 1, 4), Color = P.Bark, Name = "LogSeat",
		})
	end

	Props.SignPost(g, base + Vector3.new(-2, 0, -14), "ЛАГЕРЬ ЭКСПЕДИЦИИ", 0)

	-- Точка события «новый след рядом с палаткой»
	world.interact.campTracks = { pos = base + Vector3.new(-10, 0, -12) }
end

-- ===================== Станция смотрителей =====================
local function buildStation(parent, rng, world)
	local g = Props.Group("Station", parent)
	local base = World.Landmarks.station.pos

	-- Главный дом 26x18
	local houseOrigin = base + Vector3.new(0, 0, 0)
	Props.Floor(g, houseOrigin, Vector3.new(26, 0, 18), P.WoodDark, "WoodPlanks")
	Props.Walls(g, {
		origin = houseOrigin + Vector3.new(0, 4, 0), size = Vector3.new(26, 8, 18),
		doorSide = "S", doorWidth = 5,
	}, P.Wood, "WoodPlanks")
	Props.GableRoof(g, houseOrigin + Vector3.new(0, 8, 0), 27, 19, 3.4)

	-- Внутренние перегородки: кухня (запад) | холл | архив (восток), с дверными проёмами
	for _, px in ipairs({ -5, 6 }) do
		Props.Part(g, {
			Position = houseOrigin + Vector3.new(px, 4, -5.4), Size = Vector3.new(0.4, 8, 7.2),
			Color = P.WoodDark, Material = "Wood", Name = "Partition",
		})
		Props.Part(g, {
			Position = houseOrigin + Vector3.new(px, 4, 5.4), Size = Vector3.new(0.4, 8, 7.2),
			Color = P.WoodDark, Material = "Wood", Name = "Partition",
		})
	end

	-- Кухня: стол, плита, шкафчик (точка лута)
	Props.Table(g, houseOrigin + Vector3.new(-10, 0, -3), 4, 2, 1.1)
	Props.Part(g, {
		Position = houseOrigin + Vector3.new(-11, 0.9, 4), Size = Vector3.new(2.4, 1.8, 1.6),
		Color = P.MetalDark, Material = "Metal", Name = "Stove",
	})
	Props.Cabinet(g, houseOrigin + Vector3.new(-8.5, 0, 7.6), 2.6, 2.2, 1)
	spot(world, "station.kitchen", houseOrigin + Vector3.new(-8.5, 0, 7.6))

	-- Архив: стеллажи (точка лута)
	Props.Shelf(g, houseOrigin + Vector3.new(10, 0, 4), 6, 1.2, 3.4)
	Props.Shelf(g, houseOrigin + Vector3.new(10, 0, -2), 6, 1.2, 3.4)
	spot(world, "station.archive", houseOrigin + Vector3.new(10, 0, 4))

	-- Кабинет: стол (дневник), тумбочка
	Props.Table(g, houseOrigin + Vector3.new(0.5, 0, 5), 4.4, 2.2, 1.15)
	spot(world, "station.desk", houseOrigin + Vector3.new(0.5, 0, 5))
	Props.Cabinet(g, houseOrigin + Vector3.new(3.4, 0, 7.4), 1.4, 1.8, 1.2)
	spot(world, "station.nightstand", houseOrigin + Vector3.new(3.4, 0, 7.4))

	-- Карта-стол в холле (интерактив: подсказки маршрута; событие «исчезла отметка»)
	local mapTable = Props.Table(g, houseOrigin + Vector3.new(0, 0, -3), 6, 4, 1.2)
	local mapTop = mapTable:FindFirstChild("Top")
	if mapTop then
		local gui = Props.SurfaceLabel(mapTop, "КАРТА ПАРКА\n\nВъезд — юг\nЛагерь — юго-запад\nВышка — север\nЛесопилка — восток\nБолото — запад", {
			Face = Enum.NormalId.Top,
			PixelsPerStud = 18,
			Color = Color3.fromRGB(210, 200, 170),
		})
		world.interact.stationMap = { pos = houseOrigin + Vector3.new(0, 1.4, -3), part = mapTop, gui = gui }
	end

	-- Окна дома (север) — для события «свет в пустом доме»
	local stationWindow = Props.Part(g, {
		Position = houseOrigin + Vector3.new(0, 4.6, -9.05), Size = Vector3.new(3.2, 1.8, 0.15),
		Color = P.Glass, Material = "Glass", Transparency = 0.45, Name = "StationWindow", CanCollide = false,
	})
	world.windows.station = stationWindow

	-- Пристройка генератора (восток)
	local genOrigin = base + Vector3.new(19, 0, -6)
	Props.Floor(g, genOrigin, Vector3.new(9, 0, 7), P.Concrete, "Concrete")
	Props.Walls(g, {
		origin = genOrigin + Vector3.new(0, 2.6, 0), size = Vector3.new(9, 5.2, 7), doorSide = "W", doorWidth = 3.4,
	}, P.Concrete, "Concrete")
	Props.GableRoof(g, genOrigin + Vector3.new(0, 5.2, 0), 9.6, 7.6, 1.8, P.MetalDark)
	local generator = Props.Part(g, {
		Position = genOrigin + Vector3.new(0, 1, 0), Size = Vector3.new(3, 2, 1.8),
		Color = P.Metal, Material = "CorrodedMetal", Name = "Generator",
	})
	world.interact.generator = { pos = genOrigin + Vector3.new(0, 1.2, 1.6), part = generator }
	-- лампа генераторной (зажигается при powerOn)
	local genLight = Instance.new("PointLight")
	genLight.Color = Color3.fromRGB(255, 240, 200)
	genLight.Range = 14
	genLight.Brightness = 0
	genLight.Shadows = false
	genLight.Parent = generator
	world.interact.generatorLight = genLight

	-- Фонари на крыльце
	Props.Lantern(g, houseOrigin + Vector3.new(-3, 3.6, -9.6), Color3.fromRGB(255, 205, 140), 18, 0.65)
	Props.Lantern(g, houseOrigin + Vector3.new(3, 3.6, -9.6), Color3.fromRGB(255, 205, 140), 18, 0.65)

	-- Механизм станции для концовки «Один остаётся» (в генераторной, у стены)
	world.interact.mechanism = { pos = genOrigin + Vector3.new(-3, 1.2, -2) }
	local mechPart = Props.Part(g, {
		Position = genOrigin + Vector3.new(-3, 1.2, -2.4), Size = Vector3.new(1.4, 2.2, 0.6),
		Color = P.MetalDark, Material = "Metal", Name = "StationMechanism",
	})
	world.interact.mechanism.part = mechPart

	Props.SignPost(g, houseOrigin + Vector3.new(-6, 0, -12), "СТАНЦИЯ СМОТРИТЕЛЕЙ", 0)
end

-- ===================== Пожарная вышка (главная) =====================
local function buildTowerMain(parent, rng, world)
	local g = Props.Group("TowerMain", parent)
	local base = World.Landmarks.towerMain.pos
	local H = 26

	-- Опоры
	for _, ox in ipairs({ -3, 3 }) do
		for _, oz in ipairs({ -3, 3 }) do
			Props.Part(g, {
				Position = base + Vector3.new(ox, H / 2, oz), Size = Vector3.new(0.9, H, 0.9),
				Color = P.WoodDark, Material = "Wood", Name = "Leg",
			})
		end
	end
	-- Распорки
	for i = 1, 3 do
		local y = i * 6
		Props.Part(g, {
			CFrame = CFrame.new(base + Vector3.new(0, y, 3)) * CFrame.Angles(0, 0, math.rad(35)),
			Size = Vector3.new(0.4, 8.5, 0.4), Color = P.Wood, Name = "Brace", CanCollide = false,
		})
		Props.Part(g, {
			CFrame = CFrame.new(base + Vector3.new(0, y, -3)) * CFrame.Angles(0, 0, math.rad(-35)),
			Size = Vector3.new(0.4, 8.5, 0.4), Color = P.Wood, Name = "Brace", CanCollide = false,
		})
	end

	-- Платформа
	local platY = H - 1.5
	Props.Part(g, {
		Position = base + Vector3.new(0, platY, 0), Size = Vector3.new(10, 0.6, 10),
		Color = P.WoodPlank, Material = "WoodPlanks", Name = "Platform",
	})
	-- Перила (с проходом к лестнице с юга)
	local railH = 1.4
	for _, cfg in ipairs({
		{ off = Vector3.new(0, 0, 5), size = Vector3.new(10, railH, 0.3) },
		{ off = Vector3.new(5, 0, 0), size = Vector3.new(0.3, railH, 10) },
		{ off = Vector3.new(-5, 0, 0), size = Vector3.new(0.3, railH, 10) },
		{ off = Vector3.new(-3.2, 0, -5), size = Vector3.new(3.6, railH, 0.3) },
		{ off = Vector3.new(3.2, 0, -5), size = Vector3.new(3.6, railH, 0.3) },
	}) do
		Props.Part(g, {
			Position = base + cfg.off + Vector3.new(0, platY + railH / 2, 0), Size = cfg.size,
			Color = P.Wood, Name = "Railing", CanCollide = false,
		})
	end
	-- Крышка вышки
	for _, ox in ipairs({ -4, 4 }) do
		for _, oz in ipairs({ -4, 4 }) do
			Props.Part(g, {
				Position = base + Vector3.new(ox, platY + 2, oz), Size = Vector3.new(0.4, 4, 0.4),
				Color = P.WoodDark, Name = "RoofPost", CanCollide = false,
			})
		end
	end
	Props.GableRoof(g, base + Vector3.new(0, platY + 3.6, 0), 11, 11, 2.2, P.Roof)

	-- Лестница: прямой марш от земли к платформе (южная сторона)
	local steps = 16
	for i = 1, steps do
		Props.Part(g, {
			Position = base + Vector3.new(0, (i / steps) * platY, -5.4 - (steps - i) * 0.75),
			Size = Vector3.new(2.6, 0.3, 1.1), Color = P.Wood, Material = "WoodPlanks", Name = "Step",
		})
	end

	-- Техщиток у основания (установка детали)
	local installBox = Props.Part(g, {
		Position = base + Vector3.new(4.4, 1.2, 4.4), Size = Vector3.new(1.6, 2.2, 0.8),
		Color = P.MetalDark, Material = "CorrodedMetal", Name = "TowerInstallBox",
	})
	-- Панель на платформе (питание + настройка)
	local panel = Props.Part(g, {
		Position = base + Vector3.new(-4.2, platY + 1.2, 0), Size = Vector3.new(0.5, 1.6, 2.2),
		Color = P.Metal, Material = "Metal", Name = "TowerPanel",
	})
	-- Огонёк-маяк (зелёный когда online)
	local beaconPart = Props.Part(g, {
		Position = base + Vector3.new(0, platY + 5.4, 0), Size = Vector3.new(0.5, 0.5, 0.5),
		Color = Color3.fromRGB(60, 60, 60), Material = "Neon", Name = "TowerBeacon",
		CanCollide = false, CanQuery = false,
	})

	-- Сарай у основания (точка лута)
	local shedPos = base + Vector3.new(9, 0, -6)
	Props.Floor(g, shedPos, Vector3.new(5, 0, 4), P.WoodDark, "WoodPlanks")
	Props.Walls(g, { origin = shedPos + Vector3.new(0, 1.6, 0), size = Vector3.new(5, 3.2, 4), doorSide = "S" }, P.Wood, "WoodPlanks")
	Props.GableRoof(g, shedPos + Vector3.new(0, 3.2, 0), 5.4, 4.4, 1.2)
	spot(world, "tower.baseShed", shedPos + Vector3.new(0, 0, 0))

	world.interact.towerMain = {
		install = { pos = base + Vector3.new(4.4, 1.4, 3.6), part = installBox },
		panel = { pos = base + Vector3.new(-3.6, platY + 1.2, 0), part = panel },
		beacon = beaconPart,
		platformPos = base + Vector3.new(0, platY + 0.5, 0),
	}
end

-- ===================== Лесопилка =====================
local function buildSawmill(parent, rng, world)
	local g = Props.Group("Sawmill", parent)
	local base = World.Landmarks.sawmill.pos

	-- Главный цех (открытый фронт)
	local shopOrigin = base + Vector3.new(0, 0, 6)
	Props.Floor(g, shopOrigin, Vector3.new(22, 0, 14), P.Concrete, "Concrete")
	Props.Walls(g, {
		origin = shopOrigin + Vector3.new(0, 3.5, 0), size = Vector3.new(22, 7, 14), doorSide = "S", doorWidth = 8, doorHeight = 5,
	}, P.WoodDark, "Wood")
	Props.GableRoof(g, shopOrigin + Vector3.new(0, 7, 0), 23, 15, 2.8, P.MetalDark)

	-- Станок с пильным диском (вращение через updatables)
	Props.Part(g, {
		Position = shopOrigin + Vector3.new(-4, 0.8, 0), Size = Vector3.new(6, 1.6, 2),
		Color = P.MetalDark, Material = "Metal", Name = "SawTable",
	})
	local blade = Props.Part(g, {
		CFrame = CFrame.new(shopOrigin + Vector3.new(-4, 1.8, 0)) * CFrame.Angles(math.rad(90), 0, 0),
		Size = Vector3.new(2.4, 0.15, 2.4), Color = Color3.fromRGB(160, 164, 168), Material = "Metal",
		Name = "SawBlade", CanCollide = false,
	})
	table.insert(world.updatables, function(_dt)
		blade.CFrame = blade.CFrame * CFrame.Angles(0, 0, 0.35)
	end)

	-- Склад угля/досок (точка лута)
	local warehousePos = base + Vector3.new(14, 0, -6)
	Props.Floor(g, warehousePos, Vector3.new(10, 0, 8), P.WoodDark, "WoodPlanks")
	Props.Walls(g, { origin = warehousePos + Vector3.new(0, 2.6, 0), size = Vector3.new(10, 5.2, 8), doorSide = "W" }, P.Wood, "WoodPlanks")
	Props.GableRoof(g, warehousePos + Vector3.new(0, 5.2, 0), 10.6, 8.6, 2, P.Roof)
	spot(world, "sawmill.warehouse", warehousePos + Vector3.new(0, 0, 0))

	-- Техническая будка (точка лута)
	local toolshedPos = base + Vector3.new(-12, 0, -8)
	Props.Floor(g, toolshedPos, Vector3.new(6, 0, 5), P.WoodDark, "WoodPlanks")
	Props.Walls(g, { origin = toolshedPos + Vector3.new(0, 2.2, 0), size = Vector3.new(6, 4.4, 5), doorSide = "E" }, P.Wood, "WoodPlanks")
	Props.GableRoof(g, toolshedPos + Vector3.new(0, 4.4, 0), 6.4, 5.4, 1.4)
	spot(world, "sawmill.toolshed", toolshedPos + Vector3.new(0, 0, 0))

	-- Стога брёвен
	for si = 0, 2 do
		for li = 0, 3 - si do
			Props.Part(g, {
				CFrame = CFrame.new(base + Vector3.new(-6 + li * 1.1 + si * 0.55, 0.55 + si * 1.0, 16)) * CFrame.Angles(math.rad(90), 0, 0),
				Size = Vector3.new(1, 1, 7), Color = P.Bark, Name = "LogPile", CanCollide = false,
			})
		end
	end

	-- Вышка лесопилки: мачта + Cabin с панелью + сирена
	local mastPos = base + Vector3.new(2, 0, -14)
	for _, ox in ipairs({ -1.6, 1.6 }) do
		for _, oz in ipairs({ -1.6, 1.6 }) do
			Props.Part(g, {
				Position = mastPos + Vector3.new(ox, 7, oz), Size = Vector3.new(0.5, 14, 0.5),
				Color = P.MetalDark, Material = "Metal", Name = "MastLeg",
			})
		end
	end
	Props.Part(g, {
		Position = mastPos + Vector3.new(0, 14.2, 0), Size = Vector3.new(5, 0.4, 5),
		Color = P.Metal, Material = "Metal", Name = "MastTop",
	})
	local siren = Props.Part(g, {
		Position = mastPos + Vector3.new(0, 15, 0), Size = Vector3.new(0.9, 1.2, 0.9),
		Color = Color3.fromRGB(150, 60, 50), Material = "Neon", Name = "Siren",
		CanCollide = false, CanQuery = false,
	})
	-- cabin с панелью
	local cabinPos = mastPos + Vector3.new(6, 0, 0)
	Props.Floor(g, cabinPos, Vector3.new(5, 0, 4), P.WoodDark, "WoodPlanks")
	Props.Walls(g, { origin = cabinPos + Vector3.new(0, 1.8, 0), size = Vector3.new(5, 3.6, 4), doorSide = "W" }, P.Wood, "WoodPlanks")
	local sawPanel = Props.Part(g, {
		Position = cabinPos + Vector3.new(1.8, 1.4, 0), Size = Vector3.new(0.5, 1.4, 1.8),
		Color = P.Metal, Material = "Metal", Name = "SawPanel",
	})
	local sawInstall = Props.Part(g, {
		Position = cabinPos + Vector3.new(-1.6, 1, 1.4), Size = Vector3.new(1.2, 1.8, 0.6),
		Color = P.MetalDark, Material = "CorrodedMetal", Name = "SawInstallBox",
	})

	world.interact.towerSawmill = {
		install = { pos = cabinPos + Vector3.new(-1.6, 1.2, 0.8), part = sawInstall },
		panel = { pos = cabinPos + Vector3.new(1.2, 1.4, 0), part = sawPanel },
		siren = siren,
		mastPos = mastPos,
	}

	-- Дорога к лесопилке
	Props.Path(g, {
		World.Landmarks.station.pos,
		Vector3.new(130, 0, -48),
		base + Vector3.new(-14, 0, -4),
	}, 5, P.Dirt, "Slate")

	Props.SignPost(g, base + Vector3.new(-16, 0, 2), "ЛЕСОПИЛКА «БОР-1»", 0)
end

-- ===================== Болото + ретранслятор =====================
local function buildSwamp(parent, rng, world)
	local g = Props.Group("Swamp", parent)
	local base = World.Landmarks.swamp.pos

	-- Грязевая площадка и лужи (Terraint не трогаем здесь — см. MapService;
	-- добавляем настилы из материалов)
	Props.Part(g, {
		Position = base + Vector3.new(0, 0.02, 10), Size = Vector3.new(120, 0.1, 150),
		Color = P.Mud, Material = "Mud", Name = "MudFlat", CanCollide = false, CastShadow = false,
	})
	for i = 1, 5 do
		local px = base.X + rng:NextNumber(-45, 45)
		local pz = base.Z + rng:NextNumber(-50, 60)
		Props.Part(g, {
			Position = Vector3.new(px, 0.08, pz), Size = Vector3.new(rng:NextNumber(8, 18), 0.1, rng:NextNumber(8, 16)),
			Color = P.Water, Material = "Glass", Name = "Pool",
			CanCollide = false, CastShadow = false, Transparency = 0.35,
		})
	end
	-- Туман
	for i = 1, 4 do
		Props.MistPatch(g, base + Vector3.new(rng:NextNumber(-40, 40), 0, rng:NextNumber(-40, 60)), Vector3.new(50, 5, 50))
	end
	-- Сухие деревья
	for i = 1, 10 do
		local px = base.X + rng:NextNumber(-55, 55)
		local pz = base.Z + rng:NextNumber(-60, 70)
		Props.Tree(g, Vector3.new(px, 0, pz), rng, 0.75)
	end

	-- Мостки по маршруту болота
	Props.Boardwalk(g, {
		Vector3.new(-150, 0, -100),
		base + Vector3.new(0, 0, 0),
		Vector3.new(-205, 0, 60),
		Vector3.new(-200, 0, 92),
	}, 4)

	-- Хижина на сваях (точка лута)
	local shackPos = base + Vector3.new(6, 0, -4)
	Props.Part(g, {
		Position = shackPos + Vector3.new(0, 1.2, 0), Size = Vector3.new(6, 0.3, 5),
		Color = P.Wood, Material = "WoodPlanks", Name = "ShackFloor",
	})
	for _, ox in ipairs({ -2.6, 2.6 }) do
		for _, oz in ipairs({ -2, 2 }) do
			Props.Part(g, {
				Position = shackPos + Vector3.new(ox, 0.6, oz), Size = Vector3.new(0.4, 1.6, 0.4),
				Color = P.WoodDark, Name = "Stilt", CanCollide = false,
			})
		end
	end
	Props.Walls(g, {
		origin = shackPos + Vector3.new(0, 2.8, 0), size = Vector3.new(6, 3, 5), doorSide = "E",
	}, P.WoodDark, "Wood")
	Props.GableRoof(g, shackPos + Vector3.new(0, 4.3, 0), 6.6, 5.6, 1.4)
	-- пандус к хижине
	Props.Part(g, {
		CFrame = CFrame.new(shackPos + Vector3.new(5, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(-14)),
		Size = Vector3.new(4, 0.25, 2.4), Color = P.Wood, Name = "Ramp",
	})
	spot(world, "swamp.shack", shackPos + Vector3.new(0, 1.4, 0))

	-- Мачта ретранслятора
	local mastPos = base + Vector3.new(-6, 0, 16)
	for _, ox in ipairs({ -2, 2 }) do
		for _, oz in ipairs({ -2, 2 }) do
			Props.Part(g, {
				Position = mastPos + Vector3.new(ox, 10, oz), Size = Vector3.new(0.5, 20, 0.5),
				Color = P.MetalDark, Material = "Metal", Name = "RelayLeg",
			})
		end
	end
	for i = 1, 4 do
		Props.Part(g, {
			Position = mastPos + Vector3.new(0, i * 4.5, 0), Size = Vector3.new(5 - i * 0.6, 0.3, 5 - i * 0.6),
			Color = P.Metal, Material = "Metal", Name = "RelayRing", CanCollide = false,
		})
	end
	local relayBeacon = Props.Part(g, {
		Position = mastPos + Vector3.new(0, 20.6, 0), Size = Vector3.new(0.5, 0.5, 0.5),
		Color = Color3.fromRGB(120, 40, 40), Material = "Neon", Name = "RelayBeacon",
		CanCollide = false, CanQuery = false,
	})
	-- мигание маяка
	table.insert(world.updatables, function(_dt, elapsed)
		relayBeacon.Transparency = (math.sin(elapsed * 2.2) > 0.4) and 0.2 or 0.85
	end)

	-- Панель ретранслятора (у основания мачты, на ящике)
	local relayPanel = Props.Part(g, {
		Position = mastPos + Vector3.new(3.4, 1.1, 0), Size = Vector3.new(0.5, 1.4, 1.8),
		Color = P.Metal, Material = "Metal", Name = "RelayPanel",
	})
	local relayInstall = Props.Part(g, {
		Position = mastPos + Vector3.new(-3.4, 0.9, 0), Size = Vector3.new(1.2, 1.6, 0.6),
		Color = P.MetalDark, Material = "CorrodedMetal", Name = "RelayInstallBox",
	})
	world.interact.relaySwamp = {
		install = { pos = mastPos + Vector3.new(-2.8, 1.1, 0), part = relayInstall },
		panel = { pos = mastPos + Vector3.new(2.8, 1.1, 0), part = relayPanel },
		mastPos = mastPos,
	}
end

-- ===================== Старая деревня =====================
local function buildVillage(parent, rng, world)
	local g = Props.Group("Village", parent)
	local base = World.Landmarks.village.pos

	local function house(name, pos, doorSide, windowKey)
		local h = Props.Group(name, g)
		Props.Floor(h, pos, Vector3.new(10, 0, 8), P.WoodDark, "WoodPlanks")
		Props.Walls(h, {
			origin = pos + Vector3.new(0, 2.8, 0), size = Vector3.new(10, 5.6, 8), doorSide = doorSide,
		}, P.Wood, "WoodPlanks")
		Props.GableRoof(h, pos + Vector3.new(0, 5.6, 0), 10.8, 8.8, 2.4)
		local win = Props.Part(h, {
			Position = pos + Vector3.new(0, 3.2, -4.05), Size = Vector3.new(2.4, 1.6, 0.15),
			Color = P.Glass, Material = "Glass", Transparency = 0.45, Name = "Window", CanCollide = false,
		})
		if windowKey then
			world.windows[windowKey] = win
		end
		return h
	end

	house("House1", base + Vector3.new(-14, 0, -8), "S", "house1")
	spot(world, "village.house1", base + Vector3.new(-14, 0, -8))
	house("House2", base + Vector3.new(16, 0, -4), "W", "house2")
	spot(world, "village.house2", base + Vector3.new(16, 0, -4))

	-- Чердак дома 2: внешняя лестница на платформу (точка «village.attic»)
	local atticPos = base + Vector3.new(16, 5.8, -4)
	Props.Part(g, {
		Position = atticPos + Vector3.new(0, -0.4, 0), Size = Vector3.new(6, 0.4, 5),
		Color = P.Wood, Material = "WoodPlanks", Name = "AtticFloor",
	})
	for _, ox in ipairs({ -2.8, 2.8 }) do
		Props.Part(g, {
			Position = atticPos + Vector3.new(ox, 0.6, 0), Size = Vector3.new(0.3, 1.2, 5),
			Color = P.WoodDark, Name = "AtticRail", CanCollide = false,
		})
	end
	for i = 1, 6 do
		Props.Part(g, {
			Position = base + Vector3.new(10.5 + i * 0.85, i * 0.95, -4),
			Size = Vector3.new(1.4, 0.25, 1.6), Color = P.Wood, Name = "AtticStep",
		})
	end
	spot(world, "village.attic", atticPos + Vector3.new(0, 0.2, 0))

	-- Радиоубег: сарай с приёмником (ловушка концовки «Не тот голос»)
	local radioPos = base + Vector3.new(-2, 0, 18)
	Props.Floor(g, radioPos, Vector3.new(7, 0, 6), P.WoodDark, "WoodPlanks")
	Props.Walls(g, { origin = radioPos + Vector3.new(0, 2.2, 0), size = Vector3.new(7, 4.4, 6), doorSide = "S" }, P.Wood, "WoodPlanks")
	Props.GableRoof(g, radioPos + Vector3.new(0, 4.4, 0), 7.4, 6.4, 1.6)
	local radioTable = Props.Table(g, radioPos + Vector3.new(0, 0, 1), 3.4, 1.4, 1.1)
	local radioBox = Props.Part(g, {
		Position = radioPos + Vector3.new(0, 1.5, 1), Size = Vector3.new(1.4, 0.9, 0.8),
		Color = P.MetalDark, Material = "Metal", Name = "VillageRadio",
	})
	Props.Part(g, {
		Position = radioPos + Vector3.new(0.5, 3.4, 1), Size = Vector3.new(0.1, 4, 0.1),
		Color = P.Metal, Name = "RadioAntenna", CanCollide = false,
	})
	local radioWin = Props.Part(g, {
		Position = radioPos + Vector3.new(0, 2.8, -3.05), Size = Vector3.new(1.8, 1.2, 0.15),
		Color = P.Glass, Material = "Glass", Transparency = 0.45, Name = "RadioWindow", CanCollide = false,
	})
	world.windows.radioShack = radioWin
	world.interact.villageRadio = { pos = radioPos + Vector3.new(0, 1.3, 0.2), part = radioBox, table = radioTable }
	spot(world, "village.radioShack", radioPos + Vector3.new(0, 0, 1))

	-- Колодец в центре
	local wellPos = base + Vector3.new(0, 0, 2)
	Props.Part(g, {
		Position = wellPos + Vector3.new(0, 0.7, 0), Size = Vector3.new(3, 1.4, 3),
		Color = P.Stone, Material = "Slate", Name = "Well",
	})
	Props.Part(g, {
		Position = wellPos + Vector3.new(0, 2.6, 0), Size = Vector3.new(3.4, 0.3, 3.4),
		Color = P.WoodDark, Name = "WellRoof", CanCollide = false,
	})

	-- Заборы и табличка
	Props.Fence(g, base + Vector3.new(-24, 0, -16), base + Vector3.new(-24, 0, 12))
	Props.Fence(g, base + Vector3.new(26, 0, -12), base + Vector3.new(26, 0, 14))
	Props.SignPost(g, base + Vector3.new(-4, 0, -16), "СТАРЫЙ ТРАКТ\nдеревня Заборье", 0)
end

-- ===================== Бункер =====================
local function buildBunker(parent, rng, world)
	local g = Props.Group("Bunker", parent)
	local base = World.Landmarks.bunker.pos
	local floorY = 0.2 -- бетонный пол чуть выше земли

	-- Бетонный блокгауз: пол, стены с дверным проёмом на юг, плита перекрытия
	Props.Part(g, {
		Position = base + Vector3.new(0, floorY - 0.15, 0), Size = Vector3.new(16, 0.3, 12),
		Color = P.Concrete, Material = "Concrete", Name = "BunkerFloor",
	})
	Props.Walls(g, {
		origin = base + Vector3.new(0, floorY + 2.2, 0), size = Vector3.new(16, 4.4, 12),
		thickness = 0.6, doorSide = "S", doorWidth = 3.6, doorHeight = 3.2,
	}, P.Concrete, "Concrete")
	Props.Part(g, {
		Position = base + Vector3.new(0, floorY + 4.6, 0), Size = Vector3.new(17.2, 0.5, 13.2),
		Color = P.Concrete, Material = "Concrete", Name = "BunkerRoof",
	})
	-- маскировочный настил на крыше (земля/трава)
	Props.Part(g, {
		Position = base + Vector3.new(0, floorY + 4.95, 0), Size = Vector3.new(16.6, 0.2, 12.6),
		Color = P.Grass, Material = "Grass", Name = "RoofSoil", CanCollide = false,
	})
	-- входной тамбур снаружи
	Props.Part(g, {
		Position = base + Vector3.new(0, 1.1, -8), Size = Vector3.new(5, 2.2, 3.4),
		Color = P.Concrete, Material = "Concrete", Name = "BunkerEntry",
	})
	-- пандус в тамбур
	Props.Part(g, {
		CFrame = CFrame.new(base + Vector3.new(0, 0.55, -10.6)) * CFrame.Angles(math.rad(-16), 0, 0),
		Size = Vector3.new(4, 0.25, 4), Color = P.Concrete, Name = "BunkerRamp",
	})
	Props.SignPost(g, base + Vector3.new(4.2, 0, -7), "ОБЪЕКТ 12\nДОСТУП ВОСПРЕЩЁН", 0)

	-- Интерьер
	Props.Shelf(g, base + Vector3.new(-5, floorY, 2), 4, 1, 2.6)
	spot(world, "bunker.shelf", base + Vector3.new(-5, floorY, 2))
	Props.Cabinet(g, base + Vector3.new(5.5, floorY, 3), 1.6, 2.2, 1)
	spot(world, "bunker.locker", base + Vector3.new(5.5, floorY, 3))
	Props.Table(g, base + Vector3.new(2, floorY, -2), 3.4, 1.6, 1.05)
	spot(world, "bunker.desk", base + Vector3.new(2, floorY, -2))
	Props.Crate(g, base + Vector3.new(-5.5, floorY, -3), Vector3.new(2, 2, 2))
	spot(world, "bunker.crate", base + Vector3.new(-5.5, floorY, -3))
	-- койка (bunker.bedroom)
	Props.Part(g, {
		Position = base + Vector3.new(5, floorY + 0.35, -3.6), Size = Vector3.new(2, 0.5, 4),
		Color = Color3.fromRGB(80, 86, 74), Material = "Fabric", Name = "Cot",
	})
	spot(world, "bunker.bedroom", base + Vector3.new(5, floorY + 0.6, -3.6))

	-- Радиостанция бункера (концовка «Тишина в эфире»)
	local radioDesk = Props.Table(g, base + Vector3.new(-2, floorY, -4), 3, 1.4, 1.05)
	local bunkerRadio = Props.Part(g, {
		Position = base + Vector3.new(-2, floorY + 1.35, -4), Size = Vector3.new(1.6, 0.7, 0.9),
		Color = P.MetalDark, Material = "Metal", Name = "BunkerRadio",
	})
	world.interact.bunkerRadio = { pos = base + Vector3.new(-2, floorY + 1.3, -3.2), part = bunkerRadio, table = radioDesk }

	-- Тусклая лампа (единственный свет в бункере)
	local lampPart = Props.Part(g, {
		Position = base + Vector3.new(0, floorY + 3.8, 0), Size = Vector3.new(0.5, 0.3, 0.5),
		Color = Color3.fromRGB(255, 230, 180), Material = "Neon", Name = "BunkerLamp", CanCollide = false,
	})
	local lampLight = Instance.new("PointLight")
	lampLight.Color = Color3.fromRGB(255, 220, 160)
	lampLight.Range = 16
	lampLight.Brightness = 0.55
	lampLight.Shadows = false
	lampLight.Parent = lampPart
	table.insert(world.updatables, function(_dt, elapsed)
		-- лампа иногда глохнет — атмосферно, без резких пугалок
		lampLight.Brightness = (math.sin(elapsed * 0.7) > -0.92) and 0.55 or 0.05
	end)

	world.interact.bunker = { pos = base + Vector3.new(0, 1.5, 0) }
end

-- ===================== Скрытые ворота («Лесной долг») =====================
local function buildHiddenGate(parent, rng, world)
	local g = Props.Group("HiddenGate", parent)
	local pos = World.Landmarks.hiddenGate.pos

	for _, ox in ipairs({ -2.6, 2.6 }) do
		Props.Part(g, {
			Position = pos + Vector3.new(ox, 1.6, 0), Size = Vector3.new(0.6, 3.2, 0.6),
			Color = P.WoodDark, Name = "GatePost",
		})
	end
	-- створки ворот, заросшие vines
	local gate = Props.Part(g, {
		Position = pos + Vector3.new(0, 1.4, 0), Size = Vector3.new(4.6, 2.8, 0.3),
		Color = P.Wood, Material = "WoodPlanks", Name = "Gate",
	})
	Props.Part(g, {
		Position = pos + Vector3.new(0, 1.8, 0.2), Size = Vector3.new(4.8, 0.5, 0.2),
		Color = P.PineDark, Material = "Grass", Name = "Vines", CanCollide = false,
	})
	Props.SignPost(g, pos + Vector3.new(4.4, 0, 0), "ЧАСТНАЯ ТЕРРИТОРИЯ", math.rad(-20))
	-- каменный курган за воротами (маркер скрытой тропы)
	for i = 1, 4 do
		Props.Part(g, {
			Position = pos + Vector3.new(0, i * 0.4, 4 + i * 0.3), Size = Vector3.new(1.6 - i * 0.3, 0.5, 1.6 - i * 0.3),
			Color = P.Stone, Material = "Slate", Name = "Cairn", CanCollide = false,
		})
	end

	world.interact.hiddenGate = { pos = pos + Vector3.new(0, 1.4, 0), part = gate }
end

-- ===================== Сборка всего =====================
function Landmarks.BuildAll(parent, rng)
	local world = {
		spots = {},
		interact = {},
		windows = {},
		updatables = {},
	}

	buildEntrance(parent, rng, world)
	buildCamp(parent, rng, world)
	buildStation(parent, rng, world)
	buildTowerMain(parent, rng, world)
	buildSawmill(parent, rng, world)
	buildSwamp(parent, rng, world)
	buildVillage(parent, rng, world)
	buildBunker(parent, rng, world)
	buildHiddenGate(parent, rng, world)

	return world
end

return Landmarks
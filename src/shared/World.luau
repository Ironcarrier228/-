--[[
	World.luau
	Расположение мира: зоны, ориентиры, маршруты, точки спавна и кандидаты
	для случайной раскладки предметов. Геометрия строится сервером (MapService),
	здесь — только данные, чтобы сервисы не зависели от кода сборки.

	Оси: +Z — север, +X — восток. Уровень земли y = 0. Карта 640x640.
]]

local World = {}

World.MapSize = 640
World.HalfSize = World.MapSize / 2
World.GroundY = 0

-- ===================== Ориентиры =====================
World.Landmarks = {
	entrance = { name = "Въезд в парк", pos = Vector3.new(0, 0, -270) },
	camp = { name = "Лагерь экспедиции", pos = Vector3.new(-85, 0, -185) },
	station = { name = "Станция смотрителей", pos = Vector3.new(55, 0, -70) },
	towerMain = { name = "Пожарная вышка", pos = Vector3.new(10, 0, 75) },
	sawmill = { name = "Лесопилка", pos = Vector3.new(200, 0, -10) },
	swamp = { name = "Болотный участок", pos = Vector3.new(-195, 0, 30) },
	village = { name = "Старая деревня", pos = Vector3.new(120, 0, 210) },
	bunker = { name = "Бункер архива", pos = Vector3.new(-200, 0, 95) },
	hiddenGate = { name = "Скрытый выход", pos = Vector3.new(-60, 0, 268) },
}

-- Машина эвакуации стоит у въезда.
World.CarPos = Vector3.new(6, 0, -262)

-- Точка появления команды в матче.
World.MatchSpawn = Vector3.new(0, 3, -258)
-- Точка респауна после обморока от таймера bleeding.
World.RespawnPoint = Vector3.new(-4, 3, -256)

-- Лобби — отдельная площадка далеко от карты матча.
World.LobbyOrigin = Vector3.new(0, 0, -950)
World.LobbySpawn = Vector3.new(0, 5.4, -946)

-- Кандидаты появления монстра: края карты.
World.MonsterSpawnCandidates = {
	Vector3.new(-300, 0, -300),
	Vector3.new(300, 0, -300),
	Vector3.new(300, 0, 300),
	Vector3.new(-300, 0, 300),
	Vector3.new(0, 0, 310),
	Vector3.new(-310, 0, 0),
	Vector3.new(310, 0, 0),
}

-- ===================== Маршруты (патрули, тропы) =====================
-- Главная тропа: въезд -> лагерь -> станция -> вышка -> деревня.
World.RouteMain = {
	Vector3.new(0, 0, -262),
	Vector3.new(-10, 0, -230),
	Vector3.new(-85, 0, -185),
	Vector3.new(-25, 0, -140),
	Vector3.new(55, 0, -70),
	Vector3.new(32, 0, -5),
	Vector3.new(10, 0, 75),
	Vector3.new(55, 0, 145),
	Vector3.new(120, 0, 210),
}

World.RouteSawmill = {
	Vector3.new(55, 0, -70),
	Vector3.new(130, 0, -48),
	Vector3.new(200, 0, -10),
}

World.RouteSwamp = {
	Vector3.new(-85, 0, -185),
	Vector3.new(-150, 0, -100),
	Vector3.new(-195, 0, 30),
}

World.RouteBunker = {
	Vector3.new(-195, 0, 30),
	Vector3.new(-205, 0, 60),
	Vector3.new(-200, 0, 95),
}

-- Все маршруты для патруля монстра.
World.PatrolRoutes = {
	World.RouteMain,
	World.RouteSawmill,
	World.RouteSwamp,
	World.RouteBunker,
}

-- ===================== Зоны =====================
-- прямокутные зоны (x1,z1)-(x2,z2) с особенностями атмосферы/звука.
World.Zones = {
	{
		id = "swamp",
		name = "болото",
		bounds = { -265, -40, -130, 120 },
		fogBoost = 90, -- плотнее туман
		ground = "mud",
	},
	{
		id = "sawmill",
		name = "лесопилка",
		bounds = { 150, -80, 265, 60 },
		loudZone = true, -- постоянный шум: монстр слышит лучше, игроки слышат хуже
		ground = "dirt",
	},
	{
		id = "camp",
		name = "лагерь",
		bounds = { -125, -225, -45, -145 },
		ground = "grass",
	},
}

-- ===================== Случайная раскладка =====================
-- Кандидаты контейнеров: за матч выбирается подмножество и случайный лут.
-- zoneKey ссылается на идентификаторы landmark-структур, которые строят Builder-модули.
World.ContainerCandidates = {
	-- batteries: тумбочки, ящики, шкафы, столы, иногда земля
	batterySpots = {
		"camp.crate", "camp.tent1", "station.kitchen", "station.archive",
		"station.nightstand", "village.house1", "village.house2", "village.radioShack",
		"sawmill.toolshed", "sawmill.warehouse", "swamp.shack", "tower.baseShed",
		"bunker.locker", "entrance.booth",
	},
	-- деталь вышки: один из кандидатов, ровно одна за матч
	towerPartSpots = {
		"station.archive", "village.radioShack", "sawmill.warehouse",
		"camp.crate", "swamp.shack",
	},
	-- канистра топлива для генератора станции
	fuelSpots = {
		"station.kitchen", "camp.crate", "sawmill.toolshed", "village.house1",
	},
	-- дневник смотрителей (первое задание)
	journalSpots = {
		"camp.tent1", "station.desk",
	},
	-- улики (сюжет + валюта): выбирается CluesTotal из списка
	clueSpots = {
		"camp.tent2", "station.archive", "village.house1", "village.house2",
		"sawmill.warehouse", "swamp.shack", "bunker.shelf", "tower.baseShed",
		"entrance.booth",
	},
	-- записи бункера для концовки «Тишина в эфире»: выбирается RecordsNeeded
	recordSpots = {
		"bunker.shelf", "bunker.locker", "bunker.desk", "bunker.crate", "bunker.bedroom",
	},
	-- смотритель для концовки «Лесной долг»
	keeperSpots = {
		"village.attic", "bunker.bedroom", "swamp.shack",
	},
}

-- Точки, где может упасть дерево и временно изменить безопасный маршрут.
-- За матч блокируется 1–2 точки (обход всегда возможен).
World.FallTreeSpots = {
	Vector3.new(-25, 0, -140),
	Vector3.new(32, 0, -5),
	Vector3.new(130, 0, -48),
	Vector3.new(-150, 0, -100),
	Vector3.new(55, 0, 145),
}

-- Сетчатая память троп для системы угрозы.
World.TrailGrid = {
	CellSize = 16,
	-- число ячеек = MapSize / CellSize
}

return World
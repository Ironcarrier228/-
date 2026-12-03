--[[
	Config.luau
	Центральная конфигурация баланса игры «Чёрный бор».
	Все игровые числа собраны здесь; в остальном коде магий чисел быть не должно.
]]

local Config = {}

Config.Title = "Чёрный бор"
Config.Version = "0.1.0"

-- ===================== Матч =====================
Config.Match = {
	MinPlayers = 1, -- матч возможен даже с одним игроком
	MaxPlayers = 6,
	CountdownSeconds = 25, -- отсчёт после готовности команды
	TargetDurationSeconds = 22 * 60, -- «мягкий» план матча (~20–25 минут)
	HardTimeoutSeconds = 30 * 60, -- жёсткий лимит: эвакуационное окно закрывается
	PostMatchLobbySeconds = 25, -- пауза перед возвратом в лобби
	DepartWaitSeconds = 75, -- сколько машина ждёт оставшихся после сбора
	MaxLobbyWaitSeconds = 150, -- если все готовы не собираются, матч стартует по таймеру лобби
}

-- ===================== Движение =====================
Config.Movement = {
	WalkSpeed = 16,
	SprintSpeed = 25,
	CrouchSpeed = 9,
	StaminaMax = 100,
	SprintDrainPerSec = 16,
	StaminaRegenPerSec = 11,
	FatigueAt = 18, -- ниже этого запаса спринт недоступен
	RecoverAt = 35, -- запас, который нужно набрать, чтобы снова бежать
	-- Радиус слышимости шагов (стады). Влияет на систему угрозы («лес запоминает»).
	Noise = {
		Walk = 16,
		Sprint = 34,
		Crouch = 6,
	},
	DownedSpeed = 5, -- скорость ползания в поверженном состоянии
}

-- ===================== Фонарь и батарейки =====================
Config.Flashlight = {
	ChargesAtStart = 3, -- 1 установленная + 2 запасные
	ChargeMax = 5, -- максимум зарядов, которые можно нести
	ChargeSeconds = 120, -- один заряд горит ~120 секунд
	-- Батарейки лежат редко; количество и места меняются между матчами (ItemService).
	BatteryContainersMin = 5,
	BatteryContainersMax = 8,
}

-- ===================== Монстр =====================
Config.Monster = {
	HeightScale = 1.5, -- примерно в полтора раза выше персонажа
	PatrolSpeed = 9,
	InvestigateSpeed = 12.5,
	ChaseSpeed = 20.5, -- медленнее спринта игрока (25), быстрее ходьбы (16)
	RetreatSpeed = 14,
	AttackRange = 7.5,
	AttackWindup = 0.9, -- замах перед ударом (даёт шанс уйти)
	AttackDamage = 34, -- урон за удар: три удара до обморока (HP персонажа 100)
	AttackCooldown = 30, -- после атаки монстр не охотится это время
	LoseTargetSeconds = 7, -- сколько преследовать без цели перед потерей
	RetreatSeconds = 42, -- время «временного отхода» после атаки/потери
	AwarenessRadius = 300, -- радиус, в котором монстр вообще «чувствует» лес
	SpawnDistanceMin = 180, -- минимальная дистанция появления от игроков
	DownedBleedout = 90, -- сколько поверженный игрок может пролежать
	RetreatThreatReward = 25, -- насколько монстр «успокаивается» после удачной атаки
}

-- ===================== Спасение =====================
Config.Rescue = {
	ReviveTime = 10, --secs, канал подъёма товарища
	MedicReviveTime = 6, -- у Медика быстрее
	MedkitHeal = 45, -- аптечка: лечение живого / помощь поверженному
	MedkitReviveInstant = true, -- аптечка поднимает поверженного сразу
	ReviveRange = 9,
	InvulnAfterRevive = 6, -- краткая неуязвимость после подъёма
	SelfReviveDisabled = true, -- сам себя поднимать нельзя: нужна помощь команды
}

-- ===================== Система угрозы («лес запоминает») =====================
Config.Threat = {
	StartValue = 8,
	Max = 100,
	DecayPerSec = 0.30, -- пассивный спад
	NoisePerEvent = { -- вклад события шума (по радиусу слышимости)
		Min = 2,
		Max = 10,
	},
	LightPerSec = 0.55, -- сколько даёт постоянно горящий фонарь
	TrailPerPlayerStep = 0.05, -- протоптанная тропа понемногу «запоминается»
	SeparationPerSec = 0.20, -- игроки далеко друг от друга
	TowerOnlineBonus = 18, -- запуск вышки поднимает угрозу
	SirenBonus = 26, -- сирена лесопилки
	WakeThreshold = 30, -- монстр начинает патрулировать
	HuntThreshold = 62, -- монстр активно ищет цель
	LateMatchRampPerMin = 1.2, -- с каждой минутой матча фон угрозы растёт
}

-- ===================== Задания/вышки =====================
Config.Tower = {
	TuneChannelTime = 12, -- настройка сигнала (канал)
	PowerChannelTime = 8, -- восстановление питания
	InstallerChannelTime = 6, -- установка детали
	CallChannelTime = 8, -- вызов помощи на вышке
	JamMinutes = 6, -- ретранслятор болота глушит рацию на столько минут
}

Config.Quests = {
	ClueCurrencyBonus = 15, -- за найденную улику
	CluesTotal = 7, -- сколько улик раскидано за матч (кандидаты фиксированы, выбор случайный)
	RecordsNeeded = 3, -- записи бункера для концовки «Тишина в эфире»
}

-- ===================== Скримеры и атмосфера =====================
Config.Scare = {
	MaxPerMatch = 3,
	MinGapSeconds = 100,
	MinPlayerDistance = 45, -- силуэт не ближе этой дистанции
	DangerSilenceRadius = 60, -- в этом радиусе от монстра птицы замолкают
}

-- ===================== Награды и валюта =====================
-- Валюта матча: «шишки» (keepsake парка). Начисляется только сервером.
Config.Rewards = {
	MatchBase = 90, -- базовая награда за завершённый матч
	ObjectiveBonus = 35, -- за каждое основное задание команды
	TowerOnlineBonus = 60, -- за каждую запущенную вышку
	ClueBonus = 15, -- за найденную улику
	RescueBonus = 40, -- за спасение товарища
	RecordBonus = 25, -- за запись бункера
	EndingBonus = 140, -- премия за концовку
	TokenChancePerClue = 0.18, -- шанс жетона спасения за улику (бесплатный путь к жетону)
	TokenPerMatches = 3, -- каждые N завершённых матчей — жетон спасения
}

-- ===================== Классы =====================
-- Полные описания классов — в Classes.luau.
Config.ClassAbilityCooldownDefault = 45

-- ===================== Магазин =====================
Config.Shop = {
	CurrencyName = "шишки",
	Cosmetics = { -- фонари/украшения лобби за валюту; ID моделей — в Assets.luau
		FlashlightSkins = { "skin_amber", "skin_green", "skin_ranger" },
		LobbyDecor = { "decor_lantern", "decor_poster", "decor_shelf" },
	},
	CosmeticPrices = {
		skin_amber = 250,
		skin_green = 250,
		skin_ranger = 300,
	},
	DecorPrices = {
		decor_lantern = 180,
		decor_poster = 150,
		decor_shelf = 200,
	},
}

-- ===================== Прочее =====================
Config.World = {
	-- Границы карты и Fog см. World.luau
	RespawnAtEntrance = true,
}

return Config
-- Config (ModuleScript, ReplicatedStorage.Shared.Config)
-- All balance values, IDs, texts and key bindings of "Black Pine" live here.

local Config = {}

Config.Version = "0.9.8"
Config.DataStoreName = "BlackBor_Profile_v1"
Config.MaxTeam = 6

-- ============ Match ============
Config.MatchMinutes = 25             -- dawn ending after this
Config.LobbyAutoStartSeconds = 60    -- after the first player is ready
Config.AllReadyCountdown = 6
Config.EndingSeconds = 14
Config.RespawnAfterKnockout = 20     -- seconds of spectating before you return to the station

-- ============ Movement ============
Config.WalkSpeed = 12
Config.SprintSpeed = 20
Config.CrouchSpeed = 7
Config.DownedSpeed = 1.4             -- v0.8: very slow crawl
Config.StaminaMax = 160              -- v0.7: was 100
Config.StaminaDrain = 14             -- per second while sprinting (v0.7: was 18)
Config.StaminaRegen = 16
Config.StaminaRegenDelay = 1.0
Config.ExhaustedUntil = 30           -- stamina needed to sprint again after running out

-- ============ Flashlight & batteries ============
Config.BatterySeconds = 520          -- v0.8: one charge lasts ~8.5 min with the light on
Config.StartSpareBatteries = 2       -- plus one installed = three charges
Config.MaxSpareBatteries = 4
Config.FlashRange = 85
Config.FlashBrightness = 3.6

-- ============ Health & rescue ============
Config.MaxHealth = 100
-- fall damage (v0.7): falls faster than FallSafeSpeed hurt, FallDamagePerSpeed per stud/s above it
Config.FallSafeSpeed = 62
Config.FallMinDrop = 20               -- v0.8: only drops higher than this (towers, roofs) hurt
Config.FallDamagePerSpeed = 2.2
Config.MonsterDamage = 60            -- second hit before healing knocks you down
Config.ReviveHealth = 50
Config.BleedOutSeconds = 75
Config.MaxMedkits = 2
Config.MedkitHeal = 60

-- Base hold times (seconds) for prompts; classes multiply some of them
Config.BaseHold = {
	search = 1.6, pickup = 0.6, revive = 5, reviveMedkit = 2.5,
	generator = 4, refuel = 2.5, power = 3, tune = 10, install = 4,
	relayTune = 8, gate = 0.8, winch = 0.5, car = 1.5, console = 12,
	read = 0.4, ranger = 2, hiddenExit = 2, door = 1.5,
}

-- ============ Threat ("the forest remembers") ============
Config.Threat = {
	Max = 100,
	Decay = 0.35,             -- per second, always
	Sprint = 0.55,            -- per sprinting player per second
	Walk = 0.03,
	Crouch = 0.0,
	Light = 0.22,             -- per lit flashlight per second
	Revive = 0.6,
	CellSize = 24,            -- studs; path memory grid
	CellHot = 45,             -- team-seconds in one cell before it counts as a "worn path"
	WornPath = 0.25,          -- per second while the team stands on worn paths
	SplitDistance = 85,       -- if two players are farther apart than this
	Split = 0.35,
	TogetherDistance = 35,
	Together = 0.25,          -- reduction when everyone is close together
	Tiers = { 20, 45, 70 },   -- tier 1/2/3 thresholds for client cues
	Events = { generator = 14, towerSignal = 25, siren = 30, relay = 10, trap = 20, knockout = -25, retreat = -18 },
}

-- ============ Monster ============
Config.Monster = {
	Height = 8.6,             -- ~1.5x a character
	WalkSpeed = 9,
	SearchSpeed = 13,
	ChaseSpeed = 18.5,
	SightRange = 55,
	SightRangeDark = 22,      -- target crouched with light off
	AttackRange = 5,
	ChaseMax = 25,            -- seconds before it loses interest
	LoseSightAfter = 6,
	RetreatMin = 45,
	RetreatMax = 90,
	ObserveEvery = 55,        -- seconds between silhouettes at low threat
	SearchThreat = 40,
	DangerRange = 70,         -- heartbeat starts
	RoamGap = 25,             -- v0.9.7: quiet seconds before it wanders the forest again
	StrikeTime = 0.85,        -- v0.9.7: seconds the attack lunge animation plays
	BreatheRange = 34,        -- v0.9.7: close-range breathing starts (studs)
}

-- ============ Classes (bought for coins only, never Robux) ============
Config.Classes = {
	{ key = "Novice", name = "Trainee", price = 0, color = Color3.fromRGB(190, 190, 170),
		desc = "Basic kit: flashlight, radio, compass, medkits. No special ability.",
		limit = "No limits.", ability = nil, carrySlots = 3 },
	{ key = "Tracker", name = "Tracker", price = 600, color = Color3.fromRGB(150, 200, 110),
		desc = "Sees the monster's fresh tracks nearby. Mark Tracks highlights tracks for the whole team for 12 s.",
		limit = "Carries less: 2 item slots and up to 3 spare batteries.",
		ability = { key = "MarkTracks", name = "Mark Tracks", cooldown = 60, duration = 12, radius = 90 },
		carrySlots = 2, maxSpares = 3, seesTracks = 40 },
	{ key = "Medic", name = "Medic", price = 800, color = Color3.fromRGB(230, 110, 110),
		desc = "Revives and heals twice as fast. Field Aid: once per run, instantly revive a teammate without a medkit.",
		limit = "Ability: once per run.",
		ability = { key = "FieldAid", name = "Field Aid", cooldown = 0, oncePerMatch = true, radius = 10 },
		carrySlots = 3, reviveMult = 0.5, healMult = 0.5 },
	{ key = "Mechanic", name = "Mechanic", price = 800, color = Color3.fromRGB(240, 180, 80),
		desc = "Repairs towers and generators 40% faster. Quick Fix: once per run, replace a missing part.",
		limit = "Ability: once per run.",
		ability = { key = "TempFix", name = "Quick Fix", cooldown = 0, oncePerMatch = true, radius = 8 },
		carrySlots = 3, repairMult = 0.6 },
	{ key = "Radio", name = "Radio Operator", price = 700, color = Color3.fromRGB(110, 170, 240),
		desc = "The radio gives an exact bearing and distance to the goal. Frequency Scan checks whether the last call was fake.",
		limit = "Near the monster their radio can lie about the bearing.",
		ability = { key = "FreqScan", name = "Frequency Scan", cooldown = 90 },
		carrySlots = 3, precise = true, radioCooldown = 4 },
	{ key = "Quiet", name = "Silent", price = 700, color = Color3.fromRGB(160, 140, 200),
		desc = "Almost silent while crouched. Lie Low: for 8 s the monster can't notice them while crouched.",
		limit = "Sprint stamina is only 70%.",
		ability = { key = "Hide", name = "Lie Low", cooldown = 50, duration = 8 },
		carrySlots = 3, crouchNoiseMult = 0.25, staminaMult = 0.7 },
}
function Config.class(key)
	for _, c in ipairs(Config.Classes) do
		if c.key == key then
			return c
		end
	end
	return Config.Classes[1]
end

Config.RadioCooldown = 10
Config.RadioSpread = 35        -- degrees of error for normal radios
Config.RadioSpreadPrecise = 4

-- ============ Shop (coins only) ============
Config.SecondLife = { key = "SecondLife", name = "Second Life", price = 3000,
	desc = "Permanent: once per run, get up by yourself when downed (use-item key). A free rescue token can be found in the swamp every run." }

Config.Cosmetics = {
	{ key = "Flash_Warm", kind = "flash", name = "Beam: warm", price = 0, color = Color3.fromRGB(255, 226, 170) },
	{ key = "Flash_Cold", kind = "flash", name = "Beam: cold", price = 200, color = Color3.fromRGB(200, 225, 255) },
	{ key = "Flash_Amber", kind = "flash", name = "Beam: amber", price = 300, color = Color3.fromRGB(255, 190, 110) },
	{ key = "Flash_Moss", kind = "flash", name = "Beam: swamp", price = 400, color = Color3.fromRGB(200, 255, 190) },
	{ key = "Jacket_Default", kind = "jacket", name = "Jacket: storm", price = 0, color = Color3.fromRGB(70, 80, 70) },
	{ key = "Jacket_Signal", kind = "jacket", name = "Jacket: hi-vis", price = 250, color = Color3.fromRGB(230, 110, 40) },
	{ key = "Jacket_Ranger", kind = "jacket", name = "Jacket: ranger", price = 300, color = Color3.fromRGB(60, 95, 60) },
	{ key = "Jacket_Night", kind = "jacket", name = "Jacket: night", price = 350, color = Color3.fromRGB(35, 35, 45) },
	{ key = "Deco_Owl", kind = "deco", name = "Lobby: stuffed owl", price = 300 },
	{ key = "Deco_Radio", kind = "deco", name = "Lobby: valve radio", price = 400 },
	{ key = "Deco_Lights", kind = "deco", name = "Lobby: string lights", price = 500 },
}
function Config.cosmetic(key)
	for _, c in ipairs(Config.Cosmetics) do
		if c.key == key then
			return c
		end
	end
	return nil
end

-- ============ Rewards (coins) ============
Config.Rewards = {
	Participation = 40, Evidence = 15, Revive = 25, SideQuest = 40, Tower = 30,
	Ending = { signal = 150, onestays = 120, wrongvoice = 40, silence = 150, debt = 250, dawn = 30 },
	HolderBonus = 60,
}

-- ============ Endings ============
Config.Endings = {
	signal = { title = "Signal received", tone = "good",
		text = "The tower sent the signal, the gate opened by itself and the car took everyone out. The report will say \"got lost\", but you know the forest simply let you go." },
	onestays = { title = "One stays behind", tone = "bittersweet",
		text = "%s held the winch until the car disappeared round the bend. The gate came down. At dawn the rescuers found only a flashlight — still warm." },
	wrongvoice = { title = "The wrong voice", tone = "bad",
		text = "Twice you followed a voice on the radio — and the forest learned how to call you. The answer to your signal didn't come from dispatch. The car stopped where the road ends." },
	silence = { title = "Radio silence", tone = "mystery",
		text = "Three records added up to one frequency. When the old transmitter came alive, the forest went quiet — for the first time in twenty years. You walked out to the road in total silence." },
	debt = { title = "Forest debt", tone = "good",
		text = "Ranger Ilyin recognised himself in the photo and remembered a trail that isn't on any map. The forest gave back one of its own — and let go of those who came for him." },
	dawn = { title = "Dawn", tone = "bad",
		text = "The sky turned grey and the signal never went out. The forest withdrew with the first light, but it remembers every trail you took." },
}

-- ============ Items ============
Config.Items = {
	fuel = { name = "Fuel can", quest = true },
	antenna = { name = "Antenna unit", quest = true },
	relayFuse = { name = "Relay fuse", quest = true },
	bunkerKey = { name = "Bunker key", quest = true },
}
Config.Evidence = {
	photo1 = { name = "Photo: expedition tent", text = "On the back: \"Day three. The birds go quiet when it's near.\"" },
	photo2 = { name = "Photo: Ranger Ilyin", text = "A man in uniform by the tower. Caption: \"Ilyin, 1998. Never came back from patrol.\"" },
	photo3 = { name = "Photo: the trail", text = "The same trail on three photos. On the last one it is worn far deeper." },
	recordArchive = { name = "Record: station archive", text = "\"…dispatch always ends a call with the word 'Pine'. If you don't hear 'Pine' — don't answer.\"" },
	recordTower = { name = "Record: duty log", text = "\"Frequency 41.7 has been silent since '98. Ilyin said the forest can't hear on it.\"" },
	recordBunker = { name = "Record: bunker tape", text = "\"Broadcast the call sign three times on 41.7 and it goes away. You need all three pages.\"" },
}
Config.Records = { "recordArchive", "recordTower", "recordBunker" }
Config.Photos = { "photo1", "photo2", "photo3" }

-- ============ Radio messages ============
Config.RadioReal = {
	"Timber-7, this is base. We hear you badly. Get the tower running — we'll send a car. Over, Pine.",
	"Timber-7, stay together. At night it comes to light and noise. Over, Pine.",
}
Config.RadioEvac = "Timber-7, signal received! The car is at the entrance. Open the gate. Over, Pine."
Config.RadioEvacFake = "Timber-7, signal received! The car is at the entrance. Open the gate. We're waiting."
Config.RadioFake = {
	"%s, this is base! Your teammate is hurt at the ravine to the east. Get there now.",
	"Timber-7, %s found a way out at the old clearing to the north. Walk towards the light.",
}
Config.TrapZones = { ravine = "the ravine to the east", clearing = "the old clearing to the north" }
Config.FakeMessageEvery = { 240, 330 }   -- seconds (random range)
Config.FakeTrustToTrap = 2

-- ============ Signals (no voice chat needed) ============
Config.Signals = {
	{ key = "Here", text = "Over here!", color = Color3.fromRGB(120, 200, 255) },
	{ key = "Battery", text = "Need a battery", color = Color3.fromRGB(255, 220, 110) },
	{ key = "Monster", text = "Monster nearby!", color = Color3.fromRGB(255, 90, 90) },
	{ key = "Wait", text = "Wait", color = Color3.fromRGB(200, 200, 200) },
	{ key = "Found", text = "Found an item", color = Color3.fromRGB(140, 230, 140) },
	{ key = "Help", text = "Help! I'm down", color = Color3.fromRGB(255, 120, 60), hidden = true },
}
Config.SignalCooldown = 2

-- ============ Key bindings (PC, rebindable) ============
Config.Actions = {
	{ key = "Sprint", name = "Sprint", default = "LeftShift", pad = "ButtonL3" },
	{ key = "Crouch", name = "Crouch", default = "LeftControl", pad = "ButtonB" },
	{ key = "Flashlight", name = "Flashlight", default = "F", pad = "DPadUp" },
	{ key = "Battery", name = "Swap battery", default = "B", pad = "DPadDown" },
	{ key = "Radio", name = "Radio (bearing)", default = "R", pad = "ButtonY" },
	{ key = "Ability", name = "Class ability", default = "Q", pad = "ButtonL1" },
	{ key = "UseItem", name = "Medkit / get up", default = "X", pad = "DPadLeft" },
	{ key = "Signals", name = "Team signals", default = "G", pad = "DPadRight" },
	{ key = "ShiftLock", name = "Shift Lock", default = "V", pad = "ButtonR3" },
	{ key = "Journal", name = "Journal and evidence", default = "J", pad = nil },
	{ key = "Controls", name = "Controls menu", default = "K", pad = nil },
	{ key = "Settings", name = "Settings", default = "P", pad = nil },
}
-- Fixed (not rebindable): E — interact (Roblox ProximityPrompt), 1–5 — pick a signal,
-- Esc / X / gamepad B — close a menu. These keys cannot be assigned to actions.
Config.ReservedKeys = { "E", "Escape", "One", "Two", "Three", "Four", "Five", "W", "A", "S", "D", "Space", "Tab", "Slash" }

-- ============ Animations ============
-- No animation assets are bundled. Upload your own (Animation Editor → Publish)
-- and paste the numeric IDs here. While an ID is 0 the game uses its built-in
-- procedural poses (body lean, lowered hips, lying down) instead.
Config.Animations = {
	Run = 0, Crouch = 0, CrouchWalk = 0, Tired = 0, Downed = 0, Revive = 0,
}

-- ============ Sounds ============
-- Import the BB_*.ogg files, then drop the Sound objects into SoundService/AudioLibrary,
-- or paste numeric IDs here (BB_Footstep = 1234567890).
Config.SoundIds = {}
Config.SoundVolume = {
	BB_AmbForest = 0.45, BB_AmbLobby = 0.4, BB_Birds = 0.35, BB_Footstep = 0.35, BB_Breath = 0.5,
	BB_Heartbeat = 0.7, BB_FlashClick = 0.5, BB_BatterySwap = 0.6, BB_Pickup = 0.6, BB_Search = 0.6,
	BB_Generator = 0.7, BB_GeneratorStart = 0.9, BB_Repair = 0.6, BB_RadioStatic = 0.45, BB_RadioBeep = 0.5,
	BB_Whisper = 0.6, BB_Siren = 0.9, BB_Rustle = 0.7, BB_MonsterHum = 0.8, BB_MonsterStep = 0.9,
	BB_MonsterScream = 0.9, BB_MonsterVanish = 0.7, BB_Sting = 0.8, BB_Downed = 0.8, BB_Revive = 0.7,
	BB_CarEngine = 0.7, BB_GateMotor = 0.8, BB_Signal = 0.6, BB_UIClick = 0.4, BB_UIConfirm = 0.5,
	-- v0.9.5: intro cutscene car FX (silent until the .ogg imports exist)
	BB_CarSkid = 0.8, BB_ForestRustle = 0.5,
	-- v0.9.7: monster breathing at close range (silent until the .ogg import exists)
	BB_MonsterBreathe = 0.6,
	-- v0.9.6: lobby music — медленный эмбиент-луп в лобби (тихо, пока .ogg не импортирован)
	BB_LobbyMusic = 0.45,
	BB_UIError = 0.5, BB_EndGood = 0.7, BB_EndBad = 0.7, BB_EndMystery = 0.7,
	-- v0.9: physics / weather / injury sounds (add the BB_*.ogg imports to AudioLibrary; until then they stay silent)
	BB_DoorCreak = 0.55, BB_DoorSlam = 0.7, BB_DoorBreak = 0.8, BB_WoodHit = 0.6,
	BB_Slip = 0.6, BB_Fall = 0.7, BB_StairStep = 0.3,
	BB_Rain = 0.5, BB_RainMuffled = 0.32, BB_Wind = 0.4, BB_Thunder = 0.85,
}
-- Sounds that the "Jump scares" volume slider controls
Config.ScareSounds = { BB_Sting = true, BB_MonsterScream = true }

-- ============ Default settings ============
Config.DefaultSettings = {
	master = 0.8, music = 0.6, scare = 0.8, sens = 1, headBob = true, shake = true, lang = "ru",
	gfx = "high", sprintToggle = false, binds = {},
}

-- ============ Forest map (minimap, top left) ============
-- Same trail points the MapBuilder paints into the terrain. North is -Z.
Config.Trails = {
	road = { Vector3.new(0, 0, 440), Vector3.new(0, 0, 270), Vector3.new(20, 0, 160), Vector3.new(55, 0, 85) },
	toCamp = { Vector3.new(40, 0, 70), Vector3.new(-40, 0, 120), Vector3.new(-140, 0, 165) },
	toTower = { Vector3.new(75, 0, 40), Vector3.new(140, 0, -40), Vector3.new(205, 0, -115) },
	toSwamp = { Vector3.new(40, 0, 40), Vector3.new(-40, 0, -40), Vector3.new(-100, 0, -110) },
	detour = { Vector3.new(60, 0, 20), Vector3.new(40, 0, -150), Vector3.new(-20, 0, -250), Vector3.new(-80, 0, -290) },
	toCave = { Vector3.new(-265, 0, -200), Vector3.new(-320, 0, -245) },
	caveDetour = { Vector3.new(-100, 0, -300), Vector3.new(-200, 0, -330), Vector3.new(-310, 0, -270) },
	oldRoad = { Vector3.new(-330, 0, -255), Vector3.new(-395, 0, -330), Vector3.new(-440, 0, -360) },
	toVillage = { Vector3.new(-140, 0, 165), Vector3.new(-250, 0, 120), Vector3.new(-332, 0, 48) }, -- v0.8
}
Config.MapLandmarks = {
	{ name = "Gate", icon = "🚧", pos = Vector3.new(0, 0, 300) },
	{ name = "Ranger station", icon = "🏠", pos = Vector3.new(60, 0, 60) },
	{ name = "Generator", icon = "⚡", pos = Vector3.new(96, 0, 78) },
	{ name = "Camp", icon = "⛺", pos = Vector3.new(-150, 0, 170) },
	{ name = "Fire tower", icon = "🗼", pos = Vector3.new(210, 0, -130) },
	{ name = "Swamp hut", icon = "🛖", pos = Vector3.new(-197, 0, -74) },
	{ name = "Relay", icon = "📡", pos = Vector3.new(-228, 0, -165) },
	{ name = "Bunker", icon = "🔒", pos = Vector3.new(-90, 0, -305) },
	{ name = "Old village", icon = "🏚", pos = Vector3.new(-345, 0, 40) },
}
Config.MapSwamp = { center = Vector3.new(-185, 0, -120), size = Vector2.new(168, 148) }

-- ============ v0.9: текстуры (PBR SurfaceAppearance) ============
-- Пусто по умолчанию: карта строится на встроенных материалах. Чтобы добавить текстуры,
-- вставьте сюда ID своих загруженных в игру ассетов (только свои или со свободными
-- лицензиями — см. ASSETS.md). Ключи — имена Enum.Material из MapBuilder.
-- Пример:
-- Config.Textures = {
-- 	WoodPlanks = { Color = "rbxassetid://0000000000", Normal = "rbxassetid://0000000000", Roughness = "rbxassetid://0000000000" },
-- 	Concrete = { Color = "rbxassetid://0000000000", Normal = "rbxassetid://0000000000" },
-- }
-- v0.9.6: ID текстур из ОФИЦИАЛЬНОЙ документации Roblox
-- (create.roblox.com/docs/parts/materials) — как СПРАВОЧНИК для дизайн-тайма.
-- v0.9.7: рантайм-проход УДАЛЁН и больше не возвращается: движок блокирует запись
-- Texture-свойств SurfaceAppearance (PluginSecurity) — любая попытка из скрипта
-- роняет скрипт с "cannot write 'ColorMap' (lacking capability Plugin)". Навешивайте
-- SurfaceAppearance вручную в Studio (design time) или клонируйте готовые экземпляры
-- из места; карта по умолчанию строится на чистых Enum.Material.
Config.Textures = {
	Wood = { Color = "rbxassetid://9920625290", Normal = "rbxassetid://9439641376", Roughness = "rbxassetid://9439648605" },
	WoodPlanks = { Color = "rbxassetid://9920626778", Normal = "rbxassetid://9439650689", Roughness = "rbxassetid://9439658127" },
	Concrete = { Color = "rbxassetid://9920484153", Normal = "rbxassetid://9466554006", Roughness = "rbxassetid://9466554186" },
}

-- v0.9.6: клиентский стриминг включается НЕ из кода (запись workspace.StreamingEnabled из
-- серверного скрипта запрещена движком), а в самом плейсе: default.project.json ставит
-- Workspace.StreamingEnabled = true, либо вручную в свойствах Workspace в Studio.

-- ============ v0.9: анимации (несколько вариантов на действие) ============
-- Пустые списки = система молчалива, работают запасные эффекты (камера, PlatformStand).
-- Каждый список — ID анимаций; клиент выбирает случайный, чтобы персонажи не двигались одинаково.
Config.AnimIds = {
	slipFall = {},   -- потеря равновесия / падение
	slipGetUp = {},  -- подъём после падения
	hitReact = {},   -- реакция на удар
	doorPush = {},   -- толчок дверью
	climbStairs = {}, -- подъём/спуск по лестнице
}

-- ============ v0.9: физические мелочи (бутылки/доски и т.п.) ============
Config.Props = {
	Max = 40,          -- общий лимит динамических проп-ов на карте
	SleepAfter = 15,   -- сек покоя перед засыпанием (Anchored=true, снова статика)
	GiveOwnerDist = 14, -- расстояние, с которого игрок получает сетевое владение prop-ом
	ChipCount = 8,     -- обломков при выбивании двери
}

-- ============ v0.9: новые системы (физика, погода, анимации) ============

-- Подскальзывание при беге (серверная проверка, клиент — тряска камеры)
Config.Slip = {
	Chance = 0.05,          -- шанс на каждый такт проверки (бег, земля, не в падении)
	Interval = 0.7,         -- секунд между тактами проверки
	MinFall = 1.0,          -- минимальная длительность потери контроля, сек
	MaxFall = 2.0,          -- максимальная длительность, сек
	Nudge = 6,              -- боковой толчок при падении (скорость)
}

-- Двери: выбивание, раскачивание, звуки
Config.Doors = {
	KickSpeed = 17,         -- скорость врезания, с которой дверь выбивается (studs/s)
	KickLockedSpeed = 999,  -- запертую дверь так просто не выбить
	WobbleCooldown = 1.6,   -- сек между раскачиваниями от толчков
	WobbleAngle = 7,        -- амплитуда раскачивания, градусов
	KickImpulse = 26,       -- импульс выбитой двери
	DebrisSeconds = 100,    -- через сколько выбитая дверь засыпает (фиксация обломка)
	ChipCount = 9,          -- щепок при выбивании
}

-- Кровь при низком HP (сервер: частицы и пятна; клиент: камера/звук)
Config.Blood = {
	Threshold = 0.25,       -- доля MaxHealth для тяжёлого состояния
	Hysteresis = 0.05,      -- гистерезис выхода, чтобы не мерцало
	MaxDecals = 16,         -- максимум пятен на игрока
	DecalSeconds = 30,      -- время жизни пятна
	EmitRate = 7,           -- капель в секунду из персонажа
}

-- Погода: состояния, длительности, туман, дождь, ветер
Config.Weather = {
	MinDuration = 100,      -- минимальная длительность фазы, сек
	MaxDuration = 260,      -- максимальная, сек
	Transition = 25,        -- плавность перехода между фазами, сек
	-- intensity: 0 — ясно, 0.35 — морось, 0.65 — дождь, 1 — ливень
	-- fog: [FogStart, FogEnd]; clouds 0..1; wind: сила 0..1
	States = {
		{ name = "clear",    intensity = 0,    fog = { 220, 900 },  clouds = 0.15, wind = 0.15 },
		{ name = "overcast", intensity = 0,    fog = { 150, 620 },  clouds = 0.55, wind = 0.25 },
		{ name = "fog",      intensity = 0,    fog = { 45, 260 },   clouds = 0.7,  wind = 0.2 },
		{ name = "drizzle",  intensity = 0.35, fog = { 90, 420 },   clouds = 0.8,  wind = 0.4 },
		{ name = "rain",     intensity = 0.65, fog = { 70, 340 },   clouds = 0.9,  wind = 0.55 },
		{ name = "storm",    intensity = 1,    fog = { 40, 220 },   clouds = 1,    wind = 0.9 },
	},
	WetReflectance = 0.22,  -- блик мокрого асфальта/земли
	PuddleMax = 22,         -- максимум луж на карте
}

-- v0.9.4: стартовая кинематическая сцена (окно взрывается — машина — погоня —
-- переворот — пробуждение в лесу). Enabled=false — мгновенный спавн в лесу
Config.Intro = { Enabled = true }

-- Мини-карта: вращающаяся карта; Sizes — ступени масштаба (коэффициенты), DefaultIndex — какая активна
Config.Minimap = {
	Sizes = { 0.7, 1, 1.6, 2.4 },
	DefaultIndex = 2,
	RotateLerp = 10,        -- плавность поворота (чем больше, тем резче)
	UpdateRate = 0.05,      -- сек между обновлениями (RenderStepped, дёшево)
}

return Config

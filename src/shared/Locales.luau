-- Locales (ModuleScript, ReplicatedStorage.Shared.Locales)
-- v0.9.8: the one and only source of player-facing text. Russian is the default
-- language; English is the fallback for any key missing from the active table.
--
--   Locales.get("ru", "car.here")            -> "Эвакуационная машина на месте…"
--   Locales.get("en", "car.gettingIn", "Zoe") -> "Zoe is getting in the car."
--
-- ProximityPrompt ActionText/ObjectText stay a single replicated string per
-- instance and cannot be per-player — those world labels remain in English
-- until a custom prompt UI replaces ProximityPrompt (documented limitation).

local Locales = {}

Locales.Default = "ru"

Locales.T = {
	ru = {
		-- common UI
		["ui.play"] = "ИГРАТЬ",
		["ui.loading"] = "ЗАГРУЗКА ЛЕСА… %d%%",
		["ui.ready"] = "ЛЕС ГОТОВ",
		["ui.settings"] = "НАСТРОЙКИ",
		["ui.language"] = "ЯЗЫК",
		["ui.close"] = "ЗАКРЫТЬ",
		["ui.back"] = "НАЗАД",
		["ui.inventory"] = "ИНВЕНТАРЬ",

		-- title screen
		["title.sub"] = "ЛЕС ПОМНИТ",
		["title.warnTitle"] = "ВНИМАНИЕ",
		["title.warnBody"] = "ЭТО ХОРРОР-ИГРА.\nТемнота, тишина перед бурей, скримеры, громкие звуки и психологическое давление.\nНе рекомендуется детям и впечатлительным.",
		["title.warnBtn"] = "ПОНЯТНО — Я ГОТОВ",
		["title.tip1"] = "Если в рации заговорит голос друга — спроси, где он находится.",
		["title.tip2"] = "Держись освещённых троп. Лес учится на твоих ошибках.",
		["title.tip3"] = "Пересчитай команду. Потом пересчитай ещё раз.",
		["title.tip4"] = "Батарея живёт дольше, чем кажется. Ночь — дольше, чем та.",

		-- HUD / status
		["hud.holdingWinch"] = "Ты держишь ворота. Отпусти — снова нажми E у лебёдки.",
		["hud.map.downed"] = " — НА ЗЕМЛЕ!",
		["hud.map.out"] = " — ПРОПАЛ",
		["hud.map.holding"] = " — ДЕРЖИТ ВОРОТА",
		["hud.map.boarding"] = " — САДИТСЯ",
		["hud.map.boarded"] = " — В МАШИНЕ",

		-- car scenario (server notifications & radio)
		["car.signalSent"] = "Сигнал отправлен! Сирену слышно во всём лесу — машина уже едет.",
		["car.noPower"] = "На консоли нет питания. Включи рубильник у подножия вышки.",
		["car.enroute"] = "Машина ещё в пути — она у ворот через мгновение.",
		["car.cold"] = "Двигатель холодный — машина ждёт у ворот, пока с вышки не подадут сигнал. Потом она увезёт всю команду.",
		["car.callFirst"] = "Машины при воротах нет — она стоит в лесу, за поворотом дороги. Подай сигнал с вышки, и она приедет.",
		["car.away"] = "Машина уже трогается — держись!",
		["car.gateClosed"] = "Ворота закрыты — держи лебёдку (придётся держать всё время) или сначала запитай щиток реле у будки.",
		["car.gateHint"] = "Ворота закрыты — держи лебёдку или запитай щиток реле у будки, чтобы подойти к машине.",
		["car.here"] = "Эвакуационная машина на месте — держи E у двери полторы секунды, чтобы сесть.",
		["car.gettingIn"] = "%s садится в машину.",
		["car.in"] = "%s в машине.",
		["car.allIn"] = "Все внутри — держитесь, трогаем!",
		["car.moving"] = "Машина едет! Держитесь!",
		["car.madeIt"] = "Мы добрались. Все наружу — быстро.",
		["car.out"] = "%s выбрался.",
		["car.holdWinch"] = "Ты держишь лебёдку — ворота открыты, только пока ты держишь. Отпусти её (снова E у лебёдки), потом держи E у двери машины.",
		["radio.evac"] = "Тимбер-7, сигнал принят! Машина у въезда. Открой ворота. На связи Прочь.",
		["radio.evacFake"] = "Тимбер-7, сигнал принят! Машина у въезда. Открой ворота. Мы ждём.",

		-- gate / winch / relay
		["winch.holder"] = "%s держит лебёдку! Остальные — к машине.",
		["winch.letGo"] = "%s отпустил(а) лебёдку — ворота закрываются.",
		["winch.alreadyOpen"] = "Ворота уже открыты.",
		["winch.someoneHolding"] = "Кто-то уже держит лебёдку.",
		["winch.slip"] = "Лебёдка выскользнула — ты отошёл слишком далеко.",
		["gate.motorDead"] = "Привод ворот мёртв. Нужен рубильник реле на болоте — или держи лебёдку вручную.",
		["gate.openMotor"] = "Ворота открыты (привод).",
		["relay.batteriesOn"] = "Батареи реле включены.",

		-- endings (the "onestays" text takes the holder name as %s — the client
		-- localizes it in place when the payload arrives)
		["ending.onestays"] = "%s держал(а) лебёдку, пока машина не скрылась за поворотом. Ворота упали. На рассвете спасатели нашли только фонарик — ещё тёплый.",
		["ending.onestays.title"] = "ОДИН ОСТАЁТСЯ",
		["ending.onestays.text"] = "%s держал(а) лебёдку, пока машина не скрылась за поворотом. Ворота упали. На рассвете спасатели нашли только фонарик — ещё тёплый.",
		["ending.signal.title"] = "СИГНАЛ ПОЛУЧЕН",
		["ending.signal.text"] = "Вышка подала сигнал, ворота открылись сами, и машина увезла всех. В отчёте напишут «пропали без вести» — но ты знаешь: лес просто отпустил вас.",
		["ending.wrongvoice.title"] = "НЕ ТОТ ГОЛОС",
		["ending.wrongvoice.text"] = "Дважды ты поверил голосу в рации — и лес научился звать тебя. Ответ на твой сигнал пришёл не с диспетчерской. Машина остановилась там, где заканчивается дорога.",
		["ending.silence.title"] = "РАДИОТИШИНА",
		["ending.silence.text"] = "Три записи дали одну частоту. Когда старый передатчик ожил, лес замолчал — впервые за двадцать лет. Вы вышли к дороге в полной тишине.",
		["ending.debt.title"] = "ДОЛГ ЛЕСА",
		["ending.debt.text"] = "Рейнджер Ильин узнал себя на фото и вспомнил тропу, которой нет на карте. Лес вернул одного из своих — и отпустил тех, кто пришёл за ним.",
		["ending.dawn.title"] = "РАССВЕТ",
		["ending.dawn.text"] = "Небо стало серым, а сигнал так и не ушёл. Лес растворился с первым светом, но помнит каждую вашу тропу.",

		-- items (names & descriptions for the pizza inventory)
		["item.flashlight.name"] = "Фонарик",
		["item.flashlight.desc"] = "Освещает тропу. Батарея садится в темноте.",
		["item.battery.name"] = "Батарея",
		["item.battery.desc"] = "Сменный элемент питания для фонарика.",
		["item.medkit.name"] = "Аптечки",
		["item.medkit.desc"] = "Поднимает напарника на ноги (удерживай E у него).",
		["item.token.name"] = "Жетон спасения",
		["item.token.desc"] = "Редкий жетон. Ценится на вес золота.",
		["item.fuel.name"] = "Канистра",
		["item.fuel.desc"] = "Топливо для генератора.",
		["item.antenna.name"] = "Блок антенны",
		["item.antenna.desc"] = "Деталь для рации вышки.",
		["item.relayFuse.name"] = "Предохранитель реле",
		["item.relayFuse.desc"] = "Предохранитель для реле на болоте.",
		["item.bunkerKey.name"] = "Ключ от бункера",
		["item.bunkerKey.desc"] = "Открывает дверь бункера в лесополосе.",
		["item.evidence.name"] = "Улика",
		["item.evidence.desc"] = "Доказательство того, что здесь что-то произошло.",
		["item.evidence.photo1.name"] = "Фото: палатка экспедиции",
		["item.evidence.photo1.desc"] = "На обороте: «День третий. Птицы замолкают, когда оно близко.»",
		["item.evidence.photo2.name"] = "Фото: рейнджер Ильин",
		["item.evidence.photo2.desc"] = "Человек в форме у вышки. Подпись: «Ильин, 1998. Не вернулся с патруля.»",
		["item.evidence.photo3.name"] = "Фото: тропа",
		["item.evidence.photo3.desc"] = "Одна и та же тропа на трёх фото. На последнем она вытерта гораздо глубже.",
		["item.evidence.recordArchive.name"] = "Запись: архив станции",
		["item.evidence.recordArchive.desc"] = "«…диспетчер всегда заканчивает вызов словом „Прочь“. Если не услышишь „Прочь“ — не отвечай.»",
		["item.evidence.recordTower.name"] = "Запись: вахтовый журнал",
		["item.evidence.recordTower.desc"] = "«Частота 41.7 молчит с 98-го. Ильин говорил: лес её не слышит.»",
		["item.evidence.recordBunker.name"] = "Запись: плёнка бункера",
		["item.evidence.recordBunker.desc"] = "«Три раза позови позывной на 41.7 — и оно отступит. Нужны все три страницы.»",

		-- pizza inventory UI
		["inv.title"] = "ИНВЕНТАРЬ",
		["inv.empty"] = "Пицца пустая — ничего не несёшь.",
		["inv.hint"] = "Клик — выбрать · двойной клик — использовать",
		["inv.count"] = "×%d",
		["inv.use"] = "ИСПОЛЬЗОВАТЬ",
		["inv.mobile"] = "Сумка",
		-- slice captions (short, under the pie)
		["item.spareBattery"] = "Запасные батареи",
		["item.spareBattery.name"] = "Запасные батареи",
		["item.medkit"] = "Аптечка",
		["item.bunkerKey"] = "Ключ от бункера",
		["item.antenna"] = "Блок антенны",
		["item.fuel"] = "Канистра",
		["item.fuse"] = "Предохранитель",
		["item.generator"] = "Генератор",
		["item.panel"] = "Щиток реле",
		["item.relay"] = "Ретранслятор",
		["item.records"] = "Архивные записи",
	},

	en = {
		-- common UI
		["ui.play"] = "PLAY",
		["ui.loading"] = "LOADING THE FOREST… %d%%",
		["ui.ready"] = "FOREST READY",
		["ui.settings"] = "SETTINGS",
		["ui.language"] = "LANGUAGE",
		["ui.close"] = "CLOSE",
		["ui.back"] = "BACK",
		["ui.inventory"] = "INVENTORY",

		-- title screen
		["title.sub"] = "THE FOREST REMEMBERS",
		["title.warnTitle"] = "WARNING",
		["title.warnBody"] = "THIS IS A HORROR GAME.\nDarkness, the calm before the storm, jumpscares, loud sounds and\npsychological pressure. Player discretion advised.",
		["title.warnBtn"] = "GOT IT — I'M READY",
		["title.tip1"] = "If the radio speaks with a friend's voice, ask where they are.",
		["title.tip2"] = "Stay on the lit trails. The forest learns from your mistakes.",
		["title.tip3"] = "Count your team. Then count again.",
		["title.tip4"] = "A battery lasts longer than you think. A night lasts longer than that.",

		-- HUD / status
		["hud.holdingWinch"] = "You are holding the winch. Let go — press E at the winch again.",
		["hud.map.downed"] = " — DOWN!",
		["hud.map.out"] = " — missing",
		["hud.map.holding"] = " — holding the winch",
		["hud.map.boarding"] = " — getting in",
		["hud.map.boarded"] = " — in the car",

		-- car scenario (server notifications & radio)
		["car.signalSent"] = "Signal sent! The siren carries across the forest — it is coming to the tower.",
		["car.noPower"] = "The console has no power. Throw the switch at the foot of the tower.",
		["car.enroute"] = "The car is still on its way — it will be at the gate in a moment.",
		["car.cold"] = "The engine is cold — the car waits at the gate until someone sends a signal from the watchtower. Then it takes the whole team out.",
		["car.callFirst"] = "There is no car at the gate — it waits in the forest, past the bend. Send the signal from the tower and it will come.",
		["car.away"] = "The car is already pulling away — hold on!",
		["car.gateClosed"] = "The gate is closed — hold the winch to open it (you must keep holding), or power the relay panel at the booth first.",
		["car.gateHint"] = "The gate is closed — hold the winch, or power the swamp relay and use the gate panel, to reach the car.",
		["car.here"] = "The evacuation car is here — hold E at the door for a second and a half to get in.",
		["car.gettingIn"] = "%s is getting in the car.",
		["car.in"] = "%s is in the car.",
		["car.allIn"] = "Everyone is in — hold on!",
		["car.moving"] = "The car is moving! Hold on!",
		["car.madeIt"] = "We made it. Everyone out — quickly.",
		["car.out"] = "%s is out.",
		["car.holdWinch"] = "You are holding the winch — the gate stays open only while you hold it. Press the winch again to let go, then hold E at the car door.",
		["radio.evac"] = "Timber-7, signal received! The car is at the entrance. Open the gate. Over, Pine.",
		["radio.evacFake"] = "Timber-7, signal received! The car is at the entrance. Open the gate. We're waiting.",

		-- gate / winch / relay
		["winch.holder"] = "%s is holding the winch! Everyone else — to the car.",
		["winch.letGo"] = "%s let go of the winch — the gate is closing.",
		["winch.alreadyOpen"] = "The gate is already open.",
		["winch.someoneHolding"] = "Someone is already holding the winch.",
		["winch.slip"] = "The winch slipped — you moved too far away.",
		["gate.motorDead"] = "The gate motor is dead. You need the swamp relay — or hold the winch by hand.",
		["gate.openMotor"] = "The gate is open (motor).",
		["relay.batteriesOn"] = "Relay batteries on.",

		-- endings (the "onestays" text takes the holder name as %s)
		["ending.onestays"] = "%s held the winch until the car vanished around the bend. The gate fell. At dawn the rescue team found only a flashlight — still warm.",
		["ending.signal.title"] = "SIGNAL RECEIVED",
		["ending.signal.text"] = "The tower sent the signal, the gate opened by itself and the car took everyone out. The report will say \"got lost\", but you know the forest simply let you go.",
		["ending.onestays.title"] = "ONE STAYS BEHIND",
		["ending.onestays.text"] = "%s held the winch until the car disappeared round the bend. The gate came down. At dawn the rescuers found only a flashlight — still warm.",
		["ending.wrongvoice.title"] = "THE WRONG VOICE",
		["ending.wrongvoice.text"] = "Twice you followed a voice on the radio — and the forest learned how to call you. The answer to your signal didn't come from dispatch. The car stopped where the road ends.",
		["ending.silence.title"] = "RADIO SILENCE",
		["ending.silence.text"] = "Three records added up to one frequency. When the old transmitter came alive, the forest went quiet — for the first time in twenty years. You walked out to the road in total silence.",
		["ending.debt.title"] = "FOREST DEBT",
		["ending.debt.text"] = "Ranger Ilyin recognised himself in the photo and remembered a trail that isn't on any map. The forest gave back one of its own — and let go of those who came for him.",
		["ending.dawn.title"] = "DAWN",
		["ending.dawn.text"] = "The sky turned grey and the signal never went out. The forest withdrew with the first light, but it remembers every trail you took.",

		-- items (names & descriptions for the pizza inventory)
		["item.flashlight.name"] = "Flashlight",
		["item.flashlight.desc"] = "Lights the trail. The battery drains in the dark.",
		["item.battery.name"] = "Battery",
		["item.battery.desc"] = "A spare cell for the flashlight.",
		["item.medkit.name"] = "Medkit",
		["item.medkit.desc"] = "Puts a downed teammate back on their feet (hold E at them).",
		["item.token.name"] = "Rescue token",
		["item.token.desc"] = "A rare token. Worth its weight in gold.",
		["item.fuel.name"] = "Fuel can",
		["item.fuel.desc"] = "Fuel for the generator.",
		["item.antenna.name"] = "Antenna unit",
		["item.antenna.desc"] = "A part for the tower radio.",
		["item.relayFuse.name"] = "Relay fuse",
		["item.relayFuse.desc"] = "A fuse for the swamp relay.",
		["item.bunkerKey.name"] = "Bunker key",
		["item.bunkerKey.desc"] = "Opens the bunker door in the forest belt.",
		["item.evidence.name"] = "Evidence",
		["item.evidence.desc"] = "Proof that something happened here.",
		["item.evidence.photo1.name"] = "Photo: expedition tent",
		["item.evidence.photo1.desc"] = "On the back: \"Day three. The birds go quiet when it's near.\"",
		["item.evidence.photo2.name"] = "Photo: Ranger Ilyin",
		["item.evidence.photo2.desc"] = "A man in uniform by the tower. Caption: \"Ilyin, 1998. Never came back from patrol.\"",
		["item.evidence.photo3.name"] = "Photo: the trail",
		["item.evidence.photo3.desc"] = "The same trail on three photos. On the last one it is worn far deeper.",
		["item.evidence.recordArchive.name"] = "Record: station archive",
		["item.evidence.recordArchive.desc"] = "\"…dispatch always ends a call with the word 'Pine'. If you don't hear 'Pine' — don't answer.\"",
		["item.evidence.recordTower.name"] = "Record: duty log",
		["item.evidence.recordTower.desc"] = "\"Frequency 41.7 has been silent since '98. Ilyin said the forest can't hear on it.\"",
		["item.evidence.recordBunker.name"] = "Record: bunker tape",
		["item.evidence.recordBunker.desc"] = "\"Broadcast the call sign three times on 41.7 and it goes away. You need all three pages.\"",

		-- pizza inventory UI
		["inv.title"] = "INVENTORY",
		["inv.empty"] = "The pie is bare — nothing in hand.",
		["inv.hint"] = "Click — select · double-click — use",
		["inv.count"] = "×%d",
		["inv.use"] = "USE",
		["inv.mobile"] = "Bag",
		-- slice captions (short, under the pie)
		["item.spareBattery"] = "Spare battery",
		["item.spareBattery.name"] = "Spare batteries",
		["item.medkit"] = "Medkit",
		["item.bunkerKey"] = "Bunker key",
		["item.antenna"] = "Antenna block",
		["item.fuel"] = "Fuel can",
		["item.fuse"] = "Fuse",
		["item.generator"] = "Generator",
		["item.panel"] = "Relay panel",
		["item.relay"] = "Repeater",
		["item.records"] = "Archive records",
	},
}

-- string.format with a safety net: a bad arg count must never break the UI
local function fmt(s, ...)
	if select("#", ...) == 0 then
		return s
	end
	local ok, out = pcall(string.format, s, ...)
	if ok then
		return out
	end
	return s
end

function Locales.get(lang, key, ...)
	local table_ = Locales.T[lang] or Locales.T[Locales.Default]
	local s = table_ and table_[key]
	if s == nil then
		s = Locales.T.en[key] -- English is the universal fallback
	end
	if s == nil then
		return key
	end
	return fmt(s, ...)
end

-- convenience for the common "this player's language" case
function Locales.forPlayer(player, key, ...)
	local lang = player and player:GetAttribute("Lang") or Locales.Default
	return Locales.get(lang, key, ...)
end

return Locales
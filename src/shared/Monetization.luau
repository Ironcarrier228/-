--[[
	Monetization.luau
	Покупки за Robux. Реализуются ТОЛЬКО через серверную проверку квитанций
	(MarketplaceService.ProcessReceipt). Клиент не подтверждает покупку сам.

	Владельцу проекта:
	1. В Create -> Marketplace Service создайте Developer Product «Жетон спасения».
	2. Вставьте его ID в Products.RescueToken ниже.
	3. Цена задаётся в Roblox (рекомендация: 80 Robux) — в коде её нет.

	Честная модель: жетон даёт ОДНО возрождение/спасение за матч.
	Тот же жетон бесплатные игроки получают за прохождение (улики, серия матчей).
	Покупка не открывает эксклюзивных концовок.
]]

local Monetization = {}

Monetization.Products = {
	RescueToken = "", -- TODO(owner): ID Developer Product «Жетон спасения»
}

Monetization.Info = {
	RescueToken = {
		name = "Жетон спасения",
		description = "Одно спасение за матч: если вы пали, команда может поднять вас мгновенно даже без аптечки (жетон тратится). Также жетоны выдаются за прохождение: улики, серия матчей, концовки.",
	},
}

-- Бесплатные источники жетонов (паритет с покупкой).
Monetization.FreeTokenSources = {
	"Шанс за найденную улику (Config.Rewards.TokenChancePerClue)",
	"Каждые N завершённых матчей (Config.Rewards.TokenPerMatches)",
	"Гарантированный жетон за концовки «Тишина в эфире» и «Лесной долг»",
}

return Monetization
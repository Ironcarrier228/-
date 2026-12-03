--[[
	ShopService.luau
	Магазин: классы и косметика за игровую валюту («шишки») + жетоны спасения за Robux.

	Правила монетизации:
	- покупки за Robux — только через серверную проверку квитанций (ProcessReceipt);
	- клиент НЕ подтверждает покупку сам; ID продукта — в Monetization.luau;
	- жетон спасения даёт одно спасение за матч и доступен бесплатным игрокам
	  через прохождение (улики, серия матчей, концовки) — паритет см. Monetization.luau.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Classes = require(Shared:WaitForChild("Classes"))
local Config = require(Shared:WaitForChild("Config"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local Log = require(Shared:WaitForChild("Util"):WaitForChild("Log"))

local ShopService = {}

local ctx = nil
local processedReceipts = {} -- защита от повторной квитанции в рамках сессии

local function toast(player, text, kind, dur)
	if ctx.remotes.Toast and player and player.Parent then
		ctx.remotes.Toast:FireClient(player, text, kind or "info", dur or 4)
	end
end

function ShopService.Init(context)
	ctx = context
	ctx.services.Shop = ShopService

	-- Серверная обработка квитанций Roblox.
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		local ok, err = pcall(function()
			ShopService.HandleReceipt(receiptInfo)
		end)
		if not ok then
			Log.Error("shop.receipt", "Receipt handling failed: %s", tostring(err))
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
end

function ShopService.HandleReceipt(receiptInfo)
	if processedReceipts[receiptInfo.PurchaseId] then
		-- уже выдано в этой сессии — не выдаём повторно
		return
	end
	local productId = receiptInfo.ProductId
	if productId ~= Monetization.Products.RescueToken or productId == "" then
		Log.Warn("shop.receipt", "Unknown product received")
		return
	end
	local player = ctx.services.Players and ctx.services.Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		-- игрок офлайн: квитанция не потеряется — Roblox повторит доставку,
		-- а токен будет выдан при следующем ProcessReceipt
		Log.Info("shop.receipt", "Player offline, receipt will retry")
		error("player-offline")
	end
	processedReceipts[receiptInfo.PurchaseId] = true
	ctx.services.Data.AddTokens(player, 1, "purchase")
	toast(player, "Жетон спасения зачислен. Одно спасение за матч.", "success", 6)
end

-- ===== Покупки за валюту =====
function ShopService.BuyItem(player, category, itemId)
	if not player or not player.Parent then
		return
	end
	local profile = ctx.services.Data.Get(player)
	if not profile then
		toast(player, "Профиль ещё загружается. Попробуйте через секунду.", "error")
		return
	end

	if category == "class" then
		local classDef = Classes.ById[itemId]
		if not classDef then
			toast(player, "Такого класса нет.", "error")
			return
		end
		if profile.ownedClasses[classDef.id] then
			toast(player, "Класс уже куплен.", "info")
			return
		end
		if profile.currency < classDef.price then
			toast(player, "Не хватает шишек: нужно " .. classDef.price .. ", есть " .. profile.currency .. ".", "error", 5)
			return
		end
		profile.currency -= classDef.price
		profile.ownedClasses[classDef.id] = true
		profile.equippedClass = classDef.id
		ctx.services.Data.MarkDirty(player)
		ctx.services.Data.BroadcastProfile(player)
		toast(player, "Класс «" .. classDef.name .. "» открыт и выбран.", "success", 5)
		return
	end

	if category == "cosmetic" then
		local allowed = {}
		for _, id in ipairs(Config.Shop.Cosmetics.FlashlightSkins) do
			allowed[id] = true
		end
		if not allowed[itemId] then
			toast(player, "Предмет не найден.", "error")
			return
		end
		if profile.ownedCosmetics[itemId] then
			toast(player, "Уже есть.", "info")
			return
		end
		local price = Config.Shop.CosmeticPrices and Config.Shop.CosmeticPrices[itemId] or 250
		if profile.currency < price then
			toast(player, "Не хватает шишек: нужно " .. price .. ".", "error")
			return
		end
		profile.currency -= price
		profile.ownedCosmetics[itemId] = true
		profile.equippedFlashlight = itemId
		ctx.services.Data.MarkDirty(player)
		ctx.services.Data.BroadcastProfile(player)
		toast(player, "Раскраска фонаря куплена.", "success")
		return
	end

	if category == "decor" then
		local allowed = {}
		for _, id in ipairs(Config.Shop.Cosmetics.LobbyDecor) do
			allowed[id] = true
		end
		if not allowed[itemId] then
			toast(player, "Предмет не найден.", "error")
			return
		end
		if profile.lobbyDecor[itemId] then
			toast(player, "Уже стоит в лобби.", "info")
			return
		end
		local price = Config.Shop.DecorPrices and Config.Shop.DecorPrices[itemId] or 180
		if profile.currency < price then
			toast(player, "Не хватает шишек: нужно " .. price .. ".", "error")
			return
		end
		profile.currency -= price
		profile.lobbyDecor[itemId] = true
		ctx.services.Data.MarkDirty(player)
		ctx.services.Data.BroadcastProfile(player)
		if ctx.services.Lobby then
			ctx.services.Lobby.ApplyDecorations(player)
		end
		toast(player, "Украшение лобби установлено.", "success")
		return
	end

	toast(player, "Неизвестная категория.", "error")
end

-- ===== Robux-покупка жетона =====
function ShopService.RequestRobuxPurchase(player, productKey)
	if productKey ~= "RescueToken" then
		toast(player, "Товар недоступен.", "error")
		return
	end
	local productId = Monetization.Products.RescueToken
	if productId == "" then
		toast(player, "Покупка жетона за Robux пока не настроена владельцем проекта. Жетоны выдаются за прохождение.", "info", 6)
		return
	end
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, productId)
	end)
	if not ok then
		Log.Error("shop.prompt", "Prompt failed: %s", tostring(err))
		toast(player, "Магазин не отвечает. Попробуйте позже.", "error")
	end
end

return ShopService
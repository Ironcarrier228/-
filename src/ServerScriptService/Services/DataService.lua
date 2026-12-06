--!strict
-- Versioned, server-only profiles. In Studio, enable Game Settings > Security > API Services for persistence.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local DataService = {}
local STORE_NAME = "DataCenterTycoon_Profile_v1"
local RETRIES = 3
local profiles: {[number]: {[string]: any}} = {}
local dirty: {[number]: boolean} = {}
local persistent: {[number]: boolean} = {}
local store: any = nil
local storeReady, storeOrError = pcall(function()
	return DataStoreService:GetDataStore(STORE_NAME)
end)
if storeReady then
	store = storeOrError
else
	warn("[DataService] DataStore is unavailable during startup; using safe session-only profiles: " .. tostring(storeOrError))
end

local function newProfile()
	return {
		SchemaVersion = 1,
		Cash = 5000,
		Reputation = 50,
		Debt = 0,
		LifetimeIncome = 0,
		LifetimeExpenses = 0,
		Items = {},
		Research = {},
		Contracts = {},
		Offers = {},
		Employees = {},
		EventLog = {},
		CreatedAt = os.time(),
	}
end

local function sanitize(data: any)
	local result = newProfile()
	if typeof(data) ~= "table" then return result end
	result.Cash = math.clamp(tonumber(data.Cash) or result.Cash, 0, 1e12)
	result.Reputation = math.clamp(tonumber(data.Reputation) or 50, 0, 100)
	result.Debt = math.clamp(tonumber(data.Debt) or 0, 0, 1e12)
	result.LifetimeIncome = math.max(0, tonumber(data.LifetimeIncome) or 0)
	result.LifetimeExpenses = math.max(0, tonumber(data.LifetimeExpenses) or 0)
	for _, key in { "Items", "Research", "Contracts", "Offers", "Employees", "EventLog" } do
		if typeof(data[key]) == "table" then result[key] = data[key] end
	end
	result.SchemaVersion = 1
	return result
end

function DataService.LoadPlayer(player: Player)
	local key = "player_" .. tostring(player.UserId)
	local loaded = nil
	local readSucceeded = false
	if store then
		for attempt = 1, RETRIES do
			local success, result = pcall(function()
				return store:GetAsync(key)
			end)
			if success then
				loaded = result
				readSucceeded = true
				break
			end
			warn(string.format("[DataService] Load attempt %d failed for %s: %s", attempt, player.Name, tostring(result)))
			task.wait(attempt)
		end
	end
	profiles[player.UserId] = sanitize(loaded)
	persistent[player.UserId] = readSucceeded
	dirty[player.UserId] = false
	player:SetAttribute("Cash", profiles[player.UserId].Cash)
	player:SetAttribute("Reputation", profiles[player.UserId].Reputation)
	player:SetAttribute("PersistenceMode", if readSucceeded then "DataStore" else "Session only — publish place and enable API Services")
	if not readSucceeded then
		warn("[DataService] Using session-only profile for " .. player.Name .. "; failed loads will never overwrite saved data.")
	end
end

function DataService.GetProfile(player: Player)
	return profiles[player.UserId]
end

function DataService.MarkDirty(player: Player)
	if profiles[player.UserId] then dirty[player.UserId] = true end
end

function DataService.SavePlayer(player: Player)
	local profile = profiles[player.UserId]
	if not profile or not dirty[player.UserId] then return true end
	if not store or not persistent[player.UserId] then return true end
	local key = "player_" .. tostring(player.UserId)
	for attempt = 1, RETRIES do
		local success, err = pcall(function()
			store:UpdateAsync(key, function()
				return profile
			end)
		end)
		if success then
			dirty[player.UserId] = false
			return true
		end
		warn(string.format("[DataService] Save attempt %d failed for %s: %s", attempt, player.Name, tostring(err)))
		task.wait(attempt)
	end
	return false
end

function DataService.RemovePlayer(player: Player)
	profiles[player.UserId] = nil
	dirty[player.UserId] = nil
	persistent[player.UserId] = nil
end

function DataService.StartAutosave()
	task.spawn(function()
		while true do
			task.wait(90)
			for _, player in Players:GetPlayers() do
				task.spawn(DataService.SavePlayer, player)
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for _, player in Players:GetPlayers() do
			pending += 1
			task.spawn(function()
				DataService.SavePlayer(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do task.wait(0.1) end
	end)
end

return DataService

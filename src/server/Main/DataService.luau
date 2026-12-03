-- DataService (ModuleScript, ServerScriptService.Main.DataService)
-- Coins, owned classes and cosmetics, equipped items, settings, stats.
-- Session-locked so two servers never overwrite each other.

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local DataService = {}
DataService.enabled = true

local IS_STUDIO = RunService:IsStudio()
local JOB = game.JobId ~= "" and game.JobId or ("studio-" .. tostring(math.random(1, 1000000000)))
local LOCK_TIMEOUT = 150

local store = nil
local okStore, storeErr = pcall(function()
	store = DataStoreService:GetDataStore(Config.DataStoreName)
end)
if not okStore then
	DataService.enabled = false
	warn("[DataService] DataStore unavailable:", storeErr)
end

function DataService.default()
	local settings = {}
	for k, v in pairs(Config.DefaultSettings) do
		settings[k] = v
	end
	settings.binds = {}
	return {
		version = 1,
		coins = 0,
		classes = { Novice = true },
		cosmetics = { Flash_Warm = true, Jacket_Default = true },
		equipped = { flash = "Flash_Warm", jacket = "Jacket_Default" },
		secondLife = false,
		settings = settings,
		stats = { matches = 0, escapes = 0, evidence = 0, revives = 0, endings = {} },
		lastClass = "Novice",
		lastMatchId = "",
	}
end

local function reconcile(data)
	local def = DataService.default()
	for k, v in pairs(def) do
		if data[k] == nil then
			data[k] = v
		elseif type(v) == "table" and type(data[k]) == "table" then
			for k2, v2 in pairs(v) do
				if data[k][k2] == nil then
					data[k][k2] = v2
				end
			end
		end
	end
	data.lock = nil
	return data
end

local function keyFor(player)
	return "u_" .. tostring(player.UserId)
end

function DataService.load(player)
	if not DataService.enabled then
		return reconcile(DataService.default()), false
	end
	local key = keyFor(player)
	local maxAttempts = IS_STUDIO and 1 or 8
	for attempt = 1, maxAttempts do
		local locked = false
		local result = nil
		local ok, err = pcall(function()
			result = store:UpdateAsync(key, function(old)
				old = old or DataService.default()
				local now = os.time()
				local lock = old.lock
				if not IS_STUDIO and lock and lock.job ~= JOB and now - (lock.t or 0) < LOCK_TIMEOUT and attempt < maxAttempts then
					locked = true
					return nil
				end
				old.lock = { job = JOB, t = now }
				return old
			end)
		end)
		if ok and not locked and result then
			return reconcile(result), true
		end
		if not ok then
			warn("[DataService] load attempt " .. attempt .. " failed:", err)
		end
		if not player.Parent then
			return nil, false
		end
		if attempt < maxAttempts then
			task.wait(locked and 5 or math.min(2 * attempt, 8))
		end
	end
	return reconcile(DataService.default()), false
end

function DataService.save(player, data, release)
	if not DataService.enabled or not data then
		return false
	end
	local key = keyFor(player)
	for attempt = 1, 3 do
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(old)
				if not IS_STUDIO and old and old.lock and old.lock.job ~= JOB then
					return nil
				end
				local copy = table.clone(data)
				copy.lock = (not release) and { job = JOB, t = os.time() } or nil
				return copy
			end)
		end)
		if ok then
			return true
		end
		warn("[DataService] save attempt " .. attempt .. " failed:", err)
		task.wait(1 + attempt)
	end
	return false
end

return DataService

--[[
	ProfileStore.luau
	Обёртка над DataStoreService: чтение/запись с ретраями, джиттером и
	безопасным поведением при недоступном хранилище.

	Ключевые гарантии:
	- если прочитать профиль не удалось, игрок играет с дефолтом, но профиль
	  помечается untrusted и НЕ сохраняется, пока чтение не повторится успешно
		(иначе можно перезаписать существующие данные дефолтом);
	- запись — через UpdateAsync с ретраями; при недоступности хранилища
	  данные остаются в памяти и повторяются при следующем сейве;
	- BindToClose-сейв всех профилей (серверный Main вызывает Store:Shutdown()).
]]

local DataStoreService = game:GetService("DataStoreService")
local Template = require(script.Parent.ProfileTemplate)
local Log = require(script.Parent.Parent.Util.Log)

local ProfileStore = {}
ProfileStore.__index = ProfileStore

function ProfileStore.new(storeName, maxRetries)
	local self = setmetatable({}, ProfileStore)
	self._store = DataStoreService:GetDataStore(storeName)
	self._maxRetries = maxRetries or 3
	self._profiles = {} -- [player] = { data, trusted, dirty }
	return self
end

local function attempt(fn, retries, label)
	local delayTime = 1
	for i = 1, retries do
		local ok, resultOrErr = pcall(fn)
		if ok then
			return true, resultOrErr
		end
		if i < retries then
			task.wait(delayTime + math.random() * 0.5)
			delayTime = math.min(delayTime * 2, 8)
		else
			Log.Error("data." .. label, "DataStore operation failed after %d tries: %s", retries, tostring(resultOrErr))
		end
	end
	return false, nil
end

-- Загрузка профиля игрока. Возвращает data (всегда таблица).
function ProfileStore:Load(player)
	local key = "Profile_" .. player.UserId
	local ok, saved = attempt(function()
		return self._store:GetAsync(key)
	end, self._maxRetries, "load")

	local data
	local trusted
	if ok then
		data = Template.Merge(Template.Default(), saved)
		trusted = true
	else
		data = Template.Default()
		trusted = false
	end

	self._profiles[player] = { data = data, trusted = trusted, dirty = false }

	-- Фоновая попытка перечитать untrusted-профиль (чтобы разблокировать сейвы).
	if not trusted then
		task.spawn(function()
			task.wait(45 + math.random() * 30)
			if not self._profiles[player] then
				return
			end
			local ok2, saved2 = attempt(function()
				return self._store:GetAsync(key)
			end, 2, "reload")
			local rec = self._profiles[player]
			if ok2 and rec and not rec.trusted and not rec.dirty then
				-- сохраняем только если в памяти нет более свежих изменений
				rec.data = Template.Merge(Template.Default(), saved2)
				rec.trusted = true
				Log.Info("data.reload", "Profile reloaded for user %d", player.UserId)
			end
		end)
	end

	return data
end

function ProfileStore:Get(player)
	local rec = self._profiles[player]
	return rec and rec.data or nil
end

function ProfileStore:MarkDirty(player)
	local rec = self._profiles[player]
	if rec then
		rec.dirty = true
	end
end

-- Сохранение. Возвращает true при успехе.
function ProfileStore:Save(player)
	local rec = self._profiles[player]
	if not rec then
		return false
	end
	if not rec.trusted then
		-- Безопасное поведение: не пишем поверх неизвестного содержимого.
		Log.Warn("data.save", "Skipped save for untrusted profile user %d", player.UserId)
		return false
	end
	local key = "Profile_" .. player.UserId
	local snapshot = rec.data
	local ok = attempt(function()
		self._store:UpdateAsync(key, function()
			return snapshot
		end)
		return true
	end, self._maxRetries, "save")
	if ok then
		rec.dirty = false
	end
	return ok
end

function ProfileStore:Release(player)
	self._profiles[player] = nil
end

-- Сейв всех профилей при закрытии сервера.
function ProfileStore:Shutdown()
	local ok = pcall(function()
		for player, rec in pairs(self._profiles) do
			if rec.trusted then
				local key = "Profile_" .. player.UserId
				local snapshot = rec.data
				attempt(function()
					self._store:UpdateAsync(key, function()
						return snapshot
					end)
					return true
				end, 2, "shutdown-save")
			end
		end
	end)
	if not ok then
		Log.Error("data.shutdown", "Shutdown save failed")
	end
end

return ProfileStore
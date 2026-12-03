--[[
	Remotes.luau
	Создание (сервер) и получение (клиент) папки RemoteEvent в ReplicatedStorage.BlackBor.Remotes.
	Имена remote'ов строго из Protocol.ClientToServer / Protocol.ServerToClient.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Protocol = require(script.Parent.Protocol)

local Remotes = {}

local FOLDER_NAME = "Remotes"

-- Сервер: создать все remotes (идемпотентно).
function Remotes.ServerCreateAll()
	local shared = ReplicatedStorage:FindFirstChild("BlackBor")
	if not shared then
		shared = Instance.new("Folder")
		shared.Name = "BlackBor"
		shared.Parent = ReplicatedStorage
	end
	local folder = shared:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = shared
	end
	local created = {}
	for name in pairs(Protocol.ClientToServer) do
		local r = folder:FindFirstChild(name)
		if not r then
			r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
		created[name] = r
	end
	for name in pairs(Protocol.ServerToClient) do
		local r = folder:FindFirstChild(name)
		if not r then
			r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
		created[name] = r
	end
	return created
end

-- Клиент: дождаться появления remotes и вернуть таблицу.
function Remotes.ClientGet(timeoutSeconds)
	local shared = ReplicatedStorage:WaitForChild("BlackBor", timeoutSeconds or 30)
	local folder = shared and shared:WaitForChild(FOLDER_NAME, timeoutSeconds or 30)
	if not folder then
		return nil
	end
	local remotes = {}
	for name in pairs(Protocol.ClientToServer) do
		remotes[name] = folder:WaitForChild(name, timeoutSeconds or 30)
	end
	for name in pairs(Protocol.ServerToClient) do
		remotes[name] = folder:WaitForChild(name, timeoutSeconds or 30)
	end
	return remotes
end

return Remotes
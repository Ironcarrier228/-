--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Services = script.Parent:WaitForChild("Services")

local PlotService = require(Services:WaitForChild("PlotService"))
local EconomyService = require(Services:WaitForChild("EconomyService"))
local BuildingService = require(Services:WaitForChild("BuildingService"))

local remotes = ReplicatedStorage:FindFirstChild("DataCenterRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "DataCenterRemotes"
	remotes.Parent = ReplicatedStorage
end

local function getOrCreateRemote(className: string, name: string): Instance
	local existing = remotes:FindFirstChild(name)
	if existing and existing.ClassName == className then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = remotes
	return remote
end

local placeRequest = getOrCreateRemote("RemoteFunction", "PlaceRequest") :: RemoteFunction
local stateRequest = getOrCreateRemote("RemoteFunction", "StateRequest") :: RemoteFunction
local feedbackEvent = getOrCreateRemote("RemoteEvent", "Feedback") :: RemoteEvent

PlotService.Init()
BuildingService.Init(PlotService, EconomyService)

local function setupPlayer(player: Player)
	EconomyService.InitializePlayer(player)
	local assigned, reason = PlotService.Assign(player)
	if not assigned then
		player:SetAttribute("PlotError", reason)
	end
end

placeRequest.OnServerInvoke = function(player: Player, itemId: any, position: any, rotation: any)
	local ok, message = BuildingService.Place(player, itemId, position, rotation)
	local state = BuildingService.GetState(player)
	feedbackEvent:FireClient(player, ok, message, state)
	return ok, message, state
end

stateRequest.OnServerInvoke = function(player: Player)
	return BuildingService.GetState(player)
end

Players.PlayerAdded:Connect(setupPlayer)
Players.PlayerRemoving:Connect(function(player)
	PlotService.Release(player)
	EconomyService.RemovePlayer(player)
	BuildingService.RemovePlayer(player)
end)
for _, player in Players:GetPlayers() do
	task.spawn(setupPlayer, player)
end

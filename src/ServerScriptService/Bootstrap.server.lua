--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Services = script.Parent:WaitForChild("Services")

local PlotService = require(Services:WaitForChild("PlotService"))
local DataService = require(Services:WaitForChild("DataService"))
local EconomyService = require(Services:WaitForChild("EconomyService"))
local ResearchService = require(Services:WaitForChild("ResearchService"))
local EmployeeService = require(Services:WaitForChild("EmployeeService"))
local BuildingService = require(Services:WaitForChild("BuildingService"))
local ContractService = require(Services:WaitForChild("ContractService"))
local EventService = require(Services:WaitForChild("EventService"))
local ActionService = require(Services:WaitForChild("ActionService"))
local SimulationService = require(Services:WaitForChild("SimulationService"))
local AutoBuildService = require(Services:WaitForChild("AutoBuildService"))

local remotes = ReplicatedStorage:FindFirstChild("DataCenterRemotes")
if not remotes or not remotes:IsA("Folder") then
	if remotes then remotes:Destroy() end
	remotes = Instance.new("Folder")
	remotes.Name = "DataCenterRemotes"
	remotes.Parent = ReplicatedStorage
end

local function getOrCreateRemote(className: string, name: string): Instance
	local existing = remotes:FindFirstChild(name)
	if existing and existing.ClassName == className then return existing end
	if existing then existing:Destroy() end
	local remote = Instance.new(className)
	remote.Name = name
	remote.Parent = remotes
	return remote
end

local placeRequest = getOrCreateRemote("RemoteFunction", "PlaceRequest") :: RemoteFunction
local stateRequest = getOrCreateRemote("RemoteFunction", "StateRequest") :: RemoteFunction
local actionRequest = getOrCreateRemote("RemoteFunction", "ActionRequest") :: RemoteFunction
local feedbackEvent = getOrCreateRemote("RemoteEvent", "Feedback") :: RemoteEvent
local placeRequestCache: {[number]: {[string]: {Ok: boolean, Message: string, ExpiresAt: number}}} = {}
local autoBuildPreview = getOrCreateRemote("RemoteFunction", "AutoBuildPreview") :: RemoteFunction
local autoBuildConfirm = getOrCreateRemote("RemoteFunction", "AutoBuildConfirm") :: RemoteFunction
local autoBuildProgress = getOrCreateRemote("RemoteEvent", "AutoBuildProgress") :: RemoteEvent

PlotService.Init()
EconomyService.Init(DataService)
ResearchService.Init(EconomyService)
EmployeeService.Init(EconomyService)
ContractService.Init(EconomyService)
EventService.Init(EconomyService, ContractService)
BuildingService.Init(PlotService, EconomyService, DataService, ResearchService)
ActionService.Init({
	BuildingService = BuildingService,
	ContractService = ContractService,
	ResearchService = ResearchService,
	EmployeeService = EmployeeService,
	EconomyService = EconomyService,
})
SimulationService.Init({
	BuildingService = BuildingService,
	EconomyService = EconomyService,
	ContractService = ContractService,
	ResearchService = ResearchService,
	EmployeeService = EmployeeService,
	EventService = EventService,
	DataService = DataService,
})
AutoBuildService.Init({
	BuildingService = BuildingService,
	EconomyService = EconomyService,
	DataService = DataService,
	ResearchService = ResearchService,
	EmployeeService = EmployeeService,
	SimulationService = SimulationService,
	ProgressRemote = autoBuildProgress,
	FeedbackRemote = feedbackEvent,
})
DataService.StartAutosave()
SimulationService.Start()

local function setupPlayer(player: Player)
	DataService.LoadPlayer(player)
	EconomyService.InitializePlayer(player)
	local assigned, reason = PlotService.Assign(player)
	if not assigned then
		player:SetAttribute("PlotError", reason)
	else
		BuildingService.Restore(player)
	end
end

placeRequest.OnServerInvoke = function(player: Player, itemId: any, position: any, rotation: any, targetRack: any, requestId: any)
	if typeof(requestId) ~= "string" or #requestId < 16 or #requestId > 64 then
		return false, "Invalid placement request token.", SimulationService.GetState(player)
	end
	local cache = placeRequestCache[player.UserId] or {}
	placeRequestCache[player.UserId] = cache
	for key, result in cache do if os.clock() > result.ExpiresAt then cache[key] = nil end end
	local previous = cache[requestId]
	if previous then return previous.Ok, previous.Message, SimulationService.GetState(player) end
	local ok, message = BuildingService.Place(player, itemId, position, rotation, targetRack)
	cache[requestId] = { Ok = ok, Message = tostring(message), ExpiresAt = os.clock() + 120 }
	local count = 0
	for _ in cache do count += 1 end
	if count > 64 then
		local oldestKey: string? = nil
		local oldestTime: number? = nil
		for key, result in cache do if not oldestTime or result.ExpiresAt < oldestTime then oldestKey, oldestTime = key, result.ExpiresAt end end
		if oldestKey then cache[oldestKey] = nil end
	end
	local state = SimulationService.GetState(player)
	feedbackEvent:FireClient(player, ok, message, state)
	return ok, message, state
end

autoBuildPreview.OnServerInvoke = function(player: Player)
	local result, reason = AutoBuildService.CreatePreview(player)
	return result, reason
end

autoBuildConfirm.OnServerInvoke = function(player: Player, token: any)
	local ok, message = AutoBuildService.Confirm(player, token)
	local state = SimulationService.GetState(player)
	feedbackEvent:FireClient(player, ok, message, state)
	return ok, message, state
end

stateRequest.OnServerInvoke = function(player: Player)
	return SimulationService.GetState(player)
end

actionRequest.OnServerInvoke = function(player: Player, action: any, payload: any)
	local ok, message = ActionService.Handle(player, action, payload)
	local state = SimulationService.GetState(player)
	feedbackEvent:FireClient(player, ok, message, state)
	return ok, message, state
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(setupPlayer, player)
end)
Players.PlayerRemoving:Connect(function(player)
	AutoBuildService.RemovePlayer(player)
	placeRequestCache[player.UserId] = nil
	DataService.SavePlayer(player)
	PlotService.Release(player)
	EconomyService.RemovePlayer(player)
	BuildingService.RemovePlayer(player)
	ActionService.RemovePlayer(player)
	EventService.RemovePlayer(player)
	SimulationService.RemovePlayer(player)
	DataService.RemovePlayer(player)
end)
for _, player in Players:GetPlayers() do task.spawn(setupPlayer, player) end

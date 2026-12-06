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

placeRequest.OnServerInvoke = function(player: Player, itemId: any, position: any, rotation: any, targetRack: any)
	local ok, message = BuildingService.Place(player, itemId, position, rotation, targetRack)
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

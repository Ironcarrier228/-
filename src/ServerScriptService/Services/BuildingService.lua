--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BuildCatalog"))
local BuildingService = {}
local PlotService
local EconomyService
local DataService
local ResearchService
local GRID = Catalog.GridSize
local MAX_ITEMS_PER_PLOT = 40
local lastRequestAt: {[number]: number} = {}

local function snap(value: number): number
	return math.floor(value / GRID + 0.5) * GRID
end

local function makeEquipment(itemId: string, item, position: Vector3, rotation: number, ownerUserId: number): Model
	local model = Instance.new("Model")
	model.Name = itemId
	model:SetAttribute("ItemId", itemId)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("Price", item.Price)
	model:SetAttribute("Kind", item.Kind)
	local orient = CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = item.Size
	body.CFrame = orient
	body.Anchored = true
	body.Material = Enum.Material.Metal
	body.Color = item.Color
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Parent = model
	model.PrimaryPart = body

	if itemId == "Rack" then
		local door = Instance.new("Part")
		door.Name = "FrontDoor"
		door.Size = Vector3.new(item.Size.X - 0.45, item.Size.Y - 0.5, 0.12)
		door.CFrame = orient * CFrame.new(0, 0, -item.Size.Z / 2 - 0.07)
		door.Anchored = true
		door.CanCollide = false
		door.Material = Enum.Material.Glass
		door.Transparency = 0.48
		door.Color = Color3.fromRGB(46, 170, 226)
		door.Parent = model
	elseif item.Kind == "Server" then
		local readout = Instance.new("BillboardGui")
		readout.Name = "TemperatureReadout"
		readout.Size = UDim2.fromOffset(100, 25)
		readout.StudsOffset = Vector3.new(0, item.Size.Y / 2 + 0.8, 0)
		readout.Adornee = body
		readout.AlwaysOnTop = false
		readout.Parent = body
		local readoutText = Instance.new("TextLabel")
		readoutText.Name = "ReadoutText"
		readoutText.Size = UDim2.fromScale(1, 1)
		readoutText.BackgroundColor3 = Color3.fromRGB(14, 24, 35)
		readoutText.BackgroundTransparency = 0.12
		readoutText.TextColor3 = Color3.fromRGB(89, 213, 160)
		readoutText.Text = "TEMP 22°C"
		readoutText.Font = Enum.Font.GothamBold
		readoutText.TextSize = 11
		readoutText.Parent = readout
		Instance.new("UICorner", readoutText).CornerRadius = UDim.new(0, 5)
		local light = Instance.new("Part")
		light.Name = "StatusLight"
		light.Size = Vector3.new(math.min(item.Size.X - 0.2, 1.5), 0.12, 0.08)
		light.CFrame = orient * CFrame.new(0, -item.Size.Y / 2 + 0.3, -item.Size.Z / 2 - 0.05)
		light.Anchored = true
		light.CanCollide = false
		light.Material = Enum.Material.Neon
		light.Color = Color3.fromRGB(89, 220, 162)
		light.Parent = model
	end
	return model
end

local function getPlayerFolder(player: Player): Folder?
	local plot = PlotService.GetPlot(player)
	return if plot then PlotService.GetPlotFolder(plot) else nil
end

local function validPosition(value: Vector3): boolean
	return value.X == value.X and value.Y == value.Y and value.Z == value.Z
		and math.abs(value.X) < 100000 and math.abs(value.Y) < 100000 and math.abs(value.Z) < 100000
end

function BuildingService.Init(plotService, economyService, dataService, researchService)
	PlotService = plotService
	EconomyService = economyService
	DataService = dataService
	ResearchService = researchService
end

function BuildingService.GetPlacedItems(player: Player)
	local result = {}
	local folder = getPlayerFolder(player)
	if not folder then return result end
	for _, object in folder:GetChildren() do
		local itemId = object:GetAttribute("ItemId")
		local spec = Catalog.Items[itemId]
		if spec then table.insert(result, { ItemId = itemId, Spec = spec, Instance = object }) end
	end
	return result
end

function BuildingService.Restore(player: Player)
	local profile = DataService.GetProfile(player)
	local plot = PlotService.GetPlot(player)
	local folder = plot and PlotService.GetPlotFolder(plot)
	if not profile or not plot or not folder then return end
	folder:ClearAllChildren()
	local originX = plot:GetAttribute("OriginX")
	local originZ = plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return end
	local accepted = {}
	for _, saved in profile.Items do
		local item = typeof(saved) == "table" and Catalog.Items[saved.ItemId]
		if item and #accepted < MAX_ITEMS_PER_PLOT and typeof(saved.X) == "number" and typeof(saved.Z) == "number" then
			local x, z = snap(saved.X), snap(saved.Z)
			local rotation = (math.floor((tonumber(saved.Rotation) or 0) / 90 + 0.5) * 90) % 360
			local position = Vector3.new(originX + x, 0.5 + item.Size.Y / 2, originZ + z)
			local model = makeEquipment(saved.ItemId, item, position, rotation, player.UserId)
			model.Parent = folder
			table.insert(accepted, { ItemId = saved.ItemId, X = x, Z = z, Rotation = rotation })
		end
	end
	profile.Items = accepted
	DataService.MarkDirty(player)
end

function BuildingService.Place(player: Player, itemId: any, requestedPosition: any, requestedRotation: any)
	local now = os.clock()
	if now - (lastRequestAt[player.UserId] or 0) < 0.3 then return false, "Please wait before building again." end
	lastRequestAt[player.UserId] = now
	if typeof(itemId) ~= "string" or typeof(requestedPosition) ~= "Vector3" or typeof(requestedRotation) ~= "number" or not validPosition(requestedPosition) or requestedRotation ~= requestedRotation or math.abs(requestedRotation) > 100000 then
		return false, "Invalid build request."
	end
	local item = Catalog.Items[itemId]
	if not item then return false, "That item is not available." end
	local profile = DataService.GetProfile(player)
	if not profile then return false, "Your profile is not ready." end
	if not ResearchService.IsUnlocked(profile, item) then return false, "Research the required technology before installing this equipment." end
	local plot = PlotService.GetPlot(player)
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then return false, "You do not own an active plot." end
	if #profile.Items >= MAX_ITEMS_PER_PLOT then return false, "Plot build limit reached." end

	local originX, originZ = plot:GetAttribute("OriginX"), plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return false, "Plot is not ready." end
	local localX = snap(requestedPosition.X - originX)
	local localZ = snap(requestedPosition.Z - originZ)
	local rotation = (math.floor(requestedRotation / 90 + 0.5) * 90) % 360
	local position = Vector3.new(originX + localX, 0.5 + item.Size.Y / 2, originZ + localZ)
	local radians = math.rad(rotation)
	local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
	local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
	if math.abs(localX) + halfX > 25 or math.abs(localZ) + halfZ > 21 then return false, "Outside the buildable room." end
	if math.abs(requestedPosition.X - position.X) > 1.6 or math.abs(requestedPosition.Z - position.Z) > 1.6 then return false, "Placement must snap to the grid." end

	local folder = PlotService.GetPlotFolder(plot)
	if not folder then return false, "Plot storage unavailable." end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { folder }
	local boundsSize = item.Size - Vector3.new(0.08, 0.08, 0.08)
	if #workspace:GetPartBoundsInBox(CFrame.new(position) * CFrame.Angles(0, radians, 0), boundsSize, params) > 0 then
		return false, "That spot is occupied. Choose a free grid square."
	end
	local paid, reason = EconomyService.TrySpend(player, item.Price)
	if not paid then return false, reason or "Purchase failed." end
	local ok, modelOrError = pcall(function()
		local model = makeEquipment(itemId, item, position, rotation, player.UserId)
		model.Parent = folder
		return model
	end)
	if not ok then
		EconomyService.Refund(player, item.Price)
		warn("[BuildingService] Placement failed: " .. tostring(modelOrError))
		return false, "Build failed safely; your cash was refunded."
	end
	table.insert(profile.Items, { ItemId = itemId, X = localX, Z = localZ, Rotation = rotation })
	DataService.MarkDirty(player)
	return true, item.Name .. " installed for $" .. tostring(item.Price) .. "."
end

function BuildingService.Sell(player: Player, object: any)
	if typeof(object) ~= "Instance" or not object:IsA("Model") then return false, "Invalid equipment." end
	if object:GetAttribute("OwnerUserId") ~= player.UserId then return false, "You do not own that equipment." end
	local profile = DataService.GetProfile(player)
	if not profile then return false, "Profile is not ready." end
	local itemId = object:GetAttribute("ItemId")
	local item = Catalog.Items[itemId]
	if not item then return false, "Equipment data not found." end
	local folder = getPlayerFolder(player)
	if not folder or object.Parent ~= folder then return false, "Equipment is not on your plot." end
	for index, saved in profile.Items do
		if saved.ItemId == itemId and object.PrimaryPart then
			local plot = PlotService.GetPlot(player)
			local originX = plot and plot:GetAttribute("OriginX") or 0
			local originZ = plot and plot:GetAttribute("OriginZ") or 0
			local x = snap(object.PrimaryPart.Position.X - originX)
			local z = snap(object.PrimaryPart.Position.Z - originZ)
			if saved.X == x and saved.Z == z then table.remove(profile.Items, index) break end
		end
	end
	object:Destroy()
	EconomyService.Credit(player, math.floor(item.Price * 0.55))
	DataService.MarkDirty(player)
	return true, "Sold " .. item.Name .. " for $" .. tostring(math.floor(item.Price * 0.55)) .. "."
end

function BuildingService.GetBasicState(player: Player)
	local profile = DataService.GetProfile(player)
	local items = BuildingService.GetPlacedItems(player)
	local racks, servers = 0, 0
	for _, entry in items do
		if entry.Spec.Kind == "Rack" then racks += 1 end
		if entry.Spec.Kind == "Server" then servers += 1 end
	end
	return { Cash = EconomyService.GetCash(player), Racks = racks, Servers = servers, Items = #items, Capacity = 0, Reputation = profile and profile.Reputation or 0, PlotName = player:GetAttribute("PlotName") or "Unassigned", MaxItems = MAX_ITEMS_PER_PLOT }
end

function BuildingService.RemovePlayer(player: Player)
	lastRequestAt[player.UserId] = nil
end

return BuildingService

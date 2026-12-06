--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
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

local function makeEquipment(itemId: string, item, position: Vector3, rotation: number, ownerUserId: number, sizeOverride: Vector3?, parentRackId: string?, rackSlot: number?): Model
	local model = Instance.new("Model")
	model.Name = itemId
	model:SetAttribute("ItemId", itemId)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("Price", item.Price)
	model:SetAttribute("Kind", item.Kind)
	model:SetAttribute("Rotation", rotation)
	if parentRackId then model:SetAttribute("ParentRackId", parentRackId) end
	if rackSlot then model:SetAttribute("RackSlot", rackSlot) end
	local size = sizeOverride or item.Size
	local orient = CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0)
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = size
	if itemId == "Rack" then
		model:SetAttribute("RackSlotCount", item.RackSlots or 6)
		body.Transparency = 1
		body.CanCollide = false
		body.CanQuery = false
	end
	body.CFrame = orient
	body.Anchored = true
	body.Material = Enum.Material.Metal
	body.Color = item.Color
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Parent = model
	model.PrimaryPart = body
	for attribute, value in {
		CPUPerformance = item.CPU or 0, RAMGB = item.RAM or 0, StorageGB = item.Storage or 0,
		PowerWatts = item.Power or 0, HeatWatts = item.Heat or 0,
		Reliability = item.Reliability or 1, NetworkMbps = item.Network or item.NetworkCapacity or 0,
	} do
		model:SetAttribute(attribute, value)
	end
	local rackDoor: Part? = nil

	if itemId == "Rack" then
		local door = Instance.new("Part")
		door.Name = "FrontDoor"
		door.Size = Vector3.new(size.X - 0.45, size.Y - 0.5, 0.12)
		door.CFrame = orient * CFrame.new(0, 0, -size.Z / 2 - 0.07)
		door.Anchored = true
		door.CanCollide = false
		door.CanQuery = false
		door.Material = Enum.Material.Glass
		door.Transparency = 0.48
		door.Color = Color3.fromRGB(46, 170, 226)
		door.Parent = model
		rackDoor = door
		for _, side in { -1, 1 } do
			local rail = Instance.new("Part")
			rail.Name = "CabinetUpright"
			rail.Size = Vector3.new(0.18, size.Y - 0.15, size.Z - 0.12)
			rail.CFrame = orient * CFrame.new(side * (size.X / 2 - 0.12), 0, 0.02)
			rail.Anchored = true
			rail.CanCollide = false
			rail.Material = Enum.Material.Metal
			rail.Color = Color3.fromRGB(35, 44, 55)
			rail.Parent = model
		end
		for slot = 1, 6 do
			local slotY = -2.2 + (slot - 1) * 0.88
			for _, side in { -1, 1 } do
				local support = Instance.new("Part")
				support.Name = "RackSlotRail"
				support.Size = Vector3.new(0.12, 0.055, 1.58)
				support.CFrame = orient * CFrame.new(side * 1.62, slotY, 0.04)
				support.Anchored = true
				support.CanCollide = false
				support.Material = Enum.Material.Metal
				support.Color = Color3.fromRGB(112, 124, 134)
				support.Parent = model
			end
		end
		for vent = 1, 10 do
			local louver = Instance.new("Part")
			louver.Name = "CabinetVentLouver"
			louver.Size = Vector3.new(2.65, 0.045, 0.035)
			louver.CFrame = orient * CFrame.new(0, -2.25 + vent * 0.44, -size.Z / 2 - 0.12)
			louver.Anchored = true
			louver.CanCollide = false
			louver.CanQuery = false
			louver.Material = Enum.Material.Metal
			louver.Color = Color3.fromRGB(30, 41, 52)
			louver.Parent = model
		end
	elseif item.Kind == "Server" then
		local readout = Instance.new("BillboardGui")
		readout.Name = "TemperatureReadout"
		readout.Size = UDim2.fromOffset(100, 25)
		readout.StudsOffset = Vector3.new(0, size.Y / 2 + 0.8, 0)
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
		light.Size = Vector3.new(math.min(size.X - 0.2, 1.5), 0.12, 0.08)
		light.CFrame = orient * CFrame.new(0, -size.Y / 2 + 0.3, -size.Z / 2 - 0.05)
		light.Anchored = true
		light.CanCollide = false
		light.Material = Enum.Material.Neon
		light.Color = Color3.fromRGB(89, 220, 162)
		light.Parent = model
	end
	local panel = rackDoor
	if not panel then
		panel = Instance.new("Part")
		panel.Name = "EquipmentServicePanel"
		panel.Size = Vector3.new(math.max(0.6, math.min(size.X - 0.2, 2.6)), math.max(0.24, math.min(size.Y * 0.22, 0.8)), 0.08)
		panel.CFrame = orient * CFrame.new(0, size.Y * 0.18, -size.Z / 2 - 0.05)
		panel.Anchored = true
		panel.CanCollide = false
		panel.Material = Enum.Material.Metal
		panel.Color = Color3.fromRGB(88, 105, 118)
		panel.Parent = model
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EquipmentInspection"
	prompt.ActionText = if itemId == "Rack" then "Open rack panel / inspect" else "Open panel / inspect"
	prompt.ObjectText = item.Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.15
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	local isOpen = false
	local closedPanelCFrame = panel.CFrame
	local TweenService = game:GetService("TweenService")
	prompt.Triggered:Connect(function(player)
		if model:GetAttribute("OwnerUserId") ~= player.UserId then return end
		isOpen = model:GetAttribute("PanelOpen") ~= true
		model:SetAttribute("PanelOpen", isOpen)
		prompt.ActionText = if isOpen then "Close panel" else if itemId == "Rack" then "Open rack panel / inspect" else "Open panel / inspect"
		local target = closedPanelCFrame * CFrame.new(0, 0, if isOpen then -0.65 else 0)
		TweenService:Create(panel, TweenInfo.new(0.22, Enum.EasingStyle.Quad), { CFrame = target }):Play()
		panel.Transparency = if isOpen then (if itemId == "Rack" then 0.72 else 0.18) else (if itemId == "Rack" then 0.48 else 0)
		player:SetAttribute("InspectionItemId", itemId)
		player:SetAttribute("InspectionRevision", (player:GetAttribute("InspectionRevision") or 0) + 1)
	end)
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
	for _, object in folder:GetDescendants() do
		if object:IsA("Model") then
			local itemId = object:GetAttribute("ItemId")
			local spec = Catalog.Items[itemId]
			if spec then table.insert(result, { ItemId = itemId, Spec = spec, Instance = object }) end
		end
	end
	return result
end

local function rackPosition(rack: Model, slot: number): (Vector3, number)
	local rackFrame = rack.PrimaryPart and rack.PrimaryPart.CFrame
	if not rackFrame then return Vector3.zero, 0 end
	local rotation = tonumber(rack:GetAttribute("Rotation")) or 0
	return (rackFrame * CFrame.new(0, -2.2 + (slot - 1) * 0.88, -0.12)).Position, rotation
end

local function overlapsInstalledObject(folder: Folder, item, position: Vector3, rotation: number): boolean
	local candidateYaw = math.rad(rotation)
	for _, existing in folder:GetChildren() do
		if existing:IsA("Model") and existing.PrimaryPart then
			local boxCFrame, boxSize = existing:GetBoundingBox()
			local localPosition = boxCFrame:PointToObjectSpace(position)
			local _, existingYaw, _ = boxCFrame:ToOrientation()
			local relativeYaw = candidateYaw - existingYaw
			local halfX = (math.abs(math.cos(relativeYaw)) * item.Size.X + math.abs(math.sin(relativeYaw)) * item.Size.Z) / 2
			local halfZ = (math.abs(math.sin(relativeYaw)) * item.Size.X + math.abs(math.cos(relativeYaw)) * item.Size.Z) / 2
			if math.abs(localPosition.X) < halfX + boxSize.X / 2
				and math.abs(localPosition.Z) < halfZ + boxSize.Z / 2
				and math.abs(localPosition.Y) < item.Size.Y / 2 + boxSize.Y / 2 then
				return true
			end
		end
	end
	return false
end

local function insideFixtureClearance(item, localX: number, localZ: number, rotation: number): boolean
	local radians = math.rad(rotation)
	local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
	local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
	local fixtures = {
		{ X = -12, Z = -20.4, HalfX = 3.5, HalfZ = 1.1, CenterY = 4.5, HalfY = 4 },
		{ X = 12, Z = -20.4, HalfX = 3.5, HalfZ = 1.1, CenterY = 4.5, HalfY = 4 },
		{ X = 24.6, Z = -13, HalfX = 0.6, HalfZ = 2.5, CenterY = 4.5, HalfY = 3.5 },
		{ X = 0, Z = 21.4, HalfX = 4, HalfZ = 0.7, CenterY = 6.5, HalfY = 6 },
	}
	local itemCenterY = 0.5 + item.Size.Y / 2
	for _, fixture in fixtures do
		if math.abs(localX - fixture.X) < halfX + fixture.HalfX
			and math.abs(localZ - fixture.Z) < halfZ + fixture.HalfZ
			and math.abs(itemCenterY - fixture.CenterY) < item.Size.Y / 2 + fixture.HalfY then
			return true
		end
	end
	return false
end

local getFreeSlot: (any, string, number) -> number?

local function overlapsReservation(item, position: Vector3, rotation: number, reservations: {any}): boolean
	local radians = math.rad(rotation)
	local candidateHalfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
	local candidateHalfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
	for _, reserved in reservations do
		local reservedSpec = Catalog.Items[reserved.ItemId]
		if reservedSpec then
			local reservedYaw = math.rad(reserved.Rotation or 0)
			local reservedHalfX = (math.abs(math.cos(reservedYaw)) * reservedSpec.Size.X + math.abs(math.sin(reservedYaw)) * reservedSpec.Size.Z) / 2
			local reservedHalfZ = (math.abs(math.sin(reservedYaw)) * reservedSpec.Size.X + math.abs(math.cos(reservedYaw)) * reservedSpec.Size.Z) / 2
			if math.abs(position.X - reserved.Position.X) < candidateHalfX + reservedHalfX
				and math.abs(position.Z - reserved.Position.Z) < candidateHalfZ + reservedHalfZ
				and math.abs(position.Y - reserved.Position.Y) < item.Size.Y / 2 + reservedSpec.Size.Y / 2 then
				return true
			end
		end
	end
	return false
end

function BuildingService.FindFreePosition(player: Player, itemId: string, rotation: number?, reservations: {any}?)
	local item = Catalog.Items[itemId]
	local plot = PlotService.GetPlot(player)
	local folder = getPlayerFolder(player)
	if not item or item.Kind == "Server" or not plot or not folder then return nil end
	local originX, originZ = plot:GetAttribute("OriginX"), plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return nil end
	local safeRotation = (math.floor((rotation or 0) / 90 + 0.5) * 90) % 360
	local reserved = reservations or {}
	for z = -18, 18, GRID do
		for x = -22, 22, GRID do
			local position = Vector3.new(originX + x, 0.5 + item.Size.Y / 2, originZ + z)
			local radians = math.rad(safeRotation)
			local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
			local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
			if math.abs(x) + halfX <= 25 and math.abs(z) + halfZ <= 21
				and not insideFixtureClearance(item, x, z, safeRotation)
				and not overlapsInstalledObject(folder, item, position, safeRotation)
				and not overlapsReservation(item, position, safeRotation, reserved) then
				return position, safeRotation
			end
		end
	end
	return nil
end

function BuildingService.GetRackInventory(player: Player)
	local profile = DataService.GetProfile(player)
	local folder = getPlayerFolder(player)
	local result = {}
	if not profile or not folder then return result end
	for _, object in folder:GetChildren() do
		if object:IsA("Model") and object:GetAttribute("ItemId") == "Rack" then
			local rackId = object:GetAttribute("RackId")
			if typeof(rackId) == "string" then
				local freeSlot = getFreeSlot(profile, rackId, object:GetAttribute("RackSlotCount") or 6)
				local used = 0
				for _, record in profile.Items do if record.ParentRackId == rackId then used += 1 end end
				table.insert(result, { Rack = object, RackId = rackId, FreeSlot = freeSlot, FreeSlots = math.max(0, (object:GetAttribute("RackSlotCount") or 6) - used) })
			end
		end
	end
	return result
end

function BuildingService.GetOpenRackSlot(player: Player, rack: Model): (Vector3?, number?)
	local profile = DataService.GetProfile(player)
	if not profile or rack:GetAttribute("OwnerUserId") ~= player.UserId then return nil, nil end
	local rackId = rack:GetAttribute("RackId")
	if typeof(rackId) ~= "string" then return nil, nil end
	local slot = getFreeSlot(profile, rackId, rack:GetAttribute("RackSlotCount") or 6)
	if not slot then return nil, nil end
	local position = rackPosition(rack, slot)
	return position, slot
end

function BuildingService.SetRackPanelOpen(player: Player, rack: Model, isOpen: boolean): boolean
	if rack:GetAttribute("ItemId") ~= "Rack" or rack:GetAttribute("OwnerUserId") ~= player.UserId then return false end
	local door = rack:FindFirstChild("FrontDoor")
	local body = rack.PrimaryPart
	if not door or not door:IsA("BasePart") or not body then return false end
	local closed = body.CFrame * CFrame.new(0, 0, -body.Size.Z / 2 - 0.07)
	door.CFrame = closed * CFrame.new(0, 0, if isOpen then -0.65 else 0)
	door.Transparency = if isOpen then 0.72 else 0.48
	rack:SetAttribute("PanelOpen", isOpen)
	return true
end

getFreeSlot = function(profile, rackId: string, slotCount: number): number?
	local used = {}
	for _, saved in profile.Items do
		if saved.ParentRackId == rackId and typeof(saved.RackSlot) == "number" then used[saved.RackSlot] = true end
	end
	for slot = 1, slotCount do
		if not used[slot] then return slot end
	end
	return nil
end

function BuildingService.Restore(player: Player)
	local profile = DataService.GetProfile(player)
	local plot = PlotService.GetPlot(player)
	local folder = plot and PlotService.GetPlotFolder(plot)
	if not profile or not plot or not folder then return end
	folder:ClearAllChildren()
	local originX, originZ = plot:GetAttribute("OriginX"), plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return end
	local accepted = {}
	local rackById: {[string]: Model} = {}
	local usedSlots: {[string]: {[number]: boolean}} = {}
	for _, saved in profile.Items do
		local item = typeof(saved) == "table" and Catalog.Items[saved.ItemId]
		if item and item.Kind ~= "Server" and #accepted < MAX_ITEMS_PER_PLOT and typeof(saved.X) == "number" and typeof(saved.Z) == "number" then
			local x, z = snap(saved.X), snap(saved.Z)
			local rotation = (math.floor((tonumber(saved.Rotation) or 0) / 90 + 0.5) * 90) % 360
			local position = Vector3.new(originX + x, 0.5 + item.Size.Y / 2, originZ + z)
			local model = makeEquipment(saved.ItemId, item, position, rotation, player.UserId)
			if item.Kind == "Rack" then
				local rackId = if typeof(saved.RackId) == "string" then saved.RackId else HttpService:GenerateGUID(false)
				model:SetAttribute("RackId", rackId)
				rackById[rackId] = model
				table.insert(accepted, { ItemId = saved.ItemId, X = x, Z = z, Rotation = rotation, RackId = rackId })
			else
				table.insert(accepted, { ItemId = saved.ItemId, X = x, Z = z, Rotation = rotation })
			end
			model.Parent = folder
		end
	end
	for _, saved in profile.Items do
		local item = typeof(saved) == "table" and Catalog.Items[saved.ItemId]
		if item and item.Kind == "Server" and #accepted < MAX_ITEMS_PER_PLOT then
			local rack = typeof(saved.ParentRackId) == "string" and rackById[saved.ParentRackId] or nil
			local slot = tonumber(saved.RackSlot)
			if rack and slot and slot >= 1 and slot <= (item.RackSlots or 6) and not (usedSlots[saved.ParentRackId] and usedSlots[saved.ParentRackId][slot]) then
				local position, rotation = rackPosition(rack, slot)
				local server = makeEquipment(saved.ItemId, item, position, rotation, player.UserId, item.RackSize, saved.ParentRackId, slot)
				server.Parent = rack
				usedSlots[saved.ParentRackId] = usedSlots[saved.ParentRackId] or {}
				usedSlots[saved.ParentRackId][slot] = true
				rack:SetAttribute("InstalledServers", (rack:GetAttribute("InstalledServers") or 0) + 1)
				table.insert(accepted, { ItemId = saved.ItemId, ParentRackId = saved.ParentRackId, RackSlot = slot })
			elseif not saved.ParentRackId and typeof(saved.X) == "number" and typeof(saved.Z) == "number" then
				-- Migrate legacy Phase 01 servers that were placed on the floor.
				local x, z = snap(saved.X), snap(saved.Z)
				local rotation = (math.floor((tonumber(saved.Rotation) or 0) / 90 + 0.5) * 90) % 360
				local model = makeEquipment(saved.ItemId, item, Vector3.new(originX + x, 0.5 + item.Size.Y / 2, originZ + z), rotation, player.UserId)
				model.Parent = folder
				table.insert(accepted, { ItemId = saved.ItemId, X = x, Z = z, Rotation = rotation })
			end
		end
	end
	profile.Items = accepted
	DataService.MarkDirty(player)
end

local function placeInternal(player: Player, itemId: any, requestedPosition: any, requestedRotation: any, targetRack: any, bypassRateLimit: boolean, prepaid: boolean)
	local now = os.clock()
	if not bypassRateLimit and player:GetAttribute("AutoBuilding") == true then return false, "Automatic construction is in progress." end
	if not bypassRateLimit and now - (lastRequestAt[player.UserId] or 0) < 0.3 then return false, "Please wait before building again." end
	if not bypassRateLimit then lastRequestAt[player.UserId] = now end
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
	local folder = PlotService.GetPlotFolder(plot)
	if not folder then return false, "Plot storage unavailable." end

	local position: Vector3
	local rotation = 0
	local localX, localZ = 0, 0
	local rackId: string? = nil
	local rackSlot: number? = nil
	local rack: Model? = nil
	if item.Kind == "Server" then
		if typeof(targetRack) ~= "Instance" or not targetRack:IsA("Model") or targetRack:GetAttribute("ItemId") ~= "Rack" then
			return false, "Servers must be installed in a server rack."
		end
		if targetRack.Parent ~= folder or targetRack:GetAttribute("OwnerUserId") ~= player.UserId then return false, "That rack is not on your plot." end
		if targetRack:GetAttribute("PanelOpen") ~= true then return false, "Open the rack front panel with E before installing a server." end
		rackId = targetRack:GetAttribute("RackId")
		if typeof(rackId) ~= "string" then return false, "Rack identity is invalid." end
		rackSlot = getFreeSlot(profile, rackId, targetRack:GetAttribute("RackSlotCount") or 6)
		if not rackSlot then return false, "This rack is full; install servers in another rack." end
		position, rotation = rackPosition(targetRack, rackSlot)
		rack = targetRack
		if (requestedPosition - position).Magnitude > 0.35 then return false, "Target the current open slot preview in the selected rack." end
	else
		local originX, originZ = plot:GetAttribute("OriginX"), plot:GetAttribute("OriginZ")
		if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return false, "Plot is not ready." end
		localX = snap(requestedPosition.X - originX)
		localZ = snap(requestedPosition.Z - originZ)
		rotation = (math.floor(requestedRotation / 90 + 0.5) * 90) % 360
		position = Vector3.new(originX + localX, 0.5 + item.Size.Y / 2, originZ + localZ)
		local radians = math.rad(rotation)
		local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
		local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
		if math.abs(localX) + halfX > 25 or math.abs(localZ) + halfZ > 21 then return false, "Outside the buildable room." end
		if insideFixtureClearance(item, localX, localZ, rotation) then return false, "Keep clear of the access door, cooling units and electrical board." end
		if math.abs(requestedPosition.X - position.X) > 1.6 or math.abs(requestedPosition.Z - position.Z) > 1.6 then return false, "Placement must snap to the grid." end
		if overlapsInstalledObject(folder, item, position, rotation) then return false, "That spot is occupied. Choose a free grid square." end
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { folder }
		local boundsSize = item.Size - Vector3.new(0.08, 0.08, 0.08)
		if #workspace:GetPartBoundsInBox(CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0), boundsSize, params) > 0 then
			return false, "That spot is occupied. Choose a free grid square."
		end
	end

	if not prepaid then
		local paid, reason = EconomyService.TrySpend(player, item.Price)
		if not paid then return false, reason or "Purchase failed." end
	end
	local ok, modelOrError = pcall(function()
		local mountSize = if item.Kind == "Server" then item.RackSize else nil
		local model = makeEquipment(itemId, item, position, rotation, player.UserId, mountSize, rackId, rackSlot)
		if item.Kind == "Rack" then
			local newRackId = HttpService:GenerateGUID(false)
			model:SetAttribute("RackId", newRackId)
			model.Parent = folder
			table.insert(profile.Items, { ItemId = itemId, X = localX, Z = localZ, Rotation = rotation, RackId = newRackId })
		elseif rack then
			model.Parent = rack
			rack:SetAttribute("InstalledServers", (rack:GetAttribute("InstalledServers") or 0) + 1)
			table.insert(profile.Items, { ItemId = itemId, ParentRackId = rackId, RackSlot = rackSlot })
		else
			model.Parent = folder
			table.insert(profile.Items, { ItemId = itemId, X = localX, Z = localZ, Rotation = rotation })
		end
		return model
	end)
	if not ok then
		if not prepaid then EconomyService.RollbackSpend(player, item.Price) end
		warn("[BuildingService] Placement failed: " .. tostring(modelOrError))
		return false, "Build failed safely; your cash was refunded."
	end
	DataService.MarkDirty(player)
	return true, item.Name .. " installed for $" .. tostring(item.Price) .. ".", modelOrError
end

function BuildingService.Place(player: Player, itemId: any, requestedPosition: any, requestedRotation: any, targetRack: any)
	return placeInternal(player, itemId, requestedPosition, requestedRotation, targetRack, false, false)
end

function BuildingService.PlacePlanned(player: Player, itemId: any, requestedPosition: any, requestedRotation: any, targetRack: any, prepaid: boolean?)
	return placeInternal(player, itemId, requestedPosition, requestedRotation, targetRack, true, prepaid == true)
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
	if not folder then return false, "Plot is not active." end
	local root = object
	while root.Parent and root.Parent ~= folder do root = root.Parent :: Model end
	if not folder or root.Parent ~= folder then return false, "Equipment is not on your plot." end
	local rackId = object:GetAttribute("RackId")
	if item.Kind == "Rack" then
		for _, saved in profile.Items do
			if saved.ParentRackId == rackId then return false, "Remove all installed servers before selling this rack." end
		end
	end
	local removeIndex: number? = nil
	for index, saved in profile.Items do
		if item.Kind == "Server" and object:GetAttribute("ParentRackId") then
			if saved.ParentRackId == object:GetAttribute("ParentRackId") and saved.RackSlot == object:GetAttribute("RackSlot") and saved.ItemId == itemId then removeIndex = index break end
		elseif item.Kind == "Rack" then
			if saved.RackId == rackId and saved.ItemId == itemId then removeIndex = index break end
		elseif saved.ItemId == itemId and object.PrimaryPart then
			local plot = PlotService.GetPlot(player)
			local originX = plot and plot:GetAttribute("OriginX") or 0
			local originZ = plot and plot:GetAttribute("OriginZ") or 0
			local x = snap(object.PrimaryPart.Position.X - originX)
			local z = snap(object.PrimaryPart.Position.Z - originZ)
			if saved.X == x and saved.Z == z then removeIndex = index break end
		end
	end
	if not removeIndex then return false, "Saved equipment record not found; sale cancelled." end
	local parentRackId = object:GetAttribute("ParentRackId")
	table.remove(profile.Items, removeIndex)
	if typeof(parentRackId) == "string" then
		local rackParent = object.Parent
		if rackParent and rackParent:IsA("Model") then rackParent:SetAttribute("InstalledServers", math.max(0, (rackParent:GetAttribute("InstalledServers") or 1) - 1)) end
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

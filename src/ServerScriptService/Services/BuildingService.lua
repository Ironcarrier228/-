--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Catalog = require(Shared:WaitForChild("BuildCatalog"))

local BuildingService = {}
local PlotService
local EconomyService
local GRID = Catalog.GridSize
local MAX_ITEMS_PER_PLOT = 40
local lastRequestAt: {[number]: number} = {}

local function snap(value: number): number
	return math.floor(value / GRID + 0.5) * GRID
end

local function validNumber(value: number): boolean
	return value == value and math.abs(value) < 100000
end

local function itemCount(plot: Model): number
	local folder = PlotService.GetPlotFolder(plot)
	return folder and #folder:GetChildren() or 0
end

local function makeEquipment(itemId: string, item, position: Vector3, rotation: number, ownerUserId: number): Model
	local model = Instance.new("Model")
	model.Name = itemId
	model:SetAttribute("ItemId", itemId)
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("Price", item.Price)
	model:SetAttribute("Kind", item.Kind)
	local orient = CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0)

	local base = Instance.new("Part")
	base.Name = "Body"
	base.Size = item.Size
	base.CFrame = orient
	base.Anchored = true
	base.Material = Enum.Material.Metal
	base.Color = item.Color
	base.TopSurface = Enum.SurfaceType.Smooth
	base.BottomSurface = Enum.SurfaceType.Smooth
	base.Parent = model
	model.PrimaryPart = base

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
		for rail = -1, 1 do
			local stripe = Instance.new("Part")
			stripe.Name = "StatusRail"
			stripe.Size = Vector3.new(0.08, item.Size.Y - 0.7, 0.08)
			stripe.CFrame = orient * CFrame.new(rail * 1.4, 0, -item.Size.Z / 2 - 0.15)
			stripe.Anchored = true
			stripe.CanCollide = false
			stripe.Material = Enum.Material.Neon
			stripe.Color = Color3.fromRGB(57, 203, 255)
			stripe.Parent = model
		end
	elseif itemId == "EntryServer" then
		local face = Instance.new("Part")
		face.Name = "FrontPanel"
		face.Size = Vector3.new(item.Size.X - 0.25, 0.22, 0.08)
		face.CFrame = orient * CFrame.new(0, 0.55, -item.Size.Z / 2 - 0.05)
		face.Anchored = true
		face.CanCollide = false
		face.Material = Enum.Material.Neon
		face.Color = Color3.fromRGB(95, 221, 255)
		face.Parent = model
	end
	return model
end

function BuildingService.Init(plotService, economyService)
	PlotService = plotService
	EconomyService = economyService
end

function BuildingService.GetState(player: Player)
	local plot = PlotService.GetPlot(player)
	local cash = EconomyService.GetCash(player)
	local racks = 0
	local servers = 0
	local used = 0
	if plot then
		local folder = PlotService.GetPlotFolder(plot)
		if folder then
			for _, object in folder:GetChildren() do
				used += 1
				if object:GetAttribute("ItemId") == "Rack" then
					racks += 1
				elseif object:GetAttribute("ItemId") == "EntryServer" then
					servers += 1
				end
			end
		end
	end
	return {
		Cash = cash,
		Racks = racks,
		Servers = servers,
		Items = used,
		Capacity = servers * 100,
		PlotName = plot and plot.Name or "Unassigned",
		MaxItems = MAX_ITEMS_PER_PLOT,
	}
end

function BuildingService.Place(player: Player, itemId: any, requestedPosition: any, requestedRotation: any)
	local now = os.clock()
	local last = lastRequestAt[player.UserId] or 0
	if now - last < 0.3 then
		return false, "Please wait a moment before building again."
	end
	lastRequestAt[player.UserId] = now

	if typeof(itemId) ~= "string" or typeof(requestedPosition) ~= "Vector3" or typeof(requestedRotation) ~= "number" then
		return false, "Invalid build request."
	end
	local item = Catalog.Items[itemId]
	if not item then
		return false, "That item is not available in the build catalog."
	end
	if not validNumber(requestedPosition.X) or not validNumber(requestedPosition.Y) or not validNumber(requestedPosition.Z) then
		return false, "Invalid placement coordinates."
	end
	local rotation = math.floor(requestedRotation / 90 + 0.5) * 90 % 360
	if rotation ~= 0 and rotation ~= 90 and rotation ~= 180 and rotation ~= 270 then
		return false, "Invalid rotation."
	end

	local plot = PlotService.GetPlot(player)
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return false, "You do not own an active plot."
	end
	if itemCount(plot) >= MAX_ITEMS_PER_PLOT then
		return false, "Plot build limit reached."
	end
	local originX = plot:GetAttribute("OriginX")
	local originZ = plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then
		return false, "Your plot is not ready yet."
	end

	local localX = snap(requestedPosition.X - originX)
	local localZ = snap(requestedPosition.Z - originZ)
	local floorY = 0.5
	local placementPosition = Vector3.new(originX + localX, floorY + item.Size.Y / 2, originZ + localZ)
	local radians = math.rad(rotation)
	local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
	local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
	local roomWidth = 52
	local roomDepth = 44
	if math.abs(localX) + halfX > roomWidth / 2 - 1 or math.abs(localZ) + halfZ > roomDepth / 2 - 1 then
		return false, "That placement is outside the buildable room."
	end
	if math.abs(requestedPosition.X - placementPosition.X) > 1.6 or math.abs(requestedPosition.Z - placementPosition.Z) > 1.6 then
		return false, "Placement must snap to the build grid."
	end

	local folder = PlotService.GetPlotFolder(plot)
	if not folder then
		return false, "Plot storage is unavailable."
	end
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { folder }
	local occupied = workspace:GetPartBoundsInBox(
		CFrame.new(placementPosition) * CFrame.Angles(0, radians, 0),
		item.Size - Vector3.new(0.08, 0.08, 0.08),
		overlapParams
	)
	if #occupied > 0 then
		return false, "That spot is occupied. Choose another grid square."
	end

	local spent, reason = EconomyService.TrySpend(player, item.Price)
	if not spent then
		return false, reason or "Purchase failed."
	end
	local success, createdOrError = pcall(function()
		local model = makeEquipment(itemId, item, placementPosition, rotation, player.UserId)
		model.Parent = folder
		return model
	end)
	if not success then
		EconomyService.Refund(player, item.Price)
		warn("Failed to place equipment for " .. player.Name .. ": " .. tostring(createdOrError))
		return false, "Build failed safely; your cash was refunded."
	end
	return true, item.Name .. " installed for $" .. tostring(item.Price) .. "."
end

function BuildingService.RemovePlayer(player: Player)
	lastRequestAt[player.UserId] = nil
end

return BuildingService

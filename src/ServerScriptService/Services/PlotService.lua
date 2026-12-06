--!strict
local Players = game:GetService("Players")

local PlotService = {}
local plotsByUserId: {[number]: Model} = {}
local plotList: {Model} = {}
local plotFolder: Folder

local PLOT_SIZE = 64
local ROOM_WIDTH = 52
local ROOM_DEPTH = 44
local WALL_HEIGHT = 16

local function makePart(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Anchored = true
	part.Material = material
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildPlot(index: number): Model
	local model = Instance.new("Model")
	model.Name = string.format("Plot_%02d", index)
	model:SetAttribute("PlotIndex", index)
	local row = math.floor((index - 1) / 2)
	local column = (index - 1) % 2
	local originX = (column - 0.5) * (PLOT_SIZE + 14)
	local originZ = (row - 0.5) * (PLOT_SIZE + 14)
	model:SetAttribute("OriginX", originX)
	model:SetAttribute("OriginZ", originZ)

	local floor = makePart(model, "Floor", Vector3.new(ROOM_WIDTH, 1, ROOM_DEPTH), CFrame.new(originX, 0, originZ), Color3.fromRGB(42, 49, 60), Enum.Material.Concrete)
	floor:SetAttribute("IsPlotFloor", true)
	model.PrimaryPart = floor

	local wallColor = Color3.fromRGB(76, 87, 101)
	local wallY = WALL_HEIGHT / 2 + 0.5
	makePart(model, "NorthWall", Vector3.new(ROOM_WIDTH, WALL_HEIGHT, 1), CFrame.new(originX, wallY, originZ - ROOM_DEPTH / 2), wallColor, Enum.Material.Metal)
	makePart(model, "SouthWall", Vector3.new(ROOM_WIDTH, WALL_HEIGHT, 1), CFrame.new(originX, wallY, originZ + ROOM_DEPTH / 2), wallColor, Enum.Material.Metal)
	makePart(model, "WestWall", Vector3.new(1, WALL_HEIGHT, ROOM_DEPTH), CFrame.new(originX - ROOM_WIDTH / 2, wallY, originZ), wallColor, Enum.Material.Metal)
	makePart(model, "EastWall", Vector3.new(1, WALL_HEIGHT, ROOM_DEPTH), CFrame.new(originX + ROOM_WIDTH / 2, wallY, originZ), wallColor, Enum.Material.Metal)

	local items = Instance.new("Folder")
	items.Name = "PlacedItems"
	items.Parent = model

	local spawn = Instance.new("Part")
	spawn.Name = "SpawnPoint"
	spawn.Size = Vector3.new(2, 1, 2)
	spawn.CFrame = CFrame.new(originX, 2, originZ + ROOM_DEPTH / 2 - 5)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Parent = model

	local signPost = makePart(model, "OwnerSign", Vector3.new(7, 4, 0.5), CFrame.new(originX, 3, originZ + ROOM_DEPTH / 2 + 1), Color3.fromRGB(18, 29, 43), Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 35
	gui.Parent = signPost
	local label = Instance.new("TextLabel")
	label.Name = "OwnerLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = "AVAILABLE PLOT"
	label.TextColor3 = Color3.fromRGB(80, 190, 255)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
	model:SetAttribute("OwnerLabelPath", "OwnerSign")
	model.Parent = plotFolder
	return model
end

function PlotService.Init()
	local existing = workspace:FindFirstChild("DataCenterPlots")
	if existing and existing:IsA("Folder") then
		plotFolder = existing
	else
		if existing then existing:Destroy() end
		plotFolder = Instance.new("Folder")
		plotFolder.Name = "DataCenterPlots"
		plotFolder.Parent = workspace
	end
	for _, child in plotFolder:GetChildren() do
		child:Destroy()
	end
	table.clear(plotList)
	for index = 1, 4 do
		table.insert(plotList, buildPlot(index))
	end
end

function PlotService.GetPlot(player: Player): Model?
	return plotsByUserId[player.UserId]
end

function PlotService.GetPlotFolder(plot: Model): Folder?
	local folder = plot:FindFirstChild("PlacedItems")
	if folder and folder:IsA("Folder") then
		return folder
	end
	return nil
end

local function updateSign(plot: Model, text: string)
	local sign = plot:FindFirstChild("OwnerSign")
	local surface = sign and sign:FindFirstChildOfClass("SurfaceGui")
	local label = surface and surface:FindFirstChild("OwnerLabel")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

local function teleportCharacter(player: Player, character: Model)
	local plot = plotsByUserId[player.UserId]
	local spawn = plot and plot:FindFirstChild("SpawnPoint")
	if spawn and spawn:IsA("BasePart") then
		character:PivotTo(spawn.CFrame + Vector3.new(0, 3, 0))
	end
end

function PlotService.Assign(player: Player): (boolean, string?)
	if plotsByUserId[player.UserId] then
		return true, nil
	end
	for _, plot in plotList do
		if plot:GetAttribute("OwnerUserId") == nil then
			plot:SetAttribute("OwnerUserId", player.UserId)
			plot:SetAttribute("OwnerName", player.Name)
			plotsByUserId[player.UserId] = plot
			updateSign(plot, string.upper(player.DisplayName) .. "'S DATA CENTER")
			player:SetAttribute("PlotName", plot.Name)
			player.CharacterAdded:Connect(function(character)
				task.wait(0.15)
				teleportCharacter(player, character)
			end)
			if player.Character then
				task.defer(teleportCharacter, player, player.Character)
			end
			return true, nil
		end
	end
	return false, "All four plots are occupied. Try another server."
end

function PlotService.Release(player: Player)
	local plot = plotsByUserId[player.UserId]
	if not plot then
		return
	end
	plotsByUserId[player.UserId] = nil
	plot:SetAttribute("OwnerUserId", nil)
	plot:SetAttribute("OwnerName", nil)
	local items = PlotService.GetPlotFolder(plot)
	if items then
		items:ClearAllChildren()
	end
	updateSign(plot, "AVAILABLE PLOT")
	player:SetAttribute("PlotName", nil)
end

return PlotService

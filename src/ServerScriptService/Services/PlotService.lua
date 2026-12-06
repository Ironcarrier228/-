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
	model:SetAttribute("DataCenterGenerated", true)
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
	local wallZNorth = originZ - ROOM_DEPTH / 2
	local wallZSouth = originZ + ROOM_DEPTH / 2
	makePart(model, "NorthWall", Vector3.new(ROOM_WIDTH, WALL_HEIGHT, 1), CFrame.new(originX, wallY, wallZNorth), wallColor, Enum.Material.Metal)
	makePart(model, "WestWall", Vector3.new(1, WALL_HEIGHT, ROOM_DEPTH), CFrame.new(originX - ROOM_WIDTH / 2, wallY, originZ), wallColor, Enum.Material.Metal)
	makePart(model, "EastWall", Vector3.new(1, WALL_HEIGHT, ROOM_DEPTH), CFrame.new(originX + ROOM_WIDTH / 2, wallY, originZ), wallColor, Enum.Material.Metal)
	-- South entrance: framed sliding access door rather than an impassable wall.
	makePart(model, "SouthWallLeft", Vector3.new((ROOM_WIDTH - 8) / 2, WALL_HEIGHT, 1), CFrame.new(originX - 15, wallY, wallZSouth), wallColor, Enum.Material.Metal)
	makePart(model, "SouthWallRight", Vector3.new((ROOM_WIDTH - 8) / 2, WALL_HEIGHT, 1), CFrame.new(originX + 15, wallY, wallZSouth), wallColor, Enum.Material.Metal)
	makePart(model, "SouthLintel", Vector3.new(8, 4, 1), CFrame.new(originX, 14.5, wallZSouth), wallColor, Enum.Material.Metal)
	local leftDoor = makePart(model, "AccessDoorLeft", Vector3.new(4, 12, 0.35), CFrame.new(originX - 2, 6.5, wallZSouth), Color3.fromRGB(91, 105, 118), Enum.Material.Metal)
	local rightDoor = makePart(model, "AccessDoorRight", Vector3.new(4, 12, 0.35), CFrame.new(originX + 2, 6.5, wallZSouth), Color3.fromRGB(91, 105, 118), Enum.Material.Metal)
	local accessPanel = makePart(model, "AccessPanel", Vector3.new(0.8, 1.4, 0.25), CFrame.new(originX - 5.2, 4, wallZSouth - 0.9), Color3.fromRGB(29, 42, 53), Enum.Material.Metal)
	local accessLight = makePart(model, "AccessLight", Vector3.new(0.12, 0.3, 0.1), accessPanel.CFrame * CFrame.new(0, 0.35, -0.17), Color3.fromRGB(63, 206, 145), Enum.Material.Neon)
	accessLight.CanCollide = false
	local accessPrompt = Instance.new("ProximityPrompt")
	accessPrompt.Name = "AccessControl"
	accessPrompt.ActionText = "Open / close door"
	accessPrompt.ObjectText = "Secure facility entrance"
	accessPrompt.KeyboardKeyCode = Enum.KeyCode.E
	accessPrompt.HoldDuration = 0.15
	accessPrompt.MaxActivationDistance = 9
	accessPrompt.RequiresLineOfSight = false
	accessPrompt.Parent = accessPanel
	local doorOpen = false
	local leftClosed, rightClosed = leftDoor.CFrame, rightDoor.CFrame
	local TweenService = game:GetService("TweenService")
	accessPrompt.Triggered:Connect(function(player)
		if model:GetAttribute("OwnerUserId") ~= player.UserId then return end
		doorOpen = not doorOpen
		accessPrompt.ActionText = if doorOpen then "Close secure door" else "Open / close door"
		local leftTarget = leftClosed * CFrame.new(if doorOpen then -4.2 else 0, 0, 0)
		local rightTarget = rightClosed * CFrame.new(if doorOpen then 4.2 else 0, 0, 0)
		TweenService:Create(leftDoor, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = leftTarget }):Play()
		TweenService:Create(rightDoor, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = rightTarget }):Play()
		accessLight.Color = if doorOpen then Color3.fromRGB(90, 193, 234) else Color3.fromRGB(63, 206, 145)
	end)

	-- Industrial raised floor, service aisles, and overhead cable management.
	for x = -24, 24, 4 do
		makePart(model, "FloorSeam", Vector3.new(0.035, 0.018, ROOM_DEPTH - 1), CFrame.new(originX + x, 0.512, originZ), Color3.fromRGB(25, 32, 38), Enum.Material.Metal)
	end
	for z = -20, 20, 4 do
		makePart(model, "FloorSeam", Vector3.new(ROOM_WIDTH - 1, 0.018, 0.035), CFrame.new(originX, 0.513, originZ + z), Color3.fromRGB(25, 32, 38), Enum.Material.Metal)
	end
	for _, aisle in { { -5, Color3.fromRGB(57, 129, 156) }, { 5, Color3.fromRGB(155, 99, 53) } } do
		local stripe = makePart(model, "AisleMarking", Vector3.new(0.18, 0.025, ROOM_DEPTH - 5), CFrame.new(originX + aisle[1], 0.53, originZ), aisle[2], Enum.Material.SmoothPlastic)
		stripe.CanCollide = false
	end
	makePart(model, "Ceiling", Vector3.new(ROOM_WIDTH, 0.5, ROOM_DEPTH), CFrame.new(originX, 16.55, originZ), Color3.fromRGB(56, 65, 74), Enum.Material.Metal)
	for x = -24, 24, 8 do
		makePart(model, "CeilingSupport", Vector3.new(0.35, 0.55, ROOM_DEPTH), CFrame.new(originX + x, 15.95, originZ), Color3.fromRGB(83, 95, 107), Enum.Material.Metal)
	end
	for _, trayZ in { -15, 0, 15 } do
		makePart(model, "OverheadCableTray", Vector3.new(ROOM_WIDTH - 4, 0.45, 0.75), CFrame.new(originX, 14.85, originZ + trayZ), Color3.fromRGB(37, 48, 59), Enum.Material.DiamondPlate)
		makePart(model, "TrayLid", Vector3.new(ROOM_WIDTH - 4, 0.08, 0.85), CFrame.new(originX, 15.12, originZ + trayZ), Color3.fromRGB(67, 82, 96), Enum.Material.Metal)
	end
	for _, lightX in { -17, 0, 17 } do
		for _, lightZ in { -11, 11 } do
			local fixture = makePart(model, "LEDHighBay", Vector3.new(5, 0.18, 1.2), CFrame.new(originX + lightX, 15.65, originZ + lightZ), Color3.fromRGB(214, 225, 231), Enum.Material.SmoothPlastic)
			fixture.CanCollide = false
			local lamp = Instance.new("SurfaceLight")
			lamp.Name = "CoolWhiteLighting"
			lamp.Face = Enum.NormalId.Bottom
			lamp.Color = Color3.fromRGB(219, 235, 244)
			lamp.Brightness = 1.8
			lamp.Range = 26
			lamp.Shadows = false
			lamp.Parent = fixture
		end
	end

	-- Precision cooling units and louvered supply/return grilles are permanent room infrastructure.
	for _, unitX in { -12, 12 } do
		local unit = makePart(model, "CRACCoolingUnit", Vector3.new(7, 8, 2), CFrame.new(originX + unitX, 4.5, wallZNorth + 1.6), Color3.fromRGB(65, 82, 96), Enum.Material.Metal)
		local unitLabel = Instance.new("SurfaceGui")
		unitLabel.Face = Enum.NormalId.Back
		unitLabel.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		unitLabel.PixelsPerStud = 12
		unitLabel.Parent = unit
		local unitText = Instance.new("TextLabel")
		unitText.Size = UDim2.fromScale(1, 1)
		unitText.BackgroundTransparency = 1
		unitText.Text = "PRECISION\nCOOLING"
		unitText.TextColor3 = Color3.fromRGB(176, 211, 222)
		unitText.Font = Enum.Font.GothamBold
		unitText.TextScaled = true
		unitText.Parent = unitLabel
		for fin = 1, 9 do
			local grille = makePart(model, "CoolingIntakeLouver", Vector3.new(6.4, 0.09, 0.06), unit.CFrame * CFrame.new(0, -3 + fin * 0.56, 1.05), Color3.fromRGB(31, 43, 54), Enum.Material.Metal)
			grille.CanCollide = false
		end
	end
	local electricalBoard = makePart(model, "FacilitySwitchboard", Vector3.new(5, 7, 1.2), CFrame.new(originX + ROOM_WIDTH / 2 - 1.4, 4.5, originZ - 13) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(85, 92, 99), Enum.Material.Metal)
	for signal = 1, 3 do
		local light = makePart(model, "SwitchboardStatus", Vector3.new(0.16, 0.16, 0.08), electricalBoard.CFrame * CFrame.new(-1.2 + signal * 0.8, 2.1, -0.68), if signal == 1 then Color3.fromRGB(84, 206, 145) else Color3.fromRGB(72, 157, 190), Enum.Material.Neon)
		light.CanCollide = false
	end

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
	local Lighting = game:GetService("Lighting")
	pcall(function()
		Lighting.Technology = Enum.Technology.Future
		Lighting.Brightness = 1.8
		Lighting.ClockTime = 13.5
		Lighting.GlobalShadows = true
		Lighting.Ambient = Color3.fromRGB(105, 117, 128)
		Lighting.OutdoorAmbient = Color3.fromRGB(126, 139, 151)
		Lighting.EnvironmentDiffuseScale = 0.45
		Lighting.EnvironmentSpecularScale = 0.35
	end)
	if not Lighting:FindFirstChild("DataCenterColorGrade") then
		local grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "DataCenterColorGrade"
		grade.Saturation = -0.12
		grade.Contrast = 0.08
		grade.TintColor = Color3.fromRGB(231, 242, 250)
		grade.Parent = Lighting
	end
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
		if child:GetAttribute("DataCenterGenerated") == true or child:GetAttribute("OwnerLabelPath") == "OwnerSign" then
			child:Destroy()
		end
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

--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = workspace.CurrentCamera
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BuildCatalog"))
local remotes = ReplicatedStorage:WaitForChild("DataCenterRemotes")
local placeRequest = remotes:WaitForChild("PlaceRequest") :: RemoteFunction
local stateRequest = remotes:WaitForChild("StateRequest") :: RemoteFunction
local feedbackEvent = remotes:WaitForChild("Feedback") :: RemoteEvent

local COLORS = {
	background = Color3.fromRGB(13, 19, 28),
	panel = Color3.fromRGB(22, 31, 44),
	panelLight = Color3.fromRGB(29, 41, 57),
	border = Color3.fromRGB(48, 66, 87),
	accent = Color3.fromRGB(51, 176, 235),
	text = Color3.fromRGB(237, 244, 250),
	muted = Color3.fromRGB(147, 165, 183),
	green = Color3.fromRGB(90, 214, 164),
	red = Color3.fromRGB(255, 112, 112),
}

local function create(className: string, properties: {[string]: any}, parent: Instance): Instance
	local object = Instance.new(className)
	for key, value in properties do
		(object :: any)[key] = value
	end
	object.Parent = parent
	return object
end

local screen = create("ScreenGui", {
	Name = "DataCenterUI",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, player:WaitForChild("PlayerGui")) :: ScreenGui

local scale = create("UIScale", { Scale = 1 }, screen) :: UIScale
local frame = create("Frame", {
	Name = "MainPanel",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromScale(0.9, 0.82),
	BackgroundColor3 = COLORS.background,
	BorderSizePixel = 0,
}, screen) :: Frame
create("UICorner", { CornerRadius = UDim.new(0, 14) }, frame)
create("UIStroke", { Color = COLORS.border, Thickness = 1.2, Transparency = 0.2 }, frame)
create("UISizeConstraint", { MinSize = Vector2.new(320, 420), MaxSize = Vector2.new(1050, 720) }, frame)

local header = create("Frame", {
	Name = "Header", Size = UDim2.new(1, 0, 0, 70),
	BackgroundColor3 = COLORS.panel, BorderSizePixel = 0,
}, frame) :: Frame
create("UICorner", { CornerRadius = UDim.new(0, 14) }, header)
create("Frame", { Position = UDim2.new(0, 0, 1, -14), Size = UDim2.new(1, 0, 0, 14), BackgroundColor3 = COLORS.panel, BorderSizePixel = 0 }, header)
create("TextLabel", {
	Name = "Brand", Position = UDim2.new(0, 22, 0, 10), Size = UDim2.new(0.58, 0, 0, 27),
	BackgroundTransparency = 1, Text = "DATACENTER  /  CONTROL", TextColor3 = COLORS.text,
	Font = Enum.Font.GothamBold, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Left,
}, header)
local plotLabel = create("TextLabel", {
	Name = "PlotLabel", Position = UDim2.new(0, 22, 0, 39), Size = UDim2.new(0.65, 0, 0, 18),
	BackgroundTransparency = 1, Text = "ALLOCATING YOUR FACILITY...", TextColor3 = COLORS.muted,
	Font = Enum.Font.GothamMedium, TextSize = 10, TextXAlignment = Enum.TextXAlignment.Left,
}, header) :: TextLabel
local closeButton = create("TextButton", {
	Name = "HideButton", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0),
	Size = UDim2.fromOffset(36, 36), Text = "—", TextSize = 19, Font = Enum.Font.GothamBold,
	TextColor3 = COLORS.muted, BackgroundColor3 = COLORS.panelLight, BorderSizePixel = 0,
}, header) :: TextButton
create("UICorner", { CornerRadius = UDim.new(0, 9) }, closeButton)

local content = create("Frame", {
	Name = "Content", Position = UDim2.new(0, 18, 0, 82), Size = UDim2.new(1, -36, 1, -100),
	BackgroundTransparency = 1,
}, frame) :: Frame
local statGrid = create("Frame", { Size = UDim2.new(1, 0, 0, 98), BackgroundTransparency = 1 }, content) :: Frame
local gridLayout = create("UIGridLayout", {
	CellPadding = UDim2.fromOffset(10, 10), CellSize = UDim2.new(0.25, -8, 0, 88),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, statGrid) :: UIGridLayout

local statValues: {[string]: TextLabel} = {}
local statDefinitions = {
	{ Key = "Cash", Title = "AVAILABLE CASH", Value = "$5,000", Color = COLORS.green },
	{ Key = "Servers", Title = "ACTIVE SERVERS", Value = "0", Color = COLORS.accent },
	{ Key = "Racks", Title = "SERVER RACKS", Value = "0", Color = COLORS.accent },
	{ Key = "Capacity", Title = "COMPUTE CAPACITY", Value = "0 CU", Color = COLORS.text },
}
for index, data in statDefinitions do
	local card = create("Frame", {
		Name = data.Key .. "Card", LayoutOrder = index, BackgroundColor3 = COLORS.panel,
		BorderSizePixel = 0,
	}, statGrid) :: Frame
	create("UICorner", { CornerRadius = UDim.new(0, 10) }, card)
	create("UIStroke", { Color = COLORS.border, Thickness = 1, Transparency = 0.35 }, card)
	create("TextLabel", {
		Position = UDim2.new(0, 12, 0, 12), Size = UDim2.new(1, -24, 0, 18),
		BackgroundTransparency = 1, Text = data.Title, TextColor3 = COLORS.muted,
		Font = Enum.Font.GothamBold, TextSize = 9, TextXAlignment = Enum.TextXAlignment.Left,
	}, card)
	local value = create("TextLabel", {
		Position = UDim2.new(0, 12, 0, 34), Size = UDim2.new(1, -24, 0, 35),
		BackgroundTransparency = 1, Text = data.Value, TextColor3 = data.Color,
		Font = Enum.Font.GothamBold, TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left,
	}, card) :: TextLabel
	statValues[data.Key] = value
end

local buildPanel = create("Frame", {
	Name = "BuildPanel", Position = UDim2.new(0, 0, 0, 110), Size = UDim2.new(1, 0, 1, -110),
	BackgroundColor3 = COLORS.panel, BorderSizePixel = 0,
}, content) :: Frame
create("UICorner", { CornerRadius = UDim.new(0, 12) }, buildPanel)
create("UIStroke", { Color = COLORS.border, Thickness = 1, Transparency = 0.35 }, buildPanel)
create("TextLabel", {
	Name = "BuildTitle", Position = UDim2.new(0, 16, 0, 13), Size = UDim2.new(0.65, 0, 0, 22),
	BackgroundTransparency = 1, Text = "PHASE 01  /  BUILD YOUR SERVER ROOM", TextColor3 = COLORS.text,
	Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left,
}, buildPanel)
create("TextLabel", {
	Name = "BuildHelp", Position = UDim2.new(0, 16, 0, 39), Size = UDim2.new(1, -32, 0, 34),
	BackgroundTransparency = 1, Text = "Choose equipment, position the preview on the room floor, then place it. R rotates 90°.",
	TextColor3 = COLORS.muted, Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
}, buildPanel)

local itemHolder = create("Frame", {
	Name = "Items", Position = UDim2.new(0, 16, 0, 83), Size = UDim2.new(1, -32, 0, 94),
	BackgroundTransparency = 1,
}, buildPanel) :: Frame
local itemLayout = create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, itemHolder) :: UIListLayout

local status = create("TextLabel", {
	Name = "Status", Position = UDim2.new(0, 16, 1, -62), Size = UDim2.new(1, -32, 0, 20),
	BackgroundTransparency = 1, Text = "Ready. Your starting capital is $5,000.",
	TextColor3 = COLORS.green, Font = Enum.Font.GothamMedium, TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
}, buildPanel) :: TextLabel

local controls = create("Frame", {
	Name = "BuildControls", Position = UDim2.new(0, 16, 1, -39), Size = UDim2.new(1, -32, 0, 34),
	BackgroundTransparency = 1,
}, buildPanel)
local function makeButton(name: string, text: string, position: UDim2, size: UDim2, color: Color3, parent: Instance): TextButton
	local button = create("TextButton", {
		Name = name, Position = position, Size = size, Text = text,
		BackgroundColor3 = color, TextColor3 = COLORS.text,
		Font = Enum.Font.GothamBold, TextSize = 11, BorderSizePixel = 0,
		AutoButtonColor = true,
	}, parent) :: TextButton
	create("UICorner", { CornerRadius = UDim.new(0, 8) }, button)
	return button
end
local rotateButton = makeButton("Rotate", "ROTATE  ↻", UDim2.new(0, 0, 0, 0), UDim2.new(0.24, -5, 1, 0), COLORS.panelLight, controls)
local cancelButton = makeButton("Cancel", "CANCEL", UDim2.new(0.25, 0, 0, 0), UDim2.new(0.24, -5, 1, 0), COLORS.panelLight, controls)
local placeButton = makeButton("Place", "SELECT EQUIPMENT", UDim2.new(0.5, 0, 0, 0), UDim2.new(0.5, 0, 1, 0), COLORS.accent, controls)

local isSmallScreen = false
local function updateResponsiveLayout()
	local viewport = camera.ViewportSize
	isSmallScreen = viewport.X < 650
	scale.Scale = if viewport.X < 360 then 0.88 else 1
	gridLayout.CellSize = if isSmallScreen then UDim2.new(0.5, -5, 0, 76) else UDim2.new(0.25, -8, 0, 88)
	statGrid.Size = UDim2.new(1, 0, 0, if isSmallScreen then 164 else 98)
	buildPanel.Position = UDim2.new(0, 0, 0, if isSmallScreen then 176 else 110)
	buildPanel.Size = UDim2.new(1, 0, 1, if isSmallScreen then -176 else -110)
	if isSmallScreen then
		itemHolder.Position = UDim2.new(0, 16, 0, 83)
		itemHolder.Size = UDim2.new(1, -32, 0, 128)
		status.Position = UDim2.new(0, 16, 1, -67)
		status.Size = UDim2.new(1, -32, 0, 21)
		controls.Position = UDim2.new(0, 16, 1, -40)
		controls.Size = UDim2.new(1, -32, 0, 34)
		itemLayout.FillDirection = Enum.FillDirection.Vertical
		itemLayout.Padding = UDim.new(0, 7)
	else
		itemHolder.Position = UDim2.new(0, 16, 0, 83)
		itemHolder.Size = UDim2.new(1, -32, 0, 94)
		status.Position = UDim2.new(0, 16, 1, -62)
		status.Size = UDim2.new(1, -32, 0, 20)
		controls.Position = UDim2.new(0, 16, 1, -39)
		controls.Size = UDim2.new(1, -32, 0, 34)
		itemLayout.FillDirection = Enum.FillDirection.Horizontal
		itemLayout.Padding = UDim.new(0, 10)
	end
	for _, child in itemHolder:GetChildren() do
		if child:IsA("TextButton") then
			child.Size = if isSmallScreen then UDim2.new(1, 0, 0, 52) else UDim2.new(0.5, -5, 1, 0)
		end
	end
end

local selectedItemId: string? = nil
local rotation = 0
local preview: Part? = nil
local previewPosition: Vector3? = nil
local plot: Model? = nil
local plotFloor: BasePart? = nil
local requestInProgress = false

local function setStatus(message: string, good: boolean?)
	status.Text = message
	status.TextColor3 = if good == false then COLORS.red else COLORS.green
end

local function updateStats(state: any)
	if typeof(state) ~= "table" then return end
	statValues.Cash.Text = "$" .. tostring(state.Cash or 0)
	statValues.Servers.Text = tostring(state.Servers or 0)
	statValues.Racks.Text = tostring(state.Racks or 0)
	statValues.Capacity.Text = tostring(state.Capacity or 0) .. " CU"
	plotLabel.Text = string.upper(tostring(state.PlotName or "UNASSIGNED")) .. "  •  " .. tostring(state.Items or 0) .. "/" .. tostring(state.MaxItems or 40) .. " BUILD SLOTS"
end

local function createPreview()
	if preview then preview:Destroy() preview = nil end
	previewPosition = nil
	if not selectedItemId then return end
	local item = Catalog.Items[selectedItemId]
	if not item then return end
	preview = Instance.new("Part")
	preview.Name = "LocalBuildPreview"
	preview.Size = item.Size
	preview.Anchored = true
	preview.CanCollide = false
	preview.CanTouch = false
	preview.CanQuery = false
	preview.Material = Enum.Material.ForceField
	preview.Color = COLORS.accent
	preview.Transparency = 0.5
	preview.Parent = workspace
end

local function cancelBuild(message: string?)
	selectedItemId = nil
	rotation = 0
	if preview then preview:Destroy() preview = nil end
	previewPosition = nil
	placeButton.Text = "SELECT EQUIPMENT"
	if message then setStatus(message, true) end
end

local function selectItem(itemId: string)
	selectedItemId = itemId
	rotation = 0
	local item = Catalog.Items[itemId]
	placeButton.Text = "PLACE  ·  $" .. tostring(item.Price)
	setStatus(item.Name .. " selected. Move the preview and rotate if needed.", true)
	createPreview()
end

for index, itemId in { "Rack", "EntryServer" } do
	local item = Catalog.Items[itemId]
	local button = makeButton(
		"Select" .. itemId,
		item.Name .. "\n$" .. tostring(item.Price),
		UDim2.new(), UDim2.new(0.5, -5, 1, 0), COLORS.panelLight, itemHolder
	)
	button.LayoutOrder = index
	button.TextWrapped = true
	button.TextSize = 12
	button.Activated:Connect(function()
		selectItem(itemId)
	end)
end

local function refreshPlot()
	local plotName = player:GetAttribute("PlotName")
	plot = nil
	plotFloor = nil
	if typeof(plotName) == "string" then
		local folder = workspace:FindFirstChild("DataCenterPlots")
		local candidate = folder and folder:FindFirstChild(plotName)
		if candidate and candidate:IsA("Model") then
			plot = candidate
			local floor = candidate:FindFirstChild("Floor")
			if floor and floor:IsA("BasePart") then plotFloor = floor end
		end
	end
	if not plot then
		setStatus(tostring(player:GetAttribute("PlotError") or "Waiting for an available plot..."), false)
	end
end

local function updatePreview()
	if not preview or not selectedItemId or not plotFloor or not plot then
		previewPosition = nil
		return
	end
	local unitRay = mouse.UnitRay
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { plotFloor }
	local hit = workspace:Raycast(unitRay.Origin, unitRay.Direction * 1000, params)
	if not hit then
		preview.Transparency = 1
		previewPosition = nil
		return
	end
	local item = Catalog.Items[selectedItemId]
	local originX = plot:GetAttribute("OriginX")
	local originZ = plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then return end
	local grid = Catalog.GridSize
	local x = math.floor((hit.Position.X - originX) / grid + 0.5) * grid + originX
	local z = math.floor((hit.Position.Z - originZ) / grid + 0.5) * grid + originZ
	local position = Vector3.new(x, 0.5 + item.Size.Y / 2, z)
	preview.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0)
	preview.Transparency = 0.5
	previewPosition = position
end

local function attemptPlace()
	if requestInProgress then return end
	if not selectedItemId or not previewPosition then
		setStatus("Move the preview over your own room floor first.", false)
		return
	end
	if not plot or plot:GetAttribute("OwnerUserId") ~= player.UserId then
		setStatus("Your plot is not assigned yet.", false)
		return
	end
	requestInProgress = true
	placeButton.Text = "INSTALLING..."
	task.spawn(function()
		local ok, success, message, state = pcall(function()
			return placeRequest:InvokeServer(selectedItemId, previewPosition, rotation)
		end)
		requestInProgress = false
		if not ok then
			setStatus("Server did not respond. Try again.", false)
			placeButton.Text = "PLACE  ·  $" .. tostring(Catalog.Items[selectedItemId].Price)
			return
		end
		if typeof(state) == "table" then updateStats(state) end
		setStatus(tostring(message), success)
		if selectedItemId and Catalog.Items[selectedItemId] then
			placeButton.Text = "PLACE  ·  $" .. tostring(Catalog.Items[selectedItemId].Price)
		end
	end)
end

rotateButton.Activated:Connect(function()
	rotation = (rotation + 90) % 360
end)
cancelButton.Activated:Connect(function()
	cancelBuild("Build selection cleared.")
end)
placeButton.Activated:Connect(attemptPlace)
closeButton.Activated:Connect(function()
	frame.Visible = not frame.Visible
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.R and selectedItemId then
		rotation = (rotation + 90) % 360
	elseif input.KeyCode == Enum.KeyCode.B then
		frame.Visible = not frame.Visible
	end
end)

feedbackEvent.OnClientEvent:Connect(function(success: boolean, message: string, state: any)
	if typeof(state) == "table" then updateStats(state) end
	if not requestInProgress then setStatus(message, success) end
end)
player:GetAttributeChangedSignal("PlotName"):Connect(refreshPlot)
player:GetAttributeChangedSignal("PlotError"):Connect(refreshPlot)
RunService.RenderStepped:Connect(updatePreview)

local function refreshState()
	local ok, state = pcall(function()
		return stateRequest:InvokeServer()
	end)
	if ok then updateStats(state) end
	refreshPlot()
end

updateResponsiveLayout()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveLayout)
refreshState()
task.spawn(function()
	while screen.Parent do
		task.wait(3)
		refreshState()
	end
end)

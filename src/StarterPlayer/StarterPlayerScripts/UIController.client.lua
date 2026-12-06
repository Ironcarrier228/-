--!strict
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = workspace.CurrentCamera
local Catalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BuildCatalog"))
local remotes = ReplicatedStorage:WaitForChild("DataCenterRemotes")
local placeRequest = remotes:WaitForChild("PlaceRequest") :: RemoteFunction
local stateRequest = remotes:WaitForChild("StateRequest") :: RemoteFunction
local actionRequest = remotes:WaitForChild("ActionRequest") :: RemoteFunction
local feedbackEvent = remotes:WaitForChild("Feedback") :: RemoteEvent
local autoBuildPreviewRequest = remotes:WaitForChild("AutoBuildPreview") :: RemoteFunction
local autoBuildConfirmRequest = remotes:WaitForChild("AutoBuildConfirm") :: RemoteFunction
local autoBuildProgress = remotes:WaitForChild("AutoBuildProgress") :: RemoteEvent

local C = {
	Bg = Color3.fromRGB(12, 18, 27), Panel = Color3.fromRGB(21, 30, 43), Panel2 = Color3.fromRGB(29, 42, 59),
	Border = Color3.fromRGB(48, 68, 91), Text = Color3.fromRGB(235, 243, 250), Muted = Color3.fromRGB(145, 164, 182),
	Blue = Color3.fromRGB(49, 174, 235), Green = Color3.fromRGB(89, 213, 160), Red = Color3.fromRGB(250, 106, 110), Gold = Color3.fromRGB(242, 190, 83),
}
local function make(className: string, props: {[string]: any}, parent: Instance): Instance
	local obj = Instance.new(className)
	for key, value in props do (obj :: any)[key] = value end
	obj.Parent = parent
	return obj
end
local function corner(parent: Instance, radius: number?)
	make("UICorner", { CornerRadius = UDim.new(0, radius or 8) }, parent)
end
local function label(parent: Instance, text: string, position: UDim2, size: UDim2, fontSize: number, color: Color3, bold: boolean?): TextLabel
	return make("TextLabel", {
		Position = position, Size = size, BackgroundTransparency = 1, Text = text,
		TextColor3 = color, Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham,
		TextSize = fontSize, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
	}, parent) :: TextLabel
end
local function button(parent: Instance, text: string, size: UDim2, color: Color3): TextButton
	local b = make("TextButton", { Size = size, Text = text, BackgroundColor3 = color, TextColor3 = C.Text, Font = Enum.Font.GothamBold, TextSize = 11, BorderSizePixel = 0, AutoButtonColor = true }, parent) :: TextButton
	corner(b, 7)
	return b
end

local screen = make("ScreenGui", { Name = "DataCenterUI", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, player:WaitForChild("PlayerGui")) :: ScreenGui
local scale = make("UIScale", { Scale = 1 }, screen) :: UIScale
local root = make("Frame", { Name = "ControlCenter", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.51), Size = UDim2.fromScale(0.9, 0.84), BackgroundColor3 = C.Bg, BorderSizePixel = 0 }, screen) :: Frame
corner(root, 13)
make("UIStroke", { Color = C.Border, Thickness = 1, Transparency = 0.15 }, root)
make("UISizeConstraint", { MinSize = Vector2.new(320, 430), MaxSize = Vector2.new(1120, 780) }, root)
local header = make("Frame", { Size = UDim2.new(1, 0, 0, 62), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, root) :: Frame
corner(header, 13)
make("Frame", { Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, header)
label(header, "DATACENTER  /  OPERATIONS", UDim2.new(0, 18, 0, 8), UDim2.new(0.68, 0, 0, 24), 16, C.Text, true)
local plotText = label(header, "CONNECTING TO FACILITY...", UDim2.new(0, 18, 0, 34), UDim2.new(0.75, 0, 0, 17), 10, C.Muted, false)
local hideButton = button(header, "—", UDim2.new(0, 34, 0, 34), C.Panel2)
hideButton.AnchorPoint = Vector2.new(1, 0.5)
hideButton.Position = UDim2.new(1, -14, 0.5, 0)
local restoreButton = button(screen, "OPEN DATACENTER", UDim2.new(0, 190, 0, 40), C.Panel)
restoreButton.AnchorPoint = Vector2.new(0, 1)
restoreButton.Position = UDim2.new(0, 14, 1, -14)
restoreButton.Visible = false

local stats = make("Frame", { Name = "Summary", Position = UDim2.new(0, 14, 0, 72), Size = UDim2.new(1, -28, 0, 94), BackgroundTransparency = 1 }, root) :: Frame
local statsLayout = make("UIGridLayout", { CellPadding = UDim2.fromOffset(8, 8), CellSize = UDim2.new(0.25, -6, 1, 0), SortOrder = Enum.SortOrder.LayoutOrder }, stats) :: UIGridLayout
local statLabels: {[string]: TextLabel} = {}
local statSpecs = {
	{ "Cash", "CASH", "$5,000", C.Green }, { "Profit", "NET / CYCLE", "$0", C.Text },
	{ "Servers", "SERVERS", "0", C.Blue }, { "Temperature", "ROOM TEMP", "22°C", C.Blue },
}
for order, spec in statSpecs do
	local card = make("Frame", { LayoutOrder = order, BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, stats)
	corner(card, 9)
	make("UIStroke", { Color = C.Border, Thickness = 1, Transparency = 0.35 }, card)
	label(card, spec[2], UDim2.new(0, 10, 0, 9), UDim2.new(1, -18, 0, 16), 9, C.Muted, true)
	statLabels[spec[1]] = label(card, spec[3], UDim2.new(0, 10, 0, 29), UDim2.new(1, -18, 0, 35), 20, spec[4], true)
end

local nav = make("ScrollingFrame", { Name = "Navigation", Position = UDim2.new(0, 14, 0, 176), Size = UDim2.new(1, -28, 0, 36), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3, ScrollingDirection = Enum.ScrollingDirection.X, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.X }, root) :: ScrollingFrame
local navLayout = make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, nav) :: UIListLayout
navLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() nav.CanvasSize = UDim2.new(0, navLayout.AbsoluteContentSize.X, 0, 0) end)
local pageArea = make("Frame", { Name = "PageArea", Position = UDim2.new(0, 14, 0, 220), Size = UDim2.new(1, -28, 1, -272), BackgroundColor3 = C.Panel, BorderSizePixel = 0 }, root) :: Frame
corner(pageArea, 10)
make("UIStroke", { Color = C.Border, Thickness = 1, Transparency = 0.4 }, pageArea)
local pageTitle = label(pageArea, "DASHBOARD", UDim2.new(0, 14, 0, 10), UDim2.new(1, -28, 0, 22), 12, C.Text, true)
local pageHint = label(pageArea, "Live facility telemetry", UDim2.new(0, 14, 0, 34), UDim2.new(1, -28, 0, 28), 10, C.Muted, false)
local list = make("ScrollingFrame", { Name = "PageList", Position = UDim2.new(0, 10, 0, 66), Size = UDim2.new(1, -20, 1, -76), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y }, pageArea) :: ScrollingFrame
local listLayout = make("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, list) :: UIListLayout
listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function() list.CanvasSize = UDim2.new(0, 0, 0, listLayout.AbsoluteContentSize.Y + 8) end)
local footer = make("Frame", { Name = "BuildControls", Position = UDim2.new(0, 14, 1, -45), Size = UDim2.new(1, -28, 0, 34), BackgroundTransparency = 1 }, root) :: Frame
local rotateButton = button(footer, "ROTATE  ↻", UDim2.new(0.24, -5, 1, 0), C.Panel2)
rotateButton.Position = UDim2.new(0, 0, 0, 0)
local cancelButton = button(footer, "CANCEL", UDim2.new(0.24, -5, 1, 0), C.Panel2)
cancelButton.Position = UDim2.new(0.25, 0, 0, 0)
local sellButton = button(footer, "SELL MODE", UDim2.new(0.24, -5, 1, 0), C.Panel2)
sellButton.Position = UDim2.new(0.5, 0, 0, 0)
local placeButton = button(footer, "WORLD CLICK", UDim2.new(0.25, 0, 1, 0), C.Blue)
placeButton.Position = UDim2.new(0.75, 0, 0, 0)
local toast = label(root, "Ready", UDim2.new(0, 16, 1, -68), UDim2.new(1, -32, 0, 18), 10, C.Green, false)

local state: any = {}
local selected: string? = nil
local preview: Part? = nil
local previewPosition: Vector3? = nil
local previewRack: Model? = nil
local previewSlot: number? = nil
local rotation = 0
local currentPage = "Dashboard"
local sellMode = false
local busy = false
local inspectionText: string? = nil
local plot: Model? = nil
local plotFloor: BasePart? = nil
local pageButtons: {[string]: TextButton} = {}
local updateView: () -> ()
local autoBuildToken: string? = nil
local autoBuildBusy = false
local autoPreviewRequestId = 0
local autoProgressDismissed = false
local placementValid = false

local autoOverlay = make("Frame", { Name = "AutoBuildDialog", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.38, Visible = false, ZIndex = 20 }, screen) :: Frame
local autoPanel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.82, 0.78), BackgroundColor3 = C.Bg, BorderSizePixel = 0, ZIndex = 21 }, autoOverlay) :: Frame
corner(autoPanel, 12)
make("UISizeConstraint", { MinSize = Vector2.new(300, 320), MaxSize = Vector2.new(650, 610) }, autoPanel)
make("UIStroke", { Color = C.Border, Thickness = 1 }, autoPanel)
local autoTitle = label(autoPanel, "AUTO BUILD", UDim2.new(0, 18, 0, 14), UDim2.new(1, -36, 0, 30), 17, C.Text, true)
autoTitle.ZIndex = 22
local autoDetails = label(autoPanel, "Calculating a compatible facility plan...", UDim2.new(0, 18, 0, 54), UDim2.new(1, -36, 1, -146), 12, C.Muted, false)
autoDetails.TextYAlignment = Enum.TextYAlignment.Top
autoDetails.ZIndex = 22
local autoProgressTrack = make("Frame", { Position = UDim2.new(0, 18, 1, -92), Size = UDim2.new(1, -36, 0, 14), BackgroundColor3 = C.Panel2, BorderSizePixel = 0, Visible = false, ZIndex = 22 }, autoPanel) :: Frame
corner(autoProgressTrack, 7)
local autoProgressFill = make("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = C.Green, BorderSizePixel = 0, ZIndex = 23 }, autoProgressTrack) :: Frame
corner(autoProgressFill, 7)
local autoProgressLabel = label(autoPanel, "", UDim2.new(0, 18, 1, -120), UDim2.new(1, -36, 0, 22), 10, C.Green, true)
autoProgressLabel.ZIndex = 22
autoProgressLabel.Visible = false
local autoConfirmButton = button(autoPanel, "CONFIRM & BUILD", UDim2.new(0.55, -24, 0, 38), C.Green)
autoConfirmButton.Position = UDim2.new(0, 18, 1, -54)
autoConfirmButton.ZIndex = 22
local autoCloseButton = button(autoPanel, "CANCEL", UDim2.new(0.35, -24, 0, 38), C.Panel2)
autoCloseButton.AnchorPoint = Vector2.new(1, 0)
autoCloseButton.Position = UDim2.new(1, -18, 1, -54)
autoCloseButton.ZIndex = 22

local function setToast(text: string, success: boolean?)
	toast.Text = text
	toast.TextColor3 = if success == false then C.Red else C.Green
end
local function formatMoney(value: number?): string
	return "$" .. tostring(math.floor(value or 0))
end
local function closeAutoDialog()
	if autoProgressTrack.Visible then autoProgressDismissed = true end
	if string.find(autoTitle.Text, "ANALYZING", 1, true) then
		autoPreviewRequestId += 1
		autoBuildBusy = false
	end
	autoOverlay.Visible = false
	autoBuildToken = nil
	if not autoBuildBusy then
		autoProgressTrack.Visible = false
		autoProgressLabel.Visible = false
		autoConfirmButton.Visible = true
		autoConfirmButton.Active = true
		autoConfirmButton.Text = "CONFIRM & BUILD"
		autoCloseButton.Text = "CANCEL"
	end
end
local function showAutoBuildEstimate(summary: any)
	autoBuildToken = summary.Token
	autoBuildBusy = false
	autoTitle.Text = "AUTO BUILD · REVIEW ESTIMATE"
	local lines = table.concat(summary.PlanLines or {}, "\n")
	autoDetails.Text = string.format(
		"AVAILABLE BUDGET   %s\nESTIMATED COST   %s\nRESERVED CASH   %s\nREMAINING CASH   %s\n\nBALANCED FACILITY PLAN\n%s\n\nADDED   %d racks · %d servers · %d total objects\nFACILITY AFTER BUILD   %d racks · %d servers\nCOMPUTE   %d CU\nPOWER   %d W load / %d W capacity\nCOOLING   %d W heat / %d W capacity  ·  equipment %s\nNETWORK   %d Mbps demand / %d Mbps capacity\n\nConfirm to reserve the shown cost and install in validated stages. Cancel spends nothing.",
		formatMoney(summary.CurrentCash), formatMoney(summary.EstimatedCost), formatMoney(summary.ReservedCash),
		formatMoney(summary.RemainingCash), lines, summary.RacksAdded or 0, summary.ServersAdded or 0,
		summary.ItemsAdded or 0, summary.FinalRacks or 0, summary.FinalServers or 0,
		summary.Compute or 0, summary.PowerLoad or 0, summary.PowerCapacity or 0,
		summary.CoolingLoad or 0, summary.CoolingCapacity or 0, formatMoney(summary.CoolingCost),
		summary.NetworkLoad or 0, summary.NetworkCapacity or 0)
	autoConfirmButton.Visible = true
	autoConfirmButton.Active = true
	autoConfirmButton.Text = "CONFIRM & BUILD"
	autoCloseButton.Text = "CANCEL"
	autoProgressTrack.Visible = false
	autoProgressLabel.Visible = false
	autoOverlay.Visible = true
end
local function clearPage()
	for _, child in list:GetChildren() do
		if child ~= listLayout then child:Destroy() end
	end
end
local function addRow(text: string, height: number?): Frame
	local row = make("Frame", { Size = UDim2.new(1, -4, 0, height or 54), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list) :: Frame
	corner(row, 8)
	label(row, text, UDim2.new(0, 12, 0, 5), UDim2.new(1, -24, 1, -10), 11, C.Text, false)
	return row
end
local function action(actionName: string, payload: any)
	if busy then return end
	busy = true
	task.spawn(function()
		local success, ok, message, newState = pcall(function()
			return actionRequest:InvokeServer(actionName, payload)
		end)
		busy = false
		if not success then setToast("Server request failed; try again.", false) return end
		setToast(tostring(message), ok)
		if typeof(newState) == "table" then state = newState; updateView() end
	end)
end

local function requestAutoBuildEstimate()
	if autoBuildBusy then return end
	autoBuildBusy = true
	autoPreviewRequestId += 1
	local requestId = autoPreviewRequestId
	autoOverlay.Visible = true
	autoTitle.Text = "AUTO BUILD · ANALYZING FACILITY"
	autoDetails.Text = "Checking cash reserve, unlocked servers, rack capacity, electrical load, cooling, network and clear floor area..."
	autoConfirmButton.Visible = false
	autoCloseButton.Text = "CANCEL"
	task.spawn(function()
		local ok, summary, reason = pcall(function() return autoBuildPreviewRequest:InvokeServer() end)
		if requestId ~= autoPreviewRequestId then return end
		autoBuildBusy = false
		if not ok then
			closeAutoDialog()
			setToast("Auto Build request failed; retry when the server is available.", false)
			return
		end
		if typeof(summary) ~= "table" then
			closeAutoDialog()
			setToast(tostring(reason or "No compatible plan is available."), false)
			return
		end
		showAutoBuildEstimate(summary)
	end)
end
local function confirmAutoBuild()
	if autoBuildBusy or not autoBuildToken then return end
	autoBuildBusy = true
	autoConfirmButton.Active = false
	autoConfirmButton.Text = "RESERVING BUDGET..."
	local token = autoBuildToken
	task.spawn(function()
		local ok, started, message, newState = pcall(function() return autoBuildConfirmRequest:InvokeServer(token) end)
		if typeof(newState) == "table" then state = newState; updateView() end
		if not ok or not started then
			autoBuildBusy = false
			autoConfirmButton.Active = true
			autoConfirmButton.Text = "CONFIRM & BUILD"
			closeAutoDialog()
			setToast(if ok then tostring(message) else "Confirmation failed; request a fresh estimate.", false)
			return
		end
		autoBuildToken = nil
		autoProgressDismissed = false
		autoTitle.Text = "AUTO BUILD · CONSTRUCTION"
		autoDetails.Text = "The server reserved the estimated budget. Each component is being revalidated and installed through the standard building service."
		autoConfirmButton.Visible = false
		autoConfirmButton.Active = false
		autoCloseButton.Text = "CLOSE"
		autoProgressTrack.Visible = true
		autoProgressLabel.Visible = true
		autoProgressLabel.Text = "PREPARING ROOM · 0%"
		autoProgressFill.Size = UDim2.new(0, 0, 1, 0)
		setToast(tostring(message), true)
	end)
end
autoConfirmButton.Activated:Connect(confirmAutoBuild)
autoCloseButton.Activated:Connect(closeAutoDialog)
autoBuildProgress.OnClientEvent:Connect(function(progress)
	if typeof(progress) ~= "table" then return end
	if autoProgressDismissed then
		if progress.Done then
			autoBuildBusy = false
			setToast(tostring(progress.Message or "Auto Build finished."), progress.Success ~= false)
		end
		return
	end
	autoOverlay.Visible = true
	autoProgressTrack.Visible = true
	autoProgressLabel.Visible = true
	autoProgressFill.Size = UDim2.new(math.clamp((progress.Percent or 0) / 100, 0, 1), 0, 1, 0)
	autoProgressLabel.Text = string.format("%s · %d / %d · %d%%", tostring(progress.Stage or "BUILDING"), progress.Completed or 0, progress.Total or 0, progress.Percent or 0)
	if progress.Done then
		autoBuildBusy = false
		autoTitle.Text = if progress.Success then "AUTO BUILD · COMPLETE" elseif progress.Stage == "COMPLETE" then "AUTO BUILD · REVIEW TELEMETRY" else "AUTO BUILD · HALTED SAFELY"
		autoDetails.Text = tostring(progress.Message or "Construction ended.") .. "\n\nInstalled items remain. Any unspent reserved budget was rolled back."
		autoProgressFill.BackgroundColor3 = if progress.Success then C.Green else C.Red
		autoProgressLabel.TextColor3 = if progress.Success then C.Green else C.Red
		autoConfirmButton.Visible = false
		autoCloseButton.Text = "CLOSE"
	end
	if progress.Message then setToast(tostring(progress.Message), progress.Success ~= false) end
end)

local function renderDashboard()
	pageTitle.Text = "FACILITY DASHBOARD"
	pageHint.Text = "Simulation updates every 5 seconds. Client billing and operating expenses run every 30 seconds."
	local rows = {
		"Compute  ·  " .. tostring(state.CPU or 0) .. " effective CU  /  " .. tostring(state.RawCPU or 0) .. " installed",
		"Memory / storage  ·  " .. tostring(state.RAM or 0) .. " GB RAM  ·  " .. tostring(state.Storage or 0) .. " GB",
		"Power  ·  " .. tostring(state.PowerLoad or 0) .. " W / " .. tostring(math.floor(state.PowerCapacity or 0)) .. " W  ·  " .. tostring(math.floor((state.PowerEfficiency or 1) * 100)) .. "% supply",
		"Cooling  ·  " .. tostring(state.CoolingLoad or 0) .. " W heat / " .. tostring(state.CoolingCapacity or 0) .. " W capacity  ·  " .. tostring(state.CoolingStatus or "NORMAL"),
		"Network  ·  " .. tostring(state.NetworkLoad or 0) .. " / " .. tostring(state.NetworkCapacity or 0) .. " Mbps  ·  " .. tostring(state.Latency or 0) .. " ms",
		"Service quality  ·  " .. tostring(math.floor((state.Availability or 0) * 100)) .. "% availability  ·  " .. tostring(math.floor((state.Reliability or 0) * 100)) .. "% reliability  ·  Reputation " .. tostring(math.floor(state.Reputation or 50)),
		"Finance  ·  last cycle revenue " .. formatMoney(state.Revenue) .. "  ·  expenses " .. formatMoney(state.Expenses) .. "  ·  outstanding debt " .. formatMoney(state.Debt),
		"Contract portfolio  ·  " .. tostring(#(state.Contracts or {})) .. " active of 3 allowed",
	}
	for _, text in rows do addRow(text, 48) end
	if state.Event then addRow("EVENT  ·  " .. tostring(state.Event.Name) .. " — " .. tostring(state.Event.Message), 62) end
	if state.PersistenceMode then addRow("Save mode  ·  " .. tostring(state.PersistenceMode), 42) end
end

local function freeRackSlot(rack: Model): number?
	local count = rack:GetAttribute("RackSlotCount") or 6
	local used = {}
	for _, child in rack:GetChildren() do
		if child:IsA("Model") then
			local slot = child:GetAttribute("RackSlot")
			if typeof(slot) == "number" then used[slot] = true end
		end
	end
	for slot = 1, count do if not used[slot] then return slot end end
	return nil
end
local function rackSlotPosition(rack: Model, slot: number): Vector3?
	if not rack.PrimaryPart then return nil end
	return (rack.PrimaryPart.CFrame * CFrame.new(0, -2.2 + (slot - 1) * 0.88, -0.12)).Position
end
local function renderBuild()
	pageTitle.Text = "BUILD  /  SERVER ROOM"
	pageHint.Text = if selected and Catalog.Items[selected] and Catalog.Items[selected].Kind == "Server" then "Selection only: target an open server rack slot. Open the rack panel with E; place with a separate world click. Minimize this panel if it blocks the 3D view." else "Select an item to preview only. Separate left-click on green floor to place; R rotates, Esc cancels. Minimize this panel if it covers your target."
	local autoRow = make("Frame", { Size = UDim2.new(1, -4, 0, 66), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list)
	corner(autoRow, 8)
	label(autoRow, "AUTO BUILD\nEstimate a balanced, compatible facility plan.", UDim2.new(0, 12, 0, 5), UDim2.new(0.67, -12, 1, -10), 11, C.Text, true)
	local autoButton = button(autoRow, "ANALYZE", UDim2.new(0.27, -8, 0, 38), C.Green)
	autoButton.AnchorPoint = Vector2.new(1, 0.5)
	autoButton.Position = UDim2.new(1, -8, 0.5, 0)
	autoButton.Activated:Connect(requestAutoBuildEstimate)
	local items = {}
	for id, item in Catalog.Items do table.insert(items, { Id = id, Item = item }) end
	table.sort(items, function(a, b) return (a.Item.Tier or 1) < (b.Item.Tier or 1) end)
	for _, entry in items do
		local itemId, item = entry.Id, entry.Item
		local row = make("Frame", { Size = UDim2.new(1, -4, 0, 62), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list)
		corner(row, 8)
		local itemTitle = item.Name .. "  ·  " .. formatMoney(item.Price) .. "  ·  Tier " .. tostring(item.Tier or 1)
		local itemStats = if item.Kind == "Server" then string.format("%d CPU  |  %d GB RAM  |  %d GB storage  |  %d W", item.CPU or 0, item.RAM or 0, item.Storage or 0, item.Power or 0) elseif item.Kind == "Cooling" then tostring(item.CoolingCapacity) .. " W cooling" elseif item.Kind == "Power" then tostring(item.PowerCapacity or item.GridCapacity or 0) .. " W capacity" elseif item.Kind == "Network" then tostring(item.NetworkCapacity) .. " Mbps" else item.Kind
		label(row, itemTitle .. "\n" .. itemStats, UDim2.new(0, 11, 0, 5), UDim2.new(0.72, -8, 1, -10), 10, C.Text, true)
		local choose = button(row, if selected == itemId then "SELECTED" else "BUILD", UDim2.new(0.25, -8, 0, 38), if selected == itemId then C.Blue else C.Panel)
		choose.AnchorPoint = Vector2.new(1, 0.5)
		choose.Position = UDim2.new(1, -8, 0.5, 0)
		choose.Activated:Connect(function()
			selected = itemId
			previewPosition = nil
			placementValid = false
			previewRack = nil
			previewSlot = nil
			sellMode = false
			if preview then preview:Destroy() end
			preview = Instance.new("Part")
			preview.Name = "LocalBuildPreview"
			preview.Size = item.RackSize or item.Size
			preview.Anchored = true
			preview.CanCollide = false
			preview.CanTouch = false
			preview.CanQuery = false
			preview.Material = Enum.Material.ForceField
			preview.Color = C.Blue
			preview.Transparency = 0.48
			preview.Parent = workspace
			placementValid = false
			pageHint.Text = if item.Kind == "Server" then "PREVIEW ONLY · Target a free slot in your open rack; a separate left-click installs." else "PREVIEW ONLY · Green means clear; separate left-click on your room floor places. R rotates, Esc cancels."
			setToast(if item.Kind == "Server" then item.Name .. " selected; preview only until you click an open rack slot." else item.Name .. " selected; preview only until you click the room floor.", true)
			updateView()
		end)
	end
end

local function addActionButton(parent: Instance, text: string, width: number, actionName: string, payload: any, color: Color3?)
	local b = button(parent, text, UDim2.new(0, width, 0, 34), color or C.Blue)
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -8, 0.5, 0)
	b.Activated:Connect(function() action(actionName, payload) end)
	return b
end
local function renderContracts()
	pageTitle.Text = "CLIENT CONTRACTS"
	pageHint.Text = "Recurring billing every 30 seconds. Capacity shortfalls create penalties and reduce reputation."
	for _, contract in state.Contracts or {} do
		local text = string.format("ACTIVE  ·  %s (%s)\nRequires %d CPU / %d RAM / %d storage / %d Mbps  ·  $%d per cycle  ·  %s",
			contract.Name, contract.Type, contract.CPU, contract.RAM, contract.Storage, contract.Bandwidth, contract.Reward, contract.LastResult or "Awaiting first billing cycle")
		addRow(text, 68)
	end
	for _, offer in state.Offers or {} do
		local row = make("Frame", { Size = UDim2.new(1, -4, 0, 75), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list)
		corner(row, 8)
		label(row, string.format("OFFER  ·  %s (%s)\n%d CPU / %d RAM / %d storage / %d Mbps  ·  %d%% reliability  ·  $%d / cycle",
			offer.Name, offer.Type, offer.CPU, offer.RAM, offer.Storage, offer.Bandwidth, math.floor(offer.Reliability * 100), offer.Reward), UDim2.new(0, 10, 0, 4), UDim2.new(0.67, -6, 1, -8), 10, C.Text, false)
		local accept = button(row, "ACCEPT", UDim2.new(0.16, -5, 0, 30), C.Green)
		accept.AnchorPoint = Vector2.new(1, 0.5); accept.Position = UDim2.new(0.84, -4, 0.5, 0)
		accept.Activated:Connect(function() action("AcceptContract", offer.Id) end)
		local decline = button(row, "DECLINE", UDim2.new(0.16, -5, 0, 30), C.Panel)
		decline.AnchorPoint = Vector2.new(1, 0.5); decline.Position = UDim2.new(1, -7, 0.5, 0)
		decline.Activated:Connect(function() action("DeclineContract", offer.Id) end)
	end
end
local function renderResearch()
	pageTitle.Text = "RESEARCH TREE"
	pageHint.Text = "Research is permanent and unlocks new equipment tiers and efficiency improvements."
	for _, tech in state.Research or {} do
		local row = make("Frame", { Size = UDim2.new(1, -4, 0, 62), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list)
		corner(row, 8)
		label(row, tech.Name .. "  ·  " .. formatMoney(tech.Cost) .. "\n" .. tech.Description .. (tech.Requires and ("  ·  Requires " .. tech.Requires) or ""), UDim2.new(0, 10, 0, 4), UDim2.new(0.72, -6, 1, -8), 10, C.Text, false)
		local b = button(row, if tech.Owned then "COMPLETE" else "RESEARCH", UDim2.new(0.23, -6, 0, 34), if tech.Owned then C.Green else C.Blue)
		b.AnchorPoint = Vector2.new(1, 0.5); b.Position = UDim2.new(1, -8, 0.5, 0)
		b.Activated:Connect(function() if not tech.Owned then action("Research", tech.Id) end end)
	end
end
local function renderStaff()
	pageTitle.Text = "EMPLOYEES"
	pageHint.Text = "Hire specialists for operational bonuses. Payroll is charged each billing cycle; maximum 12 staff."
	for _, employee in state.Employees or {} do
		local row = make("Frame", { Size = UDim2.new(1, -4, 0, 58), BackgroundColor3 = C.Panel2, BorderSizePixel = 0 }, list)
		corner(row, 8)
		label(row, employee.Name .. "  ·  hired " .. tostring(employee.Count) .. "\nRecruitment " .. formatMoney(employee.HireCost) .. "  ·  salary " .. formatMoney(employee.Salary) .. " / cycle", UDim2.new(0, 10, 0, 4), UDim2.new(0.72, -6, 1, -8), 10, C.Text, false)
		local b = button(row, "HIRE", UDim2.new(0.23, -6, 0, 34), C.Blue)
		b.AnchorPoint = Vector2.new(1, 0.5); b.Position = UDim2.new(1, -8, 0.5, 0)
		b.Activated:Connect(function() action("Hire", employee.Id) end)
	end
end
local function renderFinance()
	pageTitle.Text = "FINANCE"
	pageHint.Text = "Infrastructure revenue comes only from fulfilled customer contracts. Debt carries a 12% origination charge."
	addRow("Available cash  ·  " .. formatMoney(state.Cash) .. "\nOutstanding debt  ·  " .. formatMoney(state.Debt) .. "\nReputation  ·  " .. tostring(math.floor(state.Reputation or 50)) .. " / 100", 72)
	local borrowRow = addRow("Emergency credit facility\nBorrow up to $10,000 per transaction; total credit limit $25,000.", 66)
	addActionButton(borrowRow, "BORROW $2,000", 132, "Borrow", 2000, C.Gold)
	local debt = addRow("Debt repayment\nRepay $2,000 at a time; lower debt before expanding.", 66)
	addActionButton(debt, "REPAY $2,000", 132, "Repay", 2000, C.Blue)
	addRow("Current billing snapshot  ·  revenue " .. formatMoney(state.Revenue) .. "  /  expenses " .. formatMoney(state.Expenses), 54)
end
local function renderInfrastructure()
	pageTitle.Text = "INFRASTRUCTURE"
	pageHint.Text = "Live power, thermal and network constraints affect customer capacity and service availability."
	local rows = {
		"POWER  ·  " .. tostring(state.PowerLoad or 0) .. " W load / " .. tostring(math.floor(state.PowerCapacity or 0)) .. " W supply  ·  " .. tostring(math.floor((state.PowerUtilization or 0) * 100)) .. "% utilization",
		"BACKUP  ·  Generators add supply; UPS only supports temporary grid stress  ·  " .. tostring(state.BackupCapacity or 0) .. " W UPS",
		"COOLING  ·  " .. tostring(state.CoolingLoad or 0) .. " W heat / " .. tostring(state.CoolingCapacity or 0) .. " W capacity  ·  " .. tostring(state.Temperature or 22) .. "°C",
		"NETWORK  ·  " .. tostring(state.NetworkLoad or 0) .. " Mbps demand / " .. tostring(state.NetworkCapacity or 0) .. " Mbps capacity  ·  " .. tostring(state.Latency or 0) .. " ms latency",
		"SERVICE  ·  " .. tostring(math.floor((state.Availability or 0) * 100)) .. "% availability  ·  " .. tostring(math.floor((state.Reliability or 0) * 100)) .. "% reliability",
		"AUTOMATION  ·  Shortage throttles compute; contract checks are applied at the next 30-second billing cycle.",
	}
	for _, text in rows do addRow(text, 60) end
	if inspectionText then addRow("INSPECTED EQUIPMENT\n" .. inspectionText, 90) end
end
local function renderSettings()
	pageTitle.Text = "SETTINGS / EVENT LOG"
	pageHint.Text = "Manage interface visibility with B or the minimize button. Current saves use the server-authoritative profile."
	addRow("Save state  ·  " .. tostring(state.PersistenceMode or "Loading"), 52)
	for _, entry in state.EventLog or {} do addRow(os.date("!%H:%M", entry.At or os.time()) .. " UTC  ·  " .. tostring(entry.Name) .. " — " .. tostring(entry.Message), 56) end
	if #(state.EventLog or {}) == 0 then addRow("No incidents recorded. Events are bounded and recoverable.", 48) end
end

updateView = function()
	statLabels.Cash.Text = formatMoney(state.Cash or 0)
	statLabels.Profit.Text = formatMoney((state.Revenue or 0) - (state.Expenses or 0))
	statLabels.Servers.Text = tostring(state.Servers or 0) .. "  /  " .. tostring(state.Items or 0) .. " items"
	statLabels.Temperature.Text = tostring(state.Temperature or 22) .. "°C"
	statLabels.Temperature.TextColor3 = if (state.Temperature or 22) >= 40 then C.Red elseif (state.Temperature or 22) >= 34 then C.Gold else C.Blue
	plotText.Text = string.upper(tostring(state.PlotName or "UNASSIGNED")) .. "  ·  REP " .. tostring(math.floor(state.Reputation or 50)) .. "  ·  " .. tostring(state.Items or 0) .. "/" .. tostring(state.MaxItems or 40) .. " objects"
	clearPage()
	if currentPage == "Dashboard" then renderDashboard()
	elseif currentPage == "Build" then renderBuild()
	elseif currentPage == "Infrastructure" then renderInfrastructure()
	elseif currentPage == "Contracts" then renderContracts()
	elseif currentPage == "Research" then renderResearch()
	elseif currentPage == "Staff" then renderStaff()
	elseif currentPage == "Finance" then renderFinance()
	else renderSettings() end
end

local pages = { "Dashboard", "Build", "Infrastructure", "Contracts", "Research", "Staff", "Finance", "Settings" }
local function setPage(name: string)
	currentPage = name
	for pageName, b in pageButtons do b.BackgroundColor3 = if pageName == name then C.Blue else C.Panel2 end
	if name ~= "Build" and preview then preview:Destroy(); preview = nil; selected = nil; previewPosition = nil; previewRack = nil; previewSlot = nil; placementValid = false end
	updateView()
end
for order, name in pages do
	local b = button(nav, name, UDim2.new(0, if name == "Infrastructure" then 112 else math.max(78, #name * 8), 0, 32), C.Panel2)
	b.LayoutOrder = order
	pageButtons[name] = b
	b.Activated:Connect(function() setPage(name) end)
end

local function refreshPlot()
	plot, plotFloor = nil, nil
	local name = player:GetAttribute("PlotName")
	local folder = workspace:FindFirstChild("DataCenterPlots")
	local candidate = if typeof(name) == "string" and folder then folder:FindFirstChild(name) else nil
	if candidate and candidate:IsA("Model") then
		plot = candidate
		local floor = candidate:FindFirstChild("Floor")
		if floor and floor:IsA("BasePart") then plotFloor = floor end
	end
end
local function refreshState()
	local ok, result = pcall(function() return stateRequest:InvokeServer() end)
	if ok and typeof(result) == "table" then state = result; updateView() end
	refreshPlot()
end
local function clearBuild()
	selected, previewPosition, previewRack, previewSlot, rotation, sellMode = nil, nil, nil, nil, 0, false
	placementValid = false
	if preview then preview:Destroy(); preview = nil end
	setToast("Build selection cleared.", true)
	if currentPage == "Build" then updateView() end
end
local function itemIsUnlocked(item): boolean
	local tier = item.Tier or 1
	if tier <= 1 then return true end
	local required = if item.Kind == "Cooling" and tier >= 3 then "AdvancedCooling" elseif tier == 2 then "EnterpriseInfrastructure" elseif tier == 3 then "AdvancedCompute" elseif tier == 4 then "GPUComputing" else "AIComputing"
	for _, research in state.Research or {} do if research.Id == required then return research.Owned == true end end
	return false
end
local function pointIsOverInterface(x: number, y: number): boolean
	if autoOverlay.Visible then return true end
	if root.Visible then
		local p, s = root.AbsolutePosition, root.AbsoluteSize
		if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
	end
	if restoreButton.Visible then
		local p, s = restoreButton.AbsolutePosition, restoreButton.AbsoluteSize
		if x >= p.X and x <= p.X + s.X and y >= p.Y and y <= p.Y + s.Y then return true end
	end
	for _, object in player:WaitForChild("PlayerGui"):GetGuiObjectsAtPosition(x, y) do
		if object:IsA("GuiButton") and object.Visible then return true end
	end
	return false
end
local function placeSelectedAtWorld()
	if busy then return end
	if not selected or not previewPosition or not placementValid then setToast("The preview is invalid. Move to a green spot on your plot first.", false); return end
	if Catalog.Items[selected].Kind == "Server" and (not previewRack or not previewRack:GetAttribute("PanelOpen")) then setToast("Open an owned rack panel and target a free green server slot.", false); return end
	local itemId, position, itemRotation, rack = selected, previewPosition, rotation, previewRack
	local requestId = HttpService:GenerateGUID(false)
	busy = true
	task.spawn(function()
		local ok, success, message, newState = pcall(function() return placeRequest:InvokeServer(itemId, position, itemRotation, rack, requestId) end)
		busy = false
		if not ok then setToast("Server request failed; try again.", false); return end
		setToast(tostring(message), success)
		if typeof(newState) == "table" then state = newState; updateView() end
	end)
end
local function sellTarget()
	if busy then return end
	local target = mouse.Target
	local model = target and target:FindFirstAncestorOfClass("Model")
	if not model or model:GetAttribute("OwnerUserId") ~= player.UserId then setToast("Point at equipment on your own plot to sell it.", false); return end
	action("Sell", model)
end
rotateButton.Activated:Connect(function() rotation = (rotation + 90) % 360 end)
cancelButton.Activated:Connect(clearBuild)
sellButton.Activated:Connect(function()
	if sellMode then
		sellTarget()
	else
		sellMode = true
		selected = nil
		previewPosition = nil
		placementValid = false
		if preview then preview:Destroy(); preview = nil end
		sellButton.Text = "SELL: TARGET"
		setToast("Tap/click your equipment, then press SELL: TARGET.", true)
	end
end)
placeButton.Activated:Connect(function()
	setToast("Selection is preview-only. Click the green preview in the 3D room to place it.", true)
end)
hideButton.Activated:Connect(function() root.Visible = false; restoreButton.Visible = true end)
restoreButton.Activated:Connect(function() root.Visible = true; restoreButton.Visible = false end)
player:GetAttributeChangedSignal("PlotName"):Connect(refreshPlot)
ProximityPromptService.PromptTriggered:Connect(function(prompt, playerWhoTriggered)
	if playerWhoTriggered and playerWhoTriggered ~= player then return end
	local model = prompt:FindFirstAncestorOfClass("Model")
	if not model or model:GetAttribute("OwnerUserId") ~= player.UserId then return end
	local itemId = model:GetAttribute("ItemId")
	local item = Catalog.Items[itemId]
	if not item then return end
	local temp = model:GetAttribute("TemperatureC")
	inspectionText = string.format("%s  ·  %s\nCPU %s CU  |  RAM %s GB  |  Storage %s GB\nPower %s W  |  Heat %s W  |  Network %s Mbps\nReliability %s%%  |  Temperature %s°C  |  Panel %s",
		item.Name, tostring(item.Kind), tostring(item.CPU or 0), tostring(item.RAM or 0), tostring(item.Storage or 0),
		tostring(item.Power or 0), tostring(item.Heat or 0), tostring(item.Network or item.NetworkCapacity or 0),
		tostring(math.floor((item.Reliability or 1) * 100)), tostring(temp or "--"), tostring(model:GetAttribute("PanelOpen") and "OPEN" or "CLOSED"))
	setPage("Infrastructure")
	setToast("Equipment panel opened. Inspection telemetry refreshed.", true)
end)
feedbackEvent.OnClientEvent:Connect(function(success: boolean, message: string, newState: any)
	setToast(message, success)
	if typeof(newState) == "table" then state = newState; updateView() end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.Escape then
		if autoOverlay.Visible then closeAutoDialog() elseif selected then clearBuild() end
		return
	end
	if input.KeyCode == Enum.KeyCode.B and not processed then root.Visible = not root.Visible; restoreButton.Visible = not root.Visible end
	if processed then return end
	if input.KeyCode == Enum.KeyCode.R and selected then rotation = (rotation + 90) % 360 end
	if input.KeyCode == Enum.KeyCode.Delete and sellMode then sellTarget() end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local location = UserInputService:GetMouseLocation()
		if pointIsOverInterface(location.X, location.Y) then return end
		if sellMode then sellTarget()
		elseif selected and currentPage == "Build" then placeSelectedAtWorld() end
	end
end)

local function floorPlacementClear(item, position: Vector3, itemRotation: number, originX: number, originZ: number): boolean
	local localX, localZ = position.X - originX, position.Z - originZ
	local radians = math.rad(itemRotation)
	local halfX = (math.abs(math.cos(radians)) * item.Size.X + math.abs(math.sin(radians)) * item.Size.Z) / 2
	local halfZ = (math.abs(math.sin(radians)) * item.Size.X + math.abs(math.cos(radians)) * item.Size.Z) / 2
	if math.abs(localX) + halfX > 25 or math.abs(localZ) + halfZ > 21 then return false end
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
			and math.abs(itemCenterY - fixture.CenterY) < item.Size.Y / 2 + fixture.HalfY then return false end
	end
	local placedItems = plot:FindFirstChild("PlacedItems")
	if not placedItems then return false end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { placedItems }
	local size = item.Size - Vector3.new(0.08, 0.08, 0.08)
	return #workspace:GetPartBoundsInBox(CFrame.new(position) * CFrame.Angles(0, math.rad(itemRotation), 0), size, overlap) == 0
end

RunService.RenderStepped:Connect(function()
	if not selected or not preview or not plotFloor or not plot then
		previewPosition = nil
		previewRack = nil
		previewSlot = nil
		placementValid = false
		return
	end
	local item = Catalog.Items[selected]
	local mouseLocation = UserInputService:GetMouseLocation()
	local ray = camera:ScreenPointToRay(mouseLocation.X, mouseLocation.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = if item.Kind == "Server" then { plot } else { plotFloor }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000, params)
	if not hit then
		preview.Transparency = 1
		previewPosition = nil
		previewRack = nil
		previewSlot = nil
		placementValid = false
		return
	end
	if item.Kind == "Server" then
		local ancestor: Instance? = hit.Instance
		local rack: Model? = nil
		while ancestor and ancestor ~= plot do
			if ancestor:IsA("Model") and ancestor:GetAttribute("ItemId") == "Rack" then rack = ancestor; break end
			ancestor = ancestor.Parent
		end
		local slot = rack and rack:GetAttribute("OwnerUserId") == player.UserId and freeRackSlot(rack) or nil
		local slotPosition = if rack and slot then rackSlotPosition(rack, slot) else nil
		if not rack or not slot or not slotPosition or not rack.PrimaryPart then
			preview.Transparency = 1
			previewPosition = nil
			previewRack = nil
			previewSlot = nil
			placementValid = false
			return
		end
		preview.Size = item.RackSize or item.Size
		preview.CFrame = rack.PrimaryPart.CFrame * CFrame.new(0, -2.2 + (slot - 1) * 0.88, -0.12)
		placementValid = rack:GetAttribute("PanelOpen") == true and itemIsUnlocked(item)
		preview.Color = if placementValid then C.Green else C.Red
		preview.Transparency = 0.42
		previewPosition = slotPosition
		previewRack = rack
		previewSlot = slot
		return
	end
	previewRack = nil
	previewSlot = nil
	local originX, originZ = plot:GetAttribute("OriginX"), plot:GetAttribute("OriginZ")
	if typeof(originX) ~= "number" or typeof(originZ) ~= "number" then
		preview.Transparency = 1
		previewPosition = nil
		placementValid = false
		return
	end
	local grid = Catalog.GridSize
	local x = math.floor((hit.Position.X - originX) / grid + 0.5) * grid + originX
	local z = math.floor((hit.Position.Z - originZ) / grid + 0.5) * grid + originZ
	local position = Vector3.new(x, 0.5 + item.Size.Y / 2, z)
	placementValid = itemIsUnlocked(item) and floorPlacementClear(item, position, rotation, originX, originZ)
	preview.Size = item.Size
	preview.CFrame = CFrame.new(position) * CFrame.Angles(0, math.rad(rotation), 0)
	preview.Color = if placementValid then C.Green else C.Red
	preview.Transparency = 0.42
	previewPosition = position
end)

local function responsive()
	local width, height = camera.ViewportSize.X, camera.ViewportSize.Y
	local small = width < 650
	root.Size = if small then UDim2.fromScale(0.96, 0.94) else UDim2.fromScale(0.9, 0.84)
	scale.Scale = if width < 360 then 0.86 else 1
	statsLayout.CellSize = if small then UDim2.new(0.5, -4, 0, 40) else UDim2.new(0.25, -6, 1, 0)
	stats.Size = UDim2.new(1, -28, 0, if small then 88 else 94)
	nav.Position = UDim2.new(0, 14, 0, if small then 166 else 176)
	nav.Size = UDim2.new(1, -28, 0, 34)
	pageArea.Position = UDim2.new(0, 14, 0, if small then 206 else 218)
	pageArea.Size = UDim2.new(1, -28, 1, if small then -258 else -270)
	footer.Position = UDim2.new(0, 14, 1, -45)
	if small then
		rotateButton.Text = "ROTATE"
		cancelButton.Text = "CANCEL"
		sellButton.Text = if sellMode then "SELL TARGET" else "SELL"
		placeButton.Text = "PLACE"
	else
		rotateButton.Text = "ROTATE  ↻"
		cancelButton.Text = "CANCEL"
		sellButton.Text = if sellMode then "SELL TARGET" else "SELL MODE"
		placeButton.Text = "PLACE"
	end
end
responsive()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(responsive)
refreshPlot()
refreshState()
task.spawn(function()
	while screen.Parent do task.wait(3); refreshState() end
end)

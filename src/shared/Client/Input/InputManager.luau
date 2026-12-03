--[[
	InputManager.luau
	Управление действиями: клавиатура (переназначение), геймпад, мобильные кнопки.

	Действия: sprint (hold), crouch (toggle), flashlight, signals, shiftlock (tap),
	medkit. interact — через ProximityPrompt (клавиша синхронизируется с сервером).

	Shift и Shift Lock: по умолчанию одна клавиша LeftShift.
	Короткое нажатие — переключение Shift Lock; удержание — бег.
	Конфликты переназначения объясняются игроку в меню «Управление».
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local Bindings = require(Shared:WaitForChild("Bindings"))
local Classes = require(Shared:WaitForChild("Classes"))
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal"))
local MapOverlay = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("MapOverlay"))

local InputManager = {}

InputManager.ActionBegan = Signal.new() -- actionId
InputManager.ActionEnded = Signal.new() -- actionId
InputManager.StateChanged = Signal.new()

InputManager.State = {
	sprinting = false,
	crouching = false,
	shiftlock = false,
	uiBlocked = false,
}

local boundActions = {}

local function isBlocked()
	return InputManager.State.uiBlocked
end

-- ===== Действия =====
local handlers = {}

handlers.sprint = function(state)
	if isBlocked() then
		InputManager.State.sprinting = false
		InputManager.StateChanged:Fire()
		return
	end
	local down = state == Enum.UserInputState.Begin
	InputManager.State.sprinting = down
	InputManager.StateChanged:Fire()
	if down then
		InputManager.ActionBegan:Fire("sprint")
	else
		InputManager.ActionEnded:Fire("sprint")
	end
end

handlers.crouch = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		InputManager.State.crouching = not InputManager.State.crouching
		InputManager.StateChanged:Fire()
		if InputManager.State.crouching then
			InputManager.ActionBegan:Fire("crouch")
		else
			InputManager.ActionEnded:Fire("crouch")
		end
	end
end

handlers.flashlight = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		ClientState.Fire("FlashlightToggle", not ClientState.battery.active)
	end
end

handlers.signals = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		InputManager.ActionBegan:Fire("signals")
	end
end

handlers.ability = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		local profile = ClientState.profile or {}
		local classId = profile.equippedClass
		if classId then
			local classDef = Classes.Get(classId)
			if classDef.ability then
				ClientState.Fire("ActivateAbility", classDef.ability.id)
			end
		end
	end
end

handlers.medkit = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		ClientState.Fire("UseMedkit")
	end
end

-- Shift Lock: тап (короткое нажатие) переключает фиксацию камеры.
-- Если клавиша совпадает с бегом — удержание остаётся бегом.
local shiftPressAt = 0
local shiftTapThreshold = 0.28

handlers.shiftlock = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		shiftPressAt = os.clock()
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		if os.clock() - shiftPressAt < shiftTapThreshold then
			InputManager.State.shiftlock = not InputManager.State.shiftlock
			InputManager.ActionBegan:Fire(InputManager.State.shiftlock and "shiftlockOn" or "shiftlockOff")
			InputManager.StateChanged:Fire()
		end
		shiftPressAt = 0
	end
end

-- Прямое переключение (мобильная кнопка / геймпад).
function InputManager.ToggleShiftLock()
	InputManager.State.shiftlock = not InputManager.State.shiftlock
	InputManager.ActionBegan:Fire(InputManager.State.shiftlock and "shiftlockOn" or "shiftlockOff")
	InputManager.StateChanged:Fire()
end

function InputManager.SetSprint(value)
	InputManager.State.sprinting = value and true or false
	InputManager.StateChanged:Fire()
end

function InputManager.ToggleCrouch()
	InputManager.State.crouching = not InputManager.State.crouching
	InputManager.StateChanged:Fire()
end

-- ===== Бинды =====
local function keyFor(actionId)
	return ClientState.GetBinding(actionId)
end

handlers.map = function(state)
	if isBlocked() then
		return
	end
	if state == Enum.UserInputState.Begin then
		MapOverlay.Toggle()
	end
end

local function gamepadFor(actionId)
	local def = Bindings.ById[actionId]
	return def and def.defaultGamepad or nil
end

function InputManager.RebindAll()
	-- снять старые бинды
	for actionId, conn in pairs(boundActions) do
		if conn then
			pcall(function()
				ContextActionService:UnbindAction(conn)
			end)
		end
		boundActions[actionId] = nil
	end

	for actionId in pairs(handlers) do
		local keyCode = keyFor(actionId)
		local padKey = gamepadFor(actionId)
		if keyCode then
			local bindList = { keyCode }
			if padKey and padKey ~= keyCode then
				bindList[#bindList + 1] = padKey
			end
			local ok = pcall(function()
				ContextActionService:BindAction(
					actionId,
					function(name, state)
						handlers[actionId](state)
						return Enum.ContextActionResult.Sink
					end,
					false,
					table.unpack(bindList)
				)
			end)
			if ok then
				boundActions[actionId] = actionId
			end
		end
	end
end

-- Блокировка игрового ввода, пока открыто меню (вызывается UIManager).
function InputManager.SetUiBlocked(blocked)
	InputManager.State.uiBlocked = blocked
	if blocked then
		InputManager.State.sprinting = false
		InputManager.StateChanged:Fire()
	end
end

-- Режим перехвата клавиши для переназначения (меню «Управление»).
local captureConn = nil

function InputManager.CaptureNextKey(callback)
	if captureConn then
		captureConn:Disconnect()
	end
	captureConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local keyCode = input.KeyCode
			if captureConn then
				captureConn:Disconnect()
				captureConn = nil
			end
			callback(keyCode)
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			-- геймпад: принимаем кнопку
			local keyCode = input.KeyCode
			if keyCode ~= Enum.KeyCode.Unknown then
				if captureConn then
					captureConn:Disconnect()
					captureConn = nil
				end
				callback(keyCode)
			end
		end
	end)
end

-- Проверка конфликта: какая ещё action использует эту клавишу.
function InputManager.FindConflict(keyCode, exceptActionId)
	for actionId in pairs(Bindings.ById) do
		if actionId ~= exceptActionId then
			if keyFor(actionId) == keyCode then
				return actionId
			end
		end
	end
	return nil
end

function InputManager.Init()
	InputManager.RebindAll()
	ClientState.events.ProfileUpdated:Connect(function()
		InputManager.RebindAll()
	end)
end

return InputManager
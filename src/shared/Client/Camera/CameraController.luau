--[[
	CameraController.luau
	Shift Lock, покачивание камеры при беге, наклон вперёд, тряска.
	Всё отключается в настройках (cameraBob / cameraShake).

	Shift Lock: клавиша Shift «проваливается» через ContextActionService (Sink),
	поэтому встроенный системный Shift Lock движка не конфликтует с нашим.
	Короткое нажатие Shift — переключение фиксации (MouseBehavior.LockCenter);
	удержание — бег. На геймпаде — правый стик (R3), на мобильных — экранная кнопка.

	Покачивание/наклон/тряска — через Humanoid.CameraOffset: без накопления
	ошибок CFrame, отключается в настройках.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local InputManager = require(Shared:WaitForChild("Client"):WaitForChild("Input"):WaitForChild("InputManager"))

local CameraController = {}

local player = Players.LocalPlayer

local bobPhase = 0
local shakePower = 0
local shakeTime = 0
local uiBlocked = false

local function getHumanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function applyMouseBehavior()
	if not UserInputService then
		return
	end
	if InputManager.State.shiftlock and not uiBlocked then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

function CameraController.Init()
	InputManager.ActionBegan:Connect(function(action)
		if action == "shiftlockOn" or action == "shiftlockOff" then
			applyMouseBehavior()
		end
	end)

	-- тряска от событий (скримеры, атака)
	ClientState.events.CameraShake:Connect(function(impulse)
		if not ClientState.settings.cameraShake then
			return
		end
		shakePower = math.max(shakePower, impulse or 0.5)
		shakeTime = 0.55
	end)

	-- покачивание/наклон/тряска
	RunService:BindToRenderStep("BlackBorCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local hum = getHumanoid()
		if not hum then
			return
		end
		local settings = ClientState.settings
		local targetOffsetY = 0
		local targetOffsetZ = 0

		local moving = hum.MoveDirection.Magnitude > 0.1
		local downed = hum:GetAttribute("Downed") == true
		local sprinting = InputManager.State.sprinting and moving and not downed

		if sprinting and settings.cameraBob then
			bobPhase += dt * 11
			targetOffsetY = math.sin(bobPhase) * 0.09
			targetOffsetZ = 0.22 -- наклон вперёд при беге
		elseif moving and settings.cameraBob and hum:GetAttribute("Crouching") == true then
			bobPhase += dt * 5
			targetOffsetY = math.sin(bobPhase) * 0.035
		else
			bobPhase = 0
		end

		local shakeY, shakeZ = 0, 0
		if shakeTime > 0 then
			shakeTime = math.max(0, shakeTime - dt)
			shakePower = math.max(0, shakePower - dt * 1.4)
			shakeY = (math.random() - 0.5) * shakePower * 0.4
			shakeZ = (math.random() - 0.5) * shakePower * 0.25
		end

		local cur = hum.CameraOffset
		hum.CameraOffset = cur:Lerp(Vector3.new(0, targetOffsetY + shakeY, targetOffsetZ + shakeZ), math.min(dt * 12, 1))
	end)

	-- чувствительность мыши из профиля
	ClientState.events.ProfileUpdated:Connect(function()
		local ok = pcall(function()
			local userGameSettings = UserSettings():GetService("UserGameSettings")
			userGameSettings.MouseDeltaSensitivity = ClientState.settings.sensitivity
		end)
		if not ok then
			-- Настройки пользователя могут быть недоступны — не критично.
		end
		applyMouseBehavior()
	end)
end

-- Вызывается UIManager при открытии/закрытии окон.
function CameraController.OnUiBlocked(blocked)
	uiBlocked = blocked and true or false
	applyMouseBehavior()
end

return CameraController
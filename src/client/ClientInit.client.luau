--[[
	ClientInit.client.luau
	Точка входа клиента: состояние, UI, ввод, камера, персонаж, отрисовка фонаря.
	Клиент отвечает ТОЛЬКО за интерфейс и локальные эффекты; вся игровая логика —
	на сервере.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))

local UIManager = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("UIManager"))
local Hud = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("Hud"))
local MapOverlay = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("MapOverlay"))
local Menu = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("Menu"))
local MobileControls = require(Shared:WaitForChild("Client"):WaitForChild("UI"):WaitForChild("MobileControls"))
local InputManager = require(Shared:WaitForChild("Client"):WaitForChild("Input"):WaitForChild("InputManager"))
local CameraController = require(Shared:WaitForChild("Client"):WaitForChild("Camera"):WaitForChild("CameraController"))

local player = Players.LocalPlayer

-- ===== Экранный GUI-контейнер =====
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "BlackBorHud"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 5
screenGui.Parent = player:WaitForChild("PlayerGui")

-- Состояние + remotes
local ok = ClientState.Init()
if not ok then
	warn("[BlackBor] Клиент не запущен: не удалось подключиться к серверным удалённым вызовам.")
	return
end

-- ===== Инициализация модулей =====
Hud.Init(screenGui)
Menu.Init(screenGui)
MapOverlay.Init(screenGui)
InputManager.Init()
CameraController.Init()
MobileControls.Init(screenGui)

-- блокировка ввода на время меню + откат камеры
UIManager.Init(screenGui, function(blocked)
	InputManager.SetUiBlocked(blocked)
	CameraController.OnUiBlocked(blocked)
end)

-- ===== Виртуальный ввод выносливости для камеры =====
-- (сервер считает выносливость и шлёт класс-модификаторы; клиент лишь рисует)
task.spawn(function()
	while true do
		task.wait(0.2)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			local attrs = hum:GetAttributes()
			local stamina = attrs.Stamina
			if stamina ~= nil then
				ClientState.events.StaminaChanged:Fire(stamina)
			end
			local maxHp = hum.MaxHealth
			if maxHp and maxHp > 0 then
				ClientState.events.HealthChanged:Fire(hum.Health / maxHp)
			end
		end
	end
end)

-- ===== Персонаж (локомоция/усталость/присед/падение) =====
local CharacterController = require(Shared:WaitForChild("Client"):WaitForChild("Character"):WaitForChild("CharacterController"))
CharacterController.Init(player)

-- ===== Отрисовка фонаря (только визуал; логика на сервере) =====
local FlashlightRender = require(Shared:WaitForChild("Client"):WaitForChild("FlashlightRender"))
FlashlightRender.Init(player)

-- ===== Подсказка про мобильный режим =====
if UserInputService and UserInputService.TouchEnabled then
	task.delay(3, function()
		ClientState.events.Toast:Fire("Мобильные кнопки: джойстик слева, действия справа. Взаимодействие — кнопки подсказок.", "info", 6)
	end)
end

print("[BlackBor] Клиент инициализирован.")
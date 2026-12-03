--[[
	CharacterController.luau
	Состояние персонажа клиента: скорость (бег/присед),attributes для камеры и HUD,
	падение (связано с серверным DownedState), Attributes Stamina/Crouching/Downed.

	Сервер авторитетен по усталости и состоянию; клиент лишь рендерит и
	передаёт намерения (бег/присед) через InputManager.

	Здесь же — локальные анимации ног (процедурные, без ассетов):
	"шаги" имитируются через BodyVelocity-толки при движении.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))
local InputManager = require(Shared:WaitForChild("Client"):WaitForChild("Input"):WaitForChild("InputManager"))

local CharacterController = {}

local player = Players.LocalPlayer

function CharacterController.Init(p)
	player = p

	local function onCharacterAdded(char)
		local hum = char:WaitForChild("Humanoid")
		
		-- начальные attributes
		hum:SetAttribute("Crouching", false)
		hum:SetAttribute("Downed", false)

		-- следование за биндом приседа (toggle)
		local crouchConn = InputManager.StateChanged:Connect(function()
			if not hum or not hum.Parent then
				return
			end
			local crouching = InputManager.State.crouching
			hum:SetAttribute("Crouching", crouching)
			hum.WalkSpeed = crouching and 9 or 16
		end)

		-- намерение бега (авторитарная скорость на сервере)
		local sprintConn = InputManager.StateChanged:Connect(function()
			if not hum or not hum.Parent then
				return
			end
			if hum:GetAttribute("Downed") then
				return
			end
			player:SetAttribute("WantSprint", InputManager.State.sprinting)
			player:SetAttribute("Crouching", InputManager.State.crouching)
		end)

		-- Downed из сервера
		local downedConn = ClientState.events.Downed:Connect(function(target, downed)
			if target == player then
				hum:SetAttribute("Downed", downed)
				if downed then
					-- падаем: снижаем скорость и высоту прыжка
					hum.WalkSpeed = 4
					hum.JumpPower = 0
				else
					hum.WalkSpeed = 16
					hum.JumpPower = 50
				end
			end
		end)

		char.AncestryChanged:Connect(function()
			if not char.Parent then
				crouchConn:Disconnect()
				downedConn:Disconnect()
				sprintConn:Disconnect()
			end
		end)
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

return CharacterController
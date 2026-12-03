--[[
	FlashlightRender.luau
	Клиентский рендер фонаря: точечный источник света, закрепленный на персонаже.
	Вся игровая логика (заряды, шум) — на сервере; клиент лишь рисует.

	Свет не должен мешать: слабый, тёплый, с небольшой дистанцией.
	При разряде — мигание; при выключении — плавно гаснет.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local ClientState = require(Shared:WaitForChild("Client"):WaitForChild("ClientState"))

local FlashlightRender = {}

local player = Players.LocalPlayer
local light = nil
local lightParent = nil
local targetIntensity = 0
local currentIntensity = 0

function FlashlightRender.Init(p)
	player = p

	local function onCharacterAdded(char)
		-- убираем старый свет
		if lightParent then
			lightParent:Destroy()
			lightParent = nil
		end

		-- создаём PointLight на Head
		local head = char:WaitForChild("Head")
		lightParent = Instance.new("Part")
		lightParent.Name = "FlashlightLight"
		lightParent.Size = Vector3.new(0.2, 0.2, 0.2)
		lightParent.Transparency = 1
		lightParent.Anchored = false
		lightParent.CanCollide = false
		lightParent.Massless = true
		lightParent.CFrame = head.CFrame
		lightParent.Parent = char

		light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 240, 200)
		light.Range = 14
		light.Brightness = 0
		light.Shadows = false -- экономим на мобильных
		light.Parent = lightParent

		-- Weld к Head, чтобы свет следовал за персонажем
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = lightParent
		weld.Parent = lightParent

		-- обновление позиции/интенсивности
		local conn
		conn = RunService.Heartbeat:Connect(function(dt)
			if not lightParent or not lightParent.Parent or not char.Parent then
				conn:Disconnect()
				return
			end
			lightParent.CFrame = head.CFrame * CFrame.new(0, 0, -1.2)

			-- целевая интенсивность из ClientState
			if ClientState.battery.active and ClientState.battery.charges > 0 then
				targetIntensity = 1.6
			else
				targetIntensity = 0
			end

			-- мигание при низком заряде
			if ClientState.battery.active and ClientState.battery.secondsLeft <= 15 and ClientState.battery.secondsLeft > 0 then
				if math.random() < 0.1 then
					targetIntensity = targetIntensity * 0.3
				end
			end

			-- плавное изменение
			currentIntensity = currentIntensity + (targetIntensity - currentIntensity) * math.min(dt * 8, 1)
			light.Brightness = currentIntensity
		end)

		char.AncestryChanged:Connect(function()
			if not char.Parent then
				conn:Disconnect()
			end
		end)
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end

return FlashlightRender
--[[
	Monster.luau
	Процедурный rig монстра: высокий (~в 1.5 раза выше персонажа), сутулый,
	с длинными руками и бледными тусклыми глазами (НЕ яркий маяк:
	маленькая сфера с минимальным свечением).

	Анимация — процедурная: покадровый пересчёт CFrame частей от корня.
	Если владелец проекта задаст Assets.Animations.MonsterWalk/MonsterAttack
	и подставит модель в Assets.Meshes.Monster — код можно расширить точкой
	Monster.UseCustomModel (см. MapService/MonsterService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local Config = require(Shared:WaitForChild("Config"))

local Monster = {}

local DARK_FLESH = Color3.fromRGB(52, 54, 50)
local PALE_EYE = Color3.fromRGB(190, 196, 178)

-- Собрать rig. Возвращает таблицу rig с методом Update.
function Monster.Build(parent)
	local H = Config.Monster.HeightScale * 5.6 -- ~8.4 стада (studs) при персонаже ~5.6
	local model = Instance.new("Model")
	model.Name = "MonsterRig"

	local function part(name, size, color, cf)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Slate
		p.CFrame = cf or CFrame.new()
		p.CastShadow = true
		p.Parent = model
		return p
	end

	local root = part("Root", Vector3.new(2, 1, 2), DARK_FLESH)
	root.Transparency = 1
	root.CanQuery = true -- для лучей/raycast

	local hipY = H * 0.46
	local legLen = hipY
	local torsoH = H * 0.34
	local shoulderY = hipY + torsoH * 0.92

	-- Ноги (длинные, тонкие)
	local legL = part("LegL", Vector3.new(0.45, legLen, 0.45), DARK_FLESH)
	local legR = part("LegR", Vector3.new(0.45, legLen, 0.45), DARK_FLESH)
	-- Таз
	local pelvis = part("Pelvis", Vector3.new(1.1, 0.7, 0.7), DARK_FLESH)
	-- Сутулый торс (наклон вперёд)
	local torso = part("Torso", Vector3.new(1.5, torsoH, 0.9), DARK_FLESH)
	-- Голова (маленькая, опущена вперёд)
	local head = part("Head", Vector3.new(0.8, 0.75, 0.85), DARK_FLESH)

	-- Глаза: тусклые, маленькие (не маяк)
	local function eye(offsetX)
		local e = Instance.new("Part")
		e.Name = "Eye"
		e.Shape = Enum.PartType.Ball
		e.Size = Vector3.new(0.16, 0.16, 0.16)
		e.Color = PALE_EYE
		e.Material = Enum.Material.Neon
		e.Anchored = false
		e.CanCollide = false
		e.CanQuery = false
		e.CFrame = CFrame.new(offsetX, 0.08, 0.44)
		e.Parent = head
		return e
	end
	eye(-0.18)
	eye(0.18)
	local eyeLight = Instance.new("PointLight")
	eyeLight.Color = PALE_EYE
	eyeLight.Range = 5
	eyeLight.Brightness = 0.22
	eyeLight.Shadows = false
	eyeLight.Parent = head

	-- Руки: очень длинные (плечо + предплечье), достают до колен
	local armLen = H * 0.34
	local upperL = part("UpperArmL", Vector3.new(0.36, armLen, 0.36), DARK_FLESH)
	local foreL = part("ForeArmL", Vector3.new(0.3, armLen * 0.9, 0.3), DARK_FLESH)
	local upperR = part("UpperArmR", Vector3.new(0.36, armLen, 0.36), DARK_FLESH)
	local foreR = part("ForeArmR", Vector3.new(0.3, armLen * 0.9, 0.3), DARK_FLESH)

	model.PrimaryPart = root

	local rig = {
		model = model,
		root = root,
		head = head,
		parts = {
			legL = legL, legR = legR, pelvis = pelvis, torso = torso, head = head,
			upperL = upperL, foreL = foreL, upperR = upperR, foreR = foreR,
		},
		H = H,
		hipY = hipY,
		legLen = legLen,
		torsoH = torsoH,
		shoulderY = shoulderY,
		armLen = armLen,
		phase = 0,
		attackT = 0,
	}

	-- Позиционирование всех частей от rootCF.
	-- Локальное пространство root: +Z — вперёд по движению, Y — вверх.
	function rig.Apply(rootCF, moveSpeed)
		local p = rig.parts
		local hunch = math.rad(20) -- сутулость
		p.pelvis.CFrame = rootCF * CFrame.new(0, hipY, 0)
		p.torso.CFrame = rootCF * CFrame.new(0, hipY + torsoH * 0.45, 0.1) * CFrame.Angles(hunch, 0, 0)
		p.head.CFrame = rootCF * CFrame.new(0, shoulderY + 0.25, 0.42) * CFrame.Angles(math.rad(30), 0, 0)

		local swing = math.sin(rig.phase) * math.min(moveSpeed / 12, 1) * 0.55
		local swing2 = math.sin(rig.phase + math.pi) * math.min(moveSpeed / 12, 1) * 0.55

		-- ноги
		p.legL.CFrame = rootCF * CFrame.new(-0.38, hipY, 0) * CFrame.Angles(swing, 0, 0) * CFrame.new(0, -legLen / 2, 0)
		p.legR.CFrame = rootCF * CFrame.new(0.38, hipY, 0) * CFrame.Angles(swing2, 0, 0) * CFrame.new(0, -legLen / 2, 0)

		-- руки: качаются в противофазе; при атаке — задираются вверх
		local attackLift = rig.attackT > 0 and math.rad(-70 * math.min(rig.attackT / 0.35, 1)) or 0
		local armSwingA = swing2 * 0.8 + attackLift
		local armSwingB = swing * 0.8 + attackLift * 0.85

		local function arm(upper, fore, sideX, ang)
			local shoulder = rootCF * CFrame.new(sideX, shoulderY - 0.1, 0.15) * CFrame.Angles(hunch * 0.6, 0, 0)
			local uCF = shoulder * CFrame.Angles(ang, 0, 0) * CFrame.new(0, -armLen / 2, 0)
			upper.CFrame = uCF
			local elbow = uCF * CFrame.new(0, -armLen / 2, 0) * CFrame.Angles(math.rad(12) + math.abs(ang) * 0.4, 0, 0)
			fore.CFrame = elbow * CFrame.new(0, -armLen * 0.45, 0)
		end
		arm(p.upperL, p.foreL, -0.85, armSwingA)
		arm(p.upperR, p.foreR, 0.85, armSwingB)
	end

	-- Шаг анимации: moveSpeed — текущая скорость (стады/с).
	function rig.Update(dt, moveSpeed, attacking)
		rig.phase += dt * (2.2 + moveSpeed * 0.35)
		if attacking then
			rig.attackT += dt
			if rig.attackT > 1.2 then
				rig.attackT = 0
			end
		else
			rig.attackT = 0
		end
	end

	return rig
end

-- Удалить rig с мира.
function Monster.Remove(rig)
	if rig and rig.model then
		rig.model:Destroy()
	end
end

return Monster
--[[
	Forest.luau
	Генерация леса: деревья, кусты, камни. Деревья НЕ ставятся на тропы,
	возле ориентиров и у точек спавна — тропы и ориентиры должны читаться.
	Генерация детерминирована сидом матча для стабильной раскладки.
]]

local Props = require(script.Parent.Props)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("BlackBor")
local World = require(Shared:WaitForChild("World"))

local Forest = {}

-- Проверка: точка не слишком близко ни к одной тропе.
local function nearRoute(pos, minDist)
	for _, route in ipairs(World.PatrolRoutes) do
		for i = 1, #route - 1 do
			local a, b = route[i], route[i + 1]
			-- расстояние от точки до отрезка (XZ)
			local ap = Vector3.new(pos.X - a.X, 0, pos.Z - a.Z)
			local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local denom = math.max(ab.X * ab.X + ab.Z * ab.Z, 0.001)
			local t = math.max(0, math.min(1, (ap.X * ab.X + ap.Z * ab.Z) / denom))
			local closest = Vector3.new(a.X + ab.X * t, 0, a.Z + ab.Z * t)
			if (closest - pos).Magnitude < minDist then
				return true
			end
		end
	end
	return false
end

-- Проверка: точка в стороне от ориентиров.
local function nearLandmark(pos, minDist)
	for _, lm in pairs(World.Landmarks) do
		if (lm.pos - pos).Magnitude < minDist then
			return true
		end
	end
	return false
end

-- Зона лесопилки: там деревьев меньше (рубки).
local function inSawmillCut(pos)
	return pos.X > 150 and pos.X < 265 and pos.Z > -80 and pos.Z < 60
end

function Forest.Populate(parent, rng, treeCount)
	local half = World.HalfSize - 12
	local placed = 0
	local attempts = 0
	local maxAttempts = treeCount * 6

	while placed < treeCount and attempts < maxAttempts do
		attempts += 1
		local x = rng:NextNumber(-half, half)
		local z = rng:NextNumber(-half, half)
		local pos = Vector3.new(x, World.GroundY, z)

		if nearRoute(pos, 7) then
			-- тропа свободна
		elseif nearLandmark(pos, 26) then
			-- ориентир свободен
		elseif inSawmillCut(pos) and rng:NextNumber() < 0.7 then
			-- на лесопилке реже
		else
			Props.Tree(parent, pos, rng, 0.85 + rng:NextNumber() * 0.5)
			placed += 1
		end
	end

	-- кусты и камни вдоль троп (чуть дальше деревьев) — видимость троп сохраняется
	for _, route in ipairs(World.PatrolRoutes) do
		for i = 1, #route - 1 do
			local a, b = route[i], route[i + 1]
			local segLen = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Magnitude
			local n = math.floor(segLen / 26)
			for k = 0, n do
				if rng:NextNumber() < 0.55 then
					local t = (k + rng:NextNumber()) / math.max(n, 1)
					local base = a:Lerp(b, math.max(0, math.min(1, t)))
					local side = (rng:NextNumber() < 0.5 and -1 or 1) * (5.5 + rng:NextNumber() * 4)
					local dir = (b - a)
					local perp = Vector3.new(-dir.Z, 0, dir.X).Unit * side
					local pos = base + perp
					if math.abs(pos.X) < half and math.abs(pos.Z) < half and not nearLandmark(pos, 16) then
						if rng:NextNumber() < 0.6 then
							Props.Bush(parent, Vector3.new(pos.X, World.GroundY, pos.Z), rng)
						else
							Props.Rock(parent, Vector3.new(pos.X, World.GroundY, pos.Z), rng)
						end
					end
				end
			end
		end
	end

	return placed
end

-- Границы карты: густая «стена» деревьев по периметру (визуальная + Коллизия).
function Forest.BorderWalls(parent, rng)
	local half = World.HalfSize - 4
	local step = 9
	for x = -half, half, step do
		Props.Tree(parent, Vector3.new(x, 0, -half), rng, 1.3)
		Props.Tree(parent, Vector3.new(x, 0, half), rng, 1.3)
	end
	for z = -half + step, half - step, step do
		Props.Tree(parent, Vector3.new(-half, 0, z), rng, 1.3)
		Props.Tree(parent, Vector3.new(half, 0, z), rng, 1.3)
	end
end

return Forest
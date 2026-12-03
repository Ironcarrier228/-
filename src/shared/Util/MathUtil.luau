--[[
	MathUtil.luau
	Математические помощники: клампы, интерполяция, расстояния, взвешенный выбор.
]]

local MathUtil = {}

function MathUtil.Clamp(v, lo, hi)
	if v < lo then
		return lo
	end
	if v > hi then
		return hi
	end
	return v
end

function MathUtil.Lerp(a, b, t)
	return a + (b - a) * MathUtil.Clamp(t, 0, 1)
end

-- Расстояние по горизонтали (XZ), стады.
function MathUtil.Dist2D(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Расстояние 3D.
function MathUtil.Dist3D(a, b)
	return (a - b).Magnitude
end

-- Случайный элемент списка.
function MathUtil.Pick(rng, list)
	if #list == 0 then
		return nil
	end
	return list[rng:NextInteger(1, #list)]
end

-- Взвешенный выбор: weights[i] вес элемента list[i].
function MathUtil.WeightedPick(rng, list, weights)
	local total = 0
	for _, w in ipairs(weights) do
		total += w
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber() * total
	local acc = 0
	for i, w in ipairs(weights) do
		acc += w
		if roll <= acc then
			return list[i]
		end
	end
	return list[#list]
end

-- Перемешать список (Fisher-Yates) с возвратом нового списка.
function MathUtil.Shuffle(rng, list)
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

-- Выбор N уникальных элементов из списка.
function MathUtil.Sample(rng, list, count)
	local shuffled = MathUtil.Shuffle(rng, list)
	local out = {}
	for i = 1, math.min(count, #shuffled) do
		out[i] = shuffled[i]
	end
	return out
end

-- Направление (азимут) от a к b в градусах, 0 = север (+Z), по часовой.
function MathUtil.BearingDeg(a, b)
	local dx = b.X - a.X
	local dz = b.Z - a.Z
	local deg = math.deg(math.atan2(dx, dz))
	if deg < 0 then
		deg += 360
	end
	return deg
end

-- Коротчайшая разница углов в градусах (-180..180).
function MathUtil.AngleDelta(a, b)
	local d = (b - a) % 360
	if d > 180 then
		d -= 360
	end
	return d
end

-- Сидированный ГСЧ матча: детерминированная раскладка при одном сиде.
function MathUtil.NewRng(seed)
	return Random.new(seed)
end

-- Округление до шага (для пеленга: 15 градусов).
function MathUtil.RoundTo(v, step)
	return math.floor(v / step + 0.5) * step
end

return MathUtil
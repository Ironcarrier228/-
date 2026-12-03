-- Threat (ModuleScript, ServerScriptService.Main.Threat)
-- "The forest remembers": one threat value per match, fed by noise, light,
-- worn paths and a split-up team. The monster reads it to decide what to do.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local TH = Config.Threat

local Threat = {}
Threat.__index = Threat

function Threat.new()
	return setmetatable({
		value = 0,
		cells = {},        -- [key] = team-seconds spent there
		hotspot = nil,     -- last loud/bright position
		hotspotT = -999,
		hotspotWeight = 0,
		log = { noise = 0, light = 0, paths = 0, split = 0 }, -- totals for the end screen
	}, Threat)
end

function Threat:cellKey(pos)
	local s = TH.CellSize
	return math.floor(pos.X / s) .. ":" .. math.floor(pos.Z / s)
end

function Threat:cellCenter(key)
	local x, z = string.match(key, "(-?%d+):(-?%d+)")
	local s = TH.CellSize
	return Vector3.new((tonumber(x) + 0.5) * s, 0, (tonumber(z) + 0.5) * s)
end

-- Something loud or bright happened at pos
function Threat:add(amount, pos)
	self.value = math.clamp(self.value + amount, 0, TH.Max)
	if pos and amount > 0 then
		self:mark(pos, amount)
	end
end

function Threat:mark(pos, weight)
	local now = os.clock()
	-- a newer, or a stronger, event replaces the remembered hotspot
	if now - self.hotspotT > 12 or weight >= self.hotspotWeight then
		self.hotspot = pos
		self.hotspotT = now
		self.hotspotWeight = weight
	end
end

-- members: array of { pos, sprinting, crouching, moving, flash, noiseMult, reviving }
function Threat:tick(dt, members)
	local delta = -TH.Decay * dt
	local loudest, loudestScore = nil, 0
	local worn = false
	for _, m in ipairs(members) do
		local noise = 0
		if m.sprinting then
			noise = TH.Sprint
		elseif m.moving then
			noise = m.crouching and TH.Crouch or TH.Walk
		end
		noise *= m.noiseMult or 1
		if m.reviving then
			noise += TH.Revive
		end
		local lightAmt = m.flash and TH.Light or 0
		delta += (noise + lightAmt) * dt
		self.log.noise += noise * dt
		self.log.light += lightAmt * dt
		local score = noise * 2 + lightAmt
		if score > loudestScore then
			loudest, loudestScore = m.pos, score
		end
		local key = self:cellKey(m.pos)
		self.cells[key] = (self.cells[key] or 0) + dt
		if self.cells[key] > TH.CellHot then
			worn = true
		end
	end
	if worn then
		delta += TH.WornPath * dt
		self.log.paths += TH.WornPath * dt
	end
	-- split-up or together
	if #members >= 2 then
		local maxD = 0
		for i = 1, #members do
			for j = i + 1, #members do
				maxD = math.max(maxD, (members[i].pos - members[j].pos).Magnitude)
			end
		end
		if maxD > TH.SplitDistance then
			delta += TH.Split * dt
			self.log.split += TH.Split * dt
		elseif maxD < TH.TogetherDistance then
			delta -= TH.Together * dt
		end
	end
	if loudest and loudestScore > 0.3 then
		self:mark(loudest, loudestScore)
	end
	self.value = math.clamp(self.value + delta, 0, TH.Max)
	return self:tier()
end

function Threat:tier()
	local t = 0
	for i, limit in ipairs(TH.Tiers) do
		if self.value >= limit then
			t = i
		end
	end
	return t
end

-- Most-used cell near a position (the monster likes to wait on worn paths)
function Threat:wornCellNear(pos, radius)
	local best, bestCount = nil, TH.CellHot * 0.5
	for key, count in pairs(self.cells) do
		if count > bestCount then
			local c = self:cellCenter(key)
			local d = (Vector3.new(pos.X, 0, pos.Z) - c).Magnitude
			if d < radius and d > 40 then
				best, bestCount = c, count
			end
		end
	end
	return best
end

-- The hotspot if it is recent enough
function Threat:recentHotspot(maxAge)
	if self.hotspot and os.clock() - self.hotspotT <= maxAge then
		return self.hotspot
	end
	return nil
end

return Threat

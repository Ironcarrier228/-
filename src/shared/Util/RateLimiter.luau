--[[
	RateLimiter.luau
	Токен-бакет для защиты RemoteEvent от флуда (сервер).
	Один лимитер на (игрок, действие).
]]

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(capacity, refillPerSec)
	return setmetatable({
		_capacity = capacity,
		_refill = refillPerSec,
		_tokens = capacity,
		_last = os.clock(),
	}, RateLimiter)
end

function RateLimiter.Try(self)
	local now = os.clock()
	local delta = now - self._last
	self._last = now
	self._tokens = math.min(self._capacity, self._tokens + delta * self._refill)
	if self._tokens >= 1 then
		self._tokens -= 1
		return true
	end
	return false
end

-- Сброс при новом матче/переподключении.
function RateLimiter.Reset(self)
	self._tokens = self._capacity
	self._last = os.clock()
end

return RateLimiter
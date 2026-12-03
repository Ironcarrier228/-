--[[
	Signal.luau
	Лёгкая реализация события (Bind/Connect/Once/Wait/Fire).
	Используется на сервере и клиенте вместо Bindable-обёрток.
]]

local Signal = {}
Signal.__index = Signal

function Signal.new()
	return setmetatable({ _handlers = {} }, Signal)
end

function Signal.Connect(self, fn)
	if type(fn) ~= "function" then
		error("Signal:Connect ожидает функцию", 2)
	end
	table.insert(self._handlers, fn)
	local conn = {
		Connected = true,
		Disconnect = function(c)
			if not c.Connected then
				return
			end
			c.Connected = false
			for i, h in ipairs(self._handlers) do
				if h == fn then
					table.remove(self._handlers, i)
					break
				end
			end
		end,
	}
	return conn
end

function Signal.Once(self, fn)
	local conn
	conn = self:Connect(function(...)
		if conn then
			conn:Disconnect()
		end
		fn(...)
	end)
	return conn
end

-- Простое ожидание: возвращает значения первого Ffire.
function Signal.Wait(self)
	local co = coroutine.running()
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		task.spawn(co, ...)
	end)
	return coroutine.yield()
end

function Signal.Fire(self, ...)
	-- Копия, чтобы обработчики могли отписываться во время Ffire.
	local handlers = {}
	for i, h in ipairs(self._handlers) do
		handlers[i] = h
	end
	for _, h in ipairs(handlers) do
		task.spawn(h, ...)
	end
end

function Signal.Destroy(self)
	table.clear(self._handlers)
end

return Signal
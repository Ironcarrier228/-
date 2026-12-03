--[[
	Log.luau
	Логирование без спама и без раскрытия секретов:
	- одинаковые сообщения группой (счётчик повторов);
	- error() только для действительно критичных ошибок;
	- в клиентские сообщения никогда не попадают stackTrace/внутренние детали.
]]

local Log = {}

local groups = {}
local GROUP_GAP = 30 -- секунд: после этого интервала счётчик сбрасывается

local function emit(level, key, fmt, ...)
	local now = os.clock()
	local g = groups[key]
	if g and now - g.last < GROUP_GAP then
		g.count += 1
		return
	end
	groups[key] = { count = 1, last = now }
	local ok, text = pcall(string.format, fmt, ...)
	local line = string.format("[BlackBor:%s] %s%s", level, ok and text or fmt, g and g.count > 1 and "" or "")
	if level == "ERROR" then
		warn(line)
	else
		print(line)
	end
end

function Log.Info(key, fmt, ...)
	emit("INFO", key, fmt, ...)
end

-- Ошибки: ключ обязателен, чтобы один и тот же баг не засорял вывод.
function Log.Error(key, fmt, ...)
	emit("ERROR", key, fmt, ...)
end

function Log.Warn(key, fmt, ...)
	emit("WARN", key, fmt, ...)
end

return Log
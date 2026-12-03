#!/usr/bin/env python3
"""
build_preview.py — генератор 3D-превью геометрии без Roblox Studio.

Берёт РЕАЛЬНЫЙ игровой код (Props/World/Classes + сцену лобби), прогоняет его
через Luau-харнес с заглушками Roblox API (Vector3/CFrame/Instance/Enum/Random)
и выгружает всю созданную геометрию (позиции, размеры, повороты-матрицы, цвета,
прозрачность, материалы, свет) в JSON для viewer.html.

Запуск:
    python3 preview/build_preview.py            # лобби -> preview/lobby.json
Требует собранный CLI Luau (LUAU_CLI, по умолчанию /tmp/luau-src/build/luau).
Харнес генерируется в preview/gen/ (не в git).
"""

import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GEN = os.path.join(ROOT, "preview", "gen")
LUAU_CLI = os.environ.get("LUAU_CLI", "/tmp/luau-src/build/luau")

SOURCES = {
    "PROPS": "src/server/Build/Props.luau",
    "WORLD": "src/shared/World.luau",
    "CLASSES": "src/shared/Classes.luau",
    "LOBBY": "src/server/Build/Lobby.luau",
    "FOREST": "src/server/Build/Forest.luau",
    "LANDMARKS": "src/server/Build/Landmarks.luau",
}


def luau_string(src: str) -> str:
    """Оборачивает исходник в long-bracket литерал Luau ([==[ ... ]==])."""
    n = 2
    while ("]" + "=" * n + "]") in src:
        n += 1
    eq = "=" * n
    return "[" + eq + "[" + src + "]" + eq + "]"


HARNESS = r"""-- Автогенерируемый харнес: см. preview/build_preview.py
local function loadSrc(src)
	local fn = assert(loadstring(src))
	return fn()
end

-- ============ заглушки Roblox API ============
local ALL = {}

local metaStr = "{}"
local function esc(s)
	return tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"')
end

local V3mt = {}
V3mt.__index = V3mt
function V3mt.new(x, y, z)
	local v = setmetatable({ X = x, Y = y, Z = z }, V3mt)
	v.Magnitude = math.sqrt(x * x + y * y + z * z)
	local m = v.Magnitude
	if m > 0 then
		local u = { X = x / m, Y = y / m, Z = z / m, Magnitude = 1 }
		setmetatable(u, V3mt)
		u.Unit = u
		v.Unit = u
	else
		v.Unit = v
	end
	return v
end
V3mt.__add = function(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		error("V3 add: " .. type(a) .. " + " .. type(b))
	end
	return V3mt.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V3mt.__sub = function(a, b) return V3mt.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3mt.__mul = function(a, b)
	if type(a) == "number" then return V3mt.new(a * b.X, a * b.Y, a * b.Z) end
	if type(b) == "number" then return V3mt.new(a.X * b, a.Y * b, a.Z * b) end
	return V3mt.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3mt.__div = function(a, b) return V3mt.new(a.X / b, a.Y / b, a.Z / b) end
V3mt.Lerp = function(self, b, t)
	return V3mt.new(self.X + (b.X - self.X) * t, self.Y + (b.Y - self.Y) * t, self.Z + (b.Z - self.Z) * t)
end
Vector3 = setmetatable({}, { __index = V3mt, __call = function(_, x, y, z) return V3mt.new(x, y, z) end })
Vector3.new = V3mt.new

-- 3x3 матрицы, row-major: {1..9}
local function mIdent() return { 1, 0, 0, 0, 1, 0, 0, 0, 1 } end
local function mMul(a, b)
	local r = {}
	for i = 1, 3 do
		for j = 1, 3 do
			r[(i - 1) * 3 + j] = a[(i - 1) * 3 + 1] * b[(1 - 1) * 3 + j]
				+ a[(i - 1) * 3 + 2] * b[(2 - 1) * 3 + j]
				+ a[(i - 1) * 3 + 3] * b[(3 - 1) * 3 + j]
		end
	end
	return r
end
local function mVec(m, v)
	return V3mt.new(
		m[1] * v.X + m[2] * v.Y + m[3] * v.Z,
		m[4] * v.X + m[5] * v.Y + m[6] * v.Z,
		m[7] * v.X + m[8] * v.Y + m[9] * v.Z)
end
local function mRotX(a)
	local c, s = math.cos(a), math.sin(a)
	return { 1, 0, 0, 0, c, -s, 0, s, c }
end
local function mRotY(a)
	local c, s = math.cos(a), math.sin(a)
	return { c, 0, s, 0, 1, 0, -s, 0, c }
end
local function mRotZ(a)
	local c, s = math.cos(a), math.sin(a)
	return { c, -s, 0, s, c, 0, 0, 0, 1 }
end

local CFmt = {}
CFmt.__index = CFmt
CFmt.__mul = function(a, b)
	return setmetatable({
		p = a.p + mVec(a.m, b.p),
		m = mMul(a.m, b.m),
	}, CFmt)
end
CFrame = {}
function CFrame.new(x, y, z)
	if type(x) == "number" then
		return setmetatable({ p = V3mt.new(x, y or 0, z or 0), m = mIdent() }, CFmt)
	end
	return setmetatable({ p = x, m = mIdent() }, CFmt)
end
function CFrame.Angles(x, y, z)
	return setmetatable({ p = V3mt.new(0, 0, 0), m = mMul(mMul(mRotX(x), mRotY(y)), mRotZ(z)) }, CFmt)
end

Color3 = {}
function Color3.fromRGB(r, g, b) return { R = r, G = g, B = b } end

local function enumTable()
	return setmetatable({}, { __index = function(_, k) return k end })
end
Enum = {
	Material = enumTable(),
	SurfaceType = enumTable(),
	NormalId = enumTable(),
	SurfaceGuiSizingMode = enumTable(),
	Font = enumTable(),
}

UDim2 = { fromScale = function(a, b) return { a, b } end, fromOffset = function(a, b) return { a, b } end }

local function newInstance(className)
	local obj = {
		ClassName = className,
		Name = className,
		_children = {},
	}
	setmetatable(obj, {
		__index = function(t, k)
			if k == "CFrame" then
				return CFrame.new(rawget(t, "Position") or V3mt.new(0, 0, 0))
			elseif k == "IsA" then
				return function(self, c) return self.ClassName == c end
			elseif k == "FindFirstChild" then
				return function(self, name)
					for _, ch in ipairs(self._children) do
						if ch.Name == name then return ch end
					end
					return nil
				end
			elseif k == "GetDescendants" then
				return function(self)
					local out = {}
					local function walk(o)
						for _, ch in ipairs(o._children) do
							out[#out + 1] = ch
							walk(ch)
						end
					end
					walk(self)
					return out
				end
			end
			return nil
		end,
		__newindex = function(t, k, v)
			rawset(t, k, v)
			if k == "Parent" and type(v) == "table" and v._children then
				v._children[#v._children + 1] = t
			end
		end,
	})
	ALL[#ALL + 1] = obj
	return obj
end
Instance = { new = newInstance }

local RandomStub = {}
RandomStub.__index = RandomStub
local function nextU(r)
	r.state = (r.state * 48271) % 2147483647
	return r.state / 2147483647
end
function RandomStub.new(seed)
	return setmetatable({ state = (seed or 1) % 2147483646 + 1 }, RandomStub)
end
function RandomStub:NextNumber(a, b)
	local u = nextU(self)
	if a == nil then return u end
	if b == nil then return a + u end
	return a + u * (b - a)
end
function RandomStub:NextInteger(a, b)
	if a == nil then return math.floor(nextU(self) * 10) end
	return a + math.floor(nextU(self) * (b - a + 1))
end
Random = RandomStub

-- ============ окружение модулей ============
local modules = {}
local BlackBor = {}
BlackBor.WaitForChild = function(_, name) return modules[name] end
local RS = {}
RS.WaitForChild = function(_, name)
	assert(name == "BlackBor")
	return BlackBor
end
game = { GetService = function(_, name) assert(name == "ReplicatedStorage") return RS end }

modules.World = loadSrc(__WORLD_SRC__)
modules.Classes = loadSrc(__CLASSES_SRC__)
local PropsMod = loadSrc(__PROPS_SRC__)
script = { Parent = { Props = PropsMod } }
require = function(x) return x end

local MODE = "__MODE__"

local result = nil
if MODE == "map" then
	local ForestMod = loadSrc(__FOREST_SRC__)
	local LandmarksMod = loadSrc(__LANDMARKS_SRC__)
	local mapFolder = Instance.new("Folder")
	mapFolder.Name = "Map"
	local envRng = Random.new(777)
	local errs = {}
	local ok1, e1 = pcall(ForestMod.Populate, mapFolder, envRng, 360)
	if not ok1 then
		errs[#errs + 1] = "forest.populate: " .. tostring(e1)
	end
	local ok2, e2 = pcall(ForestMod.BorderWalls, mapFolder, envRng)
	if not ok2 then
		errs[#errs + 1] = "forest.borderwalls: " .. tostring(e2)
	end
	local ok3, e3 = pcall(LandmarksMod.BuildAll, mapFolder, envRng)
	if not ok3 then
		errs[#errs + 1] = "landmarks.buildall: " .. tostring(e3)
	end
	local t = {}
	for _, e in ipairs(errs) do
		t[#t + 1] = '"' .. esc(e) .. '"'
	end
	metaStr = '{"errors":[' .. table.concat(t, ",") .. "]}"
else
	local LobbyMod = loadSrc(__LOBBY_SRC__)
	local parent = Instance.new("Folder")
	parent.Name = "Workspace"
	result = LobbyMod.Build(parent)
end

-- ============ выгрузка геометрии ============
local function num(n) return string.format("%.4f", n) end
local function v3json(v)
	return string.format("[%.3f,%.3f,%.3f]", v.X, v.Y, v.Z)
end
local function mjson(m)
	local t = {}
	for i = 1, 9 do t[#t + 1] = num(m[i]) end
	return "[" .. table.concat(t, ",") .. "]"
end

local out = { parts = {}, lights = {}, meta = {} }
for _, obj in ipairs(ALL) do
	if obj.ClassName == "Part" then
		local cf = obj.CFrame or CFrame.new(obj.Position or V3mt.new(0, 0, 0))
		local sz = obj.Size or V3mt.new(1, 1, 1)
		local col = obj.Color or Color3.fromRGB(200, 200, 200)
		local tr = obj.Transparency or 0
		if tr < 0.999 then
			out.parts[#out.parts + 1] = string.format(
				'{"n":"%s","p":%s,"m":%s,"s":%s,"c":[%d,%d,%d],"t":%.3f,"mat":"%s","cc":%s}',
				esc(obj.Name), v3json(cf.p), mjson(cf.m), v3json(sz),
				col.R, col.G, col.B, tr, esc(obj.Material or "Plastic"),
				obj.CanCollide and "true" or "false")
		end
	elseif obj.ClassName == "PointLight" then
		local host = obj.Parent
		local pos = (host and host.CFrame and host.CFrame.p) or V3mt.new(0, 0, 0)
		local col = obj.Color or Color3.fromRGB(255, 200, 130)
		out.lights[#out.lights + 1] = string.format(
			'{"p":%s,"c":[%d,%d,%d],"range":%.2f,"bright":%.2f}',
			v3json(pos), col.R, col.G, col.B, obj.Range or 18, obj.Brightness or 0.7)
	end
end
if result and result.standPositions then
	local t = {}
	for id, p in pairs(result.standPositions) do
		t[#t + 1] = string.format('"%s":%s', esc(id), v3json(p))
	end
	local extra = ""
	if result.gatheringPos then
		extra = extra .. ',"gather":' .. v3json(result.gatheringPos)
	end
	if result.spawn and result.spawn.CFrame then
		extra = extra .. ',"spawn":' .. v3json(result.spawn.CFrame.p)
	end
	metaStr = '{"stands":{' .. table.concat(t, ",") .. "}" .. extra .. "}"
end
print('{"parts":[' .. table.concat(out.parts, ",") .. '],"lights":['
	.. table.concat(out.lights, ",") .. '],"meta":' .. metaStr .. '}')
"""


def main() -> int:
    os.makedirs(GEN, exist_ok=True)
    srcs = {}
    for key, rel in SOURCES.items():
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            srcs[key] = f.read()

    harness_base = HARNESS
    for key in ("WORLD", "CLASSES", "PROPS", "LOBBY", "FOREST", "LANDMARKS"):
        harness_base = harness_base.replace(f"__{key}_SRC__", luau_string(srcs[key]))

    if not os.path.exists(LUAU_CLI):
        print(f"luau CLI not found at {LUAU_CLI}", file=sys.stderr)
        return 1

    rc = 0
    for mode in ("lobby", "map"):
        harness_path = os.path.join(GEN, f"harness_{mode}.luau")
        with open(harness_path, "w", encoding="utf-8") as f:
            f.write(harness_base.replace("__MODE__", mode))
        proc = subprocess.run(
            [LUAU_CLI, harness_path], capture_output=True, text=True, timeout=300)
        if proc.returncode != 0:
            print(proc.stdout[-4000:], file=sys.stderr)
            print(proc.stderr[-4000:], file=sys.stderr)
            return proc.returncode
        out_path = os.path.join(ROOT, "preview", f"{mode}.json")
        with open(out_path, "w", encoding="utf-8") as f:
            f.write(proc.stdout.strip() + "\n")
        print(f"wrote {out_path} ({len(proc.stdout)} bytes)")
        if mode == "map":
            import json as _json
            try:
                errs = _json.loads(proc.stdout).get("meta", {}).get("errors", [])
            except Exception:
                errs = ["< unparsable json >"]
            for e in errs:
                print("MAP BUILD ERROR:", e, file=sys.stderr)
                rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
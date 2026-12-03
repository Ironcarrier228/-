-- Audio (ModuleScript, ReplicatedStorage.Shared.Audio)
-- Finds sound IDs by name. After you bulk-import the BB_*.ogg files, put the
-- inserted Sound objects into a Folder named "AudioLibrary" inside SoundService
-- (or Workspace). Names must stay as imported, e.g. "BB_Footstep".

local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local Audio = {}
local cache = {}

local function findInLibrary(name)
	for _, root in ipairs({ SoundService, workspace }) do
		local lib = root:FindFirstChild("AudioLibrary")
		if lib then
			local s = lib:FindFirstChild(name, true)
			if s and s:IsA("Sound") and s.SoundId ~= "" then
				return s.SoundId
			end
		end
	end
	return nil
end

function Audio.id(name)
	if cache[name] then
		return cache[name]
	end
	local id = nil
	local configured = Config.SoundIds[name]
	if type(configured) == "number" and configured > 0 then
		id = "rbxassetid://" .. tostring(configured)
	elseif type(configured) == "string" and configured ~= "" then
		id = configured
	else
		id = findInLibrary(name)
	end
	if id then
		cache[name] = id
	end
	return id
end

-- Creates a Sound (silent if the sound has not been uploaded yet)
function Audio.make(name, parent, props)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = Audio.id(name) or ""
	s.Volume = Config.SoundVolume[name] or 0.5
	if props then
		for k, v in pairs(props) do
			s[k] = v
		end
	end
	s.Parent = parent
	return s
end

return Audio

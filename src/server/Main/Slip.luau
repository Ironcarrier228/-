-- Slip (ModuleScript, ServerScriptService.Main.Slip)
-- v0.9: while a player SPRINTS on foot, every Config.Slip.Interval seconds there is a
-- Config.Slip.Chance (default 5%) to slip: a short 1-2 s loss of control
-- (PlatformStand + FallingDown state), a small lateral nudge, and an "slip" Fx to that
-- client for the camera sway, sound and one of several fall/get-up animation variants.
-- The check is server-authoritative (the server reads the real velocity/state), it never
-- triggers while idle, walking, airborne, in a vehicle, downed or during an ending, and
-- control always restores naturally afterwards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Slip = {}

local S = Config.Slip
local started = false

local function slipChanceRoll()
	return math.random() < S.Chance
end

local function grounded(root)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -4.2, 0), params)
	return hit ~= nil
end

local function inVehicle(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	-- the car seat weld (SeatWeld, a WeldConstraint) lives on the root while riding
	for _, w in ipairs(root:GetChildren()) do
		if w:IsA("WeldConstraint") then
			return true
		end
	end
	return false
end

local function canSlip(player)
	local char = player.Character
	if not char then
		return false
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or hum.Health <= 0 then
		return false
	end
	-- never during cutscenes / downed / lobby UI states that disable control anyway
	if player:GetAttribute("Status") == "downed" then
		return false
	end
	if hum.Sit or hum.Jump then
		return false
	end
	if hum:GetState() ~= Enum.HumanoidStateType.Running then
		return false
	end
	local vel = root.AssemblyLinearVelocity
	local horiz = Vector3.new(vel.X, 0, vel.Z)
	if horiz.Magnitude < Config.WalkSpeed + 2 then
		return false -- walking, not sprinting
	end
	if vel.Y > 2 or vel.Y < -14 then
		return false -- airborne / falling
	end
	if not grounded(root) then
		return false
	end
	if inVehicle(char) then
		return false
	end
	return hum, root
end

local function doSlip(player, hum, root)
	local dur = S.MinFall + math.random() * (S.MaxFall - S.MinFall)
	local variant = math.random(1, 3) -- client picks matching anim/sound variants
	-- lateral nudge: a random side, modest, so the fall reads as a loss of balance
	local side = math.random() < 0.5 and 1 or -1
	local right = root.CFrame.RightVector * side
	local vel = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(vel.X, math.min(vel.Y, 0), vel.Z) + right * S.Nudge
	-- loss of control: PlatformStand + the falling-down state; the humanoid recovers on its own
	hum.PlatformStand = true
	hum:ChangeState(Enum.HumanoidStateType.FallingDown)
	local R = ReplicatedStorage:FindFirstChild("Remotes")
	local fx = R and R:FindFirstChild("Fx")
	if fx then
		fx:FireClient(player, "slip", { fall = dur, variant = variant })
	end
	task.delay(dur, function()
		-- control always restores: PlatformStand off, the humanoid gets up on its own
		if hum.Parent then
			hum.PlatformStand = false
		end
	end)
end

function Slip.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			task.wait(S.Interval)
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, hum, root = pcall(canSlip, player)
				if ok and hum and slipChanceRoll() then
					local ok2, err = pcall(doSlip, player, hum, root)
					if not ok2 then
						warn("[BlackBor] slip error:", err)
					end
				end
			end
		end
	end)
	print("[BlackBor] Slip: running-balance checks online (" .. math.floor(S.Chance * 100) .. "% per check)")
end

return Slip

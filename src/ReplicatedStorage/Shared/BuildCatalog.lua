--!strict
-- Display catalogue is replicated; all important values are revalidated on the server.
local Catalog = {
	GridSize = 2,
	Items = {
		Rack = { Name = "Server rack", Description = "42U equipment cabinet.", Price = 500, Size = Vector3.new(4, 6, 2), Color = Color3.fromRGB(61, 91, 119), Kind = "Rack", RackSlots = 6 },
		WallPanel = { Name = "Partition wall", Description = "Build interior rooms and technical enclosures.", Price = 300, Size = Vector3.new(1, 15, 8), Color = Color3.fromRGB(92, 105, 120), Kind = "Structure", Tier = 1 },
		EntryServer = { Name = "Entry server", Price = 750, Size = Vector3.new(2, 2, 2), Color = Color3.fromRGB(37, 163, 210), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 100, RAM = 16, Storage = 256, Power = 400, Heat = 350, Reliability = 0.96, Network = 100, Tier = 1 },
		EnterpriseServer = { Name = "Enterprise server", Price = 5000, Size = Vector3.new(2, 3, 2), Color = Color3.fromRGB(66, 130, 196), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 400, RAM = 128, Storage = 2000, Power = 900, Heat = 720, Reliability = 0.985, Network = 500, Tier = 2 },
		ComputeServer = { Name = "Compute server", Price = 8500, Size = Vector3.new(2, 3, 2), Color = Color3.fromRGB(77, 112, 196), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 900, RAM = 96, Storage = 1000, Power = 1500, Heat = 1250, Reliability = 0.975, Network = 500, Tier = 3 },
		StorageServer = { Name = "Storage server", Price = 6500, Size = Vector3.new(2, 3, 2), Color = Color3.fromRGB(64, 164, 156), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 120, RAM = 64, Storage = 12000, Power = 750, Heat = 620, Reliability = 0.985, Network = 750, Tier = 2 },
		GPUServer = { Name = "GPU server", Price = 18000, Size = Vector3.new(2, 4, 2), Color = Color3.fromRGB(125, 91, 207), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 1200, RAM = 256, Storage = 4000, Power = 2800, Heat = 2500, Reliability = 0.965, Network = 1000, Tier = 4 },
		AIServer = { Name = "AI server", Price = 42000, Size = Vector3.new(2, 4, 2), Color = Color3.fromRGB(176, 91, 207), Kind = "Server", RackSize = Vector3.new(3.4, 0.52, 1.35), CPU = 2400, RAM = 512, Storage = 8000, Power = 4800, Heat = 4400, Reliability = 0.96, Network = 2000, Tier = 5 },
		ElectricalPanel = { Name = "Electrical distribution panel", Price = 1800, Size = Vector3.new(3, 5, 1), Color = Color3.fromRGB(179, 132, 60), Kind = "Power", GridCapacity = 2500, Power = 35, Heat = 40, Reliability = 0.99, Tier = 1 },
		Generator = { Name = "Backup generator", Price = 6000, Size = Vector3.new(6, 5, 4), Color = Color3.fromRGB(170, 115, 59), Kind = "Power", PowerCapacity = 8000, Power = 250, Heat = 500, Reliability = 0.96, Tier = 1 },
		UPS = { Name = "UPS battery", Price = 3200, Size = Vector3.new(3, 4, 2), Color = Color3.fromRGB(76, 149, 112), Kind = "Power", PowerCapacity = 3500, Power = 100, Heat = 120, Reliability = 0.99, Tier = 1 },
		CoolingUnit = { Name = "Precision cooling", Price = 4800, Size = Vector3.new(4, 5, 3), Color = Color3.fromRGB(48, 159, 189), Kind = "Cooling", CoolingCapacity = 5000, Power = 1100, Heat = -250, Reliability = 0.97, Tier = 1 },
		LiquidCooling = { Name = "Liquid cooling loop", Price = 16000, Size = Vector3.new(4, 4, 3), Color = Color3.fromRGB(48, 194, 174), Kind = "Cooling", CoolingCapacity = 18000, Power = 2200, Heat = -900, Reliability = 0.985, Tier = 3 },
		Router = { Name = "Edge router", Price = 1400, Size = Vector3.new(2, 2, 2), Color = Color3.fromRGB(197, 151, 64), Kind = "Network", NetworkCapacity = 1200, Power = 90, Heat = 70, Reliability = 0.985, Tier = 1 },
		Switch = { Name = "Core switch", Price = 2800, Size = Vector3.new(2, 2, 2), Color = Color3.fromRGB(211, 174, 72), Kind = "Network", NetworkCapacity = 4000, Power = 160, Heat = 130, Reliability = 0.99, Tier = 2 },
		FiberLink = { Name = "Fiber link", Price = 350, Size = Vector3.new(2, 0.25, 2), Color = Color3.fromRGB(227, 191, 76), Kind = "Network", NetworkCapacity = 800, Power = 0, Heat = 0, Reliability = 0.995, Tier = 1 },
	},
}

return Catalog

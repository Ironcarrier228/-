--!strict
-- Shared display/catalog metadata. The server independently validates all IDs and prices.
local Catalog = {
	GridSize = 2,
	Items = {
		Rack = {
			Name = "Server rack",
			Description = "A standard 42U cabinet for future server hardware.",
			Price = 500,
			Size = Vector3.new(4, 6, 2),
			Color = Color3.fromRGB(61, 91, 119),
			Kind = "Rack",
		},
		EntryServer = {
			Name = "Entry server",
			Description = "Starter compute node. Place it on the floor for now.",
			Price = 750,
			Size = Vector3.new(2, 2, 2),
			Color = Color3.fromRGB(37, 163, 210),
			Kind = "Server",
		},
	},
}

return Catalog

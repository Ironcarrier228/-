-- Theme (ModuleScript, ReplicatedStorage.Shared.Theme)
-- v0.9.8: the single typography/style source for every interface.
--
-- Font policy (acceptance: Cyrillic AND Latin, never tofu squares):
--   * Source Sans family (SourceSans / Semibold / Bold) carries ALL functional
--     text — it ships full Cyrillic + Latin coverage inside Roblox.
--   * Creepster / SpecialElite are decorative, Latin-only display faces and are
--     restricted to brand lines that stay in Latin script (the "BLACK PINE"
--     logo). Any Russian heading uses Theme.Font.head instead.
--
-- Hierarchy: h1 (screen titles) / h2 (panel titles) / body / small / button.

local Theme = {}

Theme.Font = {
	display = Enum.Font.Creepster, -- Latin-only logo/brand lines ONLY
	head = Enum.Font.SourceSansBold, -- headings, RU-safe
	sub = Enum.Font.SourceSansSemibold, -- subheadings, RU-safe
	body = Enum.Font.SourceSans, -- body text, RU-safe
	button = Enum.Font.SourceSansBold, -- buttons
	small = Enum.Font.SourceSans, -- hints, captions
	mono = Enum.Font.Code, -- codes/numbers where alignment matters
}

-- Pixel sizes tuned for a 1080p baseline; screens scale via TextScaled where
-- the container is fixed, otherwise these are the defaults.
Theme.Size = {
	h1 = 40,
	h2 = 26,
	body = 18,
	small = 14,
	button = 20,
}

Theme.Color = {
	blood = Color3.fromRGB(196, 16, 16),
	bloodDark = Color3.fromRGB(120, 24, 20),
	bone = Color3.fromRGB(226, 214, 190),
	dim = Color3.fromRGB(140, 132, 120),
	panel = Color3.fromRGB(24, 20, 18),
	panelEdge = Color3.fromRGB(70, 56, 44),
	good = Color3.fromRGB(120, 190, 120),
	warm = Color3.fromRGB(230, 200, 120),
	bad = Color3.fromRGB(210, 70, 60),
	-- pizza palette
	crust = Color3.fromRGB(178, 124, 62),
	crustDark = Color3.fromRGB(122, 80, 38),
	cheese = Color3.fromRGB(224, 170, 66),
	cheeseLit = Color3.fromRGB(244, 198, 96),
	sauce = Color3.fromRGB(168, 52, 38),
	cut = Color3.fromRGB(92, 58, 30),
}

-- Apply the heading style in one call (keeps call sites short and consistent).
function Theme.heading(label, size)
	label.Font = Theme.Font.head
	label.TextColor3 = Theme.Color.bone
	label.TextSize = size or Theme.Size.h2
	label.TextStrokeTransparency = 0.55
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	return label
end

function Theme.body(label, size)
	label.Font = Theme.Font.body
	label.TextColor3 = Theme.Color.bone
	label.TextSize = size or Theme.Size.body
	label.TextStrokeTransparency = 0.7
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	return label
end

function Theme.button(label)
	label.Font = Theme.Font.button
	label.TextColor3 = Theme.Color.bone
	label.TextSize = Theme.Size.button
	return label
end

return Theme
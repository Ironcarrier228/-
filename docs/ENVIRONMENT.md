# Starter data-center environment

`PlotService.buildPlot` procedurally creates the indoor scene when the server starts. It uses original Roblox Parts/SurfaceGuis/lights and no Toolbox model, image decal, or external asset ID. Each private starter room is 52 × 44 studs with 16-stud walls and a secure sliding entrance. An avatar can walk through the doorway after the owner opens it with the `E` access-control prompt.

## Visual layout

- Dark raised industrial floor with restrained panel seams and blue/copper aisle markings.
- Closed industrial ceiling, metal support channels, cable trays and six cool-white high-bay fixtures.
- Two louvered CRAC precision-cooling cabinets on the north wall.
- Fixed facility switchboard on the east wall and an access-control keypad at the entrance.
- Purchased racks use a transparent structural bounding body plus metal U-rails, a glass/metal front panel, ten ventilation louvers, six server shelf pairs, status lighting and a proximity prompt.
- Rack equipment uses actual saved catalog items: servers are purchased through the Build catalogue and occupy one of six visible rack slots. They contribute their own power, heat, memory, storage, reliability and bandwidth values to the existing simulation.

The room is intentionally kept compact; no third-party meshes or high-cost per-light shadows are used. Static geometry is anchored and reused by a single server-generated room template per plot. The build validator maintains clearance at the entrance, cooling cabinets and switchboard.

## Interaction

- Approach your purchased rack and press `E` to open its front panel. The prompt is owner-checked on the server.
- In Build, choose a server and aim at a free rack slot; blue means the panel is open, red means open the rack first. `PLACE` charges the server price and installs it into the server rack model.
- Approach owned equipment and press `E` to open/inspect its panel. Inspection values come from the same replicated item catalogue and live temperature attributes shown by the simulation.
- Selling a server removes only its saved slot and returns 55% of cost. A rack with servers installed cannot be sold until those servers are removed.

## Reference and asset provenance

No external photographs were downloaded or embedded. The room is built from procedural geometry using a conventional raised-floor / overhead-tray / CRAC / hot-cold aisle layout. The repository and Luau sources contain no occurrence of asset ID `203785492` and no `rbxassetid://` references. The Output warning therefore cannot be traced to a project script or replaced safely from this source tree; inspect the manually opened place, its Baseplate/Workspace instances, plugins, and any copied Toolbox objects for that ID. No random replacement ID was introduced.

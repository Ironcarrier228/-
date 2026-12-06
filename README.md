# DATACENTER TYCOON — Phase 01

A Roblox/Luau project for the first playable slice: each player gets a private starter server room, a validated grid-placement system, purchasable server racks and entry servers, and a live management HUD.

## Project architecture

```text
ReplicatedStorage/Shared/BuildCatalog.lua      Shared item display metadata and grid size
ServerScriptService/Bootstrap.server.lua       Creates remotes and wires server services
ServerScriptService/Services/PlotService.lua   Creates/assigns/releases individual starter plots
ServerScriptService/Services/EconomyService.lua Server-owned starting cash and purchases
ServerScriptService/Services/BuildingService.lua Grid, bounds, overlap, ownership and purchase validation
StarterPlayer/StarterPlayerScripts/UIController.client.lua  HUD, build controls and local placement preview
docs/ARCHITECTURE.md                           System boundaries and staged expansion plan
default.project.json                            Rojo DataModel mapping
```

**The server is authoritative** for cash, ownership, build limits, catalog IDs, grid snapping, room bounds, overlap checks, and object creation. The client only renders the selection preview and sends a placement request. Starting cash is intentionally session-only in Phase 01; persistence is planned for a later phase.

## Run it in Roblox Studio

### With Rojo (recommended)

1. Install Roblox Studio and the [Rojo CLI](https://rojo.space/docs/v7/getting-started/installation/) on your computer.
2. Install the official Rojo Studio plugin from this project folder: macOS/Linux: `./scripts/install-rojo-plugin.sh`; Windows PowerShell: `./scripts/install-rojo-plugin.ps1`. This runs `rojo plugin install`. Restart Studio if it was already open.
3. Open a terminal in this project folder and run `rojo serve`.
4. In Roblox Studio, open a new Baseplate experience and connect the **Rojo** plugin to the running project.
5. Press **Play** (not Run). The scripts create four starter plots and assign one to each joining player.

The Rojo plugin is a Studio-side development tool, not an in-game object, so it is installed into your local Roblox Studio rather than bundled into the published experience. The helper scripts in `scripts/` automate that install step; the Rojo CLI must already be installed.

### Without Rojo

Create the hierarchy shown above in Explorer and paste each `.lua` file into the matching Script/ModuleScript/LocalScript. Set `Bootstrap.server.lua` as a Script under ServerScriptService and `UIController.client.lua` as a LocalScript under StarterPlayerScripts. Keep `BuildCatalog` as a ModuleScript in `ReplicatedStorage/Shared`. The server creates `DataCenterRemotes` automatically.

## Phase 01 controls

- **Choose Server rack ($500)** or **Entry server ($750)** in the Build panel.
- Move the cursor over your own room floor; the blue translucent block is the placement preview.
- Press **R** or **ROTATE** to rotate in 90° increments.
- Use **PLACE** to purchase and install, or **CANCEL** to leave build mode.
- Press **B** to hide/show the panel. The interface also exposes touch-friendly buttons.
- Each player starts with **$5,000** and can place up to **40** objects per session.

Placement is snapped to a 2-stud grid. Purchases fail with an explicit message when funds are insufficient, the location is outside the room, the location is occupied, or the server-side limit is reached. Leaving releases the plot and clears its Phase 01 objects. Rejoining starts a fresh session until DataStore support is implemented.

## Manual test checklist

1. Start a Studio Play session. Confirm you spawn inside a room and the header shows your plot name.
2. Place one rack and one entry server. Confirm the room gets visible objects and the HUD updates counts and cash.
3. Attempt another purchase after spending down cash (or temporarily lower `STARTING_CASH` in EconomyService). Confirm it is rejected and cash does not go negative.
4. Try placing outside the walls and directly on top of another object. Confirm both are rejected without charging.
5. Rotate an item and place it on a free grid square; confirm it aligns to the grid.
6. Use **Cancel**, **B**, and the rotation/place controls. Test in a mobile emulator at a narrow viewport.
7. Start a local multi-client test with two players. Confirm each gets a distinct plot and cannot build on the other player's plot. A fifth simultaneous player should receive an all-plots-occupied message.
8. Stop and restart the session. Confirm plots reset (expected in Phase 01; persistence is not implemented yet).

## Current scope and exclusions

This is the requested first playable milestone, not the full tycoon simulation. It includes plots, visible room shells, placement preview/rotation/grid, server racks, entry servers, server-side purchase validation, cash, basic live statistics, and desktop/mobile-friendly controls. Power, cooling, networking, contracts/revenue, research, staff, events, selling, and DataStore persistence are deliberately deferred rather than represented by fake controls or fake dashboard values.

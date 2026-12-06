# DATACENTER TYCOON

Roblox/Luau management simulator. The current build now connects the core management loop: private plots, authoritative construction and sales, persistent profiles, power/cooling/network calculations, contracts and recurring billing, research, employees, credit, and bounded random events.

## Architecture

```text
default.project.json                              Rojo DataModel mapping
src/ReplicatedStorage/Shared/BuildCatalog.lua   Replicated catalogue / item stats
src/ServerScriptService/Bootstrap.server.lua    Server boot, remotes, player lifecycle
src/ServerScriptService/Services/
  DataService.lua          Versioned DataStore profile, retries, dirty autosave, exit flush
  PlotService.lua          Individual room assignment and player spawn
  EconomyService.lua       Server cash, spending, debt, billing
  BuildingService.lua      Grid placement, catalog, ownership, persistence and selling
  PowerService.lua         Grid/generator/UPS capacity and power throttling
  CoolingService.lua       Heat/cooling and temperature penalty
  NetworkService.lua       Demand, capacity and latency
  ContractService.lua      Virtual client offers, acceptance, performance, penalties/revenue
  ResearchService.lua      Prerequisites, technology unlocks and effects
  EmployeeService.lua      Hiring, payroll and operational bonuses
  EventService.lua         Temporary utility/heat/market events and history
  SimulationService.lua    Five-second telemetry and 30-second economic billing
  ActionService.lua        Server-side routing and validation for management actions
src/StarterPlayer/StarterPlayerScripts/UIController.client.lua  Responsive operations UI
scripts/install-rojo-plugin.ps1 / .sh            Local Rojo Studio plugin installation helpers
docs/ARCHITECTURE.md                             Boundaries and expansion plan
```

The server owns cash, item ownership, placement validation, save data, contract performance, research, staff, and simulation. The client sends requests and renders the UI/placement preview; it never decides costs or successful placement.

## Studio setup

1. Install Roblox Studio and the [Rojo CLI](https://rojo.space/docs/v7/getting-started/installation/).
2. In this folder, install the official Studio plugin: `./scripts/install-rojo-plugin.sh` (macOS/Linux) or `./scripts/install-rojo-plugin.ps1` (Windows PowerShell). Restart Studio if it was open. This installs the developer plugin locally; it is not an in-game object.
3. From this folder run `rojo serve default.project.json`.
4. Open a Baseplate in Studio, connect the Rojo plugin, then press **Play**.
5. For persistent DataStore saves in Studio, publish a test experience and enable **Game Settings → Security → Enable Studio Access to API Services**. `GetDataStore`, loads and saves are protected by `pcall`/bounded retries. If the place is unpublished or Studio API access is off, the game reports session-only mode, continues loading, and never writes a default profile over data it could not read.

The Rojo project includes `default.project.json` at repository root. If Rojo says no project file was found, first `cd` to the folder containing that file, then explicitly run `rojo serve default.project.json`.

## Controls and management loop

- Build: choose a catalog item, position the blue ghost over your plot floor, rotate with **R** or **ROTATE**, and press **PLACE**. On-screen controls are also available for touch.
- Server installation: buy a rack, approach and open its front panel with **E**, then select a server and target one of the six open rack slots. The server installs as a child of that rack and contributes to the existing simulation. Racks with installed servers cannot be sold.
- Equipment inspection: approach an owned rack/server/infrastructure unit and press **E** to open its service panel and see the item statistics in Infrastructure. Server temperature is shown above the unit and updates from the cooling simulation.
- Sell: open Build, activate **SELL MODE**, target an item on your own plot, then press **SELL: TARGET** (or click the item). Sales return 55% of purchase cost.
- Navigate Dashboard, Build, Infrastructure, Contracts, Research, Staff, Finance, and Settings/Event Log. **B** hides/shows the HUD.
- Every player gets a private room. Starts with $5,000; plot build limit is 40 objects.
- Server simulation updates every 5 seconds. A contract pays only after each 30-second service check meets its CPU, RAM, storage, bandwidth, reliability and availability requirements. Power/thermal/network shortfalls throttle effective capacity; service failures trigger penalties and lower reputation.
- Equipment in the build catalogue includes six server tiers, racks, generators, UPS, precision/liquid cooling, routers, switches and fiber links. Research gates advanced equipment. Six specialist roles have salary and effects.
- Events temporarily affect grid capacity, ambient temperature, energy prices or contract revenue. Events are logged and bounded; they do not destroy player objects.

## Manual test checklist

1. Run a local Play session. Wait for the profile/plot to load; confirm the HUD shows plot, cash, and persistence mode.
2. Place a rack, approach it, press **E** to open its panel, then select an Entry Server and target an open slot. Confirm the server visibly installs inside the rack, cash is debited, and counts/telemetry update.
3. Try overlapping equipment, building on another player's floor, and building outside the room. Server should reject each without charging.
4. Accept the Small Business contract. Wait for a billing cycle; with enough power, cooling and network capacity it should pay. Try an undersized portfolio and confirm a service penalty/reputation change.
5. Hire an employee and research Energy Efficiency / Enterprise Infrastructure. Confirm payroll and purchase prerequisites are enforced.
6. Add a cooling unit, generator, router and higher-tier servers. Confirm power, temperature, throughput, network capacity and contract status respond to the build changes.
7. Use Finance to borrow/repay, sell a placed item, and wait for a bounded event. Confirm all actions give feedback.
8. Use Studio's local multi-client test. Check each player gets a distinct plot and cannot manipulate or sell the other's objects.
9. With API Services enabled, leave/rejoin and confirm items, balance, contracts, research and employees restore. Without API Services, session-only mode is expected.
10. Test the HUD at a narrow mobile viewport, including open/close, tab navigation, placement, and sale controls.

## Generated 3D scene and asset audit

At runtime, `PlotService` generates the raised industrial floor, aisle markings, secure sliding entrance, lighting, overhead cable trays, CRAC cooling units and switchboard. Purchased racks are detailed with rails, louvers, six working server slots and proximity interactions. Server temperature is shown on a live readout. See `docs/ENVIRONMENT.md` for layout, controls, asset provenance, and the `203785492` search result. The ID is not referenced by scripts or project data, so no guessed asset replacement was made.

No outside reference photos or Toolbox meshes were imported in this change; the workspace's available network access does not permit retrieving Unsplash/Pexels/Wikimedia pages. The scene is original procedural geometry, not a photo pasted onto a surface.

## Scope notes

This is an integrated playable foundation for the requested systems, not a finished commercial experience. The service loop, telemetry, contracts, staff, research, events, transactions and saving are functional. Deliberately still needed for production are room/land expansion, physical cable routing and interactive room layouts, per-server fault/repair procedures, cold/hot-aisle visuals, graph history, global leaderboards, shared-capacity/multi-player contracts, sophisticated plot session locking, content assets/audio, exploit/load profiling and automated Studio playtests. These are identified in `docs/ARCHITECTURE.md`; there are no fake navigation buttons for them.

# DATACENTER TYCOON — Architecture and rollout

## Design principles

- **Server authority:** the client requests intent; services validate and mutate authoritative state.
- **Small, composable services:** independent services communicate through explicit inputs rather than one monolithic game script.
- **Shared definitions, server validation:** catalog metadata may be replicated for display, but server checks item IDs, costs, ownership, room boundaries, overlap and limits.
- **Simulation at a sensible cadence:** later infrastructure systems should use a central, low-frequency simulation tick (for example 5–10 seconds), not per-frame server loops.
- **UI reflects implemented state:** do not show earnings, temperatures, contracts or research until their systems actually exist.

## Current server flow

`Bootstrap.server.lua` creates the three remotes (`PlaceRequest`, `StateRequest`, `Feedback`), creates four plot shells, and wires player lifecycle. `PlotService` owns player-to-plot allocation and room geometry. `EconomyService` owns session cash and debit/refund operations. `BuildingService` is the only placement entry point: it rate-limits requests, validates the player and request, canonicalizes position to the grid, checks room bounds and occupied space, debits the catalog price, then creates the server-owned model. `UIController` creates the interface locally, renders a non-colliding preview, and refreshes state from the server.

## Intended service boundaries as the game grows

| Module | Owns |
|---|---|
| `DataService` | Versioned player profile load/save, retries, dirty state, autosave and shutdown flush |
| `PlotService` | Plot assignment, expansions, buildable zones and plot lifecycle |
| `BuildingService` | Placement/removal requests, geometry, ownership and build limits |
| `EconomyService` | Cash, expenses, revenue, credit and transaction ledger |
| `ServerService` | Equipment catalogue instances, capacity, wear, faults and maintenance |
| `PowerService` | Grid, breakers, generators, UPS, load and energy charges |
| `CoolingService` | Heat, room temperature, cooling capacity and thermal throttling |
| `NetworkService` | Links, switches, bandwidth, latency and service availability |
| `ContractService` | Offers, acceptance, requirements, performance and penalties/revenue |
| `ResearchService` | Prerequisites, unlocks and permanent technology effects |
| `EmployeeService` | Hiring, wages, qualifications and task bonuses |
| `EventService` | Explainable incidents, mitigations, notifications and event history |
| `UIController` | Client presentation, navigation and responsive interaction; never owns economy state |

All gameplay remotes should validate type, range, ownership, rate and affordability on the server. Persist only compact profile data (catalog IDs, transforms, unlock IDs and balances), not live Instances. Load profiles before exposing a plot; save with `UpdateAsync`, bounded retries, periodic dirty-profile saves and `PlayerRemoving`/`BindToClose` handling. Add schema versions and migrate data before expanding the save model.

## Delivery plan

1. **Foundation (implemented here):** allocated starter rooms, grid preview/rotation, server-rack and entry-server purchases, authoritative cash/placement checks, live starter HUD.
2. **Infrastructure:** equipment stats, power source/capacity and load priorities, cooling/heat simulation, network topology/capacity; add meaningful status summaries to the HUD.
3. **Economy:** operating expenses, service capacity/quality, client offers and contracts, revenue, penalties and reputation.
4. **Progression:** research unlocks and prerequisites, additional equipment tiers, hiring and staff effects.
5. **Multiplayer:** persistent profiles, expanded plots, safe shared-capacity contracts/rentals, rankings and leaderboards.
6. **Polish and production hardening:** assets, audio, accessibility, mobile usability, server load profiling, exploit testing, data-loss recovery and telemetry.

Phase 01 intentionally has no earnings-per-minute, passive rewards, fake navigation, or non-functional systems. The entry-server capacity shown is a simple visible inventory measure only; it does not yet provide customers or revenue.

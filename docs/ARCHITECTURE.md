# DATACENTER TYCOON — Architecture

## System principles

- **Server authority:** clients request intent; services validate and mutate state.
- **Bounded simulation:** a 5-second infrastructure tick and a 30-second billing cycle; no per-frame server simulation.
- **Shared catalogue, server-side validation:** the client catalogue only describes UI and previews. The server validates item IDs, purchase price, technology gates, player ownership, build bounds, collision, and item limits.
- **Persist compact data, not Instances:** profiles store item IDs and local transforms; plots/models are recreated from server catalogue data.
- **Fail safely on DataStore errors:** load retries are bounded. If all reads fail, play falls back to session-only data and does not overwrite a profile that could not be loaded.

## Implemented flow

`Bootstrap.server.lua` creates/validates remotes and initializes services. On join, `DataService` loads a versioned profile, `PlotService` assigns a private room, and `BuildingService` reconstructs saved equipment and six-slot rack layouts. Manual selection only creates a client preview; a separate world click submits an idempotent placement intent. The preview ray is scoped to the owned room/rack, and the server revalidates bounds, collision, ownership, rack slot, unlocks, limits, and price before creating equipment. `AutoBuildService` estimates a budget- and space-constrained server-facility plan, reserves the exact cost only after confirmation, then installs each step via `BuildingService` and reports progress; failed steps refund the unbuilt reservation. During construction, other building and management mutations are paused. Servers must target an owner-controlled rack with an open panel and unoccupied slot; their saved parent rack/slot is restored and feeds directly into simulation. Purchases flow through `EconomyService`. `SimulationService` aggregates equipment stats through `PowerService`, `CoolingService`, and `NetworkService`; applies research/staff/event modifiers; evaluates contracts and bills operating expenses. DataService protects DataStore acquisition and requests with `pcall`, uses bounded retries, autosaves dirty profiles every 90 seconds, and flushes at exit/shutdown.

## Service ownership

| Module | Responsibility |
|---|---|
| `DataService` | Versioned profile defaults/sanitization, DataStore retries, dirty profile saves and session-only fallback |
| `PlotService` | Individual plot assignment, spawn and cleanup |
| `BuildingService` | Shared manual/automatic placement, catalog, position grid, ownership, overlap, limits, rack slots, and restore |
| `AutoBuildService` | Server-generated facility estimates, budget reservation, staged installs, progress, and rollback of unbuilt cost |
| `EconomyService` | Cash transactions, credit/debt, operating charge, rollback accounting and reputation mutation |
| `PowerService` | Utility supply, generator capacity, UPS reserve and load throttling |
| `CoolingService` | Equipment heat, cooling capacity and thermal performance modifier |
| `NetworkService` | Network demand/capacity, utilization and latency |
| `ContractService` | Five client segments, offers, active contracts, service checks, revenue and shortfall penalties |
| `ResearchService` | Tech costs/prerequisites and tier unlocks |
| `EmployeeService` | Six job roles, recruitment, payroll and measurable operational bonuses |
| `EventService` | Bounded temporary grid/heat/energy/market changes and event history |
| `SimulationService` | 5-second state aggregation, 30-second billing/evaluation, shared UI state |
| `ActionService` | Rate-limited routing for contracts, research, hiring, loans, repayments and sale |
| `UIController` | Responsive interface, preview-only selection, world-click placement, Auto Build estimate/confirmation/progress, and feedback; does not own game state |

## Data model

A profile contains `SchemaVersion`, `Cash`, `Reputation`, `Debt`, lifetime income/expenses, `Items`, `Research`, `Offers`, `Contracts`, `Employees`, and a bounded `EventLog`. Item saves use catalog IDs, local X/Z grid positions and rotation. `UpdateAsync` retries, autosave avoids saving every click, and session-only fallback is used when the Studio/API load fails. Production hardening should add a cross-server session lease/lock, stronger per-field sanitization, schema migrations, and crash-recovery tests before public release.

## Simulation rules

- Facility utility power is modeled from a base grid feed plus owned generator capacity and electrician bonus. UPS contributes reserve only during a grid-stress event. Loads above supply throttle compute and resource capacity.
- Equipment heat is summed against baseline and installed cooling. Elevated temperatures lower effective capacity and availability.
- Server network demand competes with the base feed and installed routers/switches/fiber capacity; congestion adds latency and lowers availability.
- Only accepted contracts generate recurring revenue. Contract evaluation considers CPU, RAM, storage, bandwidth, reliability and availability. Failures charge contract penalties and reduce reputation.
- Electricity, maintenance and employee payroll are charged on the billing cycle. Loans add debt; expenses beyond cash increase debt instead of making cash negative.
- Events are time-limited modifiers, recorded in a capped event log, and never delete player construction.

## Production roadmap / known omissions

1. **Built core:** private plots, placement/sale, servers and infrastructure equipment, power/cooling/network calculations, finance, contracts, research, employees, events, persistence and responsive UI.
2. **Facility depth:** expandable room geometry, walls and technical rooms, true rack-mounted equipment, cable routing, cold/hot aisle visuals, per-device temperature/status and repair tasks.
3. **Economic depth:** market event balancing, multi-term client requirements, detailed billing ledger, contract renewal/cancellation, credit schedule and fuller equipment depreciation.
4. **Multiplayer depth:** robust cross-server profile locks, shared-capacity contracts, rentals/trading and persistent ranked leaderboards.
5. **Production hardening:** richer UI charts, sound/art, accessibility, device QA, exploit testing, automated Studio tests, server profiling and DataStore recovery drills.

No controls are shown for these unimplemented roadmap features. Add each capability with its server validation and tests before exposing it in the UI.

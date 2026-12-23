# Architecture Decision Record (ADR): Crimbo 2026 Endless Hell Labyrinth Gem Farmer

- **Date**: December 19, 2026
- **Status**: Accepted & Verified in Production (KoLmafia r29535)
- **Primary Artifact**: `crimbo26_hell_gems.ash`

---

## Context
During the Crimbo 2026 event (*The Endless Hell Labyrinth*, `crimbo26.php`), players spend adventures at Points of Interest (POIs)—specifically **Gem Piles** (`trial`) and **Tubs** (`hottub`). Gem Piles require between **4 and 51** levels of a specific elemental resistance and reward **2x** that requirement in Hell gems (8 to 102 gems per turn), while Tubs grant 100-turn river buffs that stack two elemental resistances based on the tub's distance from the center `(0, 0)`.

Because the Labyrinth contains thousands of unlocked coordinates rendered dynamically via JavaScript, manually finding the furthest unspent piles, swapping resistance gear, and tracking 100-turn tub buff expirations across 300+ daily adventures is tedious and error-prone.

---

## Key Technical Decisions & Hard-Won Lessons (For Future AI Agents)

If another agent or developer needs to maintain, extend, or rebuild scripts for `crimbo26.php`, **do not repeat the dead ends below**:

### Decision 1: Parse `crimbo26.php?action=updates&since=0` via HTTP GET (Not HTML Scraping or Binary Chunks)
- **Problem**: `crimbo26.php` renders an empty `<div id="accpoi"></div>` container and populates the map/UI client-side via `loadLive()`. Furthermore, in KoLmafia ASH, `visit_url(url)` defaults to **HTTP POST**, causing `crimbo26.php` to ignore query parameters and return the 127 KB shell HTML.
- **Decision**: Always pass `false` as the second argument (`visit_url(url, false)`) to force **HTTP GET**. Paginate `crimbo26.php?action=updates&since=<seq>` (starting at `0` until `"more":true` is absent) to retrieve clean JSON room tuples. Observed tuple shape is `[tileIdx, f2, f3, protoId, "Title", f6, "img"]`: field 1 is the packed tile index — convert with `x = (tileIdx % N) - C` and `y = (tileIdx / N) - C` (where `N = 1333, C = 666`, parsed from the page's `var N = ..., C = ...`); fields 2–3 are unused render metadata; field 6 is a room-id reference (observed values like `745052`, `1613655`), **not** a 0–51 resistance gate (earlier hypothesis — retired). The feed has no `spent` key — observed batch-1 keys are `i k more n protos rooms seq spentshared towers`. `spentshared` is parsed and cross-checked against the ledger on every run: if ≥10 ledger-confirmed locations appear in the feed list at a ≥70% hit rate, it is merged into the scan's spent filter (a `[Scan] spentshared VERIFIED` line is printed). Spent detection remains page-text based (Decision 3) plus the daily visit ledger (Decision 6).

### Decision 2: Use `numeric_modifier("<Element> Resistance")` for Resistance Levels—NEVER `elemental_resistance()`
- **Problem**: In KoLmafia ASH, `elemental_resistance($element[stench])` returns the **percentage damage reduction** (e.g., `89%`), **not** resistance levels (e.g., `26`). Comparing `89 >= 51` caused early versions to falsely assume the player had exceeded the 51-level cap and skip soaking in tubs.
- **Decision**: Always use `to_int(numeric_modifier(cap_first(elem) + " Resistance"))` to read exact resistance levels. Subtract active river buff modifiers (`numeric_modifier($effect[Waters of ...], modName)`) when computing unbuffed gear+passive levels so the planner accurately schedules tub soaks before buffs expire.

### Decision 3: POIs Are Single-Use per Day & Enforce State via Disabled HTML Buttons
- **Problem**: A gem pile that was already visited returns `You've already done this.` on a disabled `"Pick them Up"` button. A tub that was already soaked today returns `You don't want to hop in there again.` next to a disabled `"Why not! (1 Adventure)"` button — **different text**, so a piles-only spent check missed tubs and misreported them as unknown failures (status -1). When the player's live resistance is below a pile's exact requirement, the pile page likewise shows a disabled button with `(requires X ...)` text without spending an adventure. Tubs cost exactly 1 adventure (per the button label) and the soak happens by visiting the POI URL — the same GET-visit mechanic as piles; each tub can be soaked once per day.
- **Decision**:
  1. Sort all unspent eligible piles by descending Manhattan distance (`sort eligible by -value.dist`) and advance through **distinct** coordinates (1 turn per pile).
  2. In `claim_poi()`, check for `You've already done this` OR `You don't want to hop in there again` (`return 2`, recorded in the ledger as spent). Check for `"disable"` + `"Pick them Up"` or `"(requires "` (`return 0`), parse the TRUE requirement number from `(requires N ...)` and record it in the ledger as `gated:<req>`. Trigger an emergency tub soak on first gate, or silently advance down the sorted list to lower-requirement piles rather than aborting.

### Decision 4: Parameterless `void main()` + KoLmafia Preferences for Zero-Prompt Execution
- **Problem**: Any ASH script declaring `void main(string args)` forces KoLmafia's GUI to display a blocking `"Please input a value for string args"` modal dialog on every run—even if an overloaded `void main()` is also present.
- **Decision**: Define **only** `void main()` with zero parameters, and expose all runtime options via `get_property("crimbo26Gems_...")` preferences.

### Decision 5: ASH Language Constraints & Pitfalls to Avoid
- **Reserved Keywords**: Never name variables `item`, `element`, `effect`, `location`, `skill`, or `familiar` (they are ASH primitive types and cause compile errors).
- **Missing Built-ins**: Standard ASH lacks `abs()`, `trim()`, `string_to_bytes()`, and map `in` operators. Use custom `abs_val()`, `trim_str()`, and `map contains key`.
- **Regex Escaping**: Inside ASH double-quoted strings, regex backslashes are parsed twice (once by ASH string literal parsing, once by Java `Pattern`). Prefer `index_of()` + `substring()` for JSON array extraction (`"spent":[...]`) and use `[0-9]+` instead of `\\d+`.
- **Choice Resolution**: KoLmafia automatically resolves `crimbo26.php?action=poi` choice adventures via the user's `choiceAdventure` properties during `visit_url(url, false)`, returning `"Adventure Again: Back to the Endless Hell Labyrinth"` directly when successful.

### Decision 6: Daily Visit Ledger in an Underscore-Prefixed Property (No Date Key Needed)
- **Problem**: The script had no memory between runs: every run re-attempted the same already-claimed piles first (the richest cluster near (559,-643) was spent, but the feed exposed no `spent` key, so the scan kept listing it). Aborted runs (Stop Everything / "KoLmafia declares world peace") compounded this — the next run repeated the exact same walk.
- **Decision**: Record every POI outcome in `_crimbo26GemsLedger` (`;x,y:status;` entries: `mined`, `spent`, `soaked`, `gated:<req>`). Underscore-prefixed properties are KoLmafia **dailies** (`Preferences.isDaily`: `name.startsWith("_")`) and are deleted at rollover (`Preferences.resetDailies`), giving a per-day log with no date bookkeeping. `scan_labyrinth` excludes `mined`/`spent`/`soaked` locations up front (so plans, reachability counts, and tub selection all reflect them), and `gated:<req>` entries replace the distance heuristic's `estReqRes` with the TRUE requirement on later runs — the planner recalculates from observed reality instead of estimates. Writes happen inside `claim_poi` immediately after each visit, so aborted runs still keep their partial log. Status -1 (unknown) is deliberately NOT recorded. Every ledger write is silenced in the CLI by appending `_crimbo26GemsLedger` to KoLmafia's `logPreferenceChangeFilter` at startup (`Preferences.setObject` skips names listed there) — without it, each write echoed the entire multi-kilobyte property and flooded the graphical CLI.

### Decision 7: Unused Turns Roll Over to Later Elements
- **Problem**: The static greedy allocation gives the whole budget to the element with the best estimated marginal yield (on a fresh map, hot dominates: ~102-gem farthest piles). When that element's eligible list runs out early — likely on a heavily farmed map, where most feed-listed "unspent" piles were already claimed the same day — the leftover adventures were silently discarded: the run ended with adventures unused while every other element printed "0 turns allocated" (observed: 190 turns planned, 414 hot piles walked = 335 spent + 8 gated + 71 mined, 119 adventures left on the table).
- **Decision**: In live runs, an element with 0 allocated turns is no longer skipped unconditionally. If adventures remain and the element has eligible piles, it receives a **rollover** allocation: `farmTurns = min(my_adventures(), elemPileCounts)`, no planned tub soak (the on-gate emergency soak path still applies), and its plan line is marked `[Rollover]`. Rollover turns are excluded from `Total Turns Planned`, which keeps reporting the static plan. Dry run still previews only the static allocation. The `spentshared` cross-check verdict now always prints (pass or fail, with a key-range diagnostic in debug mode) so the feed's spent-state semantics are observable without a debug run.

---

### Decision 8: Execute Elements in Planned-Value Order (Allocation Descending), Not Buff-Carryover Order
- **Problem**: Greedy allocation ranked spooky first (its farthest piles estimate ~90 gems each) and gave it the entire budget, but execution followed `optimize_element_order` (hot -> stench -> cold -> spooky -> sleaze). Hot, stench, and cold ran as *rollover* elements and burned all 119 adventures first (their far clusters were already spent today, so stench ground 22-32-gem mid piles while spooky's 70-102-gem far piles sat untouched). Spooky then executed last, found zero adventures, and printed a full hollow plan (118 piles + tub soak + reachability) that earned nothing, including a bogus `[Tub Note]` blaming spent tubs when in fact no soak was attempted because adventures ran out.
- **Decision**: After allocation, `targetElems` is re-sorted by `allocatedTurns` descending (ties keep the `optimize_element_order` buff-carryover chain) so the element the planner valued most executes first; planned tub soaks are simulated in the same order. An element that reaches execution with zero adventures despite a positive allocation (possible when an earlier element's emergency tub soaks overran the budget) prints a single orange `[ELEMENT] Starved:` line instead of a hollow plan, and the `[Tub Note]` wording now distinguishes spent tubs from tubs already soaked earlier in the run.

### Decision 9: Tub Soaks Retry Across Every Granting Tub; Failure Stops the Element Clean; Adventures Cap Is a Daily Property
- **Problem**: A production run planned a single Sleaze Tub soak for hot; the tub had already been claimed that day (by play outside the script, so the ledger could not know it), the soak loop skipped it after one try, and the run then farmed 235 hot piles at unbuffed res 34 - every planned pile above 34 gated and the ~100-gem top piles were unreachable. The emergency on-gate path had the same single-pass behavior (and only considered one tub per type, capped at two types). Separately, the `crimbo26Gems_adventures` cap was a plain property, so a value set for one day silently capped every later run.
- **Decision**: The planned-soak and emergency paths now probe a retry pool of EVERY tub whose `TUB_GRANTS` entry includes the element (nearest first, `TUB_PROBE_CAP = 10` probes per slot, candidates skipped if already soaked this run or that tub type's waters effect is already active) and stop only when a soak lands (status 1, resistance rose, or waters effect active). Spent tubs are ledger-recorded by `claim_poi`, so later scans and later elements exclude them. If no soak lands and live resistance cannot reach the plan's top pile, the element prints a red `[Tub FAILURE]` line and is skipped (adventures roll over to later elements) rather than farming blind. The adventures cap moves to `_crimbo26Gems_adventures` (underscore = KoLmafia daily, cleared at rollover) with a one-time migration from the old plain name. The `spentshared` cross-check also prints a SKIPPED verdict when the ledger is too young to verify (<10 entries), so the verdict line is never silently missing from the log.

## Current State & Future Extension Ideas
- **Current State**: `crimbo26_hell_gems.ash` is complete, verified on full multi-hundred-turn runs (e.g., 186 adventures $\rightarrow$ +13,266 Hell gems), and requires zero manual intervention once configured.
- **Potential Future Extensions**:
  1. **Automated Labyrinth Exploration / Digging**: A companion script parsing `st[i] == 1` frontier tiles from `action=updates` and hitting `crimbo26.php?action=digchoice&pos=X,Y&page=1` to expand deep corridors (`|X| + |Y| >= 1100`) for maximum-tier 51-resistance gem piles and tubs.
  2. **Targeted O-M-N Combat Farming**: A companion script filtering `st[i] == 2` combat rooms whose 3-word names match desired initial permutations and automating `crimbo26.php?action=adventure&pos=X,Y`.

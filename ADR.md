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
- **Decision**: Always pass `false` as the second argument (`visit_url(url, false)`) to force **HTTP GET**. Paginate `crimbo26.php?action=updates&since=<seq>` (starting at `0` until `"more":true` is absent) to retrieve clean JSON room tuples (`[tileIdx, state, extra, protoId, "Title", gate, "img"]`) alongside `spent` and `acchidden` arrays. Convert `tileIdx` using `x = (tileIdx % N) - C` and `y = (tileIdx / N) - C` (where `N = 1333, C = 666`).

### Decision 2: Use `numeric_modifier("<Element> Resistance")` for Resistance Levels—NEVER `elemental_resistance()`
- **Problem**: In KoLmafia ASH, `elemental_resistance($element[stench])` returns the **percentage damage reduction** (e.g., `89%`), **not** resistance levels (e.g., `26`). Comparing `89 >= 51` caused early versions to falsely assume the player had exceeded the 51-level cap and skip soaking in tubs.
- **Decision**: Always use `to_int(numeric_modifier(cap_first(elem) + " Resistance"))` to read exact resistance levels. Subtract active river buff modifiers (`numeric_modifier($effect[Waters of ...], modName)`) when computing unbuffed gear+passive levels so the planner accurately schedules tub soaks before buffs expire.

### Decision 3: Each Gem Pile Is Single-Use & Enforces Resistance via a Disabled HTML Button (`disable`)
- **Problem**: Every Gem Pile coordinate is permanently added to `spent` after 1 visit. Additionally, when the player's live resistance level is below a pile's exact requirement, `crimbo26.php?action=poi&pos=X,Y&page=1` returns HTML containing `<input type=button class='button' disable ... value="Pick them Up (1)"> (requires X resistance)` without spending an adventure.
- **Decision**:
  1. Sort all unspent eligible piles by descending Manhattan distance (`sort eligible by -value.dist`) and advance through **distinct** coordinates (1 turn per pile).
  2. In `claim_poi()`, check for `"disable"` + `"Pick them Up"` or `"(requires "` in the response (`return 0`). When encountered, trigger an emergency tub soak if unbuffed or silently advance down the sorted list to lower-requirement piles rather than aborting.

### Decision 4: Parameterless `void main()` + KoLmafia Preferences for Zero-Prompt Execution
- **Problem**: Any ASH script declaring `void main(string args)` forces KoLmafia's GUI to display a blocking `"Please input a value for string args"` modal dialog on every run—even if an overloaded `void main()` is also present.
- **Decision**: Define **only** `void main()` with zero parameters, and expose all runtime options via `get_property("crimbo26Gems_...")` preferences.

### Decision 5: ASH Language Constraints & Pitfalls to Avoid
- **Reserved Keywords**: Never name variables `item`, `element`, `effect`, `location`, `skill`, or `familiar` (they are ASH primitive types and cause compile errors).
- **Missing Built-ins**: Standard ASH lacks `abs()`, `trim()`, `string_to_bytes()`, and map `in` operators. Use custom `abs_val()`, `trim_str()`, and `map contains key`.
- **Regex Escaping**: Inside ASH double-quoted strings, regex backslashes are parsed twice (once by ASH string literal parsing, once by Java `Pattern`). Prefer `index_of()` + `substring()` for JSON array extraction (`"spent":[...]`) and use `[0-9]+` instead of `\\d+`.
- **Choice Resolution**: KoLmafia automatically resolves `crimbo26.php?action=poi` choice adventures via the user's `choiceAdventure` properties during `visit_url(url, false)`, returning `"Adventure Again: Back to the Endless Hell Labyrinth"` directly when successful.

---

## Current State & Future Extension Ideas
- **Current State**: `crimbo26_hell_gems.ash` is complete, verified on full multi-hundred-turn runs (e.g., 186 adventures $\rightarrow$ +13,266 Hell gems), and requires zero manual intervention once configured.
- **Potential Future Extensions**:
  1. **Automated Labyrinth Exploration / Digging**: A companion script parsing `st[i] == 1` frontier tiles from `action=updates` and hitting `crimbo26.php?action=digchoice&pos=X,Y&page=1` to expand deep corridors (`|X| + |Y| >= 1100`) for maximum-tier 51-resistance gem piles and tubs.
  2. **Targeted O-M-N Combat Farming**: A companion script filtering `st[i] == 2` combat rooms whose 3-word names match desired initial permutations and automating `crimbo26.php?action=adventure&pos=X,Y`.

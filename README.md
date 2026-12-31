# Crimbo 2026: Endless Hell Labyrinth Gem Farmer

An automated **KoLmafia ASH script** that maximizes your daily **Hell gem** haul from the **Endless Hell Labyrinth** (`crimbo26.php`), the Crimbo 2026 event in *Kingdom of Loathing*.

- [Introduction](#introduction)
- [Is This For Me?](#is-this-for-me)
- [Installation](#installation)
  - [Option 1: Install via KoLmafia (recommended)](#option-1-install-via-kolmafia-recommended)
  - [Option 2: Manual install](#option-2-manual-install)
  - [Updating or Removing](#updating-or-removing)
- [Usage](#usage)
  - [Example output](#example-output)
- [Configuration](#configuration)
- [How It Works](#how-it-works)
- [Frequent Questions](#frequent-questions)
- [Bonus: Regex Filters for Manual UI Filtering](#bonus-regex-filters-for-manual-ui-filtering)
- [Development](#development)
- [License](#license)

---

## Introduction

During Crimbo 2026, Kingdom of Loathing players explore **The Endless Hell Labyrinth** — a vast dungeon whose rooms you unlock by exploring and digging. Two kinds of Points of Interest (POIs) matter for profit:

- **Gem Piles** demand a specific elemental resistance (between 4 and 51 levels) and reward **2× that requirement** in Hell gems — up to 102 gems for a single adventure. Every pile is single-use: revisiting one says "You've already done this."
- **Tubs** grant a 100-turn "river" buff that boosts **two** resistances at once, letting you reach piles your gear alone cannot. Each tub can be soaked once per day ("Why not! (1 Adventure)"; a used tub says "You don't want to hop in there again."). Execution soaks the **farthest** unspent granting tub first - the same tubs the plan prices - and every landed soak prints the tub's distance plus the exact resistance delta for each element it grants, so the bonus law is measured in-game instead of assumed. Observed so far: distance 49-64 -> **+6**, distance 1161 -> **+21**; the estimate is a two-point fit of those anchors until more soaks log real deltas.

`crimbo26_hell_gems.ash` automates the entire daily loop. It fetches every discovered room directly from the game's JSON update feed (no HTML scraping), ranks all unspent gem piles by payout, simulates tub-buff uptime and gear maximization, equips your best elemental resistance gear, spends your adventures starting from the furthest — most profitable — piles, and reports exactly what it earned. A verified production run spent 186 adventures and yielded **+13,266 Hell gems** with zero manual intervention (KoLmafia r29535).

| Element | Gem |
| :--- | :--- |
| Hot | `Hell ruby` |
| Cold | `Hell sapphire` |
| Spooky | `Hell hematite` |
| Stench | `Hell emerald` |
| Sleaze | `Hell amethyst` |

The whole tool is a single self-contained `.ash` file, released under the MIT license.

## Is This For Me?

You want this script if:

- You play Kingdom of Loathing with [KoLmafia](https://kolmafia.us) and have access to the Crimbo 2026 Endless Hell Labyrinth.
- You have adventures to burn each day and would rather not hand-track thousands of map coordinates, per-pile resistance requirements, and 100-turn buff timers.
- You are fine with the script equipping your best elemental-resistance gear (via KoLmafia's built-in maximizer) while it runs. It never buys or sells anything in the mall.

You do **not** need endgame resistance gear to start: the planner accounts for tub soaks and works with whatever resistance you can reach. The further your gear can push you, the further out — and the higher paying — the piles it can queue up.

## Installation

### Option 1: Install via KoLmafia (recommended)

Run this single command in the **KoLmafia CLI** (the Graphical CLI or the command-line window — *not* your system terminal):

```text
git checkout Omnipotent/Crimbo26-Gem-Farmer.git main
```

KoLmafia has built-in support for installing scripts straight from GitHub repositories. The command above shallow-clones this repository into KoLmafia's own `git/` folder, then copies everything from the repository's `scripts/` folder into your KoLmafia `scripts/` folder — for this repo, that is `crimbo26_hell_gems.ash`. KoLmafia keeps track of the repository for you, so updating is a single command any time (see [Updating or Removing](#updating-or-removing)).

> **Note:** KoLmafia only copies files under the repository's `scripts/`, `data/`, `images/`, `relay/`, `ccs/`, and `planting/` folders. Documentation like this README stays inside the managed clone and is never scattered across your KoLmafia directory.

### Option 2: Manual install

1. Download this repository (**Code → Download ZIP**), or clone it with your own git client.
2. Copy `scripts/crimbo26_hell_gems.ash` into your KoLmafia `scripts/` directory.

Manual installs don't get one-command updates — you'll need to re-download and re-copy when new versions ship.

### Updating or Removing

If you installed via KoLmafia, these commands manage the repository for you:

```text
git update Crimbo26-Gem-Farmer
```

pulls the latest commits and re-copies any changed scripts. Plain `git update` (no argument) updates **every** git-installed project at once.

```text
git list
```

shows every repository KoLmafia is currently managing, and

```text
git delete Crimbo26-Gem-Farmer
```

removes the managed clone **and** the scripts it copied into your KoLmafia folder.

## Usage

Run the script from the KoLmafia CLI:

```text
crimbo26_hell_gems
```

It runs with **no popup prompts** by design — every option is a KoLmafia preference instead (daily knobs auto-clear at rollover; stable strategy preferences persist; see [Configuration](#configuration)). A quick way to sanity-check a fresh install:

```text
set _crimbo26Gems_dryRun = true
crimbo26_hell_gems
```

> **Note:** dry run is property-only. Typing `crimbo26_hell_gems dry` does **not** enable it — `main()` takes zero parameters by design (a parameterized `main` would make KoLmafia pop an input dialog on every plain run), so trailing arguments are silently ignored. Run with no arguments and set/reset the property instead (or use the one-shot `crimbo26Gems_once` override).

A dry run prints the full plan — gear simulation, tub soak scheduling, pile selection, and projected yields — without visiting a single Point of Interest.

### Example output

Abridged example of a live run (names and numbers illustrative):

```text
=== Crimbo 2026: Endless Hell Labyrinth Gem Planner ===
Adventures: 300 | Elements: hot,stench | Maximize Yield: true | Double-Dip Tubs: true | Dry Run: false
Scanned 143 unspent Gem Piles & Tubs.
Visit ledger: 12 location(s) already visited today (auto-clears at rollover).
-----------------------------------------
Element: HOT | Turns: 152 (150 distinct piles out of 152 eligible)
  Unbuffed Gear/Passive Res Levels: 24 -> Effective Cap (w/ Tubs): 51
  Tub Uptime Plan: Sleaze Tub at (-212,305) [+1t soak -> 100t] + Stench Tub at (87,-140) [+1t soak -> 100t]
  Top Pile: Scorching Hot Gem Pile at (-431, 288) [~102 gems]
  150th Pile: Damp Hot Gem Pile at (-102, 77) [~36 gems]
  Projected Yield for hot: ~8120 gems across 150 distinct piles.
-----------------------------------------
Element: STENCH | Turns: 148 (147 distinct piles out of 147 eligible)
  Unbuffed Gear/Passive Res Levels: 21 -> Effective Cap (w/ Tubs): 51
  Projected Yield for stench: ~7820 gems across 147 distinct piles.
  [Tub 1/1] Soaking in Stench Tub at (87, -140)...
  [Live] Actual Stench Resistance Levels: 46
  [1/147] Mined Scorching Stench Gem Pile at (-402, 275)
  ...
=========================================
Total Turns Planned: 300 / 300 | Total Estimated Gems: ~15940
=== Actual Hell Gems Earned This Run ===
  Hot (hell ruby): +8006 (Total in bag: 8240)
  Stench (hell emerald): +7812 (Total in bag: 7930)
Total Actual Gems Earned: 15818
```

## Configuration
All settings persist across sessions via KoLmafia preferences (`set <property> = <value>`):

| Property | Default | Description |
| :--- | :--- | :--- |
| `crimbo26Gems_maximizeYield` | `true` | **`true`**: Spends the budget top-down on a **merged global value queue** - every eligible pile across *all* target elements ranked hardest-first (estimated resistance requirement descending, farther piles first on ties - a monotonic proxy for payout), so the richest piles everywhere get mined first instead of one element's long tail draining the budget; each element is hard-capped by its buff window (uptime now, or ~100 from the last planned soak - soaks reset their type, they do not stack).<br>**`false`**: Divides turns evenly across each target element. Persistent strategy preference. |
| `_crimbo26Gems_adventures` | `0` | Number of adventures to spend (`0` = spend all remaining `my_adventures()`). Underscore = **daily** property: auto-cleared at rollover, so a cap set for one day cannot leak into later days (the old plain name `crimbo26Gems_adventures` persisted forever; a stale value under it is now **ignored** with an orange `[Legacy]` notice and never auto-copied). Whenever a cap binds, the header prints an orange `[Budget]` line naming the source and the uncap command, so a cap is never silent. |
| `_crimbo26Gems_elements` | `hot,cold,spooky,stench,sleaze` | Comma-separated list of target gem elements to consider. **Daily** (temporary): auto-clears at rollover. |
| `crimbo26Gems_doubleDipTubs` | `true` | **`true`**: Soaks in up to **two** different tub types per element to stack two 100-turn river buffs.<br>**`false`**: Uses at most one tub buff per element. Persistent strategy preference. |
| `crimbo26Gems_minGemsPerTurn` | `30` | Minimum estimated gem payout per turn required to visit a pile (`0` = no floor). **Permanent** key (survives rollover like `maximizeYield`); the daily `_crimbo26Gems_minGemsPerTurn` also works and is copied into the permanent key once, with a loud print. Precedence: `crimbo26Gems_once` override > daily > permanent > default 30 (≈ dist ≥ 464 under the payout law). |
| `crimbo26Gems_sweepFloor` | *(follows `minGemsPerTurn`)* | Value floor for the **leftover sweep** only (ADR 26). Unset = the sweep follows `minGemsPerTurn`, so a run never ends with a tail of sub-floor scrap mines (gems-per-adventure is the metric, not raw gem total). `0` = mine scrap anyway (the old ADR 25 behaviour: an unspent adventure earns 0 gems). **Permanent** key; daily `_crimbo26Gems_sweepFloor` and a `crimbo26Gems_once` `sweepFloor=` override work too, same precedence. |
| `_crimbo26Gems_dryRun` | `false` | **`true`**: Simulates gear maximization, tub uptime, and pile selection without spending turns. **Daily** (temporary): a test toggle auto-clears at rollover so it can never leak into a production run. |
| `_crimbo26Gems_debug` | `false` | **`true`**: Prints verbose JSON batch counts, skipped piles, and diagnostic details. **Daily** (temporary): auto-clears at rollover. |
| `crimbo26Gems_once` | *(empty)* | Per-run overrides: `key=value,key=value` for any daily knob (`adventures`, `elements`, `minGemsPerTurn`, `sweepFloor`, `dryRun`, `debug`). Consumed and cleared by the run, so it can never leak into a later run. |

Example — cap a run at 100 adventures and farm only hot and stench piles:

```text
set _crimbo26Gems_adventures = 100
set _crimbo26Gems_elements = hot,stench
```

Example — preview the plan without spending anything:

```text
set _crimbo26Gems_dryRun = true
```

Example — per-run overrides without touching the daily knobs:

```text
set crimbo26Gems_once = dryRun=true,adventures=50
crimbo26_hell_gems
```

---

## How It Works

1. **Map & POI Discovery (`scan_labyrinth`)**:
   - Fetches `crimbo26.php` via **HTTP GET** (`visit_url("crimbo26.php", false)`) to read grid dimensions (`N = 1333`, `C = 666`) and prototype definitions (`"protos"`).
   - Paginates `crimbo26.php?action=updates&since=<seq>` via HTTP GET to collect every unlocked room tuple (`[tileIdx, state, extra, protoId, "Title", ...]`), plus the `acchidden` tile array. The feed has **no `spent` key** — observed batch-1 keys are `i k more n protos rooms seq spentshared towers`. `spentshared` is parsed and cross-checked against the daily visit ledger on every run: if ≥10 ledger-confirmed locations appear in the feed list at a ≥70% hit rate, it is merged into the scan's spent filter automatically (a `[Scan] spentshared VERIFIED` line is printed).
   - Converts `tileIdx` into signed map coordinates (`x = (tileIdx % N) - C`, `y = (tileIdx / N) - C`) and Manhattan distance (`|x| + |y|`).
   - Filters strictly for unspent, unhidden Gem Piles (`kind == "trial"`) and Tubs (`kind == "hottub"`).
   - Excludes every location recorded in the **daily visit ledger** (`_crimbo26GemsLedger`, deleted automatically at rollover): piles/tubs already mined, spent, or soaked today are skipped instead of re-walked into, and piles refused earlier keep their TRUE `(requires N ...)` requirement instead of the distance estimate. At startup the script appends `_crimbo26GemsLedger` to KoLmafia's `logPreferenceChangeFilter` preference, which suppresses the per-write "Preference ... changed from ... to ..." CLI echo that would otherwise flood the session with the full multi-kilobyte ledger on every visit.

2. **True Unbuffed Resistance Calculation (`get_unbuffed_gear_resistance`)**:
   - Measures baseline passive/skill resistance levels (`numeric_modifier("<Element> Resistance")`) **excluding** any currently active temporary Crimbo river buffs (*Waters of Cocytus*, *Pyriphlegethon*, *Lethe*, *Styx*, *Acheron*).
   - Simulates KoLmafia's Modifier Maximizer (`maximize("<elem> res, -tie", true)`) to determine the highest unbuffed gear+passive resistance achievable per element.

3. **Dual-Element Tub Stacking & Uptime Simulation**:
   - Each of the 5 tubs grants a distinct 100-turn status effect boosting **two** elements simultaneously:
     - **Sleaze Tub** $\rightarrow$ *Waters of Cocytus* (**Stench + Hot**)
     - **Stench Tub** $\rightarrow$ *Waters of Pyriphlegethon* (**Hot + Spooky**)
     - **Cold Tub** $\rightarrow$ *Waters of Lethe* (**Stench + Sleaze**)
     - **Spooky Tub** $\rightarrow$ *Waters of Styx* (**Sleaze + Cold**)
     - **Hot Tub** $\rightarrow$ *Waters of Acheron* (**Cold + Spooky**)
   - **Soak retries**: the soak loop probes **every** tub granting the element (nearest first, capped at 25 probes per slot) until a soak actually lands; a spent tub is recorded in the daily ledger and the next candidate is tried. Every probe and soak line prints its exact adventure cost, so the cost model is observable in-run rather than assumed. If no granting tub can land and live resistance cannot reach the plan's top pile, the element prints a red `[Tub FAILURE]` line and is skipped instead of farming blind - leftover adventures roll over to later elements. The same retry pool serves the on-gate emergency refresh.
   - Chains elements (`hot -> stench -> cold -> spooky -> sleaze`) so shared tub buffs carry across consecutive elements, then re-sorts them by allocated turns (descending; ties keep the chain) so the element the planner valued most executes first and cannot be starved by rollover elements running earlier.
   - Simulates the 100-turn countdown across all planned turns and skips soaking whenever unbuffed gear+passive levels already reach the **51** resistance cap.
   - **Buff-window budgeting (non-additive)**: a waters soak lasts 100 adventures *from the moment it lands*, and any adventure spent anywhere ticks every active effect down - including the other planned soaks of the same element, which all land at its start. Soaks therefore **reset** their own granting type rather than stacking: planned coverage is ~100 turns from the last soak, not `uptime + 100 per soak`. Each element's plan is checked against that window; a gear-only element (unbuffed res >= 51) needs no window. If the window cannot cover the allocated turns, the element's turns are trimmed so no mining is scheduled unbuffed, and the trimmed turns are **redistributed** to elements whose window still has headroom (in execution order) instead of being wasted; any leftover prints an orange `[Budget]` line. Both cases print `[Buff Window]` / `[Buff Window Trim]` lines, and the per-element uptime simulation also ticks down the soaks themselves (a soak is an adventure). The on-gate emergency refresh remains the mid-run safety net.

4. **Multi-Pile Execution & Fallback (`claim_poi`)**:
   - Sorts all eligible unspent piles for each element **hardest-first** (estimated resistance requirement descending — the ledger's TRUE requirement where known — farther piles first on ties; the payout value it proxies is monotonic in distance), so allocation, projection, and execution all walk the same order (1 turn per distinct coordinate).
   - Visits `crimbo26.php?action=poi&pos=X,Y&page=1` via HTTP GET.
   - If KoL renders a disabled `"Pick them Up (1) (requires X resistance)"` button (`status == 0`), the script automatically triggers an emergency tub soak (if available) or steps down cleanly to piles within the character's current resistance level without wasting turns.
   - **Turn rollover**: turns are allocated statically by estimated marginal yield, but if an element exhausts its eligible list while adventures remain (common on heavily farmed maps), the leftover budget rolls over to the next elements instead of being discarded. Rollover elements print a `[Rollover]` plan line, get no planned tub soak, and still record every outcome in the daily ledger. An element that reaches execution with zero adventures despite a positive allocation prints a single `Starved` line instead of a hollow plan.
   - **Leftover sweep**: after every element has run, any remaining adventures are swept automatically. The script merges all above-floor piles the element loop never reached with the below-floor scrap piles, filters them through the **sweep floor** (ADR 26: `crimbo26Gems_sweepFloor`, unset = it follows `minGemsPerTurn` so scrap is never swept by default; `0` = mine scrap anyway), and walks them in **per-element blocks** — richest block first (keyed by its best pile), dist-descending within a block — because the sweep is gear-only and every element needs its own gear set: blocks cap equipment churn at one maximize per element actually walked (the summary line reports `across N gear set(s)`). No tub soaks. Piles above your live resistance are skipped without a visit (they stay available for future runs), and every swept pile is ledger-recorded like any other. When the floor refuses the entire sweep supply, an orange `[Leftover Sweep]` line reports the adventures left unspent and names the knob; otherwise watch the orange intro/summary lines and the per-pile `[Sweep n]` lines.
   - **Dry lists are named**: if an element scheduled N piles but the map only supplied M (the feed cannot see spent state - a heavily farmed map can list piles that were already claimed today; discovering one costs 0 adventures), an orange `[List Dry]` line reports scheduled vs mined with the spent/gated breakdown, and the unmined allocation flows to the leftover sweep. A final `Adventures Spent: X / Y` line reports how much of the budget actually left your pocket after every reallocation path ran.

---

## Frequent Questions

> **It printed "No unspent Gem Piles or Tubs found." What gives?**
>
> The script can only see rooms KoL has already revealed to your character — it reads the labyrinth's `action=updates` feed rather than scraping the map. Make sure the Crimbo 2026 event is active, that you have visited the Endless Hell Labyrinth (`crimbo26.php`) at least once, and that there are actually rooms left to loot. Gem Piles are single-use, so a heavily farmed map can legitimately come up empty.

> **Can I see the plan before spending any adventures?**
>
> Yes — `set _crimbo26Gems_dryRun = true`, then run the script. It simulates gear maximization, tub uptime, and pile selection, and prints projected yields without visiting anything.

> **Can I set options for just one run?**
>
> Yes — `set crimbo26Gems_once = dryRun=true,adventures=50` then `crimbo26_hell_gems`. The script consumes and clears the property, so the next run is unaffected. Trailing arguments (`crimbo26_hell_gems (dryRun=true)`) do **not** work: `main()` takes zero parameters, so KoLmafia silently drops them.

> **Why did it skip a pile that "requires more resistance"?**
>
> Pile requirements are estimated from map distance, and the script re-checks your live resistance when it arrives at each pile. If your gear cannot reach a pile, it either soaks in a tub (when one helps) or silently steps down to lower-requirement piles — it never wastes an adventure on a disabled button. You can also narrow `_crimbo26Gems_elements` to the elements you can actually support.

> **What are tubs, and why does the script soak in them?**
>
> Each tub grants a 100-turn buff raising two resistances at once (the full mapping is in [How It Works](#how-it-works)). Soaking costs one adventure but unlocks higher-tier piles worth up to 102 gems per turn. With the default `crimbo26Gems_doubleDipTubs = true`, it stacks up to two different tub buffs per element.

> **How often should I run it?**
>
> As often as you like — even repeatedly on the same day. Every POI the script visits is recorded in a daily ledger (`_crimbo26GemsLedger`, cleared automatically at rollover), so later runs skip everything already mined, spent, or soaked today instead of re-walking into it. You can safely abort a run mid-way; the ledger keeps whatever was already visited. Tub buffs still expire after 100 turns, so the planner recomputes everything from scratch on every run.

> **Does it spend my meat or touch my inventory beyond gems?**
>
> No mall purchases or sales, ever. It does equip your best resistance gear via KoLmafia's maximizer while running, and it reports the exact gem delta at the end of the run.

---

## Bonus: Regex Filters for Manual UI Filtering

For manual filtering inside the Endless Hell Labyrinth Accessible Mode filter box:

- **3-Word Combat Zones Starting with Permutations of `O`, `M`, `N` (No Repeats)**:
  ```regex
  ^The (O\S+ (M\S+ N|N\S+ M)|M\S+ (O\S+ N|N\S+ O)|N\S+ (O\S+ M|M\S+ O))\S* \(
  ```
- **Coordinates with `|X| >= 450` OR `|Y| >= 450`**:
  ```regex
  at (-?(4[5-9]\d|[5-9]\d{2}|\d{4,}),|.*?, -?(4[5-9]\d|[5-9]\d{2}|\d{4,})$)
  ```
- **Combined `O-M-N` Permutation Zones AND `|X| >= 450` OR `|Y| >= 450`**:
  ```regex
  ^The (O\S+ (M\S+ N|N\S+ M)|M\S+ (O\S+ N|N\S+ O)|N\S+ (O\S+ M|M\S+ O))\S* \(\d+\) at (-?(4[5-9]\d|[5-9]\d{2}|\d{4,}),|.*?, -?(4[5-9]\d|[5-9]\d{2}|\d{4,})$)
  ```

---

## Stopping A Run Mid-Flight

The script polls its stop channel at EVERY loop iteration that can spend an adventure (mining loop, tub-soak probes, emergency-refresh probes, element loop):

- `set _crimbo26Gems_stop = true` — a daily property. KoLmafia runs scripts on their own thread (the UI and relay keep updating during a run), so the CLI stays usable mid-run: type the set command while a run is in flight and the next adventure checkpoint halts it.

On detection the script prints one orange `[Stop]` line and halts between adventures. The visit ledger already holds every mined/spent/soaked location, so a re-run resumes exactly where the stop landed. The property is cleared at the start of every run, so a stop request aimed at a previous run can never pre-abort a fresh one.

Why self-polled channels: the script never calls `adventure()` — it spins on `visit_url` + `run_choice` in raw for-loops — so KoLmafia-side stop affordances have no checkpoint to land on between its iterations; in the 2026-12-23 live run the run kept mining after a stop attempt. The property is checked inside the script's own loops, where it is guaranteed to land between adventures. Note: KoLmafia r29556 has no file I/O functions (`file_exists`/`delete_file` are undefined there), so there is no flag-file channel — property only.

## What Each Mined Line Reports (Yield Telemetry)

- Every `[n/N] Mined ...` line ends with `(N gems)— the TRUE `item_amount` delta for that pile, not the projection.
- Each element closes with a blue `[Actual]` line: gems landed across mined piles, the average, and the projection it is compared against.
- Observed distribution (2026-12-23 live run, 43 cold piles): payout tracks Manhattan distance — dist < 210 → 16-20 gems; dist 430-520 → 20-40; dist > 730 → 40-102. The plan mines best-first (estimate, which is monotonic in distance), so yields DECLINING through a run are the shape of the map, not a regression: once the far piles are mined, every remaining eligible pile is a scrap.
- The projection uses the measured payout law `estimate_payout_gems`, refit 2026-12-27 from ~90 field anchors (ADR 38): piecewise-monotone — flat 18 below dist ~380, +19/100 per dist to 50 at 550, +32/100 per dist to 98 at 700, flat 98 beyond — replacing the old +1-per-7 linear curve that under-priced the M 555-603 band (paid 52-72, estimated 43-48) and refused proven above-floor piles at floor 50. The far tier's post-900 mean (~84) is deliberately not priced: a declining tail would break the monotonic-distance ordering the sweep relies on, so far projections stay ~+14 optimistic (ADR 38). Per-element offsets (ADR 39, refit after run 8 — run 7's hot sample (n=7) was a single cluster; run 7+8 pooled means give hot +3): hot +3, cold +3, spooky +2, stench 0, sleaze -14 — at floor 50 this refuses sleaze's 42-52 band instead of mining it at avg 44 and prices hot's 40-72 cluster spread at its pooled mean; within-element cluster variance (spooky 40-44 vs 84-102 at identical distance) is per-pile randomness no position-derived metric can predict (ADR 39). Run 9 (2026-12-30) re-verified all five offsets across 371 field anchors and changed none: every observed payout is even (granularity 2, observed cap 102 - the flat-98 tier is a mean, not a ceiling), the stench -7 candidate died on cluster swing (the band's run-9 respawn was one 102-cap cluster, flipping the pooled band mean), and the post-900 decline is now measured at -9 to -13 across four elements (n=82) but stays unpriced per ADR 38's monotonicity constraint (ADR 40).
- Value floor knob: **permanent** key `crimbo26Gems_minGemsPerTurn` (survives rollover like `maximizeYield`/`doubleDipTubs`), default **30** (≈ dist ≥ 444 under that law) when nothing is set — piles paying scraps are left unmined by default, and each element's orange `[Marginal]` line reports how many eligible piles the floor refused plus what the last scheduled pile pays. Precedence: `crimbo26Gems_once` override > daily `_crimbo26Gems_minGemsPerTurn` > permanent `crimbo26Gems_minGemsPerTurn` > default 30; a value set via the daily key is copied into the permanent key once, with a loud print, so it never evaporates at rollover. A blue `[Floor]` line prints the effective value and which key won, every run. Override in both directions: `set crimbo26Gems_minGemsPerTurn = 0` mines every eligible pile (more raw gems, more adventures spent); higher cuts deeper. Honest trade-off either way: a refused pile stays eligible for future runs (the ledger does not mark it spent), but its adventure goes unspent — an unspent adventure earns 0 gems, so the floor trades gems for wall-clock time and signal clarity.
- Sweep floor (ADR 26): the leftover sweep has its OWN cutoff, `crimbo26Gems_sweepFloor` (permanent; daily `_crimbo26Gems_sweepFloor`; `crimbo26Gems_once` `sweepFloor=` override). Unset = it **follows `minGemsPerTurn`**, so a run can never end with a tail of sub-floor scrap mines — the 2026-12-23 fourth run mined 30-48 gem piles at floor 50 because the ADR 25 sweep ignored the floor and its only remaining supply was scrap. `set crimbo26Gems_sweepFloor = 0` restores "spend the remainder anyway" (an unspent adventure earns 0 gems, so mining beats skipping — the old rationale). The blue `[Floor]` header line reports the effective sweep floor and which key won; when the floor refuses the entire sweep supply, an orange `[Leftover Sweep]` line says so and names the knob. The sweep also walks **per-element blocks** (richest block first, dist-descending within), capping equipment churn at one maximize per element — the summary line reports `across N gear set(s)`.
- `[ResGap]` resistance telemetry (ADR 28): element `[Gate]` lines annotate the estimated gap (inside +3 of Astral Shell + Elemental Saucesphere reach / beyond +3 / true-req scatter), the sweep summary counts above-live-resistance skips with their estimated gem value, and a run-end `[ResGap]` line reports the share of gates/skips inside the +3 band that MP-only resistance buffs cover at zero adventure cost. The script casts **no** resistance skills — gear and tubs remain the primary levers (tubs reach the 51 cap where they land), and the telemetry is the evidence needed to justify ever adding gap-filling casts behind a knob.

## Development

- Source: [github.com/Omnipotent/Crimbo26-Gem-Farmer](https://github.com/Omnipotent/Crimbo26-Gem-Farmer) — bug reports and pull requests are welcome via [GitHub issues](https://github.com/Omnipotent/Crimbo26-Gem-Farmer/issues).
- [`ADR.md`](ADR.md) documents the architecture decisions and hard-won KoLmafia ASH pitfalls behind this script (HTTP GET vs. POST, resistance *levels* vs. percentages, disabled-button pile enforcement, zero-prompt execution, and more). Read it before modifying the script.
- Repository layout note: the script lives at `scripts/crimbo26_hell_gems.ash` on purpose — `scripts/` is one of the folders KoLmafia's `git checkout` syncs into your KoLmafia directory, so the one-line install works out of the box.

## License

MIT © 2026 Nicholas Wilkie. See [LICENSE](LICENSE).

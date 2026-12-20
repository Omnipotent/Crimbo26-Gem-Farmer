# Crimbo 2026: Endless Hell Labyrinth Gem Farmer (`crimbo26_hell_gems.ash`)

An automated **KoLmafia ASH script** designed to maximize daily Hell gem yields (`Hell ruby`, `Hell sapphire`, `Hell hematite`, `Hell emerald`, `Hell amethyst`) from the **Crimbo 2026 Endless Hell Labyrinth** (`crimbo26.php`).

---

## 1. Quick Start & Usage

1. Place `crimbo26_hell_gems.ash` in your KoLmafia `/scripts/` directory.
2. Run directly from the KoLmafia Graphical CLI with **no popup prompt**:
   ```text
   call crimbo26_hell_gems.ash
   ```

### CLI Configuration Properties
All settings persist across sessions via KoLmafia preferences (`set <property> = <value>`):

| Property | Default | Description |
| :--- | :--- | :--- |
| `crimbo26Gems_maximizeYield` | `true` | **`true`**: Greedily allocates turns to the highest-paying piles across *all* target elements (factoring in tub soak costs).<br>**`false`**: Divides turns evenly across each target element. |
| `crimbo26Gems_adventures` | `0` | Number of adventures to spend (`0` = spend all remaining `my_adventures()`). |
| `crimbo26Gems_elements` | `hot,cold,spooky,stench,sleaze` | Comma-separated list of target gem elements to consider. |
| `crimbo26Gems_doubleDipTubs` | `true` | **`true`**: Soaks in up to **two** different tub types per element to stack two 100-turn river buffs.<br>**`false`**: Uses at most one tub buff per element. |
| `crimbo26Gems_minGemsPerTurn` | `0` | Minimum estimated gem payout per turn required to visit a pile (`0` = no floor). |
| `crimbo26Gems_dryRun` | `false` | **`true`**: Simulates gear maximization, tub uptime, and pile selection without spending turns. |
| `crimbo26Gems_debug` | `false` | **`true`**: Prints verbose JSON batch counts, skipped piles, and diagnostic details. |

---

## 2. How the Script Works (Architecture)

1. **Map & POI Discovery (`scan_labyrinth`)**:
   - Fetches `crimbo26.php` via **HTTP GET** (`visit_url("crimbo26.php", false)`) to read grid dimensions (`N = 1333`, `C = 666`) and prototype definitions (`"protos"`).
   - Paginates `crimbo26.php?action=updates&since=<seq>` via HTTP GET to collect every unlocked room tuple (`[tileIdx, state, extra, protoId, "Title", ...]`), plus the `spent` and `acchidden` tile arrays.
   - Converts `tileIdx` into signed map coordinates (`x = (tileIdx % N) - C`, `y = (tileIdx / N) - C`) and Manhattan distance (`|x| + |y|`).
   - Filters strictly for unspent, unhidden Gem Piles (`kind == "trial"`) and Tubs (`kind == "hottub"`).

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
   - Orders elements (`hot -> stench -> cold -> spooky -> sleaze`) so shared tub buffs carry across consecutive elements.
   - Simulates the 100-turn countdown across all planned turns and skips soaking whenever unbuffed gear+passive levels already reach the **51** resistance cap.

4. **Multi-Pile Execution & Fallback (`claim_poi`)**:
   - Sorts all eligible unspent piles for each element from furthest (highest gem payout, up to 102 gems/turn) to closest (1 turn per distinct coordinate).
   - Visits `crimbo26.php?action=poi&pos=X,Y&page=1` via HTTP GET.
   - If KoL renders a disabled `"Pick them Up (1) (requires X resistance)"` button (`status == 0`), the script automatically triggers an emergency tub soak (if available) or steps down cleanly to piles within the character's current resistance level without wasting turns.

---

## 3. Bonus: Regex Filters for Manual UI Filtering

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

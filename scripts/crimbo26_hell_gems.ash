script "crimbo26_hell_gems.ash";
// ============================================================================
// CRIMBO 2026: ENDLESS HELL LABYRINTH GEM & TUB PLANNER (FINAL OPTIMIZED)
//
// Run with NO popup prompt:
//   crimbo26_hell_gems
//
// Optional parameters via KoLmafia properties (set once in CLI):
//
// DAILY (temporary, underscore = auto-cleared at rollover - per-day tuning and
// test toggles must never leak into a later day's production run):
//   set _crimbo26Gems_adventures = 0        (0 = use all available adventures)
//   set _crimbo26Gems_elements = hot,cold,spooky,stench,sleaze
//   set crimbo26Gems_minGemsPerTurn = 30    PERMANENT value floor per pile
//                                          (estimated gems; survives rollover
//                                          like maximizeYield/doubleDipTubs).
//                                          DEFAULT 30 ~= dist >= 464 under the
//                                          measured payout law: piles below it
//                                          pay scraps and are left unmined.
//                                          0 = mine every eligible pile.
//                                          Precedence: crimbo26Gems_once
//                                          override > daily _crimbo26Gems_... >
//                                          permanent crimbo26Gems_... > default.
//                                          A value set via the daily key is
//                                          copied into the permanent key once,
//                                          with a loud print, so it survives.
//   set _crimbo26Gems_dryRun = false        NOTE: 'crimbo26_hell_gems dry' does NOT enable
//                                          dry run - trailing call arguments are silently ignored
//                                          because main() takes zero parameters (ADR Decision 4: a
//                                          parameterized main would pop KoLmafia's input dialog on
//                                          every plain run). Dry run is property-only.
//   set _crimbo26Gems_debug = false
//   set _crimbo26Gems_stop = true          stop channel: checked between every
//                                          adventure (see STOP_REQUESTED below).
//                                          Cleared at the start of every run so
//                                          a stale value can never abort a fresh
//                                          one. Set it mid-run from the KoLmafia
//                                          CLI: the script runs on its own thread,
//                                          so the CLI stays usable while a run is
//                                          in flight. (r29556 has no file I/O
//                                          functions, so there is no flag-file
//                                          channel.)
//
// PERSISTENT (stable strategy preferences; a legacy plain name is migrated once):
//   set crimbo26Gems_maximizeYield = true   (DEFAULT: true -> picks highest-gem piles across all elements; false -> splits turns evenly)
//   set crimbo26Gems_doubleDipTubs = true
//   set crimbo26Gems_sweepFloor = 0         Leftover-sweep value floor (ADR 26).
//                                          DEFAULT: unset = the sweep FOLLOWS
//                                          minGemsPerTurn, so a run never ends
//                                          with a tail of sub-floor mines (the
//                                          metric is gems per adventure, not raw
//                                          gem total - the 2026-12-23 fourth run
//                                          mined 30-48 gem scrap at floor 50 the
//                                          old way). 0 = mine scrap anyway (the
//                                          old ADR 25 behaviour: an unspent
//                                          adventure earns 0 gems). Daily key
//                                          _crimbo26Gems_sweepFloor and a
//                                          crimbo26Gems_once sweepFloor= override
//                                          work too; same precedence as
//                                          minGemsPerTurn.
//   set crimbo26Gems_resBuff = false     +3 resistance-buff band for gate
//                                          recovery AND the leftover sweep
//                                          (ADR 34 / ADR 36 / ADR 29):
//                                          Astral Shell (+1 all) and Elemental
//                                          Saucesphere (+2 all), 10 MP each,
//                                          cast at 0 adventure cost when a
//                                          gate's true-req gap is inside +3
//                                          or on lapse.
//                                          DEFAULT: true (the 2026-12-25
//                                          fifth run's [ResGap] data proved
//                                          the band worth ~7444 est gems;
//                                          2026-12-26's req-51 gate cluster
//                                          was a +1 gap this band covers).
//                                          Daily key _crimbo26Gems_resBuff
//                                          and a crimbo26Gems_once resBuff=
//                                          override work too; same precedence.
//
// PER-RUN (one-shot, consumed and cleared by the script - cannot leak):
//   set crimbo26Gems_once = dryRun=true,adventures=50
//   crimbo26_hell_gems
// main() takes zero parameters, so call arguments cannot carry settings;
// crimbo26Gems_once is the per-run channel for any of the daily knobs.
//
// Daily visit ledger: every POI this script visits is recorded in the
// "_crimbo26GemsLedger" property, which KoLmafia deletes automatically at daily
// rollover (underscore-prefixed properties are dailies - Preferences.resetDailies).
// Locations recorded as mined/spent/soaked are skipped for the rest of the day,
// so repeated runs (including ones you abort mid-way) never re-walk into places
// that are already done. Gated locations stay eligible, but their TRUE
// resistance requirement is remembered and used instead of the distance
// heuristic in later runs.
//
// Daily gem accumulator: the "_crimbo26GemsDayGems" property (same
// underscore-daily convention) tracks the per-element gems THIS script has
// earned across all runs since rollover. Every run's end prints both the
// per-run rollup and a "Hell Gems Earned Today" block with the running
// total. Manual reset if ever needed: set _crimbo26GemsDayGems = ''
// ============================================================================

record LabyNode {
    string name;
    string category;   // "pile" or "tub"
    string element;    // "hot", "cold", "spooky", "stench", "sleaze"
    int tileIdx;
    int x;
    int y;
    int dist;          // Manhattan distance |x| + |y|
    int estReqRes;     // Estimated resistance requirement (4..51)
    string actionUrl;  // crimbo26.php?action=poi&pos=X,Y&page=1
};

// One entry of the merged global value queue: every eligible pile across all
// target elements, ranked ascending by `rank` (which encodes descending
// estimated payout, with the buff-carryover chain order as tie-breaker).
record QueueItem {
    int rank;
    string elem;
    int pIdx;          // index of this pile within its element's sorted list
};

string[string] MAX_STRINGS;
MAX_STRINGS["hot"]    = "hot res, -tie";
MAX_STRINGS["cold"]   = "cold res, -tie";
MAX_STRINGS["spooky"] = "spooky res, -tie";
MAX_STRINGS["stench"] = "stench res, -tie";
MAX_STRINGS["sleaze"] = "sleaze res, -tie";

element[string] ELEM_MAP;
ELEM_MAP["hot"]    = $element[hot];
ELEM_MAP["cold"]   = $element[cold];
ELEM_MAP["spooky"] = $element[spooky];
ELEM_MAP["stench"] = $element[stench];
ELEM_MAP["sleaze"] = $element[sleaze];

item[string] GEM_ITEM_MAP;
GEM_ITEM_MAP["hot"]    = to_item("hell ruby");
GEM_ITEM_MAP["cold"]   = to_item("hell sapphire");
GEM_ITEM_MAP["spooky"] = to_item("hell hematite");
GEM_ITEM_MAP["stench"] = to_item("hell emerald");
GEM_ITEM_MAP["sleaze"] = to_item("hell amethyst");

// Map each tub type to the two resistances it grants:
// Sleaze Tub -> Waters of Cocytus (Stench + Hot)
// Stench Tub -> Waters of Pyriphlegethon (Hot + Spooky)
// Cold Tub   -> Waters of Lethe (Stench + Sleaze)
// Spooky Tub -> Waters of Styx (Sleaze + Cold)
// Hot Tub    -> Waters of Acheron (Cold + Spooky)
string[string] TUB_GRANTS;
TUB_GRANTS["sleaze"] = "stench,hot";
TUB_GRANTS["stench"] = "hot,spooky";
TUB_GRANTS["cold"]   = "stench,sleaze";
TUB_GRANTS["spooky"] = "sleaze,cold";
TUB_GRANTS["hot"]    = "cold,spooky";
// River each tub type soaks into + what the resulting Waters effect grants:
// the tub's OWN element name is NOT what it grants (the Spooky Tub's Styx
// waters grant sleaze+cold; the Cold Tub's Lethe waters grant stench+sleaze),
// so plan lines label the river and the grant pair to keep the cross-wiring
// honest at a glance (run 5's cold walk read "A Spooky Tub ... covers 2t"
// and looked like a wrong-type bug until TUB_GRANTS was re-read).
string[string] TUB_RIVER;
TUB_RIVER["sleaze"] = "Cocytus";
TUB_RIVER["stench"] = "Pyriphlegethon";
TUB_RIVER["cold"]   = "Lethe";
TUB_RIVER["spooky"] = "Styx";
TUB_RIVER["hot"]    = "Acheron";

// The five tub types, in buff-carryover chain order (ties in the global value
// queue break toward this order).
string[int] TUB_TYPES;
TUB_TYPES[0] = "sleaze";
TUB_TYPES[1] = "stench";
TUB_TYPES[2] = "cold";
TUB_TYPES[3] = "spooky";
TUB_TYPES[4] = "hot";

// Structural dry-run guarantee: set from main() right after the knob is parsed.
// claim_poi refuses to issue ANY visit while this is true, so even a future edit
// that leaks a claim into the dry-run path cannot spend an adventure - it will
// scream in red instead.
boolean DRY_RUN_MODE = false;

// Mid-run stop state. KoLmafia's own stop affordances do not reach this script's
// loops: it never calls adventure() (it spins on visit_url + run_choice in raw
// for-loops), so a stop request has no KoLmafia-side checkpoint to land on. The
// script therefore polls its own stop channel at every loop iteration that can
// spend an adventure (element loop, soak-probe loop, emergency-probe loop,
// mining loop):
//   set _crimbo26Gems_stop = true
// KoLmafia runs scripts on their own thread (the UI and relay keep updating
// during a run), so the CLI stays usable mid-run and the property can be set
// while a run is in flight. r29556 has NO file I/O functions - file_exists and
// delete_file are undefined there, same class of gotcha as the one-arg group() -
// so there is no flag-file channel; the property is the channel. It is cleared
// at the start of every run, so a stop request meant for a previous run cannot
// abort a fresh one.
boolean STOP_REQUESTED = false;
string STOP_FLAG_PROP = "_crimbo26Gems_stop";

// TUB_PROBE_CAP (a fixed budget of 25 probes per soak slot / emergency
// refresh) was REMOVED on 2026-12-25. Its premise - "on normal maps the
// granting pool is small, so this effectively means try every tub" - only
// held because the feed scan was simultaneously capped at 60 batches; with
// the scan uncapped the retry pool can reach hundreds of tubs, and a fixed
// probe budget silently gives up on fresh tubs standing behind a wall of
// already-claimed ones (probing a claimed tub is a zero-adventure page
// fetch). The pool itself - every tub granting the element, farthest-first -
// is now the bound, and both probe loops poll the stop channel every
// iteration.

// Actual-yield telemetry: per-element sums of the TRUE gem counts landed by the
// mining loop (item_amount delta across each claim), so the run reports what the
// map actually paid instead of only the estReqRes*2 projection.
int[string] RUN_ACTUAL_GEMS;
int[string] RUN_ACTUAL_COUNT;

// [ResGap] telemetry (ADR 28): resistance-binding gates/skips and the share
// whose est gap is <= +3 - the exact band Astral Shell (+1 all) and Elemental
// Saucesphere (+2 all) cover at zero adventure cost. Fresh per invocation
// like RUN_ACTUAL_GEMS. The 2026-12-25 fifth run's data (272 binding events,
// 95 inside the +3 band ~= 7444 est gems) proved the MP share worth casting,
// so ADR 34 implemented the ADR 29 knob: crimbo26Gems_resBuff (default ON).
int RUN_RES_GATE_TOTAL = 0;
int RUN_RES_GATE_WITHIN3 = 0;
int RUN_RES_GATE_GEMS_WITHIN3 = 0;
int RUN_SWEEP_SKIP_TOTAL = 0;
int RUN_SWEEP_SKIP_GEMS = 0;
int RUN_SWEEP_SKIP_WITHIN3 = 0;
int RUN_SWEEP_SKIP_GEMS_WITHIN3 = 0;

// [ResBuff] state (ADR 34): the +3 MP-only resistance band the leftover sweep
// keeps up. RES_BUFF_ENABLED is assigned from the preference in the main flow;
// the two OFF flags are graceful-disable latches (skill absent / MP short /
// cast did not take) so a missing prerequisite is noted ONCE instead of
// retried on every candidate. RUN_* counters feed the [ResBuff] summary line.
boolean RES_BUFF_ENABLED = true;
boolean RES_BUFF_ASTRAL_OFF = false;
boolean RES_BUFF_SAUCE_OFF = false;
int RUN_RESBUFF_CASTS = 0;
int RUN_RESBUFF_MP = 0;
int RUN_RESBUFF_MINES = 0;

// [Tub Spent] evidence (ADR 30): claim_poi's spent branch records WHICH refusal
// phrase matched plus a raw snippet of the page around it. The [Tub Spent]
// lines append it, so an already-claimed verdict is auditable instead of
// trusted - the 2026-12-25 run found every granting tub spent on a fresh
// ledger day and the log alone could not prove the page text.
string LAST_SPENT_EVIDENCE = "";

// ADR 36: the TRUE requirement that claim_poi's gate branch parsed from the
// page's "(requires N ...)" text. The walk's gate recovery uses it instead
// of the est-req heuristic: 2026-12-26's eight sleaze gates all had est
// 36-37 (true-req scatter +14..+15) but true req 51, so an est-based
// needRes (37-38) judged live 50 as "already enough" and the emergency tub
// probe broke out without probing a single candidate.
int LAST_GATE_REQ = 0;

// Ledger size at scan time (ADR 30): lets the [Tub Anomaly] line tell tubs
// already soaked earlier today by this script (normal) apart from every tub
// spent on a fresh ledger (anomalous - tub state may not reset at rollover).
int LEDGER_AT_SCAN = -1;

// Feed's "spentshared" tile list (parsed in scan_labyrinth). GLOBAL so the
// mining loop can cross-check spent-pile hits against it: the 2026-12-25
// run burned ~40 zero-adventure fetches per element on piles "already done
// for today". The scan-time cross-check tested OUR ledger locations (0/116
// matched) - the wrong population if spentshared tracks OTHER players'
// spends; the mining-loop telemetry answers that directly.
boolean[int] sharedSpentTiles;

// Per-element count of eligible piles REFUSED by the value floor
// (_crimbo26Gems_minGemsPerTurn), printed as the [Marginal] line so the
// floor's trade-off is visible every run instead of buried in a default.
int[string] ELEM_BELOW_FLOOR;

// Per-element BELOW-FLOOR piles (estReqRes <= plan cap, payout < floor),
// collected by get_sorted_eligible_piles alongside ELEM_BELOW_FLOOR. The
// element loop never mines them - the floor governs the plan - but they are
// the only supply left when adventures remain after every element ran (the
// 2026-12-23 third run stranded 82 adventures exactly this way: cold had 0
// above-floor piles, all 53 of its remaining piles paid below the floor).
// The leftover sweep after the element loop walks them (ADR 25).
LabyNode[string, int] ELEM_SCRAP;
int[string] ELEM_SCRAP_COUNT;

boolean stopRequested() {
    return get_property(STOP_FLAG_PROP) == "true";
}

// Flip STOP_REQUESTED once and print a single orange line naming the channel and
// the ledger guarantee (every mined/spent/soaked location is already recorded, so
// a re-run resumes exactly where the stop landed).
void checkStop(string where) {
    if (STOP_REQUESTED) return;
    if (stopRequested()) {
        STOP_REQUESTED = true;
        print("[Stop] Stop requested at " + where + " (property _crimbo26Gems_stop = 'true', set from the KoLmafia CLI while this run is in flight). Halting between adventures; the visit ledger keeps every mined/spent/soaked location, so a re-run resumes exactly here.", "orange");
    }
}

// The character pane is the SECOND source for "is a Waters buff up right now".
// The 2026-12-23 live run proved have_effect()/numeric_modifier($effect[...])
// can read 0 for a buff the pane and KoLmafia's own modifier machinery clearly
// show: spooky read "Live 51" (gear 30 + active +21) at element start, the
// window sim read "uptime now: 0", the plan scheduled 99 spooky turns, the
// buff expired mid-mining (~30 adventures in), live res fell to 30 and every
// pile above 30 gated. Effect turns tick per adventure and cannot change
// mid-plan, so a blind read at plan time is a blind read at window time.
// charpane.php is a free visit (no adventure) and its effect list is what the
// player sees, so it backs up the have_effect read wherever they disagree.
int[string] PANE_WATERS_TURNS;
boolean PANE_WATERS_LOADED = false;

void load_pane_waters() {
    if (PANE_WATERS_LOADED) return;
    PANE_WATERS_LOADED = true;
    string pane = visit_url("charpane.php", false);
    matcher m = create_matcher("Waters of (\\w+) \\((\\d+)\\)", pane);
    while (find(m)) {
        PANE_WATERS_TURNS[to_lower_case(group(m, 1))] = to_int(group(m, 2));
    }
}

int pane_waters_turns(string riverLower) {
    load_pane_waters();
    if (PANE_WATERS_TURNS contains riverLower) return PANE_WATERS_TURNS[riverLower];
    return 0;
}

// One-line health check for the five Waters effects, printed at run start:
// have_effect turns / potential res-mod sum / charpane turns, per effect. When
// the three disagree, this line names which source is blind instead of the
// next run discovering it through gated piles. The MIDDLE column is the
// POTENTIAL sum: numeric_modifier(effect, mod) reports the value the effect
// WOULD grant even while inactive (2026-12-23 fourth run: Cocytus read
// 0t/12/0t with no buff up; Pyriphlegethon read 81t/42/81t active, 42 = the
// true hot+21/spooky+21 grant), so it is a calibration column, not an
// uptime column - have_effect and charpane are the uptime authorities.
// 2026-12-23 fifth load (0 adventures): Cocytus read 0t/48/0t where the
// fourth run read 0t/12/0t, so the middle column is NOT a fixed constant
// across runs (cause unidentified; 48 fits the other rivers' 42/42/44
// family). Pyriphlegethon still read its true 42 while inactive, and
// have_effect/charpane agreed on all five (Lethe 13t, Acheron 15t active)
// - which is exactly why the middle column stays calibration-only.
void print_waters_health() {
    string[int] effNames;
    effNames[0] = "Waters of Cocytus";
    effNames[1] = "Waters of Pyriphlegethon";
    effNames[2] = "Waters of Lethe";
    effNames[3] = "Waters of Styx";
    effNames[4] = "Waters of Acheron";
    effect[int] effs;
    effs[0] = $effect[Waters of Cocytus];
    effs[1] = $effect[Waters of Pyriphlegethon];
    effs[2] = $effect[Waters of Lethe];
    effs[3] = $effect[Waters of Styx];
    effs[4] = $effect[Waters of Acheron];
    string[int] resMods;
    resMods[0] = "Stench Resistance";
    resMods[1] = "Hot Resistance";
    resMods[2] = "Cold Resistance";
    resMods[3] = "Spooky Resistance";
    resMods[4] = "Sleaze Resistance";
    string line = "[Waters health] have_effect t / potential res-mod sum / charpane t: ";
    for (int w = 0; w < 5; w++) {
        int turns = have_effect(effs[w]);
        int modSum = 0;
        for (int r = 0; r < 5; r++) modSum += to_int(numeric_modifier(effs[w], resMods[r]));
        int paneTurns = pane_waters_turns(to_lower_case(substring(effNames[w], 10)));
        line += substring(effNames[w], 10) + "=" + turns + "t/" + modSum + "/" + paneTurns + "t  ";
    }
    print(line, "blue");
}

// ============================================================================
// Daily visit ledger
//
// Persisted in "_crimbo26GemsLedger". Underscore-prefixed properties are
// KoLmafia dailies (Preferences.isDaily: name.startsWith("_")) and are deleted
// at rollover (Preferences.resetDailies), so this is a per-day log with no
// date key needed. Entry format:  ;x,y:status;
//   mined        pile successfully claimed today
//   spent        pile already claimed / tub already used today
//   soaked       tub successfully soaked today
//   gated:<req>  visit refused for insufficient resistance; <req> is the TRUE
//                requirement parsed from the page (empty if unparsable)
// mined/spent/soaked => the location is excluded from planning for the rest
// of the day. gated => the location stays in planning, but its true recorded
// requirement replaces the distance heuristic for estReqRes.
// ============================================================================
string LEDGER_PROP = "_crimbo26GemsLedger";

// Daily gem accumulator (ADR 35): per-element totals of THIS script's runs
// since the last rollover, format "elem=gems,elem=gems" (e.g.
// "sleaze=3026,spooky=5522"). Same underscore-daily convention as the ledger
// (KoLmafia Preferences.isDaily -> cleared by resetDailies at rollover), so
// "today" means "since the last daily reset" and multi-run days accumulate.
// Written ONCE at the end of every non-dry run (merged with the previous
// value) and quieted via logPreferenceChangeFilter. Manual reset if ever
// needed: set _crimbo26GemsDayGems = ''
string DAYGEMS_PROP = "_crimbo26GemsDayGems";

boolean ledgerExcluded(int x, int y) {
    string led = get_property(LEDGER_PROP);
    string probe = ";" + x + "," + y + ":";
    if (contains_text(led, probe + "mined;")) return true;
    if (contains_text(led, probe + "spent;")) return true;
    if (contains_text(led, probe + "soaked;")) return true;
    return false;
}

string ledgerGateReq(int x, int y) {
    string led = get_property(LEDGER_PROP);
    string probe = ";" + x + "," + y + ":gated:";
    if (!contains_text(led, probe)) return "";
    int pos = index_of(led, probe);
    int start = pos + length(probe);
    int end = index_of(led, ";", start);
    if (end < 0) end = length(led);
    return substring(led, start, end);
}

void ledgerRecord(int x, int y, string status, string extra) {
    string led = get_property(LEDGER_PROP);
    string entry = ";" + x + "," + y + ":" + status;
    if (extra != "") entry += ":" + extra;
    entry += ";";
    if (contains_text(led, entry)) return; // identical outcome already logged today
    set_property(LEDGER_PROP, led + entry);
}

int ledgerCount() {
    string led = get_property(LEDGER_PROP);
    int semis = 0;
    matcher m = create_matcher(";", led);
    while (find(m)) semis += 1;
    return semis / 2;
}

int abs_val(int n) {
    return (n < 0) ? -n : n;
}

string trim_str(string s) {
    matcher m = create_matcher("^\\s+|\\s+$", s);
    return replace_all(m, "");
}

string cap_first(string s) {
    if (length(s) == 0) return s;
    return to_upper_case(substring(s, 0, 1)) + substring(s, 1);
}

int estimate_required_res(int dist) {
    int est = 4 + (dist / 24);
    if (est > 51) return 51;
    if (est < 4) return 4;
    return est;
}

// Measured payout law, REFIT 2026-12-27 from ~90 field anchors (ADR 21/22's
// 43 cold-pile anchors + runs 2-6 + the user's two manual reviews) after the
// triple-anchored band under-prediction (M 555-603 paid 52/56/72/72 while the
// old linear +1/7 curve estimated 43-48, refusing piles the user had proven
// pay above the floor). Piecewise-monotone fit to observed band means:
// flat 18 below Manhattan 380 (near-origin piles pay 16-20); +19/100 per dist
// up to 50 at 550; +32/100 per dist up to 98 at 700 (mid band pays mostly
// 102, mean 98 at M 637-734); flat 98 beyond (M 790-890 mean 100; the
// post-900 mean falls to ~84 but the curve refuses to price that decline -
// a declining tail would break the monotonic-distance ordering the sweep's
// dist-descending walk relies on, so the far tier stays a known +~14
// projection optimism). The old +1/7 linear curve is superseded; its cap 120
// was never approached (max observed actual: 102). External check 2026-12-27:
// feygon's endless-hell-labyrinth-in-color relay sorts by SQUARED-EUCLIDEAN
// distance as a value PROXY and its "gem words" bookmarklet is a per-element
// title-detection vocabulary - no source publishes a per-pile value, so the
// mean-curve + floor margin bet remains the honest model. Used for VALUE
// only; estReqRes stays the resistance-requirement heuristic.
// ELEMENT OFFSETS (ADR 39, REFIT after run 8 falsified the original hot fit):
// the first fit used run 7's in-band anchors, but its hot sample (n=7, all the
// (54x,1x)-(55x,4x) cluster, 72-74) was ONE cluster - run 8's hot walk (n=40,
// M 518-548, mean 49.6, range 40-72) plus run 7's full hot set (n=59, mean
// 60.7) pool to an offset of ~+3, not +15 (run 8 projected hot ~2538 vs 2028
// actual at +15; ~1600 for the 31 piles admitted at +3 vs 1590 actual).
// Pooled means: hot +3, sleaze -14 (run 7 band + run 8 mid/far 58/94 both
// validate), cold +3, spooky +2 (run 8 spooky was B-cluster-heavy, 6 of 9
// paid 88-90; run 7's n=69 mean 59 is the better estimate), stench 0 (run 7
// mean 49.7 would make -7 mean-honest, but the band is exhausted this run and
// it is one-run data - data-gated, NOT applied). Within-element cluster
// variance (hot 40 vs 72, spooky 40 vs 102 at identical M and identical
// Euclidean/Chebyshev) is per-pile/per-spawn-group randomness the user
// suspected: no position-derived metric separates it, so it stays unpriced
// and disclosed, not chased.
// RUN 9 (2026-12-30, ADR 40) re-verified all five offsets across 371 field
// anchors and changed NONE: hot +3 holds in the 3-run pool (+3.25: run 9's
// M 533-600 sample, n=6 mean 50.3, matches run 8's 49.6); sleaze -14 sits
// within ~2 of the pooled mean in BOTH bands (M <= 800 resid -11.8 n=17,
// M > 800 resid +2.1 n=28); the stench -7 candidate DIED on cluster swing -
// run 9's respawn of M 549-599 was ONE rich cluster (16 of 18 piles paid the
// 102 cap) flipping the pooled band resid from -8 (run 7) to +42, so stench
// stays 0 with a disclosed uncertainty band, never a single-run fit.
// Structural findings, same run: every observed payout is EVEN (371/371,
// range 40-102) - granularity 2 - and the observed cap is 102, so the
// curve's flat 98 is a mean, not a ceiling; rich clusters (>= 94) pay the
// cap at every element from M 546 up. The post-900 decline is now measured
// at scale (resid -9 to -13 across hot/cold/spooky/stench, n=82; sleaze's
// own -14 prices its decline) but stays UNPRICED - ADR 38's monotonicity
// constraint on a declining tail stands (ADR 40).
int[string] ELEM_PAYOUT_OFFSET;
ELEM_PAYOUT_OFFSET["hot"] = 3;
ELEM_PAYOUT_OFFSET["cold"] = 3;
ELEM_PAYOUT_OFFSET["spooky"] = 2;
ELEM_PAYOUT_OFFSET["stench"] = 0;
ELEM_PAYOUT_OFFSET["sleaze"] = -14;

int estimate_payout_gems(int dist, string elem) {
    int g = 18;
    if (dist > 380) {
        g = 18 + (((dist - 380) * 19) / 100);
        if (dist > 550) {
            g = 50 + (((dist - 550) * 32) / 100);
            if (dist > 700) g = 98;
        }
    }
    if (ELEM_PAYOUT_OFFSET contains elem) g += ELEM_PAYOUT_OFFSET[elem];
    return g;
}

// Waters res bonus law, recalibrated from in-game observations (2026-12-23):
//   dist 49-64 -> +6  (three origin-adjacent tubs soaked by the old
//                      nearest-first build: Lethe/Cocytus/Styx all +6)
//   dist 1161  -> +21 (Xerothermic Heatstroke Ziggurat at (568,-593):
//                      Waters of Acheron gave +21 spooky / +21 cold)
// Two-point linear fit: ~15 res gained per 1112 dist (~1 per 74), anchored at
// +6 near the origin. Every landed soak logs its true per-element delta
// ([Tub OK] line), so later runs can refine this law with real anchors
// instead of a guess.
int estimate_tub_bonus(int dist) {
    int bonus = 6 + ((dist - 49) / 74);
    if (bonus < 6) bonus = 6;
    if (bonus > 25) bonus = 25;
    return bonus;
}

string detect_element(string lowerText) {
    if (contains_text(lowerText, "hot")) return "hot";
    if (contains_text(lowerText, "cold")) return "cold";
    if (contains_text(lowerText, "spooky")) return "spooky";
    if (contains_text(lowerText, "stench")) return "stench";
    if (contains_text(lowerText, "sleaze")) return "sleaze";
    return "";
}

int active_turns_for_tub_type(string tubElem) {
    int turns = 0;
    string river = "";
    if (tubElem == "sleaze") { turns = have_effect($effect[Waters of Cocytus]); river = "cocytus"; }
    else if (tubElem == "stench") { turns = have_effect($effect[Waters of Pyriphlegethon]); river = "pyriphlegethon"; }
    else if (tubElem == "cold") { turns = have_effect($effect[Waters of Lethe]); river = "lethe"; }
    else if (tubElem == "spooky") { turns = have_effect($effect[Waters of Styx]); river = "styx"; }
    else if (tubElem == "hot") { turns = have_effect($effect[Waters of Acheron]); river = "acheron"; }
    // have_effect read 0 for an active buff in the 2026-12-23 live run; the
    // charpane is the tiebreaker whenever the two disagree.
    if (turns == 0 && river != "") turns = pane_waters_turns(river);
    return turns;
}

// Compute TRUE unbuffed gear+passive elemental resistance LEVELS (EXCLUDING temporary Crimbo tub buffs!)
int get_unbuffed_gear_resistance(string elem) {
    string modName = cap_first(elem) + " Resistance";
    int curModRes = to_int(numeric_modifier(modName));

    int activeTubMod = 0;
    if (have_effect($effect[Waters of Cocytus]) > 0)        activeTubMod += to_int(numeric_modifier($effect[Waters of Cocytus], modName));
    if (have_effect($effect[Waters of Pyriphlegethon]) > 0) activeTubMod += to_int(numeric_modifier($effect[Waters of Pyriphlegethon], modName));
    if (have_effect($effect[Waters of Lethe]) > 0)          activeTubMod += to_int(numeric_modifier($effect[Waters of Lethe], modName));
    if (have_effect($effect[Waters of Styx]) > 0)           activeTubMod += to_int(numeric_modifier($effect[Waters of Styx], modName));
    if (have_effect($effect[Waters of Acheron]) > 0)        activeTubMod += to_int(numeric_modifier($effect[Waters of Acheron], modName));

    maximize(MAX_STRINGS[elem], true);
    int specModRes = to_int(numeric_modifier("Generated:_spec", modName));
    if (specModRes == 0) specModRes = curModRes;

    int unbuffedLevels = specModRes - activeTubMod;
    if (unbuffedLevels < 0) unbuffedLevels = 0;
    return unbuffedLevels;
}

int get_live_resistance_levels(string elem) {
    return to_int(numeric_modifier(cap_first(elem) + " Resistance"));
}

// Simulated per-element build resistance INCLUDING active waters effects:
// what the element will actually mine with once its build is equipped. A
// raw get_live_resistance_levels read is only valid AFTER the element's
// maximize has equipped its build; at plan time the character wears
// whatever gear the previous run's last element left behind (observed
// 2026-12-25: "Live Sleaze Resistance: 23" vs 33 actual, and cold/spooky
// misread as non-zero-risk under leftover hot gear). Same simulate-maximize
// pattern as get_unbuffed_gear_resistance (equip flag off + Generated:_spec
// read), minus the waters subtraction - the waters contribution IS the point.
int get_planned_build_resistance(string elem) {
    string modName = cap_first(elem) + " Resistance";
    maximize(MAX_STRINGS[elem], true);
    int buildRes = to_int(numeric_modifier("Generated:_spec", modName));
    if (buildRes == 0) buildRes = to_int(numeric_modifier(modName));
    return buildRes;
}

// The ADR 29 knob, implemented by ADR 34: keep the +3 MP-only resistance
// band up during the leftover sweep. Astral Shell (Turtle Tamer level 12,
// 10 MP, skill #2012, effect "Astral Shell": +1 to ALL elements, duration =
// the totem, 5-30 turns) and Elemental Saucesphere (Sauceror level 4,
// 10 MP, skill #4007, effect "Elemental Saucesphere": +2 to ALL elements,
// duration = the best saucepan IN INVENTORY, 5-20 turns; closet/Hagnk's
// pans do NOT count). Wiki-verified 2026-12-25; the enum literals match
// the battle-proven $skill/$effect names in UnderTheSeaGlobals.ash on this
// machine, and use_skill($skill[...]) is the UnderTheSea.ash cast shape.
//
// Per-buff maintenance (ADR 29 constraint 1): the two durations differ
// (11 vs 20 turns on the user's angelbone totem / frying brainpan), so
// each buff is checked and recast independently via have_effect - a
// uniform recast cycle would be wrong. Durations tick per ADVENTURE and
// the sweep spends adventures, so mid-block lapses are expected.
//
// Graceful degradation, in order: have_skill guard (the character may not
// have either skill - one-time note, band stays closed); MP guard (10
// each, wiki-verified); post-cast verification via the Cold Resistance
// numeric delta (+1 / +2 - both buffs are all-element, so
// numeric_modifier sees them: ADR 29 constraint 4) with have_effect as
// corroboration (the 2026-12-23 run once read have_effect 0 for an active
// Waters buff - see active_turns_for_tub_type - so neither reader is
// trusted alone). A cast that does not take (no totem / no saucepan in
// inventory: the skill greys out and the server answers "You can't use
// that skill.") disables THAT buff for the rest of the run with a one-time
// note instead of retrying on every candidate. Deliberately NO
// item_amount pre-check on pans/totems: the exact inventory item names
// are unverified, and post-cast delta verification covers every
// missing-prerequisite case uniformly.
//
// Scope: ADR 36 extended it from sweep-only to the element walk's GATE path.
// The 2026-12-26 run's eight sleaze gates were ALL +1 true-req gaps (live 50
// vs true 51) while the est-based telemetry scored them "reachable" (est
// 36-38) and the sweep-only scope never fired on the walk. ADR 34's
// condition ("extend to the gate path if a future run's RUN_RES_GATE_WITHIN3
// shows element gates inside the +3") is now met: the gate path casts on
// demand, the sweep keeps its lapse-upkeep role.
void ensureResBuffs() {
    if (!RES_BUFF_ENABLED) return;
    // --- Astral Shell: +1 to all elements, 10 MP ---
    if (!RES_BUFF_ASTRAL_OFF && have_effect($effect[Astral Shell]) <= 0) {
        if (!have_skill($skill[Astral Shell])) {
            RES_BUFF_ASTRAL_OFF = true;
            print("  [ResBuff] Astral Shell: this character does not have the skill (Turtle Tamer level 12?) - the +1 band stays closed.", "orange");
        } else if (my_mp() < 10) {
            RES_BUFF_ASTRAL_OFF = true;
            print("  [ResBuff] Astral Shell: MP short (needs 10, has " + my_mp() + ") - the +1 band stays closed.", "orange");
        } else {
            int resBefore = get_live_resistance_levels("cold");
            int mpBefore = my_mp();
            use_skill($skill[Astral Shell]);
            RUN_RESBUFF_CASTS += 1;
            int delta = get_live_resistance_levels("cold") - resBefore;
            int turnsLeft = have_effect($effect[Astral Shell]);
            if (delta >= 1 || turnsLeft > 0) {
                RUN_RESBUFF_MP += (mpBefore - my_mp());
                print("  [ResBuff] cast Astral Shell (+1 all resistance" + (turnsLeft > 0 ? (", " + turnsLeft + "t on the clock") : "") + ", " + (mpBefore - my_mp()) + " MP)");
            } else {
                RES_BUFF_ASTRAL_OFF = true;
                print("  [ResBuff] Astral Shell cast did not take (no totem in inventory/equipped? effect unreadable by have_effect?) - the +1 band is disabled for this run.", "orange");
            }
        }
    }
    // --- Elemental Saucesphere: +2 to all elements, 10 MP ---
    if (!RES_BUFF_SAUCE_OFF && have_effect($effect[Elemental Saucesphere]) <= 0) {
        if (!have_skill($skill[Elemental Saucesphere])) {
            RES_BUFF_SAUCE_OFF = true;
            print("  [ResBuff] Elemental Saucesphere: this character does not have the skill (Sauceror level 4?) - the +2 band stays closed.", "orange");
        } else if (my_mp() < 10) {
            RES_BUFF_SAUCE_OFF = true;
            print("  [ResBuff] Elemental Saucesphere: MP short (needs 10, has " + my_mp() + ") - the +2 band stays closed.", "orange");
        } else {
            int resBefore = get_live_resistance_levels("cold");
            int mpBefore = my_mp();
            use_skill($skill[Elemental Saucesphere]);
            RUN_RESBUFF_CASTS += 1;
            int delta = get_live_resistance_levels("cold") - resBefore;
            int turnsLeft = have_effect($effect[Elemental Saucesphere]);
            if (delta >= 2 || turnsLeft > 0) {
                RUN_RESBUFF_MP += (mpBefore - my_mp());
                print("  [ResBuff] cast Elemental Saucesphere (+2 all resistance" + (turnsLeft > 0 ? (", " + turnsLeft + "t on the clock") : "") + ", " + (mpBefore - my_mp()) + " MP)");
            } else {
                RES_BUFF_SAUCE_OFF = true;
                print("  [ResBuff] Elemental Saucesphere cast did not take (no saucepan in inventory? effect unreadable by have_effect?) - the +2 band is disabled for this run.", "orange");
            }
        }
    }
}

LabyNode[int] scan_labyrinth(boolean debugMode) {
    LabyNode[int] nodes;
    int nodeCount = 0;
    int ledgerSkipped = 0;

    string page = visit_url("crimbo26.php", false);
    if (!contains_text(page, "loadLive") && !contains_text(page, "Endless Hell Labyrinth")) {
        string altPage = visit_url("place.php?whichplace=crimbo26_hell", false);
        if (contains_text(altPage, "loadLive") || contains_text(altPage, "Endless Hell Labyrinth")) {
            page = altPage;
        }
    }

    int N = 1333;
    int C = 666;
    matcher gridM = create_matcher("var N = ([0-9]+), C = ([0-9]+)", page);
    if (find(gridM) && group_count(gridM) >= 2) {
        N = to_int(group(gridM, 1));
        C = to_int(group(gridM, 2));
    }

    string[int] protoKind;
    string[int] protoName;
    int protosPos = index_of(page, "\"protos\"");
    if (protosPos >= 0) {
        int endLimit = protosPos + 4000;
        if (endLimit > length(page)) endLimit = length(page);
        string protosChunk = substring(page, protosPos, endLimit);
        matcher pM = create_matcher("\"([0-9]+)\":[ ]*\\{\"n\":\"([^\"]*)\",\"i\":\"[^\"]*\",\"k\":\"([^\"]+)\"", protosChunk);
        while (find(pM) && group_count(pM) >= 3) {
            int pid = to_int(group(pM, 1));
            protoName[pid] = group(pM, 2);
            protoKind[pid] = group(pM, 3);
        }
    }

    boolean[int] spentTiles;
    boolean[int] hiddenTiles;
    string[int] rawRooms;
    int rawRoomCount = 0;

    int cursor = 0;
    int pagesFetched = 0;
    boolean hasMore = true;

    while (hasMore) {
        string updJson = visit_url("crimbo26.php?action=updates&since=" + cursor, false);
        pagesFetched += 1;

        matcher updProtoM = create_matcher("\"([0-9]+)\":[ ]*\\{\"n\":\"([^\"]*)\",\"i\":\"[^\"]*\",\"k\":\"([^\"]+)\"", updJson);
        while (find(updProtoM) && group_count(updProtoM) >= 3) {
            int pid = to_int(group(updProtoM, 1));
            protoName[pid] = group(updProtoM, 2);
            protoKind[pid] = group(updProtoM, 3);
        }

        int spentKeyPos = index_of(updJson, "\"spent\":");
        if (spentKeyPos >= 0) {
            int sStart = index_of(updJson, "[", spentKeyPos);
            int sEnd = index_of(updJson, "]", sStart);
            if (sStart >= 0 && sEnd > sStart) {
                string spentStr = substring(updJson, sStart + 1, sEnd);
                string[int] spentList = split_string(spentStr, ",");
                foreach i, sp in spentList {
                    string cleanSp = trim_str(sp);
                    if (is_integer(cleanSp)) spentTiles[to_int(cleanSp)] = true;
                }
            }
        }

        // The updates feed has no "spent" key - observed keys are:
        // i k more n protos rooms seq spentshared towers. Parse "spentshared"
        // the same way and cross-check it against the visit ledger below.
        // NOT used as a scan filter yet: "shared" may have a specific meaning
        // (some rooms carry a non-zero field-6 group id), so we verify first.
        int sharedKeyPos = index_of(updJson, "\"spentshared\":");
        if (sharedKeyPos >= 0) {
            int shStart = index_of(updJson, "[", sharedKeyPos);
            int shEnd = index_of(updJson, "]", shStart);
            if (debugMode && pagesFetched == 1) {
                int shDumpEnd = sharedKeyPos + 220;
                if (shDumpEnd > length(updJson)) shDumpEnd = length(updJson);
                print("[DEBUG] spentshared raw (first 220 chars): " + substring(updJson, sharedKeyPos, shDumpEnd));
            }
            if (shStart >= 0 && shEnd > shStart && shStart <= sharedKeyPos + 16) {
                string shStr = substring(updJson, shStart + 1, shEnd);
                int shCount = 0;
                string[int] shList = split_string(shStr, ",");
                foreach i, sh in shList {
                    string cleanSh = trim_str(sh);
                    if (is_integer(cleanSh)) {
                        sharedSpentTiles[to_int(cleanSh)] = true;
                        shCount += 1;
                    }
                }
                if (debugMode && pagesFetched == 1) print("[DEBUG] spentshared parsed entries (batch 1): " + shCount);
            }
        }

        int hidKeyPos = index_of(updJson, "\"acchidden\":");
        if (hidKeyPos >= 0) {
            int hStart = index_of(updJson, "[", hidKeyPos);
            int hEnd = index_of(updJson, "]", hStart);
            if (hStart >= 0 && hEnd > hStart) {
                string hidStr = substring(updJson, hStart + 1, hEnd);
                string[int] hidList = split_string(hidStr, ",");
                foreach i, hd in hidList {
                    string cleanHd = trim_str(hd);
                    if (is_integer(cleanHd)) hiddenTiles[to_int(cleanHd)] = true;
                }
            }
        }

        if (debugMode && pagesFetched == 1) {
            matcher keyM = create_matcher("\"([A-Za-z_]+)\":", updJson);
            string[string] seenKeys;
            while (find(keyM)) {
                seenKeys[group(keyM, 1)] = group(keyM, 1);
            }
            string keyList = "";
            foreach k, v in seenKeys {
                keyList = keyList + k + " ";
            }
            print("[DEBUG] Update batch 1 JSON keys: " + keyList);
            int twPos = index_of(updJson, "\"towers\":");
            if (twPos >= 0) {
                int twDumpEnd = twPos + 160;
                if (twDumpEnd > length(updJson)) twDumpEnd = length(updJson);
                print("[DEBUG] towers raw (first 160 chars): " + substring(updJson, twPos, twDumpEnd));
            }
        }

        int roomsKeyPos = index_of(updJson, "\"rooms\":");
        if (roomsKeyPos >= 0) {
            matcher rTupleM = create_matcher("\\[([0-9]+),([0-9]+),([0-9]+),([0-9]+),\"([^\"]*)\"", substring(updJson, roomsKeyPos));
            while (find(rTupleM) && group_count(rTupleM) >= 5) {
                int pid = to_int(group(rTupleM, 4));
                if (pid > 0) {
                    rawRooms[rawRoomCount] = group(rTupleM, 1) + "|" + pid + "|" + group(rTupleM, 5);
                    rawRoomCount += 1;
                }
            }

            if (debugMode) {
                int dumpEnd = roomsKeyPos + 600;
                if (dumpEnd > length(updJson)) dumpEnd = length(updJson);
                print("[DEBUG] Raw rooms chunk (first 600 chars): " + substring(updJson, roomsKeyPos, dumpEnd));
            }
        }

        hasMore = contains_text(updJson, "\"more\":true");
        int nextSeq = cursor;
        matcher seqM = create_matcher("\"seq\":[ ]*([0-9]+)", updJson);
        if (find(seqM) && group_count(seqM) >= 1) {
            nextSeq = to_int(group(seqM, 1));
        }
        if (nextSeq <= cursor) {
            hasMore = false;
        } else {
            cursor = nextSeq;
        }

        // The scan is uncapped - the feed is the only discovery source - so a
        // pathologically large log would otherwise be an unabortable HTTP
        // marathon. Poll the stop channel every 10 batches, like every other
        // loop in the script; a stopped scan proceeds with what it collected
        // and says so in the log.
        if (pagesFetched % 10 == 0) {
            checkStop("feed scan (batch " + pagesFetched + ")");
            if (STOP_REQUESTED) {
                print("[Scan] Stop requested during feed scan at batch " + pagesFetched + " - planning from " + rawRoomCount + " POI tuple(s) collected so far.", "orange");
                break;
            }
        }
    }

    if (debugMode) {
        print("[DEBUG] Fetched " + pagesFetched + " update batch(es) | Total POI tuples=" + rawRoomCount + " | Feed spent keys: spent=" + count(spentTiles) + " spentshared=" + count(sharedSpentTiles));
    }

    // Tuple-level proto-kind distribution (before dedup/skips): shows whether
    // the feed even CONTAINS tub tuples and under which proto kinds - the
    // first place to look when the kept-tub count is tiny.
    int[string] rawTupleKindCount;
    foreach rti, rentry in rawRooms {
        string[int] rparts = split_string(rentry, "\\|");
        int rpid = to_int(rparts[1]);
        string rkind = (protoKind contains rpid) ? protoKind[rpid] : "(no-proto)";
        rawTupleKindCount[rkind] += 1;
    }

    // Self-verifying cross-check (ALWAYS runs, not just in debug): recompute the
    // tile index of every location the visit ledger recorded as spent/mined/soaked
    // and test membership in the feed's spentshared list. 10+ samples with 70%+
    // hits means spentshared tracks this character's spent tiles for today, so
    // merge it into spentTiles and let the scan skip those POIs at the source
    // instead of walking into them one by one.
    string led = get_property(LEDGER_PROP);
    matcher ledM = create_matcher(";(-?[0-9]+),(-?[0-9]+):(spent|mined|soaked);", led);
    int ledChecked = 0;
    int ledHits = 0;
    while (find(ledM)) {
        int lx = to_int(group(ledM, 1));
        int ly = to_int(group(ledM, 2));
        int lIdx = (ly + C) * N + (lx + C);
        ledChecked += 1;
        if (sharedSpentTiles contains lIdx) ledHits += 1;
    }
    if (debugMode) {
        print("[DEBUG] spentshared cross-check vs ledger (spent/mined/soaked): " + ledHits + "/" + ledChecked + " matched.");
    }
    if (ledChecked >= 10 && ledHits * 10 >= ledChecked * 7) {
        int merged = 0;
        foreach shIdx, shVal in sharedSpentTiles {
            spentTiles[shIdx] = true;
            merged += 1;
        }
        print("[Scan] spentshared VERIFIED (" + ledHits + "/" + ledChecked + " ledger-confirmed locations appear in the feed list) - merged " + merged + " feed-spent tile(s) into the scan filter; already-claimed POIs will be skipped without a visit.");
    } else if (ledChecked >= 10) {
        // Surface a negative verdict too - it is the difference between "the feed
        // knows what is spent" and "the feed does not".
        print("[Scan] spentshared cross-check NOT confirmed (" + (ledChecked - ledHits) + "/" + ledChecked + " ledger-confirmed locations absent from the feed list, " + ledHits + " appear) - the feed list is NOT used as a filter; the visit ledger remains the authority.", "orange");
        if (debugMode) {
            int shMin = -1;
            int shMax = -1;
            foreach shIdx2, shVal2 in sharedSpentTiles {
                if (shMin < 0 || shIdx2 < shMin) shMin = shIdx2;
                if (shIdx2 > shMax) shMax = shIdx2;
            }
            print("[DEBUG] spentshared key range: " + shMin + " .. " + shMax + " (valid tileIdx range is 0 .. " + (N * N - 1) + "); count=" + count(sharedSpentTiles), "orange");
        }
    } else {
        // Ledger too young to verify (fresh day): still say so, so the verdict is
        // never silently missing from the log.
        print("[Scan] spentshared cross-check SKIPPED (only " + ledChecked + " ledger-confirmed location(s) today; 10+ needed to verify) - the feed list is NOT used as a filter; the visit ledger remains the authority.", "orange");
    }

    string[int] latestRoomByTile;
    foreach i, entry in rawRooms {
        string[int] parts = split_string(entry, "\\|");
        if (count(parts) >= 3) {
            int tIdx = to_int(parts[0]);
            latestRoomByTile[tIdx] = entry;
        }
    }

    // Scan breakdown counters: every deduped tile the feed lists is accounted
    // for by exactly one bucket, so a tiny tub pool is never again a mystery
    // (the 2026-12-25 run scanned 4687 nodes but its retry pools held ~2 tubs
    // per element with NO visibility into where the map's other tubs went).
    int skipSpent = 0;
    int skipHidden = 0;
    int skipNoProto = 0;
    int skipKind = 0;
    int skipDetect = 0;
    int detectFailSamples = 0;

    foreach tileIdx, entry in latestRoomByTile {
        if (spentTiles contains tileIdx) { skipSpent += 1; continue; }
        if (hiddenTiles contains tileIdx) { skipHidden += 1; continue; }

        string[int] parts = split_string(entry, "\\|");
        int pid = to_int(parts[1]);
        string title = parts[2];

        if (!(protoKind contains pid)) { skipNoProto += 1; continue; }
        string kind = protoKind[pid];
        if (kind != "trial" && kind != "hottub") { skipKind += 1; continue; }

        if (title == "" && (protoName contains pid)) title = protoName[pid];
        string elem = detect_element(to_lower_case(title));
        // Feed titles are not always POI-style ("A Cold Tub at (x, y)"): when
        // the room title carries no element word, fall back to the proto's own
        // name before giving up on the tub.
        if (elem == "" && (protoName contains pid)) elem = detect_element(to_lower_case(protoName[pid]));
        if (elem == "") {
            skipDetect += 1;
            if (debugMode && kind == "hottub" && detectFailSamples < 5) {
                detectFailSamples += 1;
                print("[DEBUG] hottub tuple failed element detection: pid=" + pid + " tile=" + tileIdx + " title=\"" + title + "\" proto=\"" + ((protoName contains pid) ? protoName[pid] : "?") + "\"", "orange");
            }
            continue;
        }

        int x = (tileIdx % N) - C;
        int y = (tileIdx / N) - C;
        int dist = abs_val(x) + abs_val(y);

        if (ledgerExcluded(x, y)) {
            ledgerSkipped += 1;
            continue;
        }

        LabyNode n;
        n.actionUrl = "crimbo26.php?action=poi&pos=" + x + "," + y + "&page=1";
        n.category = (kind == "trial") ? "pile" : "tub";
        n.element = elem;
        n.tileIdx = tileIdx;
        n.x = x;
        n.y = y;
        n.dist = dist;

        // Prefer the TRUE requirement recorded in today's ledger (parsed from an
        // earlier "(requires N ...)" refusal) over the distance heuristic.
        int trueGate = to_int(ledgerGateReq(x, y));
        if (trueGate > 51) trueGate = 51;
        n.estReqRes = (trueGate > 0) ? trueGate : estimate_required_res(dist);
        n.name = title;

        nodes[nodeCount] = n;
        nodeCount += 1;
    }

    if (ledgerSkipped > 0) {
        print("[Scan] Skipped " + ledgerSkipped + " location(s) already visited today (visit ledger).");
    }

    // Always-visible scan breakdown: where every feed POI went, and what the
    // kept nodes actually are. A tiny tub pool must be explainable from this
    // line alone - feed contents vs detection vs dedup vs daily-state skips.
    string kindDump = "";
    foreach tk, tv in rawTupleKindCount { kindDump += tk + "=" + tv + " "; }
    print("[Scan] Feed tuples by proto kind: " + count(rawRooms) + " tuple(s): " + (kindDump == "" ? "(none)" : kindDump));
    int pileKept = 0;
    int[string] tubTypeKept;
    foreach nbi, nbn in nodes {
        if (nbn.category == "pile") pileKept += 1;
        else tubTypeKept[nbn.element] += 1;
    }
    string tubDump = "";
    foreach tubT, tubV in tubTypeKept { tubDump += tubT + "=" + tubV + " "; }
    print("[Scan] Kept nodes: " + pileKept + " pile(s) + " + (nodeCount - pileKept) + " tub(s) [" + (tubDump == "" ? "(no tubs kept)" : tubDump) + "] | deduped-tile skips: spent=" + skipSpent + " hidden=" + skipHidden + " no-proto=" + skipNoProto + " wrong-kind=" + skipKind + " elem-undetected=" + skipDetect + " ledger=" + ledgerSkipped, (nodeCount - pileKept) < 10 ? "orange" : "blue");
    if (debugMode && (nodeCount - pileKept) < 10) {
        print("[DEBUG] Kept-tub count < 10: compare the feed tuple kind dump above (hottub=N) against this line - if the feed lists few/no hottub tuples, the updates feed does not surface the map's tubs and discovery needs a different source; if it lists many, the skip counters name the filter eating them.", "orange");
    }

    return nodes;
}

LabyNode[int] get_all_tubs_for_element(LabyNode[int] nodes, string targetElem) {
    LabyNode[string] bestByTubType;
    foreach i, n in nodes {
        if (n.category == "tub" && (TUB_GRANTS contains n.element)) {
            if (contains_text(TUB_GRANTS[n.element], targetElem)) {
                if (!(bestByTubType contains n.element) || n.dist > bestByTubType[n.element].dist) {
                    bestByTubType[n.element] = n;
                }
            }
        }
    }

    LabyNode[int] result;
    int idx = 0;
    foreach tType, tNode in bestByTubType {
        result[idx] = tNode;
        idx += 1;
    }
    sort result by -value.dist;
    return result;
}

LabyNode[int] get_sorted_eligible_piles(LabyNode[int] nodes, string elem, int maxRes, int minGemsPerTurn) {
    LabyNode[int] eligible;
    int eligCount = 0;
    // Below-floor piles are collected too (ELEM_SCRAP), not just counted:
    // the leftover sweep needs the actual nodes to walk them when adventures
    // remain after every element ran (ADR 25).
    LabyNode[int] scrap;
    int scrapCount = 0;

    foreach i, n in nodes {
        if (n.category == "pile" && n.element == elem) {
            if (n.estReqRes <= maxRes && (estimate_payout_gems(n.dist, elem) >= minGemsPerTurn)) {
                eligible[eligCount] = n;
                eligCount += 1;
            } else if (n.estReqRes <= maxRes) {
                ELEM_BELOW_FLOOR[elem] += 1;
                scrap[scrapCount] = n;
                scrapCount += 1;
            }
        }
    }

    // Sort by estimated payout DESCENDING (ledger true requirement where
    // known), farther first on ties. Allocation, projection, and execution must
    // all walk the SAME order: allocation picks from the global value queue
    // while execution mines this list front-to-back, so any divergence mines
    // different piles than the plan counted.
    sort eligible by -(value.estReqRes * 10000 + value.dist);
    ELEM_SCRAP[elem] = scrap;
    ELEM_SCRAP_COUNT[elem] = scrapCount;
    return eligible;
}

string[int] optimize_element_order(string[int] rawElems) {
    string[int] preferredOrder;
    preferredOrder[0] = "hot";
    preferredOrder[1] = "stench";
    preferredOrder[2] = "cold";
    preferredOrder[3] = "spooky";
    preferredOrder[4] = "sleaze";

    boolean[string] requested;
    foreach i, e in rawElems {
        requested[e] = true;
    }

    string[int] ordered;
    int idx = 0;
    foreach i, pe in preferredOrder {
        if (requested contains pe) {
            ordered[idx] = pe;
            idx += 1;
        }
    }
    return ordered;
}

int[string] snapshot_gem_inventory() {
    int[string] counts;
    foreach elem, gemIt in GEM_ITEM_MAP {
        if (gemIt != $item[none]) {
            counts[elem] = item_amount(gemIt);
        } else {
            counts[elem] = 0;
        }
    }
    return counts;
}

// Execute a single POI visit (tub or gem pile).
// x, y and category feed the daily visit ledger (see LEDGER_PROP above).
// Returns:
//   1 = succeeded (spent 1 turn & claimed POI) - recorded as mined/soaked
//   0 = button disabled due to insufficient resistance - the TRUE requirement
//       parsed from "(requires N ...)" is recorded as gated:<req>
//   2 = already done for today ("You've already done this" on piles,
//       "You don't want to hop in there again" on tubs) - recorded as spent
//  -1 = other / unknown (deliberately NOT recorded in the ledger)
int claim_poi(string url, string label, boolean debugMode, int x, int y, string category) {
    if (DRY_RUN_MODE) {
        print("  [SAFETY] claim_poi called for " + label + " during a DRY RUN - refusing to visit. A dry run must not spend a single adventure; check for a call site outside the !dryRun guard.", "red");
        return -1;
    }
    int advBefore = my_adventures();

    if (handling_choice()) {
        run_choice(1);
    }

    string resp = visit_url(url, false);

    if (handling_choice()) {
        run_choice(1);
    }

    if (contains_text(resp, "You've already done this") || contains_text(resp, "You don't want to hop in there again")) {
        ledgerRecord(x, y, "spent", "");
        // ADR 30: capture WHICH phrase matched and the raw page around it, so
        // the already-claimed verdict is auditable instead of trusted. The
        // 2026-12-25 run found every granting tub spent on a fresh ledger day
        // and the log alone could not prove the page text behind the match.
        string spentPhrase = "You've already done this";
        if (contains_text(resp, "You don't want to hop in there again")) {
            spentPhrase = "You don't want to hop in there again";
        }
        int phPos = index_of(resp, spentPhrase);
        int snipStart = (phPos > 80) ? phPos - 80 : 0;
        int snipEnd = snipStart + 240;
        if (snipEnd > length(resp)) snipEnd = length(resp);
        LAST_SPENT_EVIDENCE = "matched \"" + spentPhrase + "\" | page: ..." + substring(resp, snipStart, snipEnd) + "...";
        if (debugMode) {
            print("  [Spent] " + label + " at (" + x + ", " + y + ") is already done for today - " + LAST_SPENT_EVIDENCE + " - recorded in the visit ledger, not retrying.", "orange");
        }
        return 2;
    }

    if ((contains_text(resp, "disable") && contains_text(resp, "Pick them Up")) || contains_text(resp, "(requires ")) {
        matcher reqM = create_matcher("\\(requires ([0-9]+ [^)]+)\\)", resp);
        int gateReq = 0;
        string reqTxt = "";
        string reqElem = "";
        if (find(reqM) && group_count(reqM) >= 1) {
            reqTxt = group(reqM, 1);
            string[int] reqParts = split_string(reqTxt, " ");
            if (count(reqParts) > 0 && is_integer(reqParts[0])) gateReq = to_int(reqParts[0]);
            if (count(reqParts) >= 2) reqElem = to_lower_case(reqParts[1]);
        }
        // ADR 36: expose the parsed TRUE req to the caller's gate recovery
        // (0 when the page text carried no parseable number).
        LAST_GATE_REQ = gateReq;
        ledgerRecord(x, y, "gated", (gateReq > 0) ? to_string(gateReq) : "");
        if (debugMode) {
            // ADR 34 visibility: position + a live read of the gating element
            // at gate time, so every gate is auditable as legitimate (live <
            // req) or as a mismatch (live >= req yet the page disabled the
            // button). The 2026-12-25 fifth run printed bare "requires 44
            // cold resistance" gates mid-cold-sweep while the cold maximizer
            // scored 44 - this line settles whether that is the strict-
            // greater game check or a live read lower than assumed.
            string liveNote = "";
            boolean reqElemKnown = (reqElem == "cold" || reqElem == "spooky" || reqElem == "hot" || reqElem == "stench" || reqElem == "sleaze");
            if (gateReq > 0 && reqElemKnown) {
                int liveNow = get_live_resistance_levels(reqElem);
                liveNote = " | live " + reqElem + " resistance: " + liveNow;
                if (liveNow >= gateReq) liveNote += " - MISMATCH: live >= req yet the page disabled the button";
            }
            print("  [InsufficientRes] " + label + " at (" + x + ", " + y + ") requires " + ((reqTxt != "") ? reqTxt : "more resistance") + "." + liveNote, "orange");
            int disPos = index_of(to_lower_case(resp), "pick them up");
            if (disPos >= 0) {
                int ctxStart = (disPos > 150) ? disPos - 150 : 0;
                int ctxEnd = ctxStart + 400;
                if (ctxEnd > length(resp)) ctxEnd = length(resp);
                print("  [DEBUG] Gated button context: " + substring(resp, ctxStart, ctxEnd));
            }
        }
        return 0;
    }

    if (my_adventures() < advBefore) {
        ledgerRecord(x, y, (category == "tub") ? "soaked" : "mined", "");
        return 1;
    }

    int formStart = index_of(to_lower_case(resp), "<form");
    int formEnd = (formStart >= 0) ? index_of(to_lower_case(resp), "</form>", formStart) : -1;

    if (formStart >= 0 && formEnd > formStart) {
        string formHtml = substring(resp, formStart, formEnd + 7);

        string formAction = "crimbo26.php";
        matcher actM = create_matcher("action=[\"']?([^\"' >]+)", formHtml);
        if (find(actM) && group_count(actM) >= 1) {
            formAction = group(actM, 1);
        }

        string postBody = "";
        matcher inpM = create_matcher("<input[^>]+>", formHtml);
        while (find(inpM)) {
            string tag = group(inpM, 0);
            string inpName = "";
            string inpVal = "";
            string inpType = "";

            matcher nM = create_matcher("name=[\"']?([^\"' >]+)", tag);
            if (find(nM) && group_count(nM) >= 1) inpName = group(nM, 1);

            matcher vM = create_matcher("value=[\"']?([^\"' >]*)", tag);
            if (find(vM) && group_count(vM) >= 1) inpVal = group(vM, 1);

            matcher tM = create_matcher("type=[\"']?([^\"' >]+)", tag);
            if (find(tM) && group_count(tM) >= 1) inpType = to_lower_case(group(tM, 1));

            if (inpName != "" && inpType != "submit" && inpType != "button") {
                if (postBody != "") postBody += "&";
                postBody += inpName + "=" + inpVal;
            }
        }

        if (postBody != "") {
            visit_url(formAction + "?" + postBody, true);
            int postStatus = (my_adventures() < advBefore) ? 1 : -1;
            if (postStatus == 1) ledgerRecord(x, y, (category == "tub") ? "soaked" : "mined", "");
            if (postStatus == -1 && debugMode) {
                int formDumpEnd = formEnd + 7;
                if (formDumpEnd > length(resp)) formDumpEnd = length(resp);
                print("  [DEBUG] Form POST for " + label + " did not consume an adventure. Submitted form: " + substring(resp, formStart, formDumpEnd), "orange");
            }
            return postStatus;
        }
    }

    if (debugMode) {
        print("  [DEBUG] " + label + ": visit ended without detectable success (status -1).", "orange");
        int titleStart = index_of(to_lower_case(resp), "<title>");
        if (titleStart >= 0) {
            int titleEnd = index_of(to_lower_case(resp), "</title>", titleStart);
            if (titleEnd > titleStart) {
                print("  [DEBUG] Page title: " + substring(resp, titleStart + 7, titleEnd));
            }
        }
        int kwCtx = index_of(to_lower_case(resp), "tub");
        if (kwCtx < 0) kwCtx = index_of(to_lower_case(resp), "soak");
        if (kwCtx < 0) kwCtx = index_of(to_lower_case(resp), "waters");
        if (kwCtx >= 0) {
            int kwStart = (kwCtx > 200) ? kwCtx - 200 : 0;
            int kwEnd = kwStart + 600;
            if (kwEnd > length(resp)) kwEnd = length(resp);
            print("  [DEBUG] Page context around tub/soak/waters: " + substring(resp, kwStart, kwEnd));
        } else {
            int bodyStart = index_of(to_lower_case(resp), "<body");
            if (bodyStart < 0) bodyStart = 200;
            int bodyEnd = bodyStart + 700;
            if (bodyEnd > length(resp)) bodyEnd = length(resp);
            print("  [DEBUG] Page body snippet: " + substring(resp, bodyStart, bodyEnd));
        }
        int anyFormPos = index_of(to_lower_case(resp), "<form");
        if (anyFormPos >= 0) {
            int anyFormEnd = anyFormPos + 500;
            if (anyFormEnd > length(resp)) anyFormEnd = length(resp);
            print("  [DEBUG] First <form> snippet: " + substring(resp, anyFormPos, anyFormEnd));
        }
    }

    return -1;
}

// Read daily properties. Underscore prefix = KoLmafia DAILY (Preferences.isDaily
// -> cleared by resetDailies at rollover): test toggles and per-day tuning must
// never leak into a later day's production run. A legacy plain-name value is
// reported and IGNORED, never auto-copied into the daily key: a stale cap left
// over from an old session is not today's intent. ignoreValue suppresses the
// report for values that equal the effective default (e.g. "0" for a numeric floor).
string get_daily_prop(string baseName, string ignoreValue) {
    string newVal = get_property("_" + baseName);
    if (newVal == "") {
        string legacyVal = get_property(baseName);
        if (legacyVal != "" && legacyVal != ignoreValue) {
            print("[Legacy] " + baseName + " = '" + legacyVal + "' exists but is IGNORED - daily knobs read only the underscore name (_" + baseName + ", currently '" + newVal + "'). If you want this value today: set _" + baseName + " = " + legacyVal + ". Clear the stale key with: set " + baseName + " = ''", "orange");
        }
    }
    return newVal;
}

// Effective value for one knob: a one-shot per-run override wins, otherwise the
// daily property (with legacy migration). baseName is the knob's CANONICAL
// suffix in its documented spelling ("dryRun", "minGemsPerTurn", ...): KoLmafia
// preference names are CASE-SENSITIVE, so the camelCase spelling must reach
// get_daily_prop verbatim (daily key _crimbo26Gems_<suffix>, legacy plain key
// crimbo26Gems_<suffix>). The overrides map is keyed by the lower-cased suffix
// that crimbo26Gems_once parsing produces, so the lookup lower-cases.
string get_knob(string baseName, string ignoreValue, string[string] overrides) {
    string lowerName = to_lower_case(baseName);
    if (overrides contains lowerName) return overrides[lowerName];
    return get_daily_prop("crimbo26Gems_" + baseName, ignoreValue);
}

void main() {
    // KoLmafia echoes every set_property as "Preference X changed from A to B"
    // (Preferences.setObject, gated by logPreferenceChange). The visit ledger
    // grows to hundreds of entries within a run and is written on every POI
    // visit, so those echoes would flood the CLI. KoLmafia ships a
    // purpose-built escape hatch: names listed in logPreferenceChangeFilter
    // are never echoed. Append ours idempotently, preserving existing entries.
    string logFilter = get_property("logPreferenceChangeFilter");
    if (!contains_text(logFilter, LEDGER_PROP)) {
        if (logFilter != "") logFilter = logFilter + ",";
        logFilter = logFilter + LEDGER_PROP;
        set_property("logPreferenceChangeFilter", logFilter);
        print("Note: added " + LEDGER_PROP + " to logPreferenceChangeFilter - KoLmafia will stop echoing every ledger write to the CLI.");
    }
    // The daily gem accumulator (ADR 35) is written once at the end of every
    // non-dry run; same silence treatment so the single write does not echo
    // over the run-end rollup.
    if (!contains_text(logFilter, DAYGEMS_PROP)) {
        if (logFilter != "") logFilter = logFilter + ",";
        logFilter = logFilter + DAYGEMS_PROP;
        set_property("logPreferenceChangeFilter", logFilter);
        print("Note: added " + DAYGEMS_PROP + " to logPreferenceChangeFilter - KoLmafia will stop echoing the daily gem-total write to the CLI.");
    }

    // One-shot per-run overrides: "set crimbo26Gems_once = dryRun=true,adventures=50"
    // then call. main() takes zero parameters (ADR Decision 4), so call arguments
    // cannot carry these - this property is the per-run channel. It is consumed
    // and cleared here, so an override can never leak into a later run.
    string[string] onceOverrides;
    string onceRaw = get_property("crimbo26Gems_once");
    if (onceRaw != "") {
        set_property("crimbo26Gems_once", "");
        string[int] onceParts = split_string(to_lower_case(onceRaw), ",");
        string onceApplied = "";
        string onceIgnored = "";
        foreach oi, op in onceParts {
            int eqPos = index_of(op, "=");
            if (eqPos < 0) {
                onceIgnored += (onceIgnored == "" ? "" : ", ") + op;
                continue;
            }
            string ok = trim_str(substring(op, 0, eqPos));
            string ov = trim_str(substring(op, eqPos + 1));
            string lk = to_lower_case(ok);
            if (lk != "" && substring(lk, 0, 1) == "_") lk = substring(lk, 1); // tolerate a leading underscore
            if (index_of(lk, "crimbo26gems_") == 0) lk = substring(lk, 13); // tolerate the full prefix
            if (lk == "adventures" || lk == "elements" || lk == "mingemsperturn" || lk == "sweepfloor" || lk == "resbuff" || lk == "dryrun" || lk == "debug") {
                onceOverrides[lk] = ov;
                onceApplied += (onceApplied == "" ? "" : ", ") + lk + "=" + ov;
            } else {
                onceIgnored += (onceIgnored == "" ? "" : ", ") + ok;
            }
        }
        print("[Once] Per-run overrides (consumed and cleared now): " + ((onceApplied != "") ? onceApplied : "none"), "blue");
        if (onceIgnored != "") {
            print("[Once] Ignored unknown key(s): " + onceIgnored + " (valid: adventures, elements, minGemsPerTurn, sweepFloor, resBuff, dryRun, debug)", "orange");
        }
    }

    // Optional cap on adventures to spend (daily property; see get_daily_prop).
    int advBudget = my_adventures();
    int propAdv = to_int(get_knob("adventures", "0", onceOverrides));
    if (propAdv > 0 && propAdv < advBudget) {
        advBudget = propAdv;
    }
    // A cap must never be silent again (a stale value once capped a run with
    // the user having set nothing that day): every run the cap binds, name the
    // source and the uncap command in the log.
    if (propAdv > 0 && propAdv < my_adventures()) {
        print("[Budget] Adventure cap active: " + propAdv + " of " + my_adventures() + " (source: the daily property _crimbo26Gems_adventures or a crimbo26Gems_once override). To uncap: set _crimbo26Gems_adventures = 0.", "orange");
    }

    string targetElemsRaw = get_knob("elements", "", onceOverrides);
    if (targetElemsRaw == "") targetElemsRaw = "hot,cold,spooky,stench,sleaze";

    boolean dryRun = to_boolean(get_knob("dryRun", "", onceOverrides));
    DRY_RUN_MODE = dryRun; // structural guarantee: claim_poi refuses visits while dry
    // Default value floor is NOT 0. The 2026-12-23 live run proved the map pays
    // ~16-20 gems on dist < 210 piles and the old floor-0 default then spent 80+
    // adventures on them after the far-pile supply ran out. 30 estimated gems
    // under the measured payout law (estimate_payout_gems) ~= dist >= 444: below
    // that a pile pays less than half of a far pile's typical payout. Override in
    // BOTH directions: 0 mines every eligible pile (max raw gems, max wall-clock),
    // higher cuts deeper into the tail.
    //
    // Precedence: per-run once-override > DAILY key (_crimbo26Gems_minGemsPerTurn)
    // > PERMANENT key (crimbo26Gems_minGemsPerTurn, survives rollover like
    // maximizeYield/doubleDipTubs) > default 30. A value set via the DAILY key is
    // copied into the PERMANENT key once (with a loud print naming both keys), so
    // a floor the user deliberately set does not evaporate at rollover.
    string minGemsRaw = "";
    string minGemsSource = "default";
    if (onceOverrides contains "mingemsperturn") {
        minGemsRaw = onceOverrides["mingemsperturn"];
        minGemsSource = "per-run override (crimbo26Gems_once)";
    } else {
        string dailyMin = get_property("_crimbo26Gems_minGemsPerTurn");
        string permMin = get_property("crimbo26Gems_minGemsPerTurn");
        if (dailyMin != "" && permMin == "") {
            set_property("crimbo26Gems_minGemsPerTurn", dailyMin);
            print("[Floor] Copied today's daily _crimbo26Gems_minGemsPerTurn = '" + dailyMin + "' into the permanent key crimbo26Gems_minGemsPerTurn so it survives rollover. To change it: set crimbo26Gems_minGemsPerTurn = <value>. To fall back to the default 30: set crimbo26Gems_minGemsPerTurn = '' and _crimbo26Gems_minGemsPerTurn = ''.", "orange");
            permMin = dailyMin;
        }
        if (dailyMin != "") {
            minGemsRaw = dailyMin;
            minGemsSource = "daily _crimbo26Gems_minGemsPerTurn";
        } else if (permMin != "") {
            minGemsRaw = permMin;
            minGemsSource = "permanent crimbo26Gems_minGemsPerTurn";
        }
    }
    int minGemsPerTurn = (minGemsRaw == "") ? 30 : to_int(minGemsRaw);
    // Sweep floor (ADR 26): the leftover sweep's OWN value cutoff. Unset = the
    // sweep FOLLOWS minGemsPerTurn - the floor that governs the plan governs
    // the sweep too, so a run can never end with a tail of sub-floor mines
    // (the metric is gems per adventure, not raw gem total; the 2026-12-23
    // fourth run mined 30-48 gem scrap at floor 50 exactly this way). Set the
    // knob to 0 to mine scrap anyway (the old ADR 25 behaviour: an unspent
    // adventure earns 0 gems, so spending it beats skipping it). Precedence
    // mirrors minGemsPerTurn: once-override > daily > permanent > follow.
    int sweepFloor = minGemsPerTurn;
    string sweepFloorSource = "follows minGemsPerTurn";
    string sfRaw = "";
    if (onceOverrides contains "sweepfloor") {
        sfRaw = onceOverrides["sweepfloor"];
        sweepFloorSource = "per-run override (crimbo26Gems_once)";
    } else {
        string sfDaily = get_property("_crimbo26Gems_sweepFloor");
        string sfPerm = get_property("crimbo26Gems_sweepFloor");
        if (sfDaily != "") {
            sfRaw = sfDaily;
            sweepFloorSource = "daily _crimbo26Gems_sweepFloor";
        } else if (sfPerm != "") {
            sfRaw = sfPerm;
            sweepFloorSource = "permanent crimbo26Gems_sweepFloor";
        }
    }
    if (sfRaw != "") sweepFloor = to_int(sfRaw);
    // Precomputed description (plain if/else, NOT a nested ternary inside a
    // long print concatenation - the 2026-12-23 ship carried an unbalanced
    // paren in exactly that shape and the script failed to COMPILE; ADR 27).
    string sweepFloorDesc;
    if (sfRaw == "") {
        sweepFloorDesc = "follows minGemsPerTurn = " + minGemsPerTurn;
    } else {
        sweepFloorDesc = to_string(sweepFloor) + " (source: " + sweepFloorSource + ")";
    }
    print("[Floor] minGemsPerTurn = " + minGemsPerTurn + " (source: " + minGemsSource + "). Piles estimated below this are left unmined; see each element's [Marginal] line. Leftover sweep floor: " + sweepFloorDesc + ". Est law: piecewise mean refit 2026-12-27 from ~90 anchors (ADR 38) - flat 18 below Manhattan 380, +19/100 per dist to 50 at 550, +32/100 per dist to 98 at 700, flat 98 beyond, plus per-element offsets (ADR 39, refit after run 8, re-verified by run 9's 371 anchors with no change): hot +3, cold +3, spooky +2, stench 0, sleaze -14 (run 7+8 pooled means - run 7's hot sample was one cluster) - still a MEAN curve with +/-20-45 per-pile variance, so a below-floor pile can still pay above the floor (field: Manhattan 589 est 62 paid 56 stench / 72 hot, 2026-12-27) - the floor is a margin bet, not a guarantee; at floor 50 the admission boundary is now Manhattan ~553, so every confirmed 50+ payer to date (M >= 540 after run 9) is admitted.", "blue");
    // Resistance-buff knob (ADR 34, implementing ADR 29's design): the +3
    // MP-only band (Astral Shell +1, Elemental Saucesphere +2, 10 MP each,
    // wiki-verified 2026-12-25) that the leftover sweep casts on lapse at 0
    // adventure cost. DEFAULT ON: the 2026-12-25 fifth run's own [ResGap]
    // data proved the value (95 skips inside the +3 band ~= 7444 est gems
    // while 127 adventures sat unspent). Precedence mirrors sweepFloor:
    // once-override > daily > permanent > default.
    boolean resBuffEnabled = true;
    string rbRaw = "";
    if (onceOverrides contains "resbuff") {
        rbRaw = onceOverrides["resbuff"];
    } else {
        string rbDaily = get_property("_crimbo26Gems_resBuff");
        string rbPerm = get_property("crimbo26Gems_resBuff");
        if (rbDaily != "") {
            rbRaw = rbDaily;
        } else if (rbPerm != "") {
            rbRaw = rbPerm;
        }
    }
    if (rbRaw != "") resBuffEnabled = to_boolean(rbRaw);
    RES_BUFF_ENABLED = resBuffEnabled;
    string resBuffKnobState;
    if (RES_BUFF_ENABLED) resBuffKnobState = "ON";
    else resBuffKnobState = "OFF";
    print("[ResBuff] knob = " + resBuffKnobState + " (ADR 34/36): gate recovery and the sweep cast Astral Shell (+1 all) and Elemental Saucesphere (+2 all), 10 MP each - 0 adventure cost - when a gate's true-req gap is inside +3, or on lapse. To disable: set _crimbo26Gems_resBuff = false.", "blue");
    // Stable strategy preferences stay persistent: if you set them once, you
    // mean it; resetting them daily would destroy deliberate configuration.
    boolean doubleDipTubs = (get_property("crimbo26Gems_doubleDipTubs") == "") ? true : to_boolean(get_property("crimbo26Gems_doubleDipTubs"));
    boolean maximizeYield = (get_property("crimbo26Gems_maximizeYield") == "") ? true : to_boolean(get_property("crimbo26Gems_maximizeYield"));
    boolean debugMode = to_boolean(get_knob("debug", "", onceOverrides));

    // Consume any stop request left over from a previous run today, then name the
    // stop channels in the log so the user always knows where to drop the flag.
    if (get_property(STOP_FLAG_PROP) == "true") {
        set_property(STOP_FLAG_PROP, "");
        print("[Stop] Cleared a stale " + STOP_FLAG_PROP + " = 'true' left by a previous run - a fresh run must not start pre-aborted.", "orange");
    }
    print("Stop channel (checked between every adventure): set _crimbo26Gems_stop = true from the KoLmafia CLI while this run is in flight (the script runs on its own thread, so the CLI stays usable mid-run).", "blue");
    print_waters_health();

    string[int] rawList = split_string(to_lower_case(targetElemsRaw), ",");
    string[int] parsedElems;
    int validCount = 0;
    foreach i, elemToken in rawList {
        string cleaned = trim_str(elemToken);
        if (MAX_STRINGS contains cleaned) {
            parsedElems[validCount] = cleaned;
            validCount += 1;
        }
    }

    if (validCount == 0 || advBudget <= 0) {
        print("No valid elements or 0 adventures available.", "red");
        return;
    }

    string[int] targetElems = optimize_element_order(parsedElems);

    print("=== Crimbo 2026: Endless Hell Labyrinth Gem Planner ===", "blue");
    print("Adventures: " + advBudget + " | Elements: " + targetElemsRaw + " | Maximize Yield: " + maximizeYield + " | Double-Dip Tubs: " + doubleDipTubs + " | Dry Run: " + dryRun + " (property _crimbo26Gems_dryRun = '" + get_property("_crimbo26Gems_dryRun") + "')");

    LabyNode[int] nodes = scan_labyrinth(debugMode);
    print("Scanned " + count(nodes) + " unspent Gem Piles & Tubs.");
    LEDGER_AT_SCAN = ledgerCount();
    print("Visit ledger: " + LEDGER_AT_SCAN + " location(s) already visited today (auto-clears at rollover).");
    if (count(nodes) == 0) {
        print("No unspent Gem Piles or Tubs found.", "red");
        return;
    }

    int[string] startGems = snapshot_gem_inventory();

    int[string] elemUnbuffedRes;
    int[string] elemTotalRes;
    LabyNode[string, int] elemMatchingTubs;
    int[string] elemMatchingTubCount;
    LabyNode[string, int] elemTubRetry;
    int[string] elemTubRetryCount;
    LabyNode[string, int] elemPiles;
    int[string] elemPileCounts;

    foreach idx, elem in targetElems {
        int unbuffedRes = get_unbuffed_gear_resistance(elem);
        elemUnbuffedRes[elem] = unbuffedRes;

        LabyNode[int] matchingTubs = get_all_tubs_for_element(nodes, elem);
        int tubCnt = count(matchingTubs);
        if (tubCnt > 2) tubCnt = 2;
        if (!doubleDipTubs && tubCnt > 1) tubCnt = 1;
        elemMatchingTubCount[elem] = tubCnt;

        int maxPossibleRes = unbuffedRes;
        for (int t = 0; t < tubCnt; t++) {
            elemMatchingTubs[elem, t] = matchingTubs[t];
            maxPossibleRes += estimate_tub_bonus(matchingTubs[t].dist);
        }
        if (maxPossibleRes > 51) maxPossibleRes = 51;
        elemTotalRes[elem] = maxPossibleRes;

        // Full retry pool for tub soaks: EVERY tub that grants this element's
        // resistance (not just one per type / capped at two), FARTHEST first.
        // The plan chain prices bonuses at the farthest tub of each granting
        // type, and if the waters res bonus scales with tub distance (unverified
        // - observed +6 at dist 49-64), farthest tubs are the best coverage, so
        // execution must probe in the same order the plan priced. A spent or
        // failed tub still falls through to the next candidate, so one dead tub
        // can never end the buff hunt.
        LabyNode[int] retryTubs;
        int retryCount = 0;
        foreach ri, rn in nodes {
            if (rn.category == "tub" && (TUB_GRANTS contains rn.element) && contains_text(TUB_GRANTS[rn.element], elem)) {
                retryTubs[retryCount] = rn;
                retryCount += 1;
            }
        }
        if (retryCount > 0) sort retryTubs by -value.dist;
        elemTubRetry[elem] = retryTubs;
        elemTubRetryCount[elem] = retryCount;

        LabyNode[int] sortedPiles = get_sorted_eligible_piles(nodes, elem, maxPossibleRes, minGemsPerTurn);
        elemPileCounts[elem] = count(sortedPiles);
        foreach pIdx, pNode in sortedPiles {
            elemPiles[elem, pIdx] = pNode;
        }
    }

    int[string] allocatedTurns;
    int remainingBudget = advBudget;

    // Planned build resistance snapshot (simulated per-element maximize +
    // ACTIVE waters effects). Two traps priced wrong before this: the
    // gear-only baseline (elemUnbuffedRes) SUBTRACTS active waters, hiding
    // buffs that are already up; and a raw numeric_modifier read measures
    // whatever gear is CURRENTLY worn - leftovers from the previous run's
    // last element (observed 2026-12-25: hot gear still equipped while
    // planning cold/spooky, so both read below 51 and the zero-risk
    // ordering silently did nothing). get_planned_build_resistance uses the
    // simulate-maximize pattern (equip flag off + Generated:_spec), keeping
    // the waters contribution in.
    int[string] elemLiveRes;
    foreach idx, elem in targetElems {
        elemLiveRes[elem] = get_planned_build_resistance(elem);
    }

    if (maximizeYield) {
        // Merged global value queue: every eligible pile across ALL target
        // elements is ranked by estimated payout (est req res x 2) and the
        // budget is spent top-down across elements, so the plan mines the
        // highest-value piles everywhere instead of draining one element's
        // long tail while other elements' rich piles go unvisited. Per-element
        // hard cap = that element's buff window (waters uptime among the tub
        // types granting it, right now, plus 100 turns per granting tub TYPE
        // that can still be soaked - double-dip cap: 2, or 1), so no element
        // is scheduled past its buff.
        int[string] nextPileIdx;
        boolean[string] tubCostPaid;
        int[string] elemTurnCap;

        foreach idx, elem in targetElems {
            int maxUp = 0;
            for (int tt = 0; tt < count(TUB_TYPES); tt++) {
                string tType = TUB_TYPES[tt];
                if (contains_text(TUB_GRANTS[tType], elem)) {
                    int up = active_turns_for_tub_type(tType);
                    if (up > maxUp) maxUp = up;
                }
            }
            elemTurnCap[elem] = maxUp + (100 * elemMatchingTubCount[elem]);
        }

        QueueItem[int] queue;
        int qCount = 0;
        for (int ei = 0; ei < count(targetElems); ei++) {
            string qElem = targetElems[ei];
            for (int p = 0; p < elemPileCounts[qElem]; p++) {
                // Ascending rank = descending payout; ties keep farther-first
                // (the same tiebreak as the per-element list sort) and then the
                // buff-carryover chain order, so queue order within an element
                // equals that element's list order exactly.
                queue[qCount].rank = ((1020000 - (elemPiles[qElem, p].estReqRes * 10000) - elemPiles[qElem, p].dist) * 10) + ei;
                queue[qCount].elem = qElem;
                queue[qCount].pIdx = p;
                qCount += 1;
            }
        }
        sort queue by value.rank;

        boolean[int] qSkip;
        int qPtr = 0;
        while (remainingBudget > 0) {
            boolean took = false;
            while (qPtr < qCount) {
                int q = qPtr;
                qPtr += 1;
                if (qSkip[q]) continue;
                string qElem = queue[q].elem;
                if (queue[q].pIdx < nextPileIdx[qElem]) { qSkip[q] = true; continue; }
                if (allocatedTurns[qElem] >= elemTurnCap[qElem]) { qSkip[q] = true; continue; }

                LabyNode candidate = elemPiles[qElem, queue[q].pIdx];
                int extraSoakCost = 0;

                if (!tubCostPaid[qElem] && elemLiveRes[qElem] < candidate.estReqRes) {
                    int tempRes = elemLiveRes[qElem];
                    for (int t = 0; t < elemMatchingTubCount[qElem]; t++) {
                        if (tempRes >= candidate.estReqRes) break;
                        string tType = elemMatchingTubs[qElem, t].element;
                        if (active_turns_for_tub_type(tType) < 50) {
                            extraSoakCost += 1;
                        }
                        tempRes += estimate_tub_bonus(elemMatchingTubs[qElem, t].dist);
                    }
                }

                int totalCost = 1 + extraSoakCost;
                // The budget only ever shrinks, so a pile that cannot be
                // afforded now can never be afforded later: skip it for good.
                if (totalCost > remainingBudget) { qSkip[q] = true; continue; }

                if (totalCost > 1) tubCostPaid[qElem] = true;
                allocatedTurns[qElem] += totalCost;
                nextPileIdx[qElem] += 1;
                remainingBudget -= totalCost;
                qSkip[q] = true;
                took = true;
                break;
            }
            if (!took) break;
        }
    } else {
        boolean progress = true;
        while (remainingBudget > 0 && progress) {
            progress = false;
            foreach idx, elem in targetElems {
                if (remainingBudget <= 0) break;
                if (allocatedTurns[elem] < elemPileCounts[elem] + 2) {
                    allocatedTurns[elem] += 1;
                    remainingBudget -= 1;
                    progress = true;
                }
            }
        }
    }

    // Execute in planned-value order, ZERO-RISK ELEMENTS FIRST: an element
    // whose LIVE resistance (gear + active waters) already covers its top
    // pile's requirement mines the far band with no tub dependency at all -
    // guaranteed value that expires with its waters window, so it runs before
    // tub-dependent elements that can forfeit everything to spent tubs. The
    // 2026-12-25 run executed sleaze/hot first (both fully tub-dependent, both
    // failed) while Acheron-backed cold (live 65) and spooky (live 58) - each
    // able to mine ~120-gem far piles risk-free for ~99 turns - never ran.
    // Within each group: allocation descending (a lopsided greedy allocation
    // would otherwise run last under optimize_element_order, letting earlier
    // rollover elements burn every adventure before its static plan gets a
    // turn). Ties keep the optimize_element_order buff-carryover chain.
    int nElems = count(targetElems);
    string[int] execOrder;
    boolean[int] ordTaken;
    for (int ordIdx = 0; ordIdx < nElems; ordIdx++) {
        int ordBest = -1;
        int ordBestAlloc = -1;
        boolean ordBestZero = false;
        for (int ordT = 0; ordT < nElems; ordT++) {
            if (ordTaken[ordT]) continue;
            string eT = targetElems[ordT];
            int allocHere = allocatedTurns[eT];
            boolean zeroRisk = (allocHere > 0 && elemPileCounts[eT] > 0 && elemLiveRes[eT] >= elemPiles[eT, 0].estReqRes);
            if (ordBest < 0) {
                ordBest = ordT; ordBestAlloc = allocHere; ordBestZero = zeroRisk;
            } else if (zeroRisk != ordBestZero) {
                if (zeroRisk) { ordBest = ordT; ordBestAlloc = allocHere; ordBestZero = zeroRisk; }
            } else if (allocHere > ordBestAlloc) {
                ordBest = ordT; ordBestAlloc = allocHere;
            }
        }
        if (ordBest < 0) break;
        ordTaken[ordBest] = true;
        execOrder[ordIdx] = targetElems[ordBest];
    }
    if (count(execOrder) == nElems) targetElems = execOrder;

    if (debugMode) {
        // Exec-order decision telemetry (sixth-run open item): the 2026-12-25
        // sixth run executed sleaze (49t printed) before spooky (59t
        // printed), contradicting the allocation-descending fallback, and
        // the raw allocatedTurns values at ordering time are not otherwise
        // visible in the log. Print the ordering inputs once per run so the
        // next capture settles whether the fallback mis-ranked or the
        // printed turns diverge from the ordering-time allocations.
        string ordNote = "";
        for (int oi = 0; oi < count(execOrder); oi++) {
            string oE = execOrder[oi];
            boolean oZero = (allocatedTurns[oE] > 0 && elemPileCounts[oE] > 0 && elemLiveRes[oE] >= elemPiles[oE, 0].estReqRes);
            if (oi > 0) ordNote += " -> ";
            ordNote += oE + " (" + allocatedTurns[oE] + "t, zeroRisk ";
            if (oZero) ordNote += "yes"; else ordNote += "no";
            ordNote += ")";
        }
        print("[DEBUG] exec order: " + ordNote, "orange");
    }

    int[string] simTubTurnsLeft;
    simTubTurnsLeft["sleaze"] = active_turns_for_tub_type("sleaze");
    simTubTurnsLeft["stench"] = active_turns_for_tub_type("stench");
    simTubTurnsLeft["cold"]   = active_turns_for_tub_type("cold");
    simTubTurnsLeft["spooky"] = active_turns_for_tub_type("spooky");
    simTubTurnsLeft["hot"]    = active_turns_for_tub_type("hot");

    // Fair-share pre-computation for elements whose ENTIRE buff window comes
    // from existing waters uptime (live res already >= 51, no soak planned):
    // co-claimants drawing uptime from the SAME effect share that window
    // instead of the first element processed taking all of it. The 2026-12-25
    // Acheron case: cold (live 65) and spooky (live 58) both drew from
    // Acheron's 99t - first-come-all would strand whichever ran second at
    // zero turns and waste the buff the user explicitly wanted prioritized.
    int[string] elemUptimeShare;
    foreach idx, elem in targetElems {
        if (elemLiveRes[elem] < 51 || elemUnbuffedRes[elem] >= 51) continue;
        int maxUp = 0;
        string srcE = "";
        for (int uk = 0; uk < count(TUB_TYPES); uk++) {
            string uKey = TUB_TYPES[uk];
            if (contains_text(TUB_GRANTS[uKey], elem) && simTubTurnsLeft[uKey] > 0) {
                srcE += uKey + ",";
                if (simTubTurnsLeft[uKey] > maxUp) maxUp = simTubTurnsLeft[uKey];
            }
        }
        if (maxUp <= 0) continue;
        int coCount = 1;
        foreach idx2, elem2 in targetElems {
            if (elem2 == elem || elemLiveRes[elem2] < 51 || elemUnbuffedRes[elem2] >= 51) continue;
            boolean shared = false;
            for (int uk2 = 0; uk2 < count(TUB_TYPES) && !shared; uk2++) {
                string uKey2 = TUB_TYPES[uk2];
                if (contains_text(TUB_GRANTS[uKey2], elem2) && simTubTurnsLeft[uKey2] > 0 && contains_text("," + srcE + ",", "," + uKey2 + ",")) shared = true;
            }
            if (shared) coCount += 1;
        }
        elemUptimeShare[elem] = maxUp / coCount;
        if (elemUptimeShare[elem] < 1) elemUptimeShare[elem] = 1;
        if (debugMode) print("  [DEBUG] " + cap_first(elem) + " uptime fair-share: window " + maxUp + "t shared by " + coCount + " co-claimant(s) -> " + elemUptimeShare[elem] + "t each", "blue");
    }

    int[string] elemPlannedTubSoaks;
    string[string] elemTubSummary;
    string[string] elemBuffWindowTrim;
    int[string] elemWindowRaw;
    int[string] elemExistingUptime;
    int[string] elemPreTrimBudget;

    foreach idx, elem in targetElems {
        int elemBudget = allocatedTurns[elem];
        if (elemBudget <= 0) continue;

        // Snapshot pre-existing waters uptime BEFORE the resistance chain below
        // rewrites simTubTurnsLeft with planned soaks: reading it afterwards
        // double-counts the element's own planned soak as existing uptime and
        // inflates the window (observed: every element showing "uptime now: 100").
        int maxExistingUptime = 0;
        for (int uk = 0; uk < count(TUB_TYPES); uk++) {
            string uKey = TUB_TYPES[uk];
            if (contains_text(TUB_GRANTS[uKey], elem) && simTubTurnsLeft[uKey] > maxExistingUptime) maxExistingUptime = simTubTurnsLeft[uKey];
        }
        if (debugMode) {
            // Audit trail for the window math: dump the whole uptime sim at
            // snapshot time so the tick chain can be verified end-to-end.
            string simDump = "";
            for (int dk = 0; dk < count(TUB_TYPES); dk++) {
                simDump += TUB_TYPES[dk] + "=" + simTubTurnsLeft[TUB_TYPES[dk]] + " ";
            }
            print("  [DEBUG] " + cap_first(elem) + " window snapshot, waters uptime sim: " + simDump, "blue");
        }

        int tubCnt = elemMatchingTubCount[elem];
        int soaksNeeded = 0;
        string summary = "";

        // Start from LIVE resistance (gear + active waters), not the
        // gear-only baseline: an already-up waters effect counts toward the
        // top pile's requirement, so no phantom soak is planned for it.
        int runningRes = elemLiveRes[elem];
        for (int t = 0; t < tubCnt; t++) {
            LabyNode tubNode = elemMatchingTubs[elem, t];
            string tType = tubNode.element;
            int bonus = estimate_tub_bonus(tubNode.dist);

            if (simTubTurnsLeft[tType] >= elemBudget) {
                runningRes += bonus;
                if (summary != "") summary += " + ";
                summary += tubNode.name + " (Waters of " + TUB_RIVER[tType] + ", grants " + TUB_GRANTS[tType] + "; " + simTubTurnsLeft[tType] + "t uptime covers " + elemBudget + "t)";
            } else if (runningRes < 51) {
                soaksNeeded += 1;
                simTubTurnsLeft[tType] = 100;
                runningRes += bonus;
                if (summary != "") summary += " + ";
                summary += tubNode.name + " at (" + tubNode.x + "," + tubNode.y + ") [Waters of " + TUB_RIVER[tType] + ", grants " + TUB_GRANTS[tType] + "; +1t soak -> 100t]";
            }
        }

        // Buff-window budgeting (NON-additive): each soak resets its own
        // granting type's effect to 100 at land time, and every adventure
        // spent anywhere ticks every active effect down together - so planned
        // soaks do NOT stack coverage: double-dipping two types still yields
        // ~100 turns from the last soak, not maxExisting + 100 per soak. A
        // gear-only element (unbuffed res >= 51) needs no window at all.
        // ADR 37 field correction: "resets to 100" holds for PLANNED soaks (the
        // planner only schedules a type whose uptime is below 50t), but a
        // same-type re-soak of a LIVE type at execution ADDS its duration to the
        // remaining turns (anchor: Cocytus 56 remaining + 100 read 156 right
        // after, 2026-12-27 second run). The additive case only ever EXTENDS
        // coverage beyond this model (never shrinks it), so the trim stays
        // conservative - a data-gated refinement once more refresh anchors
        // accumulate.
        // Mid-run gate hits can still buy emergency refreshes (the safety
        // net), but the plan must not count on them. If the window cannot
        // cover the element's turns, TRIM so the plan never schedules mining
        // outside the buff window. (maxExistingUptime was snapshotted at the
        // top of this iteration, before the soak chain.)
        int buffWindow;
        if (elemUnbuffedRes[elem] >= 51) buffWindow = elemBudget;
        else buffWindow = (soaksNeeded > 0) ? 100 : maxExistingUptime;
        // Fair-share cap: an element whose window comes entirely from EXISTING
        // uptime (live res already >= 51, no soak planned) takes only its
        // co-claimant-split share, so the plan AND the post-trim redistribution
        // can never overclaim a shared window (cold absorbing freed turns past
        // Acheron's 99t after spooky already claimed its share).
        if (soaksNeeded == 0 && elemUptimeShare contains elem && elemUptimeShare[elem] < buffWindow) buffWindow = elemUptimeShare[elem];
        elemWindowRaw[elem] = buffWindow;
        elemExistingUptime[elem] = maxExistingUptime;
        elemPreTrimBudget[elem] = elemBudget;
        if (buffWindow < elemBudget) {
            elemBuffWindowTrim[elem] = "  [Buff Window Trim] Buff coverage is ~" + buffWindow + " turn(s) (" + soaksNeeded + " planned soak(s); resistance does not stack - and a same-type re-soak ADDS +100t duration instead of refreshing it (ADR 37)), so " + elemBudget + " turns cannot all be mined buffed - trimming to " + buffWindow + " turn(s)." + ((soaksNeeded == 0 && elemUptimeShare contains elem) ? " Fair share: existing waters uptime is split between co-claimant elements instead of first-come-all." : "");
            elemBudget = buffWindow;
            allocatedTurns[elem] = buffWindow;
        }

        if (summary == "" && elemUnbuffedRes[elem] >= 51) {
            summary = "Skipped (Unbuffed gear/passive res " + elemUnbuffedRes[elem] + " already >= 51 cap)";
        }

        elemPlannedTubSoaks[elem] = soaksNeeded;
        elemTubSummary[elem] = summary;

        // Ticks for later elements: this element's mining turns plus the soaks
        // themselves (a soak is an adventure, and every adventure reduces
        // every active effect's remaining duration).
        foreach tKey, tRem in simTubTurnsLeft {
            int nextVal = tRem - (elemBudget + soaksNeeded);
            simTubTurnsLeft[tKey] = (nextVal > 0) ? nextVal : 0;
        }
    }

    // Redistribute the turns trimmed off by the honest (non-additive) window:
    // elements whose window still has headroom take the freed turns in
    // execution order, so trimmed adventures are not wasted on the floor.
    int freedTurns = 0;
    foreach idx, elem in targetElems {
        freedTurns += elemPreTrimBudget[elem] - allocatedTurns[elem];
    }
    foreach idx, elem in targetElems {
        if (freedTurns <= 0) break;
        int headroom = elemWindowRaw[elem] - allocatedTurns[elem];
        if (headroom <= 0) continue;
        int take = (freedTurns < headroom) ? freedTurns : headroom;
        allocatedTurns[elem] += take;
        freedTurns -= take;
    }
    if (freedTurns > 0) {
        print("  [Budget] " + freedTurns + " turn(s) had no element with buff-window headroom left to take them - left unspent rather than mined unbuffed.", "orange");
    }

    // Execution-time suffix sums of the static allocation: at each element's
    // start, what every LATER element in execution order was promised. Live
    // runs use it to hand freed budget (Tub FAILURE forfeits, exhausted lists)
    // to later elements instead of letting it evaporate - the 2026-12-23 run
    // planned 285/285 turns and spent 84 because forfeited turns could only
    // roll into elements whose OWN allocation was zero.
    int[string] suffixAlloc;
    int suffixAcc = 0;
    for (int si = count(targetElems) - 1; si >= 0; si--) {
        suffixAlloc[targetElems[si]] = suffixAcc;
        suffixAcc += allocatedTurns[targetElems[si]];
    }

    int totalEstimatedGems = 0;
    int totalTurnsPlanned = 0;

    // ADR 37: RUN-scoped (was per-element inside the walk loop): a tub position
    // soaked by ANY element earlier this run is server-claimed from then on (the
    // claim flag is proven NOT server-daily - ADR 36 update), so a later element
    // re-probing it is a guaranteed 0-adventure refusal plus a noisy [Tub Spent]
    // evidence line (2026-12-27 second run: hot re-probed (-589,-629), which
    // stench had soaked earlier in the same run). The emergency tub path reads
    // it too - same run scope. typesLandedThisRun stays PER-ELEMENT on purpose;
    // see its declaration in the walk loop.
    boolean[string] tubsSoakedThisRun;

    foreach idx, elem in targetElems {
        checkStop("element " + cap_first(elem) + " execution");
        if (STOP_REQUESTED) break;
        int turnsForThisElem = allocatedTurns[elem];

        // Starved: the plan gave this element turns, but earlier elements (or their
        // emergency tub soaks) spent every adventure first. One line, no hollow plan.
        if (!dryRun && my_adventures() <= 0 && allocatedTurns[elem] > 0) {
            print("-----------------------------------------");
            print("[" + to_upper_case(elem) + "] Starved: the plan allocated " + allocatedTurns[elem] + " turn(s) here, but earlier elements spent all " + advBudget + " adventures first - nothing left to farm.", "orange");
            continue;
        }

        boolean isRollover = false;
        if (turnsForThisElem <= 0) {
            // Rollover: an earlier element can exhaust its eligible list (spent or
            // gated piles) while adventures remain in hand. Instead of discarding
            // the budget, hand the remainder to this element. Live runs only -
            // dry run previews the static allocation.
            if (!dryRun && my_adventures() > 0 && elemPileCounts[elem] > 0) {
                turnsForThisElem = my_adventures();
                isRollover = true;
            } else {
                print("-----------------------------------------");
                print("Skipping " + to_upper_case(elem) + ": 0 turns allocated in current plan" + ((ELEM_BELOW_FLOOR contains elem && ELEM_BELOW_FLOOR[elem] > 0) ? (" - all " + ELEM_BELOW_FLOOR[elem] + " remaining unspent pile(s) pay below the floor (minGemsPerTurn = " + minGemsPerTurn + ")") : " (no eligible piles remain unspent today - the visit ledger has them)"), "orange");
                continue;
            }
        }

        // Execution-time reallocation of freed budget: adventures the static
        // plan never promised to this element or any LATER one can go
        // unpromised (Tub FAILURE forfeits upstream, exhausted or empty lists
        // - the list-short elements may be LATER in walk order, as on the
        // mined-out 2026-12-27 third run where hot/stench/spooky skipped with
        // zero above-floor piles and cold/sleaze each absorbed the same
        // unpromised surplus). Hand the surplus beyond this element's
        // allocation AND every later element's allocation to this element,
        // capped by its buff-window headroom (gear-only elements need no
        // window, so they are capped by their list instead) - never mine
        // unbuffed past the window. Live runs only: the dry run previews the
        // static allocation.
        if (!dryRun && !isRollover && my_adventures() > turnsForThisElem + suffixAlloc[elem]) {
            int surplus = my_adventures() - suffixAlloc[elem] - turnsForThisElem;
            int headroom = (elemUnbuffedRes[elem] >= 51) ? (elemPileCounts[elem] - turnsForThisElem) : (elemWindowRaw[elem] - turnsForThisElem);
            if (headroom > 0) {
                int take = (surplus < headroom) ? surplus : headroom;
                if (take > 0) {
                    print("  [Rollover] " + take + " adventure(s) beyond this element's allocation and every later element's were never promised to anyone (forfeits upstream / short or empty lists - the unpromised surplus can come from SKIPPED later elements too, not just earlier); absorbed up to this element's headroom, and the eligible list may still cap the actual mining.", "orange");
                    turnsForThisElem += take;
                }
            }
        }

        int tubTurns = 0;
        if (!isRollover) tubTurns = elemPlannedTubSoaks[elem];
        if (tubTurns >= turnsForThisElem) tubTurns = 0;
        int farmTurns = turnsForThisElem - tubTurns;
        if (farmTurns > elemPileCounts[elem]) farmTurns = elemPileCounts[elem];

        int estElemYield = 0;
        int topYield = (farmTurns > 0) ? estimate_payout_gems(elemPiles[elem, 0].dist, elem) : 0;
        int bottomYield = (farmTurns > 0) ? estimate_payout_gems(elemPiles[elem, farmTurns - 1].dist, elem) : 0;
        for (int p = 0; p < farmTurns; p++) {
            estElemYield += estimate_payout_gems(elemPiles[elem, p].dist, elem);
        }
        int topReqRes = (farmTurns > 0) ? elemPiles[elem, 0].estReqRes : 0;
        totalEstimatedGems += estElemYield;

        print("-----------------------------------------");
        if (isRollover) {
            print("Element: " + to_upper_case(elem) + " | Turns: " + farmTurns + " (" + farmTurns + " distinct piles out of " + elemPileCounts[elem] + " eligible)", "green");
            print("  [Rollover] An earlier element exhausted its list with " + my_adventures() + " adventure(s) left - walking up to " + farmTurns + " pile(s) here. No tub soak is planned for rollover turns; gated piles are recorded in the ledger for future runs.", "orange");
        } else {
            print("Element: " + to_upper_case(elem) + " | Turns: " + (tubTurns + farmTurns) + " (" + farmTurns + " distinct piles out of " + elemPileCounts[elem] + " eligible)", "green");
        }
        print("  Unbuffed Gear/Passive Res Levels: " + elemUnbuffedRes[elem] + " -> Effective Cap (w/ Tubs): " + elemTotalRes[elem]);
        if (elemTubSummary[elem] != "") {
            print("  Tub Uptime Plan: " + elemTubSummary[elem]);
        }
        int liveUptimeNow = 0;
        for (int uk2 = 0; uk2 < count(TUB_TYPES); uk2++) {
            string uKey2 = TUB_TYPES[uk2];
            int up2 = active_turns_for_tub_type(uKey2);
            if (contains_text(TUB_GRANTS[uKey2], elem) && up2 > liveUptimeNow) liveUptimeNow = up2;
        }
        print("  [Buff Window] " + cap_first(elem) + ": " + turnsForThisElem + " turn(s) planned | waters uptime now (live): " + liveUptimeNow + " turn(s) + " + elemPlannedTubSoaks[elem] + " planned soak(s); coverage ~" + elemWindowRaw[elem] + " turn(s) (same-type soaks do not stack resistance; a live type's re-soak ADDS +100t uptime instead of refreshing it - ADR 37).", "blue");
        if (elemBuffWindowTrim[elem] != "") {
            print(elemBuffWindowTrim[elem], "orange");
        }
        if (farmTurns > 0) {
            print("  Top Pile: " + elemPiles[elem, 0].name + " at (" + elemPiles[elem, 0].x + ", " + elemPiles[elem, 0].y + ") [~" + topYield + " gems]");
            if (farmTurns > 1) {
                print("  " + farmTurns + "th Pile: " + elemPiles[elem, farmTurns - 1].name + " at (" + elemPiles[elem, farmTurns - 1].x + ", " + elemPiles[elem, farmTurns - 1].y + ") [~" + bottomYield + " gems]");
            }
        }
        print("  Projected Yield for " + elem + ": ~" + estElemYield + " gems across " + farmTurns + " distinct piles.");
        if (ELEM_BELOW_FLOOR contains elem && ELEM_BELOW_FLOOR[elem] > 0) {
            print("  [Marginal] Floor minGemsPerTurn = " + minGemsPerTurn + " left " + ELEM_BELOW_FLOOR[elem] + " eligible pile(s) unmined (they pay below the floor); budget/buff-window left " + ((elemPileCounts[elem] > farmTurns) ? (elemPileCounts[elem] - farmTurns) : 0) + " above-floor pile(s) unmined as well. Last scheduled pile est. ~" + ((farmTurns > 0) ? estimate_payout_gems(elemPiles[elem, farmTurns - 1].dist, elem) : 0) + " gems. Set crimbo26Gems_minGemsPerTurn = 0 to mine the below-floor ones anyway (more raw gems, more adventures spent), or raise it to cut deeper.", "orange");
        }

        // Simulated build + plan-time waters, NOT a raw read: at this point
        // the element's build is not equipped yet (the maximize below does
        // that), so a raw numeric_modifier measures wrong-gear leftovers
        // (observed: "Live Sleaze Resistance: 23" vs 33 actual post-equip).
        int liveResNow = elemLiveRes[elem];
        int tubDependentCount = 0;
        for (int rp = 0; rp < farmTurns; rp++) {
            if (elemPiles[elem, rp].estReqRes > liveResNow) tubDependentCount += 1;
        }
        if (tubDependentCount > 0) {
            print("  [Reachability] Live " + cap_first(elem) + " Resistance: " + liveResNow + " | " + tubDependentCount + " of " + farmTurns + " planned piles need MORE resistance than that (tub/gear dependent). Top pile est. ~" + topYield + " gems needs ~" + topReqRes + " res.", "orange");
        }
        if (elemTotalRes[elem] > liveResNow) {
            print("  [Reachability] Plan assumes tub soaks raise " + cap_first(elem) + " res from " + liveResNow + " up to " + elemTotalRes[elem] + ". If a soak fails to raise it, piles above your live resistance get gated (they stay unspent for future runs).", "orange");
        }

        if (!dryRun) {
            maximize(MAX_STRINGS[elem], false);

            // KEYED BY POSITION (x,y), NOT by name: every tub of a type shares
            // the bare feed title ("A Spooky Tub"), so a name key made the
            // first probed tub shadow every same-type sibling - the 2026-12-25
            // run's ~600-tub sleaze pool collapsed to exactly 1 probe per
            // granting type (2 probes, then "pool exhausted").
            // ADR 37: PER-ELEMENT on purpose (tubsSoakedThisRun was hoisted to
            // run scope before the walk loop). A cross-element same-type re-soak
            // is zero-res-gain BUT its +100t ADDITIVE uptime is legitimate
            // coverage insurance when this element's walk outlives the live
            // waters (2026-12-27 second run: hot's farmTurns 99 vs Cocytus 56
            // live after stench's soak; the refresh soak cost 1 adv and bought
            // +100t - never needed because the list ran dry at 38 mined, but
            // cheap insurance). Globalizing this map would strip that insurance.
            // The within-element double-dip intent (spend the slot on a different
            // granting type so two bonuses stack) is unchanged.
            boolean[string] typesLandedThisRun;
            int soaksSpentCount = 0;
            int soaksTriedCount = 0;
            int resBaseline = get_live_resistance_levels(elem);
            print("  [Live] " + cap_first(elem) + " Resistance before tub soaks: " + resBaseline + " (plan assumes up to " + elemTotalRes[elem] + ")", "blue");

            boolean buffLanded = (tubTurns <= 0);
            // ADR 36: the loop condition used to be "sIdx < tubTurns &&
            // !buffLanded", and the first landed soak set buffLanded = true,
            // which ended the ENTIRE probe sequence after ONE dip. When the
            // plan schedules a double dip (two granting TYPES - e.g. a Cold
            // Tub (Waters of Lethe: stench+sleaze) and a Spooky Tub (Waters
            // of Styx: sleaze+cold) both grant sleaze through DIFFERENT
            // waters effects, so their bonuses STACK), and the first dip
            // lands below the plan's top-pile requirement, the second dip is
            // exactly what closes the gap. 2026-12-26 field run: Styx landed
            // sleaze 29->50, the top pile needed 51, the loop ended after
            // the first dip, and ~8 req-51 piles (~600 est gems, the
            // (363-379, 405-443) cluster) gated instead of the Lethe dip
            // lifting live resistance past 51. The slot guard below skips the
            // second dip only when it cannot pay.
            for (int sIdx = 0; sIdx < tubTurns; sIdx++) {
                if (sIdx > 0 && buffLanded) {
                    // A dip already landed. A further slot runs only when the
                    // second dip can still PAY: double-dip knob on AND live
                    // resistance still below the plan's top-pile requirement.
                    int liveForDip = get_live_resistance_levels(elem);
                    string dipWhy;
                    if (!doubleDipTubs) dipWhy = "double-dip knob is OFF";
                    else dipWhy = "live res already covers the plan";
                    if (!doubleDipTubs || liveForDip >= topReqRes) {
                        print("  [Double-Dip] First soak landed (live " + cap_first(elem) + " res " + liveForDip + " vs top-pile req ~" + topReqRes + ") - " + dipWhy + "; skipping the 2nd soak slot instead of spending an adventure on it.", "blue");
                        break;
                    }
                    print("  [Double-Dip] First soak landed at " + liveForDip + " but the plan's top pile needs ~" + topReqRes + " - probing for a 2nd granting tub TYPE so the waters bonuses stack (same-type soaks do not add resistance - and a live type's re-soak ADDS +100t uptime instead of refreshing it, ADR 37).", "orange");
                }
                // Probe EVERY tub that grants this element's resistance until one
                // soak actually lands. A spent or failed tub is recorded in the
                // ledger and we move to the next candidate instead of giving up
                // after a single try - one spent tub must never end the buff hunt.
                int probes = 0;
                boolean slotLanded = false;
                for (int rc = 0; rc < elemTubRetryCount[elem]; rc++) {
                    if (my_adventures() <= 1) break;
                    checkStop("soak-probing tubs for " + cap_first(elem));
                    if (STOP_REQUESTED) break;
                    LabyNode soakTub = elemTubRetry[elem, rc];
                    if (tubsSoakedThisRun contains (soakTub.x + "," + soakTub.y)) continue;
                    // A type already landed this run only REFRESHES/EXTENDS
                    // (same effect, zero res gain, +100t ADDITIVE uptime -
                    // ADR 37) - spend the slot on a different granting type
                    // so double-dip actually stacks two bonuses.
                    if (typesLandedThisRun contains soakTub.element) continue;
                    if (active_turns_for_tub_type(soakTub.element) >= farmTurns + tubTurns) continue; // uptime already covers the whole plan; a short-uptime type stays refreshable as planned
                    probes += 1;
                    print("  [Tub Probe " + probes + "] " + soakTub.name + " at (" + soakTub.x + ", " + soakTub.y + ") dist " + soakTub.dist + " grants " + TUB_GRANTS[soakTub.element] + " - soaking for " + elem + "...", "blue");
                    int advBeforeProbe = my_adventures();
                    // Snapshot res for BOTH granted elements so the landed soak
                    // can report its true per-element bonus: the waters bonus
                    // law is a two-point fit (dist 49-64 -> +6, dist 1161 -> +21)
                    // and every soak measures it in-game for future refinement.
                    int[string] preResByGrant;
                    matcher grantM = create_matcher("([^,]+)", TUB_GRANTS[soakTub.element]);
                    while (find(grantM)) {
                        string gElem = trim_str(group(grantM, 1));
                        preResByGrant[gElem] = get_live_resistance_levels(gElem);
                    }
                    // ADR 37: snapshot the type's live waters turns BEFORE the
                    // soak so a zero-gain same-type re-acquisition can be labeled
                    // honestly below ([Tub Refresh] vs [Tub OK]). Same reader the
                    // [Buff Window] uptime uses (have_effect + charpane tiebreak).
                    int preTurns = active_turns_for_tub_type(soakTub.element);
                    int soakStatus = claim_poi(soakTub.actionUrl, soakTub.name, debugMode, soakTub.x, soakTub.y, "tub");
                    int probeCost = advBeforeProbe - my_adventures();
                    tubsSoakedThisRun[soakTub.x + "," + soakTub.y] = true;
                    if (soakStatus == 2) {
                        soaksSpentCount += 1;
                        print("  [Tub Spent] " + soakTub.name + " at dist " + soakTub.dist + " already claimed today (visit cost " + probeCost + " adventure(s)) - recorded in the ledger, probing the next candidate. Evidence: " + LAST_SPENT_EVIDENCE, "orange");
                        continue;
                    }
                    soaksTriedCount += 1;
                    int resNow = get_live_resistance_levels(elem);
                    int soakEffectTurns = active_turns_for_tub_type(soakTub.element);
                    if (soakStatus == 1 || resNow > resBaseline || soakEffectTurns > 0) {
                        string grantDeltas = "";
                        foreach gElem, gPre in preResByGrant {
                            grantDeltas += cap_first(gElem) + " " + gPre + " -> " + get_live_resistance_levels(gElem) + "; ";
                        }
                        if (preTurns > 0 && resNow == resBaseline) {
                            // ADR 37: the type's waters was ALREADY live when this
                            // soak landed and the farmed element's res did not move
                            // - a zero-gain same-type re-acquisition. Re-soaking a
                            // live type ADDS its duration to the remaining turns
                            // instead of refreshing it (field anchor: Cocytus 56
                            // remaining + 100 read 156 immediately after, the
                            // 2026-12-27 second run's hot block). Still counted as
                            // the slot's landing: the +100t uptime is coverage
                            // insurance when the walk outlives the live waters.
                            print("  [Tub Refresh] " + soakTub.name + " at dist " + soakTub.dist + " landed after " + probes + " probe(s) (advs spent on tubs: " + probeCost + ") but that type's Waters was already live: ZERO resistance gain (" + grantDeltas + "). Waters uptime " + preTurns + " -> " + soakEffectTurns + " - a re-soak ADDS the duration instead of refreshing it (field anchor 56+100=156, ADR 37). Counted as the slot's landing: the uptime extension is coverage insurance when the walk outlives the live waters.", "blue");
                        } else {
                            print("  [Tub OK] " + soakTub.name + " at dist " + soakTub.dist + " soak landed after " + probes + " probe(s) (advs spent on tubs: " + probeCost + "): " + grantDeltas + "(waters turns: " + soakEffectTurns + ").", "blue");
                        }
                        typesLandedThisRun[soakTub.element] = true;
                        slotLanded = true;
                        break;
                    }
                    print("  [Tub Fail] " + soakTub.name + " returned status " + soakStatus + " (visit cost " + probeCost + " adventure(s)) with no effect/res change - probing the next candidate.", "red");
                }
                if (slotLanded) {
                    buffLanded = true;
                } else if (sIdx > 0 && buffLanded) {
                    // The 2nd-dip slot found nothing landable (pool exhausted
                    // or every candidate spent); the first dip is active - stop
                    // here instead of burning more slots on a dead pool.
                    print("  [Double-Dip] No 2nd granting tub landed (pool exhausted or all spent) - continuing on the first dip's bonus alone; piles above live resistance stay gated and eligible for future runs.", "orange");
                    break;
                }
            }

            int realRes = get_live_resistance_levels(elem);
            print("  [Live] Actual " + cap_first(elem) + " Resistance Levels: " + realRes, "blue");
            if (!buffLanded && soaksSpentCount > 0 && soaksTriedCount == 0 && LEDGER_AT_SCAN == 0) {
                // ADR 30: every probed tub refused as already-claimed, but the
                // ledger was EMPTY at scan - a fresh day. Either something
                // claimed these tubs outside this script earlier today, or tub
                // state does not reset at rollover (ADR Decision 3's once-per-
                // day assumption is unverified across days). Name both.
                print("  [Tub Anomaly] Every probed granting tub reported already-claimed, but the visit ledger was EMPTY at scan (fresh day) - either something claimed these tubs outside this script earlier today, or tub state does NOT reset at rollover (the once-per-day assumption in ADR Decision 3 is unverified across days). Verify one tub manually in the browser before trusting the fallback.", "orange");
            }
            int mineStart = 0;
            if (!buffLanded && realRes < topReqRes) {
                // No granting tub landed and live resistance cannot reach the
                // plan's top pile. The value-sorted list runs HARDEST FIRST
                // (estReqRes descending), so the piles live res can actually
                // mine are the TAIL, not a prefix - the old prefix scan read
                // the wrong end, found zero covered piles on every element and
                // forfeited the whole run (2026-12-23 second attempt: 0 gems
                // on every element, including sleaze at live 47 with 11 piles
                // whose ledger trueGate was 51). Covered piles are the suffix
                // where estReqRes <= live res; gates inside the tail cost zero
                // adventures (estReqRes scatter), so the risk is free.
                int resCoveredTurns = 0;
                for (int cp = 0; cp < elemPileCounts[elem]; cp++) {
                    if (elemPiles[elem, cp].estReqRes <= realRes) resCoveredTurns += 1;
                }
                if (resCoveredTurns <= 0) {
                    print("  [Tub FAILURE] No tub granting " + cap_first(elem) + " resistance landed (" + soaksSpentCount + " spent probe(s), " + soaksTriedCount + " failed try(s)). Live res is " + realRes + " and no scheduled pile is inside it - skipping this element instead of farming blind; leftover adventures roll over to later elements.", "red");
                    continue;
                }
                int coveredYield = 0;
                for (int cy = elemPileCounts[elem] - resCoveredTurns; cy < elemPileCounts[elem]; cy++) coveredYield += estimate_payout_gems(elemPiles[elem, cy].dist, elem);
                mineStart = elemPileCounts[elem] - resCoveredTurns;
                farmTurns = (resCoveredTurns < farmTurns) ? resCoveredTurns : farmTurns;
                print("  [Tub FAILURE] No tub granting " + cap_first(elem) + " resistance landed (" + soaksSpentCount + " spent probe(s), " + soaksTriedCount + " failed try(s)). Live res is " + realRes + " but the plan's top pile needs ~" + topReqRes + ". Mining only the " + resCoveredTurns + " tail pile(s) live res covers (~" + coveredYield + " gems est.), hardest-first inside that tail; the rest of the allocation rolls over to later elements.", "red");
            }
            // ADR 30: the "already covers the top pile" claim is only true when
            // realRes >= topReqRes; unguarded, it printed a false reassurance
            // after every Tub FAILURE tail demotion (2026-12-25 run: "live res
            // 33 already covers the plan's top pile (~51 res needed)").
            if (tubTurns > 0 && !buffLanded && realRes >= topReqRes) {
                print("  [Tub Note] No granting tub landed (spent probes: " + soaksSpentCount + "), but live res " + realRes + " already covers the plan's top pile (~" + topReqRes + " res needed) - continuing without a soak.", "orange");
            }

            if (!isRollover) totalTurnsPlanned += (tubTurns + farmTurns);

        int minedCount = 0;
            int rejectedCount = 0;
            int spentCount = 0;
            int spentSharedHits = 0;
            boolean emergencyTubTried = false;

            for (int pIdx = mineStart; pIdx < elemPileCounts[elem] && minedCount < farmTurns; pIdx++) {
                if (my_adventures() <= 0) break;
                checkStop("mining " + cap_first(elem) + " piles");
                if (STOP_REQUESTED) break;

                LabyNode targetPile = elemPiles[elem, pIdx];
                int gemsBefore = item_amount(GEM_ITEM_MAP[elem]);
                int status = claim_poi(targetPile.actionUrl, targetPile.name, debugMode, targetPile.x, targetPile.y, "pile");

                if (status == 1) {
                    minedCount += 1;
                    // TRUE landed yield (item_amount delta), not the projection:
                    // the [n/N] line shows what the map actually paid, so a yield
                    // collapse is visible the pile it happened on instead of at
                    // the element summary.
                    int gained = item_amount(GEM_ITEM_MAP[elem]) - gemsBefore;
                    RUN_ACTUAL_GEMS[elem] += gained;
                    RUN_ACTUAL_COUNT[elem] += 1;
                    print("  [" + minedCount + "/" + farmTurns + "] Mined " + targetPile.name + " at (" + targetPile.x + ", " + targetPile.y + ") (+" + gained + " gems)");
                } else if (status == 2) {
                    spentCount += 1;
                    // Churn telemetry: was this spent tile ALREADY listed in the
                    // feed's spentshared key? The 2026-12-25 run hit ~40 such
                    // piles per element (zero-adventure fetches, one per stale
                    // list entry). The scan-time cross-check tested OUR ledger
                    // locations (0/116 matched) - the wrong population if
                    // spentshared tracks OTHER players' spends; these hits
                    // answer that directly. Tile encoding matches
                    // scan_labyrinth (N=1333, C=666).
                    int spentTileIdx = (targetPile.x + 666) + (targetPile.y + 666) * 1333;
                    if (sharedSpentTiles contains spentTileIdx) spentSharedHits += 1;
                    if (debugMode) {
                        print("  [DEBUG] spent pile at (" + targetPile.x + ", " + targetPile.y + ") tile " + spentTileIdx + (sharedSpentTiles contains spentTileIdx ? " IS listed in feed spentshared" : " NOT listed in feed spentshared"), "orange");
                    }
                } else if (status == 0) {
                    rejectedCount += 1;
                    // [ResGap] telemetry (ADR 28; ADR 36 true-req amendment):
                    // count EVERY gate (not just the first 3 that print) and
                    // flag the ones whose gap sits inside the +3 that Astral
                    // Shell (+1) and Elemental Saucesphere (+2) cover at zero
                    // adventure cost. ADR 36: the gap is measured against the
                    // TRUE requirement claim_poi parsed from the page
                    // (LAST_GATE_REQ), not the est heuristic - 2026-12-26's
                    // eight sleaze gates ALL had est 36-37 (est gap NEGATIVE
                    // vs live 50, telemetry invisible) but true req 51 (true
                    // gap +1, exactly inside the resBuff band).
                    RUN_RES_GATE_TOTAL += 1;
                    int liveAtGate = get_live_resistance_levels(elem);
                    int trueReq = (LAST_GATE_REQ > 0) ? LAST_GATE_REQ : targetPile.estReqRes;
                    int trueGap = trueReq - liveAtGate;
                    int estGap = targetPile.estReqRes - liveAtGate;
                    int gateGems = estimate_payout_gems(targetPile.dist, elem);
                    if (trueGap > 0 && trueGap <= 3) {
                        RUN_RES_GATE_WITHIN3 += 1;
                        RUN_RES_GATE_GEMS_WITHIN3 += gateGems;
                    }
                    if (rejectedCount <= 3) {
                        string gapNote;
                        if (trueGap > 0 && trueGap <= 3) {
                            gapNote = "true-req gap +" + trueGap + " - inside +3 (Astral Shell + Elemental Saucesphere)";
                        } else if (trueGap > 3) {
                            gapNote = "true-req gap +" + trueGap + " - beyond +3 skill reach";
                        } else {
                            gapNote = "true req " + trueReq + " <= live " + liveAtGate + " - MISMATCH, page disabled anyway";
                        }
                        print("  [Gate] " + targetPile.name + " at (" + targetPile.x + ", " + targetPile.y + ") needs more " + cap_first(elem) + " resistance than your live " + liveAtGate + " (est. value ~" + gateGems + " gems; est " + targetPile.estReqRes + "; " + gapNote + ").", "orange");
                    }
                    // ADR 36 gate recovery, in cost order: (A) the +3 skill
                    // band at ZERO adventures when the TRUE gap is inside it,
                    // then (B) the one-shot emergency tub probe at one
                    // adventure with a TRUE-req needRes. The 2026-12-26 run's
                    // eight gates were ALL +1 true-req gaps (live 50 vs true
                    // 51) that the est-only telemetry scored "reachable".
                    boolean gateRecovered = false;
                    if (trueGap > 0 && trueGap <= 3 && RES_BUFF_ENABLED) {
                        print("  [ResBuff] Gate recovery: true req " + trueReq + " vs live " + liveAtGate + " (gap +" + trueGap + " is inside the +3 band) - casting Astral Shell + Elemental Saucesphere (0 adventures)...", "orange");
                        ensureResBuffs();
                        int liveAfterBuff = get_live_resistance_levels(elem);
                        if (liveAfterBuff >= trueReq) {
                            print("  [ResBuff] Live after casting: " + liveAfterBuff + " - gap closed, retrying the pile...", "orange");
                            int gemsBeforeRetry = item_amount(GEM_ITEM_MAP[elem]);
                            int retryStatus = claim_poi(targetPile.actionUrl, targetPile.name, debugMode, targetPile.x, targetPile.y, "pile");
                            if (retryStatus == 1) {
                                minedCount += 1;
                                int gainedRetry = item_amount(GEM_ITEM_MAP[elem]) - gemsBeforeRetry;
                                RUN_ACTUAL_GEMS[elem] += gainedRetry;
                                RUN_ACTUAL_COUNT[elem] += 1;
                                print("  [" + minedCount + "/" + farmTurns + "] Mined " + targetPile.name + " at (" + targetPile.x + ", " + targetPile.y + ") (+" + gainedRetry + " gems) [gate recovered via +3 resBuff]", "green");
                                gateRecovered = true;
                            } else {
                                print("  [ResBuff] Retry after casting returned status " + retryStatus + " - pile still not mineable (game check stricter than the page text?).", "orange");
                            }
                        } else {
                            print("  [ResBuff] Live after casting: " + liveAfterBuff + " - still short of true req " + trueReq + " (cast failed? MP? prerequisites?).", "orange");
                        }
                    }
                    if (!gateRecovered && !emergencyTubTried && elemTubRetryCount[elem] > 0 && my_adventures() > 1 && trueGap > 0) {
                        emergencyTubTried = true;
                        // ADR 36: needRes is built on the TRUE req, not
                        // estReqRes + 1. The est heuristic under-read by 14-15
                        // on 2026-12-26 (est 36-37 vs true 51), so est+1
                        // judged live 50 as "already enough" and the probe
                        // loop broke out without probing a single candidate.
                        int needRes = trueReq + 1;
                        int eProbes = 0;
                        for (int ec = 0; ec < elemTubRetryCount[elem]; ec++) {
                            if (get_live_resistance_levels(elem) >= needRes) break;
                            if (my_adventures() <= 1) break;
                            checkStop("emergency tub-probing for " + cap_first(elem));
                            if (STOP_REQUESTED) break;
                            LabyNode refreshTub = elemTubRetry[elem, ec];
                            if (tubsSoakedThisRun contains (refreshTub.x + "," + refreshTub.y)) continue;
                            if (active_turns_for_tub_type(refreshTub.element) >= 10) continue; // this tub type already buffed
                            eProbes += 1;
                            print("  [Need More Res] Probing " + refreshTub.name + " at (" + refreshTub.x + ", " + refreshTub.y + ") (true req " + trueReq + ", need live > " + needRes + ")...", "orange");
                            int advBeforeProbe = my_adventures();
                            int soakStatus = claim_poi(refreshTub.actionUrl, refreshTub.name, debugMode, refreshTub.x, refreshTub.y, "tub");
                            int probeCost = advBeforeProbe - my_adventures();
                            tubsSoakedThisRun[refreshTub.x + "," + refreshTub.y] = true;
                            if (soakStatus == 2) {
                                print("  [Tub Spent] " + refreshTub.name + " already used today (visit cost " + probeCost + " adventure(s)) - probing the next candidate. Evidence: " + LAST_SPENT_EVIDENCE, "orange");
                            } else if (soakStatus != 1) {
                                print("  [Tub Fail] Soaking " + refreshTub.name + " returned status " + soakStatus + " (visit cost " + probeCost + " adventure(s)) - probing the next candidate.", "red");
                            }
                        }
                        int liveAfterProbe = get_live_resistance_levels(elem);
                        print("  [Live] New " + cap_first(elem) + " Resistance Levels after " + eProbes + " emergency tub probe(s): " + liveAfterProbe + " (need > " + needRes + ")", "blue");
                        if (liveAfterProbe >= needRes) {
                            int gemsBeforeRetry = item_amount(GEM_ITEM_MAP[elem]);
                            int retryStatus = claim_poi(targetPile.actionUrl, targetPile.name, debugMode, targetPile.x, targetPile.y, "pile");
                            if (retryStatus == 1) {
                                minedCount += 1;
                                int gainedRetry = item_amount(GEM_ITEM_MAP[elem]) - gemsBeforeRetry;
                                RUN_ACTUAL_GEMS[elem] += gainedRetry;
                                RUN_ACTUAL_COUNT[elem] += 1;
                                print("  [" + minedCount + "/" + farmTurns + "] Mined " + targetPile.name + " at (" + targetPile.x + ", " + targetPile.y + ") (+" + gainedRetry + " gems) [gate recovered via emergency tub]", "green");
                                gateRecovered = true;
                            } else {
                                print("  [Need More Res] Retry returned status " + retryStatus + " - pile still not mineable at live " + liveAfterProbe + ".", "orange");
                            }
                        }
                    }
                    if (!gateRecovered) {
                        print("  [Gate] verdict: (" + targetPile.x + ", " + targetPile.y + ") still gated - live " + get_live_resistance_levels(elem) + " vs true req " + trueReq + ((trueGap > 3) ? " (gap beyond +3 skill reach)" : "") + ". Recorded in the ledger as gated; the plan re-runs with the true req next time.", "orange");
                    }
                }
            }

            if (RUN_ACTUAL_COUNT contains elem && RUN_ACTUAL_COUNT[elem] > 0) {
                print("  [Actual] " + cap_first(elem) + ": ~" + RUN_ACTUAL_GEMS[elem] + " gems landed across " + RUN_ACTUAL_COUNT[elem] + " mined pile(s) (avg ~" + (RUN_ACTUAL_GEMS[elem] / RUN_ACTUAL_COUNT[elem]) + ") vs projected ~" + estElemYield + ".", "blue");
            }
            if (rejectedCount > 0) {
                print("  Summary: skipped " + rejectedCount + " pile(s) gated by " + cap_first(elem) + " resistance (live: " + get_live_resistance_levels(elem) + "). Gated piles are NOT spent - they remain available for future runs once your resistance is high enough.", "orange");
            }
            if (spentCount > 0) {
                print("  Summary: " + spentCount + " pile(s) were already claimed today but the feed still listed them as unspent; they are now in today's visit ledger so future runs skip them automatically." + ((spentSharedHits > 0) ? (" " + spentSharedHits + "/" + spentCount + " of them WERE already listed in the feed's spentshared key - the scan-time cross-check tested the wrong population (our own ledger locations), so a spentshared-membership merge filter is warranted.") : ""), "orange");
            }
            if (minedCount < farmTurns && my_adventures() > 0 && !STOP_REQUESTED && (spentCount + rejectedCount) > 0) {
                // The element did NOT stop early and was NOT starved - its list
                // simply ran dry: the feed cannot see spent state (only a visit
                // reveals it, at 0 adventure cost), so a heavily farmed map can
                // schedule a supply that mostly does not exist. Name it, and
                // point the unmined allocation at the leftover sweep instead of
                // letting it look like an execution failure (the 2026-12-23
                // third run's hot element: 92 scheduled, 18 minable, 145 spent).
                print("  [List Dry] Scheduled " + farmTurns + " pile(s) but mined " + minedCount + ": " + spentCount + " were already claimed today (the feed cannot see spent state - only the visit reveals it, at 0 adventure cost) and " + rejectedCount + " gated by resistance. The element's unmined allocation rolls to the leftover sweep, not to the void.", "orange");
            }
        }
    }

    // Leftover sweep (ADR 25): every element has had its turn; whatever
    // adventures remain would otherwise evaporate. The 2026-12-23 third run
    // stranded 82 of 201 exactly this way: stench forfeited 91 turns (both
    // granting tubs spent), spooky/hot absorbed 48+43 of them, hot's list ran
    // dry (145 of 163 scheduled piles already claimed), sleaze's tub failed,
    // and cold had ZERO above-floor piles - all 53 of its remaining piles paid
    // below the floor, so no later element could take the rest. ADR 25 made
    // the sweep ignore the floor ("an unspent adventure earns 0 gems"); ADR
    // 26 amended that: the sweep floor DEFAULTS TO FOLLOWING minGemsPerTurn,
    // because the 2026-12-23 fourth run showed the floor-ignoring sweep ends
    // the run with exactly the scrap tail the floor exists to refuse (30-48
    // gem mines at floor 50) - the metric is gems per adventure, not raw gem
    // total. Set crimbo26Gems_sweepFloor = 0 to restore the old behaviour.
    //
    // Gear-only by design: no tub soaks (by end of a run the granting tubs are
    // usually spent - that is WHY elements failed), and scrap sits near origin
    // (payout < floor implies low dist implies low estReqRes), so unbuffed
    // gear covers it. Piles above live resistance are skipped WITHOUT a visit
    // (they stay eligible for future runs); a pile that gates on arrival is
    // ledger-recorded with its true requirement at 0 adventure cost. The stop
    // channel is polled every iteration, like every other adventure loop.
    // Live runs only - the dry run previews the static plan.
    if (!dryRun && my_adventures() > 0) {
        LabyNode[string, int] perElemCands;
        int[string] elemCandCount;
        int[string] elemBestDist;
        int belowFloorCount = 0;

        foreach idx, elem in targetElems {
            // Above-floor piles the element loop never reached (budget, list
            // exhaustion) plus the below-floor scrap. ledgerExcluded drops
            // everything mined/spent/soaked today, including discoveries made
            // earlier in THIS run, so no pile is visited twice. The sweep
            // floor (ADR 26) refuses what the plan's floor refuses - by
            // default it IS minGemsPerTurn, so scrap can never re-enter
            // through the back door (the 2026-12-23 fourth run mined 30-48
            // gem scrap at floor 50 exactly this way).
            LabyNode[int] blk;
            int c = 0;
            for (int sp = 0; sp < elemPileCounts[elem]; sp++) {
                LabyNode cand = elemPiles[elem, sp];
                if (ledgerExcluded(cand.x, cand.y)) continue;
                if (estimate_payout_gems(cand.dist, elem) < sweepFloor) { belowFloorCount += 1; continue; }
                blk[c] = cand;
                c += 1;
                if (cand.dist > elemBestDist[elem]) elemBestDist[elem] = cand.dist;
            }
            for (int sp = 0; sp < ELEM_SCRAP_COUNT[elem]; sp++) {
                LabyNode cand = ELEM_SCRAP[elem, sp];
                if (ledgerExcluded(cand.x, cand.y)) continue;
                if (estimate_payout_gems(cand.dist, elem) < sweepFloor) { belowFloorCount += 1; continue; }
                blk[c] = cand;
                c += 1;
                if (cand.dist > elemBestDist[elem]) elemBestDist[elem] = cand.dist;
            }
            if (c > 0) sort blk by -value.dist;
            perElemCands[elem] = blk;
            elemCandCount[elem] = c;
        }

        // Per-element BLOCKS, richest block first (block key = its
        // highest-dist pile), dist-descending within a block. The sweep is
        // gear-only and every element needs its own resistance gear set, so
        // the walk list must not interleave elements: the old globally
        // dist-sorted list re-maximized equipment on nearly every candidate
        // - including the SILENT already-claimed visits (status 2 prints
        // nothing), which is how the 2026-12-23 fourth run paid ~25
        // maximize calls and ~150 equipment changes for 32 sweep mines.
        // Blocks cap churn at one maximize per element actually walked
        // (<= 5 total). Trade-off: the sweep no longer mines in strictly
        // global payout order, but blocks are ordered by their best pile,
        // so the richest element still walks first and the loss is bounded.
        string[int] blockOrder;
        boolean[int] blockDone;
        int nBl = count(targetElems);
        for (int bi = 0; bi < nBl; bi++) {
            int bestI = -1;
            int bestD = -1;
            for (int bj = 0; bj < nBl; bj++) {
                if (blockDone[bj]) continue;
                if (elemCandCount[targetElems[bj]] <= 0) continue;
                if (elemBestDist[targetElems[bj]] > bestD) {
                    bestD = elemBestDist[targetElems[bj]];
                    bestI = bj;
                }
            }
            if (bestI < 0) break;
            blockDone[bestI] = true;
            blockOrder[bi] = targetElems[bestI];
        }

        // Flatten the blocks into the walk order: block order first, then
        // dist-descending within each block (estimate_payout_gems is
        // monotonic in dist, so dist-descending IS payout-descending).
        LabyNode[int] sweepCands;
        int sweepCount = 0;
        foreach bi2, bElem in blockOrder {
            for (int bc = 0; bc < elemCandCount[bElem]; bc++) {
                sweepCands[sweepCount] = perElemCands[bElem, bc];
                sweepCount += 1;
            }
        }

        if (sweepCount > 0) {
            int sweepBudget = my_adventures();
            string sweepRefusedNote = "";
            if (belowFloorCount > 0) sweepRefusedNote = " " + belowFloorCount + " below-floor pile(s) were refused by the floor.";
            print("[Leftover Sweep] " + sweepBudget + " adventure(s) remain after every element ran. Sweep floor = " + sweepFloorDesc + ": the sweep walks the best " + sweepCount + " remaining pile(s) at or above it (gear-only, no tub soaks, per-element blocks so equipment changes at most once per element) until adventures run out." + sweepRefusedNote, "orange");
            int sweepMined = 0;
            int sweepSpent = 0;
            int sweepSpentSharedHits = 0;
            int sweepGated = 0;
            int sweepGems = 0;
            int sweepGearSets = 0;
            string sweepLastElem = "";
            for (int scI = 0; scI < sweepCount && my_adventures() > 0; scI++) {
                checkStop("leftover sweep");
                if (STOP_REQUESTED) break;
                LabyNode cand = sweepCands[scI];
                // Element blocks: this fires at most once per element walked
                // (the old dist-interleaved list fired it on nearly every
                // candidate - silent claimed visits included - which is how
                // the 2026-12-23 fourth run paid ~25 maximize calls and ~150
                // equipment changes for 32 sweep mines).
                if (cand.element != sweepLastElem) {
                    maximize(MAX_STRINGS[cand.element], false);
                    sweepLastElem = cand.element;
                    sweepGearSets += 1;
                }
                // ADR 34: keep the +3 MP-only band up BEFORE the live read -
                // both buffs are all-element and numeric_modifier sees them
                // (ADR 29 constraint 4), so sLive below rises by up to +3 and
                // the within-band skips become mines instead of silent skips.
                ensureResBuffs();
                int sBuffMod = 0;
                if (have_effect($effect[Astral Shell]) > 0) sBuffMod += 1;
                if (have_effect($effect[Elemental Saucesphere]) > 0) sBuffMod += 2;
                int sLive = get_live_resistance_levels(cand.element);
                if (cand.estReqRes > sLive) {
                    // [ResGap] telemetry (ADR 28): skips above live resistance
                    // cost 0 adventures but leave est value on the table; flag
                    // the ones inside the +3 skill-buff band.
                    RUN_SWEEP_SKIP_TOTAL += 1; // above live res - stays eligible for future runs
                    int sGap = cand.estReqRes - sLive;
                    int sGems = estimate_payout_gems(cand.dist, cand.element);
                    RUN_SWEEP_SKIP_GEMS += sGems;
                    if (sGap <= 3) {
                        RUN_SWEEP_SKIP_WITHIN3 += 1;
                        RUN_SWEEP_SKIP_GEMS_WITHIN3 += sGems;
                    }
                    continue;
                }
                int gemsBefore = item_amount(GEM_ITEM_MAP[cand.element]);
                int sweepStatus = claim_poi(cand.actionUrl, cand.name, debugMode, cand.x, cand.y, "pile");
                if (sweepStatus == 1) {
                    int gained = item_amount(GEM_ITEM_MAP[cand.element]) - gemsBefore;
                    sweepMined += 1;
                    sweepGems += gained;
                    // ADR 34 attribution: a pile whose est requirement exceeded
                    // the GEAR-ONLY live read (sLive minus the buff contribution)
                    // is buff-enabled - the +3 band turned it from a skip into a
                    // mine. RUN_RESBUFF_MINES feeds the [ResBuff] summary line.
                    if (cand.estReqRes > sLive - sBuffMod) RUN_RESBUFF_MINES += 1;
                    print("  [Sweep " + sweepMined + "] Mined " + cand.name + " at (" + cand.x + ", " + cand.y + ") +" + gained + " gems (" + cand.element + ")");
                } else if (sweepStatus == 2) {
                    sweepSpent += 1;
                    // ADR 34: mirror of the main loop's churn telemetry - the
                    // 2026-12-25 fifth run burned 413 zero-adv sweep fetches on
                    // already-claimed piles; this answers whether the feed's
                    // spentshared key could pre-filter them at scan time. Tile
                    // encoding matches scan_labyrinth (N=1333, C=666).
                    int spentTileIdx = (cand.x + 666) + (cand.y + 666) * 1333;
                    if (sharedSpentTiles contains spentTileIdx) sweepSpentSharedHits += 1;
                    if (debugMode) {
                        print("  [DEBUG] sweep spent pile at (" + cand.x + ", " + cand.y + ") tile " + spentTileIdx + (sharedSpentTiles contains spentTileIdx ? " IS listed in feed spentshared" : " NOT listed in feed spentshared"), "orange");
                    }
                } else if (sweepStatus == 0) {
                    sweepGated += 1; // true requirement recorded in the ledger, 0 adv cost
                    // ADR 36 audit trail: the sweep used to count these SILENTLY,
                    // so a run could end with "N gated" and zero evidence (the
                    // 2026-12-27 run: 26 sweep gates, no output). The sweep only
                    // visits a candidate when estReqRes <= sLive (buff-inclusive),
                    // so a gate here means the TRUE req parsed from the page
                    // (LAST_GATE_REQ, published unconditionally by claim_poi's
                    // gate branch - 0 when the page text carried no parseable
                    // number) beat the read - UNLESS the page req is <= sLive,
                    // which is the MISMATCH case (live >= req yet the page
                    // disabled anyway): the strict-greater evidence ADR 26/30
                    // deferred to the field, collected at 0 adventure cost.
                    // claim_poi's own MISMATCH note is debug-only; this is
                    // always-on, first 3 only, mirroring the walk's [Gate] lines.
                    if (sweepGated <= 3) {
                        int gateTrueReq = (LAST_GATE_REQ > 0) ? LAST_GATE_REQ : cand.estReqRes;
                        print("  [Sweep Gate] " + cand.name + " at (" + cand.x + ", " + cand.y + ") gated on arrival - page true req " + gateTrueReq + " vs buff-inclusive live " + sLive + " (est " + cand.estReqRes + ")" + ((LAST_GATE_REQ > 0 && LAST_GATE_REQ <= sLive) ? " - MISMATCH: live >= req yet the page disabled (strict-greater check evidence)" : " - est under-read the true req; 0-adv ledger record, stays eligible for future runs") + ".", "orange");
                    }
                }
            }
            string sweepSkipNote = "";
            if (RUN_SWEEP_SKIP_TOTAL > 0) {
                sweepSkipNote = " (" + RUN_SWEEP_SKIP_GEMS + " est gems left on the table";
                if (RUN_SWEEP_SKIP_WITHIN3 > 0) {
                    // With casts landed, a within-+3 skip is BEYOND even the
                    // buff band (tub territory); with no cast landing, it is
                    // the castable band the knob exists for. Name which.
                    if (RUN_RESBUFF_CASTS > 0) {
                        sweepSkipNote += ", " + RUN_SWEEP_SKIP_WITHIN3 + " within +3 of live - BEYOND the +3 buff band (tub territory)";
                    } else {
                        sweepSkipNote += ", " + RUN_SWEEP_SKIP_WITHIN3 + " within +3 of Astral Shell + Elemental Saucesphere reach (~" + RUN_SWEEP_SKIP_GEMS_WITHIN3 + " gems)";
                    }
                }
                sweepSkipNote += ")";
            }
            string sweepSpentNote = "";
            if (sweepSpent > 0 && sweepSpentSharedHits > 0) {
                sweepSpentNote = " (" + sweepSpentSharedHits + "/" + sweepSpent + " of them WERE already listed in the feed's spentshared key - a scan-time membership filter is warranted)";
            }
            print("[Leftover Sweep] Spent " + (sweepBudget - my_adventures()) + " of " + sweepBudget + " adventure(s) across " + sweepGearSets + " gear set(s): mined " + sweepMined + " pile(s) for ~" + sweepGems + " gems; " + sweepSpent + " already claimed" + sweepSpentNote + ", " + sweepGated + " gated, " + RUN_SWEEP_SKIP_TOTAL + " above live resistance (left for future runs)" + sweepSkipNote + ".", "blue");
            // ADR 34 [ResBuff] summary: what the +3 band cost and bought.
            if (RES_BUFF_ENABLED) {
                string resBuffNote;
                if (RUN_RESBUFF_CASTS == 0) resBuffNote = " - no cast was needed (buffs already up when the sweep started, or unavailable: see the [ResBuff] notes above)";
                else resBuffNote = "";
                string resBuffColor;
                if (RUN_RESBUFF_CASTS > 0 || RUN_RESBUFF_MINES > 0) resBuffColor = "blue";
                else resBuffColor = "orange";
                print("[ResBuff] " + RUN_RESBUFF_CASTS + " cast(s) (~" + RUN_RESBUFF_MP + " MP), " + RUN_RESBUFF_MINES + " sweep pile(s) mined that gear-only live resistance could not reach" + resBuffNote + ".", resBuffColor);
            } else if (RUN_SWEEP_SKIP_WITHIN3 > 0) {
                print("[ResBuff] knob OFF - " + RUN_SWEEP_SKIP_WITHIN3 + " skipped pile(s) (~" + RUN_SWEEP_SKIP_GEMS_WITHIN3 + " est gems) sat inside the +3 Astral Shell + Elemental Saucesphere band; set _crimbo26Gems_resBuff = true to cast them.", "orange");
            }
        } else if (belowFloorCount > 0) {
            // The sweep's entire supply sits below its floor: refuse it rather
            // than end the run with a scrap tail (ADR 22/26 - the metric is
            // gems per adventure, not raw gem total). Name the escape knob.
            print("[Leftover Sweep] " + my_adventures() + " adventure(s) remain, but all " + belowFloorCount + " remaining candidate pile(s) pay below the sweep floor (" + sweepFloorDesc + ") - left unspent rather than mined as scrap. An unspent adventure earns 0 gems HERE but costs nothing elsewhere; to mine the scrap anyway (more raw gems, more adventures spent, lower gems-per-adventure): set crimbo26Gems_sweepFloor = 0.", "orange");
        }
    }

    print("=========================================", "blue");
    print("Total Turns Planned: " + totalTurnsPlanned + " / " + advBudget + " | Total Estimated Gems: ~" + totalEstimatedGems, "blue");
    if (!dryRun) {
        // Utilization line: the plan is a ceiling, not a target - what matters
        // to the user is how much of the budget actually left the pocket after
        // every reallocation path (rollover, sweep) had run.
        int leftoverAdvs = my_adventures();
        int spentAdvs = advBudget - leftoverAdvs;
        if (spentAdvs < 0) spentAdvs = 0;
        if (leftoverAdvs > 0) {
            print("Adventures Spent: " + spentAdvs + " / " + advBudget + " | Leftover: " + leftoverAdvs + " (nothing left to mine at your floors - the map is mined out, or the remaining piles pay below minGemsPerTurn/sweepFloor and the sweep refused them; see the [Leftover Sweep] lines)", "orange");
        } else {
            print("Adventures Spent: " + spentAdvs + " / " + advBudget + " - fully utilized.", "green");
        }
    }

    if (!dryRun) {
        // [ResGap] line (ADR 28, reworded by ADR 34, amended by ADR 36): the
        // two within-+3 counters measure DIFFERENT things and must not be
        // conflated. The walk counts gates by TRUE req vs live (the page's own
        // "requires N" text, published as LAST_GATE_REQ). The sweep skips are
        // EST-based against the BUFF-INCLUSIVE live read (ensureResBuffs runs
        // before the read, ADR 34), so once casts have landed a within-+3
        // sweep skip is BEYOND the cast band - est under-reads true req by
        // 14-15 - i.e. tub territory, the same distinction the sweep summary
        // line draws. The old single "est gap <= +3 ... knob was off / MP ran
        // short" sentence contradicted that summary whenever casts landed
        // (2026-12-27 run: "134 within +3 ... the knob was off" with the knob
        // ON and 5 casts landed).
        int resGapAll = RUN_RES_GATE_TOTAL + RUN_SWEEP_SKIP_TOTAL;
        int resGapWithin3 = RUN_RES_GATE_WITHIN3 + RUN_SWEEP_SKIP_WITHIN3;
        string resGapLine;
        if (resGapAll == 0) {
            resGapLine = "[ResGap] No resistance-binding gates or skips this run - live resistance never capped the walk, so skill res buffs (Astral Shell +1, Elemental Saucesphere +2) would have added nothing.";
        } else {
            string resGapClause = "";
            if (RUN_RES_GATE_WITHIN3 > 0) {
                resGapClause += RUN_RES_GATE_WITHIN3 + " element gate(s) had a TRUE-req gap <= +3 - the walk's resBuff ladder casts + retries those at 0 adventures";
            }
            if (RUN_SWEEP_SKIP_WITHIN3 > 0) {
                if (resGapClause != "") resGapClause += "; ";
                if (RUN_RESBUFF_CASTS > 0) {
                    resGapClause += RUN_SWEEP_SKIP_WITHIN3 + " sweep skip(s) sat within +3 of the BUFF-INCLUSIVE live read - casts already landed, so that is BEYOND the cast band (est under-reads true req by 14-15): tub territory, not cast territory";
                } else {
                    resGapClause += RUN_SWEEP_SKIP_WITHIN3 + " sweep skip(s) sat inside the +3 band but no cast ever landed on them (~" + RUN_SWEEP_SKIP_GEMS_WITHIN3 + " est gems) - the knob was off, a prerequisite was missing, or MP ran short; the [ResBuff] lines say which";
                }
            }
            resGapLine = "[ResGap] Resistance-binding events: " + resGapAll + " (element gates " + RUN_RES_GATE_TOTAL + " counted by TRUE req; sweep skips " + RUN_SWEEP_SKIP_TOTAL + " counted by est vs buff-inclusive live)" + ((resGapClause != "") ? "; " + resGapClause : "") + ".";
        }
        if (resGapWithin3 > 0) {
            print(resGapLine, "orange");
        } else {
            print(resGapLine, "blue");
        }
    }

    if (!dryRun) {
        int[string] endGems = snapshot_gem_inventory();
        int totalActualEarned = 0;
        int[string] runEarned;
        print("=== Actual Hell Gems Earned This Run ===", "green");
        foreach idx, elem in targetElems {
            item gemIt = GEM_ITEM_MAP[elem];
            int earned = endGems[elem] - startGems[elem];
            runEarned[elem] = earned;
            if (earned > 0) {
                totalActualEarned += earned;
                print("  " + cap_first(elem) + " (" + gemIt + "): +" + earned + " (Total in bag: " + endGems[elem] + ")");
            }
        }
        print("Total Actual Gems Earned: " + totalActualEarned, "green");

        // Daily accumulator (ADR 35): merge this run's per-element bag deltas
        // into a _-prefixed (KoLmafia daily, cleared by resetDailies at
        // rollover) property, so a day with several script runs reports BOTH
        // this run and the running total since the last reset. Scope: runs of
        // THIS script only - gems earned manually between runs are invisible
        // to it (the "Total in bag" lines stay the absolute truth). Manual
        // reset if ever needed: set _crimbo26GemsDayGems = ''
        string dayRaw = get_property(DAYGEMS_PROP);
        int[string] dayPrev;
        if (dayRaw != "") {
            string[int] dayParts = split_string(dayRaw, ",");
            foreach di, dpart in dayParts {
                int dEq = index_of(dpart, "=");
                if (dEq > 0) {
                    string dElem = to_lower_case(substring(dpart, 0, dEq));
                    if (dElem == "hot" || dElem == "cold" || dElem == "spooky" || dElem == "stench" || dElem == "sleaze") {
                        dayPrev[dElem] = to_int(substring(dpart, dEq + 1));
                    }
                }
            }
        }
        int[string] daySum;
        boolean[string] elemSeen;
        foreach idx, elem in targetElems {
            elemSeen[elem] = true;
            int prevHere = 0;
            if (dayPrev contains elem) {
                prevHere = dayPrev[elem];
            }
            daySum[elem] = runEarned[elem] + prevHere;
        }
        foreach dElem2, dVal2 in dayPrev {
            if (!(elemSeen contains dElem2)) {
                daySum[dElem2] = dVal2;
            }
        }
        string dayOut = "";
        int dayTotal = 0;
        print("=== Hell Gems Earned Today (this script, all runs since rollover) ===", "green");
        string[int] reportOrder;
        reportOrder[0] = "hot";
        reportOrder[1] = "cold";
        reportOrder[2] = "spooky";
        reportOrder[3] = "stench";
        reportOrder[4] = "sleaze";
        for (int ri = 0; ri < count(reportOrder); ri++) {
            string rE = reportOrder[ri];
            int sumHere = 0;
            if (daySum contains rE) {
                sumHere = daySum[rE];
            }
            if (sumHere <= 0) {
                continue;
            }
            dayTotal += sumHere;
            if (dayOut != "") {
                dayOut = dayOut + ",";
            }
            dayOut = dayOut + rE + "=" + sumHere;
            int runHere = 0;
            if (runEarned contains rE) {
                runHere = runEarned[rE];
            }
            string runNote;
            if (runHere > 0) {
                runNote = " (this run +" + runHere + ")";
            } else {
                runNote = " (0 this run)";
            }
            print("  " + cap_first(rE) + " (" + GEM_ITEM_MAP[rE] + "): +" + sumHere + " today" + runNote + " (Total in bag: " + endGems[rE] + ")");
        }
        if (dayRaw == "") {
            print("  (First run of the day - today's total equals this run's.)", "blue");
        }
        print("Total Gems Earned Today: " + dayTotal + " (this run: " + totalActualEarned + ")", "green");
        set_property(DAYGEMS_PROP, dayOut);
    }
}

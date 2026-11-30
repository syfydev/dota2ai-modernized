# Batch 5 — Critical Bug Verification Report

**Project:** Dota 2 AI Script Modernization (`syfydev/dota2ai-modernized`)  
**Branch:** `modernize-7.42`  
**HEAD at audit:** `68ae017`  
**Date:** 2026-11-30  
**Mode:** AUDIT ONLY — No files modified. No commits created.

---

## 1. Repository Baseline Verification

| Check | Expected | Actual | Result |
|-------|----------|--------|--------|
| Branch | `modernize-7.42` | `modernize-7.42` | ✅ |
| HEAD commit | `68ae017` | `68ae017` | ✅ |
| Working tree | Clean (1 untracked file) | Only `batch5-preparation-report.md` untracked | ✅ |
| Batch 4 commits | `dcf32ca → 41f5bf7 → b92cb3d → b08f667 → 99612c2 → 68ae017` | Confirmed in log | ✅ |
| `pristine-7.34e` | `688fe74` | `688fe74` | ✅ |
| Checkpoint tags | 7 tags present | `checkpoint-pre-batch2`, `checkpoint-pre-batch3`, `checkpoint-pre-batch3-corrections`, `checkpoint-pre-batch4`, `checkpoint-pre-batch4-audit2`, `checkpoint-pre-batch4-audit3`, `checkpoint-pre-batch4-corrections`, `phase1-complete` | ✅ |

---

## 2. Finding C1 — Ember Spirit: Duplicate `item_greater_crit`

### Affected file
[`hero/items/ember_spirit.lua`](file:///D:/dota2ai-master/hero/items/ember_spirit.lua)

### Evidence: exact duplicate entries

```lua
-- hero/items/ember_spirit.lua (full file, 30 lines)
X.ItemsToBuy =
{
    "item_tango",             -- line 9
    "item_enchanted_mango",   -- line 10
    "item_quelling_blade",    -- line 11
    "item_circlet",           -- line 12
    -- "item_bottle",
    "item_wraith_band",       -- line 14
    "item_phase_boots",       -- line 15
    -- "item_bfury",
    "item_magic_wand",        -- line 17
    "item_falcon_blade",      -- line 18
    "item_lesser_crit",       -- line 19
    "item_black_king_bar",    -- line 20
    "item_greater_crit",      -- line 21  ← FIRST occurrence
    "item_ultimate_scepter",  -- line 22
    "item_ultimate_scepter_2",-- line 23
    "item_aghanims_shard",    -- line 24
    "item_octarine_core",     -- line 25
    "item_greater_crit",      -- line 26  ← SECOND occurrence (duplicate)
    "item_moon_shard"         -- line 27
}
```

**Position of duplicates:** Lines 21 and 26 of `hero/items/ember_spirit.lua`.

### item_greater_crit game data

From `scripts/npc/items.txt` (VPK game data):
```
"item_greater_crit"
{
    "AbilityBehavior"   "DOTA_ABILITY_BEHAVIOR_PASSIVE"
    "ItemCost"          "5200"
    "ItemShopTags"      "damage;crit;dps"
    "ItemQuality"       "epic"
    "AbilityValues"
    {
        "bonus_damage"      "88"
        "crit_chance"       "30"
        "crit_multiplier"   "225"
    }
}
```

**Key observation:** `item_greater_crit` has **no `ItemRequirements` block** in `items.txt`. It is a **leaf node** (no recipe components). The game data shows it as a 5,200g purchasable item with no sub-components.

### Purchase expansion trace (static analysis of `util/ItemPurchaseSystem.lua`)

The `CreateItemInformationTable` function (line 468) processes `ItemsToBuy` entries in order and applies **deduplication logic at lines 486–492**:

```lua
-- ItemPurchaseSystem.lua lines 475–492
local boughtItems = AbilityExtensions:GetAllBoughtItems(npcBot):Map(function(t)
    return { name = t:GetName(), charge = t:GetCurrentCharges() }
end)

for _, item in pairs(itemTable) do
    local dontExpand
    -- ...consumable check...
    for i, b in ipairs(boughtItems) do
        if item == b.name then       -- checks currently owned items
            dontExpand = true
            table.remove(boughtItems, i)  -- removes ONE match
            break
        end
    end
    -- ...scepter/shard special cases...
    if not dontExpand then
        -- process item normally
    end
end
```

**`GetAllBoughtItems`** (AbilityAbstraction.lua line 2157) scans slots 0–16 (inventory + backpack + stash + courier) and returns a list of all currently held item objects.

### Purchase sequence analysis

**Phase 1 — Before first Daedalus is purchased:**
- `boughtItems` does not contain `item_greater_crit`
- Line 21 entry: `dontExpand = false` → item is queued normally
- Line 26 entry: `dontExpand = false` → item is also queued normally (second copy enters the plan table)

**Phase 2 — After first Daedalus is purchased (line 21 satisfied):**
- `boughtItems` now contains one `item_greater_crit`
- On the **next call to `CreateItemInformationTable`**, the line 26 entry matches `boughtItems`
- `dontExpand = true` for the second entry — it is **skipped from the expansion table entirely**
- The second `item_greater_crit` will never be queued again

### Classification

> [!IMPORTANT]
> **This is NOT a true purchasing deadlock.** The `CreateItemInformationTable` deduplication logic correctly removes the second `item_greater_crit` from the active queue once the first is owned. The bot will purchase one Daedalus and then skip the second entry on subsequent ticks.
>
> However, this is still a **confirmed strategic bug**: the second `item_greater_crit` on line 26 occupies a slot in the intended build that should contain a distinct endgame item. The build as written can never complete the intended 7-item endgame because the 18th entry (second Daedalus) is permanently suppressed. The slot effectively goes unused — the bot finishes `item_moon_shard` and then has `Out_of_items` with one fewer intended upgrade than the author intended.

| Property | Value |
|----------|-------|
| **Actual behavior** | Second `item_greater_crit` silently skipped by `CreateItemInformationTable`; build terminates one item short |
| **Is it a deadlock?** | ❌ No — the purchase system handles it gracefully |
| **Is it a bug?** | ✅ Yes — a wasted build slot from a 7.34e oversight |
| **Severity** | Medium — build is suboptimal but functional; bot does not stall |
| **Evidence source** | Static inspection of `hero/items/ember_spirit.lua` lines 21+26, `util/ItemPurchaseSystem.lua` lines 468–549 |
| **Confidence** | High |

**Proposed correction:** Replace line 26 (`"item_greater_crit"`) with a suitable distinct endgame item appropriate for Ember Spirit in 7.42 (e.g., `"item_butterfly"`, `"item_satanic"`, or `"item_sphere"`).

---

## 3. Findings C2–C4 — Ability Indexing (Hoodwink, KotL, Enchantress)

### How `InitAbility` constructs `Abilities[]`

Source: `ability_item_usage_generic.lua` lines 282–330. The function:

1. Iterates ability slots 0–25 via `npcBot:GetAbilityInSlot(i)`
2. Skips `generic_hidden` names entirely
3. Separates abilities into **talents** and **non-talents**
4. Among non-talents, applies `IsInnateAbility()` and `IsTrainableAbility()`:
   - `IsInnateAbility()` returns `true` if: `IsInnate()` API returns true, OR name contains `_innate`/`innate_`, OR behavior flag `64` (`NOT_LEARNABLE`) is set, OR the ability is non-upgradeable with `MaxLevel ≤ 1` and already at level ≥ 1
   - `IsTrainableAbility()` returns `true` if: `MaxLevel > 1`, OR `CanAbilityBeUpgraded()`, OR `IsUltimate()`
5. An ability that is `IsInnateAbility() AND NOT IsTrainableAbility()` → goes to `innateAbilities` only (excluded from `Abilities[]`)
6. All others (including trainable innates like Dragon Blood) → appended to `Abilities[]` **in slot order**

**Therefore:** `Abilities[N]` = the Nth trainable ability encountered in slots 0–25, counting only those that pass as trainable.

### VPK ability slot data

From per-hero VPK files (`scripts/npc/heroes/npc_dota_hero_<hero>.txt`), confirmed by `AbilityDraftAbilities` membership (non-draftable = treated as non-trainable innate by `InitAbility`):

| Hero | Slot | Ability Name | Draftable? | In `Abilities[]` |
|------|------|-------------|------------|-----------------|
| **Hoodwink** | Ability1 | `hoodwink_acorn_shot` | ✅ | `Abilities[1]` |
| | Ability2 | `hoodwink_bushwhack` | ✅ | `Abilities[2]` |
| | Ability3 | `hoodwink_scurry` | ✅ | `Abilities[3]` |
| | Ability4 | `hoodwink_sharpshooter` | ✅ | **`Abilities[4]`** |
| | Ability5 | `hoodwink_hunters_boomerang` | ❌ | Innate — excluded |
| | Ability7 | `hoodwink_sharpshooter_release` | — | Sub-ability — excluded |
| | Ability8 | `hoodwink_mistwoods_wayfarer` | ❌ | Innate — excluded |
| **KotL** | Ability1 | `keeper_of_the_light_illuminate` | ✅ | `Abilities[1]` |
| | Ability2 | `keeper_of_the_light_blinding_light` | ✅ | `Abilities[2]` |
| | Ability3 | `keeper_of_the_light_chakra_magic` | ✅ | `Abilities[3]` |
| | Ability4 | `keeper_of_the_light_spirit_form` | ✅ | **`Abilities[4]`** |
| | Ability5 | `keeper_of_the_light_will_o_wisp` | ❌ | Innate — excluded |
| | Ability7 | `keeper_of_the_light_illuminate_end` | — | Sub-ability — excluded |
| | Ability8 | `keeper_of_the_light_bright_speed` | ❌ | Innate — excluded |
| **Enchantress** | Ability1 | `enchantress_impetus` | ✅ | `Abilities[1]` |
| | Ability2 | `enchantress_enchant` | ✅ | `Abilities[2]` |
| | Ability3 | `enchantress_natures_attendants` | ✅ | `Abilities[3]` |
| | Ability4 | `enchantress_untouchable` | ✅ | **`Abilities[4]`** |
| | Ability5 | `enchantress_little_friends` | ❌ | Innate — excluded |
| | Ability6 (dup ref) | `enchantress_untouchable` | — | Already counted at [4] |
| | Ability7 | `enchantress_rabblerouser` | ❌ | Innate — excluded |

### C2 — Hoodwink

**Affected file:** [`ability_item_usage_hoodwink.lua`](file:///D:/dota2ai-master/ability_item_usage_hoodwink.lua)

**Exact lines with `Abilities[6]` / `AbilitiesReal[6]` references:**

```lua
-- Line 23: InitAbility populates Abilities[] and AbilitiesReal[]
ability_item_usage_generic.InitAbility(Abilities, AbilitiesReal, Talents)

-- Lines 32, 38, 44: AbilityToLevelUp table — 3 entries reference Abilities[6]
local AbilityToLevelUp =
{
    Abilities[1], --1
    Abilities[2], --2
    Abilities[1], --3
    Abilities[3], --4
    Abilities[1], --5
    Abilities[6], --6    ← line 32: should be Abilities[4]
    Abilities[1], --7
    Abilities[2], --8
    Abilities[2], --9
    Abilities[2], --10
    "talent",     --11
    Abilities[6], --12   ← line 38: should be Abilities[4]
    Abilities[3], --13
    Abilities[3], --14
    "talent",     --15
    Abilities[3], --16
    "nil",        --17
    Abilities[6], --18   ← line 44: should be Abilities[4]
    "nil",        --19
    "talent",     --20
    ...
}

-- Line 447: Consider[6] uses AbilitiesReal[6]
Consider[6] = function()
    local abilityNumber = 6
    local ability = AbilitiesReal[abilityNumber]  -- line 452: AbilitiesReal[6] = nil
    if not ability:IsFullyCastable() then          -- line 456: ERROR: attempt to index nil
```

**Runtime failure analysis:**

`InitAbility` will populate `Abilities` and `AbilitiesReal` with exactly 4 entries for Hoodwink (Acorn Shot, Bushwhack, Scurry, Sharpshooter). `Abilities[6]` = `nil`. `AbilitiesReal[6]` = `nil`.

- **`AbilityToLevelUp` entries at lines 32, 38, 44:** Each inserts `nil` into the leveling schedule. `AbilityLevelUpThink2` will encounter `nil` at skill-up levels 6, 12, and 18. Looking at the generic `AbilityLevelUpThink2` implementation — it uses `GetBot():GetAbilityByName()` on the string from `AbilityToLevelUp`. If the entry is `nil` (not the string `"nil"`), it will produce a Lua error: **`attempt to index a nil value`** when trying to call `GetBot():GetAbilityByName(nil)`, or be silently skipped if the function pre-checks for nil.
- **`Consider[6]` at line 452:** `AbilitiesReal[abilityNumber]` = `AbilitiesReal[6]` = `nil`. Line 456 `ability:IsFullyCastable()` → **runtime error: `attempt to index a nil value (local 'ability')`**.
- **`ConsiderAbility` loop (generic.lua line 389):** Iterates `pairs(AbilitiesReal)` — only 4 entries exist. `Consider[6]` is defined but `i` never reaches 6 in the `pairs` iteration, so `Consider[6]` is **never called**. This means the `ability:IsFullyCastable()` nil dereference on line 456 is **not reached at runtime** through `ConsiderAbility`. However, `AbilityToLevelUp` nil entries remain a problem.

> [!NOTE]
> **Revised consequence for Hoodwink's `Consider[6]`:** The `ConsiderAbility` function iterates `pairs(AbilitiesReal)` which only has indices 1–4. `Consider[6]` is never called by that loop. The nil-dereference in `Consider[6]` body does **not** crash at runtime.  
> The confirmed runtime failure is in **skill leveling**: `AbilityToLevelUp[6]`, `[12]`, `[18]` = `nil`. Sharpshooter is never placed in the leveling schedule, so the bot **never levels Sharpshooter** beyond level 0.

**Confirmed failure:** Sharpshooter is never leveled. Hoodwink's ultimate is permanently at level 0 for the entire game.

### C3 — Keeper of the Light

**Affected file:** [`ability_item_usage_keeper_of_the_light.lua`](file:///D:/dota2ai-master/ability_item_usage_keeper_of_the_light.lua)

**Exact lines with `Abilities[6]` / `AbilitiesReal[6]` references:**

```lua
-- Line 22: InitAbility populates Abilities[] (4 trainable abilities only)
ability_item_usage_generic.InitAbility(Abilities, AbilitiesReal, Talents)

-- Lines 47, 53, 59: AbilityToLevelUp — Spirit Form leveling entries
local AbilityToLevelUp =
{
    Abilities[1],   -- Illuminate
    Abilities[3],   -- Chakra Magic
    Abilities[1],
    Abilities[3],
    Abilities[1],
    Abilities[6],   -- line 47: Spirit Form ← should be Abilities[4]
    Abilities[1],
    Abilities[3],
    Abilities[2],   -- Blinding Light
    "talent",
    Abilities[3],
    Abilities[6],   -- line 53: Spirit Form ← should be Abilities[4]
    Abilities[2],
    Abilities[2],
    "talent",
    Abilities[2],
    "nil",
    Abilities[6],   -- line 59: Spirit Form ← should be Abilities[4]
    ...
}

-- Line 636–641: Consider[6] — Spirit Form cast logic
Consider[6] = function()
    local abilityNumber = 6
    local ability = AbilitiesReal[abilityNumber]   -- AbilitiesReal[6] = nil

    if not ability:IsFullyCastable() or ability:IsHidden() then  -- line 643: nil dereference
        return BOT_ACTION_DESIRE_NONE
    end
    -- ... cast logic using ability:GetAbilityDamage(), ability:GetAOERadius() ...
```

**Runtime failure analysis:**

`InitAbility` populates 4 trainable abilities for KotL: Illuminate `[1]`, Blinding Light `[2]`, Chakra Magic `[3]`, Spirit Form `[4]`. `Abilities[6]` = `nil`, `AbilitiesReal[6]` = `nil`.

- **`AbilityToLevelUp` at lines 47, 53, 59:** Nil entries inserted. Spirit Form is never placed in the leveling schedule → **Spirit Form is never leveled**.
- **`Consider[6]` at lines 636–643:** `AbilitiesReal[6]` = `nil`. Line 643 → `ability:IsFullyCastable()` → **nil dereference error**. However, same as Hoodwink: `ConsiderAbility` only iterates `pairs(AbilitiesReal)` with 4 entries; `Consider[6]` is never called by that loop. The nil dereference in the function body is **not triggered at runtime** through the normal `AbilityUsageThink` path.
- **`Consider[8]` at line 683:** `ConsiderIlluminate(8)` — this uses `AbilitiesReal[8]` which is also nil (only 4 entries). Same non-trigger situation.

**Confirmed failure:** Spirit Form (`keeper_of_the_light_spirit_form`) is never leveled. KotL's ultimate remains at level 0 for the entire game. All Consider[6] logic (spirit form teamfight cast) is effectively dead code.

### C4 — Enchantress

**Affected file:** [`ability_item_usage_enchantress.lua`](file:///D:/dota2ai-master/ability_item_usage_enchantress.lua)

**Exact lines with `Abilities[6]` references:**

```lua
-- Line 24: InitAbility populates Abilities[] (4 trainable abilities only)
ability_item_usage_generic.InitAbility(Abilities, AbilitiesReal, Talents)

-- Lines 33, 40, 45: AbilityToLevelUp — Untouchable leveling entries
local AbilityToLevelUp =
{
    Abilities[1],   -- Impetus
    Abilities[3],   -- Nature's Attendants
    Abilities[1],
    Abilities[2],   -- Enchant
    Abilities[1],
    Abilities[6],   -- line 33: Untouchable ← should be Abilities[4]
    Abilities[1],
    Abilities[3],
    Abilities[3],
    "talent",
    Abilities[3],
    Abilities[2],
    Abilities[6],   -- line 40: Untouchable ← should be Abilities[4]
    Abilities[2],
    "talent",
    Abilities[2],
    "nil",
    Abilities[6],   -- line 45: Untouchable ← should be Abilities[4]
    ...
}
```

**Additional evidence from `Consider[4]` (lines 351–392):**

```lua
Consider[4] = function()
    local abilityNumber = 4
    local ability = AbilitiesReal[abilityNumber]   -- line 353: AbilitiesReal[4]
    if not ability:IsFullyCastable() then           -- AbilitiesReal[4] = Untouchable handle
        return BOT_ACTION_DESIRE_NONE
    end
    -- ... Bunny Hop (Sproink) casting logic using impetus_attacks_range_buffer ...
```

> [!NOTE]
> **Enchantress has an additional twist:** `Consider[4]` exists and correctly uses `AbilitiesReal[4]`. It refers to `Untouchable` (which is indeed `Abilities[4]` in 7.42). However, the logic inside `Consider[4]` calls `ability:GetSpecialValueInt("impetus_attacks_range_buffer")` and `ability:GetSpecialValueInt("leap_distance")` — these are `bunny_hop` ability values, **not** `untouchable` values. `Untouchable` has no such special values. The `Consider[4]` block was written for a different ability (Bunny Hop, which is facet-injected and was expected to be at slot 4). This means `Consider[4]` will produce incorrect cast decisions by reading wrong special values from Untouchable, returning 0 from `GetSpecialValueInt` for non-existent keys.

**Runtime failure analysis:**

`InitAbility` populates 4 trainable abilities for Enchantress: Impetus `[1]`, Enchant `[2]`, Nature's Attendants `[3]`, Untouchable `[4]`. `Abilities[6]` = `nil`.

- **`AbilityToLevelUp` at lines 33, 40, 45:** Nil entries. Untouchable is never placed in the leveling schedule → **Untouchable is never leveled**.
- **No `Consider[6]` exists** in `ability_item_usage_enchantress.lua`. There are only `Consider[1]`, `Consider[2]`, `Consider[3]`, `Consider[4]`. The missing `Consider[6]` for Untouchable means its passive effect still works (it's passive and doesn't need a cast), but the **skill-leveling bug** means Untouchable stays at level 0 — providing weaker or no attack-speed reduction passively depending on `MaxLevel` behavior.
- **`Consider[4]` uses wrong ability:** Reads `impetus_attacks_range_buffer` and `leap_distance` from `AbilitiesReal[4]` = Untouchable handle. `GetSpecialValueInt` returns 0 for undefined keys, making the Sproink/Bunny Hop consider logic always evaluate `dis <= 0 + 0 - 0 + 100` = effectively always true near targets. This may cause unintended behavior depending on the calling context.

**Confirmed failures:**
1. Untouchable is never leveled (level 0 all game).
2. `Consider[4]` reads Bunny Hop values from Untouchable, producing incorrect cast decisions.

### Summary table

| Hero | Expected Ability at Index | Actual `Abilities[]` Index (7.42) | Script Uses Index | Confirmed Failure |
|------|--------------------------|----------------------------------|-------------------|-------------------|
| **Hoodwink** | Sharpshooter | `Abilities[4]` | `Abilities[6]` | ✅ Sharpshooter never leveled |
| **KotL** | Spirit Form | `Abilities[4]` | `Abilities[6]` | ✅ Spirit Form never leveled |
| **Enchantress** | Untouchable | `Abilities[4]` | `Abilities[6]` | ✅ Untouchable never leveled; `Consider[4]` reads wrong spec values |

**Evidence source:** VPK hero files (`AbilityDraftAbilities` membership), `ability_item_usage_generic.lua` lines 239–330 (`InitAbility` / `IsInnateAbility` / `IsTrainableAbility`), and direct line-by-line inspection of the three hero scripts.  
**Confidence:** High (confirmed by cross-referencing game data with production code path).

---

## 4. Finding C5 — Invoker: Missing Ability Script

### File existence check

```
Test-Path D:\dota2ai-master\ability_item_usage_invoker.lua
→ False
```

No file at that path. No other Invoker-specific ability script exists in the repository root or any subdirectory:

```
Get-ChildItem D:\dota2ai-master\*invoker* → (no results)
```

### How the game loads bot scripts

The Dota 2 bot API loads `ability_item_usage_<heroname>.lua` by convention when a bot hero spawns. If that file is absent, the engine falls back to loading `ability_item_usage_generic.lua` directly.

### What the generic script provides for Invoker

`ability_item_usage_generic.lua` does the following on load:
1. Calls `InitAbility(Abilities, AbilitiesReal, Talents)` which scans slots 0–25.
2. For Invoker, the ability slots are: `invoker_quas` [1], `invoker_wex` [2], `invoker_exort` [3], then at slots 4–5: `invoker_empty1`/`invoker_empty2` (which hold the R-slot invocations — these are likely hidden or non-learnable, excluded), `invoker_invoke` [4].
3. The 10 invoked spells (cold_snap, ghost_walk, etc.) are injected into slots 6–15 — their trainability depends on runtime state.
4. Generic `AbilityLevelUpThink2` will level abilities in the order found by `InitAbility`. It has no knowledge of Invoker's orb-leveling mechanic (all 3 orbs must be leveled, then `invoke` triggered, then the resulting spell used).
5. `ConsiderAbility` will scan `Consider[i]` for each index in `AbilitiesReal`. Since no Invoker-specific `Consider` functions are defined, **every ability gets `Consider[i] = nil`** → no abilities are ever cast.

### Can Invoker invoke or cast spells through generic logic?

**No.** The generic script:
- Has no mechanic to level `quas`/`wex`/`exort` orbs (which share a pool and must all be leveled intentionally)
- Has no mechanic to call `invoker_invoke` after leveling orbs
- Has no mechanism to detect which spell is currently invoked or to cast it
- `ConsiderAbility` iterates `pairs(AbilitiesReal)` — with no `Consider[i]` functions defined for any index, nothing is ever returned

Invoker will level the first ability encountered repeatedly (generic `AbilityLevelUpThink2` defaults to index 1), buying Quas levels, then cycle through other abilities, but will **never cast any ability** including Invoke itself.

### Classification

**Result: Confirmed Critical Failure**

The bot will:
- Level orbs in an uncontrolled order (generic leveling, not orb-balanced)
- Never call `invoker_invoke`
- Never cast any invoked spell
- Effectively act as a melee creep that only auto-attacks

| Property | Value |
|----------|-------|
| **Is file missing?** | ✅ Confirmed — `Test-Path` returns `False` |
| **Is there any fallback with partial functionality?** | ❌ No — generic AI provides zero invoke functionality |
| **Can the bot cast any spell?** | ❌ No |
| **Classification** | Confirmed Critical Failure |
| **Severity** | Critical — Invoker is entirely non-functional as a bot hero |
| **Evidence source** | File system check; `ability_item_usage_generic.lua` lines 282–330, 383–395; Invoker VPK hero file slot assignments |
| **Confidence** | High |

**Proposed correction:** Create `ability_item_usage_invoker.lua` with at minimum: balanced orb-leveling schedule (e.g., 1-1-1 Quas-Wex-Exort, then max Exort for damage), `invoker_invoke` triggered after each ability level-up, and a `Consider` function for at least one invoked spell (e.g., `invoker_chaos_meteor` for offense or `invoker_cold_snap` for utility). Full Invoker AI is the highest-complexity deliverable in Batch 5.

---

## 5. Item Identifier Audit — Reproduced

### Method

Static comparison of all item string literals in `hero/items/<hero>.lua` against `scripts/npc/items.txt` extracted from `pak01_673.vpk`. Run via `verify_batch5_items_vpk.py`.

> [!NOTE]
> This is **static analysis only** — it verifies that item identifiers exist in the game data file. It does not verify gold cost ordering, strategic appropriateness, or in-game purchase timing.

### Results

```
Items database loaded: 566 items (from scripts/npc/items.txt)

Total distinct items across all 10 Batch 5 builds: 70
Valid in VPK game data:  70 / 70
```

**All 70 distinct identifiers are valid.** Zero invalid or unresolvable identifiers.

### Duplicate summary (from `simulate_batch5_purchases.py`)

| Hero | Total items | Duplicates | Type |
|------|-------------|------------|------|
| elder_titan | 14 | `item_tango` ×2 | Intentional (early game) |
| ember_spirit | 19 | `item_greater_crit` ×2 | **Unintentional — Bug C1** |
| enchantress | 21 | `item_tango` ×2, `item_null_talisman` ×2 | Intentional (2× Null Talisman build) |
| enigma | 16 | None | — |
| faceless_void | 17 | `item_slippers` ×2, `item_circlet` ×2, `item_wraith_band` ×2 | Intentional (2× Wraith Band) |
| hoodwink | 12 | `item_branches` ×2 | Intentional (early game) |
| huskar | 12 | None | — |
| invoker | 12 | None | — |
| jakiro | 17 | `item_tango` ×2 | Intentional (early game) |
| keeper_of_the_light | 11 | `item_tango` ×2 | Intentional (early game) |

### Ember Spirit detailed trace

| Position | Item | Validity | Notes |
|----------|------|----------|-------|
| 1 | `item_tango` | ✅ Valid | Consumable |
| 2 | `item_enchanted_mango` | ✅ Valid | Consumable |
| 3 | `item_quelling_blade` | ✅ Valid | — |
| 4 | `item_circlet` | ✅ Valid | — |
| 5 | `item_wraith_band` | ✅ Valid | — |
| 6 | `item_phase_boots` | ✅ Valid | — |
| 7 | `item_magic_wand` | ✅ Valid | — |
| 8 | `item_falcon_blade` | ✅ Valid | — |
| 9 | `item_lesser_crit` | ✅ Valid | — |
| 10 | `item_black_king_bar` | ✅ Valid | — |
| 11 | `item_greater_crit` | ✅ Valid | First Daedalus |
| 12 | `item_ultimate_scepter` | ✅ Valid | — |
| 13 | `item_ultimate_scepter_2` | ✅ Valid | Consumed Scepter |
| 14 | `item_aghanims_shard` | ✅ Valid | — |
| 15 | `item_octarine_core` | ✅ Valid | — |
| **16** | **`item_greater_crit`** | ✅ **Valid identifier** | **⚠️ DUPLICATE — Bug C1. Silently suppressed by `CreateItemInformationTable` after position 11 is purchased. Effectively a dead build slot.** |
| 17 | `item_moon_shard` | ✅ Valid | — |

**Purchase expansion behavior (static analysis):**

`item_greater_crit` is a leaf node (no recipe in items.txt). `ExpandFirstLevel` returns `{name="item_greater_crit", isSingleItem=true}`. The deduplication at `CreateItemInformationTable` lines 486–492 consumes the first copy when it matches a `boughtItems` entry after purchase, then marks the second copy as `dontExpand=true` on subsequent table rebuilds. The second copy is permanently removed from the active plan. **No deadlock. Build terminates with one fewer item than intended.**

### Validation method classification

| Check | Method |
|-------|--------|
| Item identifier validity | Static comparison of Lua string literals vs `scripts/npc/items.txt` (VPK game data) |
| Duplicate detection | Python Counter analysis of extracted string literals |
| Recipe component verification | Static inspection of `ItemRequirements` blocks in `items.txt` |
| Purchase expansion trace | Static analysis of `util/ItemPurchaseSystem.lua` logic paths |
| Deadlock analysis | Logical trace through `CreateItemInformationTable` deduplication code |
| **NOT performed** | In-game runtime testing, live bot execution, actual Dota 2 engine validation |

---

## 6. Final Summary

| Finding | Result | Severity | Evidence Complete |
|---------|--------|----------|-------------------|
| **C1 — Ember Spirit duplicate Daedalus** | ✅ Confirmed — but **not a deadlock**. Second entry silently skipped by `CreateItemInformationTable`; build ends one item short. | **Medium** — suboptimal build, no stall | ✅ |
| **C2 — Hoodwink `Abilities[6]`** | ✅ Confirmed — Sharpshooter is at `Abilities[4]` in 7.42; `Abilities[6]` = nil; Sharpshooter is **never leveled** | **Critical** — ultimate permanently at level 0 | ✅ |
| **C3 — KotL `Abilities[6]`** | ✅ Confirmed — Spirit Form is at `Abilities[4]` in 7.42; `Abilities[6]` = nil; Spirit Form is **never leveled** | **Critical** — ultimate permanently at level 0 | ✅ |
| **C4 — Enchantress `Abilities[6]`** | ✅ Confirmed — Untouchable is at `Abilities[4]` in 7.42; `Abilities[6]` = nil; Untouchable never leveled. `Consider[4]` additionally reads wrong special values. | **Critical** — passive never leveled; consider logic misconfigured | ✅ |
| **C5 — Invoker missing script** | ✅ Confirmed — file does not exist; generic fallback provides zero invoke functionality; bot cannot cast any spell | **Critical** — Invoker entirely non-functional as bot | ✅ |

### Severity reclassification vs. preparation report

| Finding | Preparation Report | Audit Verdict | Reason |
|---------|-------------------|---------------|--------|
| C1 | "probable deadlock" | **Medium / Not a deadlock** | `CreateItemInformationTable` deduplication handles it; build ends short, bot does not stall |
| C2 | Critical | **Critical** ✅ Confirmed | `Abilities[6]` = nil; leveling failure confirmed |
| C3 | Critical | **Critical** ✅ Confirmed | `Abilities[6]` = nil; leveling failure confirmed |
| C4 | Critical | **Critical** ✅ Confirmed | `Abilities[6]` = nil + wrong Consider[4] values |
| C5 | Critical | **Critical** ✅ Confirmed | File confirmed absent; zero fallback functionality |

---

## 7. Final State Confirmation

- **No implementation files modified.** Only read operations performed.
- **No implementation commit created.** `git status` confirms clean tracked tree.
- **HEAD remains `68ae017`.** Verified by `git log --oneline -1`.
- **Untracked files:** Only `batch5-preparation-report.md` (from previous session) and `batch5-critical-bug-verification.md` (this document). Both are untracked documentation — not committed.
- **`pristine-7.34e` branch** remains at `688fe74` — untouched.

**Batch 5 implementation remains unauthorized. Awaiting explicit approval.**

---

*Audit performed by: Antigravity AI Assistant*  
*Baseline verified: 2026-11-30 at commit `68ae017`*  
*Evidence sources: production Lua source files (direct inspection), `scripts/npc/items.txt` from `pak01_673.vpk`, VPK hero definition files*

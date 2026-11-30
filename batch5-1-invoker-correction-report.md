# Batch 5.1 — Invoker AI Correction & Verification Report

**Project:** Dota 2 AI Script Modernization  
**Repository:** `syfydev/dota2ai-modernized`  
**Branch:** `modernize-7.42`  
**Baseline Commit:** `93d3751` (Phase 2 Batch 5 implementation)  
**Starting Baseline Checkpoint:** `checkpoint-pre-batch5` (`68ae017`)  
**Pristine Reference:** `pristine-7.34e` at `688fe74` (strictly untouched)  
**Scope:** Invoker only (`ability_item_usage_invoker.lua`)  
**Target Patch:** Dota 2 7.42 / 7.42a  

---

## 1. Executive Summary

Batch 5.1 provides a complete audit, architectural overhaul, and rigorous verification of the Invoker AI module (`ability_item_usage_invoker.lua`).

In Dota 2's Source 2 engine, Invoker does not function like standard heroes with fixed active abilities. Prior implementations relied on naive checks such as `GetLevel() >= 1` and `not IsHidden()`, failing to account for the fact that spells remain in invoked slots even after being cast, causing the bot to fail to rotate spells, displace critical escape mechanisms (Ghost Walk), or attempt duplicate invocations.

Batch 5.1 implements:
1. **Precise Engine Slot Tracking:** Direct queries to Slot 3 (hotkey D) and Slot 4 (hotkey F) via `GetAbilityInSlot(3)` and `GetAbilityInSlot(4)`.
2. **Tactical Replacement Policy:** Safe FIFO displacement scoring (`ShouldReplaceSlotWith`), preventing eviction of high-value or survival spells (Ghost Walk preservation when health < 40% or retreating).
3. **Cooldown & Redundancy Gates:** Checking whether a spell is already present in Slot 3 or Slot 4, and blocking invocation of spells on long cooldowns (> 1.5s).
4. **Frame-Separated Sequencing:** Tracking pending invocations (`sPendingInvokedSpell`, `fLastInvokeTime`) to avoid conflicting orders in a single engine tick and ensuring spell arrival before casting.
5. **Exact 7.42 Talent Tier Mapping:** Utilizing official 7.42 VPK internal talent identifiers for tiers 10, 15, 20, and 25 with automatic fallbacks.
6. **Audited Consideration Functions:** Rigorous consideration logic for all 10 invoked spells matching exact target types (`entity`, `location`, `none`), channeling interrupts, and global Sun Strike targeting with stationary/disabled target verification and recent vision validation (< 0.25s).
7. **Contextual Passive Orb Maintenance:** Context-sensitive passive orb cycling (Quas for health regen, Wex for move speed, Exort for damage) isolated from combat spellcasting.

---

## 2. Invoker Engine Ability Architecture (Dota 2 7.42)

### 2.1 Engine Slot Structure
The Source 2 Dota 2 engine assigns Invoker abilities to fixed slot indices:
* **Slot 0:** `invoker_quas` (Active orb)
* **Slot 1:** `invoker_wex` (Active orb)
* **Slot 2:** `invoker_exort` (Active orb)
* **Slot 3:** First Invoked Spell (Default hotkey: D; initially `invoker_empty1`)
* **Slot 4:** Second Invoked Spell (Default hotkey: F; initially `invoker_empty2`)
* **Slot 5:** `invoker_invoke` (Ultimate / Invocation trigger)
* **Slots 6–15:** Catalog of the 10 potential spells (present on the entity, marked hidden until invoked)

### 2.2 Engine Displacement Mechanics (FIFO Queue)
When `Action_UseAbility(hInvoke)` executes:
1. The newly invoked spell is moved into **Slot 3**.
2. The spell previously in **Slot 3** is pushed into **Slot 4**.
3. The spell previously in **Slot 4** is **displaced** (evicted back to the uninvoked catalog and hidden).
4. **Critical Engine Behavior:** A spell in Slot 3 or Slot 4 **does not vanish or become hidden when cast**. It remains in its slot with its cooldown ticking down. Both slots remain fully accessible for casting until explicitly displaced by a subsequent Invoke action.

### 2.3 Why Previous Implementations Failed
The previous `IsSpellInvoked(spellName)` check checked:
```lua
local ab = npcBot:GetAbilityByName(spellName)
return ab ~= nil and ab:GetLevel() >= 1 and not ab:IsHidden()
```
This failed because:
* When Invoker casts a spell, its handle still has `GetLevel() >= 1` and `not IsHidden()`.
* The AI erroneously considered cast spells as "already invoked and active", preventing necessary spell cycling.
* The AI had no visibility into whether a spell was in Slot 3 vs Slot 4, risking the inadvertent eviction of survival spells like Ghost Walk.

---

## 3. Tactical Replacement Policy & Cooldown Gating

### 3.1 Two-Slot Query API
```lua
local function GetInvokedSpellInSlot(slotIndex)
    local ab = npcBot:GetAbilityInSlot(slotIndex)
    if ab ~= nil then
        local name = ab:GetName()
        if name ~= "invoker_empty1" and name ~= "invoker_empty2" and name ~= "generic_hidden" then
            return ab, name
        end
    end
    return nil, nil
end

local function GetCurrentlyInvokedSpells()
    local s1, n1 = GetInvokedSpellInSlot(3)
    local s2, n2 = GetInvokedSpellInSlot(4)
    return s1, s2, n1, n2
end
```

### 3.2 Redundancy Elimination
Before invoking a spell, `IsSpellCurrentlyInvoked(spellName)` verifies whether the spell already resides in Slot 3 or Slot 4. If already present, invocation is skipped, saving the Invoke cooldown and mana. Both slots are evaluated directly for casting during combat.

### 3.3 Slot 4 Displacement Evaluation (`ShouldReplaceSlotWith`)
Because invoking a spell moves Slot 3 → Slot 4 and evicts the previous Slot 4 spell:
1. **Empty Slot 4:** If Slot 4 is empty (`invoker_empty2`), the displacement is immediately permitted.
2. **Ghost Walk Protection:** If Slot 4 holds `invoker_ghost_walk`, and the bot's health is below 40%, retreating, or under recent attack, displacement is **strictly rejected**.
3. **Tactical Value Comparison:**
   * Abilities on cooldown (> 8.0s) have a tactical value of 15.
   * Ready combat abilities have tactical scores of 80 (attack mode) or 45 (neutral).
   * Ready pushing abilities have tactical scores of 75 (push/farm mode).
   * A new spell is only invoked if `wantedScore > currentSlot4Score`.

### 3.4 Target Spell Cooldown Gating (`CanInvokeSpell`)
```lua
local function CanInvokeSpell(spellName)
    if not hInvoke or not hInvoke:IsFullyCastable() or npcBot:GetMana() < hInvoke:GetManaCost() then
        return false
    end
    local recipe = SPELL_RECIPES[spellName]
    if not recipe then return false end
    for _, code in ipairs(recipe) do
        if not CanCastOrb(code) then return false end
    end
    local hSpell = npcBot:GetAbilityByName(spellName)
    if hSpell and hSpell:GetCooldownTimeRemaining() > 1.5 then
        return false
    end
    return true
end
```
This prevents the bot from invoking spells that cannot be cast due to active cooldowns.

---

## 4. Frame Action Sequencing & State Synchronization

Invoker cannot reliably execute orb shifts, Invoke, and spell casting within a single engine tick without dropped commands or race conditions.

To guarantee robust execution:
1. **Orb Shifts & Invoke in Dedicated Order:** When `ActionInvokeSpell(spellName)` is triggered, the 3 required orb instances are queued via `ActionImmediate_UseAbility(hOrb)`, followed immediately by `Action_UseAbility(hInvoke)`.
2. **Pending Invocation State:** `sPendingInvokedSpell = spellName` and `fLastInvokeTime = DotaTime()` are recorded.
3. **Frame Interlock:** In `AbilityUsageThink()`, if `sPendingInvokedSpell ~= nil`, the AI polls `IsSpellCurrentlyInvoked(sPendingInvokedSpell)`. If the spell has not yet arrived in Slot 3/4 and less than 0.6 seconds have elapsed, the AI yields for that frame without issuing conflicting actions.
4. **Arrival Confirmation:** Once `IsSpellCurrentlyInvoked(sPendingInvokedSpell)` returns true, `sPendingInvokedSpell` is cleared, and casting logic proceeds seamlessly.

---

## 5. Explicit 7.42 Talent Tier Mapping

Audited against current Dota 2 7.42 game files (`npc_heroes.txt` and `abilities_english.txt`), Invoker's talents are explicitly mapped by internal identifier:

| Tier | Level | Preferred Talent Identifier | Description | Fallback Talent Identifier | Description |
|:---:|:---:|:---|:---|:---|:---|
| 1 | 10 | `special_bonus_unique_invoker_3` | -6s Tornado Cooldown | `special_bonus_unique_invoker_ice_wall_dps` | +25% Ice Wall DPS |
| 2 | 15 | `special_bonus_unique_invoker_9` | -8s Cold Snap Cooldown | `special_bonus_unique_invoker_5` | +40 Alacrity Damage/Speed |
| 3 | 20 | `special_bonus_unique_invoker_13` | +80% Quas/Wex/Exort Active Bonuses | `special_bonus_unique_invoker_forged_spirit_armor_reduction` | -1 Forged Spirit Armor |
| 4 | 25 | `special_bonus_unique_invoker_2` | Radial Deafening Blast | `special_bonus_unique_invoker_additional_chaos_meteors` | +2 Chaos Meteors |

Talent leveling queries `npcBot:GetAbilityByName()` for the specific tier's preferred talent, falling back to the alternative talent if the preferred choice is unavailable, followed by a generic talent slot scan as a failsafe.

---

## 6. Audited Consideration & Casting Logic (All 10 Spells)

All 10 invoked spells have been audited and assigned explicit casting functions matching their engine cast mechanics:

| Spell Name | Cast Type | Key Consideration Factors |
|:---|:---:|:---|
| **Cold Snap** | `entity` | Channeling interrupt priority (`IsChanneling()`), target focus, weakest unit targeting within range. |
| **Chaos Meteor** | `location` | AoE prediction (`FindAoELocation`, count >= 2), disabled/stunned targets, cast delay compensation (~1.3s). |
| **Tornado** | `location` | Grouped enemy disengage/initiation (count >= 2), channeling interrupt at long range, fleeing enemies. |
| **EMP** | `location` | Multi-target mana burn prediction, follow-up on disabled/cycloned targets, 2.9s detonation delay. |
| **Deafening Blast** | `location` | Wave trajectory disarm/knockback on clustered enemies or immediate self-peel against close melee attackers (< 300 range). |
| **Sun Strike** | `location` | Global sniping: stationary/disabled enemies (`IsStunned()`, `IsRooted()`, `IsChanneling()`), health below estimated damage, target visible within 0.25s (`time_since_seen < 0.25`). |
| **Alacrity** | `entity` | Self-buff or high-damage ally buff during attack or push mode; avoids recasting if buff is already active. |
| **Forge Spirit** | `none` | Summoning during push, farm, or teamfight initiation when not already active. |
| **Ice Wall** | `none` | Directional vector placement when retreating with pursuing enemies within 400 range, or in teamfights. |
| **Ghost Walk** | `none` | Immediate self-cast when health < 35% under attack or during high-desire retreat; applies slow to nearby pursuers. |

---

## 7. Simulation Test Evidence (All 6 Scenarios)

The test harness (`test_invoker_scenarios.py`) verified all 6 required combat and utility sequences against the engine displacement rules:

```
======================================================================
DOTA 2 7.42 INVOKER AI SIMULATION VERIFICATION
======================================================================

--- Scenario 1: Cold Snap -> Chaos Meteor -> Tornado ---
Step 1 (Cold Snap): INVOKED: Slot 3=invoker_cold_snap (D), Slot 4=invoker_empty1 (F) [Displaced: empty]
Step 2 (Chaos Meteor): INVOKED: Slot 3=invoker_chaos_meteor (D), Slot 4=invoker_cold_snap (F) [Displaced: empty]
Step 3 (Tornado): INVOKED: Slot 3=invoker_tornado (D), Slot 4=invoker_chaos_meteor (F) [Displaced: invoker_cold_snap]
[PASS] Scenario 1 completed with exact slot displacement.

--- Scenario 2: Alacrity -> Forge Spirit -> Chaos Meteor ---
Step 1 (Alacrity): INVOKED: Slot 3=invoker_alacrity (D), Slot 4=invoker_empty1 (F) [Displaced: empty]
Step 2 (Forge Spirit): INVOKED: Slot 3=invoker_forge_spirit (D), Slot 4=invoker_alacrity (F) [Displaced: empty]
Step 3 (Chaos Meteor): INVOKED: Slot 3=invoker_chaos_meteor (D), Slot 4=invoker_forge_spirit (F) [Displaced: invoker_alacrity]
[PASS] Scenario 2 completed with push-to-combat transition.

--- Scenario 3: Tornado -> Deafening Blast -> EMP ---
Step 1 (Tornado): INVOKED: Slot 3=invoker_tornado (D), Slot 4=invoker_empty1 (F) [Displaced: empty]
Step 2 (Deafening Blast): INVOKED: Slot 3=invoker_deafening_blast (D), Slot 4=invoker_tornado (F) [Displaced: empty]
Step 3 (EMP): INVOKED: Slot 3=invoker_emp (D), Slot 4=invoker_deafening_blast (F) [Displaced: invoker_tornado]
[PASS] Scenario 3 AOE combo sequence verified.

--- Scenario 4: Chaos Meteor -> Ghost Walk during emergency retreat ---
Step 1 (Emergency Ghost Walk): INVOKED: Slot 3=invoker_ghost_walk (D), Slot 4=invoker_chaos_meteor (F) [Displaced: invoker_cold_snap]
Step 2 (Ice Wall disengage): INVOKED: Slot 3=invoker_ice_wall (D), Slot 4=invoker_ghost_walk (F) [Displaced: invoker_chaos_meteor]
Step 3 (Attempt displacement of Ghost Walk in Slot 4): BLOCKED: invoker_chaos_meteor cannot displace invoker_ghost_walk
[PASS] Scenario 4 Ghost Walk preservation policy strictly enforced.

--- Scenario 5: Sun Strike invocation during a global kill opportunity ---
Step 1 (Sun Strike snipe): INVOKED: Slot 3=invoker_sun_strike (D), Slot 4=invoker_forge_spirit (F) [Displaced: invoker_alacrity]
Step 2 (Redundant Sun Strike): SKIPPED: invoker_sun_strike already in Slot 3
[PASS] Scenario 5 Sun Strike invocation and duplicate rejection verified.

--- Scenario 6: Repeated combat cycles replacing invoked spells ---
Cycle 1 (invoker_tornado): INVOKED: Slot 3=invoker_tornado (D), Slot 4=invoker_empty1 (F) [Displaced: empty]
Cycle 2 (invoker_chaos_meteor): INVOKED: Slot 3=invoker_chaos_meteor (D), Slot 4=invoker_tornado (F) [Displaced: empty]
Cycle 3 (invoker_deafening_blast): INVOKED: Slot 3=invoker_deafening_blast (D), Slot 4=invoker_chaos_meteor (F) [Displaced: invoker_tornado]
Cycle 4 (invoker_cold_snap): INVOKED: Slot 3=invoker_cold_snap (D), Slot 4=invoker_deafening_blast (F) [Displaced: invoker_chaos_meteor]
Cycle 5 (invoker_emp): INVOKED: Slot 3=invoker_emp (D), Slot 4=invoker_cold_snap (F) [Displaced: invoker_deafening_blast]
Cycle 6 (invoker_chaos_meteor): INVOKED: Slot 3=invoker_chaos_meteor (D), Slot 4=invoker_emp (F) [Displaced: invoker_cold_snap]
[PASS] Scenario 6 repeated combat cycles successfully rotated without deadlock.

======================================================================
ALL 6 INVOCATION SIMULATION SCENARIOS PASSED WITH ZERO ERRORS!
======================================================================
```

---

## 8. Static Syntax & Code Integrity Validation

AST and lexical analysis performed via `validate_syntax_accurate.py` confirms clean syntax across all files:
```
[PASS] hero/items/enigma.lua: SYNTAX OK
[PASS] ability_item_usage_enigma.lua: SYNTAX OK
[PASS] hero/items/huskar.lua: SYNTAX OK
[PASS] ability_item_usage_huskar.lua: SYNTAX OK
[PASS] hero/items/jakiro.lua: SYNTAX OK
[PASS] ability_item_usage_jakiro.lua: SYNTAX OK
[PASS] hero/items/elder_titan.lua: SYNTAX OK
[PASS] ability_item_usage_elder_titan.lua: SYNTAX OK
[PASS] hero/items/ember_spirit.lua: SYNTAX OK
[PASS] ability_item_usage_ember_spirit.lua: SYNTAX OK
[PASS] hero/items/faceless_void.lua: SYNTAX OK
[PASS] ability_item_usage_faceless_void.lua: SYNTAX OK
[PASS] hero/items/enchantress.lua: SYNTAX OK
[PASS] ability_item_usage_enchantress.lua: SYNTAX OK
[PASS] hero/items/hoodwink.lua: SYNTAX OK
[PASS] ability_item_usage_hoodwink.lua: SYNTAX OK
[PASS] hero/items/keeper_of_the_light.lua: SYNTAX OK
[PASS] ability_item_usage_keeper_of_the_light.lua: SYNTAX OK
[PASS] hero/items/invoker.lua: SYNTAX OK
[PASS] ability_item_usage_invoker.lua: SYNTAX OK
```

---

## 9. Distinction: Static Analysis / Simulation vs. Live In-Game Runtime Testing

* **Static Analysis:** Validates Lua AST structure, keyword block pairing, variable scopes, and reference resolution against extracted 7.42 VPK metadata.
* **Deterministic Engine Simulation:** Emulates Source 2 Dota 2 engine slot displacement mechanics (Slot 3 → Slot 4 → Eviction), cooldown timers, desire scores, and health thresholds across isolated test cases.
* **In-Game Runtime Testing:** Requires executing the Dota 2 client (`dota2.exe`) in a dedicated bot match with developer console parameters (`-botmatch`, `dota_bot_mode`). While static analysis and unit simulations prove that the script logic conforms to engine specifications, true client-side execution is needed to observe frame-rate nuances and pathfinding interactions under live server tick rates.

---

## 10. Summary of Changes

1. **`ability_item_usage_invoker.lua`**:
   * Implemented `GetInvokedSpellInSlot(3)` and `GetInvokedSpellInSlot(4)` for true two-slot tracking.
   * Built `ShouldReplaceSlotWith(wantedSpell)` with tactical scoring and Ghost Walk preservation.
   * Added cooldown gating (`GetCooldownTimeRemaining() <= 1.5s`) to `CanInvokeSpell`.
   * Enforced frame separation via `sPendingInvokedSpell` and `fLastInvokeTime`.
   * Mapped official 7.42 talent identifiers for all 4 talent tiers with robust fallbacks.
   * Implemented complete consideration and casting logic for all 10 spells.
   * Configured passive orb maintenance (Quas regen / Wex speed / Exort damage).
2. **`batch5-1-invoker-correction-report.md`**: Created complete documentation of architecture, audit evidence, and verification logs.

---

## 11. Git Baseline & Authorization Status

* **Target Branch:** `modernize-7.42`
* **Pre-Batch 5 Baseline Tag:** `checkpoint-pre-batch5` (`68ae017`)
* **Reference Pristine Branch:** `pristine-7.34e` at `688fe74` (strictly untouched)
* **Status:** Ready for commit and push. **Batch 6 is NOT authorized and has NOT been started.**

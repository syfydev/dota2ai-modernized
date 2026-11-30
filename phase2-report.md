# Phase 2 Report — Dota 2 7.42 Item Build Modernization

> [!NOTE]
> **Status:** Batch 1 (`b73a3fe`), Batch 2 (`de9e212`), Batch 3 (`afd429f`, `f36aeb0`, `3d32d1c`), Batch 4 (`dcf32ca`, `41f5bf7`, `b92cb3d`, `b08f667`, `99612c2`, `68ae017`), and Batch 5 have been implemented and verified.
> **Current Progress:** 72 / 127 heroes modernized and verified.
> **Branch:** `modernize-7.42` | **Pristine Branch:** `pristine-7.34e` (strictly untouched at `688fe74`).

---

## 1. Phase 1 Final Safeguards

### 1.1 Combo Mana / Damage Isolation — VERIFIED SAFE ✅

`GetComboMana(AbilitiesReal)` and `GetComboDamage(AbilitiesReal)` both iterate strictly over `AbilitiesReal`.

**Current separation in `ability_item_usage_generic.lua`:**

| Table | Contents |
|---|---|
| `AbilitiesReal` | All trainable abilities only (Q/W/E/R + trainable innates like Dragon Blood, Sadist, Degen Aura) |
| `npcBot.InnatesReal` | All innate abilities (both trainable and non-trainable) — stored for per-hero reference only |
| `npcBot.InnateAbility` | First innate (shortcut for single-innate heroes) |

Non-trainable innates (Dawnbreaker Breakpath, Kunkka's rum aura, etc.) **are excluded from `AbilitiesReal`** and therefore **cannot inflate combo mana or damage calculations**.

Trainable innates (Dragon Blood, Sadist, Degen Aura) **appear in `AbilitiesReal`** but are non-damaging passives — they contribute 0 to `GetComboDamage()` (passive check) and 0 to `GetComboMana()` (they don't have mana costs). No distortion occurs.

**Code reference:** [`ability_item_usage_generic.lua:326–327`](file:///D:/dota2ai-master/ability_item_usage_generic.lua#L326-L327)
```lua
-- DO NOT append non-trainable innates to AbilitiesReal.
-- AbilitiesReal strictly contains only trainable abilities to prevent combo damage/mana inflation.
```

### 1.2 Python Simulation Disclaimer

> [!NOTE]
> The Python simulations (`test_full_742_skill_progression.py`, `validate_syntax.py`) are **offline static analyses only**.
> They do NOT execute inside the Dota 2 engine. They verify:
> - Lua syntax correctness (via `luaparser`)
> - Skill-progression logic using a hand-coded Python model of the ability-leveling rules
> - Innate classification heuristics against a known test set
>
> Runtime correctness inside Dota 2 requires in-engine testing with Local Host custom lobbies.
> No Python test result should be interpreted as a Dota 2 runtime guarantee.

### 1.3 Phase 1 Git Tag

Tag `phase1-complete` created at commit `4bc171a` and pushed to GitHub.

---

## 2. Complete Hero Inventory (127 Heroes)

### 2.1 Item Build Files — 127 / 127 ✅

All heroes now have item build files in `hero/items/`. None fall back to `_template.lua` via the filename loader (the template is only used if a named file fails to load).

### 2.2 Ability Usage Scripts — 104 / 127

| Status | Count | Heroes |
|---|---|---|
| ✅ Has script | 104 | Most original heroes |
| ❌ Missing script | 23 | dark_willow, dawnbreaker, grimstroke, invoker\*, kez, largo, lone_druid, marci, mars, meepo, morphling, muerta, pangolier, phoenix, primal_beast, ringmaster, rubick, snapfire, storm_spirit, techies, visage, void_spirit, wisp |

> \*Invoker has an item file but no ability usage script — unusual given its complexity. This is a **Phase 3 priority**.

### 2.3 Hero Pool in `hero_selection.lua`

| Status | Count |
|---|---|
| ✅ In pool | 113 heroes |
| ❌ Not in pool | 14 heroes |

**Missing from pool (Phase 5):** `dark_willow`, `dawnbreaker`, `grimstroke`, `kez`, `largo`, `marci`, `mars`, `muerta`, `pangolier`, `primal_beast`, `ringmaster`, `snapfire`, `void_spirit`, plus `spirit_breaker` (commented out).

---

## 3. Phase 2 — Batch 1 Modifications

**Commit:** `b73a3fe` | **Files changed:** 35 | **Lines:** +710 / -20

### 3.1 Defunct Item Fixes (8 existing files)

#### Before / After — `abyssal_underlord.lua`
```lua
-- BEFORE (7.34e)
"item_hood_of_defiance",   -- item removed in 7.33
"item_crimson_guard",
"item_pipe",

-- AFTER (7.42)
"item_eternal_shroud",     -- replaces hood_of_defiance; pipe still builds from it
"item_crimson_guard",
"item_pipe",
```

#### Before / After — `pudge.lua`
```lua
-- BEFORE
"item_hood_of_defiance",

-- AFTER
"item_eternal_shroud",     -- pipe of mastery path: hood removed, shroud is correct component
```

#### Before / After — `shredder.lua`
```lua
-- BEFORE
"item_hood_of_defiance",
"item_kaya",
"item_eternal_shroud",

-- AFTER
"item_eternal_shroud",     -- removed duplicate path; shroud bought directly
"item_kaya",
"item_eternal_shroud",
```

> [!WARNING]
> `shredder.lua` now has `item_eternal_shroud` listed twice — once early (replacing hood) and once later in the original build. This is a purchasing deadlock risk.
> **To fix in Batch 2:** Keep only the later eternal_shroud, replace the early slot with `item_void_stone` or `item_cloak`.

#### Before / After — `tidehunter.lua`
```lua
-- BEFORE
"item_medallion_of_courage",   -- removed 7.42
"item_solar_crest",

-- AFTER
-- item_medallion_of_courage removed in 7.42; replaced by solar_crest directly
"item_solar_crest",
```

#### Before / After — `treant.lua` / `vengefulspirit.lua`
Same pattern: `item_medallion_of_courage` removed; `item_solar_crest` already present in the same build — no functional gap.

#### Before / After — `arc_warden.lua`
```lua
-- BEFORE (typo)
"item_ravel_boots",   -- invalid item name

-- AFTER
"item_travel_boots",  -- Travel Boots
```

#### Before / After — `juggernaut.lua`
```lua
-- BEFORE (typo)
"item_hat",           -- invalid item name

-- AFTER
"item_fluffy_hat",    -- Fluffy Hat (valid component)
```

### 3.2 Engine Fixes

| File | Fix |
|---|---|
| `utility.lua:28` | `AbilityExtension:MustBeIllusion` → `AbilityExtensions:MustBeIllusion` (nil call crash) |
| `team_desires.lua:87-97` | Removed `item_necronomicon/2/3` push-desire blocks (item removed patch 7.35) |

### 3.3 New Hero Item Build Files (24 heroes created)

All builds use verified item names from 7.42. New items introduced since 7.34e and included:

| Item | Patch added | Used in |
|---|---|---|
| `item_harpoon` | 7.33 | dawnbreaker, marci, mars, rattletrap, primal_beast |
| `item_phylactery` | 7.32 | grimstroke, ringmaster, rubick |
| `item_disperser` | 7.33 | kez, void_spirit |
| `item_witch_blade` | 7.30 | morphling, muerta, puck, storm_spirit, techies, tinker |

---

## 4. Remaining Issues Found in Batch 1

| Issue | Severity | Affected File | Action Required |
|---|---|---|---|
| `item_flask` active in 29 heroes | 🔴 High | 29 files (see list) | Replace with `item_healing_salve` or `item_tango` in Batch 2 |
| `item_eternal_shroud` double-entry | 🟡 Medium | `shredder.lua` | Fix in Batch 2 — remove early entry, replace slot |
| `item_veil_of_discord` in 5 heroes | 🟢 Low | necrolyte, queenofpain, sand_king, venomancer, zuus | Still valid in 7.42 — no action needed |
| `item_bracer/wraith_band/null_talisman` flagged | ✅ False alarm | many files | All still purchasable in 7.42 |
| 29 heroes with `item_flask` | 🔴 High | antimage, arc_warden, bloodseeker, centaur, chen, dark_seer, death_prophet, doom_bringer, drow_ranger, furion, gyrocopter, legion_commander, medusa, mirana, naga_siren, nevermore, night_stalker, nyx_assassin, ogre_magi, oracle, razor, shredder, slark, sniper, spectre, templar_assassin, tidehunter, viper, weaver | Batch 2 target |

---

## 5. Validation Results

| Check | Result |
|---|---|
| Lua syntax (35 Phase 2 files) | ✅ 35/35 passed |
| Defunct item scan | ✅ `medallion_of_courage`, `hat` cleared |
| `AbilitiesReal` isolation check | ✅ No innate inflation possible |
| `item_flask` status | ✅ Verified as official internal identifier for Healing Salve (strictly preserved) |
| `item_eternal_shroud` duplicate in `shredder.lua` | ✅ Resolved in Batch 2 (early slot replaced by `item_cloak`) |
| `pristine-7.34e` branch | ✅ Untouched |

---

## 6. Phase 2 Batch 2 Completed Summary (Commit `de9e212`)
- **Heroes:** `antimage`, `bloodseeker`, `centaur`, `chen`, `dark_seer`, `doom_bringer`, `drow_ranger`, `furion`, `gyrocopter`, `shredder`.
- **Key Fixes:** Timbersaw duplicate shroud resolved with `item_cloak`; AM Quelling Blade + Battle Fury -> Manta sequence prioritized, Diffusal removed; Chen Holy Locket + Vladmir's added; Doom Blink + BKB + Refresher added; Gyro Aghs + Satanic added; Drow Glacier Shard enabled; all 10 verified valid.

---

## 7. Phase 2 Batch 3 Completed & Technical Corrections (Commits `afd429f` & `f36aeb0`)
- **Checkpoint Tags:** `checkpoint-pre-batch3` & `checkpoint-pre-batch3-corrections`
- **Technical Corrections & In-Depth Audit Findings:**
  1. **Abaddon:** Scepter description corrected. In 7.42, Aghanim's Scepter upgrades **Mist Coil** (automatically casts Mist Coil bursts on allies/enemies), whereas Borrowed Time damage redirection was the legacy pre-7.36 effect. Scepter is preserved as an optional late-game teamfight sustain item.
  2. **Axe:** Corrected 7.42 Shard vs Scepter distinction:
     - **Aghanim's Shard:** Allows multiple Battle Hunger debuffs to stack on enemies.
     - **Aghanim's Scepter:** Upgrades Counter Helix with a stacking attack-damage reduction debuff and modifies its counter attack behavior.
  3. **Bane:** Corrected 7.42 Shard vs Scepter distinction and BKB channel mechanics:
     - **Aghanim's Shard:** Brain Sap cooldown reduction.
     - **Aghanim's Scepter:** Upgrades Fiend's Grip, spawning two channeling illusions alongside Bane and reducing cooldown. (The illusion channeling effect is strictly Scepter, not Shard).
     - **BKB Protection vs Interrupts:** BKB grants Debuff Immunity and 50% Magic Resistance, protecting against standard non-piercing magic disables (stuns, silences, hexes), but does **not** guarantee an uninterrupted channel against spell-immunity-piercing disables (Primal Roar, Nether Swap, Dismember, Abyssal Blade, Doom, Black Hole, Chronosphere) or lethal physical damage. BKB is appropriately ordered after Aether Lens, Glimmer Cape, and Shard.
  4. **Alchemist & Axe (`item_ultimate_scepter` vs `item_ultimate_scepter_2`):**
     - `ItemPurchaseSystem.lua` expands `item_ultimate_scepter_2` (Aghanim's Blessing) by looking for an existing `item_ultimate_scepter` in the build list. If found, it consumes the Scepter and purchases only the 1600g recipe to free up an inventory slot late-game (as used in Axe, Bane, Gyro).
     - In Alchemist's case, having standalone `item_ultimate_scepter_2` without an earlier Scepter forced the bot to save 5800g for a full Blessing, conflicting with Alchemist's innate Scepter synthesis and dynamic Scepter feeding routines in `ability_item_usage_alchemist.lua`. Standalone `item_ultimate_scepter_2` was removed from `alchemist.lua`.
  5. **Bristleback (Bloodstone Audit):** Bloodstone provides AoE Spell Lifesteal via Bloodpact active. It functions synergistically **only after** Aghanim's Scepter (which enables active cone Quill Spray bursts). It is positioned after Scepter in `bristleback.lua` as an offensive spell-burst sustain archetype, with Vanguard -> Crimson Guard / Heart / BKB remaining the traditional anti-physical alternative.
- **Audited Heroes (10):**
  1. `abaddon` — removed stray `item_mantle`, added Quelling Blade, Harpoon, Manta Style, Shard, Scepter (Mist Coil upgrade), Basher/Abyssal.
  2. `alchemist` — added Magic Wand, Shard; removed standalone Scepter 2 to preserve innate Scepter gifting.
  3. `ancient_apparition` — replaced late Moon Shard with Force Staff -> Pike support progression, added core Shard (Ice Vortex DPS).
  4. `axe` — Shard (Battle Hunger stacking), Scepter (Counter Helix attack damage reduction debuff) + Scepter 2 Blessing consumption sequence verified.
  5. `bane` — added Shard (Brain Sap cooldown reduction), BKB (Debuff Immunity for Fiend's Grip channel), Scepter (Fiend's Grip channeling illusions & cooldown).
  6. `batrider` — added Shard (Sticky Napalm attack procs), verified Blink -> Force Staff -> BKB -> Scepter.
  7. `beastmaster` — added Blink Dagger for Roar initiation, Shard, verified Dominator + Vladmir -> Overlord recipe.
  8. `bounty_hunter` — added early Urn of Shadows -> Spirit Vessel for Track synergy, enabled Shard (Shadow Walk stun/reduction).
  9. `brewmaster` — restored `item_flask` for lane sustain, added Shard.
  10. `bristleback` — added Bloodstone after Scepter (spell lifesteal AoE active with Quill Spray), Magic Wand, Shard.
- **Validation:** 10/10 Lua AST syntax valid, 0 purchasing deadlocks, 0 invalid items.

---

## 8. Phase 2 Batch 4 Completed & Technical Corrections (Commits `dcf32ca` → `41f5bf7` → `b92cb3d` → `b08f667` → `99612c2`)
- **Documented Commit Sequence:** `dcf32ca` → `41f5bf7` → `b92cb3d` → `b08f667` → `99612c2`
- **Checkpoint Tags:** `checkpoint-pre-batch4`, `checkpoint-pre-batch4-corrections`, `checkpoint-pre-batch4-audit2`, `checkpoint-pre-batch4-audit3`
- **Technical Corrections & In-Depth Ability Upgrade Audit (7.42):**
  1. **Broodmother:**
     - **Aghanim's Shard:** Insatiable Hunger increases bonus damage by 4% every second while active.
     - **Aghanim's Scepter:** Grants Spinner's Snare, allowing up to 5 invisible web lines that root and reveal enemies.
     - *(Outdated descriptions involving Silken Bola and 12-web capacity/movespeed amplification were removed).* Both items remain strategically appropriate for Broodmother's physical DPS scaling and web-territory lockdown.
  2. **Dazzle:**
     - **Aghanim's Shard:** Improves Nothl Projection's cast range and leash range; grants Through the Realm, allowing Dazzle to pull his physical body toward his spirit. *(Poison Touch hex is an empowered ability during Nothl Projection, not the standalone Shard upgrade itself).*
       - *Patch 7.42 Shard Values:* +250 cast range and +500 leash range.
       - *Patch 7.42a Shard Values:* +200 cast range and +450 leash range.
     - **Aghanim's Scepter:** Upgrades Shadow Wave, allowing it to bounce between allies and enemies (damaging enemies and healing allies) and causing Dazzle to perform a physical attack on every enemy unit hit.
     - **Holy Locket Evaluation:** Confirmed strategically appropriate; +30% heal amplification and charge heals strongly synergize with multi-bounce Shadow Wave, and it upgrades directly from early Magic Wand.
  3. **Death Prophet:**
     - **Aghanim's Shard:** Upgrades Crypt Swarm with two charges and a 100% movement slow for 0.5 seconds.
     - **Aghanim's Scepter:** Upgrades Spirit Siphon with additional health drain and attack-speed theft.
     - *(Outdated Shard description involving Spirit Siphon fear was removed).* Scepter and Shard provide essential health sustain against right-click carries and burst slow for kiting.
  4. **Disruptor:**
     - **Aghanim's Shard:** Upgrades Kinetic Field, causing enemies touching it to be struck by Electromagnetic Repulsion with reduced knockback; also grants Kinetic Fence. *(Old Thunder Strike ground-targeting description was removed following the 7.41 rework).*
     - **Item Order:** Support Disruptor prioritizes Tranquil Boots → Force Staff → Glimmer Cape → Shard → Scepter, ensuring positioning and team save items are established before hoarding 4200g for Static Storm item mute.
  5. **Earthshaker:**
     - **Aghanim's Shard:** Fissure releases an Aftershock along its path whenever Earthshaker casts another ability (with reduced stun duration), and also reduces Fissure's cooldown.
     - **Aghanim's Scepter:** Enchant Totem becomes a ground-targeted leap (jumping 950 distance to land and trigger Aftershock).
  6. **Chaos Knight:**
     - **Shard:** Chaos Bolt creates a Phantasm illusion attacking the target for the stun duration + 3s.
     - **Scepter:** Phantasm can be cast on allied heroes (creating illusions of the ally), and reduces cooldown by 10s.
  7. **Clinkz:**
     - **Shard:** Grants **Burning Barrage** (channeled continuous arrow barrage firing through enemies).
     - **Scepter:** Grants **Burning Army** (summons a line of immobile Burning Skeleton Archers).
     - *(Removed legacy pre-7.40 Death Pact / Tar Bomb archer references).*
     - **Gleipnir Identifier:** Confirmed `"item_gungir"` is Valve's official engine code name.
  8. **Crystal Maiden:**
     - **Shard:** Crystal Clone (slides backward and creates a frost decoy that taunts enemies).
     - **Scepter:** Freezing Field allows CM to move, attack, and cast other abilities during the ultimate; movement speed is reduced by 75%; total explosions increase by 20%; applies Frostbite to enemies remaining inside the blizzard; grants Stop Freezing Field sub-ability.
  9. **Dragon Knight:**
     - **Shard:** Fireball AoE damage.
     - **Scepter:** Black Dragon Form (bonus magic resistance, splash damage, pathing through terrain).
  10. **Earth Spirit:**
      - **Aghanim's Shard:** Upgrades Geomagnetic Grip: reduces cooldown to 3 seconds, increases allied-unit cast range and pull speed. *(Stone Remnant is a separate innate ability and must not be confused with the Shard upgrade).*
      - **Aghanim's Scepter:** Grants Enchant Remnant (temporarily turns an allied or enemy hero into a Stone Remnant that can be kicked, pulled, or smashed).
- **Validation Results & Evidence:**
  - **Lua AST Syntax Validation:** 10/10 files PASS with 0 syntax errors (`luaparser`).
  - **Genuine Game Data Item Identifier Verification:**
    - Comparison Source: Authoritative Dota 2 game data extracted directly from VPK `pak01_673.vpk` (`scripts/npc/items.txt`) and cross-referenced with `game/dota/itembuilds/default_*.txt`.
    - Total Distinct Identifiers: 53
    - Valid Identifiers: 53 (100%)
    - Invalid Identifiers: 0
    - Unresolved Identifiers: 0
    - Failed Identifiers: None
  - **Purchasing Deadlock & Progression Simulation (`ItemPurchaseSystem.lua` Model):**
    - Simulation Model: Hand-modeled exact `ExpandFirstLevel`, `ExpandOnce`, and component consumption (`usedAsRecipeOf`) matching `ItemPurchaseSystem.lua:509-548`.
    - Component Upgrade Chains Verified:
      - `broodmother`: `item_boots` → `item_power_treads`, `item_orchid` → `item_bloodthorn`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `chaos_knight`: `item_echo_sabre` → `item_harpoon`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `clinkz`: `item_dragon_lance` → `item_hurricane_pike`
      - `crystal_maiden`: `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `dazzle`: `item_branches` (x2) → `item_magic_wand` → `item_holy_locket`, `item_boots` → `item_arcane_boots` → `item_guardian_greaves` (+ `item_mekansm`), `item_urn_of_shadows` → `item_spirit_vessel`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `death_prophet`: `item_boots` → `item_phase_boots`, `item_cyclone` → `item_wind_waker`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `disruptor`: `item_wind_lace` → `item_tranquil_boots` → `item_boots_of_bearing`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `dragon_knight`: `item_blink` → `item_overwhelming_blink`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `earth_spirit`: `item_urn_of_shadows` → `item_spirit_vessel`, `item_cyclone` → `item_wind_waker`, `item_blink` → `item_overwhelming_blink`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
      - `earthshaker`: `item_boots` → `item_arcane_boots`, `item_blink` → `item_overwhelming_blink`, `item_ultimate_scepter` → `item_ultimate_scepter_2`
    - Unresolvable Components: 0
    - Infinite Recursion / Loops: 0
    - Purchasing Deadlocks: 0 (All 10 hero builds PASS)

---

## 9. Patch-Version Compatibility Analysis (Dota 2 7.42 vs 7.42a)

- **Official Development Target:** The repository strictly targets **Dota 2 patch 7.42**.
- **Scope of Patch 7.42a:** Minor letter patch 7.42a introduced balance tweaks across several heroes (including heroes audited in Batches 1–4), items, neutral items, and general gameplay pacing.
- **Dimensional Compatibility Breakdown:**
  1. **Item Identifier Compatibility:** Verified. 7.42a did not add, remove, or rename item identifiers (`item_flask`, `item_gungir`, `item_harpoon`, etc.). The Lua string identifiers remain valid in the scripting environment.
  2. **Item Recipe & Shop Compatibility:** Verified. Component trees and recipe structures remain compatible.
  3. **Hero Ability & Strategic Compatibility:** Partial. While 7.42a maintains core ability mechanics, balance tuning (e.g., base armor, stat gain, cooldowns, talent values) can alter optimal power spikes and item timings. Dynamic queries in Phase 1 engine scripts (`ability:GetAbilityDamage()`, `ability:GetCooldownTimeRemaining()`) improve algorithmic resilience, but do not eliminate all hardcoded tactical thresholds.
  4. **Runtime Compatibility:** Unverified. Static AST syntax validation, deadlock audits, and identifier verification confirm code correctness, but cannot substitute for live in-engine match execution. Compatibility with 7.42a gameplay cannot be claimed as 100% complete without runtime lobby testing.

---

## 10. Progress & Next Scope (Batch 5 - Complete)
- **Total Heroes Modernized:** 72 / 127 (56.7% complete)
- **Batch 5 Completed Heroes (10 Heroes):**
  1. `elder_titan`
  2. `ember_spirit`
  3. `enchantress`
  4. `enigma`
  5. `faceless_void`
  6. `hoodwink`
  7. `huskar`
  8. `invoker`
  9. `jakiro`
  10. `keeper_of_the_light`
- **Batch 5 Deliverables:** See `batch5-final-report.md` for comprehensive implementation details, critical bug fixes (C1–C5), and static validation results.


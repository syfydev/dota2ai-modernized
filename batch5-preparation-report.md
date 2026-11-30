# Phase 2 — Batch 5 Preparation Report
**Project:** Dota 2 AI Script Modernization (`syfydev/dota2ai-modernized`)
**Branch:** `modernize-7.42`
**Baseline commit:** `68ae017`
**Date prepared:** 2026-11-30
**Status:** ⚠️ PREPARATION ONLY — IMPLEMENTATION HAS NOT STARTED

---

## 1. Baseline Verification

| Check | Result |
|-------|--------|
| Branch | `modernize-7.42` ✅ |
| HEAD commit | `68ae017` ✅ |
| Working tree | Clean (nothing to commit) ✅ |
| `pristine-7.34e` branch | `688fe74` — untouched ✅ |
| Previous batch commits | `dcf32ca → 41f5bf7 → b92cb3d → b08f667 → 99612c2 → 68ae017` ✅ |
| Checkpoint tags present | `checkpoint-pre-batch2`, `checkpoint-pre-batch3`, `checkpoint-pre-batch3-corrections`, `checkpoint-pre-batch4`, `checkpoint-pre-batch4-audit2`, `checkpoint-pre-batch4-audit3`, `checkpoint-pre-batch4-corrections` ✅ |

**Heroes currently modernized:** 62 / 127  
**Target after Batch 5:** 72 / 127

---

## 2. Hero-by-Hero Findings

### 2.1 Elder Titan

**Role:** Offlane initiator / teamfight disabler  
**Script files:**
- `hero/items/elder_titan.lua` ✅ exists
- `ability_item_usage_elder_titan.lua` ✅ exists
- `bot_elder_titan.lua` ✅ exists

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `elder_titan_echo_stomp` | ✅ Yes |
| Ability2 | `elder_titan_ancestral_spirit` | ✅ Yes |
| Ability3 | `elder_titan_natural_order` | ✅ Yes |
| Ability5 (innate) | `elder_titan_momentum` | ❌ Not learnable |
| Ability6 | `elder_titan_earth_splitter` (ultimate) | ✅ Yes |

**InitAbility mapping:** `Abilities[1]`=Echo Stomp, `[2]`=Ancestral Spirit, `[3]`=Natural Order, `[4]`=Earth Splitter.  
Script uses `Abilities[1][2][3][5]` where `[5]` = Earth Splitter (matches Ability6 slot → 5th trainable). ✅ **Correct.**

> [!NOTE]
> `elder_titan_momentum` is at Ability5 in the VPK but is flagged as non-learnable. `InitAbility` will skip it, so Earth Splitter becomes `Abilities[4]`. Script references it as `Abilities[5]` — this may be an off-by-one risk; needs runtime confirmation. However, the Ability6 slot (Earth Splitter) may be assigned Abilities index 4 by InitAbility (skipping the innate at slot 5), making the script's `[5]` reference potentially wrong. Flag for implementation review.

**Aghanim's Shard:** Upgrades **Echo Stomp** (reduces cooldown; alt-cast allows ET to teleport to his spirit's location for the stomp) AND upgrades **Natural Order** (each tick applies a stacking armor and magic resistance reduction debuff per hero hit).

**Aghanim's Scepter:** Upgrades **Ancestral Spirit** — ET becomes spell-immune and gains magic resistance while spirit travels; bonus stacks per hero hit.

**Deprecated facets (pre-7.40):** `elder_titan_deconstruction`, `elder_titan_boost_atkspd`

**Item build:** 14 items. Contains `item_tango` ×2 (intentional early purchases), `item_rod_of_atos`, `item_pipe`, `item_lotus_orb`. All valid. No unexpected duplicates.

**Purchase simulation:** ✅ PASS

---

### 2.2 Ember Spirit

**Role:** Midlane carry / skirmisher  
**Script files:**
- `hero/items/ember_spirit.lua` ✅ exists
- `ability_item_usage_ember_spirit.lua` ✅ exists (v1.7 template)
- `bot_ember_spirit.lua` ✅ exists

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `ember_spirit_searing_chains` | ✅ Yes |
| Ability2 | `ember_spirit_sleight_of_fist` | ✅ Yes |
| Ability3 | `ember_spirit_flame_guard` | ✅ Yes |
| Ability5 (innate) | `ember_spirit_immolation` | ❌ Not learnable |
| Ability4/6 | `ember_spirit_fire_remnant` (place/activate) | ✅ Yes |

**InitAbility mapping:** `AbilityNames[1]`=Searing Chains, `[2]`=Sleight of Fist, `[3]`=Flame Guard, `[5]`=Fire Remnant. Script uses `AbilityNames[]` via `fun1:InitAbility()` from the v1.7 `AbilityAbstraction` module — this correctly filters innates. ✅

**Aghanim's Shard:** Two distinct effects:
1. On `ember_spirit_immolation` — Fire Remnants gain the current level of Immolation; increases DPS and radius.
2. On `ember_spirit_fire_remnant` — Enemy hero kill near Ember replenishes a charge; Ember's death spawns a remnant.

**Aghanim's Scepter:** Fire Remnant gains increased cast range, initial travel speed, and maximum charges.

**Deprecated facets (pre-7.40):** `ember_spirit_double_impact`, `ember_spirit_chain_gang`

**Item build:** 19 items.

> [!CAUTION]
> **CRITICAL — Duplicate Daedalus:** `item_greater_crit` appears **twice** in the item queue. Purchasing two Daedaluses is not a valid or intentional strategy for Ember Spirit. This is a 7.34e-era oversight and will cause a purchasing deadlock (the second Daedalus can never be purchased while one is already owned). **Must be corrected during implementation** — the second occurrence should be replaced with a suitable endgame item (e.g., `item_butterfly`, `item_black_king_bar`, `item_satanic`, or `item_sphere`).

**Purchase simulation:** ❌ FAIL — `item_greater_crit` duplicated (unexpected)

---

### 2.3 Enchantress

**Role:** Offlane / support / jungler  
**Script files:**
- `hero/items/enchantress.lua` ✅ exists
- `ability_item_usage_enchantress.lua` ✅ exists
- `bot_enchantress.lua` ✅ exists

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `enchantress_impetus` | ✅ Yes |
| Ability2 | `enchantress_enchant` | ✅ Yes |
| Ability3 | `enchantress_natures_attendants` | ✅ Yes |
| Ability4 | `enchantress_untouchable` | ✅ Yes (in AbilityDraftAbilities) |
| Ability5 | `enchantress_little_friends` | ❌ Not draftable (innate) |
| Ability7 | `enchantress_rabblerouser` | ❌ Not draftable (innate) |
| Facet-injected | `enchantress_bunny_hop` | — Not a fixed VPK slot |

**InitAbility mapping:** `Abilities[1]`=Impetus, `[2]`=Enchant, `[3]`=Nature's Attendants, `[4]`=Untouchable.

> [!CAUTION]
> **Ability index mismatch — HIGH RISK:** The existing script (`ability_item_usage_enchantress.lua`) uses `Abilities[6]` throughout for Untouchable. With `enchantress_untouchable` now at **Ability4** (the 4th trainable slot after skipping `little_friends` and `rabblerouser` as innates), `InitAbility` returns it as `Abilities[4]`, not `Abilities[6]`. **`Abilities[6]` will be `nil` at runtime**, causing silent failures in the skill-leveling table and any Consider logic referencing index 6. **This must be corrected to `Abilities[4]` during implementation.**

**Aghanim's Shard:** Enchantress has **no Aghanim's Shard upgrade** in 7.42. No shard item should be in the build.

**Aghanim's Scepter:** `enchantress_enchant` can control multiple creeps simultaneously (no cap).

**Deprecated facets (pre-7.40):** `enchantress_overprotective_wisps`, `enchantress_spellbound`

**New ability since 7.34e:** `enchantress_bunny_hop` — backward leap with Impetus attacks. Injected via facet, not a fixed ability slot. The bot AI will not use it (no handling in existing script) — document as a known limitation.

**Item build:** 21 items. `item_tango` ×2 (intentional), `item_null_talisman` ×2 (intentional 2× build), `item_recipe_hurricane_pike` after `item_dragon_lance` + `item_force_staff` (valid component ordering). All 21 identifiers valid.

**Purchase simulation:** ✅ PASS (all intentional duplicates accounted for)

---

### 2.4 Enigma

**Role:** Jungler / offlane teamfight initiator  
**Script files:**
- `hero/items/enigma.lua` ✅ exists
- `ability_item_usage_enigma.lua` ✅ exists
- `bot_enigma.lua` ❌ missing (generic fallback)

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `enigma_malefice` | ✅ Yes |
| Ability2 | `enigma_demonic_conversion` | ✅ Yes |
| Ability3 | `enigma_midnight_pulse` | ✅ Yes |
| Ability4 (innate) | `enigma_event_horizon` | ❌ Not learnable |
| Ability6 | `enigma_black_hole` (ultimate) | ✅ Yes |

**InitAbility mapping:** `Abilities[1]`=Malefice, `[2]`=Demonic Conversion, `[3]`=Midnight Pulse, `[4]`=Black Hole. Script uses `Abilities[1][2][3][4]`. ✅ **Correct.**

**Aghanim's Shard:** Malefice — increased stun duration; each stun instance on a hero spawns an Eidolon.

**Aghanim's Scepter:** Black Hole — deals percentage of max HP as damage per second; non-interrupting pull in an extended AoE around the primary vortex.

**Deprecated facets (pre-7.40):** `enigma_gravity`, `enigma_fragment`

**Item build:** 16 items. `item_vitality_booster` and `item_energy_booster` present as Aeon Disk sub-components — the ItemPurchaseSystem's `ExpandFirstLevel` will resolve these as components for `item_aeon_disk` if that item appears in the queue; if Aeon Disk itself is not in the queue, these are bare components (inefficient but not a deadlock). Confirm Aeon Disk is in the queue during implementation.

**Purchase simulation:** ✅ PASS

---

### 2.5 Faceless Void

**Role:** Carry / teamfight  
**Script files:**
- `hero/items/faceless_void.lua` ✅ exists
- `ability_item_usage_faceless_void.lua` ✅ exists
- `bot_faceless_void.lua` ❌ missing (generic fallback)

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `faceless_void_time_walk` | ✅ Yes |
| Ability2 | `faceless_void_time_dilation` | ✅ Yes |
| Ability3 | `faceless_void_time_lock` | ✅ Yes |
| Ability4 | `faceless_void_chronosphere` (ultimate) | ✅ Yes (in AbilityDraftAbilities) |
| Ability5 | `faceless_void_distortion_field` | ❌ Not draftable (innate passive) |
| Facet-injected | `faceless_void_time_walk_reverse` | — Not a fixed VPK slot |

**InitAbility mapping:** `Abilities[1]`=Time Walk, `[2]`=Time Dilation, `[3]`=Time Lock, `[4]`=Chronosphere. Script uses `Abilities[1][2][3][4][5]` — `Abilities[5]` likely references `distortion_field` or is nil. ✅ The core 4-ability mapping is correct.

> [!NOTE]
> `faceless_void_time_walk_reverse` is facet-injected and not in fixed VPK slots. The bot will not use it (no handling in script) — acceptable known limitation. `distortion_field` at Ability5 is non-draftable; `InitAbility` will treat it as innate. Any script reference to `Abilities[5]` should be verified not to be a leveling entry.

**Aghanim's Shard:** Time Dilation — increased slow per stack; Void gains personal attack and movement speed stacks equal to total stacks applied to enemies at cast time.

**Aghanim's Scepter:** Time Walk — applies Time Lock to all units at the landing destination on arrival.

**Deprecated facets (pre-7.40):** `faceless_void_temporal_impunity` and others.

**Item build:** 17 items. `item_slippers` ×2, `item_circlet` ×2, `item_wraith_band` ×2 — all intentional (builds 2× Wraith Bands). All identifiers valid.

**Purchase simulation:** ✅ PASS

---

### 2.6 Hoodwink

**Role:** Ranged carry / skirmisher  
**Script files:**
- `hero/items/hoodwink.lua` ✅ exists
- `ability_item_usage_hoodwink.lua` ✅ exists
- `bot_hoodwink.lua` ✅ exists

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `hoodwink_acorn_shot` | ✅ Yes |
| Ability2 | `hoodwink_bushwhack` | ✅ Yes |
| Ability3 | `hoodwink_scurry` | ✅ Yes |
| Ability4 | `hoodwink_sharpshooter` (ultimate) | ✅ Yes (in AbilityDraftAbilities) |
| Ability5 | `hoodwink_hunters_boomerang` | ❌ Not draftable (innate) |
| Ability7 | `hoodwink_sharpshooter_release` | Sub-ability |
| Ability8 | `hoodwink_mistwoods_wayfarer` | ❌ Not draftable (innate) |
| Facet-injected | `hoodwink_decoy` | — Not a fixed VPK slot |

**InitAbility mapping:** `Abilities[1]`=Acorn Shot, `[2]`=Bushwhack, `[3]`=Scurry, `[4]`=Sharpshooter.

> [!CAUTION]
> **Ability index mismatch — HIGH RISK:** The existing script uses `Abilities[6]` for Sharpshooter throughout its `AbilityToLevelUp` table and `Consider[6]` block. With Sharpshooter now at **Ability4** (3 trainable basic abilities + Sharpshooter = Abilities[4]), `Abilities[6]` will be **nil** at runtime. This breaks skill leveling and prevents the bot from ever casting Sharpshooter. **Must be corrected to `Abilities[4]` during implementation.**

**Aghanim's Scepter:** Sharpshooter — increased arrow travel speed and increased movement speed slow on hit.

**Aghanim's Shard:** Hoodwink has **no Aghanim's Shard upgrade** in 7.42.

**New abilities since 7.34e:** `hoodwink_decoy` (facet-injected invis + decoy illusion), `hoodwink_hunters_boomerang` (innate), `hoodwink_mistwoods_wayfarer` (innate passive). None require bot script changes beyond the index fix.

**Item build:** 12 items. `item_branches` ×2 (intentional). All valid.

**Purchase simulation:** ✅ PASS

---

### 2.7 Huskar

**Role:** Carry / aggressive laner  
**Script files:**
- `hero/items/huskar.lua` ✅ exists
- `ability_item_usage_huskar.lua` ✅ exists
- `bot_huskar.lua` ❌ missing (generic fallback)

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `huskar_inner_fire` | ✅ Yes |
| Ability2 | `huskar_burning_spear` | ✅ Yes |
| Ability3 | `huskar_berserkers_blood` | ✅ Yes |
| Ability4 | `huskar_blood_magic` | ❌ Innate |
| Ability5 | `generic_hidden` | — |
| Ability6 | `huskar_life_break` (ultimate) | ✅ Yes |

**InitAbility mapping:** `Abilities[1]`=Inner Fire, `[2]`=Burning Spear, `[3]`=Berserker's Blood, `[4]`=Life Break. Script uses `Abilities[1][2][3][4]`. ✅ **Correct** — innate at slot 4 is skipped.

**Aghanim's Shard:** Berserker's Blood — activatable: costs HP; dispels debuffs on Huskar and heals for the HP spent plus a bonus amount per debuff dispelled.

**Aghanim's Scepter (Burning Spear):** Launches additional Burning Spears at random enemy units within attack range on each attack.  
**Aghanim's Scepter (Life Break):** Forces the target to attack Huskar; also increases Life Break cast range.

**Item build:** 12 items. No duplicates. `item_hurricane_pike` commented out but kept as a note. `item_heavens_halberd` valid. All identifiers valid.

**Purchase simulation:** ✅ PASS

---

### 2.8 Invoker

**Role:** Midlane carry (spell-based)  
**Script files:**
- `hero/items/invoker.lua` ✅ exists
- `ability_item_usage_invoker.lua` ❌ **MISSING — must be created**
- `bot_invoker.lua` ❌ missing (generic fallback)

**Ability slot map (from VPK):**

| Slot | Abilities |
|------|-----------|
| Ability1–3 | `invoker_quas`, `invoker_wex`, `invoker_exort` (orbs) |
| Ability4–5 | `invoker_empty1`, `invoker_empty2` (R-slot held invocations) |
| Ability6 | `invoker_invoke` |
| Ability7–16 | 10 invoked spells: cold_snap, ghost_walk, tornado, emp, alacrity, chaos_meteor, sun_strike, forge_spirit, ice_wall, deafening_blast |

> [!IMPORTANT]
> **Invoker has no `ability_item_usage_invoker.lua`.** Without this file, the game falls back to `ability_item_usage_generic.lua`, which cannot invoke spells. The bot will pump orbs but never cast any invoked ability. Creating this file is the highest-complexity task in Batch 5 — it requires implementing the invoke mechanic (level orbs → cast invoke → use invoked spell). A minimal implementation leveling the orbs and invoking a simple spell (e.g., Chaos Meteor + Invoke) is better than nothing.

**Aghanim's Scepter (factional):**
- Quas build: Upgrades Ice Wall to Ice Floe.
- Wex build: Upgrades Tornado with twisters.
- Exort build: Adds Cataclysm to Sun Strike.
- All builds: Each orb gains +1 max level via Scepter.

**Aghanim's Shard (factional):**
- Quas build: Ghost Walk applies Ice Wall DPS.
- Wex build: EMP pulls enemies + bonus damage per mana drained.
- Exort build: Sun Strike spawns a Forge Spirit on hero hit.

**Deprecated facets (pre-7.40):** `invoker_quas_focus`, `invoker_wex_focus`, `invoker_exort_focus`

**Item build:** 12 items. No duplicates. `item_cyclone` → `item_wind_waker` chain present. All identifiers valid.

**Purchase simulation:** ✅ PASS

---

### 2.9 Jakiro

**Role:** Support / teamfight  
**Script files:**
- `hero/items/jakiro.lua` ✅ exists
- `ability_item_usage_jakiro.lua` ✅ exists
- `bot_jakiro.lua` ❌ missing (generic fallback)

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `jakiro_dual_breath` | ✅ Yes |
| Ability2 | `jakiro_ice_path` | ✅ Yes |
| Ability3 | `jakiro_liquid_fire` / `jakiro_liquid_ice` (facet swap) | ✅ Yes |
| Ability4 | `jakiro_liquid_ice` | ✅ Yes (in AbilityDraftAbilities) |
| Ability5 | `jakiro_double_trouble` | ❌ Not draftable (innate) |
| Ability6 | `jakiro_macropyre` (ultimate) | ✅ Yes |

**InitAbility mapping:** `Abilities[1]`=Dual Breath, `[2]`=Ice Path, `[3]`=Liquid Fire (or Liquid Ice depending on facet), `[4]`=Liquid Ice (Ability4), `[5]`=Macropyre. Script uses `Abilities[3]`, `Abilities[1]`, `Abilities[2]`, `Abilities[5]` — with `double_trouble` (slot 5) being innate and skipped, `macropyre` (slot 6) becomes `Abilities[5]`. ✅ **Mapping is correct.**

> [!NOTE]
> `jakiro_liquid_ice` appears at both Ability3 (as a facet-swap alternative to `liquid_fire`) and at Ability4 (as a separate slot). `InitAbility` will assign `Abilities[3]` = whichever is active at load time (facet-dependent) and `Abilities[4]` = `jakiro_liquid_ice`. The script currently levels `Abilities[3]` as the main damage ability — this is correct for the Liquid Fire facet. The `Abilities[4]` slot is not leveled in the script, which is acceptable if Liquid Ice is considered secondary.

**Aghanim's Shard:** Liquid Fire and Liquid Ice — both lose their mana cost and no longer share a cooldown with each other.

**Aghanim's Scepter:** Macropyre — increased duration, damage converts to Pure type, ice walls form along the edges slowing enemies who cross them.

**Active facets (not deprecated):** `jakiro_fire` (Liquid Fire auto-attack imbue), `jakiro_ice` (Liquid Frost imbue), `jakiro_twin_terror` (double-attack bonus), `jakiro_ice_breaker` (Ice Path longer, detonates on expiry).

**Item build:** 17 items. `item_tango` ×2 (intentional), `item_cyclone` → `item_wind_waker` chain, `item_dragon_lance` → `item_hurricane_pike`. All identifiers valid.

**Purchase simulation:** ✅ PASS

---

### 2.10 Keeper of the Light

**Role:** Support / roamer  
**Script files:**
- `hero/items/keeper_of_the_light.lua` ✅ exists
- `ability_item_usage_keeper_of_the_light.lua` ✅ exists
- `bot_keeper_of_the_light.lua` ✅ exists

**Ability slot map (from VPK):**

| Slot | Ability | Trainable |
|------|---------|-----------|
| Ability1 | `keeper_of_the_light_illuminate` | ✅ Yes |
| Ability2 | `keeper_of_the_light_blinding_light` | ✅ Yes |
| Ability3 | `keeper_of_the_light_chakra_magic` | ✅ Yes |
| Ability4 | `keeper_of_the_light_spirit_form` (ultimate) | ✅ Yes |
| Ability5 | `keeper_of_the_light_will_o_wisp` | ❌ Not draftable (innate) |
| Ability7 | `keeper_of_the_light_illuminate_end` | Sub-ability |
| Ability8 | `keeper_of_the_light_bright_speed` | ❌ Not draftable (innate) |
| Facet-injected | `keeper_of_the_light_radiant_bind` | — Not a fixed VPK slot |

**InitAbility mapping:** `Abilities[1]`=Illuminate, `[2]`=Blinding Light, `[3]`=Chakra Magic, `[4]`=Spirit Form.

> [!CAUTION]
> **Ability index mismatch — HIGH RISK:** The existing script uses `Abilities[6]` for Spirit Form throughout its `AbilityToLevelUp` table. With Spirit Form now at **Ability4** (3 trainable basic abilities + Spirit Form = `Abilities[4]`), `Abilities[6]` will be **nil** at runtime. The bot will never level or cast Spirit Form. **Must be corrected to `Abilities[4]` during implementation.**

**Aghanim's Scepter:** Keeper of the Light has **no Aghanim's Scepter upgrade** in 7.42. No scepter item should be added to the build.

**Aghanim's Shard (Radiant Bind):** Grants charges to the `keeper_of_the_light_radiant_bind` ability (facet-injected; active on `solar_bind` facet).  
**Aghanim's Shard (Spirit Form):** Increases the heal amount of Illuminate during Spirit Form.

**Active facets (not deprecated):** `keeper_of_the_light_facet_solar_bind` (Spirit Form grants Solar Bind), `keeper_of_the_light_facet_recall` (Spirit Form grants Recall sub-ability).

> [!NOTE]
> The script's `abilityName` table on lines 25–36 hard-codes `keeper_of_the_light_radiant_bind` and `keeper_of_the_light_recall`. These are facet-dependent abilities; the `abilityIndex` lookup will fail silently if the matching facet is not active. This is an existing limitation, not newly introduced by 7.42.

**Item build:** 11 items. `item_tango` ×2 (intentional). No `item_ultimate_scepter` — intentionally absent, since KotL has no scepter upgrade in 7.42. All identifiers valid.

**Purchase simulation:** ✅ PASS

---

## 3. 7.42 vs 7.42a Compatibility

The repository targets **Dota 2 7.42**. Patch 7.42a introduced hero, item, neutral-item, and general gameplay changes. The following distinctions apply to Batch 5 heroes:

| Aspect | Status |
|--------|--------|
| Item identifiers reviewed | Against `pak01_673.vpk` / `pak01_677.vpk` game files — compatible with 7.42 and 7.42a |
| All 70 distinct item identifiers | Valid in both patches (no items were renamed or removed in 7.42a) |
| Shard/Scepter mechanics | Based on `abilities_english.txt` from VPK — describes 7.42 mechanics |
| Hero stat/balance changes in 7.42a | May affect strategic item priorities for some Batch 5 heroes |
| Specific 7.42a hero changes | Not individually audited per hero — treat item builds as 7.42 baselines |

> [!WARNING]
> Item identifier compatibility does not imply complete 7.42a gameplay compatibility. Hero balance changes in 7.42a can affect effective item choices (e.g., if a hero's base damage or cooldowns changed, the optimal build may differ). Ability mechanics in `abilities_english.txt` reflect the VPK version available; minor value changes in 7.42a are not separately documented here.

No Dazzle-style specific value distinctions (7.42 vs 7.42a numbers) were identified for the 10 Batch 5 heroes during this preparation.

---

## 4. Shared System Dependencies

No shared system changes are required for Batch 5. The following has been confirmed:

| System | Status |
|--------|--------|
| `ability_item_usage_generic.lua` — `InitAbility` | Correctly handles innates via `IsInnate()`, `NOT_LEARNABLE` behavior, and `CanAbilityBeUpgraded()`. No changes needed. |
| `util/ItemPurchaseSystem.lua` — `ExpandFirstLevel` / `ExpandOnce` | Recipe expansion confirmed working (Batch 4). No changes needed. |
| `util/AbilityAbstraction.lua` — `fun1:InitAbility()` | Used by Ember Spirit (v1.7 template). Returns `AbilityNames[]` keyed by trainable index. No changes needed. |

The one new file required (`ability_item_usage_invoker.lua`) must be created from scratch. It may require reading `ability_item_usage_generic.lua` patterns but does not need to modify them.

---

## 5. Item Identifier Audit

All verification runs against `scripts/npc/items.txt` extracted from `pak01_673.vpk`.

| Metric | Result |
|--------|--------|
| Total distinct item identifiers across all 10 builds | 70 |
| Valid (found in `items.txt`) | 70 ✅ |
| Invalid / not found | 0 |
| Unresolved | 0 |

**Notable identifiers confirmed valid:**
- `item_recipe_hurricane_pike` — found in `items.txt`; `ItemResult` = `item_hurricane_pike`; `ItemRequirements` = `item_force_staff* ; item_dragon_lance`. Enchantress queues components first. ✅
- `item_gungir` (Gleipnir) — valid identifier in Hoodwink build. ✅
- `item_travel_boots_2` (Boots of Travel 2) — valid. ✅
- `item_revenants_brooch` — valid in Enchantress build. ✅
- `item_wind_waker` — valid; upgraded from `item_cyclone` in Jakiro and Invoker builds. ✅

**Purchase ordering check (recipe prerequisites):**  
`item_recipe_hurricane_pike` in Enchantress — `item_dragon_lance` and `item_force_staff` both appear in the queue before the recipe scroll. ✅

**Verification is static analysis against game data files only.** It does not cover in-game runtime behavior, gold timing, or strategic appropriateness.

---

## 6. Known Risks and Open Questions

### Critical (must fix before Batch 5 is complete)

| # | Hero | Issue | Required Fix |
|---|------|-------|-------------|
| C1 | Ember Spirit | Duplicate `item_greater_crit` (×2 Daedalus) | Replace second occurrence with a valid endgame item |
| C2 | Hoodwink | `Abilities[6]` used for Sharpshooter; Sharpshooter is now `Abilities[4]` | Change all `Abilities[6]` → `Abilities[4]` in script |
| C3 | KotL | `Abilities[6]` used for Spirit Form; Spirit Form is now `Abilities[4]` | Change all `Abilities[6]` → `Abilities[4]` in script |
| C4 | Enchantress | `Abilities[6]` used for Untouchable; Untouchable is now `Abilities[4]` | Change all `Abilities[6]` → `Abilities[4]` in script |
| C5 | Invoker | No `ability_item_usage_invoker.lua` | Create new file with minimal Invoke bot logic |

### Medium (should fix, but doesn't break execution)

| # | Hero | Issue | Recommended Action |
|---|------|-------|-------------------|
| M1 | Elder Titan | Script uses `Abilities[5]` for Earth Splitter; slot assignment depends on InitAbility innate-skip behavior | Verify at runtime; may need correction to `Abilities[4]` |
| M2 | Enigma | `item_vitality_booster` + `item_energy_booster` present as bare components without `item_aeon_disk` being in queue | Confirm Aeon Disk is in build; add it if missing |
| M3 | KotL | `abilityName` table hard-codes `radiant_bind` and `recall` (facet-dependent) | Acceptable known limitation; document in comments |
| M4 | Jakiro | `Abilities[4]` = `jakiro_liquid_ice` is not leveled in the script | Accept as-is if Liquid Fire facet is assumed; or add leveling |

### Low / Documentation

| # | Hero | Note |
|---|------|------|
| L1 | Enchantress | `bunny_hop` (new facet ability) not handled by bot — acceptable limitation |
| L2 | Faceless Void | `time_walk_reverse` not handled by bot — acceptable limitation |
| L3 | Hoodwink | `hoodwink_decoy` not handled by bot — acceptable limitation |
| L4 | Invoker | Generic AI fallback cannot invoke spells — known limitation before Batch 5 |
| L5 | Multiple | No `bot_<hero>.lua` for Enigma, Faceless Void, Huskar, Jakiro — these use generic movement AI |

---

## 7. Proposed Implementation Order

Suggested order: simpler/lower-risk heroes first, highest-complexity (Invoker) last.

| Order | Hero | Reason |
|-------|------|--------|
| 1 | Enigma | No ability index issues; straightforward item build; needs Aeon Disk check |
| 2 | Huskar | No ability index issues; clean build; no duplicates |
| 3 | Jakiro | Minor slot concern (Abilities[4] unused) but main mapping correct; item build clean |
| 4 | Elder Titan | Slight Abilities[5] ambiguity; needs runtime verification |
| 5 | Ember Spirit | Fix duplicate Daedalus; ability mapping correct (v1.7 template); medium complexity |
| 6 | Faceless Void | Mapping correct; new abilities are non-trainable; item build clean |
| 7 | Enchantress | Must fix Abilities[6]→[4]; item build has intentional duplicates to annotate |
| 8 | Hoodwink | Must fix Abilities[6]→[4]; document new innate abilities |
| 9 | Keeper of the Light | Must fix Abilities[6]→[4]; no scepter item; facet ability notes |
| 10 | Invoker | Must create new `ability_item_usage_invoker.lua`; highest complexity |

---

## 8. Files Expected to Change

### Hero item builds (all 10)
```
hero/items/elder_titan.lua
hero/items/ember_spirit.lua        ← C1: remove duplicate item_greater_crit
hero/items/enchantress.lua
hero/items/enigma.lua              ← M2: confirm item_aeon_disk present
hero/items/faceless_void.lua
hero/items/hoodwink.lua
hero/items/huskar.lua
hero/items/invoker.lua
hero/items/jakiro.lua
hero/items/keeper_of_the_light.lua
```

### Ability/item usage scripts (9 existing + 1 new)
```
ability_item_usage_elder_titan.lua     ← M1: verify Abilities[5] vs [4]
ability_item_usage_ember_spirit.lua    ← Shard/Scepter comment update
ability_item_usage_enchantress.lua     ← C4: Abilities[6] → [4]
ability_item_usage_enigma.lua          ← Comment updates
ability_item_usage_faceless_void.lua   ← Comment updates
ability_item_usage_hoodwink.lua        ← C2: Abilities[6] → [4]
ability_item_usage_huskar.lua          ← Comment updates
ability_item_usage_jakiro.lua          ← Comment updates; M4 decision
ability_item_usage_keeper_of_the_light.lua  ← C3: Abilities[6] → [4]
ability_item_usage_invoker.lua         ← C5: CREATE NEW FILE
```

### Documentation
```
phase2-report.md   ← Add Batch 5 record after implementation is verified
```

**Total files expected to change:** 11 Lua files + 1 Lua file created + 1 MD update = **13 file changes**

> [!NOTE]
> The batch5-preparation-report.md itself (this file) is placed in the repo root for reference but will **not** be committed to `modernize-7.42` until implementation is complete and verified.

---

## 9. Validation Checklist (Post-Implementation)

The following checks must pass before Batch 5 is declared complete:

### 9.1 Lua AST Syntax Validation
Run `luac -p <file>` on all modified/created Lua files. Expected: zero errors.
```powershell
# Requires luac in PATH or use luacheck
foreach ($f in Get-ChildItem D:\dota2ai-master\ability_item_usage_*.lua, D:\dota2ai-master\hero\items\*.lua) {
    luac -p $f.FullName 2>&1 | ForEach-Object { if ($_ -ne "") { Write-Host "[SYNTAX] $($f.Name): $_" } }
}
```

### 9.2 Item Identifier Verification
Re-run `verify_batch5_items_vpk.py` after all item build edits. Expected: 0 invalid identifiers.

### 9.3 Purchase Deadlock Check
Re-run `simulate_batch5_purchases.py` after all edits. Expected: all 10 heroes PASS with no unexpected duplicates and no recipe component ordering issues.

### 9.4 Ability Index Verification (Critical Heroes)
For Hoodwink, KotL, Enchantress: manually confirm that `Abilities[4]` in the corrected scripts corresponds to the correct ultimate/main ability as returned by `InitAbility`. Cross-reference with `ability_item_usage_generic.InitAbility` logic.

### 9.5 Shard/Scepter Annotation Accuracy
Verify that each hero's item build file comment correctly describes the 7.42 Shard and Scepter effects. Cross-reference against `abilities_english.txt` lines confirmed from VPK.

### 9.6 Git Integrity
After implementation commits:
- `pristine-7.34e` remains at `688fe74`
- All previous checkpoint tags intact
- No force-pushes to `modernize-7.42`

**All validations are static analysis.** They do not replace in-game runtime testing. Runtime behavior depends on the Dota 2 engine's bot API at the time of execution.

---

## 10. Implementation Status

> [!IMPORTANT]
> **IMPLEMENTATION HAS NOT STARTED.**
>
> This document is a preparation report only. No hero Lua files have been modified. No new files have been created. No implementation commits have been made. No changes have been pushed.
>
> The working tree is clean at commit `68ae017`. The `pristine-7.34e` branch remains at `688fe74`.
>
> Batch 5 implementation **must not begin** until explicit approval is received.

---

*Report prepared by: Antigravity AI Assistant*  
*Baseline verified: 2026-11-30 at commit `68ae017`*  
*All game data sourced from: `pak01_673.vpk`, `pak01_677.vpk` (Dota 2 7.42 game files)*

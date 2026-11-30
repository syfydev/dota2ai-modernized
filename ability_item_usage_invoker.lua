----------------------------------------------------------------------------
--	Ranked Matchmaking AI - Modernized for Dota 2 7.42 / 7.42a
--	Hero: Invoker
----------------------------------------------------------------------------
-- Dedicated Invoker AI implementation (Batch 5.1):
-- 1. Reliable two-slot invoked spell tracking via engine slots 3 and 4
--    (GetAbilityInSlot(3) and GetAbilityInSlot(4)).
-- 2. Tactical spell replacement policy: evaluates spell usefulness, cooldowns,
--    and preserves emergency spells (e.g. Ghost Walk).
-- 3. Explicit 7.42 talent tier mapping (levels 10, 15, 20, 25) with safe fallbacks.
-- 4. Thoroughly audited consideration and casting logic for all 10 spells.
-- 5. Safe frame action sequencing: cleanly separates orb shifts, Invoke,
--    and spell casting without conflicting orders in a single frame.
-- 6. Contextual passive orb maintenance (Quas regen / Wex speed / Exort damage).
----------------------------------------------------------------------------

local utility = require(GetScriptDirectory() .. "/utility")
local ability_item_usage_generic = require(GetScriptDirectory() .. "/ability_item_usage_generic")
local AbilityExtensions = require(GetScriptDirectory() .. "/util/AbilityAbstraction")
local A = require(GetScriptDirectory() .. "/util/MiraDota")

local debugmode = false
local npcBot = GetBot()
if npcBot == nil or npcBot:IsIllusion() then
	return
end

-- ============================================================================
-- Ability Handles & Recipe Definitions
-- ============================================================================
local hQuas = npcBot:GetAbilityByName("invoker_quas")
local hWex = npcBot:GetAbilityByName("invoker_wex")
local hExort = npcBot:GetAbilityByName("invoker_exort")
local hInvoke = npcBot:GetAbilityByName("invoker_invoke")

-- The 10 Invoked Spells (Authoritative 7.42 recipes)
local SPELL_RECIPES = {
	["invoker_cold_snap"]       = { "Q", "Q", "Q" },
	["invoker_ghost_walk"]      = { "Q", "Q", "W" },
	["invoker_ice_wall"]        = { "Q", "Q", "E" },
	["invoker_emp"]             = { "W", "W", "W" },
	["invoker_tornado"]         = { "W", "W", "Q" },
	["invoker_alacrity"]        = { "W", "W", "E" },
	["invoker_sun_strike"]      = { "E", "E", "E" },
	["invoker_forge_spirit"]    = { "E", "E", "Q" },
	["invoker_chaos_meteor"]    = { "E", "E", "W" },
	["invoker_deafening_blast"] = { "Q", "W", "E" },
}

-- Invocation State Machine Stages
local INVOCATION_STAGE_IDLE = 0
local INVOCATION_STAGE_ORBS_CAST = 1
local INVOCATION_STAGE_INVOKE_CAST = 2

local nInvocationStage = INVOCATION_STAGE_IDLE
local sTargetSpell = nil
local fStageStartTime = 0.0
local lastOrbSwitchTime = 0.0

-- ============================================================================
-- Explicit 7.42 Talent Selection
-- ============================================================================
-- Level 10: -6s Tornado CD (preferred) or +25% Ice Wall DPS
-- Level 15: -8s Cold Snap CD (preferred) or +40 Alacrity Damage/Speed
-- Level 20: +80% Quas/Wex/Exort Active Bonuses (preferred) or -1 Forged Spirit Armor
-- Level 25: Radial Deafening Blast (preferred) or +2 Chaos Meteors
local PreferredTalents = {
	[10] = "special_bonus_unique_invoker_3",
	[15] = "special_bonus_unique_invoker_9",
	[20] = "special_bonus_unique_invoker_13",
	[25] = "special_bonus_unique_invoker_2",
}

local FallbackTalents = {
	[10] = "special_bonus_unique_invoker_ice_wall_dps",
	[15] = "special_bonus_unique_invoker_5",
	[20] = "special_bonus_unique_invoker_forged_spirit_armor_reduction",
	[25] = "special_bonus_unique_invoker_additional_chaos_meteors",
}

-- Skill Leveling Progression (Balanced Exort / Quas / Wex)
local AbilityToLevelUp = {
	"invoker_exort", -- 1
	"invoker_quas",  -- 2
	"invoker_exort", -- 3
	"invoker_wex",   -- 4
	"invoker_exort", -- 5
	"invoker_quas",  -- 6
	"invoker_exort", -- 7
	"invoker_wex",   -- 8
	"invoker_exort", -- 9
	"talent",        -- 10
	"invoker_wex",   -- 11
	"invoker_quas",  -- 12
	"invoker_wex",   -- 13
	"invoker_wex",   -- 14
	"talent",        -- 15
	"invoker_wex",   -- 16
	"invoker_wex",   -- 17
	"invoker_quas",  -- 18
	"invoker_quas",  -- 19
	"talent",        -- 20
	"invoker_quas",  -- 21
	"invoker_quas",  -- 22
	"nil",           -- 23
	"nil",           -- 24
	"talent",        -- 25
}

local function GetTalentTier(level)
	if level >= 25 then return 25 end
	if level >= 20 then return 20 end
	if level >= 15 then return 15 end
	if level >= 10 then return 10 end
	return nil
end

function AbilityLevelUpThink()
	if npcBot:GetAbilityPoints() <= 0 then
		return
	end

	local curLevel = npcBot:GetLevel()
	local skillName = AbilityToLevelUp[curLevel]

	if skillName == "talent" then
		local tier = GetTalentTier(curLevel)
		if tier then
			-- Try preferred talent first
			local pName = PreferredTalents[tier]
			if pName then
				local hTalent = npcBot:GetAbilityByName(pName)
				if hTalent and hTalent:CanAbilityBeUpgraded() then
					npcBot:ActionImmediate_LevelAbility(pName)
					return
				end
			end
			-- Try fallback talent
			local fName = FallbackTalents[tier]
			if fName then
				local hTalent = npcBot:GetAbilityByName(fName)
				if hTalent and hTalent:CanAbilityBeUpgraded() then
					npcBot:ActionImmediate_LevelAbility(fName)
					return
				end
			end
		end
		-- Scan any available talent as safety fallback
		for i = 0, 25 do
			local ab = npcBot:GetAbilityInSlot(i)
			if ab and ab:IsTalent() and ab:CanAbilityBeUpgraded() then
				npcBot:ActionImmediate_LevelAbility(ab:GetName())
				return
			end
		end
	elseif skillName and skillName ~= "nil" then
		local hAbility = npcBot:GetAbilityByName(skillName)
		if hAbility and hAbility:CanAbilityBeUpgraded() then
			npcBot:ActionImmediate_LevelAbility(skillName)
			return
		end
	end

	-- Fallback to upgrade any available orb
	for _, orbName in ipairs({ "invoker_exort", "invoker_wex", "invoker_quas" }) do
		local hOrb = npcBot:GetAbilityByName(orbName)
		if hOrb and hOrb:CanAbilityBeUpgraded() then
			npcBot:ActionImmediate_LevelAbility(orbName)
			return
		end
	end
end

-- ============================================================================
-- Reliable Engine Spell-Slot Tracking (Slots 3 and 4)
-- ============================================================================

-- Returns the ability handle and name occupying slot 3 or 4 (or nil if empty/placeholder)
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

-- Returns handles and names of both currently active invoked slots:
-- spell1 (Slot 3 / hotkey D), spell2 (Slot 4 / hotkey F)
local function GetCurrentlyInvokedSpells()
	local s1, n1 = GetInvokedSpellInSlot(3)
	local s2, n2 = GetInvokedSpellInSlot(4)
	return s1, s2, n1, n2
end

-- Checks if a spell is currently present in either invoked slot
local function IsSpellCurrentlyInvoked(spellName)
	local s1, s2, n1, n2 = GetCurrentlyInvokedSpells()
	if n1 == spellName then
		return true, 1, s1
	end
	if n2 == spellName then
		return true, 2, s2
	end
	return false, 0, nil
end

local function GetOrbHandle(code)
	if code == "Q" then return hQuas end
	if code == "W" then return hWex end
	if code == "E" then return hExort end
	return nil
end

local function CanCastOrb(code)
	local hOrb = GetOrbHandle(code)
	return hOrb and hOrb:GetLevel() >= 1
end

-- Verifies that required orbs are trained, Invoke is off cooldown with enough mana,
-- and the target spell is not on active cooldown
local function CanInvokeSpell(spellName)
	if not hInvoke or not hInvoke:IsFullyCastable() or npcBot:GetMana() < hInvoke:GetManaCost() then
		return false
	end
	local recipe = SPELL_RECIPES[spellName]
	if not recipe then
		return false
	end
	for _, code in ipairs(recipe) do
		if not CanCastOrb(code) then
			return false
		end
	end
	local hSpell = npcBot:GetAbilityByName(spellName)
	if hSpell and hSpell:GetCooldownTimeRemaining() > 1.5 then
		return false
	end
	return true
end

-- Status codes for orb verification
local ORB_STATUS_MATCH = 1           -- Full modifier visibility, exact recipe match
local ORB_STATUS_MISMATCH = 2        -- Full modifier visibility, active counts do NOT match recipe
local ORB_STATUS_PARTIAL = 3         -- Partial modifier visibility (< 3 instances found)
local ORB_STATUS_UNAVAILABLE = 4     -- No modifier instances exposed (engine limitation)
local ORB_STATUS_INVALID_RECIPE = 5  -- Unknown or invalid spell recipe (fail closed)

-- Checks whether current active orb instances match the required recipe.
-- Returns:
--   statusCode: ORB_STATUS_MATCH, ORB_STATUS_MISMATCH, ORB_STATUS_PARTIAL, ORB_STATUS_UNAVAILABLE, or ORB_STATUS_INVALID_RECIPE
--   actQ, actW, actE: observed modifier instance counts
local function VerifyActiveOrbsMatchRecipe(spellName)
	if spellName == nil then
		return ORB_STATUS_INVALID_RECIPE, 0, 0, 0
	end

	local recipe = SPELL_RECIPES[spellName]
	if not recipe or #recipe ~= 3 then
		return ORB_STATUS_INVALID_RECIPE, 0, 0, 0
	end

	local reqQ, reqW, reqE = 0, 0, 0
	for _, code in ipairs(recipe) do
		if code == "Q" then reqQ = reqQ + 1
		elseif code == "W" then reqW = reqW + 1
		elseif code == "E" then reqE = reqE + 1 end
	end

	local actQ, actW, actE = 0, 0, 0
	local numMods = npcBot:NumModifiers()

	for i = 0, numMods - 1 do
		local mName = npcBot:GetModifierName(i)
		if mName == "modifier_invoker_quas_instance" then
			actQ = actQ + 1
		elseif mName == "modifier_invoker_wex_instance" then
			actW = actW + 1
		elseif mName == "modifier_invoker_exort_instance" then
			actE = actE + 1
		end
	end

	local totalFound = actQ + actW + actE

	-- Case 1: Exactly 3 orb instances found (Full visibility in Source 2)
	if totalFound == 3 then
		if actQ == reqQ and actW == reqW and actE == reqE then
			return ORB_STATUS_MATCH, actQ, actW, actE
		else
			return ORB_STATUS_MISMATCH, actQ, actW, actE
		end
	end

	-- Case 2: Partial visibility (1 or 2 instances found)
	-- Treated conservatively: cannot confirm all 3 orbs
	if totalFound > 0 and totalFound < 3 then
		return ORB_STATUS_PARTIAL, actQ, actW, actE
	end

	-- Case 3: No orb modifier instances found (0 found)
	-- Engine limitation: modifiers are internal/hidden in this build
	return ORB_STATUS_UNAVAILABLE, 0, 0, 0
end

-- Initiates staged multi-frame invocation:
-- Frame N (Stage 1): Issues 3 orb commands via ActionImmediate_UseAbility, sets stage to INVOCATION_STAGE_ORBS_CAST.
-- Frame N+1 (Stage 2): In AbilityUsageThink, triggers Action_UseAbility(hInvoke), sets stage to INVOCATION_STAGE_INVOKE_CAST.
-- Frame N+2+ (Stage 3): In AbilityUsageThink, confirms arrival of spell in Slot 3/4 via GetAbilityInSlot, then clears state to IDLE.
local function ActionInvokeSpell(spellName)
	if nInvocationStage ~= INVOCATION_STAGE_IDLE then
		return false -- An invocation sequence is already actively progressing across frames
	end

	if spellName == nil then
		return false
	end

	local recipe = SPELL_RECIPES[spellName]
	if not recipe or #recipe ~= 3 or not hInvoke or not hInvoke:IsFullyCastable() then
		nInvocationStage = INVOCATION_STAGE_IDLE
		sTargetSpell = nil
		return false
	end

	-- Stage 1: Issue orb commands on this frame
	for _, code in ipairs(recipe) do
		local hOrb = GetOrbHandle(code)
		if hOrb then
			npcBot:ActionImmediate_UseAbility(hOrb)
		end
	end

	sTargetSpell = spellName
	nInvocationStage = INVOCATION_STAGE_ORBS_CAST
	fStageStartTime = DotaTime()
	return true
end

-- Maintains passive orbs for stat bonuses (only when completely idle and not invoking)
local function MaintainPassiveOrbs(preferredCode)
	if nInvocationStage ~= INVOCATION_STAGE_IDLE or DotaTime() - lastOrbSwitchTime < 1.0 then
		return
	end
	local hOrb = GetOrbHandle(preferredCode)
	if hOrb and hOrb:GetLevel() >= 1 then
		npcBot:ActionImmediate_UseAbility(hOrb)
		npcBot:ActionImmediate_UseAbility(hOrb)
		npcBot:ActionImmediate_UseAbility(hOrb)
		lastOrbSwitchTime = DotaTime()
	end
end

-- ============================================================================
-- Tactical Spell Scoring & Replacement Policy
-- ============================================================================

-- Evaluates the immediate tactical value of a spell currently occupying a slot
local function GetSpellTacticalValue(spellName, ability)
	if ability == nil or spellName == nil then
		return 0 -- Empty slot: replace immediately
	end

	-- If on long cooldown, low immediate value (safe to displace)
	local cd = ability:GetCooldownTimeRemaining()
	if cd > 8.0 then
		return 15
	end

	local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
	local mode = npcBot:GetActiveMode()

	-- Ghost Walk: critical survival value when low on health or retreating
	if spellName == "invoker_ghost_walk" then
		if healthPct < 0.40 or mode == BOT_MODE_RETREAT or npcBot:WasRecentlyDamagedByAnyHero(2.0) then
			return 100 -- MUST PRESERVE
		else
			return 20  -- Healthy and safe; acceptable to replace
		end
	end

	-- Ice Wall: defensive disengage
	if spellName == "invoker_ice_wall" then
		if mode == BOT_MODE_RETREAT then return 85 end
		return 30
	end

	-- Teamfight offensive spells
	if spellName == "invoker_chaos_meteor" or spellName == "invoker_deafening_blast" or
		spellName == "invoker_emp" or spellName == "invoker_tornado" or spellName == "invoker_cold_snap" then
		if mode == BOT_MODE_ATTACK or mode == BOT_MODE_TEAM_ROAM or mode == BOT_MODE_ROAM then
			return (cd <= 0) and 80 or 40
		end
		return 45
	end

	-- Pushing / Farming spells
	if spellName == "invoker_alacrity" or spellName == "invoker_forge_spirit" then
		if mode == BOT_MODE_PUSH_TOWER_TOP or mode == BOT_MODE_PUSH_TOWER_MID or
			mode == BOT_MODE_PUSH_TOWER_BOT or mode == BOT_MODE_FARM then
			return 75
		end
		return 35
	end

	-- Sun Strike
	if spellName == "invoker_sun_strike" then
		return 50
	end

	return 40
end

-- Determines whether a wanted spell should displace the current slot 4 spell
local function ShouldReplaceSlotWith(wantedSpell)
	local isInvoked, slotNum = IsSpellCurrentlyInvoked(wantedSpell)
	if isInvoked then
		return false -- Already available in an active slot
	end

	local s1, s2, n1, n2 = GetCurrentlyInvokedSpells()

	-- If slot 4 is empty, replace immediately
	if s2 == nil or n2 == nil then
		return true
	end

	-- Never displace Ghost Walk if in danger
	if n2 == "invoker_ghost_walk" then
		local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
		if healthPct < 0.40 or npcBot:GetActiveMode() == BOT_MODE_RETREAT or npcBot:WasRecentlyDamagedByAnyHero(2.0) then
			return false
		end
	end

	-- Compare tactical score of wanted spell vs what will be displaced in slot 4
	local currentSlot4Score = GetSpellTacticalValue(n2, s2)
	local wantedScore = GetSpellTacticalValue(wantedSpell, npcBot:GetAbilityByName(wantedSpell))

	return wantedScore > currentSlot4Score
end

-- ============================================================================
-- Audited Consideration Functions (All 10 Invoked Spells)
-- ============================================================================

-- 1. Cold Snap (Single-target stun + damage trigger)
local function ConsiderColdSnap(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local enemies = npcBot:GetNearbyHeroes(castRange + 200, true, BOT_MODE_NONE)

	-- Channeling enemy interrupt priority
	for _, enemy in ipairs(enemies) do
		if enemy:IsChanneling() and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_HIGH, enemy
		end
	end

	-- Focus on current attack target
	local target = npcBot:GetTarget()
	if target and target:IsHero() and utility.NCanCast(target) and GetUnitToUnitDistance(npcBot, target) <= castRange then
		return BOT_ACTION_DESIRE_MODERATE + 0.1, target
	end

	-- Target weakest visible enemy in range
	local weakest, health = utility.GetWeakestUnit(enemies)
	if weakest and utility.NCanCast(weakest) and health > 0 then
		return BOT_ACTION_DESIRE_MODERATE, weakest
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 2. Chaos Meteor (Rolling AOE magical damage)
local function ConsiderChaosMeteor(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 275
	local castPoint = ability:GetCastPoint()

	-- Look for grouped enemy heroes (impact delay ~1.3s)
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, castPoint + 1.3, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	-- Stunned, rooted, or severely slowed enemy hero
	local enemies = npcBot:GetNearbyHeroes(castRange, true, BOT_MODE_NONE)
	for _, enemy in ipairs(enemies) do
		if (enemy:IsStunned() or enemy:IsRooted() or enemy:GetCurrentMovementSpeed() <= 150) and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_MODERATE + 0.1, enemy:GetLocation()
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 3. Deafening Blast (AOE knockback + disarm wave)
local function ConsiderDeafeningBlast(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 250

	-- Defensive disarm on retreat
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE then
		local enemies = npcBot:GetNearbyHeroes(800, true, BOT_MODE_NONE)
		if #enemies >= 1 and utility.NCanCast(enemies[1]) then
			return BOT_ACTION_DESIRE_HIGH, enemies[1]:GetLocation()
		end
	end

	-- Teamfight cluster knockback
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, 0.2, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	-- Channeling enemy interrupt
	local enemies = npcBot:GetNearbyHeroes(castRange, true, BOT_MODE_NONE)
	for _, enemy in ipairs(enemies) do
		if enemy:IsChanneling() and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_HIGH, enemy:GetLocation()
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 4. Tornado (Long-range line lift)
local function ConsiderTornado(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 200

	-- Long-range channeling interrupt
	local enemies = npcBot:GetNearbyHeroes(castRange, true, BOT_MODE_NONE)
	for _, enemy in ipairs(enemies) do
		if enemy:IsChanneling() and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_HIGH, enemy:GetLocation()
		end
	end

	-- Initiating / catching enemy cluster
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, 0.4, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	-- Retreat disengage
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE then
		if #enemies >= 1 and utility.NCanCast(enemies[1]) then
			return BOT_ACTION_DESIRE_MODERATE, enemies[1]:GetLocation()
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 5. EMP (AOE delayed mana burn)
local function ConsiderEMP(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 675

	-- Cast where enemies are disabled or clustered (delay 2.9s)
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, 1.5, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 6. Sun Strike (Global strike on stationary, disabled, or low-HP enemies)
-- Note: Sun Strike requires 1.70 seconds from cast to impact. The AI evaluates stationary
-- movement, stuns, roots, and channeling, but does not guarantee the target remains in the impact area.
local function ConsiderSunStrike(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end

	local damage = ability:GetAbilityDamage()
	if damage <= 0 then
		local exortLvl = hExort and hExort:GetLevel() or 1
		damage = (exortLvl * 62.5) + 100
	end

	-- Priority 1: Map-wide visible enemies that are stunned, rooted, channeling, or stationary
	-- Uses GetUnitList(UNIT_LIST_ENEMY_HEROES) to inspect live unit state across allied vision
	local visibleEnemies = GetUnitList(UNIT_LIST_ENEMY_HEROES)
	if visibleEnemies ~= nil then
		for _, enemy in ipairs(visibleEnemies) do
			if enemy ~= nil and enemy:IsAlive() and not enemy:IsInvulnerable() and utility.NCanCast(enemy) then
				local isStationaryOrDisabled = enemy:IsStunned() or enemy:IsRooted() or enemy:IsChanneling() or (enemy:GetCurrentMovementSpeed() <= 50)
				local hp = enemy:GetHealth()

				-- If disabled or stationary, evaluate killshot or channeling interrupt
				if isStationaryOrDisabled then
					if hp <= damage or enemy:IsChanneling() then
						return BOT_ACTION_DESIRE_VERYHIGH, enemy:GetLocation()
					elseif hp <= damage * 1.4 then
						return BOT_ACTION_DESIRE_HIGH, enemy:GetLocation()
					end
				end

				-- If very low HP and enemy is moving very slowly (< 120 ms) with recent vision
				if hp > 0 and hp <= damage * 0.75 and enemy:GetTimeSinceSeen() < 0.20 then
					if enemy:GetCurrentMovementSpeed() <= 120 then
						return BOT_ACTION_DESIRE_HIGH, enemy:GetLocation()
					end
				end
			end
		end
	end

	-- Priority 2: Fallback to player last-seen info for stationary/low-HP targets
	for _, id in ipairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local lastSeen = GetHeroLastSeenInfo(id)
			if lastSeen and lastSeen[1] and lastSeen[1].time_since_seen < 0.20 then
				local loc = lastSeen[1].location
				local hp = lastSeen[1].health
				if hp > 0 and hp <= damage * 0.65 then
					return BOT_ACTION_DESIRE_MODERATE + 0.1, loc
				end
			end
		end
	end

	-- Priority 3: Local teamfight stun/root support within immediate radius
	local nearbyEnemies = npcBot:GetNearbyHeroes(1200, true, BOT_MODE_NONE)
	for _, enemy in ipairs(nearbyEnemies) do
		if (enemy:IsStunned() or enemy:IsRooted()) and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_MODERATE, enemy:GetLocation()
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 7. Alacrity (Attack speed and damage buff on ally or self)
local function ConsiderAlacrity(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local mode = npcBot:GetActiveMode()

	if mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM or mode == BOT_MODE_PUSH_TOWER_TOP or
		mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT or mode == BOT_MODE_DEFEND_ALLY then
		-- Buff attacking carry ally
		local allies = npcBot:GetNearbyHeroes(castRange, false, BOT_MODE_NONE)
		for _, ally in ipairs(allies) do
			if ally:IsAlive() and ally:GetAttackTarget() and not ally:HasModifier("modifier_invoker_alacrity") then
				return BOT_ACTION_DESIRE_MODERATE, ally
			end
		end
		-- Buff self if attacking
		if not npcBot:HasModifier("modifier_invoker_alacrity") and npcBot:GetAttackTarget() ~= nil then
			return BOT_ACTION_DESIRE_MODERATE, npcBot
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 8. Forge Spirit (Summon spirits for armor reduction & DPS)
local function ConsiderForgeSpirit(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE
	end
	local mode = npcBot:GetActiveMode()
	if mode == BOT_MODE_ATTACK or mode == BOT_MODE_FARM or mode == BOT_MODE_PUSH_TOWER_TOP or
		mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT then
		return BOT_ACTION_DESIRE_MODERATE
	end
	return BOT_ACTION_DESIRE_NONE
end

-- 9. Ghost Walk (Invisibility escape)
local function ConsiderGhostWalk(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE
	end
	local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
	if healthPct <= 0.35 and npcBot:WasRecentlyDamagedByAnyHero(2.0) then
		return BOT_ACTION_DESIRE_VERYHIGH
	end
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH then
		local enemies = npcBot:GetNearbyHeroes(800, true, BOT_MODE_NONE)
		if #enemies >= 1 then
			return BOT_ACTION_DESIRE_HIGH
		end
	end
	return BOT_ACTION_DESIRE_NONE
end

-- 10. Ice Wall (Perpendicular slowing wall)
local function ConsiderIceWall(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE
	end
	local enemies = npcBot:GetNearbyHeroes(400, true, BOT_MODE_NONE)
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and #enemies >= 1 then
		return BOT_ACTION_DESIRE_HIGH
	end
	if #enemies >= 2 then
		return BOT_ACTION_DESIRE_MODERATE
	end
	return BOT_ACTION_DESIRE_NONE
end

-- Table of consideration dispatchers for all 10 spells
local SpellConsiderTable = {
	["invoker_cold_snap"]       = { func = ConsiderColdSnap,       castType = "entity" },
	["invoker_chaos_meteor"]    = { func = ConsiderChaosMeteor,    castType = "location" },
	["invoker_deafening_blast"] = { func = ConsiderDeafeningBlast, castType = "location" },
	["invoker_tornado"]         = { func = ConsiderTornado,        castType = "location" },
	["invoker_emp"]             = { func = ConsiderEMP,            castType = "location" },
	["invoker_sun_strike"]      = { func = ConsiderSunStrike,      castType = "location" },
	["invoker_alacrity"]        = { func = ConsiderAlacrity,       castType = "entity" },
	["invoker_forge_spirit"]    = { func = ConsiderForgeSpirit,    castType = "none" },
	["invoker_ghost_walk"]      = { func = ConsiderGhostWalk,      castType = "none" },
	["invoker_ice_wall"]        = { func = ConsiderIceWall,        castType = "none" },
}

-- Executes the verified cast action matching the spell's target type
local function CastInvokedSpell(ability, spellName, target)
	local entry = SpellConsiderTable[spellName]
	if not entry then return false end

	if entry.castType == "entity" and target ~= nil then
		npcBot:Action_UseAbilityOnEntity(ability, target)
		return true
	elseif entry.castType == "location" and target ~= nil then
		npcBot:Action_UseAbilityOnLocation(ability, target)
		return true
	elseif entry.castType == "none" then
		npcBot:Action_UseAbility(ability)
		return true
	end
	return false
end

-- ============================================================================
-- Main Ability Usage Thinking
-- ============================================================================
function AbilityUsageThink()
	if npcBot:IsChanneling() or npcBot:IsUsingAbility() or npcBot:IsSilenced() or npcBot:IsInvulnerable() then
		return
	end

	-- Genuinely Staged Multi-Frame Invocation State Machine:
	-- Stage 1 (Frame N): Orbs set via ActionImmediate_UseAbility (initiated in ActionInvokeSpell).
	-- Stage 2 (Frame N+1): Orbs verified/registered; Invoke triggered via Action_UseAbility(hInvoke).
	-- Stage 3 (Frame N+2+): Arrival in Slot 3/4 polled and verified before enabling spell casting.
	if nInvocationStage == INVOCATION_STAGE_ORBS_CAST then
		-- Verify active orb registration against engine modifiers
		local orbStatus, actQ, actW, actE = VerifyActiveOrbsMatchRecipe(sTargetSpell)

		if orbStatus == ORB_STATUS_INVALID_RECIPE then
			-- Unknown or invalid spell recipe: fail closed immediately!
			-- STRICT SAFETY: Do NOT invoke! Abort cleanly and reset state.
			nInvocationStage = INVOCATION_STAGE_IDLE
			sTargetSpell = nil
			return
		elseif orbStatus == ORB_STATUS_MISMATCH then
			-- Full visibility confirmed active orbs do NOT match target recipe!
			if (DotaTime() - fStageStartTime <= 0.3) then
				return -- Yield to allow engine to finish applying immediate orb actions
			else
				-- Persistent mismatch beyond timeout:
				-- STRICT SAFETY: Do NOT invoke! Abort cleanly to prevent wrong spell creation.
				nInvocationStage = INVOCATION_STAGE_IDLE
				sTargetSpell = nil
				return
			end
		elseif orbStatus == ORB_STATUS_PARTIAL then
			-- Partial modifier visibility (< 3 instances found): conservative safety handling
			if (DotaTime() - fStageStartTime <= 0.3) then
				return -- Yield in case remaining modifier instances are in-flight
			else
				-- Timeout: cannot confirm full recipe; abort cleanly
				nInvocationStage = INVOCATION_STAGE_IDLE
				sTargetSpell = nil
				return
			end
		elseif orbStatus == ORB_STATUS_MATCH then
			-- Exact match verified (actQ == reqQ and actW == reqW and actE == reqE); proceed to Invoke
		elseif orbStatus == ORB_STATUS_UNAVAILABLE then
			-- Engine does not enumerate orb modifiers in NumModifiers(); proceed with documented frame-delay fallback
		else
			-- Any unexpected status fails closed
			nInvocationStage = INVOCATION_STAGE_IDLE
			sTargetSpell = nil
			return
		end

		-- Execute Invoke only for verified match or documented unverified fallback
		if hInvoke and hInvoke:IsFullyCastable() and npcBot:GetMana() >= hInvoke:GetManaCost() then
			npcBot:Action_UseAbility(hInvoke)
			nInvocationStage = INVOCATION_STAGE_INVOKE_CAST
			fStageStartTime = DotaTime()
			return -- Yield this frame so the engine registers the Invoke command cleanly
		else
			-- Mana depleted or Invoke unavailable; cleanly reset state
			nInvocationStage = INVOCATION_STAGE_IDLE
			sTargetSpell = nil
			return
		end
	elseif nInvocationStage == INVOCATION_STAGE_INVOKE_CAST then
		local isNowInvoked = IsSpellCurrentlyInvoked(sTargetSpell)
		if isNowInvoked then
			-- Spell arrival in Slot 3 or Slot 4 confirmed!
			nInvocationStage = INVOCATION_STAGE_IDLE
			sTargetSpell = nil
		elseif (DotaTime() - fStageStartTime > 0.6) then
			-- Timed out awaiting arrival
			nInvocationStage = INVOCATION_STAGE_IDLE
			sTargetSpell = nil
		else
			-- Awaiting arrival of invoked spell; yield this frame to prevent conflicting actions
			return
		end
	end

	-- Query the two active engine slots
	local s1, s2, n1, n2 = GetCurrentlyInvokedSpells()

	-- ------------------------------------------------------------------------
	-- 1. Emergency Survival Checks (Ghost Walk priority)
	-- ------------------------------------------------------------------------
	local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
	local inDanger = (healthPct <= 0.35 and npcBot:WasRecentlyDamagedByAnyHero(2.0)) or
		(npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_HIGH)

	if inDanger then
		local hasGW, slotNum, gwAbility = IsSpellCurrentlyInvoked("invoker_ghost_walk")
		if hasGW and gwAbility and gwAbility:IsFullyCastable() then
			local gwDesire = ConsiderGhostWalk(gwAbility)
			if gwDesire > BOT_ACTION_DESIRE_NONE then
				npcBot:Action_UseAbility(gwAbility)
				return
			end
		elseif CanInvokeSpell("invoker_ghost_walk") and ShouldReplaceSlotWith("invoker_ghost_walk") then
			ActionInvokeSpell("invoker_ghost_walk")
			return
		end
	end

	-- ------------------------------------------------------------------------
	-- 2. Cast Currently Invoked Spells (Slot 3 and Slot 4)
	-- ------------------------------------------------------------------------
	local activeSpells = { { ab = s1, name = n1 }, { ab = s2, name = n2 } }
	local bestDesire = BOT_ACTION_DESIRE_NONE
	local bestAbility = nil
	local bestSpellName = nil
	local bestTarget = nil

	for _, slot in ipairs(activeSpells) do
		if slot.ab and slot.name and slot.ab:IsFullyCastable() and not slot.ab:IsHidden() then
			local entry = SpellConsiderTable[slot.name]
			if entry then
				local desire, target = entry.func(slot.ab)
				if desire > bestDesire then
					bestDesire = desire
					bestAbility = slot.ab
					bestSpellName = slot.name
					bestTarget = target
				end
			end
		end
	end

	-- Execute the best available invoked spell cast
	if bestDesire > BOT_ACTION_DESIRE_NONE and bestAbility and bestSpellName then
		if CastInvokedSpell(bestAbility, bestSpellName, bestTarget) then
			return
		end
	end

	-- ------------------------------------------------------------------------
	-- 3. Dynamic Tactical Invocation
	-- ------------------------------------------------------------------------
	if hInvoke and hInvoke:IsFullyCastable() and npcBot:GetMana() >= 120 then
		local mode = npcBot:GetActiveMode()

		-- Global Killshot Opportunity (Sun Strike)
		if CanInvokeSpell("invoker_sun_strike") and not IsSpellCurrentlyInvoked("invoker_sun_strike") then
			local hSun = npcBot:GetAbilityByName("invoker_sun_strike")
			local ssDesire, ssTarget = ConsiderSunStrike(hSun)
			if ssDesire >= BOT_ACTION_DESIRE_HIGH and ShouldReplaceSlotWith("invoker_sun_strike") then
				ActionInvokeSpell("invoker_sun_strike")
				return
			end
		end

		-- Combat / Teamfight: Meteor, Cold Snap, Deafening Blast, Tornado, EMP
		if mode == BOT_MODE_ATTACK or mode == BOT_MODE_TEAM_ROAM then
			local combatSpells = { "invoker_chaos_meteor", "invoker_cold_snap", "invoker_deafening_blast", "invoker_emp", "invoker_tornado" }
			for _, sp in ipairs(combatSpells) do
				if CanInvokeSpell(sp) and ShouldReplaceSlotWith(sp) then
					ActionInvokeSpell(sp)
					return
				end
			end
		end

		-- Pushing / Farming: Alacrity, Forge Spirit
		if mode == BOT_MODE_PUSH_TOWER_TOP or mode == BOT_MODE_PUSH_TOWER_MID or
			mode == BOT_MODE_PUSH_TOWER_BOT or mode == BOT_MODE_FARM then
			local pushSpells = { "invoker_alacrity", "invoker_forge_spirit" }
			for _, sp in ipairs(pushSpells) do
				if CanInvokeSpell(sp) and ShouldReplaceSlotWith(sp) then
					ActionInvokeSpell(sp)
					return
				end
			end
		end

		-- Roaming / Initiating: Tornado, Cold Snap
		if mode == BOT_MODE_ROAM then
			local roamSpells = { "invoker_tornado", "invoker_cold_snap" }
			for _, sp in ipairs(roamSpells) do
				if CanInvokeSpell(sp) and ShouldReplaceSlotWith(sp) then
					ActionInvokeSpell(sp)
					return
				end
			end
		end

		-- Fill empty slots if any slot is unpopulated
		if (s1 == nil or s2 == nil) then
			for _, sp in ipairs({ "invoker_cold_snap", "invoker_chaos_meteor", "invoker_alacrity" }) do
				if CanInvokeSpell(sp) and not IsSpellCurrentlyInvoked(sp) then
					ActionInvokeSpell(sp)
					return
				end
			end
		end
	end

	-- ------------------------------------------------------------------------
	-- 4. Contextual Passive Orb Maintenance
	-- ------------------------------------------------------------------------
	-- Only set passive orbs when out of active spell casting sequence
	if healthPct < 0.45 and CanCastOrb("Q") then
		MaintainPassiveOrbs("Q") -- Quas for health regeneration
	elseif (npcBot:GetActiveMode() == BOT_MODE_RETREAT or npcBot:GetActiveMode() == BOT_MODE_ROAM) and CanCastOrb("W") then
		MaintainPassiveOrbs("W") -- Wex for movement speed
	elseif CanCastOrb("E") then
		MaintainPassiveOrbs("E") -- Exort for bonus attack damage
	end
end

function BuybackUsageThink()
	ability_item_usage_generic.BuybackUsageThink()
end

function CourierUsageThink()
	ability_item_usage_generic.CourierUsageThink()
end

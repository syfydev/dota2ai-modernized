----------------------------------------------------------------------------
--	Ranked Matchmaking AI - Modernized for Dota 2 7.42
--	Hero: Invoker
----------------------------------------------------------------------------
-- Dedicated Invoker AI implementation:
-- - Orb management (Quas / Wex / Exort)
-- - Dynamic spell invocation via Invoke
-- - Detection of currently invoked abilities
-- - Combat situation evaluation and casting for all 10 invoked spells
-- - Contextual passive orb maintenance (Quas regen / Wex speed / Exort damage)
-- - Balanced Exort/Quas/Wex leveling progression with talent integration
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
-- Ability and Talent Handles
-- ============================================================================
local hQuas = npcBot:GetAbilityByName("invoker_quas")
local hWex = npcBot:GetAbilityByName("invoker_wex")
local hExort = npcBot:GetAbilityByName("invoker_exort")
local hInvoke = npcBot:GetAbilityByName("invoker_invoke")

-- The 10 Invoked Spells
local hColdSnap = npcBot:GetAbilityByName("invoker_cold_snap")
local hGhostWalk = npcBot:GetAbilityByName("invoker_ghost_walk")
local hIceWall = npcBot:GetAbilityByName("invoker_ice_wall")
local hEMP = npcBot:GetAbilityByName("invoker_emp")
local hTornado = npcBot:GetAbilityByName("invoker_tornado")
local hAlacrity = npcBot:GetAbilityByName("invoker_alacrity")
local hSunStrike = npcBot:GetAbilityByName("invoker_sun_strike")
local hForgeSpirit = npcBot:GetAbilityByName("invoker_forge_spirit")
local hChaosMeteor = npcBot:GetAbilityByName("invoker_chaos_meteor")
local hDeafeningBlast = npcBot:GetAbilityByName("invoker_deafening_blast")

-- Talent handles
local Talents = {}
for i = 0, 25 do
	local ab = npcBot:GetAbilityInSlot(i)
	if ab and ab:IsTalent() then
		table.insert(Talents, ab:GetName())
	end
end

-- ============================================================================
-- Skill Leveling Priorities
-- ============================================================================
-- Balanced Exort/Quas/Wex progression:
-- Max Exort for raw damage & Sunstrike/Meteor; Quas for Cold Snap & lane regen;
-- Wex for Meteor travel, Tornado lift, and EMP mana burn.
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

local TalentTree = {
	function() return Talents[2] end, -- +30% Chaos Meteor Damage (or left)
	function() return Talents[3] end, -- +1 Forge Spirit Summoned
	function() return Talents[6] end, -- +35 Cataclysm / Meteor bonus
	function() return Talents[7] end, -- Radial Deafening Blast
}

function AbilityLevelUpThink()
	if npcBot:GetAbilityPoints() <= 0 then
		return
	end

	local curLevel = npcBot:GetLevel()
	local skillName = AbilityToLevelUp[curLevel]

	if skillName == "talent" then
		for _, talentFunc in ipairs(TalentTree) do
			local tName = talentFunc()
			if tName then
				local hTalent = npcBot:GetAbilityByName(tName)
				if hTalent and hTalent:CanAbilityBeUpgraded() then
					npcBot:ActionImmediate_LevelAbility(tName)
					return
				end
			end
		end
	elseif skillName and skillName ~= "nil" then
		local hAbility = npcBot:GetAbilityByName(skillName)
		if hAbility and hAbility:CanAbilityBeUpgraded() then
			npcBot:ActionImmediate_LevelAbility(skillName)
			return
		end
	end

	-- Fallback to any upgradeable orb
	for _, orbName in ipairs({ "invoker_exort", "invoker_wex", "invoker_quas" }) do
		local hOrb = npcBot:GetAbilityByName(orbName)
		if hOrb and hOrb:CanAbilityBeUpgraded() then
			npcBot:ActionImmediate_LevelAbility(orbName)
			return
		end
	end
end

-- ============================================================================
-- Orb Combinations & Invocation Engine
-- ============================================================================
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

local function IsSpellInvoked(ability)
	return ability ~= nil and not ability:IsHidden() and ability:GetLevel() >= 1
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

local function CanInvokeSpell(spellName)
	if not hInvoke or not hInvoke:IsFullyCastable() then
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
	return true
end

local function ActionInvokeSpell(spellName)
	local recipe = SPELL_RECIPES[spellName]
	if not recipe or not hInvoke or not hInvoke:IsFullyCastable() then
		return false
	end

	for _, code in ipairs(recipe) do
		local hOrb = GetOrbHandle(code)
		if hOrb then
			npcBot:ActionImmediate_UseAbility(hOrb)
		end
	end

	npcBot:Action_UseAbility(hInvoke)
	return true
end

-- Sets passive orbs for combat bonuses
local lastOrbSwitchTime = 0
local function MaintainPassiveOrbs(preferredCode)
	if DotaTime() - lastOrbSwitchTime < 0.8 then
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
-- Invoked Spells Consider Functions
-- ============================================================================

-- 1. Cold Snap (Single-target stun + damage trigger)
local function ConsiderColdSnap(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local enemies = npcBot:GetNearbyHeroes(castRange + 200, true, BOT_MODE_NONE)

	-- Channeling enemy priority
	for _, enemy in ipairs(enemies) do
		if enemy:IsChanneling() and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_HIGH, enemy
		end
	end

	-- Attack target
	local target = npcBot:GetTarget()
	if target and target:IsHero() and utility.NCanCast(target) and GetUnitToUnitDistance(npcBot, target) <= castRange then
		return BOT_ACTION_DESIRE_MODERATE, target
	end

	-- Weakest nearby enemy
	local weakest, health = utility.GetWeakestUnit(enemies)
	if weakest and utility.NCanCast(weakest) and health > 0 then
		return BOT_ACTION_DESIRE_MODERATE, weakest
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 2. Chaos Meteor (Rolling AOE damage)
local function ConsiderChaosMeteor(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 275
	local castPoint = ability:GetCastPoint()

	-- Look for grouped or disabled enemies
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, castPoint + 1.3, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	-- Stunned / slowed enemy hero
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

	-- Retreating protection
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE then
		local enemies = npcBot:GetNearbyHeroes(800, true, BOT_MODE_NONE)
		if #enemies >= 1 and utility.NCanCast(enemies[1]) then
			return BOT_ACTION_DESIRE_HIGH, enemies[1]:GetLocation()
		end
	end

	-- Teamfight combo or group hit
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

-- 4. Tornado (Long range line lift)
local function ConsiderTornado(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 200

	-- Interrupt channeled abilities at long range
	local enemies = npcBot:GetNearbyHeroes(castRange, true, BOT_MODE_NONE)
	for _, enemy in ipairs(enemies) do
		if enemy:IsChanneling() and utility.NCanCast(enemy) then
			return BOT_ACTION_DESIRE_HIGH, enemy:GetLocation()
		end
	end

	-- Initiating or catching grouped enemies
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, 0.4, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	-- Retreating disengage
	if npcBot:GetActiveMode() == BOT_MODE_RETREAT and npcBot:GetActiveModeDesire() >= BOT_MODE_DESIRE_MODERATE then
		if #enemies >= 1 then
			return BOT_ACTION_DESIRE_MODERATE, enemies[1]:GetLocation()
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 5. EMP (AOE mana burn delay)
local function ConsiderEMP(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local castRange = ability:GetCastRange()
	local radius = ability:GetAOERadius() or 675

	-- Cast where enemies are disabled or grouped
	local aoe = npcBot:FindAoELocation(true, true, npcBot:GetLocation(), castRange, radius, 1.5, 0)
	if aoe and aoe.count >= 2 then
		return BOT_ACTION_DESIRE_HIGH, aoe.targetloc
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 6. Sun Strike (Global killshot or stunned enemy)
local function ConsiderSunStrike(ability)
	if not ability or not ability:IsFullyCastable() or ability:IsHidden() then
		return BOT_ACTION_DESIRE_NONE, nil
	end
	local delay = 1.7
	local damage = ability:GetAbilityDamage()
	if damage <= 0 then
		damage = (hExort:GetLevel() * 62.5) + 100
	end

	-- Scan all visible enemy heroes across the entire map
	for _, id in ipairs(GetTeamPlayers(GetOpposingTeam())) do
		if IsHeroAlive(id) then
			local hEnemy = GetHeroLastSeenInfo(id)
			if hEnemy and hEnemy[1] and hEnemy[1].time_since_seen < 1.0 then
				local loc = hEnemy[1].location
				local hp = hEnemy[1].health
				if hp > 0 and hp <= damage * 0.9 then
					-- Stationary or dead-to-rights target
					return BOT_ACTION_DESIRE_VERYHIGH, loc
				end
			end
		end
	end

	-- Nearby stunned hero
	local enemies = npcBot:GetNearbyHeroes(1200, true, BOT_MODE_NONE)
	for _, enemy in ipairs(enemies) do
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

	-- Buff self or nearby carry when attacking in combat or pushing
	local mode = npcBot:GetActiveMode()
	if mode == BOT_MODE_ATTACK or mode == BOT_MODE_ROAM or mode == BOT_MODE_PUSH_TOWER_TOP or
		mode == BOT_MODE_PUSH_TOWER_MID or mode == BOT_MODE_PUSH_TOWER_BOT or mode == BOT_MODE_DEFEND_ALLY then
		local allies = npcBot:GetNearbyHeroes(castRange, false, BOT_MODE_NONE)
		for _, ally in ipairs(allies) do
			if ally:IsAlive() and ally:GetAttackTarget() and not ally:HasModifier("modifier_invoker_alacrity") then
				return BOT_ACTION_DESIRE_MODERATE, ally
			end
		end
		if not npcBot:HasModifier("modifier_invoker_alacrity") then
			return BOT_ACTION_DESIRE_MODERATE, npcBot
		end
	end

	return BOT_ACTION_DESIRE_NONE, nil
end

-- 8. Forge Spirit (Summon spirits for minus armor & DPS)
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

-- ============================================================================
-- Main Ability Usage Thinking
-- ============================================================================
function AbilityUsageThink()
	if npcBot:IsChanneling() or npcBot:IsUsingAbility() or npcBot:IsSilenced() or npcBot:IsInvulnerable() then
		return
	end

	-- Ghost Walk check (survival takes precedence)
	if IsSpellInvoked(hGhostWalk) then
		local gwDesire = ConsiderGhostWalk(hGhostWalk)
		if gwDesire > BOT_ACTION_DESIRE_NONE then
			npcBot:Action_UseAbility(hGhostWalk)
			return
		end
	elseif CanInvokeSpell("invoker_ghost_walk") then
		local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
		if healthPct <= 0.30 and npcBot:WasRecentlyDamagedByAnyHero(1.5) then
			ActionInvokeSpell("invoker_ghost_walk")
			return
		end
	end

	-- ------------------------------------------------------------------------
	-- Cast Currently Invoked Spells
	-- ------------------------------------------------------------------------

	-- Cold Snap
	if IsSpellInvoked(hColdSnap) then
		local csDesire, csTarget = ConsiderColdSnap(hColdSnap)
		if csDesire > BOT_ACTION_DESIRE_NONE and csTarget then
			npcBot:Action_UseAbilityOnEntity(hColdSnap, csTarget)
			return
		end
	end

	-- Chaos Meteor
	if IsSpellInvoked(hChaosMeteor) then
		local cmDesire, cmLoc = ConsiderChaosMeteor(hChaosMeteor)
		if cmDesire > BOT_ACTION_DESIRE_NONE and cmLoc then
			npcBot:Action_UseAbilityOnLocation(hChaosMeteor, cmLoc)
			return
		end
	end

	-- Deafening Blast
	if IsSpellInvoked(hDeafeningBlast) then
		local dbDesire, dbLoc = ConsiderDeafeningBlast(hDeafeningBlast)
		if dbDesire > BOT_ACTION_DESIRE_NONE and dbLoc then
			npcBot:Action_UseAbilityOnLocation(hDeafeningBlast, dbLoc)
			return
		end
	end

	-- Tornado
	if IsSpellInvoked(hTornado) then
		local tDesire, tLoc = ConsiderTornado(hTornado)
		if tDesire > BOT_ACTION_DESIRE_NONE and tLoc then
			npcBot:Action_UseAbilityOnLocation(hTornado, tLoc)
			return
		end
	end

	-- EMP
	if IsSpellInvoked(hEMP) then
		local empDesire, empLoc = ConsiderEMP(hEMP)
		if empDesire > BOT_ACTION_DESIRE_NONE and empLoc then
			npcBot:Action_UseAbilityOnLocation(hEMP, empLoc)
			return
		end
	end

	-- Sun Strike
	if IsSpellInvoked(hSunStrike) then
		local ssDesire, ssLoc = ConsiderSunStrike(hSunStrike)
		if ssDesire > BOT_ACTION_DESIRE_NONE and ssLoc then
			npcBot:Action_UseAbilityOnLocation(hSunStrike, ssLoc)
			return
		end
	end

	-- Alacrity
	if IsSpellInvoked(hAlacrity) then
		local alDesire, alTarget = ConsiderAlacrity(hAlacrity)
		if alDesire > BOT_ACTION_DESIRE_NONE and alTarget then
			npcBot:Action_UseAbilityOnEntity(hAlacrity, alTarget)
			return
		end
	end

	-- Forge Spirit
	if IsSpellInvoked(hForgeSpirit) then
		local fsDesire = ConsiderForgeSpirit(hForgeSpirit)
		if fsDesire > BOT_ACTION_DESIRE_NONE then
			npcBot:Action_UseAbility(hForgeSpirit)
			return
		end
	end

	-- Ice Wall
	if IsSpellInvoked(hIceWall) then
		local iwDesire = ConsiderIceWall(hIceWall)
		if iwDesire > BOT_ACTION_DESIRE_NONE then
			npcBot:Action_UseAbility(hIceWall)
			return
		end
	end

	-- ------------------------------------------------------------------------
	-- Dynamic Spell Invocation
	-- ------------------------------------------------------------------------
	if hInvoke and hInvoke:IsFullyCastable() and npcBot:GetMana() >= 120 then
		-- In teamfight or combat: invoke Meteor or Blast or Cold Snap
		if npcBot:GetActiveMode() == BOT_MODE_ATTACK or npcBot:GetActiveMode() == BOT_MODE_TEAM_ROAM then
			if not IsSpellInvoked(hChaosMeteor) and CanInvokeSpell("invoker_chaos_meteor") then
				ActionInvokeSpell("invoker_chaos_meteor")
				return
			elseif not IsSpellInvoked(hColdSnap) and CanInvokeSpell("invoker_cold_snap") then
				ActionInvokeSpell("invoker_cold_snap")
				return
			elseif not IsSpellInvoked(hDeafeningBlast) and CanInvokeSpell("invoker_deafening_blast") then
				ActionInvokeSpell("invoker_deafening_blast")
				return
			end
		end

		-- Pushing or farming: invoke Alacrity or Forge Spirit
		if npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_TOP or npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_MID or
			npcBot:GetActiveMode() == BOT_MODE_PUSH_TOWER_BOT or npcBot:GetActiveMode() == BOT_MODE_FARM then
			if not IsSpellInvoked(hAlacrity) and CanInvokeSpell("invoker_alacrity") then
				ActionInvokeSpell("invoker_alacrity")
				return
			elseif not IsSpellInvoked(hForgeSpirit) and CanInvokeSpell("invoker_forge_spirit") then
				ActionInvokeSpell("invoker_forge_spirit")
				return
			end
		end

		-- Roaming or initiating: invoke Tornado or Cold Snap
		if npcBot:GetActiveMode() == BOT_MODE_ROAM then
			if not IsSpellInvoked(hTornado) and CanInvokeSpell("invoker_tornado") then
				ActionInvokeSpell("invoker_tornado")
				return
			elseif not IsSpellInvoked(hColdSnap) and CanInvokeSpell("invoker_cold_snap") then
				ActionInvokeSpell("invoker_cold_snap")
				return
			end
		end
	end

	-- ------------------------------------------------------------------------
	-- Passive Orb Maintenance (Out of Combat / Default State)
	-- ------------------------------------------------------------------------
	local healthPct = npcBot:GetHealth() / npcBot:GetMaxHealth()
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

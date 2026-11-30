----------------------------------------------------------------------------
--	Ranked Matchmaking AI - Modernized for Dota 2 7.42
--	Hero: Invoker
----------------------------------------------------------------------------
-- 7.42 Ability Upgrades:
-- Aghanim's Shard: EMP pulls enemies towards center and deals bonus damage per mana burned; Sun Strike spawns a Forge Spirit on hero hit; Ghost Walk deals Ice Wall DPS.
-- Aghanim's Scepter: Upgrades spells (Sun Strike gains Cataclysm, Ice Wall upgrades to Ice Floe, Tornado adds twisters) and grants +1 max level to Quas, Wex, and Exort.
----------------------------------------------------------------------------
local X = {}

X.ItemsToBuy =
{
	"item_null_talisman",
	"item_tango",
	"item_hand_of_midas",
	"item_boots",
	"item_travel_boots",
	"item_ultimate_scepter",
	"item_black_king_bar",
	"item_aghanims_shard",
	"item_sphere",
	"item_cyclone",
	"item_ultimate_scepter_2",
	"item_sheepstick",
	"item_wind_waker",
}

return X

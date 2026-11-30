local bot = GetBot()

if bot:IsInvulnerable() or bot:IsHero() == false or bot:IsIllusion()
then
	return
end

local ItemPurchaseSystem = dofile(GetScriptDirectory() .. "/util/ItemPurchaseSystem")

if bot:IsHero() then
	local heroShortName = string.gsub(bot:GetUnitName(), "npc_dota_hero_", "")
	local ok, heroInfo = pcall(require, GetScriptDirectory() .. "/hero/items/" .. heroShortName)
	if ok and heroInfo and heroInfo.ItemsToBuy then
		ItemPurchaseSystem.CreateItemInformationTable(bot, heroInfo.ItemsToBuy)
	else
		-- Safe fallback to default template for any modern hero without a dedicated build file
		local fallbackOk, fallbackInfo = pcall(require, GetScriptDirectory() .. "/hero/items/_template")
		if fallbackOk and fallbackInfo and fallbackInfo.ItemsToBuy then
			ItemPurchaseSystem.CreateItemInformationTable(bot, fallbackInfo.ItemsToBuy)
		end
	end
end

ItemPurchaseThink = ItemPurchaseSystem.ItemPurchaseExtend
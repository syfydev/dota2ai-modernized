local bot = GetBot()

if bot:IsInvulnerable() or bot:IsHero() == false or bot:IsIllusion()
then
	return
end

local ItemPurchaseSystem = dofile(GetScriptDirectory() .. "/util/ItemPurchaseSystem")

if bot:IsHero() then
	local heroShortName = string.gsub(bot:GetUnitName(), "npc_dota_hero_", "")
	local modulePath = GetScriptDirectory() .. "/hero/items/" .. heroShortName
	local ok, heroInfo = pcall(require, modulePath)
	if ok and heroInfo and heroInfo.ItemsToBuy then
		ItemPurchaseSystem.CreateItemInformationTable(bot, heroInfo.ItemsToBuy)
	else
		local errStr = tostring(heroInfo)
		-- If error is NOT a missing file, it's a real syntax or runtime error in an existing hero file!
		if not string.find(errStr, "not found") and not string.find(errStr, "no file") then
			print("[CRITICAL ERROR] Failed to load hero item build for " .. heroShortName .. ": " .. errStr)
		end
		-- Safe fallback to default template so game session does not crash
		local fallbackOk, fallbackInfo = pcall(require, GetScriptDirectory() .. "/hero/items/_template")
		if fallbackOk and fallbackInfo and fallbackInfo.ItemsToBuy then
			ItemPurchaseSystem.CreateItemInformationTable(bot, fallbackInfo.ItemsToBuy)
		end
	end
end

ItemPurchaseThink = ItemPurchaseSystem.ItemPurchaseExtend
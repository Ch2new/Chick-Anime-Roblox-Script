--!strict
-- The prompt that opens the shop at each farm's counter: the server makes it, and each
-- client hides it on farms that are not theirs.

return table.freeze({
	tag = "ShopPrompt",
	ownerAttribute = "OwnerUserId",
})

--!strict
-- The prompt that sells eggs at each farm's shop: the server makes it, and each client
-- hides it on farms that are not theirs.

return table.freeze({
	promptTag = "SellEggsPrompt",
	ownerAttribute = "OwnerUserId",
})

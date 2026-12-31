--!strict
-- The prompt that sells eggs at each farm's shop: the server makes it, and each client
-- hides it on farms that are not theirs and says how many eggs it would sell.

return table.freeze({
	tag = "SellEggsPrompt",
	ownerAttribute = "OwnerUserId",
})

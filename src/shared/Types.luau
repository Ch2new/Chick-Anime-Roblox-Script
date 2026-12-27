--!strict
-- Terms follow GLOSSARY.md in the design repository.

-- The two layer breeds (ไก่ไข่) that M1 hatches: ไก่คอล่อน and ไก่มังคุด.
export type Breed = "KhoLon" | "Mangosteen"
export type Rarity = "Common" | "Uncommon"

export type Chicken = { id: string, breed: Breed, rarity: Rarity }
export type HatchEgg = { id: string, breed: Breed, rarity: Rarity, remainingSeconds: number }

export type PlayerData = {
	coins: number,
	produceEggs: number, -- collected eggs waiting to be sold
	chickens: { Chicken },
	hatchEggs: { HatchEgg },
}

-- What the client gets: the breed of an unhatched egg stays on the server.
export type HatchEggSnapshot = { id: string, rarity: Rarity, remainingSeconds: number }

export type PlayerDataSnapshot = {
	coins: number,
	produceEggs: number,
	chickens: { Chicken },
	hatchEggs: { HatchEggSnapshot },
}

export type Reply = { ok: boolean, reason: string? }

return nil

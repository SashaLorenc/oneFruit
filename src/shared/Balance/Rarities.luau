--!strict
-- Les 6 raretés de l'équipement (GDD section 8).
-- Order : 1 = la plus commune. Chance : probabilité dans un coffre standard.

export type RarityId = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" | "Mythic"

export type Rarity = {
	Id: RarityId,
	Name: string,
	Order: number,
	Color: Color3,
	Affixes: number, -- nombre d'affixes tirés au hasard
	Multiplier: number, -- multiplie la statistique principale
	Chance: number, -- chance dans un coffre standard (la somme fait 1)
}

local List: { Rarity } = {
	{ Id = "Common", Name = "Commun", Order = 1, Color = Color3.fromRGB(170, 170, 170), Affixes = 0, Multiplier = 1.0, Chance = 0.5 },
	{ Id = "Uncommon", Name = "Peu commun", Order = 2, Color = Color3.fromRGB(90, 200, 90), Affixes = 1, Multiplier = 1.15, Chance = 0.28 },
	{ Id = "Rare", Name = "Rare", Order = 3, Color = Color3.fromRGB(70, 140, 255), Affixes = 2, Multiplier = 1.35, Chance = 0.14 },
	{ Id = "Epic", Name = "Épique", Order = 4, Color = Color3.fromRGB(170, 90, 230), Affixes = 3, Multiplier = 1.6, Chance = 0.06 },
	-- Légendaire et Mythique auront aussi un effet unique (prévu plus tard)
	{ Id = "Legendary", Name = "Légendaire", Order = 5, Color = Color3.fromRGB(255, 190, 40), Affixes = 3, Multiplier = 1.9, Chance = 0.018 },
	{ Id = "Mythic", Name = "Mythique", Order = 6, Color = Color3.fromRGB(235, 60, 60), Affixes = 4, Multiplier = 2.3, Chance = 0.002 },
}

local ById: { [string]: Rarity } = {}
for _, rarity in List do
	ById[rarity.Id] = rarity
end

return {
	List = List,
	ById = ById,
	-- Après ce nombre de coffres sans Légendaire (ou mieux), le suivant en garantit un
	LegendaryPity = 40,
}

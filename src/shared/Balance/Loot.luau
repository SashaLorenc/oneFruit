--!strict
-- Récompenses du prototype. Pour l'instant, seuls les mannequins en donnent.
-- Plus tard : ennemis, quêtes, raids et coffres auront chacun leur table ici.

export type LootTable = {
	Gold: { number }, -- { min, max }
	Ore: { number },
	ChestChance: number, -- chance de lâcher une pièce d'équipement
	ItemLevel: { number }, -- niveau d'objet de la pièce { min, max }
}

return {
	Dummy = {
		Gold = { 15, 25 },
		Ore = { 2, 4 },
		ChestChance = 0.35,
		ItemLevel = { 1, 8 },
	} :: LootTable,

	-- Le joueur ne peut équiper une pièce que si : niveau d'objet <= son niveau + 10
	LevelAllowance = 10,

	-- Taille max du sac (pour garder une sauvegarde légère)
	InventorySize = 60,

	-- Ce que reçoit un nouveau joueur pour tester la forge tout de suite
	StarterGold = 300,
	StarterOre = 30,
}

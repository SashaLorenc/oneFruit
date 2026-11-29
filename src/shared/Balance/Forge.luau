--!strict
-- Forge (GDD section 8) : amélioration de +1 à +10 et démantèlement.
-- Un échec ne détruit JAMAIS l'objet : il coûte seulement les matériaux,
-- et chaque échec ajoute +10 % de chance à la tentative suivante.

local Forge = {
	MaxUpgrade = 10,
	MainStatPerUpgrade = 0.05, -- +5 % de statistique principale par palier
	FailBonus = 0.10, -- +10 % de chance après chaque échec
}

-- Chance de réussite pour ATTEINDRE ce palier (sans bonus d'échec)
local CHANCE_TO_REACH: { [number]: number } = {
	[1] = 1,
	[2] = 1,
	[3] = 1,
	[4] = 1,
	[5] = 1,
	[6] = 0.8,
	[7] = 0.7,
	[8] = 0.6,
	[9] = 0.5,
	[10] = 0.4,
}

export type Cost = {
	Gold: number,
	Ore: number,
}

-- Coût pour passer de "current" à current + 1
function Forge.UpgradeCost(current: number, itemLevel: number, rarityOrder: number): Cost
	local step = current + 1
	local levelFactor = 1 + itemLevel / 50
	local rarityFactor = 1 + (rarityOrder - 1) * 0.25
	return {
		Gold = math.floor(30 * step ^ 1.5 * levelFactor * rarityFactor + 0.5),
		Ore = 2 + 2 * current,
	}
end

function Forge.UpgradeChance(current: number, failBonus: number?): number
	local base = CHANCE_TO_REACH[current + 1] or 0
	return math.min(1, base + (failBonus or 0))
end

-- Ce que rend un objet démantelé
function Forge.DismantleReward(itemLevel: number, rarityOrder: number, upgrade: number): Cost
	return {
		Gold = math.floor(5 * rarityOrder * (1 + itemLevel / 50) + 0.5),
		Ore = rarityOrder * 2 + upgrade,
	}
end

return Forge

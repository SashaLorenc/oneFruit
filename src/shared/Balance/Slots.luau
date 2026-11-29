--!strict
-- Les 9 emplacements d'équipement (GDD section 8) et leur statistique principale.
-- Valeur d'une statistique principale :
--   (Base + PerLevel x niveau d'objet) x multiplicateur de rareté x (1 + 5 % x amélioration)
-- Exemple : une épée commune de niveau 300 donne environ +240 % de dégâts de lame.

export type SlotId = "Sword" | "Gun" | "Gloves" | "Hat" | "Coat" | "Boots" | "Ring" | "Necklace" | "Talisman"

export type MainStat = {
	Stat: string,
	Base: number,
	PerLevel: number,
}

export type Slot = {
	Id: SlotId,
	Name: string,
	MainStats: { MainStat },
	Available: boolean, -- false = pas encore d'objets pour cet emplacement
}

local List: { Slot } = {
	{
		Id = "Sword",
		Name = "Épée",
		Available = true,
		MainStats = { { Stat = "BladeDamage", Base = 0.08, PerLevel = 0.0077 } },
	},
	{
		Id = "Gun",
		Name = "Arme à feu",
		Available = false, -- les armes à feu arriveront avec leur système de tir
		MainStats = { { Stat = "GunDamage", Base = 0.08, PerLevel = 0.0077 } },
	},
	{
		Id = "Gloves",
		Name = "Gants",
		Available = true,
		MainStats = { { Stat = "StyleDamage", Base = 0.08, PerLevel = 0.0077 } },
	},
	{
		Id = "Hat",
		Name = "Chapeau",
		Available = true,
		MainStats = { { Stat = "MaxHealth", Base = 15, PerLevel = 6 } },
	},
	{
		Id = "Coat",
		Name = "Manteau",
		Available = true,
		MainStats = {
			{ Stat = "MaxHealth", Base = 8, PerLevel = 3 },
			{ Stat = "DamageReduction", Base = 0.02, PerLevel = 0.0003 },
		},
	},
	{
		Id = "Boots",
		Name = "Bottes",
		Available = true,
		MainStats = { { Stat = "MoveSpeed", Base = 0.03, PerLevel = 0.0002 } },
	},
	{
		Id = "Ring",
		Name = "Bague",
		Available = true,
		MainStats = { { Stat = "CritChance", Base = 0.01, PerLevel = 0.0001 } },
	},
	{
		Id = "Necklace",
		Name = "Collier",
		Available = true,
		MainStats = { { Stat = "FruitDamage", Base = 0.06, PerLevel = 0.0055 } },
	},
	{
		Id = "Talisman",
		Name = "Talisman maudit",
		Available = false, -- effets spéciaux uniques : plus tard
		MainStats = {},
	},
}

local ById: { [string]: Slot } = {}
for _, slot in List do
	ById[slot.Id] = slot
end

return {
	List = List,
	ById = ById,
}

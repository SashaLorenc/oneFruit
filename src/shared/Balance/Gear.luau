--!strict
-- Catalogue des modèles d'équipement. Chaque objet que le joueur possède est
-- une COPIE d'un de ces modèles avec sa propre rareté, son niveau, ses affixes.
--
-- Ajouter un équipement = ajouter une entrée ici, rien d'autre.
--   Slot      : emplacement (voir Slots.luau)
--   Power     : multiplie la statistique principale de l'emplacement (1 = normal)
--   Moveset   : pour Épée et Gants, l'id du jeu de coups dans Items.luau
--   Visual    : modèle 3D attaché à la main (voir WeaponVisuals.luau)
--   Drop      : false = ne tombe pas des coffres (objet de départ, de quête...)

export type GearBase = {
	Id: string,
	Name: string,
	Slot: string,
	Power: number,
	Moveset: string?,
	Visual: string?,
	Drop: boolean,
}

local List: { GearBase } = {
	-- Épées (utilisent le jeu de coups du sabre)
	{ Id = "RustyCutlass", Name = "Sabre rouillé", Slot = "Sword", Power = 1, Moveset = "Cutlass", Visual = "Cutlass", Drop = true },
	{ Id = "BoardingSaber", Name = "Sabre d'abordage", Slot = "Sword", Power = 1.1, Moveset = "Cutlass", Visual = "Cutlass", Drop = true },

	-- Gants (style de combat aux poings)
	{ Id = "LeatherWraps", Name = "Bandages de cuir", Slot = "Gloves", Power = 1, Moveset = "Fists", Drop = true },
	{ Id = "BrassKnuckles", Name = "Poings de laiton", Slot = "Gloves", Power = 1.1, Moveset = "Fists", Drop = true },

	-- Protections
	{ Id = "WornTricorn", Name = "Tricorne usé", Slot = "Hat", Power = 1, Drop = true },
	{ Id = "DeckhandCoat", Name = "Veste de matelot", Slot = "Coat", Power = 1, Drop = true },
	{ Id = "DeckBoots", Name = "Bottes de pont", Slot = "Boots", Power = 1, Drop = true },

	-- Bijoux
	{ Id = "CopperRing", Name = "Anneau de cuivre", Slot = "Ring", Power = 1, Drop = true },
	{ Id = "ShellNecklace", Name = "Collier de coquillages", Slot = "Necklace", Power = 1, Drop = true },
}

local ById: { [string]: GearBase } = {}
local Droppable: { GearBase } = {}
for _, base in List do
	ById[base.Id] = base
	if base.Drop then
		table.insert(Droppable, base)
	end
end

return {
	List = List,
	ById = ById,
	Droppable = Droppable,
	-- Ce que reçoit un nouveau joueur (équipé automatiquement)
	Starter = { "RustyCutlass", "LeatherWraps" },
}

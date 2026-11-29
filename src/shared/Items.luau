--!strict
-- Catalogue de tous les objets de combat (armes, fruits).
-- Ajouter une nouvelle arme = ajouter une entrée ici. Le serveur et le client
-- lisent tous les deux ce fichier, mais SEUL le serveur décide des dégâts.

export type ComboHit = {
	Damage: number, -- dégâts de base de ce coup
	Range: number, -- portée devant le joueur (studs)
	Width: number, -- largeur de la zone touchée (studs)
	Windup: number, -- délai avant que le coup touche (secondes)
	Recovery: number, -- délai avant le coup suivant (secondes)
	Knockback: number?, -- recul appliqué à la cible (optionnel)
}

export type SkillKind = "Projectile" | "Dash" | "Burst"

export type Skill = {
	Id: string,
	Name: string,
	Key: string, -- nom d'une Enum.KeyCode, ex. "Z"
	Kind: SkillKind,
	Cooldown: number,
	Damage: number,
	Windup: number,
	Range: number,
	Speed: number?, -- Projectile : vitesse (studs/s)
	Radius: number?, -- Projectile / Burst : rayon
	Knockback: number?,
}

export type ItemKind = "Weapon" | "Fruit"

-- Famille de dégâts : décide quel bonus d'équipement s'applique
-- (Blade = dégâts de lame, Style = dégâts de style, Fruit = dégâts de fruit)
export type DamageCategory = "Blade" | "Style" | "Fruit" | "Gun"

export type Item = {
	Id: string,
	Name: string,
	Kind: ItemKind,
	Category: DamageCategory,
	Combo: { ComboHit }?, -- uniquement pour les armes (clic gauche)
	Skills: { Skill },
	Visual: string?, -- nom du visuel à attacher à la main (voir WeaponVisuals)
}

local Items: { [string]: Item } = {}

Items.Fists = {
	Id = "Fists",
	Name = "Poings",
	Kind = "Weapon",
	Category = "Style",
	Combo = {
		{ Damage = 6, Range = 5, Width = 5, Windup = 0.08, Recovery = 0.25 },
		{ Damage = 6, Range = 5, Width = 5, Windup = 0.08, Recovery = 0.25 },
		{ Damage = 7, Range = 5, Width = 5, Windup = 0.08, Recovery = 0.25 },
		{ Damage = 11, Range = 6, Width = 6, Windup = 0.12, Recovery = 0.45, Knockback = 45 },
	},
	Skills = {},
}

Items.Cutlass = {
	Id = "Cutlass",
	Name = "Sabre de mousse",
	Kind = "Weapon",
	Category = "Blade",
	Visual = "Cutlass",
	Combo = {
		{ Damage = 10, Range = 7, Width = 7, Windup = 0.1, Recovery = 0.32 },
		{ Damage = 10, Range = 7, Width = 7, Windup = 0.1, Recovery = 0.32 },
		{ Damage = 16, Range = 8, Width = 8, Windup = 0.15, Recovery = 0.55, Knockback = 55 },
	},
	Skills = {
		{
			Id = "CutlassDash",
			Name = "Entaille éclair",
			Key = "E",
			Kind = "Dash",
			Cooldown = 6,
			Damage = 22,
			Windup = 0.1,
			Range = 22,
			Knockback = 30,
		},
	},
}

Items.EmberFruit = {
	Id = "EmberFruit",
	Name = "Fruit Braise",
	Kind = "Fruit",
	Category = "Fruit",
	Skills = {
		{
			Id = "EmberBall",
			Name = "Boule de braise",
			Key = "Z",
			Kind = "Projectile",
			Cooldown = 4,
			Damage = 25,
			Windup = 0.15,
			Range = 140,
			Speed = 110,
			Radius = 2.5,
			Knockback = 35,
		},
		{
			Id = "EmberBurst",
			Name = "Éruption",
			Key = "X",
			Kind = "Burst",
			Cooldown = 8,
			Damage = 18,
			Windup = 0.25,
			Range = 0,
			Radius = 14,
			Knockback = 70,
		},
	},
}

-- Jeux de coups des armes. Les objets que le joueur porte (Sabre rouillé,
-- Poings de laiton...) sont dans Balance/Gear.luau et pointent vers ces jeux de coups.
local WeaponOrder = { "Fists", "Cutlass" }

local module = {
	ById = Items,
	WeaponOrder = WeaponOrder,
}

function module.Get(id: string): Item?
	return Items[id]
end

-- Cherche une compétence par son Id dans un objet donné
function module.FindSkill(item: Item?, skillId: string): Skill?
	if not item then
		return nil
	end
	for _, skill in item.Skills do
		if skill.Id == skillId then
			return skill
		end
	end
	return nil
end

return module

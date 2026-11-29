--!strict
-- Toutes les statistiques que l'équipement peut donner.
-- Les pourcentages sont stockés en fraction : 0.05 = 5 %.

export type StatId =
	"BladeDamage"
	| "StyleDamage"
	| "GunDamage"
	| "FruitDamage"
	| "MaxHealth"
	| "MaxHealthPct"
	| "DamageReduction"
	| "MoveSpeed"
	| "CritChance"
	| "CritDamage"
	| "CooldownReduction"
	| "LifeSteal"
	| "BossDamage"
	| "ShipDamage"
	| "GoldGain"

export type StatInfo = {
	Name: string,
	Percent: boolean, -- affichage en % ou en nombre
	-- Affixe : valeurs min et max (GDD section 8). nil = jamais tiré comme affixe
	AffixMin: number?,
	AffixMax: number?,
	-- false = la statistique existe mais le jeu ne l'utilise pas encore
	-- (pas de boss ni de navires) : elle n'est pas tirée comme affixe.
	Active: boolean,
}

local Info: { [string]: StatInfo } = {
	BladeDamage = { Name = "Dégâts de lame", Percent = true, Active = true },
	StyleDamage = { Name = "Dégâts de style", Percent = true, Active = true },
	GunDamage = { Name = "Dégâts de tir", Percent = true, Active = false },
	FruitDamage = { Name = "Dégâts de fruit", Percent = true, AffixMin = 0.03, AffixMax = 0.12, Active = true },
	MaxHealth = { Name = "PV", Percent = false, Active = true },
	MaxHealthPct = { Name = "PV max", Percent = true, AffixMin = 0.02, AffixMax = 0.10, Active = true },
	DamageReduction = { Name = "Réduction de dégâts", Percent = true, Active = true },
	MoveSpeed = { Name = "Vitesse de déplacement", Percent = true, AffixMin = 0.02, AffixMax = 0.08, Active = true },
	CritChance = { Name = "Chance de critique", Percent = true, AffixMin = 0.01, AffixMax = 0.06, Active = true },
	CritDamage = { Name = "Dégâts critiques", Percent = true, AffixMin = 0.05, AffixMax = 0.25, Active = true },
	CooldownReduction = { Name = "Recharge des compétences", Percent = true, AffixMin = 0.02, AffixMax = 0.10, Active = true },
	LifeSteal = { Name = "Vol de vie", Percent = true, AffixMin = 0.005, AffixMax = 0.03, Active = true },
	BossDamage = { Name = "Dégâts aux boss", Percent = true, AffixMin = 0.03, AffixMax = 0.15, Active = false },
	ShipDamage = { Name = "Dégâts aux navires", Percent = true, AffixMin = 0.05, AffixMax = 0.20, Active = false },
	GoldGain = { Name = "Gain d'or", Percent = true, AffixMin = 0.05, AffixMax = 0.20, Active = true },
}

-- Ordre d'affichage dans l'interface
local Order: { string } = {
	"BladeDamage",
	"StyleDamage",
	"FruitDamage",
	"GunDamage",
	"MaxHealth",
	"MaxHealthPct",
	"DamageReduction",
	"CritChance",
	"CritDamage",
	"CooldownReduction",
	"LifeSteal",
	"MoveSpeed",
	"GoldGain",
	"BossDamage",
	"ShipDamage",
}

-- Valeurs de base d'un joueur sans équipement (GDD section 4)
local Base: { [string]: number } = {
	CritChance = 0.05,
	CritDamage = 0.5, -- critique = 150 % des dégâts
}

-- Plafonds de sécurité
local Caps: { [string]: number } = {
	DamageReduction = 0.6, -- GDD : réduction plafonnée à 60 %
	CooldownReduction = 0.4,
	CritChance = 0.75,
	LifeSteal = 0.15,
	MoveSpeed = 0.5,
}

-- Liste des statistiques qu'on peut tirer comme affixe
local AffixPool: { string } = {}
for _, id in Order do
	local info = Info[id]
	if info.Active and info.AffixMin and info.AffixMax then
		table.insert(AffixPool, id)
	end
end

local function format(statId: string, value: number): string
	local info = Info[statId]
	if info and info.Percent then
		local pct = value * 100
		local text = if math.abs(pct - math.floor(pct + 0.5)) < 0.05
			then tostring(math.floor(pct + 0.5))
			else string.format("%.1f", pct)
		return `{if value >= 0 then "+" else ""}{(text:gsub("%.", ","))} %`
	end
	return `{if value >= 0 then "+" else ""}{math.floor(value + 0.5)}`
end

return {
	-- Joueur sans équipement (GDD : 120 PV au niveau 1)
	PlayerBaseHealth = 120,
	PlayerBaseWalkSpeed = 16,

	Info = Info,
	Order = Order,
	Base = Base,
	Caps = Caps,
	AffixPool = AffixPool,
	Format = format,
}

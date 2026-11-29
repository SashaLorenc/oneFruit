--!strict
-- Calcul des statistiques d'une pièce d'équipement et du total porté.
-- Partagé : le serveur l'utilise pour le combat, le client pour l'affichage.
-- Les deux obtiennent donc exactement les mêmes chiffres.

local Forge = require(script.Parent.Parent.Balance.Forge)
local Gear = require(script.Parent.Parent.Balance.Gear)
local Rarities = require(script.Parent.Parent.Balance.Rarities)
local Slots = require(script.Parent.Parent.Balance.Slots)
local StatsBalance = require(script.Parent.Parent.Balance.Stats)

export type Affix = {
	Stat: string,
	Value: number,
}

-- Une pièce possédée par un joueur (c'est ce qui est sauvegardé)
export type GearItem = {
	Uid: string, -- identifiant unique de la pièce
	Base: string, -- id du modèle dans Balance/Gear
	Rarity: string,
	Level: number, -- niveau d'objet
	Upgrade: number, -- +0 à +10
	FailBonus: number, -- bonus de chance accumulé par les échecs de forge
	Affixes: { Affix },
}

export type StatMap = { [string]: number }

local GearItem = {}

function GearItem.GetBase(item: GearItem): Gear.GearBase?
	return Gear.ById[item.Base]
end

function GearItem.GetRarity(item: GearItem): Rarities.Rarity
	return Rarities.ById[item.Rarity] or Rarities.List[1]
end

function GearItem.GetSlot(item: GearItem): string?
	local base = Gear.ById[item.Base]
	return if base then base.Slot else nil
end

-- Statistiques principales seules (dépendent du niveau, de la rareté, de l'amélioration)
function GearItem.MainStats(item: GearItem): StatMap
	local result: StatMap = {}
	local base = Gear.ById[item.Base]
	local slot = base and Slots.ById[base.Slot]
	if not base or not slot then
		return result
	end
	local rarity = GearItem.GetRarity(item)
	local upgradeFactor = 1 + Forge.MainStatPerUpgrade * item.Upgrade
	for _, main in slot.MainStats do
		local value = (main.Base + main.PerLevel * item.Level) * base.Power * rarity.Multiplier * upgradeFactor
		result[main.Stat] = (result[main.Stat] or 0) + value
	end
	return result
end

-- Statistiques complètes de la pièce (principales + affixes)
function GearItem.Stats(item: GearItem): StatMap
	local result = GearItem.MainStats(item)
	for _, affix in item.Affixes do
		result[affix.Stat] = (result[affix.Stat] or 0) + affix.Value
	end
	return result
end

-- Total de tout ce qui est porté, avec les valeurs de base et les plafonds
function GearItem.Total(items: { GearItem }): StatMap
	local total: StatMap = {}
	for statId in StatsBalance.Info do
		total[statId] = StatsBalance.Base[statId] or 0
	end
	for _, item in items do
		for statId, value in GearItem.Stats(item) do
			total[statId] = (total[statId] or 0) + value
		end
	end
	for statId, cap in StatsBalance.Caps do
		total[statId] = math.min(total[statId] or 0, cap)
	end
	return total
end

-- Nom affiché, ex. "Sabre rouillé +3"
function GearItem.DisplayName(item: GearItem): string
	local base = Gear.ById[item.Base]
	local name = if base then base.Name else item.Base
	return if item.Upgrade > 0 then `{name} +{item.Upgrade}` else name
end

-- Le joueur a-t-il le niveau pour porter cette pièce ?
function GearItem.CanWear(item: GearItem, playerLevel: number, allowance: number): boolean
	return item.Level <= playerLevel + allowance
end

-- Vérifie qu'une pièce (venant d'une sauvegarde) est cohérente
function GearItem.IsValid(item: any): boolean
	if typeof(item) ~= "table" then
		return false
	end
	if typeof(item.Uid) ~= "string" or typeof(item.Base) ~= "string" or typeof(item.Rarity) ~= "string" then
		return false
	end
	if not Gear.ById[item.Base] or not Rarities.ById[item.Rarity] then
		return false
	end
	if typeof(item.Level) ~= "number" or typeof(item.Upgrade) ~= "number" or typeof(item.Affixes) ~= "table" then
		return false
	end
	return true
end

return GearItem

--!strict
-- Fabrique les pièces d'équipement : tirage de la rareté, des affixes, du modèle.
-- Uniquement côté serveur : le client ne peut jamais créer d'objet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gear = require(ReplicatedStorage.Shared.Balance.Gear)
local Rarities = require(ReplicatedStorage.Shared.Balance.Rarities)
local StatsBalance = require(ReplicatedStorage.Shared.Balance.Stats)
local GearItem = require(ReplicatedStorage.Shared.Gear.GearItem)

export type RollState = {
	ChestsSinceLegendary: number, -- compteur de la protection contre la malchance
}

local GearFactory = {}

local rng = Random.new()

-- Arrondi à 3 décimales pour garder des valeurs propres dans la sauvegarde
local function round3(n: number): number
	return math.floor(n * 1000 + 0.5) / 1000
end

local function rollAffixes(count: number, exclude: { [string]: boolean }): { GearItem.Affix }
	local pool = {}
	for _, statId in StatsBalance.AffixPool do
		if not exclude[statId] then
			table.insert(pool, statId)
		end
	end
	local affixes: { GearItem.Affix } = {}
	for _ = 1, math.min(count, #pool) do
		local index = rng:NextInteger(1, #pool)
		local statId = table.remove(pool, index) :: string
		local info = StatsBalance.Info[statId]
		local min, max = info.AffixMin :: number, info.AffixMax :: number
		table.insert(affixes, { Stat = statId, Value = round3(min + (max - min) * rng:NextNumber()) })
	end
	return affixes
end

-- Tire une rareté selon les chances du GDD, avec la protection contre la malchance
function GearFactory.RollRarity(state: RollState?): string
	local legendary = Rarities.ById.Legendary
	if state and state.ChestsSinceLegendary >= Rarities.LegendaryPity then
		state.ChestsSinceLegendary = 0
		-- garanti au moins Légendaire (Mythique reste possible)
		local mythic = Rarities.ById.Mythic
		return if rng:NextNumber() < mythic.Chance / (mythic.Chance + legendary.Chance) then "Mythic" else "Legendary"
	end

	local roll = rng:NextNumber()
	local chosen = Rarities.List[1]
	local cumulative = 0
	for _, rarity in Rarities.List do
		cumulative += rarity.Chance
		if roll < cumulative then
			chosen = rarity
			break
		end
	end

	if state then
		if chosen.Order >= legendary.Order then
			state.ChestsSinceLegendary = 0
		else
			state.ChestsSinceLegendary += 1
		end
	end
	return chosen.Id
end

-- Crée une pièce précise. uid doit être unique pour le joueur.
function GearFactory.Create(uid: string, baseId: string, rarityId: string, itemLevel: number): GearItem.GearItem
	local rarity = Rarities.ById[rarityId] or Rarities.List[1]
	local item: GearItem.GearItem = {
		Uid = uid,
		Base = baseId,
		Rarity = rarity.Id,
		Level = math.max(1, math.floor(itemLevel)),
		Upgrade = 0,
		FailBonus = 0,
		Affixes = {},
	}
	-- Un affixe ne double pas la statistique principale de la pièce
	local exclude: { [string]: boolean } = {}
	for statId in GearItem.MainStats(item) do
		exclude[statId] = true
	end
	item.Affixes = rollAffixes(rarity.Affixes, exclude)
	return item
end

-- Crée une pièce au hasard (modèle et rareté tirés au sort)
function GearFactory.CreateRandom(uid: string, itemLevel: number, state: RollState?): GearItem.GearItem
	local base = Gear.Droppable[rng:NextInteger(1, #Gear.Droppable)]
	return GearFactory.Create(uid, base.Id, GearFactory.RollRarity(state), itemLevel)
end

function GearFactory.RandomInt(range: { number }): number
	return rng:NextInteger(range[1], range[2])
end

function GearFactory.Chance(p: number): boolean
	return rng:NextNumber() < p
end

return GearFactory

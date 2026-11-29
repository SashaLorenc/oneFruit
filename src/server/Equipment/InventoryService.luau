--!strict
-- Le sac du joueur : butin, équiper / retirer, forge (amélioration) et démantèlement.
-- Le client ne fait que DEMANDER (InventoryAction). Le serveur vérifie tout :
-- que l'objet t'appartient, que tu as l'or et le minerai, et tire les chances lui-même.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Forge = require(ReplicatedStorage.Shared.Balance.Forge)
local Gear = require(ReplicatedStorage.Shared.Balance.Gear)
local Loot = require(ReplicatedStorage.Shared.Balance.Loot)
local Slots = require(ReplicatedStorage.Shared.Balance.Slots)
local GearItem = require(ReplicatedStorage.Shared.Gear.GearItem)
local DataService = require(script.Parent.Parent.Data.DataService)
local EquipmentService = require(script.Parent.EquipmentService)
local GearFactory = require(script.Parent.GearFactory)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local InventoryAction = Remotes:WaitForChild("InventoryAction") :: RemoteFunction
local InventoryState = Remotes:WaitForChild("InventoryState") :: RemoteEvent

type PlayerData = DataService.PlayerData

export type ActionResult = {
	Ok: boolean,
	Message: string?,
	Success: boolean?, -- forge : l'amélioration a-t-elle réussi ?
}

local MAX_ACTIONS_PER_SECOND = 8

local InventoryService = {}

local rate: { [Player]: { Start: number, Count: number } } = {}

local function itemCount(data: PlayerData): number
	local n = 0
	for _ in data.Items do
		n += 1
	end
	return n
end

local function newUid(data: PlayerData): string
	local uid = "g" .. tostring(data.NextUid) -- "g12" : clé texte (jamais un nombre) pour la sauvegarde
	data.NextUid += 1
	return uid
end

-- Envoie au client une copie complète de son sac (petit : 60 objets max)
local function sendSnapshot(player: Player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local list = {}
	for _, item in data.Items do
		table.insert(list, item)
	end
	InventoryState:FireClient(player, "Snapshot", {
		Gold = data.Gold,
		Ore = data.Ore,
		Level = data.Level,
		Items = list,
		Equipped = data.Equipped,
		Active = EquipmentService.GetActive(player),
		Stats = EquipmentService.GetStats(player),
		InventorySize = Loot.InventorySize,
		CanUseTestTools = RunService:IsStudio(),
	})
end

local function notify(player: Player, text: string, rarityId: string?)
	InventoryState:FireClient(player, "Notice", { Text = text, Rarity = rarityId })
end

-- Ajoute une pièce au sac. Renvoie la pièce, ou nil si le sac est plein.
function InventoryService.AddItem(player: Player, item: GearItem.GearItem): GearItem.GearItem?
	local data = DataService.Get(player)
	if not data or itemCount(data) >= Loot.InventorySize then
		return nil
	end
	data.Items[item.Uid] = item
	return item
end

-- Donne une pièce au hasard (coffre)
function InventoryService.GiveRandomItem(player: Player, itemLevel: number): GearItem.GearItem?
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	if itemCount(data) >= Loot.InventorySize then
		notify(player, "Ton sac est plein ! Démantèle des objets pour faire de la place.")
		return nil
	end
	local rollState = { ChestsSinceLegendary = data.ChestsSinceLegendary }
	local item = GearFactory.CreateRandom(newUid(data), itemLevel, rollState)
	data.ChestsSinceLegendary = rollState.ChestsSinceLegendary
	InventoryService.AddItem(player, item)
	local rarity = GearItem.GetRarity(item)
	notify(player, `Butin : {GearItem.DisplayName(item)} ({rarity.Name}, niv. {item.Level})`, rarity.Id)
	return item
end

-- Récompense d'un ennemi vaincu (or, minerai, chance de pièce)
function InventoryService.GrantLoot(player: Player, lootTable: Loot.LootTable)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local stats = EquipmentService.GetStats(player)
	local gold = math.floor(GearFactory.RandomInt(lootTable.Gold) * (1 + (stats.GoldGain or 0)) + 0.5)
	local ore = GearFactory.RandomInt(lootTable.Ore)
	data.Gold += gold
	data.Ore += ore
	notify(player, `+{gold} or  ·  +{ore} minerai`)
	if GearFactory.Chance(lootTable.ChestChance) then
		InventoryService.GiveRandomItem(player, GearFactory.RandomInt(lootTable.ItemLevel))
	end
	sendSnapshot(player)
end

local function giveStarter(player: Player, data: PlayerData)
	if data.StarterGiven then
		return
	end
	data.StarterGiven = true
	data.Gold += Loot.StarterGold
	data.Ore += Loot.StarterOre
	for _, baseId in Gear.Starter do
		local base = Gear.ById[baseId]
		if base then
			local item = GearFactory.Create(newUid(data), baseId, "Common", 1)
			data.Items[item.Uid] = item
			data.Equipped[base.Slot] = item.Uid
		end
	end
end

---------------------------------------------------------------------------
-- Actions demandées par le client
---------------------------------------------------------------------------

local function getOwnedItem(data: PlayerData, uid: any): GearItem.GearItem?
	if typeof(uid) ~= "string" then
		return nil
	end
	return data.Items[uid]
end

local function isEquipped(data: PlayerData, uid: string): boolean
	for _, equippedUid in data.Equipped do
		if equippedUid == uid then
			return true
		end
	end
	return false
end

local actions: { [string]: (player: Player, data: PlayerData, payload: any) -> ActionResult } = {}

actions.Equip = function(player, data, uid)
	local item = getOwnedItem(data, uid)
	if not item then
		return { Ok = false, Message = "Objet introuvable." }
	end
	local slotId = GearItem.GetSlot(item)
	local slot = slotId and Slots.ById[slotId]
	if not slotId or not slot or not slot.Available then
		return { Ok = false, Message = "Cet emplacement n'est pas encore disponible." }
	end
	if not GearItem.CanWear(item, data.Level, Loot.LevelAllowance) then
		return { Ok = false, Message = `Niveau trop bas : il faut le niveau {item.Level - Loot.LevelAllowance}.` }
	end
	data.Equipped[slotId] = item.Uid
	EquipmentService.Refresh(player)
	return { Ok = true }
end

actions.Unequip = function(player, data, slotId)
	if typeof(slotId) ~= "string" or not Slots.ById[slotId] then
		return { Ok = false, Message = "Emplacement inconnu." }
	end
	data.Equipped[slotId] = nil
	EquipmentService.Refresh(player)
	return { Ok = true }
end

actions.Upgrade = function(player, data, uid)
	local item = getOwnedItem(data, uid)
	if not item then
		return { Ok = false, Message = "Objet introuvable." }
	end
	if item.Upgrade >= Forge.MaxUpgrade then
		return { Ok = false, Message = "Cet objet est déjà au maximum (+10)." }
	end
	local rarity = GearItem.GetRarity(item)
	local cost = Forge.UpgradeCost(item.Upgrade, item.Level, rarity.Order)
	if data.Gold < cost.Gold or data.Ore < cost.Ore then
		return { Ok = false, Message = `Il faut {cost.Gold} or et {cost.Ore} minerai.` }
	end
	data.Gold -= cost.Gold
	data.Ore -= cost.Ore

	local chance = Forge.UpgradeChance(item.Upgrade, item.FailBonus)
	if GearFactory.Chance(chance) then
		item.Upgrade += 1
		item.FailBonus = 0
		if isEquipped(data, item.Uid) then
			EquipmentService.Refresh(player)
		end
		return { Ok = true, Success = true, Message = `Réussite ! {GearItem.DisplayName(item)}` }
	end
	-- Échec : l'objet n'est JAMAIS détruit, on gagne juste +10 % pour la prochaine fois
	item.FailBonus = (item.FailBonus or 0) + Forge.FailBonus
	return {
		Ok = true,
		Success = false,
		Message = `Échec... l'objet est intact. Prochaine tentative : +{math.floor(item.FailBonus * 100 + 0.5)} % de chance.`,
	}
end

actions.Dismantle = function(_player, data, uid)
	local item = getOwnedItem(data, uid)
	if not item then
		return { Ok = false, Message = "Objet introuvable." }
	end
	if isEquipped(data, item.Uid) then
		return { Ok = false, Message = "Retire l'objet avant de le démanteler." }
	end
	local reward = Forge.DismantleReward(item.Level, GearItem.GetRarity(item).Order, item.Upgrade)
	data.Items[item.Uid] = nil
	data.Gold += reward.Gold
	data.Ore += reward.Ore
	return { Ok = true, Message = `Démantelé : +{reward.Gold} or, +{reward.Ore} minerai.` }
end

-- Outil de test, UNIQUEMENT dans Studio : donne un coffre (une pièce au hasard)
actions.TestChest = function(player, _data, _payload)
	if not RunService:IsStudio() then
		return { Ok = false }
	end
	InventoryService.GiveRandomItem(player, GearFactory.RandomInt(Loot.Dummy.ItemLevel))
	return { Ok = true }
end

-- Outil de test, UNIQUEMENT dans Studio : donne de l'or et du minerai
actions.TestMaterials = function(_player, data, _payload)
	if not RunService:IsStudio() then
		return { Ok = false }
	end
	data.Gold += 1000
	data.Ore += 100
	return { Ok = true, Message = "+1000 or, +100 minerai (test)." }
end

local function rateLimited(player: Player): boolean
	local now = os.clock()
	local entry = rate[player]
	if entry == nil or now - entry.Start >= 1 then
		local fresh = { Start = now, Count = 0 }
		rate[player] = fresh
		entry = fresh
	end
	local current = entry :: { Start: number, Count: number }
	current.Count += 1
	return current.Count > MAX_ACTIONS_PER_SECOND
end

function InventoryService.Start()
	InventoryAction.OnServerInvoke = function(player: Player, action: any, payload: any): ActionResult
		if typeof(action) ~= "string" or rateLimited(player) then
			return { Ok = false }
		end
		local handler = actions[action]
		local data = DataService.Get(player)
		if not handler or not data then
			return { Ok = false, Message = "Sauvegarde pas encore chargée." }
		end
		-- Aucune action n'attend (pas de yield) : elles s'exécutent d'un bloc,
		-- donc impossible de dupliquer un objet en spammant.
		local result = handler(player, data, payload)
		sendSnapshot(player)
		return result
	end

	DataService.Loaded:Connect(function(player: Player, data: PlayerData)
		giveStarter(player, data)
		EquipmentService.InitPlayer(player)
		sendSnapshot(player)
	end)

	-- Le client redemande son sac quand il est prêt (évite de rater le premier envoi)
	InventoryState.OnServerEvent:Connect(function(player: Player, request: any)
		if request == "Refresh" and not rateLimited(player) then
			sendSnapshot(player)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		rate[player] = nil
	end)
end

return InventoryService

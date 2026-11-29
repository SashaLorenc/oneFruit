--!strict
-- Gère ce que chaque joueur possède et porte (arme, fruit).
-- C'est la base du futur système d'équipement : armures, accessoires,
-- améliorations... viendront modifier GetStats() sans toucher au combat.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local WeaponVisuals = require(script.Parent.WeaponVisuals)

local PlayerState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayerState") :: RemoteEvent

export type Loadout = {
	Weapon: string,
	Fruit: string?,
	Owned: { [string]: boolean },
}

export type Stats = {
	DamageMultiplier: number,
	DamageReduction: number, -- 0.2 = -20 % de dégâts reçus
}

-- Équipement de départ du prototype
local STARTER_OWNED = { "Fists", "Cutlass" }
local STARTER_FRUIT = "EmberFruit"

local loadouts: { [Player]: Loadout } = {}

local EquipmentService = {}

local function sendState(player: Player)
	local loadout = loadouts[player]
	if loadout then
		PlayerState:FireClient(player, {
			Weapon = loadout.Weapon,
			Fruit = loadout.Fruit,
		})
	end
end

local function refreshVisual(player: Player)
	local loadout = loadouts[player]
	local character = player.Character
	if loadout and character then
		local item = Items.Get(loadout.Weapon)
		WeaponVisuals.Apply(character, item and item.Visual)
	end
end

function EquipmentService.GetLoadout(player: Player): Loadout?
	return loadouts[player]
end

function EquipmentService.GetWeapon(player: Player): Items.Item
	local loadout = loadouts[player]
	local item = loadout and Items.Get(loadout.Weapon)
	return item or (Items.Get("Fists") :: Items.Item)
end

function EquipmentService.GetFruit(player: Player): Items.Item?
	local loadout = loadouts[player]
	return if loadout and loadout.Fruit then Items.Get(loadout.Fruit) else nil
end

-- Statistiques calculées à partir de l'équipement porté.
-- Pour l'instant neutres : c'est ici qu'on ajoutera armures / accessoires.
function EquipmentService.GetStats(_player: Player): Stats
	return {
		DamageMultiplier = 1,
		DamageReduction = 0,
	}
end

function EquipmentService.EquipWeapon(player: Player, itemId: string): boolean
	local loadout = loadouts[player]
	local item = Items.Get(itemId)
	if not loadout or not item or item.Kind ~= "Weapon" or not loadout.Owned[itemId] then
		return false
	end
	if loadout.Weapon == itemId then
		return true
	end
	loadout.Weapon = itemId
	refreshVisual(player)
	sendState(player)
	return true
end

function EquipmentService.Start()
	local function onPlayer(player: Player)
		local owned = {}
		for _, id in STARTER_OWNED do
			owned[id] = true
		end
		loadouts[player] = { Weapon = "Fists", Fruit = STARTER_FRUIT, Owned = owned }

		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("HumanoidRootPart")
			refreshVisual(player)
			-- Quand l'apparence du joueur se charge, Roblox remplace les membres :
			-- on rattache alors l'arme à la nouvelle main.
			character.ChildAdded:Connect(function(child)
				if child.Name == "RightHand" or child.Name == "Right Arm" then
					task.defer(refreshVisual, player)
				end
			end)
			sendState(player)
		end)
		if player.Character then
			refreshVisual(player)
		end
		sendState(player)
	end

	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		loadouts[player] = nil
	end)
end

return EquipmentService

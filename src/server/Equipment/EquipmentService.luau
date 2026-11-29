--!strict
-- Ce que chaque joueur PORTE, et ce que ça change en combat.
--   - Touche 1 : style de combat (les Gants portés, ou les poings nus)
--   - Touche 2 : l'Épée portée
--   - Statistiques : total de toutes les pièces portées (voir GearItem.Total)
-- Le combat lit tout par GetWeapon / GetFruit / GetStats : il ne connaît pas l'inventaire.
-- Ce qui est possédé, amélioré, démantelé est géré par InventoryService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Gear = require(ReplicatedStorage.Shared.Balance.Gear)
local StatsBalance = require(ReplicatedStorage.Shared.Balance.Stats)
local GearItem = require(ReplicatedStorage.Shared.Gear.GearItem)
local DataService = require(script.Parent.Parent.Data.DataService)
local WeaponVisuals = require(script.Parent.WeaponVisuals)

local PlayerState = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayerState") :: RemoteEvent

export type ActiveWeapon = "Style" | "Sword"

-- Statistiques totales : StatId -> valeur (voir Balance/Stats.luau)
export type Stats = GearItem.StatMap

type State = {
	Active: ActiveWeapon,
	Stats: Stats,
}

-- Fruit du prototype (le système de fruits viendra plus tard)
local STARTER_FRUIT = "EmberFruit"
local DEFAULT_STYLE = "Fists"

local states: { [Player]: State } = {}
local changedEvent = Instance.new("BindableEvent")

local EquipmentService = {}

-- Se déclenche quand l'équipement porté d'un joueur change : (player)
EquipmentService.Changed = changedEvent.Event

local function equippedItem(player: Player, slot: string): GearItem.GearItem?
	local data = DataService.Get(player)
	if not data then
		return nil
	end
	local uid = data.Equipped[slot]
	return if uid then data.Items[uid] else nil
end

-- Liste des pièces portées
function EquipmentService.GetEquippedItems(player: Player): { GearItem.GearItem }
	local data = DataService.Get(player)
	local list = {}
	if data then
		for _, uid in data.Equipped do
			local item = data.Items[uid]
			if item then
				table.insert(list, item)
			end
		end
	end
	return list
end

local function movesetOf(item: GearItem.GearItem?): string?
	local base = item and Gear.ById[item.Base]
	return base and base.Moveset
end

function EquipmentService.GetActive(player: Player): ActiveWeapon
	local state = states[player]
	return if state then state.Active else "Style"
end

-- Jeu de coups utilisé au clic gauche (et compétences de l'arme)
function EquipmentService.GetWeapon(player: Player): Items.Item
	local fists = Items.Get(DEFAULT_STYLE) :: Items.Item
	if EquipmentService.GetActive(player) == "Sword" then
		local moveset = movesetOf(equippedItem(player, "Sword"))
		if moveset then
			return Items.Get(moveset) or fists
		end
	end
	local style = movesetOf(equippedItem(player, "Gloves"))
	return if style then Items.Get(style) or fists else fists
end

function EquipmentService.GetFruit(player: Player): Items.Item?
	return if DataService.Get(player) then Items.Get(STARTER_FRUIT) else nil
end

-- Statistiques calculées à partir de l'équipement porté
function EquipmentService.GetStats(player: Player): Stats
	local state = states[player]
	if state then
		return state.Stats
	end
	return GearItem.Total({})
end

local function weaponLabel(player: Player, slot: string, fallback: string?): string?
	local item = equippedItem(player, slot)
	return if item then GearItem.DisplayName(item) else fallback
end

local function sendState(player: Player)
	local state = states[player]
	if not state then
		return
	end
	PlayerState:FireClient(player, {
		Weapon = EquipmentService.GetWeapon(player).Id,
		Fruit = STARTER_FRUIT,
		Active = state.Active,
		StyleName = weaponLabel(player, "Gloves", "Poings nus"),
		SwordName = weaponLabel(player, "Sword", nil),
	})
end

local function refreshVisual(player: Player)
	local character = player.Character
	if not character or not states[player] then
		return
	end
	local visual = nil
	if EquipmentService.GetActive(player) == "Sword" then
		local item = equippedItem(player, "Sword")
		local base = item and Gear.ById[item.Base]
		visual = base and base.Visual
	end
	WeaponVisuals.Apply(character, visual)
end

-- Applique PV max et vitesse au personnage
local function applyCharacterStats(player: Player, fullHeal: boolean)
	local state = states[player]
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not state or not humanoid or humanoid.Health <= 0 then
		return
	end
	local stats = state.Stats
	local maxHealth = (StatsBalance.PlayerBaseHealth + (stats.MaxHealth or 0)) * (1 + (stats.MaxHealthPct or 0))
	maxHealth = math.max(1, math.floor(maxHealth + 0.5))
	local ratio = if fullHeal or humanoid.MaxHealth <= 0 then 1 else humanoid.Health / humanoid.MaxHealth
	humanoid.MaxHealth = maxHealth
	humanoid.Health = math.clamp(maxHealth * ratio, 1, maxHealth)
	humanoid.WalkSpeed = StatsBalance.PlayerBaseWalkSpeed * (1 + (stats.MoveSpeed or 0))
end

-- À appeler après TOUT changement de l'équipement porté
function EquipmentService.Refresh(player: Player)
	local state = states[player]
	if not state then
		return
	end
	state.Stats = GearItem.Total(EquipmentService.GetEquippedItems(player))
	if state.Active == "Sword" and not equippedItem(player, "Sword") then
		state.Active = "Style"
	end
	applyCharacterStats(player, false)
	refreshVisual(player)
	sendState(player)
	changedEvent:Fire(player)
end

-- Touches 1 / 2 : passer du style de combat à l'épée
function EquipmentService.SetActive(player: Player, which: ActiveWeapon): boolean
	local state = states[player]
	if not state then
		return false
	end
	if which == "Sword" and not equippedItem(player, "Sword") then
		return false
	end
	if state.Active == which then
		return true
	end
	state.Active = which
	refreshVisual(player)
	sendState(player)
	return true
end

-- Appelé par InventoryService quand la sauvegarde du joueur est prête
function EquipmentService.InitPlayer(player: Player)
	states[player] = {
		Active = "Style",
		Stats = GearItem.Total({}),
	}
	EquipmentService.Refresh(player)
	applyCharacterStats(player, true)
end

function EquipmentService.Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 10)
			character:WaitForChild("HumanoidRootPart", 10)
			if not humanoid or not states[player] then
				return
			end
			applyCharacterStats(player, true)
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
	end

	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return EquipmentService

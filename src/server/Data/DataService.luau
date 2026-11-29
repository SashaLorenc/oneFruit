--!strict
-- Sauvegarde des joueurs avec ProfileStore (GDD section 16).
-- ProfileStore "verrouille" la sauvegarde d'un joueur sur un seul serveur à la fois :
-- impossible de dupliquer des objets en rejoignant deux serveurs.
--
-- Dans Studio, si l'accès aux DataStores n'est pas activé, ProfileStore utilise
-- une fausse sauvegarde en mémoire (tout est perdu en quittant le test).
-- Pour tester la vraie sauvegarde : publie le jeu, puis
-- Game Settings > Security > "Enable Studio Access to API Services".

local Players = game:GetService("Players")

local GearItem = require(game:GetService("ReplicatedStorage").Shared.Gear.GearItem)
local ProfileStore = require(script.Parent.Parent.Packages.ProfileStore)

-- Ce qui est sauvegardé pour chaque joueur.
-- Ajouter un champ : l'ajouter ici ET dans TEMPLATE (les anciens joueurs le recevront).
export type PlayerData = {
	Version: number,
	Level: number,
	Gold: number,
	Ore: number,
	NextUid: number,
	Items: { [string]: GearItem.GearItem }, -- Uid -> pièce
	Equipped: { [string]: string }, -- emplacement -> Uid
	ChestsSinceLegendary: number,
	StarterGiven: boolean,
}

local TEMPLATE: PlayerData = {
	Version = 1,
	Level = 1,
	Gold = 0,
	Ore = 0,
	NextUid = 1,
	Items = {},
	Equipped = {},
	ChestsSinceLegendary = 0,
	StarterGiven = false,
}

-- Changer ce nom repart d'une sauvegarde vide pour tout le monde
local STORE_NAME = "PlayerData_v1"

local store = ProfileStore.New(STORE_NAME, TEMPLATE)

local profiles: { [Player]: any } = {}
local loadedEvent = Instance.new("BindableEvent")

local DataService = {}

-- Se déclenche quand la sauvegarde d'un joueur est prête : (player, data)
DataService.Loaded = loadedEvent.Event

-- Données du joueur, ou nil si pas encore chargées
function DataService.Get(player: Player): PlayerData?
	local profile = profiles[player]
	return if profile then profile.Data :: PlayerData else nil
end

-- Nettoie une sauvegarde : retire les objets qui n'existent plus dans le jeu
local function sanitize(data: PlayerData)
	for uid, item in data.Items do
		if not GearItem.IsValid(item) or item.Uid ~= uid then
			warn("[DataService] Objet invalide retiré :", uid)
			data.Items[uid] = nil
		else
			item.FailBonus = item.FailBonus or 0
		end
	end
	for slot, uid in data.Equipped do
		local item = data.Items[uid]
		if not item or GearItem.GetSlot(item) ~= slot then
			data.Equipped[slot] = nil
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		player:Kick("Impossible de charger ta sauvegarde. Réessaie dans un instant.")
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Ta sauvegarde a été ouverte ailleurs. Reconnecte-toi.")
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	local data = profile.Data :: PlayerData
	sanitize(data)
	profiles[player] = profile
	loadedEvent:Fire(player, data)
end

function DataService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		local profile = profiles[player]
		if profile then
			profiles[player] = nil
			profile:EndSession()
		end
	end)
end

return DataService

--!strict
-- Ce que le client sait de son propre équipement (envoyé par le serveur).
-- Sert seulement à l'affichage et au confort : le serveur revérifie tout.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local PlayerState = Remotes:WaitForChild("PlayerState") :: RemoteEvent

local ClientState = {
	Weapon = "Fists", -- jeu de coups actuel (Items.luau)
	Fruit = nil :: string?,
	Active = "Style", -- "Style" (touche 1) ou "Sword" (touche 2)
	StyleName = "Poings nus", -- nom des gants portés
	SwordName = nil :: string?, -- nom de l'épée portée (nil = aucune)
	Cooldowns = {} :: { [string]: number }, -- SkillId -> os.clock() de fin
}

local changed = Instance.new("BindableEvent")
ClientState.Changed = changed.Event

function ClientState.IsReady(skillId: string): boolean
	return (ClientState.Cooldowns[skillId] or 0) <= os.clock()
end

function ClientState.Remaining(skillId: string): number
	return math.max(0, (ClientState.Cooldowns[skillId] or 0) - os.clock())
end

function ClientState.SetCooldown(skillId: string, duration: number)
	ClientState.Cooldowns[skillId] = os.clock() + duration
end

function ClientState.Start()
	PlayerState.OnClientEvent:Connect(function(data: any)
		if typeof(data) ~= "table" then
			return
		end
		if typeof(data.Weapon) == "string" then
			ClientState.Weapon = data.Weapon
		end
		ClientState.Fruit = if typeof(data.Fruit) == "string" then data.Fruit else nil
		if data.Active == "Style" or data.Active == "Sword" then
			ClientState.Active = data.Active
		end
		if typeof(data.StyleName) == "string" then
			ClientState.StyleName = data.StyleName
		end
		ClientState.SwordName = if typeof(data.SwordName) == "string" then data.SwordName else nil
		changed:Fire()
	end)
end

return ClientState

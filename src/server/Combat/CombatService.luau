--!strict
-- Reçoit les demandes d'attaque des joueurs et décide de tout côté serveur :
-- cadence, portée, cibles touchées, dégâts. Le client ne peut que DEMANDER.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local Items = require(ReplicatedStorage.Shared.Items)
local EquipmentService = require(script.Parent.Parent.Equipment.EquipmentService)
local Damage = require(script.Parent.Damage)
local Fx = require(script.Parent.Fx)
local HitQuery = require(script.Parent.HitQuery)
local Skills = require(script.Parent.Skills)

local CombatRequest = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatRequest") :: RemoteEvent

type CombatState = {
	ComboIndex: number,
	LastM1: number,
	BusyUntil: number, -- l'attaquant ne peut pas relancer avant (SA propre attaque, jamais celle des autres)
	Cooldowns: { [string]: number },
	WindowStart: number,
	RequestCount: number,
}

local states: { [Player]: CombatState } = {}

local CombatService = {}

local function getState(player: Player): CombatState
	local state = states[player]
	if not state then
		state = {
			ComboIndex = 0,
			LastM1 = 0,
			BusyUntil = 0,
			Cooldowns = {},
			WindowStart = 0,
			RequestCount = 0,
		}
		states[player] = state
	end
	return state
end

local function getAlive(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- Anti-spam simple : trop de requêtes en 1 seconde -> on ignore
local function rateLimited(state: CombatState, now: number): boolean
	if now - state.WindowStart >= 1 then
		state.WindowStart = now
		state.RequestCount = 0
	end
	state.RequestCount += 1
	return state.RequestCount > CombatConfig.MaxRequestsPerSecond
end

local function isValidVector(v: any): boolean
	if typeof(v) ~= "Vector3" then
		return false
	end
	local vec = v :: Vector3
	for _, n in { vec.X, vec.Y, vec.Z } do
		if n ~= n or math.abs(n) > 1e6 then -- NaN ou valeur absurde
			return false
		end
	end
	return true
end

local function handleM1(player: Player, state: CombatState)
	local character, root, humanoid = getAlive(player)
	if not character or not root or not humanoid then
		return
	end
	local now = os.clock()
	if now < state.BusyUntil - CombatConfig.LatencyTolerance then
		return
	end

	local weapon = EquipmentService.GetWeapon(player)
	local combo = weapon.Combo
	if not combo or #combo == 0 then
		return
	end

	if now - state.LastM1 > CombatConfig.ComboResetTime then
		state.ComboIndex = 0
	end
	state.ComboIndex = (state.ComboIndex % #combo) + 1
	local index = state.ComboIndex
	local hit = combo[index]
	state.LastM1 = now
	state.BusyUntil = now + hit.Recovery

	Fx.All("Swing", { Character = character, Weapon = weapon.Id, Index = index, Range = hit.Range })

	task.delay(hit.Windup, function()
		if humanoid.Health <= 0 or root.Parent == nil then
			return
		end
		-- Zone calculée avec la position SERVEUR du joueur
		local zone = root.CFrame * CFrame.new(0, 0, -hit.Range / 2)
		local targets = HitQuery.Box(zone, Vector3.new(hit.Width, 6, hit.Range), { character })
		for _, target in targets do
			Damage.Apply(player, target, hit.Damage, {
				Knockback = hit.Knockback,
				From = root.Position,
				Source = weapon.Id,
				Category = weapon.Category,
			})
		end
	end)
end

local function handleSkill(player: Player, state: CombatState, payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local skillId = payload.SkillId
	local aim = payload.Aim
	if typeof(skillId) ~= "string" or not isValidVector(aim) then
		return
	end

	local character, root, humanoid = getAlive(player)
	if not character or not root or not humanoid then
		return
	end

	-- La compétence doit appartenir à l'arme portée ou au fruit mangé
	local owner: Items.Item? = EquipmentService.GetWeapon(player)
	local skill = Items.FindSkill(owner, skillId)
	if not skill then
		owner = EquipmentService.GetFruit(player)
		skill = Items.FindSkill(owner, skillId)
	end
	if not skill or not owner then
		return
	end

	local now = os.clock()
	if (state.Cooldowns[skill.Id] or 0) > now + CombatConfig.LatencyTolerance then
		return
	end
	if now < state.BusyUntil - CombatConfig.LatencyTolerance then
		return
	end

	local aimPos = aim :: Vector3
	if (aimPos - root.Position).Magnitude > CombatConfig.MaxAimDistance then
		aimPos = root.Position + (aimPos - root.Position).Unit * CombatConfig.MaxAimDistance
	end

	-- Recharge réduite par l'équipement (affixe "Recharge des compétences")
	local reduction = EquipmentService.GetStats(player).CooldownReduction or 0
	local cooldown = skill.Cooldown * (1 - reduction)
	state.Cooldowns[skill.Id] = now + cooldown
	state.BusyUntil = now + skill.Windup + 0.1
	Fx.To(player, "Cooldown", { SkillId = skill.Id, Duration = cooldown })

	Skills.Run({
		Player = player,
		Character = character,
		Root = root,
		Humanoid = humanoid,
		Aim = aimPos,
		Category = owner.Category,
	}, skill)
end

function CombatService.Start()
	CombatRequest.OnServerEvent:Connect(function(player: Player, action: any, payload: any)
		if typeof(action) ~= "string" then
			return
		end
		local state = getState(player)
		if rateLimited(state, os.clock()) then
			return
		end

		if action == "M1" then
			handleM1(player, state)
		elseif action == "Skill" then
			handleSkill(player, state, payload)
		elseif action == "Equip" then
			-- Touches 1 / 2 : "Style" (gants / poings) ou "Sword" (épée portée)
			if payload == "Style" or payload == "Sword" then
				EquipmentService.SetActive(player, payload)
				state.ComboIndex = 0
			end
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			local state = getState(player)
			state.ComboIndex = 0
			state.BusyUntil = 0
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return CombatService

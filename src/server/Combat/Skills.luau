--!strict
-- Exécution des compétences (touches Z, X, E...). Chaque "Kind" de compétence
-- a sa propre fonction. Ajouter un nouveau type = ajouter une fonction ici.

local RunService = game:GetService("RunService")

local Items = require(game:GetService("ReplicatedStorage").Shared.Items)
local Damage = require(script.Parent.Damage)
local Fx = require(script.Parent.Fx)
local HitQuery = require(script.Parent.HitQuery)

export type Context = {
	Player: Player,
	Character: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Aim: Vector3, -- point visé (déjà validé par CombatService)
	Category: Items.DamageCategory, -- famille de dégâts (bonus d'équipement)
}

type Skill = Items.Skill

local Skills = {}

local projectileCounter = 0

local function isAlive(ctx: Context): boolean
	return ctx.Humanoid.Health > 0 and ctx.Root.Parent ~= nil
end

-- Liste de tous les personnages (joueurs + PNJ) pour que le dash les traverse
local function allCharacterModels(): { Instance }
	local list = {}
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("Humanoid") and descendant.Parent then
			table.insert(list, descendant.Parent)
		end
	end
	return list
end

local function flatDirection(from: Vector3, to: Vector3, fallback: Vector3): Vector3
	local d = to - from
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude < 0.1 then
		return Vector3.new(fallback.X, 0, fallback.Z).Unit
	end
	return flat.Unit
end

local handlers: { [string]: (ctx: Context, skill: Skill) -> () } = {}

-- Projectile simulé par le serveur (le client ne fait que le dessiner)
handlers.Projectile = function(ctx, skill)
	local speed = skill.Speed or 80
	local radius = skill.Radius or 2
	local origin = ctx.Root.Position + Vector3.new(0, 1, 0)
	local toAim = ctx.Aim - origin
	local direction = if toAim.Magnitude > 0.5 then toAim.Unit else ctx.Root.CFrame.LookVector

	projectileCounter += 1
	local id = projectileCounter
	Fx.All("Projectile", {
		Id = id,
		SkillId = skill.Id,
		Origin = origin,
		Direction = direction,
		Speed = speed,
		Range = skill.Range,
		Radius = radius,
	})

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { ctx.Character }

	local position = origin
	local traveled = 0
	local connection: RBXScriptConnection
	local function finish(at: Vector3, hitPart: BasePart?)
		connection:Disconnect()
		if hitPart then
			local target = HitQuery.FromPart(hitPart, { ctx.Character })
			if target then
				Damage.Apply(ctx.Player, target, skill.Damage, {
					Knockback = skill.Knockback,
					From = at - direction * 2,
					Source = skill.Id,
					Category = ctx.Category,
				})
			end
		end
		Fx.All("ProjectileEnd", { Id = id, SkillId = skill.Id, Position = at })
	end

	connection = RunService.Heartbeat:Connect(function(dt)
		local step = math.min(speed * dt, skill.Range - traveled)
		local result = workspace:Spherecast(position, radius, direction * step, rayParams)
		if result then
			finish(result.Position, result.Instance :: BasePart)
			return
		end
		position += direction * step
		traveled += step
		if traveled >= skill.Range then
			finish(position, nil)
		end
	end)
end

-- Ruée vers l'avant qui touche tout sur le chemin
handlers.Dash = function(ctx, skill)
	local root = ctx.Root
	local start = root.Position
	local look = flatDirection(start, ctx.Aim, root.CFrame.LookVector)

	-- On s'arrête devant les murs, mais on traverse les personnages
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = allCharacterModels()
	rayParams.RespectCanCollide = true
	local wall = workspace:Raycast(start, look * skill.Range, rayParams)
	local distance = if wall then math.max(0, wall.Distance - 2) else skill.Range
	if distance < 1 then
		return
	end

	local destination = start + look * distance
	local zone = CFrame.lookAt(start + look * (distance / 2), destination)
	local targets = HitQuery.Box(zone, Vector3.new(7, 7, distance + 4), { ctx.Character })

	root.CFrame = CFrame.lookAt(destination, destination + look)
	root.AssemblyLinearVelocity = Vector3.zero
	Fx.All("Dash", { SkillId = skill.Id, From = start, To = destination, Character = ctx.Character })

	for _, target in targets do
		Damage.Apply(ctx.Player, target, skill.Damage, {
			Knockback = skill.Knockback,
			From = start,
			Source = skill.Id,
			Category = ctx.Category,
		})
	end
end

-- Explosion autour du joueur
handlers.Burst = function(ctx, skill)
	local radius = skill.Radius or 10
	local center = ctx.Root.Position
	Fx.All("Burst", { SkillId = skill.Id, Position = center, Radius = radius })
	for _, target in HitQuery.Radius(center, radius, { ctx.Character }) do
		Damage.Apply(ctx.Player, target, skill.Damage, {
			Knockback = skill.Knockback,
			From = center,
			Source = skill.Id,
			Category = ctx.Category,
		})
	end
end

-- Lance la compétence après son temps de préparation (Windup).
-- Être touché pendant ce temps N'ANNULE PAS la compétence.
function Skills.Run(ctx: Context, skill: Skill)
	local handler = handlers[skill.Kind]
	if not handler then
		warn("[Skills] Type de compétence inconnu :", skill.Kind)
		return
	end
	Fx.All("Cast", { Character = ctx.Character, SkillId = skill.Id })
	task.delay(skill.Windup, function()
		if isAlive(ctx) then
			handler(ctx, skill)
		end
	end)
end

return Skills

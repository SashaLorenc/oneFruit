--!strict
-- Application des dégâts : le SEUL endroit du jeu qui enlève de la vie.
-- Plus tard : défense d'armure, résistances, haki, etc. se brancheront ici.

local Players = game:GetService("Players")

local CombatConfig = require(game:GetService("ReplicatedStorage").Shared.CombatConfig)
local EquipmentService = require(script.Parent.Parent.Equipment.EquipmentService)
local Fx = require(script.Parent.Fx)
local HitQuery = require(script.Parent.HitQuery)

type Target = HitQuery.Target

export type DamageOptions = {
	Knockback: number?,
	From: Vector3?, -- point d'origine du coup (pour la direction du recul)
	Source: string?, -- id de l'arme / compétence (pour les stats / logs)
}

local Damage = {}

function Damage.Apply(attacker: Player, target: Target, baseDamage: number, options: DamageOptions?): boolean
	local opts: DamageOptions = options or {}
	local humanoid = target.Humanoid
	if humanoid.Health <= 0 then
		return false
	end

	local victim = Players:GetPlayerFromCharacter(target.Model)
	if victim == attacker then
		return false
	end
	if victim and not CombatConfig.AllowPvP then
		return false
	end

	-- Multiplicateurs : bonus de l'attaquant, défense de la cible
	local attackerStats = EquipmentService.GetStats(attacker)
	local amount = baseDamage * attackerStats.DamageMultiplier
	if victim then
		local victimStats = EquipmentService.GetStats(victim)
		amount = amount * (1 - math.clamp(victimStats.DamageReduction, 0, 0.8))
	end
	amount = math.max(1, math.floor(amount + 0.5))

	humanoid:TakeDamage(amount)
	target.Model:SetAttribute("LastAttacker", attacker.UserId)

	-- Recul (pas d'étourdissement : la cible peut riposter immédiatement)
	local root = target.Root
	if root and opts.Knockback and opts.Knockback > 0 and opts.From then
		local offset = root.Position - opts.From
		local flat = Vector3.new(offset.X, 0, offset.Z)
		local dir = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
		local velocity = dir * opts.Knockback + Vector3.new(0, opts.Knockback * 0.35, 0)
		if victim then
			-- Le client possède la physique de son personnage : on lui demande d'appliquer le recul
			Fx.To(victim, "Knockback", { Velocity = velocity })
		else
			root.AssemblyLinearVelocity = velocity
		end
	end

	-- Effets visuels (purement cosmétiques, dessinés par chaque client)
	Fx.All("Hit", {
		Target = target.Model,
		Attacker = attacker.Character,
		Position = if root then root.Position else nil,
		Amount = amount,
		Source = opts.Source,
		Heavy = (opts.Knockback or 0) > 0,
	})
	return true
end

return Damage

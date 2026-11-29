--!strict
-- Application des dégâts : le SEUL endroit du jeu qui enlève de la vie.
-- Formule du GDD (section 4) :
--   Dégâts = Base x (1 + bonus d'équipement) x critique x (1 - réduction de la cible)
-- Plus tard : niveau, aura (haki), résistances se brancheront ici.

local Players = game:GetService("Players")

local CombatConfig = require(game:GetService("ReplicatedStorage").Shared.CombatConfig)
local Items = require(game:GetService("ReplicatedStorage").Shared.Items)
local StatsBalance = require(game:GetService("ReplicatedStorage").Shared.Balance.Stats)
local EquipmentService = require(script.Parent.Parent.Equipment.EquipmentService)
local Fx = require(script.Parent.Fx)
local HitQuery = require(script.Parent.HitQuery)

type Target = HitQuery.Target

export type DamageOptions = {
	Knockback: number?,
	From: Vector3?, -- point d'origine du coup (pour la direction du recul)
	Source: string?, -- id de l'arme / compétence (pour les stats / logs)
	Category: Items.DamageCategory?, -- famille de dégâts : choisit le bonus d'équipement
}

-- Quelle statistique d'équipement augmente quelle famille de dégâts
local CATEGORY_STAT: { [string]: string } = {
	Blade = "BladeDamage",
	Style = "StyleDamage",
	Fruit = "FruitDamage",
	Gun = "GunDamage",
}

local rng = Random.new()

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

	-- Bonus de l'attaquant selon la famille de dégâts (lame, style, fruit...)
	local attackerStats = EquipmentService.GetStats(attacker)
	local statId = opts.Category and CATEGORY_STAT[opts.Category]
	local bonus = if statId then attackerStats[statId] or 0 else 0
	local amount = baseDamage * (1 + bonus)

	-- Coup critique (5 % de base, 150 % des dégâts, augmentés par l'équipement)
	local isCrit = rng:NextNumber() < (attackerStats.CritChance or 0)
	if isCrit then
		amount *= 1 + (attackerStats.CritDamage or 0)
	end

	-- Défense de la cible (plafonnée à 60 %)
	if victim then
		local victimStats = EquipmentService.GetStats(victim)
		local cap = StatsBalance.Caps.DamageReduction
		amount *= 1 - math.clamp(victimStats.DamageReduction or 0, 0, cap)
	end
	amount = math.max(1, math.floor(amount + 0.5))

	humanoid:TakeDamage(amount)
	target.Model:SetAttribute("LastAttacker", attacker.UserId)

	-- Vol de vie : l'attaquant récupère une partie des dégâts infligés
	local lifeSteal = attackerStats.LifeSteal or 0
	if lifeSteal > 0 then
		local attackerHumanoid = attacker.Character and attacker.Character:FindFirstChildOfClass("Humanoid")
		if attackerHumanoid and attackerHumanoid.Health > 0 then
			attackerHumanoid.Health = math.min(attackerHumanoid.MaxHealth, attackerHumanoid.Health + amount * lifeSteal)
		end
	end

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

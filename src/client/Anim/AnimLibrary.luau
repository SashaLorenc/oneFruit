--!strict
-- Toutes les animations du combat, décrites comme une suite de poses.
-- C'est le fichier à modifier pour changer la "gestuelle" des coups.
--
-- Une pose = des angles en degrés par articulation : Vector3.new(X, Y, Z)
--   X : bras vers l'avant/le haut si positif (buste/tête : penché en arrière si positif)
--   Y : pivot horizontal, positif = vers la gauche du personnage
--   Z : bras droit écarté vers l'extérieur si positif (bras gauche : négatif)
-- Articulations : Torso, Head, RightArm, LeftArm, RightForearm, LeftForearm,
--                 RightHand, LeftHand, RightLeg, LeftLeg
--
-- IMPORTANT : les temps des coups sont calés sur les "Windup" de shared/Items.luau
-- (moment où le coup touche). Si tu changes un Windup, décale la pose de frappe.

local PoseAnimator = require(script.Parent.PoseAnimator)

type Pose = PoseAnimator.Pose
type Animation = PoseAnimator.Animation

local V = Vector3.new

local ATTACK = 2 -- priorité des attaques
local REACTION = 1 -- priorité des réactions aux coups (ne coupent jamais une attaque)

local function anim(name: string, priority: number, keyframes: { PoseAnimator.Keyframe }): Animation
	return { Name = name, Priority = priority, Keyframes = keyframes }
end

-- Crée la version "main gauche" d'une animation (inverse droite/gauche)
local function mirror(source: Animation, name: string): Animation
	local keyframes = {}
	for _, kf in source.Keyframes do
		local pose: Pose = {}
		for joint, angles in kf.Pose do
			local target = joint
			if string.sub(joint, 1, 5) == "Right" then
				target = "Left" .. string.sub(joint, 6)
			elseif string.sub(joint, 1, 4) == "Left" then
				target = "Right" .. string.sub(joint, 5)
			end
			pose[target] = V(angles.X, -angles.Y, -angles.Z)
		end
		table.insert(keyframes, { Time = kf.Time, Pose = pose, Ease = kf.Ease })
	end
	return anim(name, source.Priority, keyframes)
end

local REST: Pose = {}
local GUARD_LEFT: Pose = { LeftArm = V(55, -15, 0), LeftForearm = V(110, 0, 0) }

---------------------------------------------------------------------------
-- POINGS (Windup 0.08 / 0.08 / 0.08 / 0.12)
---------------------------------------------------------------------------
local jabRight = anim("JabRight", ATTACK, {
	{ Time = 0.04, Pose = { -- armé
		Torso = V(0, -15, 0), RightArm = V(40, -5, 0), RightForearm = V(100, 0, 0),
		LeftArm = GUARD_LEFT.LeftArm, LeftForearm = GUARD_LEFT.LeftForearm,
	} },
	{ Time = 0.09, Ease = Enum.EasingStyle.Back, Pose = { -- impact
		Torso = V(-5, 25, 0), Head = V(0, -15, 0), RightArm = V(90, 12, 0), RightForearm = V(5, 0, 0),
		LeftArm = V(50, -10, 0), LeftForearm = V(115, 0, 0),
	} },
	{ Time = 0.16, Pose = {
		Torso = V(-5, 22, 0), Head = V(0, -12, 0), RightArm = V(85, 10, 0), RightForearm = V(15, 0, 0),
		LeftArm = V(50, -10, 0), LeftForearm = V(115, 0, 0),
	} },
	{ Time = 0.34, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local jabLeft = mirror(jabRight, "JabLeft")

local hookRight = anim("HookRight", ATTACK, {
	{ Time = 0.045, Pose = {
		Torso = V(0, -30, 0), RightArm = V(70, -60, 0), RightForearm = V(70, 0, 0),
		LeftArm = GUARD_LEFT.LeftArm, LeftForearm = GUARD_LEFT.LeftForearm,
	} },
	{ Time = 0.1, Ease = Enum.EasingStyle.Back, Pose = {
		Torso = V(-8, 35, 0), Head = V(0, -20, 0), RightArm = V(88, 40, 0), RightForearm = V(60, 0, 0),
		LeftArm = V(45, -5, 0), LeftForearm = V(110, 0, 0),
	} },
	{ Time = 0.18, Pose = {
		Torso = V(-8, 32, 0), Head = V(0, -18, 0), RightArm = V(85, 45, 0), RightForearm = V(65, 0, 0),
	} },
	{ Time = 0.36, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local uppercut = anim("Uppercut", ATTACK, { -- 4e coup : gros recul
	{ Time = 0.07, Pose = { -- accroupi, poing en bas
		Torso = V(-22, -20, 0), Head = V(15, 0, 0), RightArm = V(-25, 0, 10), RightForearm = V(80, 0, 0),
		LeftArm = V(40, -20, 0), LeftForearm = V(100, 0, 0), RightLeg = V(25, 0, 0), LeftLeg = V(-10, 0, 0),
	} },
	{ Time = 0.13, Ease = Enum.EasingStyle.Back, Pose = { -- explose vers le haut
		Torso = V(12, 25, 0), Head = V(15, -10, 0), RightArm = V(165, 10, 0), RightForearm = V(25, 0, 0),
		LeftArm = V(-20, 0, -25), LeftForearm = V(30, 0, 0),
	} },
	{ Time = 0.26, Pose = {
		Torso = V(10, 22, 0), Head = V(12, -8, 0), RightArm = V(160, 10, 0), RightForearm = V(30, 0, 0),
		LeftArm = V(-15, 0, -20), LeftForearm = V(30, 0, 0),
	} },
	{ Time = 0.5, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

---------------------------------------------------------------------------
-- SABRE (Windup 0.1 / 0.1 / 0.15). Le sabre est dans la main droite.
-- RightHand X négatif = poignet cassé pour que la lame prolonge le bras.
---------------------------------------------------------------------------
local slashRight = anim("SlashRightToLeft", ATTACK, {
	{ Time = 0.05, Pose = { -- armé à droite
		Torso = V(0, -35, 0), RightArm = V(85, -85, 10), RightForearm = V(20, 0, 0), RightHand = V(-70, 0, 0),
		LeftArm = V(35, -10, 0), LeftForearm = V(70, 0, 0),
	} },
	{ Time = 0.12, Ease = Enum.EasingStyle.Quart, Pose = { -- balayage vers la gauche
		Torso = V(-8, 40, 0), Head = V(0, -25, 0), RightArm = V(85, 70, 0), RightForearm = V(10, 0, 0),
		RightHand = V(-60, 0, 0), LeftArm = V(20, 0, -30), LeftForearm = V(30, 0, 0),
	} },
	{ Time = 0.2, Pose = {
		Torso = V(-6, 38, 0), Head = V(0, -22, 0), RightArm = V(80, 72, 0), RightForearm = V(15, 0, 0),
		RightHand = V(-55, 0, 0), LeftArm = V(20, 0, -30), LeftForearm = V(30, 0, 0),
	} },
	{ Time = 0.4, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local slashBack = anim("SlashLeftToRight", ATTACK, {
	{ Time = 0.05, Pose = { -- revers : armé à gauche
		Torso = V(0, 40, 0), RightArm = V(90, 75, 0), RightForearm = V(60, 0, 0), RightHand = V(-60, 0, 0),
		LeftArm = V(20, 0, -20), LeftForearm = V(40, 0, 0),
	} },
	{ Time = 0.12, Ease = Enum.EasingStyle.Quart, Pose = {
		Torso = V(-8, -35, 0), Head = V(0, 20, 0), RightArm = V(80, -80, 15), RightForearm = V(5, 0, 0),
		RightHand = V(-65, 0, 0), LeftArm = V(40, -20, 0), LeftForearm = V(80, 0, 0),
	} },
	{ Time = 0.2, Pose = {
		Torso = V(-6, -33, 0), Head = V(0, 18, 0), RightArm = V(78, -82, 15), RightForearm = V(10, 0, 0),
		RightHand = V(-60, 0, 0), LeftArm = V(40, -20, 0), LeftForearm = V(80, 0, 0),
	} },
	{ Time = 0.4, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local overhead = anim("OverheadSlam", ATTACK, { -- 3e coup : frappe verticale
	{ Time = 0.1, Pose = { -- lame au-dessus de la tête
		Torso = V(15, 10, 0), Head = V(10, 0, 0), RightArm = V(175, 10, 0), RightForearm = V(30, 0, 0),
		RightHand = V(-40, 0, 0), LeftArm = V(150, -20, 0), LeftForearm = V(40, 0, 0),
		RightLeg = V(-10, 0, 0), LeftLeg = V(15, 0, 0),
	} },
	{ Time = 0.17, Ease = Enum.EasingStyle.Quart, Pose = { -- abattue vers le sol
		Torso = V(-30, 5, 0), Head = V(-10, 0, 0), RightArm = V(45, 5, 0), RightForearm = V(5, 0, 0),
		RightHand = V(-70, 0, 0), LeftArm = V(30, -15, -20), LeftForearm = V(20, 0, 0),
		RightLeg = V(30, 0, 0), LeftLeg = V(-20, 0, 0),
	} },
	{ Time = 0.32, Pose = {
		Torso = V(-28, 5, 0), Head = V(-8, 0, 0), RightArm = V(40, 5, 0), RightForearm = V(5, 0, 0),
		RightHand = V(-70, 0, 0), LeftArm = V(30, -15, -20), LeftForearm = V(20, 0, 0),
		RightLeg = V(28, 0, 0), LeftLeg = V(-18, 0, 0),
	} },
	{ Time = 0.6, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

---------------------------------------------------------------------------
-- COMPÉTENCES (Windup : CutlassDash 0.1, EmberBall 0.15, EmberBurst 0.25)
---------------------------------------------------------------------------
local dashSlash = anim("DashSlash", ATTACK, {
	{ Time = 0.08, Pose = { -- penché, lame en arrière
		Torso = V(-30, -25, 0), Head = V(20, 15, 0), RightArm = V(30, -60, 20), RightForearm = V(10, 0, 0),
		RightHand = V(-70, 0, 0), LeftArm = V(60, -10, 0), LeftForearm = V(60, 0, 0),
		RightLeg = V(35, 0, 0), LeftLeg = V(-25, 0, 0),
	} },
	{ Time = 0.14, Ease = Enum.EasingStyle.Quart, Pose = { -- tranche en traversant
		Torso = V(-15, 40, 0), Head = V(5, -20, 0), RightArm = V(85, 80, 0), RightForearm = V(5, 0, 0),
		RightHand = V(-60, 0, 0), LeftArm = V(10, 0, -40), LeftForearm = V(20, 0, 0),
	} },
	{ Time = 0.35, Pose = {
		Torso = V(-12, 38, 0), Head = V(5, -18, 0), RightArm = V(80, 82, 0), RightForearm = V(10, 0, 0),
		RightHand = V(-55, 0, 0), LeftArm = V(10, 0, -40), LeftForearm = V(20, 0, 0),
	} },
	{ Time = 0.6, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local palmThrust = anim("PalmThrust", ATTACK, { -- Boule de braise
	{ Time = 0.11, Pose = {
		Torso = V(0, -30, 0), RightArm = V(30, -25, 15), RightForearm = V(100, 0, 0), RightHand = V(40, 0, 0),
		LeftArm = V(80, -10, 0), LeftForearm = V(20, 0, 0),
	} },
	{ Time = 0.17, Ease = Enum.EasingStyle.Back, Pose = {
		Torso = V(-5, 25, 0), Head = V(0, -15, 0), RightArm = V(92, 8, 0), RightForearm = V(0, 0, 0),
		RightHand = V(70, 0, 0), LeftArm = V(10, 0, -25), LeftForearm = V(20, 0, 0),
	} },
	{ Time = 0.32, Pose = {
		Torso = V(-4, 22, 0), Head = V(0, -12, 0), RightArm = V(88, 8, 0), RightForearm = V(5, 0, 0),
		RightHand = V(60, 0, 0), LeftArm = V(10, 0, -25), LeftForearm = V(20, 0, 0),
	} },
	{ Time = 0.55, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local eruption = anim("Eruption", ATTACK, {
	{ Time = 0.2, Ease = Enum.EasingStyle.Sine, Pose = { -- concentration, bras croisés
		Torso = V(-25, 0, 0), Head = V(-15, 0, 0), RightArm = V(70, 55, 0), LeftArm = V(70, -55, 0),
		RightForearm = V(90, 0, 0), LeftForearm = V(90, 0, 0), RightLeg = V(30, 0, 15), LeftLeg = V(30, 0, -15),
	} },
	{ Time = 0.28, Ease = Enum.EasingStyle.Back, Pose = { -- tout s'ouvre
		Torso = V(18, 0, 0), Head = V(25, 0, 0), RightArm = V(25, 0, 125), LeftArm = V(25, 0, -125),
		RightForearm = V(10, 0, 0), LeftForearm = V(10, 0, 0), RightLeg = V(0, 0, 20), LeftLeg = V(0, 0, -20),
	} },
	{ Time = 0.5, Pose = {
		Torso = V(15, 0, 0), Head = V(20, 0, 0), RightArm = V(25, 0, 120), LeftArm = V(25, 0, -120),
		RightForearm = V(15, 0, 0), LeftForearm = V(15, 0, 0), RightLeg = V(0, 0, 18), LeftLeg = V(0, 0, -18),
	} },
	{ Time = 0.8, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

---------------------------------------------------------------------------
-- RÉACTIONS (priorité basse : n'interrompent jamais une attaque en cours)
---------------------------------------------------------------------------
local flinch = anim("Flinch", REACTION, {
	{ Time = 0.05, Ease = Enum.EasingStyle.Back, Pose = {
		Torso = V(14, 0, 0), Head = V(22, 0, 0), RightArm = V(20, 0, 25), LeftArm = V(20, 0, -25),
		RightForearm = V(40, 0, 0), LeftForearm = V(40, 0, 0),
	} },
	{ Time = 0.28, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local flinchHeavy = anim("FlinchHeavy", REACTION, {
	{ Time = 0.06, Ease = Enum.EasingStyle.Back, Pose = {
		Torso = V(28, 0, 0), Head = V(35, 0, 0), RightArm = V(40, 0, 50), LeftArm = V(40, 0, -50),
		RightForearm = V(30, 0, 0), LeftForearm = V(30, 0, 0), RightLeg = V(25, 0, 0), LeftLeg = V(15, 0, 0),
	} },
	{ Time = 0.45, Ease = Enum.EasingStyle.Sine, Pose = REST },
})

local AnimLibrary = {
	-- Combo du clic gauche : [Id de l'arme] = { coup 1, coup 2, ... }
	Combo = {
		Fists = { jabRight, jabLeft, hookRight, uppercut },
		Cutlass = { slashRight, slashBack, overhead },
	} :: { [string]: { Animation } },

	-- Compétences : [Id de la compétence] = animation
	Skill = {
		CutlassDash = dashSlash,
		EmberBall = palmThrust,
		EmberBurst = eruption,
	} :: { [string]: Animation },

	Flinch = flinch,
	FlinchHeavy = flinchHeavy,
}

-- Animation du coup n° index d'une arme (si l'arme n'en a pas : celles des poings)
function AnimLibrary.ForCombo(weaponId: string, index: number): Animation
	local list = AnimLibrary.Combo[weaponId] or AnimLibrary.Combo.Fists
	return list[((index - 1) % #list) + 1]
end

return AnimLibrary

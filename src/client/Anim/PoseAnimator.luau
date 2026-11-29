--!strict
-- Moteur d'animation "procédurale" : il fait bouger les articulations (épaules,
-- coudes, taille, tête...) en changeant leur angle image par image, à partir de
-- poses décrites en degrés dans AnimLibrary.
--
-- Pourquoi pas des animations Roblox classiques ? Une animation Roblox doit être
-- publiée sur TON compte avant d'être jouée dans TON jeu. Celles-ci marchent tout
-- de suite, sans rien publier. Plus tard, tu pourras les remplacer par des
-- animations faites dans l'éditeur d'animation de Studio.
--
-- Tout est local : chaque joueur anime tous les personnages chez lui. Rien n'est
-- envoyé au serveur, et ça n'a AUCUN effet sur les dégâts ou les hitbox.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

-- Angles d'une articulation, en degrés :
--   X = tangage (bras vers l'avant / le haut si positif, buste vers l'arrière)
--   Y = lacet (pivot autour de l'axe vertical, positif = vers la gauche)
--   Z = roulis (bras droit écarté vers l'extérieur si positif)
export type Pose = { [string]: Vector3 }

export type Keyframe = {
	Time: number, -- secondes depuis le début de l'animation
	Pose: Pose, -- articulations absentes = position normale
	Ease: Enum.EasingStyle?, -- forme de la transition vers cette pose
}

export type Animation = {
	Name: string,
	Priority: number, -- une animation moins prioritaire ne coupe pas une plus prioritaire
	Keyframes: { Keyframe }, -- triées par Time, la dernière doit revenir à {} (repos)
}

type JointMap = { [string]: Motor6D }

type CharacterState = {
	Model: Model,
	Joints: JointMap,
	Current: Pose,
	From: Pose,
	Anim: Animation?,
	Time: number,
	Speed: number,
	FrozenUntil: number,
}

-- Nom logique -> { pièce qui contient le moteur, nom du moteur } pour R15 puis R6
local JOINTS_R15: { [string]: { string } } = {
	Torso = { "UpperTorso", "Waist" },
	Head = { "Head", "Neck" },
	RightArm = { "RightUpperArm", "RightShoulder" },
	LeftArm = { "LeftUpperArm", "LeftShoulder" },
	RightForearm = { "RightLowerArm", "RightElbow" },
	LeftForearm = { "LeftLowerArm", "LeftElbow" },
	RightHand = { "RightHand", "RightWrist" },
	LeftHand = { "LeftHand", "LeftWrist" },
	RightLeg = { "RightUpperLeg", "RightHip" },
	LeftLeg = { "LeftUpperLeg", "LeftHip" },
}

local JOINTS_R6: { [string]: { string } } = {
	Torso = { "HumanoidRootPart", "RootJoint" },
	Head = { "Torso", "Neck" },
	RightArm = { "Torso", "Right Shoulder" },
	LeftArm = { "Torso", "Left Shoulder" },
	RightLeg = { "Torso", "Right Hip" },
	LeftLeg = { "Torso", "Left Hip" },
}

local DEG = math.pi / 180

local states: { [Model]: CharacterState } = {}
-- Position "normale" de chaque moteur, mémorisée avant qu'on y touche
local baseC0: { [Motor6D]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local PoseAnimator = {}

local function findJoints(character: Model): JointMap
	local map: JointMap = {}
	local layout: { [string]: { string } } = if character:FindFirstChild("UpperTorso") then JOINTS_R15 else JOINTS_R6
	for name, path in layout do
		local holder = character:FindFirstChild(path[1])
		local motor = holder and holder:FindFirstChild(path[2])
		if motor and motor:IsA("Motor6D") then
			map[name] = motor
		end
	end
	return map
end

local function jointsValid(state: CharacterState): boolean
	for _, motor in state.Joints do
		if motor.Parent == nil or not motor:IsDescendantOf(state.Model) then
			return false
		end
	end
	return next(state.Joints) ~= nil
end

local function getState(character: Model): CharacterState
	local state = states[character]
	if not state then
		state = {
			Model = character,
			Joints = findJoints(character),
			Current = {},
			From = {},
			Anim = nil,
			Time = 0,
			Speed = 1,
			FrozenUntil = 0,
		}
		states[character] = state
	elseif not jointsValid(state) then
		-- L'apparence du joueur a remplacé des membres : on recherche les moteurs
		state.Joints = findJoints(character)
	end
	return state
end

-- Applique une rotation exprimée dans l'espace du buste, autour du pivot de l'articulation.
-- Marche pour R15 et R6 (dont les moteurs ne sont pas orientés pareil).
local function applyJoint(motor: Motor6D, angles: Vector3?)
	local base = baseC0[motor]
	if not base then
		base = motor.C0
		baseC0[motor] = base
	end
	if not angles or angles.Magnitude < 0.01 then
		motor.C0 = base
		return
	end
	local rotation = CFrame.fromEulerAnglesYXZ(angles.X * DEG, angles.Y * DEG, angles.Z * DEG)
	motor.C0 = CFrame.new(base.Position) * rotation * base.Rotation
end

local function samplePose(state: CharacterState, anim: Animation, t: number): Pose
	local keyframes = anim.Keyframes
	-- Trouve entre quelles poses on se trouve
	local prevTime, prevPose = 0, state.From
	local nextKf = keyframes[#keyframes]
	for _, kf in keyframes do
		if kf.Time >= t then
			nextKf = kf
			break
		end
		prevTime, prevPose = kf.Time, kf.Pose
	end
	local span = nextKf.Time - prevTime
	local raw = if span > 0 then math.clamp((t - prevTime) / span, 0, 1) else 1
	local style = nextKf.Ease or Enum.EasingStyle.Quad
	local alpha = TweenService:GetValue(raw, style, Enum.EasingDirection.Out)

	local result: Pose = {}
	for name in state.Joints do
		local a = prevPose[name] or Vector3.zero
		local b = nextKf.Pose[name] or Vector3.zero
		result[name] = a:Lerp(b, alpha)
	end
	return result
end

local function step(dt: number)
	local now = os.clock()
	for character, state in states do
		if character.Parent == nil then
			states[character] = nil
			continue
		end
		local anim = state.Anim
		if not anim then
			continue
		end
		if not jointsValid(state) then
			state.Joints = findJoints(character)
		end
		if now >= state.FrozenUntil then
			state.Time += dt * state.Speed
		end
		local last = anim.Keyframes[#anim.Keyframes]
		if state.Time >= last.Time then
			-- Fin : retour exact à la position normale
			for _, motor in state.Joints do
				applyJoint(motor, nil)
			end
			state.Current = {}
			state.Anim = nil
			continue
		end
		local pose = samplePose(state, anim, state.Time)
		for name, motor in state.Joints do
			applyJoint(motor, pose[name])
		end
		state.Current = pose
	end
end

-- Joue une animation sur un personnage. Renvoie false si une animation plus
-- prioritaire est en cours (ex : une réaction à un coup ne coupe JAMAIS une attaque).
function PoseAnimator.Play(character: Model, anim: Animation, speed: number?): boolean
	local state = getState(character)
	local current = state.Anim
	if current and current.Priority > anim.Priority then
		return false
	end
	state.From = state.Current -- part de la pose actuelle : enchaînement fluide
	state.Anim = anim
	state.Time = 0
	state.Speed = speed or 1
	state.FrozenUntil = 0
	return true
end

-- "Hit stop" : fige l'animation un court instant pour donner du poids aux coups.
function PoseAnimator.Freeze(character: Model, duration: number)
	local state = states[character]
	if state and state.Anim then
		state.FrozenUntil = math.max(state.FrozenUntil, os.clock() + duration)
	end
end

function PoseAnimator.PlayingPriority(character: Model): number
	local state = states[character]
	return if state and state.Anim then state.Anim.Priority else 0
end

function PoseAnimator.Start()
	RunService.RenderStepped:Connect(step)
end

return PoseAnimator

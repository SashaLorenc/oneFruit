--!strict
-- Tremblement de caméra et "coup de zoom" (FOV) pour les gros impacts.
-- Ne touche qu'à TA caméra, rien d'autre.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local FxConfig = require(script.Parent.Parent.FxConfig)

local CameraShake = {}

local trauma = 0 -- 0 à 1 : intensité actuelle
local DECAY = 2.8 -- vitesse à laquelle ça se calme (par seconde)
local MAX_ANGLE = math.rad(2.2)
local MAX_OFFSET = 0.45
local baseFov: number? = nil
local fovTween: Tween? = nil

function CameraShake.Shake(amount: number)
	trauma = math.clamp(trauma + amount * FxConfig.ShakeStrength, 0, 1)
end

-- Secousse qui diminue avec la distance (ex : explosion)
function CameraShake.ShakeAt(position: Vector3, amount: number, radius: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local distance = (camera.Focus.Position - position).Magnitude
	local falloff = 1 - math.clamp(distance / radius, 0, 1)
	if falloff > 0 then
		CameraShake.Shake(amount * falloff)
	end
end

-- Élargit brièvement le champ de vision (sensation de vitesse)
function CameraShake.FovPunch(extra: number, duration: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not baseFov then
		baseFov = camera.FieldOfView
	end
	local base = baseFov :: number
	if fovTween then
		fovTween:Cancel()
	end
	camera.FieldOfView = base + extra
	local tween = TweenService:Create(camera, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		FieldOfView = base,
	})
	fovTween = tween
	tween:Play()
end

function CameraShake.Start()
	-- Juste après la caméra de Roblox : on ajoute un petit décalage à chaque image
	RunService:BindToRenderStep("CombatCameraShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
		if trauma <= 0 then
			return
		end
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local power = trauma * trauma
		local t = os.clock() * 25
		local rx = math.noise(t, 0.1) * MAX_ANGLE * power
		local ry = math.noise(t, 5.3) * MAX_ANGLE * power
		local rz = math.noise(t, 9.7) * MAX_ANGLE * power
		local offset = Vector3.new(math.noise(t, 13.1), math.noise(t, 17.9), 0) * MAX_OFFSET * power
		camera.CFrame = camera.CFrame * CFrame.new(offset) * CFrame.Angles(rx, ry, rz)
		trauma = math.max(0, trauma - DECAY * dt)
	end)
end

return CameraShake

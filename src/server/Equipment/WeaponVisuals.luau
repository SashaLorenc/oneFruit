--!strict
-- Construit le modèle 3D d'une arme et l'attache à la main du personnage.
-- Si un vrai modèle 3D existe (pipeline IA, voir tools/asset-pipeline), il est
-- utilisé. Sinon, l'arme est construite avec de simples blocs.

local ModelLibrary = require(script.Parent.Parent.Assets.ModelLibrary)

local WeaponVisuals = {}

local VISUAL_NAME = "EquippedWeaponVisual"

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanQuery = false -- les attaques ne "touchent" pas les armes
	part.CanTouch = false
	part.Massless = true
	return part
end

local builders: { [string]: () -> Model } = {}

builders.Cutlass = function()
	local model = Instance.new("Model")
	model.Name = VISUAL_NAME

	local handle = makePart("Handle", Vector3.new(0.3, 1, 0.3), Color3.fromRGB(92, 58, 33), Enum.Material.Wood)
	handle.Parent = model
	model.PrimaryPart = handle

	local guard = makePart("Guard", Vector3.new(0.9, 0.15, 0.35), Color3.fromRGB(200, 160, 60), Enum.Material.Metal)
	guard.CFrame = handle.CFrame * CFrame.new(0, 0.55, 0)
	guard.Parent = model

	local blade = makePart("Blade", Vector3.new(0.12, 3.4, 0.45), Color3.fromRGB(210, 215, 225), Enum.Material.Metal)
	blade.CFrame = handle.CFrame * CFrame.new(0, 2.3, 0)
	blade.Parent = model

	for _, part in { guard, blade } do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = handle
		weld.Part1 = part
		weld.Parent = handle
	end
	return model
end

local function findHand(character: Model): BasePart?
	return (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")) :: BasePart?
end

-- visualId = nil -> retire l'arme visible
function WeaponVisuals.Apply(character: Model, visualId: string?)
	local old = character:FindFirstChild(VISUAL_NAME)
	if old then
		old:Destroy()
	end
	if not visualId then
		return
	end
	local hand = findHand(character)
	if not hand then
		return
	end
	local builder = builders[visualId]
	local model = ModelLibrary.Clone(visualId) or (if builder then builder() else nil)
	if not model then
		return
	end
	model.Name = VISUAL_NAME
	local handle = model.PrimaryPart :: BasePart
	-- Lame pointée vers l'avant, poignée dans la main
	local offsetY = if hand.Name == "Right Arm" then -1 else -0.2
	model:PivotTo(hand.CFrame * CFrame.new(0, offsetY, 0) * CFrame.Angles(math.rad(-90), 0, 0))

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = handle
	weld.Parent = handle
	model.Parent = character
end

return WeaponVisuals

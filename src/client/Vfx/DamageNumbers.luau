--!strict
-- Chiffres de dégâts qui "sautent" au-dessus de la cible.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local FxConfig = require(script.Parent.Parent.FxConfig)

local DamageNumbers = {}

local NORMAL = Color3.fromRGB(255, 235, 110)
local BIG = Color3.fromRGB(255, 90, 50)
local MINE = Color3.fromRGB(255, 120, 120) -- dégâts que TU reçois

export type Options = { Heavy: boolean?, OnMe: boolean? }

function DamageNumbers.Show(adornee: BasePart, amount: number, opts: Options?)
	local o: Options = opts or {}
	local big = o.Heavy or amount >= FxConfig.BigHitThreshold

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(if big then 140 else 100, if big then 56 else 40)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 250
	local start = Vector3.new(math.random(-15, 15) / 10, 2.5 + math.random() * 0.8, math.random(-15, 15) / 10)
	gui.StudsOffsetWorldSpace = start
	gui.Adornee = adornee
	gui.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = tostring(amount)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.TextColor3 = if o.OnMe then MINE elseif big then BIG else NORMAL
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(40, 10, 0)
	label.Rotation = math.random(-12, 12)
	label.Parent = gui

	-- "Pop" : apparaît en grand puis se pose
	local scale = Instance.new("UIScale")
	scale.Scale = if big then 2.2 else 1.7
	scale.Parent = label
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	-- Puis monte et disparaît
	task.delay(0.35, function()
		if gui.Parent then
			local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(gui, info, { StudsOffsetWorldSpace = start + Vector3.new(0, 2, 0) }):Play()
			TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
	Debris:AddItem(gui, 0.85)
end

return DamageNumbers

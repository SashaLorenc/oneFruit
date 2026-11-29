--!strict
-- Compteur de coups enchaînés, affiché à droite de l'écran.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local FxConfig = require(script.Parent.Parent.FxConfig)

local ComboCounter = {}

local count = 0
local lastHit = 0
local token = 0
local label: TextLabel
local scale: UIScale

function ComboCounter.Start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ComboCounter"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true

	label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(1, 0.5)
	label.Position = UDim2.new(1, -40, 0.4, 0)
	label.Size = UDim2.fromOffset(260, 70)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.TextColor3 = Color3.fromRGB(255, 220, 80)
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Color3.fromRGB(60, 20, 0)
	label.RichText = true
	label.TextTransparency = 1
	label.TextStrokeTransparency = 1
	label.Rotation = -6
	label.Parent = gui

	scale = Instance.new("UIScale")
	scale.Parent = label

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

-- À appeler quand un de TES coups touche
function ComboCounter.Hit()
	if not label then
		return
	end
	local now = os.clock()
	if now - lastHit > FxConfig.ComboTimeout then
		count = 0
	end
	count += 1
	lastHit = now
	token += 1
	local myToken = token

	if count < 2 then
		return
	end
	label.Text = `{count} <font size="30">COUPS !</font>`
	label.TextColor3 = if count >= 10 then Color3.fromRGB(255, 90, 50) else Color3.fromRGB(255, 220, 80)
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0
	scale.Scale = 1.5
	TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(FxConfig.ComboTimeout, function()
		if token == myToken then
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

return ComboCounter

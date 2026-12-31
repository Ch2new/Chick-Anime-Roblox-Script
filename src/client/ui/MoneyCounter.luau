--!strict
-- The player's money. It counts up to a new amount, and coins fly to it when money comes in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local React = require(ReplicatedStorage.Packages.React)
local playUiSound = require(script.Parent.Parent.playUiSound)
local sounds = require(script.Parent.Parent.sounds)
local Counter = require(script.Parent.Counter)
local theme = require(script.Parent.theme)

local COUNT_SECONDS = 0.6
local MAX_COINS = 12
local COIN_SIZE = 22
local COIN_SECONDS = 0.5
local BETWEEN_SECONDS = 0.04

local function newCoin(): Frame
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.AnchorPoint = Vector2.new(0.5, 0.5)
	coin.BackgroundColor3 = theme.money
	coin.BorderSizePixel = 0
	coin.Size = UDim2.fromOffset(COIN_SIZE, COIN_SIZE)
	coin.ZIndex = 9 -- over the shop
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = coin
	local stroke = Instance.new("UIStroke")
	stroke.Color = theme.coinEdge
	stroke.Thickness = 3
	stroke.Parent = coin
	return coin
end

-- From the middle of the screen, where the shop's sell button is, to `target`.
local function flyCoins(target: GuiObject, count: number)
	local screen = target:FindFirstAncestorWhichIsA("ScreenGui")
	if not screen then
		return
	end
	local corner, size = screen.AbsolutePosition, screen.AbsoluteSize
	local finish = target.AbsolutePosition + target.AbsoluteSize / 2 - corner
	local info = TweenInfo.new(COIN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	for index = 1, count do
		task.delay((index - 1) * BETWEEN_SECONDS, function()
			local coin = newCoin()
			local spread = Vector2.new(math.random() - 0.5, math.random() - 0.5) * 120
			local start = size / 2 + spread
			coin.Position = UDim2.fromOffset(start.X, start.Y)
			coin.Parent = screen
			TweenService:Create(coin, info, { Position = UDim2.fromOffset(finish.X, finish.Y) }):Play()
			task.delay(COIN_SECONDS, coin.Destroy, coin)
		end)
	end
end

local function MoneyCounter(props: { order: number, value: number })
	local shown, setShown = React.useBinding(props.value)
	local before = React.useRef(props.value)
	local label = React.useRef(nil :: TextLabel?)

	React.useEffect(function(): any
		local gained = props.value - before.current
		before.current = props.value
		if gained == 0 then
			return nil
		end
		if gained > 0 and label.current then
			playUiSound(sounds.coins, 0.6, 1)
			flyCoins(label.current, math.min(MAX_COINS, 3 + gained // 10))
		end

		local from, startedAt = shown:getValue(), os.clock()
		local counting: RBXScriptConnection
		counting = RunService.PreRender:Connect(function()
			local alpha = math.min(1, (os.clock() - startedAt) / COUNT_SECONDS)
			setShown(math.round(from + (props.value - from) * alpha))
			if alpha == 1 then
				counting:Disconnect()
			end
		end)
		return function()
			counting:Disconnect()
		end
	end, { props.value })

	return React.createElement(Counter, {
		order = props.order,
		labelRef = label,
		text = shown:map(function(value: number)
			return `เหรียญ {value}`
		end),
		color = theme.money,
	})
end

return MoneyCounter

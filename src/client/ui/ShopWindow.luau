--!strict
-- The shop. A new kind of goods is one more entry in `tabs`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)
local ShopController = require(script.Parent.Parent.ShopController)
local problemText = require(script.Parent.Parent.problemText)
local Button = require(script.Parent.Button)
local CropTabs = require(script.Parent.CropTabs)
local theme = require(script.Parent.theme)

local e = React.createElement

type TabProps = {
	data: Types.PlayerDataSnapshot,
	-- Sends a request with the arguments after `onDone`, and says why if it failed.
	-- Ignored right after another one.
	request: (name: Remotes.RequestName, onDone: (() -> ())?, ...any) -> (),
	say: (message: string) -> (),
}

-- After a purchase, so that a double tap does not buy twice.
local COOLDOWN_SECONDS = 0.6

-- The most likely first.
local rarities: { Types.Rarity } = {}
for rarity in Config.randomEggRarityChance do
	table.insert(rarities, rarity)
end
table.sort(rarities, function(a: Types.Rarity, b: Types.Rarity)
	return Config.randomEggRarityChance[a] > Config.randomEggRarityChance[b]
end)

local function Text(props: { text: string, order: number, size: number?, height: number? })
	return e("TextLabel", {
		BackgroundTransparency = 1,
		Font = theme.font,
		LayoutOrder = props.order,
		Size = UDim2.new(1, 0, 0, props.height or 22),
		Text = props.text,
		TextColor3 = theme.ink,
		TextSize = props.size or 20,
		TextWrapped = true,
	})
end

local function RandomEggTab(props: TabProps)
	local owned = props.data.eggs.Shop or {}
	local missing = Config.randomEggPrice - props.data.money

	-- The new egg shows up in the data, which is how the player learns its rarity.
	local before = React.useRef(owned)
	React.useEffect(function()
		for _, rarity in rarities do
			if (owned[rarity] or 0) > (before.current[rarity] or 0) then
				props.say(`ได้ไข่ {rarity} 1 ฟอง!`)
			end
		end
		before.current = owned
	end, { owned })

	local chances = {}
	for order, rarity in rarities do
		chances[rarity] = e("TextLabel", {
			BackgroundColor3 = theme.card,
			Font = theme.font,
			LayoutOrder = order,
			Size = UDim2.new(1 / #rarities, -5, 1, 0),
			Text = `{rarity} {math.round(Config.randomEggRarityChance[rarity] * 100)}%\nมีอยู่ {owned[rarity] or 0} ฟอง`,
			TextColor3 = theme.ink,
			TextSize = 20,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
		})
	end

	return e(React.Fragment, nil, {
		Title = e(Text, { order = 1, text = "ไข่สุ่ม ได้ไก่สายพันธุ์ไหน ต้องฟักถึงจะรู้" }),
		Chances = e("Frame", { BackgroundTransparency = 1, LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 46) }, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Items = e(React.Fragment, nil, chances),
		}),
		Buy = e(Button, {
			order = 3,
			disabled = missing > 0,
			text = if missing > 0
				then `ราคา {Config.randomEggPrice} เหรียญ ขาดอีก {missing}`
				else `ซื้อ 1 ฟอง {Config.randomEggPrice} เหรียญ`,
			onPress = function()
				props.request("BuyRandomEgg")
			end,
		}),
	})
end

local function SellTab(props: TabProps)
	local eggs = PlayerDataController.countFarmEggs(props.data)
	local total = eggs * Config.eggSellPrice
	return e(React.Fragment, nil, {
		Title = e(Text, { order = 1, text = `รับซื้อไข่จากฟาร์ม ฟองละ {Config.eggSellPrice} เหรียญ` }),
		Count = e(Text, { order = 2, text = `มีไข่ {eggs} ฟอง`, size = 26, height = 46 }),
		Sell = e(Button, {
			order = 3,
			disabled = eggs == 0,
			text = if eggs == 0 then "ไปเก็บไข่มาก่อนนะ" else `ขายทั้งหมด ได้ {total} เหรียญ`,
			onPress = function()
				props.request("SellEggs", function()
					props.say(`ขายไข่แล้ว ได้ {total} เหรียญ!`)
				end)
			end,
		}),
	})
end

local tabs = {
	{ name = "ขายไข่", component = SellTab },
	{ name = "ไข่สุ่ม", component = RandomEggTab },
	{ name = "ขายผัก", component = CropTabs.Vegetables },
	{ name = "เมล็ด", component = CropTabs.Seeds },
	{ name = "กระเป๋า", component = CropTabs.Bag },
}

local function ShopWindow(props: { data: Types.PlayerDataSnapshot })
	-- Opens on selling when there is something to sell.
	local selected, setSelected = React.useState(
		if PlayerDataController.countFarmEggs(props.data) > 0 then "ขายไข่" else "ไข่สุ่ม"
	)
	local message, setMessage = React.useState("")
	local waiting = React.useRef(false)

	-- The open tab, or nil once the window closes: a reply that comes later is not shown.
	local shown = React.useRef(selected :: string?)
	React.useEffect(function()
		shown.current = selected
		return function()
			shown.current = nil
		end
	end, { selected })

	local function request(name: Remotes.RequestName, onDone: (() -> ())?, ...: any)
		if waiting.current then
			return
		end
		waiting.current = true
		task.delay(COOLDOWN_SECONDS, function()
			waiting.current = false
		end)
		local reply = Remotes.invoke(name, ...)
		if shown.current ~= selected then
			return
		end
		if not reply.ok then
			setMessage(problemText(reply.reason))
		elseif onDone then
			onDone()
		end
	end

	local tabButtons = {}
	local content
	for index, tab in tabs do
		local isSelected = tab.name == selected
		if isSelected then
			content = e(tab.component, { data = props.data, request = request, say = setMessage })
		end
		tabButtons[tab.name] = e(Button, {
			order = index,
			text = tab.name,
			color = if isSelected then theme.paper else theme.panel,
			textColor = if isSelected then theme.ink else theme.white,
			size = UDim2.fromOffset(84, theme.tapSize),
			onPress = function()
				setSelected(tab.name)
				setMessage("")
			end,
		})
	end

	return e("Frame", {
		Active = true, -- taps on the window do not reach the game behind it
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = theme.panel,
		-- Centered below the money counter. A phone 360 pixels high has 281 for both.
		Position = UDim2.new(0.5, 0, 0.5, 25),
		Size = UDim2.new(0.94, 0, 1, -51),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 18) }),
		Limit = e("UISizeConstraint", { MaxSize = Vector2.new(560, 380) }),
		Tabs = e("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(8, 6),
			Size = UDim2.new(1, -72, 0, theme.tapSize),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Items = e(React.Fragment, nil, tabButtons),
		}),
		Close = e(Button, {
			text = "X",
			color = theme.close,
			anchor = Vector2.new(1, 0),
			position = UDim2.new(1, -8, 0, 6),
			size = UDim2.fromOffset(theme.tapSize, theme.tapSize),
			onPress = ShopController.close,
		}),
		Body = e("Frame", {
			BackgroundColor3 = theme.paper,
			Position = UDim2.fromOffset(8, 58),
			Size = UDim2.new(1, -16, 1, -64),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
			Padding = e("UIPadding", {
				PaddingBottom = UDim.new(0, 6),
				PaddingLeft = UDim.new(0, 12),
				PaddingRight = UDim.new(0, 12),
				PaddingTop = UDim.new(0, 6),
			}),
			Layout = e("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
			Tab = content,
			Message = e(Text, { order = 10, text = message, height = 20 }),
		}),
	})
end

return ShopWindow

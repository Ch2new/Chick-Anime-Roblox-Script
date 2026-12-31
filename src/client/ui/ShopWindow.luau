--!strict
-- The shop. A new kind of goods is one more entry in `tabs`.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local PlayerDataController = require(script.Parent.Parent.PlayerDataController)
local ShopController = require(script.Parent.Parent.ShopController)
local Button = require(script.Parent.Button)
local theme = require(script.Parent.theme)

local e = React.createElement

type TabProps = {
	data: Types.PlayerDataSnapshot,
	-- Sends a request, and says `done` or why it failed. Ignored while another is running.
	request: (name: Remotes.RequestName, done: string) -> (),
}

local RARITIES: { Types.Rarity } = { "Common", "Uncommon" }

local PROBLEMS: { [string]: string } = {
	NotEnoughMoney = "เงินไม่พอ",
	NoEggs = "ยังไม่มีไข่ให้ขาย",
	RateLimited = "กดเร็วไปนิด ลองใหม่อีกครั้งนะ",
}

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

	local chances = {}
	for order, rarity in RARITIES do
		chances[rarity] = e("TextLabel", {
			BackgroundColor3 = theme.card,
			Font = theme.font,
			LayoutOrder = order,
			Size = UDim2.new(1 / #RARITIES, -5, 1, 0),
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
				props.request("BuyRandomEgg", "ได้ไข่สุ่มแล้ว 1 ฟอง!")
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
				props.request("SellEggs", "ขายไข่แล้ว!")
			end,
		}),
	})
end

local tabs = {
	{ name = "ขายไข่", component = SellTab },
	{ name = "ไข่สุ่ม", component = RandomEggTab },
}

local function ShopWindow(props: { data: Types.PlayerDataSnapshot })
	-- Opens on selling when there is something to sell.
	local selected, setSelected = React.useState(
		if PlayerDataController.countFarmEggs(props.data) > 0 then 1 else 2
	)
	local message, setMessage = React.useState("")
	local waiting = React.useRef(false)

	local function request(name: Remotes.RequestName, done: string)
		if waiting.current then
			return
		end
		waiting.current = true
		local reply = Remotes.invoke(name)
		waiting.current = false
		setMessage(if reply.ok then done else PROBLEMS[reply.reason or ""] or "ไม่สำเร็จ ลองใหม่อีกครั้งนะ")
	end

	local tabButtons = {}
	for index, tab in tabs do
		tabButtons[tab.name] = e(Button, {
			order = index,
			text = tab.name,
			color = if index == selected then theme.paper else theme.panel,
			textColor = if index == selected then theme.ink else theme.white,
			size = UDim2.fromOffset(110, theme.tapSize),
			onPress = function()
				setSelected(index)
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
		Size = UDim2.new(0.94, 0, 0, 230),
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 18) }),
		Limit = e("UISizeConstraint", { MaxSize = Vector2.new(460, math.huge) }),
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
			Tab = e(tabs[selected].component, { data = props.data, request = request }),
			Message = e(Text, { order = 10, text = message, height = 20 }),
		}),
	})
end

return ShopWindow

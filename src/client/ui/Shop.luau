--!strict
-- The shop window. To add a tab, add it to `tabs` with a function that returns its rows.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local Types = require(ReplicatedStorage.Shared.Types)
local ShopController = require(script.Parent.Parent.ShopController)
local cropNames = require(script.Parent.Parent.cropNames)
local request = require(script.Parent.Parent.request)

local e = React.createElement

local CREAM = Color3.fromRGB(250, 240, 215)
local BROWN = Color3.fromRGB(75, 50, 30)
local GREEN = Color3.fromRGB(70, 140, 60)
local GREY = Color3.fromRGB(150, 140, 125)
local WHITE = Color3.new(1, 1, 1)

type Data = Types.PlayerDataSnapshot

local function button(props: { text: string, enabled: boolean, width: number, order: number?, onClick: () -> () })
	return e("TextButton", {
		LayoutOrder = props.order,
		Size = UDim2.fromOffset(props.width, 44),
		BackgroundColor3 = if props.enabled then GREEN else GREY,
		AutoButtonColor = props.enabled,
		Active = props.enabled,
		TextColor3 = WHITE,
		TextSize = 16,
		Text = props.text,
		[React.Event.Activated] = function()
			if props.enabled then
				props.onClick()
			end
		end,
	}, { Corner = e("UICorner") })
end

local function row(order: number, text: string, buttons: { any })
	local children: { any } = {
		e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	}
	for _, item in buttons do
		table.insert(children, item)
	end
	return e("Frame", {
		LayoutOrder = order,
		Size = UDim2.new(1, -10, 0, 52),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.4,
	}, {
		Corner = e("UICorner"),
		Text = e("TextLabel", {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -20, 1, 0),
			BackgroundTransparency = 1,
			TextColor3 = BROWN,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
		}),
		Buttons = e("Frame", {
			Size = UDim2.new(1, -6, 1, 0),
			BackgroundTransparency = 1,
		}, children),
	})
end

local function duration(seconds: number): string
	return if seconds < 60 then `{seconds} วินาที` else `{seconds // 60} นาที`
end

local function buyRows(data: Data): { [string]: any }
	local rows: { [string]: any } = {}
	for index, crop in Config.cropOrder do
		local config = Config.crops[crop]
		local buttons = {}
		for order, amount in { 1, Config.maxSeedsPerPurchase } do
			local price = config.seedPrice * amount
			table.insert(buttons, button({
				text = `x{amount} = {price}`,
				enabled = data.money >= price,
				width = 106,
				order = order,
				onClick = function()
					request("BuySeeds", crop, amount)
				end,
			}))
		end
		local text = `{cropNames[crop]}  ({duration(config.growSeconds)})\nขายได้ {config.sellPrice} เหรียญ  มีเมล็ด {data.seeds[crop] or 0}`
		rows[crop] = row(index, text, buttons)
	end
	return rows
end

local function sellRows(data: Data): { [string]: any }
	local rows: { [string]: any } = {}
	local income = 0
	for index, crop in Config.cropOrder do
		local config = Config.crops[crop]
		local vegetables = data.vegetables[crop] or 0
		if vegetables > 0 then
			income += vegetables * config.sellPrice
			rows[`Vegetable{crop}`] =
				row(index, `{cropNames[crop]} x{vegetables}  =  {vegetables * config.sellPrice} เหรียญ`, {})
		end
		local seeds = data.seeds[crop] or 0
		if seeds > 0 then
			rows[`Seed{crop}`] = row(100 + index, `เมล็ด{cropNames[crop]} x{seeds}`, {
				button({
					text = `ขายคืน {seeds * config.seedPrice} เหรียญ`,
					enabled = true,
					width = 180,
					onClick = function()
						request("SellSeeds", crop)
					end,
				}),
			})
		end
	end
	rows.All = row(0, if income > 0 then "ผักในกระเป๋า" else "ยังไม่มีผักให้ขาย", {
		button({
			text = `ขายผักทั้งหมด {income} เหรียญ`,
			enabled = income > 0,
			width = 250,
			onClick = function()
				request("SellVegetables")
			end,
		}),
	})
	return rows
end

local function upgradeRows(data: Data): { [string]: any }
	local current = Config.bags[data.bag]
	local nextBag = Config.bags[data.bag + 1]
	if not nextBag then
		return { Bag = row(1, `กระเป๋า {current.slots} ช่อง (ใหญ่สุดแล้ว)`, {}) }
	end
	return {
		Bag = row(1, `กระเป๋า {current.slots} → {nextBag.slots} ช่อง`, {
			button({
				text = `{nextBag.price} เหรียญ`,
				enabled = data.money >= nextBag.price,
				width = 140,
				onClick = function()
					request("BuyBag", data.bag + 1)
				end,
			}),
		}),
	}
end

local tabs: { { name: string, rows: (data: Data) -> { [string]: any } } } = {
	{ name = "ซื้อเมล็ด", rows = buyRows },
	{ name = "ขาย", rows = sellRows },
	{ name = "อัปเกรด", rows = upgradeRows },
}

local function Shop(props: { data: Data })
	local data = props.data
	local tab, setTab = React.useState(1)

	local tabButtons: { any } = {
		e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 6),
		}),
	}
	for index, item in tabs do
		table.insert(tabButtons, e("TextButton", {
			LayoutOrder = index,
			Size = UDim2.fromOffset(100, 44),
			BackgroundColor3 = if tab == index then GREEN else BROWN,
			TextColor3 = WHITE,
			TextSize = 18,
			Text = item.name,
			[React.Event.Activated] = function()
				setTab(index)
			end,
		}, { Corner = e("UICorner") }))
	end

	local rows = tabs[tab].rows(data)
	rows.Layout = e("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	})

	return e("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.9, 0.9),
		BackgroundColor3 = CREAM,
		Active = true, -- so that taps do not reach the game behind it
	}, {
		Corner = e("UICorner"),
		Limit = e("UISizeConstraint", { MaxSize = Vector2.new(560, 480) }),
		Tabs = e("Frame", {
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.new(1, -80, 0, 44),
			BackgroundTransparency = 1,
		}, tabButtons),
		Close = e("TextButton", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 12),
			Size = UDim2.fromOffset(44, 44),
			BackgroundColor3 = Color3.fromRGB(170, 60, 45),
			TextColor3 = WHITE,
			TextSize = 22,
			Text = "X",
			[React.Event.Activated] = function()
				ShopController.setOpen(false)
			end,
		}, { Corner = e("UICorner") }),
		Status = e("TextLabel", {
			Position = UDim2.fromOffset(12, 60),
			Size = UDim2.new(1, -24, 0, 26),
			BackgroundTransparency = 1,
			TextColor3 = BROWN,
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = `เงิน {data.money} เหรียญ   กระเป๋า {data.bagSlotsUsed}/{Config.bags[data.bag].slots} ช่อง`,
		}),
		Rows = e("ScrollingFrame", {
			key = `tab{tab}`, -- each tab starts at the top
			Position = UDim2.fromOffset(12, 90),
			Size = UDim2.new(1, -24, 1, -102),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			ScrollBarThickness = 6,
			ScrollBarImageColor3 = BROWN,
		}, rows),
	})
end

return Shop

--!strict
-- The shop's tabs for the crop system: seeds, vegetables and the bag.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local React = require(ReplicatedStorage.Packages.React)
local cropNames = require(script.Parent.Parent.cropNames)
local robuxUpgrade = require(script.Parent.Parent.robuxUpgrade)
local Button = require(script.Parent.Button)
local ShopList = require(script.Parent.ShopList)
local theme = require(script.Parent.theme)

local e = React.createElement
local List, Row = ShopList.List, ShopList.Row

type TabProps = ShopList.TabProps

local function duration(seconds: number): string
	return if seconds < 60 then `{seconds} วินาที` else `{seconds // 60} นาที`
end

local CropTabs = {}

function CropTabs.Seeds(props: TabProps)
	local rows = {}
	for index, crop in Config.cropOrder do
		local config = Config.crops[crop]
		local buttons = {}
		for order, amount in { 1, Config.maxSeedsPerPurchase } do
			local price = config.seedPrice * amount
			buttons[`Buy{amount}`] = e(Button, {
				order = order,
				disabled = props.data.money < price,
				size = UDim2.fromOffset(112, theme.tapSize),
				text = `x{amount} = {price}`,
				onPress = function()
					props.request("BuySeeds", function()
						props.say(`ได้เมล็ด{cropNames[crop]} {amount} เมล็ด`)
					end, crop, amount)
				end,
			})
		end
		rows[crop] = e(Row, {
			order = index,
			text = `{cropNames[crop]}  {duration(config.growSeconds)}\nขายได้ {config.sellPrice}  มีเมล็ด {props.data.seeds[crop] or 0}`,
			buttons = buttons,
		})
	end
	return e(List, { rows = rows })
end

function CropTabs.Vegetables(props: TabProps)
	local rows = {}
	local income = 0
	for index, crop in Config.cropOrder do
		local config = Config.crops[crop]
		local vegetables = props.data.vegetables[crop] or 0
		if vegetables > 0 then
			income += vegetables * config.sellPrice
			rows[`Vegetable{crop}`] = e(Row, {
				order = index,
				text = `{cropNames[crop]} x{vegetables} = {vegetables * config.sellPrice} เหรียญ`,
			})
		end
		local seeds = props.data.seeds[crop] or 0
		if seeds > 0 then
			rows[`Seed{crop}`] = e(Row, {
				order = 100 + index,
				text = `เมล็ด{cropNames[crop]} x{seeds}`,
				buttons = {
					Sell = e(Button, {
						size = UDim2.fromOffset(150, theme.tapSize),
						text = `ขายคืน {seeds * config.seedPrice}`,
						onPress = function()
							props.request("SellSeeds", nil, crop)
						end,
					}),
				},
			})
		end
	end
	rows.All = e(Row, {
		order = 0,
		text = if income > 0 then "ผักในกระเป๋า" else "ยังไม่มีผักให้ขาย",
		buttons = {
			Sell = e(Button, {
				disabled = income == 0,
				size = UDim2.fromOffset(260, theme.tapSize),
				text = `ขายทั้งหมด {income} เหรียญ`,
				onPress = function()
					props.request("SellVegetables", function()
						props.say(`ขายผักแล้ว ได้ {income} เหรียญ!`)
					end)
				end,
			}),
		},
	})
	return e(List, { rows = rows })
end

function CropTabs.Bag(props: TabProps)
	local data = props.data
	local current = Config.bags[data.bag]
	local nextBag = Config.bags[data.bag + 1]
	local rows = {
		Used = e(Row, { order = 1, text = `ใช้ไป {data.bagSlotsUsed} จาก {current.slots} ช่อง  ช่องละ {Config.itemsPerSlot} ชิ้น` }),
	}
	if nextBag then
		rows.Next = e(Row, {
			order = 2,
			text = `ขยายเป็น {nextBag.slots} ช่อง`,
			buttons = {
				Buy = e(Button, {
					order = 1,
					disabled = data.money < nextBag.price,
					size = UDim2.fromOffset(180, theme.tapSize),
					text = `{nextBag.price} เหรียญ`,
					onPress = function()
						props.request("BuyBag", function()
							props.say(`กระเป๋าใหญ่ขึ้นเป็น {nextBag.slots} ช่องแล้ว!`)
						end, data.bag + 1)
					end,
				}),
				-- No price here: Roblox's window shows it.
				Robux = if robuxUpgrade.productFor(data, "bag")
					then e(Button, {
						order = 2,
						color = theme.panel,
						size = UDim2.fromOffset(100, theme.tapSize),
						text = "Robux",
						onPress = function()
							robuxUpgrade.prompt(data, "bag")
						end,
					})
					else nil,
			},
		})
	else
		rows.Next = e(Row, { order = 2, text = "กระเป๋าใหญ่ที่สุดแล้ว" })
	end
	return e(List, { rows = rows })
end

return CropTabs

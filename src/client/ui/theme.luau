--!strict
-- Colors and fonts, in one place until the team agrees on a UI style (issue #6).

return table.freeze({
	font = Enum.Font.BuilderSansBold,
	panel = Color3.fromRGB(74, 44, 28),
	paper = Color3.fromRGB(255, 244, 222),
	card = Color3.fromRGB(246, 226, 190),
	ink = Color3.fromRGB(74, 44, 28),
	money = Color3.fromRGB(255, 214, 92),
	coinEdge = Color3.fromRGB(214, 140, 40),
	egg = Color3.fromRGB(255, 240, 214),
	sky = Color3.fromRGB(190, 225, 255),
	action = Color3.fromRGB(70, 150, 72),
	disabled = Color3.fromRGB(150, 134, 116),
	close = Color3.fromRGB(196, 74, 58),
	white = Color3.new(1, 1, 1),
	-- The smallest button that is easy to tap on a phone (D06).
	tapSize = 48,
})

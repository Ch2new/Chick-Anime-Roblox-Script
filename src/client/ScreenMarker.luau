--!strict
-- A label on the screen over a place in the world. When that place is out of view, it stays at
-- the edge of the screen, on the side to turn to.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local theme = require(script.Parent.ui.theme)

-- Pixels from the edges to keep clear, for the counters, the seeds and the buttons.
local SIDE, TOP, BOTTOM = 170, 130, 130

local ScreenMarker = {}
ScreenMarker.__index = ScreenMarker

type State = { gui: ScreenGui, label: TextLabel }
export type ScreenMarker = typeof(setmetatable({} :: State, ScreenMarker))

function ScreenMarker.new(): ScreenMarker
	local gui = Instance.new("ScreenGui")
	gui.Name = "ScreenMarker"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.AutomaticSize = Enum.AutomaticSize.XY
	label.BackgroundColor3 = theme.panel
	label.BackgroundTransparency = 0.3
	label.Font = theme.font
	label.TextColor3 = theme.white
	label.TextSize = 20
	label.Parent = gui
	local corner = Instance.new("UICorner")
	corner.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	padding.Parent = label

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return setmetatable({ gui = gui, label = label } :: State, ScreenMarker)
end

function ScreenMarker.show(self: ScreenMarker, position: Vector3, text: string)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local screen = camera.ViewportSize
	local point = camera:WorldToViewportPoint(position)
	local x, y = point.X, point.Y
	if point.Z < 0 then
		-- Behind the camera, where the point comes out mirrored.
		x = if x < screen.X / 2 then screen.X else 0
		y = screen.Y / 2
	end
	-- `max` first: a very small screen has no room between the margins.
	x = math.clamp(x, SIDE, math.max(SIDE, screen.X - SIDE))
	y = math.clamp(y, TOP, math.max(TOP, screen.Y - BOTTOM))
	self.label.Position = UDim2.fromOffset(x, y)
	self.label.Text = text
end

function ScreenMarker.destroy(self: ScreenMarker)
	self.gui:Destroy()
end

return ScreenMarker

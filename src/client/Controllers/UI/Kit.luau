--!strict
-- Tiny UI toolkit: theme + constructors + animations. Everything in the
-- interface is built with these so the look stays consistent.

local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local Kit = {}

Kit.Theme = {
	Panel = Color3.fromRGB(32, 22, 58),
	PanelLight = Color3.fromRGB(52, 38, 88),
	Card = Color3.fromRGB(44, 32, 76),
	Stroke = Color3.fromRGB(170, 140, 255),
	Text = Color3.fromRGB(245, 238, 255),
	Muted = Color3.fromRGB(180, 168, 215),
	Accent = Color3.fromRGB(255, 160, 230),
	Good = Color3.fromRGB(130, 240, 170),
	Bad = Color3.fromRGB(255, 120, 130),
	Gold = Color3.fromRGB(255, 215, 120),
	Title = Enum.Font.FredokaOne,
	Body = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
}
local T = Kit.Theme

type Props = { [string]: any }

function Kit.New(class: string, props: Props?, children: { Instance }?): any
	local inst = Instance.new(class)
	if props then
		for k, v in props do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Kit.Corner(r: number?): UICorner
	return Kit.New("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

function Kit.Stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Kit.New("UIStroke", {
		Color = color or T.Stroke, Thickness = thickness or 1.5, Transparency = transparency or 0.45,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Kit.Padding(px: number): UIPadding
	local u = UDim.new(0, px)
	return Kit.New("UIPadding", { PaddingTop = u, PaddingBottom = u, PaddingLeft = u, PaddingRight = u })
end

function Kit.Gradient(a: Color3, b: Color3, rot: number?): UIGradient
	return Kit.New("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rot or 90 })
end

function Kit.List(dir: Enum.FillDirection?, pad: number?, align: Enum.HorizontalAlignment?): UIListLayout
	return Kit.New("UIListLayout", {
		FillDirection = dir or Enum.FillDirection.Vertical,
		Padding = UDim.new(0, pad or 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
	})
end

function Kit.Panel(props: Props?): Frame
	local f = Kit.New("Frame", {
		BackgroundColor3 = T.Panel, BackgroundTransparency = 0.12, BorderSizePixel = 0,
	}, { Kit.Corner(16), Kit.Stroke() })
	if props then
		for k, v in props do
			(f :: any)[k] = v
		end
	end
	return f
end

function Kit.Label(text: string, props: Props?): TextLabel
	local l = Kit.New("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextColor3 = T.Text, Font = T.Body,
		TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 20), AutomaticSize = Enum.AutomaticSize.None, RichText = true,
	})
	if props then
		for k, v in props do
			(l :: any)[k] = v
		end
	end
	return l
end

-- Sounds that ship with every Roblox client (no asset uploads needed).
local SOUNDS = {
	click = { id = "rbxasset://sounds/electronicpingshort.wav", vol = 0.25, pitch = 1.6 },
	open = { id = "rbxasset://sounds/swoosh.wav", vol = 0.35, pitch = 1.4 },
	gain = { id = "rbxasset://sounds/electronicpingshort.wav", vol = 0.3, pitch = 2.2 },
	level = { id = "rbxasset://sounds/electronicpingshort.wav", vol = 0.6, pitch = 0.8 },
	error = { id = "rbxasset://sounds/clickfast.wav", vol = 0.4, pitch = 0.7 },
	breath = { id = "rbxasset://sounds/swoosh.wav", vol = 0.5, pitch = 0.22 },
	boom = { id = "rbxasset://sounds/swoosh.wav", vol = 0.8, pitch = 0.12 },
}
Kit.SfxVolume = 0.7
function Kit.Sound(name: string, pitchMul: number?, volMul: number?)
	local s = SOUNDS[name]
	if not s or Kit.SfxVolume <= 0 then
		return
	end
	local snd = Instance.new("Sound")
	snd.SoundId = s.id
	snd.Volume = s.vol * Kit.SfxVolume * (volMul or 1)
	snd.PlaybackSpeed = s.pitch * (pitchMul or 1)
	snd.Parent = SoundService
	snd:Play()
	snd.Ended:Once(function()
		snd:Destroy()
	end)
	task.delay(6, function()
		if snd.Parent then
			snd:Destroy()
		end
	end)
end

function Kit.Button(text: string, color: Color3?, onClick: (() -> ())?, props: Props?): TextButton
	local base = color or T.Accent
	local b = Kit.New("TextButton", {
		Text = text, Font = T.Title, TextSize = 17, TextColor3 = Color3.fromRGB(40, 20, 60),
		BackgroundColor3 = base, AutoButtonColor = false, BorderSizePixel = 0,
		Size = UDim2.fromOffset(120, 36),
	}, { Kit.Corner(10), Kit.Gradient(Color3.new(1, 1, 1), Color3.fromRGB(210, 210, 230)) })
	if props then
		for k, v in props do
			(b :: any)[k] = v
		end
	end
	local scale = Kit.New("UIScale", { Parent = b })
	b.MouseEnter:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1.05 }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
	end)
	b.Activated:Connect(function()
		if not b.Active then
			Kit.Sound("error")
			return
		end
		Kit.Sound("click")
		scale.Scale = 0.92
		TweenService:Create(scale, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		if onClick then
			onClick()
		end
	end)
	return b
end

function Kit.SetEnabled(b: TextButton, enabled: boolean)
	b.Active = enabled
	b.BackgroundTransparency = if enabled then 0 else 0.55
	b.TextTransparency = if enabled then 0 else 0.35
end

function Kit.Bar(props: Props?): (Frame, Frame)
	local bg = Kit.New("Frame", { BackgroundColor3 = Color3.fromRGB(20, 12, 36), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 12) }, { Kit.Corner(6) })
	local fill = Kit.New("Frame", { Name = "Fill", BackgroundColor3 = T.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bg }, { Kit.Corner(6) })
	if props then
		for k, v in props do
			(bg :: any)[k] = v
		end
	end
	return bg, fill
end

function Kit.SetBar(fill: Frame, frac: number, animate: boolean?)
	frac = math.clamp(frac, 0, 1)
	if animate == false then
		fill.Size = UDim2.fromScale(frac, 1)
	else
		TweenService:Create(fill, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(frac, 1) }):Play()
	end
end

function Kit.Scroll(props: Props?): ScrollingFrame
	local s = Kit.New("ScrollingFrame", {
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		ScrollBarImageColor3 = T.Stroke, AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(), Size = UDim2.fromScale(1, 1), ScrollingDirection = Enum.ScrollingDirection.Y,
	})
	if props then
		for k, v in props do
			(s :: any)[k] = v
		end
	end
	return s
end

function Kit.Card(height: number?, props: Props?): Frame
	local c = Kit.New("Frame", {
		BackgroundColor3 = T.Card, BackgroundTransparency = 0.05, BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 0, height or 80), AutomaticSize = if height then Enum.AutomaticSize.None else Enum.AutomaticSize.Y,
	}, { Kit.Corner(12), Kit.Stroke(T.Stroke, 1, 0.7), Kit.Padding(10) })
	if props then
		for k, v in props do
			(c :: any)[k] = v
		end
	end
	return c
end

function Kit.Clear(container: Instance)
	for _, c in container:GetChildren() do
		if not c:IsA("UIListLayout") and not c:IsA("UIGridLayout") and not c:IsA("UIPadding") and not c:IsA("UICorner") and not c:IsA("UIStroke") then
			c:Destroy()
		end
	end
end

function Kit.Pop(gui: GuiObject, duration: number?)
	local sc = gui:FindFirstChildOfClass("UIScale") or Kit.New("UIScale", { Parent = gui })
	sc.Scale = 0.6
	TweenService:Create(sc, TweenInfo.new(duration or 0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

function Kit.Fmt(n: number): string
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e4 then
		return string.format("%.1fk", n / 1e3)
	end
	return tostring(math.floor(n))
end

function Kit.Hex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

return Kit

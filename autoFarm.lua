-- ============================================================
-- gingerSkate REPLAYER (UI Edition)
-- Matches gingerSkate v32 UI Style
-- ============================================================

local Players            = game:GetService("Players")
local UserInputService   = game:GetService("UserInputService")
local TweenService       = game:GetService("TweenService")
local RunService         = game:GetService("RunService")

local LP = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

-- ============================================================
-- GUI SETUP (Matches v32 Style)
-- ============================================================
local parent
do
    local pg = LP:FindFirstChild("PlayerGui")
    if not pg then
        local ok, res = pcall(function() return LP:WaitForChild("PlayerGui", 5) end)
        pg = ok and res or nil
    end
    parent = pg or (function()
        local ok, cg = pcall(function() return game:GetService("CoreGui") end)
        return ok and cg or nil
    end)()
end
if not parent then warn("[Replayer] No GUI parent") return end

-- Cleanup old UIs
pcall(function()
    for _, n in ipairs({"GS_Replayer","gingerSkateReplay"}) do
        local o = parent:FindFirstChild(n)
        if o then o:Destroy() end
    end
end)

local connections = {}
local function track(conn)
    if conn then table.insert(connections, conn) end
    return conn
end
local function disconnectAll()
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    connections = {}
end

-- Colors (Exact match from v32)
local COLORS = {
    background = Color3.fromRGB(15, 17, 26),
    panel      = Color3.fromRGB(23, 26, 39),
    panel2     = Color3.fromRGB(31, 35, 51),
    stroke     = Color3.fromRGB(55, 64, 88),
    text       = Color3.fromRGB(238, 241, 250),
    muted      = Color3.fromRGB(150, 160, 183),
    accent     = Color3.fromRGB(111, 142, 255),
    green      = Color3.fromRGB(67, 190, 133),
    red        = Color3.fromRGB(230, 90, 102),
    amber      = Color3.fromRGB(235, 177, 75),
}

local function make(className, properties, parent_)
    local inst = Instance.new(className)
    for prop, value in pairs(properties or {}) do inst[prop] = value end
    inst.Parent = parent_
    return inst
end
local function round(inst, radius)
    make("UICorner", {CornerRadius = UDim.new(0, radius or 10)}, inst)
end
local function outline(inst, color, thickness)
    make("UIStroke", {Color = color or COLORS.stroke, Thickness = thickness or 1}, inst)
end

local gui = make("ScreenGui", {
    Name = "GS_Replayer",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, parent)

local main = make("Frame", {
    Name = "Main",
    Position = UDim2.new(0, 24, 0, 60),
    Size = UDim2.new(0, 320, 0, 480), -- Slightly narrower than collector
    BackgroundColor3 = COLORS.background,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, gui)
round(main, 16)
outline(main, COLORS.stroke, 1.2)

local uiScale = make("UIScale", {Scale = 1}, main)
local function updateScale()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize
    uiScale.Scale = math.clamp(math.min(vp.X / 540, vp.Y / 620), 0.72, 1)
end
updateScale()
task.spawn(function()
    local cam = workspace:FindFirstChildOfClass("Camera") or workspace:WaitForChild("Camera", 10)
    if cam then
        updateScale()
        track(cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale))
    end
end)

local titleBar = make("Frame", {
    Name = "TitleBar",
    Size = UDim2.new(1, 0, 0, 58),
    BackgroundColor3 = COLORS.panel,
    BorderSizePixel = 0,
}, main)

make("TextLabel", {
    Position = UDim2.new(0, 18, 0, 8),
    Size = UDim2.new(1, -150, 0, 24),
    BackgroundTransparency = 1,
    Text = "gingerSkate REPLAYER",
    TextColor3 = COLORS.text,
    TextSize = 18,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

make("TextLabel", {
    Position = UDim2.new(0, 18, 0, 31),
    Size = UDim2.new(1, -150, 0, 16),
    BackgroundTransparency = 1,
    Text = "PATH REPLAY  •  AUTO-JUMP  •  LOOP",
    TextColor3 = COLORS.muted,
    TextSize = 9,
    Font = Enum.Font.GothamMedium,
    TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

local function createButton(parent_, text, size, position, color, fontSize)
    local b = make("TextButton", {
        Size = size,
        Position = position,
        BackgroundColor3 = color or COLORS.panel2,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = text,
        TextColor3 = COLORS.text,
        TextSize = fontSize or 11,
        Font = Enum.Font.GothamBold,
    }, parent_)
    round(b, 8)
    local base = color or COLORS.panel2
    b:SetAttribute("BaseColor", base)
    track(b.MouseEnter:Connect(function()
        local cur = b:GetAttribute("BaseColor") or base
        TweenService:Create(b, TweenInfo.new(0.12), {
            BackgroundColor3 = cur:Lerp(Color3.new(1, 1, 1), 0.08)
        }):Play()
    end))
    track(b.MouseLeave:Connect(function()
        local cur = b:GetAttribute("BaseColor") or base
        TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = cur }):Play()
    end))
    return b
end

local minimizeButton = createButton(titleBar, "MIN", UDim2.new(0, 48, 0, 30),
    UDim2.new(1, -106, 0, 14), COLORS.panel2)
local closeButton = createButton(titleBar, "×", UDim2.new(0, 40, 0, 30),
    UDim2.new(1, -52, 0, 14), COLORS.red, 20)

local content = make("Frame", {
    Name = "Content",
    Position = UDim2.new(0, 14, 0, 70),
    Size = UDim2.new(1, -28, 1, -84),
    BackgroundTransparency = 1,
}, main)

-- Status Card
local statusCard = make("Frame", {
    Size = UDim2.new(1, 0, 0, 76),
    BackgroundColor3 = COLORS.panel,
    BorderSizePixel = 0,
}, content)
round(statusCard, 12)
outline(statusCard, COLORS.stroke, 1)

local statusDot = make("Frame", {
    Position = UDim2.new(0, 16, 0, 20),
    Size = UDim2.new(0, 10, 0, 10),
    BackgroundColor3 = COLORS.amber,
    BorderSizePixel = 0,
}, statusCard)
round(statusDot, 20)

local statusLabel = make("TextLabel", {
    Position = UDim2.new(0, 36, 0, 12),
    Size = UDim2.new(1, -52, 0, 24),
    BackgroundTransparency = 1,
    Text = "IDLE",
    TextColor3 = COLORS.text,
    TextSize = 13,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, statusCard)

local statusDescription = make("TextLabel", {
    Position = UDim2.new(0, 36, 0, 37),
    Size = UDim2.new(1, -52, 0, 22),
    BackgroundTransparency = 1,
    Text = "Ready. Load path to begin.",
    TextColor3 = COLORS.muted,
    TextSize = 10,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextWrapped = true,
}, statusCard)

-- Stats Grid
make("TextLabel", {
    Position = UDim2.new(0, 2, 0, 88),
    Size = UDim2.new(1, -4, 0, 20),
    BackgroundTransparency = 1,
    Text = "STATS",
    TextColor3 = COLORS.muted,
    TextSize = 10,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, content)

local statsGrid = make("Frame", {
    Position = UDim2.new(0, 0, 0, 112),
    Size = UDim2.new(1, 0, 0, 116),
    BackgroundTransparency = 1,
}, content)
make("UIGridLayout", {
    CellSize = UDim2.new(0.5, -6, 0, 52),
    CellPadding = UDim2.new(0, 12, 0, 10),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, statsGrid)

local function createStatCard(label, value, order)
    local card = make("Frame", {
        BackgroundColor3 = COLORS.panel,
        BorderSizePixel = 0,
        LayoutOrder = order,
    }, statsGrid)
    round(card, 10)
    outline(card, COLORS.stroke, 1)
    make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 7),
        Size = UDim2.new(1, -24, 0, 14),
        BackgroundTransparency = 1,
        Text = label,
        TextColor3 = COLORS.muted,
        TextSize = 9,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)
    local valueLabel = make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 22),
        Size = UDim2.new(1, -24, 0, 22),
        BackgroundTransparency = 1,
        Text = value,
        TextColor3 = COLORS.text,
        TextSize = 15,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, card)
    return valueLabel
end

local statState   = createStatCard("STATE",   "IDLE", 1)
local statWaypoint= createStatCard("WAYPOINT","0/0",  2)
local statLoops   = createStatCard("LOOPS",   "0",    3)
local statSpeed   = createStatCard("SPEED",   "25",   4)

-- Controls
make("TextLabel", {
    Position = UDim2.new(0, 2, 0, 240),
    Size = UDim2.new(1, -4, 0, 20),
    BackgroundTransparency = 1,
    Text = "CONTROLS",
    TextColor3 = COLORS.muted,
    TextSize = 10,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, content)

local startStopButton = createButton(content, "START REPLAY",
    UDim2.new(1, 0, 0, 42), UDim2.new(0, 0, 0, 266), COLORS.green, 13)

local snapToggle = make("TextButton", {
    Position = UDim2.new(0, 0, 0, 316),
    Size = UDim2.new(1, 0, 0, 34),
    BackgroundColor3 = COLORS.panel2,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Text = "SNAP TO START: ON",
    TextColor3 = COLORS.text,
    TextSize = 11,
    Font = Enum.Font.GothamBold,
}, content)
round(snapToggle, 8)
snapToggle:SetAttribute("BaseColor", COLORS.panel2)
track(snapToggle.MouseButton1Click:Connect(function()
    env.GS_SnapStart = not env.GS_SnapStart
    snapToggle.Text = env.GS_SnapStart and "SNAP TO START: ON" or "SNAP TO START: OFF"
    local c = env.GS_SnapStart and COLORS.accent or COLORS.panel2
    snapToggle.BackgroundColor3 = c
    snapToggle:SetAttribute("BaseColor", c)
end))
env.GS_SnapStart = true -- Default on

-- Speed Slider
local speedLabel = make("TextLabel", {
    Position = UDim2.new(0, 0, 0, 358),
    Size = UDim2.new(1, 0, 0, 20),
    BackgroundTransparency = 1,
    Text = "REPLAY SPEED: 25",
    TextColor3 = COLORS.muted,
    TextSize = 10,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Center,
}, content)

local speedSlider = make("Frame", {
    Position = UDim2.new(0, 20, 0, 382),
    Size = UDim2.new(1, -40, 0, 6),
    BackgroundColor3 = COLORS.panel2,
    BorderSizePixel = 0,
}, content)
round(speedSlider, 3)

local speedThumb = make("Frame", {
    Position = UDim2.new(0.5, 0, 0, -4),
    Size = UDim2.new(0, 12, 0, 12),
    BackgroundColor3 = COLORS.accent,
    BorderSizePixel = 0,
}, speedSlider)
round(speedThumb, 6)

local minSpeed, maxSpeed = 10, 50
local currentSpeed = 25

local function updateSpeed(val)
    currentSpeed = math.clamp(val, minSpeed, maxSpeed)
    local pct = (currentSpeed - minSpeed) / (maxSpeed - minSpeed)
    speedThumb.Position = UDim2.new(pct, -6, 0, -4)
    speedLabel.Text = "REPLAY SPEED: " .. math.floor(currentSpeed)
    statSpeed.Text = tostring(math.floor(currentSpeed))
end

track(speedSlider.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        local function onUpdate(moveInput)
            if moveInput.UserInputType == Enum.UserInputType.MouseMovement or moveInput.UserInputType == Enum.UserInputType.Touch then
                local relX = (moveInput.Position.X - speedSlider.AbsolutePosition.X) / speedSlider.AbsoluteSize.X
                updateSpeed(minSpeed + relX * (maxSpeed - minSpeed))
            end
        end
        onUpdate(input)
        local conn
        conn = UserInputService.InputChanged:Connect(function(moveInput)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                 -- Check if still holding? Simplified for this context
            end
             -- Actually, we need to check if the original input is still active. 
             -- For simplicity in Roblox Lua, we often just track InputChanged until InputEnded
        end)
        -- Better approach for slider:
        local dragging = true
        local loopConn
        loopConn = RunService.RenderStepped:Connect(function()
            if not dragging then loopConn:Disconnect() return end
            -- This is tricky without proper mouse tracking state. 
            -- Let's use a simpler Click-Drag logic
        end)
        loopConn:Disconnect()
        
        -- Simple Click Logic for now to avoid complexity bugs
        local relX = (input.Position.X - speedSlider.AbsolutePosition.X) / speedSlider.AbsoluteSize.X
        updateSpeed(minSpeed + relX * (maxSpeed - minSpeed))
        
        local dragConn
        dragConn = UserInputService.InputChanged:Connect(function(move)
             if move.UserInputType == Enum.UserInputType.MouseMovement or move.UserInputType == Enum.UserInputType.Touch then
                 local rX = (move.Position.X - speedSlider.AbsolutePosition.X) / speedSlider.AbsoluteSize.X
                 updateSpeed(minSpeed + rX * (maxSpeed - minSpeed))
             end
        end)
        local endConn
        endConn = UserInputService.InputEnded:Connect(function(endInput)
            if endInput.UserInputType == Enum.UserInputType.MouseButton1 or endInput.UserInputType == Enum.UserInputType.Touch then
                dragConn:Disconnect()
                endConn:Disconnect()
            end
        end)
    end
end))


-- Log Panel
local logPanel = make("Frame", {
    Position = UDim2.new(0, 0, 0, 400),
    Size = UDim2.new(1, 0, 1, -400),
    BackgroundColor3 = COLORS.panel,
    BorderSizePixel = 0,
    ClipsDescendants = true,
}, content)
round(logPanel, 10)
outline(logPanel, COLORS.stroke, 1)

make("TextLabel", {
    Position = UDim2.new(0, 12, 0, 8),
    Size = UDim2.new(1, -24, 0, 16),
    BackgroundTransparency = 1,
    Text = "ACTIVITY LOG",
    TextColor3 = COLORS.muted,
    TextSize = 9,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, logPanel)

local logText = make("TextLabel", {
    Name = "Log",
    Position = UDim2.new(0, 12, 0, 28),
    Size = UDim2.new(1, -24, 1, -38),
    BackgroundTransparency = 1,
    Text = "",
    TextColor3 = COLORS.text,
    TextSize = 10,
    Font = Enum.Font.Code,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextWrapped = false,
    TextTruncate = Enum.TextTruncate.AtEnd,
}, logPanel)

local logEntries = {}
local MAX_LOG = 8
local function appendLog(msg)
    table.insert(logEntries, 1, string.format("[%s] %s", os.date("%H:%M:%S"), msg))
    while #logEntries > MAX_LOG do table.remove(logEntries) end
    logText.Text = table.concat(logEntries, "\n")
end

local function setStatus(label, desc, dotColor)
    statusLabel.Text = label
    statusDescription.Text = desc
    statusDot.BackgroundColor3 = dotColor
    statState.Text = label
end

local function setStartButton(running)
    startStopButton.Text = running and "STOP REPLAY" or "START REPLAY"
    local c = running and COLORS.red or COLORS.green
    startStopButton.BackgroundColor3 = c
    startStopButton:SetAttribute("BaseColor", c)
end

-- Dragging Logic
do
    local dragging, dragStart, startPos = false, nil, nil
    track(titleBar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
        end
    end))
    track(UserInputService.InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local d = input.Position - dragStart
            main.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y
            )
        end
    end))
    track(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

local minimized = false
track(minimizeButton.MouseButton1Click:Connect(function()
    minimized = not minimized
    content.Visible = not minimized
    main.Size = minimized and UDim2.new(0, 320, 0, 58) or UDim2.new(0, 320, 0, 480)
    minimizeButton.Text = minimized and "MAX" or "MIN"
end))

track(closeButton.MouseButton1Click:Connect(function()
    disconnectAll()
    if gui and gui.Parent then gui:Destroy() end
end))

-- ============================================================
-- REPLAY DATA & LOGIC
-- ============================================================
local pathData = {
  closed = true,
  path = {
    {-288.6,28.1,-1626.4},
    {-288.6,28.1,-1626.4,"J"},
    {-268.0,28.1,-1648.6},
    {-255.6,28.1,-1653.2},
    {-238.3,28.1,-1651.6},
    {-232.5,28.1,-1658.3},
    {-226.8,28.1,-1657.8},
    {-222.3,28.1,-1658.7},
    {-214.8,28.1,-1667.6},
    {-206.1,28.1,-1671.2},
    {-191.2,28.1,-1669.3},
    {-182.5,28.1,-1664.3},
    {-176.8,28.1,-1654.6},
    {-174.5,28.1,-1646.6},
    {-173.9,28.1,-1637.8},
    {-174.1,28.1,-1630.1},
    {-175.2,28.1,-1622.8},
    {-176.3,28.1,-1614.6},
    {-175.2,28.1,-1613.4},
    {-174.8,28.1,-1613.0},
    {-184.3,28.1,-1615.4},
    {-197.9,28.1,-1626.8},
    {-206.3,28.1,-1632.7},
    {-214.4,28.1,-1635.8},
    {-219.3,28.1,-1637.1},
    {-203.5,28.1,-1630.1},
    {-178.8,28.1,-1606.6},
    {-166.2,28.1,-1601.0},
    {-158.0,28.1,-1595.2},
    {-154.0,28.1,-1585.9},
    {-150.9,28.1,-1571.2},
    {-146.7,28.1,-1560.5},
    {-143.1,28.1,-1552.8},
    {-136.6,28.1,-1550.3},
    {-129.6,28.1,-1544.1},
    {-123.9,31.1,-1528.0},
    {-121.6,35.3,-1521.9},
    {-120.2,41.9,-1519.1},
    {-116.5,47.8,-1513.0},
    {-113.4,44.4,-1507.9},
    {-108.7,27.9,-1500.4},
    {-106.9,28.1,-1486.9},
    {-109.2,28.1,-1479.0},
    {-107.0,28.1,-1475.0},
    {-103.4,28.1,-1460.4},
    {-104.6,39.4,-1452.9},
    {-105.5,40.1,-1449.4},
    {-106.9,26.2,-1441.8},
    {-106.9,28.1,-1440.0},
    {-106.4,28.1,-1426.5},
    {-108.2,28.1,-1414.9},
    {-112.3,28.1,-1403.7},
    {-118.8,28.1,-1393.5},
    {-123.2,28.1,-1387.0},
    {-134.3,28.1,-1375.7},
    {-142.0,28.1,-1367.8},
    {-144.9,28.1,-1360.6},
    {-145.2,28.1,-1353.5},
    {-143.9,28.1,-1346.5},
    {-145.1,28.1,-1335.3},
    {-155.3,28.1,-1329.3},
    {-165.7,28.1,-1330.0},
    {-205.5,28.1,-1334.0},
    {-218.5,28.1,-1328.2},
    {-226.9,28.1,-1321.7},
    {-233.6,28.1,-1320.3},
    {-248.5,28.1,-1324.0},
    {-260.7,28.1,-1323.5},
    {-271.5,28.1,-1322.4},
    {-281.0,28.1,-1326.1},
    {-287.2,28.1,-1333.1},
    {-294.3,28.1,-1341.4},
    {-311.8,38.8,-1351.3},
    {-318.3,42.1,-1353.6},
    {-329.6,42.1,-1357.1},
    {-334.8,42.1,-1359.1},
    {-343.8,42.1,-1364.3},
    {-355.2,42.1,-1369.7},
    {-369.3,42.1,-1374.7},
    {-377.7,42.1,-1375.7},
    {-384.8,42.1,-1376.0},
    {-394.0,42.1,-1376.3},
    {-406.3,42.1,-1376.7},
    {-410.8,42.1,-1376.9},
    {-423.0,42.1,-1379.3},
    {-430.5,42.1,-1386.8},
    {-432.1,42.1,-1404.6},
    {-432.3,42.1,-1411.8},
    {-432.5,46.1,-1415.2},
    {-433.5,46.8,-1424.6},
    {-435.3,27.6,-1435.9},
    {-436.0,28.1,-1456.5},
    {-432.9,28.1,-1468.8},
    {-429.5,28.1,-1484.3},
    {-430.0,28.1,-1495.1},
    {-437.9,28.1,-1509.9},
    {-445.1,28.1,-1518.9},
    {-450.0,28.1,-1529.0},
    {-446.5,28.1,-1541.2},
    {-427.7,28.1,-1552.9},
    {-417.9,28.1,-1557.3},
    {-410.1,28.1,-1556.8},
    {-404.3,28.1,-1552.0},
    {-401.1,28.1,-1544.7},
    {-398.1,28.1,-1528.1},
    {-396.2,28.1,-1517.4},
    {-395.4,28.1,-1513.1},
    {-393.7,28.1,-1504.9},
    {-392.1,28.1,-1497.0},
    {-390.6,28.1,-1489.5},
    {-388.4,28.1,-1468.6},
    {-389.3,28.1,-1459.8},
    {-392.3,28.1,-1449.3},
    {-394.4,28.1,-1436.7},
    {-393.8,28.1,-1423.9},
    {-387.4,28.1,-1408.4},
    {-385.9,28.1,-1401.4},
    {-388.2,28.1,-1393.7},
    {-394.8,28.1,-1384.3},
    {-397.5,28.1,-1372.0},
    {-394.1,28.1,-1353.6},
    {-390.4,28.1,-1341.7},
    {-386.3,28.1,-1335.5},
    {-382.7,36.3,-1331.9},
    {-378.1,40.3,-1328.7},
    {-370.7,37.0,-1327.7},
    {-365.9,27.6,-1330.8},
    {-362.7,28.1,-1335.2},
    {-360.5,28.1,-1338.4},
    {-356.4,28.1,-1334.3},
    {-355.7,38.8,-1332.3},
    {-355.8,34.1,-1328.6},
    {-355.7,35.0,-1325.7},
    {-342.4,36.4,-1318.2},
    {-328.5,36.4,-1308.0},
    {-316.1,36.4,-1300.7},
    {-301.2,36.4,-1297.6},
    {-290.0,36.4,-1295.5},
    {-286.5,40.6,-1294.4},
    {-277.7,41.2,-1292.7},
    {-269.6,29.0,-1291.6},
    {-265.3,28.1,-1291.0},
    {-259.5,28.1,-1290.2},
    {-235.2,28.1,-1284.9},
    {-218.7,28.1,-1291.9},
    {-209.7,28.2,-1298.2},
    {-199.0,35.5,-1302.7},
    {-194.1,38.9,-1304.5},
    {-190.2,41.6,-1307.2},
    {-186.0,56.2,-1310.8},
    {-181.8,57.6,-1314.0},
    {-172.8,27.1,-1319.8},
    {-163.9,28.1,-1324.3},
    {-152.7,28.1,-1336.1},
    {-147.9,28.1,-1348.8},
    {-148.8,28.1,-1354.8},
    {-155.0,28.1,-1357.8},
    {-168.1,35.7,-1353.8},
    {-177.1,41.3,-1351.0},
    {-183.7,54.2,-1350.7},
    {-185.9,57.3,-1355.9},
    {-182.8,52.3,-1361.2},
    {-175.1,26.4,-1367.6},
    {-169.6,28.1,-1370.7},
    {-161.9,38.1,-1374.6},
    {-156.6,40.3,-1377.3},
    {-146.6,27.2,-1382.6},
    {-140.7,28.1,-1386.8},
    {-139.3,28.1,-1392.1},
    {-143.4,28.1,-1403.1},
    {-141.9,28.1,-1416.5},
    {-135.5,33.7,-1428.7},
    {-132.9,33.7,-1438.5},
    {-132.2,31.0,-1442.5},
    {-129.0,28.3,-1443.3},
    {-129.8,32.5,-1438.0},
    {-130.3,33.7,-1435.2},
    {-125.0,28.1,-1445.3},
    {-119.2,28.1,-1466.2},
    {-118.8,28.1,-1478.3},
    {-120.7,28.1,-1489.2},
    {-127.8,28.1,-1502.9},
    {-133.9,28.1,-1521.5},
    {-138.1,28.1,-1532.7},
    {-143.5,28.1,-1553.0},
    {-143.9,34.7,-1553.8},
    {-149.7,48.7,-1550.7},
    {-152.9,34.4,-1548.9},
    {-155.3,35.1,-1550.8},
    {-156.5,31.5,-1556.2},
    {-157.2,28.1,-1561.6},
    {-161.4,28.1,-1572.8},
    {-166.5,28.1,-1582.1},
    {-173.4,28.1,-1596.2},
    {-174.6,28.1,-1603.5},
    {-177.9,28.1,-1619.1},
    {-181.0,28.1,-1620.4},
    {-204.9,28.1,-1619.7},
    {-211.1,38.4,-1616.5},
    {-217.1,39.9,-1615.0},
    {-225.2,27.6,-1618.0},
    {-233.0,28.1,-1624.3},
    {-243.0,28.1,-1626.1},
    {-272.7,28.1,-1616.9},
    {-289.4,28.1,-1603.7},
    {-318.7,27.7,-1598.9,"L"},
    {-326.6,25.5,-1598.9,"J"},
    {-328.4,28.1,-1598.9},
    {-350.1,28.1,-1598.2},
    {-353.8,28.1,-1592.3},
    {-353.7,28.1,-1589.2},
    {-347.9,40.4,-1581.3},
    {-348.2,36.8,-1575.7},
    {-351.9,25.4,-1571.1},
    {-353.4,28.3,-1570.1},
    {-359.4,28.1,-1569.2},
    {-365.8,28.1,-1573.1},
    {-370.2,28.1,-1590.6},
    {-374.9,28.1,-1595.8},
    {-378.8,28.1,-1597.3},
    {-390.4,28.1,-1600.9},
    {-397.3,28.1,-1605.2},
    {-400.3,28.1,-1610.9},
    {-397.8,28.1,-1621.4},
    {-393.5,28.1,-1631.7},
    {-388.4,28.1,-1636.9},
    {-378.3,28.1,-1640.4},
    {-366.9,28.1,-1635.8},
    {-358.6,31.3,-1629.3},
    {-349.3,34.1,-1617.6},
    {-345.8,30.9,-1608.2},
    {-345.7,28.1,-1601.8},
    {-352.1,28.1,-1585.8},
    {-366.2,28.1,-1572.1},
    {-389.4,28.1,-1563.3},
    {-391.4,28.1,-1559.8},
    {-391.2,28.1,-1553.6},
    {-386.0,28.1,-1546.9},
    {-368.3,28.1,-1538.3},
    {-360.4,28.1,-1538.8},
    {-350.9,28.1,-1545.1},
    {-347.1,28.1,-1554.8},
    {-347.8,28.1,-1562.5},
    {-350.6,28.1,-1569.4},
    {-365.3,28.1,-1585.4},
    {-357.9,28.1,-1582.1},
    {-328.9,28.1,-1601.2},
    {-293.4,28.1,-1613.5},
    {-297.1,28.1,-1621.5},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-292.7,28.1,-1626.4},
    {-284.2,28.1,-1631.3},
  }
}

local running = false
local bv, bg
local loops = 0
local currentIndex = 1
local totalPoints = #pathData.path

local function getHRP()
    local c = LP.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid()
    local c = LP.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function jump()
    local hum = getHumanoid()
    if hum then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end

local function stopReplayInternal()
    running = false
    if bv then bv:Destroy(); bv = nil end
    if bg then bg:Destroy(); bg = nil end
    setStartButton(false)
    setStatus("IDLE", "Stopped.", COLORS.amber)
    appendLog("Replay stopped.")
end

local function startReplayInternal()
    local hrp = getHRP()
    if not hrp then
        warn("[Replayer] No character found!")
        return
    end

    -- Clean up existing
    if bv then bv:Destroy(); bv = nil end
    if bg then bg:Destroy(); bg = nil end

    -- Create controllers
    bv = Instance.new("BodyVelocity")
    bv.MaxForce = Vector3.new(400000, 400000, 400000)
    bv.P = 15000
    bv.Parent = hrp

    bg = Instance.new("BodyGyro")
    bg.MaxTorque = Vector3.new(400000, 400000, 400000)
    bg.P = 15000
    bg.D = 1000
    bg.Parent = hrp

    -- Snap to start if enabled
    if env.GS_SnapStart then
        local firstPoint = pathData.path[1]
        hrp.CFrame = CFrame.new(firstPoint[1], firstPoint[2], firstPoint[3])
        task.wait(0.1)
    end

    running = true
    currentIndex = 1
    loops = 0
    setStartButton(true)
    setStatus("RUNNING", "Replaying path...", COLORS.green)
    appendLog("Replay started.")

    task.spawn(function()
        while running and currentIndex <= totalPoints do
            local hrpCurrent = getHRP()
            if not hrpCurrent then
                stopReplayInternal()
                break
            end

            local point = pathData.path[currentIndex]
            local targetPos = Vector3.new(point[1], point[2], point[3])
            local flags = point[4] or ""

            -- Jump logic
            if flags:find("J") or flags:find("U") then
                jump()
            end

            -- Move logic
            local direction = (targetPos - hrpCurrent.Position).Unit
            bv.Velocity = direction * currentSpeed

            -- Look ahead
            if currentIndex < totalPoints then
                local nextPoint = pathData.path[currentIndex + 1]
                local nextPos = Vector3.new(nextPoint[1], nextPoint[2], nextPoint[3])
                bg.CFrame = CFrame.lookAt(hrpCurrent.Position, nextPos)
            else
                bg.CFrame = CFrame.lookAt(hrpCurrent.Position, targetPos)
            end

            -- Wait for arrival or timeout
            local maxWait = 1.5
            local startTime = os.clock()
            while running and (hrpCurrent.Position - targetPos).Magnitude > 3.0 do
                if os.clock() - startTime > maxWait then
                    break
                end
                task.wait(0.03)
                hrpCurrent = getHRP()
                if not hrpCurrent then break end
            end

            -- Update Stats
            statWaypoint.Text = currentIndex .. "/" .. totalPoints
            
            currentIndex = currentIndex + 1
            
            -- Loop handling
            if currentIndex > totalPoints then
                if pathData.closed then
                    currentIndex = 1
                    loops = loops + 1
                    statLoops.Text = tostring(loops)
                    appendLog("Loop completed #" .. loops)
                else
                    break
                end
            end
        end
        
        stopReplayInternal()
        if pathData.closed then
             appendLog("Replay finished (Looping mode).")
        else
             appendLog("Replay finished (End of path).")
        end
    end)
end

-- Button Connections
track(startStopButton.MouseButton1Click:Connect(function()
    if running then
        stopReplayInternal()
    else
        startReplayInternal()
    end
end))

-- Init
setStatus("IDLE", "Ready. Press START to begin.", COLORS.amber)
appendLog("Replayer UI loaded.")

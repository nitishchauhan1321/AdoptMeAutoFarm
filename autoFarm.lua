-- ============================================================
-- gingerSkate v32  (hunt mode: scan, plan route, collect)
-- Fixes: profile() multi-return, PathStatus handling, respawn handling,
-- unique target IDs, tag/name reconcile, stuck "Claimed" targets, stale
-- cooldown timestamps, probe thrash, invisibility toggle, walkspeed restore.
-- ============================================================

local Players            = game:GetService("Players")
local UserInputService   = game:GetService("UserInputService")
local TweenService       = game:GetService("TweenService")
local CollectionService  = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local RunService         = game:GetService("RunService")

local LP = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
if env.GB17_Run == nil then env.GB17_Run = false end

-- ============================================================
-- Profiling helper (FIX: returns ALL results of fn, not just the first)
-- ============================================================
local PROFILE = {}
local function profile(name, fn)
    local t0 = os.clock()
    local res = table.pack(pcall(fn))
    local dt = os.clock() - t0
    local p = PROFILE[name] or { calls = 0, total = 0, max = 0 }
    p.calls = p.calls + 1
    p.total = p.total + dt
    if dt > p.max then p.max = dt end
    PROFILE[name] = p
    if not res[1] then
        warn("[gingerSkate] profile error in", name, res[2])
        return nil
    end
    return table.unpack(res, 2, res.n)
end
local function profileReport()
    local lines = {}
    for name, p in pairs(PROFILE) do
        lines[#lines + 1] = string.format("%s: %.4fs avg, %.4fs max, %d calls",
            name, p.total / p.calls, p.max, p.calls)
    end
    table.sort(lines)
    return table.concat(lines, "\n")
end
env.gingerSkateProfile = profileReport

-- ============================================================
-- GUI parent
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
if not parent then warn("[gingerSkate] No GUI parent") return end

pcall(function()
    for _, n in ipairs({"GB_TurboSkater","GB_Skater","GB_WaveSkater","GB_WaveSkaterV6","GB_SkaterV7","GB_SkaterV8","GB_SkaterV9","GB_SkaterV10","GB_SkaterV11","GB_SkaterV12","GB_SkaterV13","GB_SkaterV14","GB_SkaterV15","GB_SkaterV16","GB_SkaterV17","gingerSkate","gingerSkateUI"}) do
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

-- ============================================================
-- UI palette + helpers
-- ============================================================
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
    Name = "gingerSkate",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, parent)

local main = make("Frame", {
    Name = "Main",
    Position = UDim2.new(0, 24, 0, 60),
    Size = UDim2.new(0, 470, 0, 560),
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
    Text = "gingerSkate",
    TextColor3 = COLORS.text,
    TextSize = 18,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
}, titleBar)

make("TextLabel", {
    Position = UDim2.new(0, 18, 0, 31),
    Size = UDim2.new(1, -150, 0, 16),
    BackgroundTransparency = 1,
    Text = "OPTIMIZED COLLECTOR  •  PATHFINDING  •  NO TELEPORT",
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
    Text = "Ready. Press START to begin.",
    TextColor3 = COLORS.muted,
    TextSize = 10,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextWrapped = true,
}, statusCard)

make("TextLabel", {
    Position = UDim2.new(0, 2, 0, 88),
    Size = UDim2.new(1, -4, 0, 20),
    BackgroundTransparency = 1,
    Text = "OVERVIEW",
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
local statMarkers = createStatCard("MARKERS", "0",    2)
local statWave    = createStatCard("WAVE",    "0",    3)
local statPicks   = createStatCard("PICKUPS", "0",    4)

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

-- FIX: start button narrowed to make room for an invisibility toggle
local startStopButton = createButton(content, "START FARMING",
    UDim2.new(0.62, -6, 0, 42), UDim2.new(0, 0, 0, 266), COLORS.green, 13)
local invisButton = createButton(content, "INVIS: ON",
    UDim2.new(0.38, 0, 0, 42), UDim2.new(0.62, 0, 0, 266), COLORS.panel2, 12)

local logPanel = make("Frame", {
    Position = UDim2.new(0, 0, 0, 322),
    Size = UDim2.new(1, 0, 1, -322),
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

-- FIX: one line per entry (truncated) so 8 entries can't overflow the panel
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
    startStopButton.Text = running and "STOP FARMING" or "START FARMING"
    local c = running and COLORS.red or COLORS.green
    startStopButton.BackgroundColor3 = c
    startStopButton:SetAttribute("BaseColor", c)
end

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
    main.Size = minimized and UDim2.new(0, 470, 0, 58) or UDim2.new(0, 470, 0, 560)
    minimizeButton.Text = minimized and "MAX" or "MIN"
end))

-- ============================================================
-- Diagnostics
-- ============================================================
local DIAG = {
    lastError = "", pathStatus = "", markersFound = 0,
    pickupsVerified = 0, pickupsFailed = 0, obstaclesHit = 0, pathRecomputes = 0,
}

-- ============================================================
-- Core helpers
-- ============================================================
local function getChar() return LP.Character end
local function getHRP()
    local c = getChar()
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
    local c = getChar()
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function getPos(m)
    if not m or not m.Parent then return nil end
    local ok, pos = pcall(function()
        if m:IsA("BasePart") then return m.Position end
        if m:IsA("Model") then
            if m.PrimaryPart then return m.PrimaryPart.Position end
            local p = m:FindFirstChildWhichIsA("BasePart", true)
            if p then return p.Position end
            local ok2, cf = pcall(function() return m:GetPivot() end)
            if ok2 and cf then return cf.Position end
        end
        if m:IsA("Attachment") then return m.WorldPosition end
        if (m:IsA("ProximityPrompt") or m:IsA("ClickDetector")) and m.Parent and m.Parent:IsA("BasePart") then
            return m.Parent.Position
        end
    end)
    if ok and typeof(pos) == "Vector3" then return pos end
    return nil
end

-- FIX: IDs are unique per instance (not GetFullName), so same-named markers
-- don't collapse, unregister always finds its entry, and a respawned marker
-- (new instance) gets a fresh state instead of inheriting "Collected".
local idOf = setmetatable({}, { __mode = "k" })
local nextId = 0
local function markerId(m)
    local id = idOf[m]
    if not id then
        nextId = nextId + 1
        id = "t" .. nextId
        idOf[m] = id
    end
    return id
end

-- usesVisibility[m] == false  -> marker was already invisible when found, so "gone" can only
-- mean removed from the game (prevents counting an invisible hitbox as collected without a pickup)
local usesVisibility = setmetatable({}, { __mode = "k" })

local function visuallyGone(m)
    local ok, alive = pcall(function()
        if not m:IsDescendantOf(game) then return false end
        if m:IsA("BasePart") and m.Transparency > 0.9 then return false end
        if m:IsA("Model") then
            local anyVisible = false
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("BasePart") and d.Transparency < 0.9 then
                    anyVisible = true
                    break
                end
            end
            if not anyVisible then return false end
        end
        return true
    end)
    return not (ok and alive)
end

local function markerGone(m)
    if not m then return true end
    if not m.Parent then return true end
    if usesVisibility[m] == false then
        return not m:IsDescendantOf(game)
    end
    return visuallyGone(m)
end

-- ============================================================
-- Target registry
-- ============================================================
local MARKER_TAG = "Gingerbread"
local TARGET_RECONCILE_INTERVAL = tonumber(env.GB17_ScanInterval) or 8
local TARGET_RECONCILE_INTERVAL_EMPTY = 3
local RESPAWN_RECHECK = 5

-- Tunables (override before running, e.g. getgenv().GB17_Speed = 60)
local RETRY_COOLDOWN  = 1.0
local MAX_TRIES       = 3
local FAILED_COOLDOWN = 6.0
local PICKUP_RANGE    = tonumber(env.GB17_PickupRange) or 14   -- fire pickup from this far away
local PATROL_WHEN_EMPTY = env.GB17_Patrol == true              -- OFF by default: no roaming, only go to found gingerbread
local DEBUG = env.GB17_Debug == true                       -- print every found / rejected candidate
local LAKE_MIN = env.GB17_LakeMin                              -- optional Vector3 corner
local LAKE_MAX = env.GB17_LakeMax                              -- optional Vector3 corner

local targetRegistry = {}   -- id -> instance
local targetState = {}      -- id -> state table
local lastReconcile = 0
local lastChar = LP.Character
local reconciling = false
local lastLoggedFound = -1

local NAME_KEYS = { "ginger", "bread", "cookie", "marker" }
local BLACKLIST = { "house","shop","stand","building","decor","tree","sign","fence","lamp","sleigh","workshop","npc","penguin" }

local function nameMatches(n)
    n = n:lower()
    for _, k in ipairs(NAME_KEYS) do
        if n:find(k, 1, true) then return true end
    end
    return false
end

-- FIX: word-start match so "design" doesn't hit "sign", "street" doesn't hit "tree"
local function blacklisted(m)
    local text = m.Name:lower()
    if m.Parent then text = text .. " " .. m.Parent.Name:lower() end
    for _, bad in ipairs(BLACKLIST) do
        if text:find("%f[%a]" .. bad) then return true end
    end
    return false
end

local function isMarkerObj(m, tagged)
    if not m or not m.Parent then return false, "no parent" end
    if m:IsA("Folder") then return false, "folder" end
    if not tagged and not (m:IsA("BasePart") or m:IsA("Model")) then return false, "not part/model" end
    local char = getChar()
    if char and (m == char or m:IsDescendantOf(char)) then return false, "own character" end
    if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then return false, "has Humanoid" end
    local owner = m:FindFirstAncestorOfClass("Model")
    if owner and owner:FindFirstChildOfClass("Humanoid") then return false, "inside character" end
    local pos = getPos(m)
    if not pos then return false, "no position" end
    if pos.Y < -90 then return false, "below map" end
    if not tagged and blacklisted(m) then return false, "blacklisted name" end
    return true
end

-- FIX: only the top-most matching object counts; its child parts/prompts don't
local function underMatchingModel(m)
    local p = m.Parent
    while p and p ~= workspace do
        if p:IsA("Model") and (nameMatches(p.Name) or CollectionService:HasTag(p, MARKER_TAG)) then
            return true
        end
        p = p.Parent
    end
    return false
end

local function isNameCandidate(m)
    local p = m.Parent
    if not (nameMatches(m.Name) or (p and p:IsA("Folder") and nameMatches(p.Name))) then
        return false
    end
    return not underMatchingModel(m)
end

local function dropTarget(id, m)
    local s = targetState[id]
    if s and (s.status ~= "Collected" or not (m and m.Parent)) then
        targetState[id] = nil
    end
    targetRegistry[id] = nil
end

local bMin, bMax = nil, nil
local routeDirty = true
local function expandBounds(p)
    if not bMin then
        bMin, bMax = p, p
    else
        bMin = Vector3.new(math.min(bMin.X, p.X), math.min(bMin.Y, p.Y), math.min(bMin.Z, p.Z))
        bMax = Vector3.new(math.max(bMax.X, p.X), math.max(bMax.Y, p.Y), math.max(bMax.Z, p.Z))
    end
end

local function registerTarget(m, tagged)
    if not isMarkerObj(m, tagged) then return end
    local id = markerId(m)
    local s = targetState[id]
    if s and s.status == "Collected" then
        -- same instance reappearing after being collected (respawn by toggling visibility)
        if os.clock() - (s.collectedAt or 0) > RESPAWN_RECHECK and not markerGone(m) then
            targetState[id] = nil
            s = nil
        else
            return
        end
    end
    targetRegistry[id] = m
    if usesVisibility[m] ~= true then usesVisibility[m] = not visuallyGone(m) end
    if m:IsA("BasePart") or m:FindFirstChildWhichIsA("BasePart", true) then
        local p0 = getPos(m)
        if p0 then expandBounds(p0) end
    end
    if not s then
        targetState[id] = {
            status = "Available", attempts = 0, retryAt = 0,
            collected = false, registeredAt = os.clock(),
        }
        routeDirty = true
        if DEBUG then
            print("[gingerSkate] +", m:GetFullName(), getPos(m))
        end
    end
end

local function unregisterTarget(m)
    local id = idOf[m]
    if id then dropTarget(id, m) end
end

local function onTagged(m) registerTarget(m, true) end

for _, m in ipairs(CollectionService:GetTagged(MARKER_TAG)) do onTagged(m) end
track(CollectionService:GetInstanceAddedSignal(MARKER_TAG):Connect(onTagged))
track(CollectionService:GetInstanceRemovedSignal(MARKER_TAG):Connect(unregisterTarget))

local function countRegistry()
    local n = 0
    for _ in pairs(targetRegistry) do n = n + 1 end
    return n
end

local function pruneDead()
    for id, m in pairs(targetRegistry) do
        if not m.Parent then dropTarget(id, m) end
    end
end

-- FIX: tagged markers are always "found" (no longer dropped for lacking a name match),
-- only top-most objects are registered, the scan yields so it doesn't hitch,
-- and it can't run twice at once.
local function reconcileTargetsFull()
    if reconciling then return end
    reconciling = true
    local scanStart = os.clock()
    lastReconcile = scanStart
    local ok, err = pcall(function()
        local found = {}
        for _, m in ipairs(CollectionService:GetTagged(MARKER_TAG)) do
            if isMarkerObj(m, true) then
                found[m] = true
                registerTarget(m, true)
            end
        end
        local n = 0
        for _, m in ipairs(workspace:GetDescendants()) do
            n = n + 1
            if n % 2000 == 0 then task.wait() end
            if not found[m] and m.Parent and (m:IsA("BasePart") or m:IsA("Model"))
                and isNameCandidate(m) then
                local okM, why = isMarkerObj(m, false)
                if okM then
                    found[m] = true
                    registerTarget(m, false)
                elseif DEBUG then
                    print("[gingerSkate] rejected", m:GetFullName(), why)
                end
            end
        end
        for id, m in pairs(targetRegistry) do
            if not found[m] then
                local s = targetState[id]
                -- don't drop things registered by tag events while we were scanning
                if not (s and s.registeredAt and s.registeredAt >= scanStart) then
                    dropTarget(id, m)
                end
            end
        end
    end)
    reconciling = false
    if not ok then warn("[gingerSkate] reconcile error:", err) end
    DIAG.markersFound = countRegistry()
    if DIAG.markersFound ~= lastLoggedFound then
        lastLoggedFound = DIAG.markersFound
        local names, n = {}, 0
        for _, m in pairs(targetRegistry) do
            n = n + 1
            if n <= 3 then names[#names + 1] = tostring(m.Name) end
        end
        appendLog(string.format("Scan: %d gingerbread known (%s%s)",
            DIAG.markersFound, table.concat(names, ", "), n > 3 and ", ..." or ""))
    end
end

-- ============================================================
-- Target lifecycle
-- ============================================================
-- Coverage grid over the lake (explicit LAKE_MIN/MAX, else bounds of every marker seen, else around player)
local function coverageCells()
    local lo, hi = LAKE_MIN, LAKE_MAX
    if not (typeof(lo) == "Vector3" and typeof(hi) == "Vector3") then
        if bMin and bMax then
            lo = bMin - Vector3.new(100, 0, 100)
            hi = bMax + Vector3.new(100, 0, 100)
        else
            local hrp = getHRP()
            if not hrp then return {} end
            lo = hrp.Position - Vector3.new(300, 0, 300)
            hi = hrp.Position + Vector3.new(300, 0, 300)
        end
    end
    local minX, maxX = math.min(lo.X, hi.X), math.max(lo.X, hi.X)
    local minZ, maxZ = math.min(lo.Z, hi.Z), math.max(lo.Z, hi.Z)
    local y = (lo.Y + hi.Y) / 2
    local step = 100
    local nx = math.floor((maxX - minX) / step) + 1
    local nz = math.floor((maxZ - minZ) / step) + 1
    if nx * nz > 150 then
        step = step * math.sqrt(nx * nz / 150)
        nx = math.floor((maxX - minX) / step) + 1
        nz = math.floor((maxZ - minZ) / step) + 1
    end
    local cells = {}
    for zi = 0, nz - 1 do
        for xi = 0, nx - 1 do
            local col = (zi % 2 == 0) and xi or (nx - 1 - xi)   -- snake order
            cells[#cells + 1] = Vector3.new(minX + col * step, y, minZ + zi * step)
        end
    end
    return cells
end

-- Ask the engine to stream in every part of the lake so no marker stays unloaded
local scanning = false
local function streamScan()
    if scanning then return end
    scanning = true
    pcall(function()
        if workspace.StreamingEnabled then
            for _, c in ipairs(coverageCells()) do
                if not env.GB17_Run then break end
                pcall(function() LP:RequestStreamingAroundAsync(c, 1) end)
            end
        end
        reconcileTargetsFull()
    end)
    scanning = false
end

-- Pick up markers the moment they appear instead of waiting for the next full scan
track(workspace.DescendantAdded:Connect(function(d)
    if not (d:IsA("BasePart") or d:IsA("Model")) then return end
    task.defer(function()
        if d.Parent and (d:IsA("BasePart") or d:FindFirstChildWhichIsA("BasePart", true))
            and isNameCandidate(d) and isMarkerObj(d, false) then
            registerTarget(d, false)
        end
    end)
end))

local function getTargetState(id)
    local s = targetState[id]
    if not s then
        s = { status = "Available", attempts = 0, retryAt = 0,
              collected = false, registeredAt = os.clock() }
        targetState[id] = s
    end
    return s
end

local function isEligible(id, now)
    local s = targetState[id]
    if not s then return true end
    if s.status == "Available" then return true end
    if (s.status == "Cooldown" or s.status == "Failed") and now >= s.retryAt then return true end
    return false
end

local function findNearestEligible(hrpPos, now)
    pruneDead()
    local bestId, bestMarker, bestPos, bestD = nil, nil, nil, math.huge
    for id, m in pairs(targetRegistry) do
        if isEligible(id, now) then
            local p = getPos(m)
            if p then
                local d = (p - hrpPos).Magnitude
                if d < bestD then
                    bestD, bestId, bestMarker, bestPos = d, id, m, p
                end
            end
        end
    end
    return bestId, bestMarker, bestPos, bestD
end

-- ---- route planner: nearest-neighbour + 2-opt over every known, eligible gingerbread ----
local route, routeIdx, lastReplan = {}, 1, 0
local function replan(startPos)
    lastReplan = os.clock()
    local now = os.clock()
    pruneDead()
    local remaining = {}
    for id, m in pairs(targetRegistry) do
        if isEligible(id, now) then
            local p = getPos(m)
            if p then remaining[#remaining + 1] = { id = id, p = p } end
        end
    end
    local order, cur = {}, startPos
    while #remaining > 0 do
        local bi, bd = 1, math.huge
        for i, nd in ipairs(remaining) do
            local d = (nd.p - cur).Magnitude
            if d < bd then bd, bi = d, i end
        end
        local nd = table.remove(remaining, bi)
        order[#order + 1] = nd
        cur = nd.p
    end
    local n = #order
    local function P(i)
        if i == 0 then return startPos end
        return order[i].p
    end
    for _ = 1, 4 do
        local improved = false
        for i = 1, n - 1 do
            for j = i + 1, n do
                local a, b, c = P(i - 1), P(i), P(j)
                local old = (a - b).Magnitude
                local new = (a - c).Magnitude
                if j < n then
                    local d = P(j + 1)
                    old = old + (c - d).Magnitude
                    new = new + (b - d).Magnitude
                end
                if new < old - 1e-3 then
                    local lo, hi = i, j
                    while lo < hi do
                        order[lo], order[hi] = order[hi], order[lo]
                        lo = lo + 1
                        hi = hi - 1
                    end
                    improved = true
                end
            end
        end
        if not improved then break end
        task.wait()
    end
    route = {}
    for i, nd in ipairs(order) do route[i] = nd.id end
    routeIdx = 1
    routeDirty = false
end

local function nextFromRoute(hrpPos)
    local now = os.clock()
    if routeDirty or routeIdx > #route then
        if routeDirty or now - lastReplan > 0.25 then replan(hrpPos) end
    end
    while routeIdx <= #route do
        local id = route[routeIdx]
        routeIdx = routeIdx + 1
        local m = targetRegistry[id]
        if m and m.Parent and isEligible(id, now) then
            local p = getPos(m)
            if p then return id, m, p, (p - hrpPos).Magnitude end
        end
    end
    return nil
end

local function countEligible(now)
    pruneDead()
    local n = 0
    for id in pairs(targetRegistry) do
        if isEligible(id, now) then n = n + 1 end
    end
    return n
end

-- ============================================================
-- Pathfinding-aware movement
-- ============================================================
local SKATE_SPEED = tonumber(env.GB17_Speed) or 50
local WAYPOINT_REACHED = 5.0
local MOVE_TIMEOUT = 12
local STRAIGHT_MAX = 70      -- skip pathfinding for clear straight lines up to this long
local MAX_RECOMPUTES = 4
local RECOMPUTE_MIN_GAP = 0.8

-- FIX: remember the real WalkSpeed instead of hardcoding 16
local speedOverridden = false
local originalWalkSpeed = 16

local function setHumanoidSpeed(speed)
    local hum = getHum()
    if not hum then return end
    if not speedOverridden then
        originalWalkSpeed = hum.WalkSpeed
        speedOverridden = true
    end
    if hum.WalkSpeed ~= speed then
        pcall(function() hum.WalkSpeed = speed end)
    end
end

local function restoreSpeed()
    local hum = getHum()
    if speedOverridden and hum then
        pcall(function() hum.WalkSpeed = originalWalkSpeed end)
    end
    speedOverridden = false
end

-- FIX: ComputeAsync returns nothing; read path.Status afterwards
local function buildPath(fromPos, targetPos)
    local path = PathfindingService:CreatePath({
        AgentRadius = 2.5,
        AgentHeight = 5,
        AgentCanJump = true,
        AgentJumpHeight = 7,
        AgentCanClimb = false,
        WaypointSpacing = 6,
    })
    local ok = pcall(function() path:ComputeAsync(fromPos, targetPos) end)
    if not ok then return nil, nil end
    return path, path.Status
end

local function makeProbeParams(targetInst)
    local list = {}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then list[#list + 1] = pl.Character end
    end
    if targetInst then list[#list + 1] = targetInst end
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = list
    return params
end

local ARRIVE_FLAT = 6
local ARRIVE_VERT = 10
local patrolling = false
local sweepNearby = nil   -- assigned later (needs pickup helpers)

local function describeStuck(hum, hrp, wpPos)
    local stName = tostring(hum:GetState()):gsub("Enum%.HumanoidStateType%.", "")
    return string.format("ws=%.0f sit=%s plat=%s anch=%s st=%s wpdist=%.0f",
        hum.WalkSpeed, tostring(hum.Sit), tostring(hum.PlatformStand),
        tostring(hrp.Anchored), stName, (wpPos - hrp.Position).Magnitude)
end

local function followPath(path, targetPos, timeout, targetInst, arriveFlat)
    arriveFlat = arriveFlat or ARRIVE_FLAT
    local hrp, hum = getHRP(), getHum()
    if not hrp or not hum then return "no-char" end
    local waypoints = path:GetWaypoints()
    if #waypoints == 0 then return "no-waypoints" end

    local t0 = os.clock()
    local i = (#waypoints > 1) and 2 or 1   -- waypoint 1 is our own start position
    local lastProbe = 0
    local blockedStreak = 0
    local recomputes = 0
    local lastRecompute = -math.huge
    local lastPos = hrp.Position
    local stuckSince = os.clock()
    local nudging = false   -- physics-velocity fallback when MoveTo does nothing
    local lastSweep = 0

    -- returns "ok" | "wait" | "limit" | "fail"
    local function tryRecompute(fromPos)
        if recomputes >= MAX_RECOMPUTES then return "limit" end
        if os.clock() - lastRecompute < RECOMPUTE_MIN_GAP then return "wait" end
        lastRecompute = os.clock()
        recomputes = recomputes + 1
        DIAG.pathRecomputes = DIAG.pathRecomputes + 1
        local newPath, status = buildPath(fromPos, targetPos)
        if not newPath or status ~= Enum.PathStatus.Success then return "fail" end
        path = newPath
        waypoints = path:GetWaypoints()
        i = (#waypoints > 1) and 2 or 1
        stuckSince = os.clock()
        lastPos = fromPos
        return "ok"
    end

    while i <= #waypoints and os.clock() - t0 < timeout do
        if not env.GB17_Run then return "stopped" end
        hrp, hum = getHRP(), getHum()
        if not hrp or not hum then return "no-char" end

        -- MoveTo does nothing while seated / platform-standing
        if hum.Sit or hum.PlatformStand then
            pcall(function()
                hum.Sit = false
                hum.PlatformStand = false
                hum.Jump = true
            end)
        end

        -- close enough to the target itself: done (final waypoint is often unreachable)
        do
            local c = hrp.Position
            local tf = (Vector3.new(targetPos.X, 0, targetPos.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude
            if tf <= arriveFlat and math.abs(targetPos.Y - c.Y) <= math.max(ARRIVE_VERT, arriveFlat) then
                return "arrived"
            end
        end

        -- collect anything within range while skating past, finish early if target vanished
        if os.clock() - lastSweep > 0.1 then
            lastSweep = os.clock()
            if sweepNearby then sweepNearby(hrp, targetInst) end
            if targetInst and markerGone(targetInst) then return "arrived" end
            if patrolling and countEligible(os.clock()) > 0 then return "interrupted" end
        end

        local wp = waypoints[i]
        local wpPos = wp.Position
        local cur = hrp.Position
        local footY = cur.Y - (hum.HipHeight + hrp.Size.Y / 2)
        local flat = (Vector3.new(wpPos.X, 0, wpPos.Z) - Vector3.new(cur.X, 0, cur.Z)).Magnitude

        -- FIX: waypoint counts as reached only if height matches too
        if flat <= WAYPOINT_REACHED and math.abs(wpPos.Y - footY) <= 4 then
            i = i + 1
            stuckSince = os.clock()
            lastPos = cur
        else
            -- Obstacle probe (needs 3 consecutive hits, rate-limited recompute)
            if os.clock() - lastProbe > 0.15 then
                lastProbe = os.clock()
                local delta = wpPos - cur
                if delta.Magnitude > 0.1 and wp.Action ~= Enum.PathWaypointAction.Jump then
                    local look = cur + delta.Unit * 4 + Vector3.new(0, 2, 0)
                    local parts = workspace:GetPartBoundsInBox(
                        CFrame.new(look), Vector3.new(4, 5, 4), makeProbeParams(targetInst))
                    local blocked = false
                    for _, p in ipairs(parts) do
                        -- ignore ground / low steps (top near foot level)
                        if p.CanCollide and (p.Position.Y + p.Size.Y / 2) > footY + 1.5 then
                            blocked = true
                            break
                        end
                    end
                    blockedStreak = blocked and (blockedStreak + 1) or 0
                    if blockedStreak >= 3 then
                        blockedStreak = 0
                        DIAG.obstaclesHit = DIAG.obstaclesHit + 1
                        local r = tryRecompute(cur)
                        if r == "fail" then return "no-path" end
                        -- "limit"/"wait": keep going, probe is only a hint
                    end
                else
                    blockedStreak = 0
                end
            end

            if i <= #waypoints then
                wp = waypoints[i]
                wpPos = wp.Position
                if wp.Action == Enum.PathWaypointAction.Jump then
                    pcall(function() hum.Jump = true end)
                end
                pcall(function() hum:MoveTo(wpPos) end)

                -- fallback: if MoveTo isn't moving us, push the character with velocity
                if nudging then
                    pcall(function()
                        local dir = Vector3.new(wpPos.X - cur.X, 0, wpPos.Z - cur.Z)
                        if dir.Magnitude > 0.1 then
                            local v = dir.Unit * SKATE_SPEED
                            local vel = hrp.AssemblyLinearVelocity
                            hrp.AssemblyLinearVelocity = Vector3.new(v.X, vel.Y, v.Z)
                        end
                    end)
                end

                -- FIX: don't treat jumping/falling as stuck; measure net displacement
                local st = hum:GetState()
                if st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall then
                    stuckSince = os.clock()
                    lastPos = cur
                elseif (cur - lastPos).Magnitude > 0.5 then
                    lastPos = cur
                    stuckSince = os.clock()
                elseif os.clock() - stuckSince > 1.0 then
                    pcall(function() hum.Jump = true end)
                    if not nudging then
                        nudging = true
                        stuckSince = os.clock()
                        lastPos = cur
                        appendLog("Stuck: " .. describeStuck(hum, hrp, wpPos))
                    else
                        local r = tryRecompute(cur)
                        if r == "fail" then return "no-path" end
                        if r == "limit" then return "stuck" end
                    end
                end
            end
        end

        RunService.Heartbeat:Wait()
    end

    if i > #waypoints then return "arrived" end
    return "timeout"
end

local function lineClear(fromPos, toPos, targetInst)
    local list = {}
    for _, pl in ipairs(Players:GetPlayers()) do
        if pl.Character then list[#list + 1] = pl.Character end
    end
    if targetInst then list[#list + 1] = targetInst end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = list
    params.RespectCanCollide = true
    local ok, hit = pcall(function()
        return workspace:Raycast(fromPos, toPos - fromPos, params)
    end)
    return ok and hit == nil
end

local function straightPath(startPos, targetPos)
    return {
        GetWaypoints = function()
            return {
                { Position = startPos, Action = Enum.PathWaypointAction.Walk },
                { Position = targetPos, Action = Enum.PathWaypointAction.Walk },
            }
        end,
    }
end

local function skateTo(targetPos, timeout, targetInst, arriveFlat)
    local hrp = getHRP()
    if not hrp then return "no-char" end
    setHumanoidSpeed(SKATE_SPEED)
    local from = hrp.Position
    timeout = timeout or MOVE_TIMEOUT

    -- fast path: clear line of sight, no pathfinding round-trip
    if (targetPos - from).Magnitude <= STRAIGHT_MAX and lineClear(from, targetPos, targetInst) then
        DIAG.pathStatus = "Straight"
        return followPath(straightPath(from, targetPos), targetPos, timeout, targetInst, arriveFlat)
    end

    local path, status = buildPath(from, targetPos)
    DIAG.pathStatus = tostring(status)
    if not path or status ~= Enum.PathStatus.Success then
        return followPath(straightPath(from, targetPos), targetPos, timeout, targetInst, arriveFlat)
    end
    return followPath(path, targetPos, timeout, targetInst, arriveFlat)
end

-- ============================================================
-- Pickup (two-stage verification, no teleport fallback)
-- ============================================================
local function touchPickup(hrp, m, pos)
    if not hrp or not pos then return false end

    pcall(function()
        hrp.AssemblyLinearVelocity = Vector3.zero
        hrp.AssemblyAngularVelocity = Vector3.zero
    end)
    -- (removed: Humanoid has no AssemblyLinearVelocity)

    local parts = {}
    local function addPart(p)
        if p and p:IsA("BasePart") and not table.find(parts, p) then
            table.insert(parts, p)
        end
    end
    if m:IsA("BasePart") then
        addPart(m)
    elseif m:IsA("Model") then
        local c = 0
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("BasePart") then
                addPart(d)
                c = c + 1
                if c >= 12 then break end
            end
        end
    end

    if #parts > 0 and firetouchinterest then
        for _, p in ipairs(parts) do
            pcall(function() firetouchinterest(hrp, p, 0) end)
        end
        task.wait(0.02)
        for _, p in ipairs(parts) do
            pcall(function() firetouchinterest(hrp, p, 1) end)
        end
        task.wait(0.02)
    end

    local function interact(o)
        if o:IsA("ProximityPrompt") and o.Enabled then
            pcall(function()
                if fireproximityprompt then
                    fireproximityprompt(o)
                else
                    o:InputHoldBegin()
                    o:InputHoldEnd()
                end
            end)
        elseif o:IsA("ClickDetector") then
            pcall(function()
                if fireclickdetector then fireclickdetector(o) end
            end)
        end
    end
    interact(m)
    pcall(function()
        for _, d in ipairs(m:GetDescendants()) do interact(d) end
    end)

    task.wait(0.06)

    if markerGone(m) then
        task.wait(0.15)
        if markerGone(m) then
            DIAG.pickupsVerified = DIAG.pickupsVerified + 1
            return true
        end
    end

    DIAG.pickupsFailed = DIAG.pickupsFailed + 1
    return false
end

-- ============================================================
-- Invisibility (FIX: toggle, idempotent, covers late-added parts,
-- weak-keyed cache so old characters aren't kept alive)
-- ============================================================
local savedTransparency = setmetatable({}, { __mode = "k" })
local savedDisplayDistance = nil
local invisibleActive = false
local invisConn = nil

local function hideInstance(d)
    if d:IsA("BasePart") then
        if savedTransparency[d] == nil then savedTransparency[d] = d.Transparency end
        d.LocalTransparencyModifier = 1
        d.Transparency = 1
    elseif d:IsA("Decal") or d:IsA("Texture") then
        if savedTransparency[d] == nil then savedTransparency[d] = d.Transparency end
        d.Transparency = 1
    end
end

local function setInvisible(on)
    if invisConn then
        invisConn:Disconnect()
        invisConn = nil
    end
    invisibleActive = on
    local char = LP.Character
    if on then
        if not char then return end
        for _, d in ipairs(char:GetDescendants()) do hideInstance(d) end
        invisConn = char.DescendantAdded:Connect(function(d)
            if invisibleActive then hideInstance(d) end
        end)
        local hum = char:FindFirstChildOfClass("Humanoid")
        if hum then
            if savedDisplayDistance == nil then
                savedDisplayDistance = hum.DisplayDistanceType
            end
            pcall(function()
                hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
            end)
        end
    else
        for d, val in pairs(savedTransparency) do
            if d and d.Parent then
                pcall(function()
                    if d:IsA("BasePart") then d.LocalTransparencyModifier = 0 end
                    d.Transparency = val
                end)
            end
        end
        table.clear(savedTransparency)
        if char then
            local hum = char:FindFirstChildOfClass("Humanoid")
            if hum and savedDisplayDistance then
                pcall(function() hum.DisplayDistanceType = savedDisplayDistance end)
            end
        end
        savedDisplayDistance = nil
    end
end

local function refreshInvisButton()
    invisButton.Text = invisibleActive and "INVIS: ON" or "INVIS: OFF"
    local c = invisibleActive and COLORS.accent or COLORS.panel2
    invisButton.BackgroundColor3 = c
    invisButton:SetAttribute("BaseColor", c)
end

track(invisButton.MouseButton1Click:Connect(function()
    setInvisible(not invisibleActive)
    refreshInvisButton()
end))

-- FIX: wait for the new character's root instead of a fixed 0.6s delay
track(LP.CharacterAdded:Connect(function(char)
    char:WaitForChild("HumanoidRootPart", 10)
    speedOverridden = false
    routeDirty = true
    if invisibleActive then setInvisible(true) end
    for _, s in pairs(targetState) do
        if s.status ~= "Collected" then
            s.status = "Available"
            s.attempts = 0
            s.retryAt = 0
        end
    end
end))

-- ============================================================
-- State
-- ============================================================
local state = "IDLE"
local waveNum, wavePickups, totalPickups = 0, 0, 0
local lastMsg = "Ready"
local lastActive = 0
local shuttingDown = false

-- ---- fast pickup pipeline: fire, keep moving, verify in the background ----
local rangeOk, rangeFail = 0, 0
local function effRange()
    -- if firing from a distance never works, fall back to near-contact
    if rangeFail >= 3 and rangeOk == 0 then return 4 end
    return PICKUP_RANGE
end

local function fireOnce(hrp, m)
    pcall(function() hrp.AssemblyAngularVelocity = Vector3.zero end)
    local parts = {}
    if m:IsA("BasePart") then
        parts[1] = m
    elseif m:IsA("Model") then
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("BasePart") then
                parts[#parts + 1] = d
                if #parts >= 12 then break end
            end
        end
    end
    if #parts > 0 and firetouchinterest then
        for _, p in ipairs(parts) do
            pcall(function() firetouchinterest(hrp, p, 0) end)
        end
        task.wait()
        for _, p in ipairs(parts) do
            pcall(function() firetouchinterest(hrp, p, 1) end)
        end
    end
    local function interact(o)
        if o:IsA("ProximityPrompt") and o.Enabled then
            pcall(function()
                if fireproximityprompt then
                    fireproximityprompt(o)
                else
                    o:InputHoldBegin()
                    o:InputHoldEnd()
                end
            end)
        elseif o:IsA("ClickDetector") then
            pcall(function()
                if fireclickdetector then fireclickdetector(o) end
            end)
        end
    end
    interact(m)
    pcall(function()
        for _, d in ipairs(m:GetDescendants()) do interact(d) end
    end)
end

local function finishCollect(id, s, marker)
    if s.status == "Collected" then return end
    s.status = "Collected"
    s.collected = true
    s.collectedAt = os.clock()
    wavePickups = wavePickups + 1
    totalPickups = totalPickups + 1
    DIAG.pickupsVerified = DIAG.pickupsVerified + 1
    targetRegistry[id] = nil
    lastMsg = "Collected " .. tostring(marker.Name)
end

local function scheduleVerify(id, s, marker, firedDist)
    s.status = "Touching"
    task.delay(0.35, function()
        if s.status == "Collected" then return end
        if markerGone(marker) then
            finishCollect(id, s, marker)
            if firedDist and firedDist > 5 then rangeOk = rangeOk + 1 end
        else
            if firedDist and firedDist > 5 then
                rangeFail = rangeFail + 1
                s.close = true   -- this one needs real contact next time
            end
            DIAG.pickupsFailed = DIAG.pickupsFailed + 1
            s.attempts = s.attempts + 1
            if s.attempts >= MAX_TRIES then
                s.status = "Failed"
                s.attempts = 0
                s.retryAt = os.clock() + FAILED_COOLDOWN
            else
                s.status = "Cooldown"
                s.retryAt = os.clock() + RETRY_COOLDOWN
            end
        end
    end)
end

sweepNearby = function(hrp, skipInst)
    local now = os.clock()
    local range = effRange()
    local pos = hrp.Position
    for id, m in pairs(targetRegistry) do
        if m ~= skipInst then
            local s = targetState[id]
            if s and not s.close and isEligible(id, now) then
                local p = getPos(m)
                if p then
                    local d = (p - pos).Magnitude
                    if d <= range then
                        fireOnce(hrp, m)
                        scheduleVerify(id, s, m, d)
                    end
                end
            end
        end
    end
end

-- ---- lake patrol: visit every grid cell when nothing is left to collect ----
local PATROL_AFTER = 2
local lastStream = 0
local patrolCells, patrolIdx = {}, 0
local function patrolStep()
    if patrolIdx >= #patrolCells then
        patrolCells = coverageCells()
        patrolIdx = 0
        if #patrolCells == 0 then
            task.wait(0.5)
            return
        end
    end
    patrolIdx = patrolIdx + 1
    lastMsg = string.format("Patrolling lake %d/%d", patrolIdx, #patrolCells)
    patrolling = true
    local r = profile("patrol", function()
        return skateTo(patrolCells[patrolIdx], 10, nil, 25)
    end)
    patrolling = false
    if r == "interrupted" then patrolIdx = patrolIdx - 1 end
end

local function rescan()
    profile("reconcileTargetsFull", reconcileTargetsFull)
    lastMsg = string.format("Reconciled: %d markers", DIAG.markersFound)
end

rescan()
task.spawn(function()
    task.wait(0.4)
    setInvisible(true)
    refreshInvisButton()
end)

-- ============================================================
-- START / STOP / Close
-- ============================================================
track(startStopButton.MouseButton1Click:Connect(function()
    env.GB17_Run = not env.GB17_Run
    if env.GB17_Run then
        setStartButton(true)
        rescan()
        task.spawn(streamScan)
        state = "WAITING"
        lastActive = os.clock()
        lastMsg = "Enabled — pathfinding collector"
        setStatus("RUNNING", "Pathfinding to nearest gingerbread.", COLORS.green)
        appendLog("Collector started.")
    else
        setStartButton(false)
        state = "IDLE"
        lastMsg = "Stopped"
        setStatus("IDLE", "Stopped.", COLORS.amber)
        appendLog("Collector stopped.")
        restoreSpeed()
        local hum, hrp = getHum(), getHRP()
        if hum and hrp then pcall(function() hum:MoveTo(hrp.Position) end) end
    end
end))

track(closeButton.MouseButton1Click:Connect(function()
    if shuttingDown then return end
    shuttingDown = true
    env.GB17_Run = false
    restoreSpeed()
    local hum, hrp = getHum(), getHRP()
    if hum and hrp then pcall(function() hum:MoveTo(hrp.Position) end) end
    if invisibleActive then setInvisible(false) end
    disconnectAll()
    if gui and gui.Parent then gui:Destroy() end
end))

-- ============================================================
-- One collection attempt.
-- FIX: every exit path resolves the target's status (never stuck "Claimed"),
-- cooldowns use a fresh os.clock(), and "stopped"/"no-char" don't burn tries.
-- ============================================================
local function attemptTarget(id, marker, pos, dist)
    local s = getTargetState(id)
    s.status = "Claimed"
    local name = tostring(marker.Name)

    local function fail(msg)
        s.attempts = s.attempts + 1
        if s.attempts >= MAX_TRIES then
            s.status = "Failed"
            s.attempts = 0
            s.retryAt = os.clock() + FAILED_COOLDOWN
        else
            s.status = "Cooldown"
            s.retryAt = os.clock() + RETRY_COOLDOWN
        end
        lastMsg = msg
    end

    local timeout = math.max(MOVE_TIMEOUT, dist / (SKATE_SPEED * 0.5) + 4)
    local radius = s.close and 3 or effRange()
    local result = profile("skateTo", function()
        return skateTo(pos, timeout, marker, radius)
    end)

    if result == "stopped" or result == "no-char" then
        s.status = "Available"
        return
    end

    if result == "arrived" then
        local h = getHRP()
        if not h then
            s.status = "Available"
            return
        end
        local d = (pos - h.Position).Magnitude
        fireOnce(h, marker)
        scheduleVerify(id, s, marker, d)
        lastActive = os.clock()
    elseif result == "no-path" then
        fail("No path → " .. name)
    else
        fail(tostring(result or "error") .. " → " .. name)
    end
end

-- ============================================================
-- Main loop
-- ============================================================
task.spawn(function()
    local lastUi = 0
    while gui.Parent and not shuttingDown do
        local okMain, errMain = pcall(function()
            local now = os.clock()

            local interval = (next(targetRegistry) == nil)
                and TARGET_RECONCILE_INTERVAL_EMPTY or TARGET_RECONCILE_INTERVAL
            if now - lastReconcile > interval then
                profile("reconcileTargetsFull", reconcileTargetsFull)
            end
            if LP.Character ~= lastChar then
                lastChar = LP.Character
                profile("reconcileTargetsFull", reconcileTargetsFull)
            end

            if env.GB17_Run then
                local hrp = getHRP()
                if hrp then
                    if state == "IDLE" then
                        state = "WAITING"
                        lastActive = now
                    elseif state == "WAITING" then
                        local eligible = countEligible(os.clock())
                        if eligible > 0 then
                            waveNum = waveNum + 1
                            wavePickups = 0
                            lastActive = os.clock()
                            state = "COLLECTING"
                            lastMsg = "Wave #" .. waveNum .. " (" .. eligible .. " eligible)"
                            appendLog("Wave #" .. waveNum .. " — " .. eligible .. " eligible")
                        else
                            lastMsg = "Waiting for eligible markers..."
                            if PATROL_WHEN_EMPTY and os.clock() - lastActive > PATROL_AFTER then
                                patrolStep()
                            else
                                if workspace.StreamingEnabled and os.clock() - lastStream > 15 then
                                    lastStream = os.clock()
                                    task.spawn(streamScan)
                                end
                                task.wait(0.15)
                            end
                        end
                    elseif state == "COLLECTING" then
                        local id, marker, pos, dist = profile("nextFromRoute", function()
                            return nextFromRoute(hrp.Position)
                        end)
                        if id and marker and pos then
                            attemptTarget(id, marker, pos, dist)
                        else
                            if os.clock() - lastActive > 1.0 then
                                pruneDead()
                                if countRegistry() == 0 then
                                    state = "WAITING"
                                    appendLog("All markers collected — waiting for respawn")
                                else
                                    lastMsg = "All markers on cooldown — waiting"
                                    task.wait(1.0)
                                end
                            end
                            task.wait(0.15)
                        end
                    end
                else
                    task.wait(0.25)
                end
            else
                state = "IDLE"
                task.wait(0.25)
            end
        end)
        if not okMain and errMain then
            local errStr = tostring(errMain)
            if DIAG.lastError ~= errStr then
                DIAG.lastError = errStr
                appendLog("ERR: " .. errStr:sub(1, 80))
            end
        end

        if os.clock() - lastUi > 0.3 then
        lastUi = os.clock()
        pcall(function()
            DIAG.markersFound = countRegistry()
            statMarkers.Text = tostring(DIAG.markersFound)
            statWave.Text    = tostring(waveNum)
            statPicks.Text   = tostring(totalPickups)

            if env.GB17_Run then
                if state == "COLLECTING" then
                    setStatus("COLLECTING", lastMsg, COLORS.green)
                elseif state == "WAITING" then
                    setStatus("WAITING", lastMsg, COLORS.amber)
                else
                    setStatus("RUNNING", lastMsg, COLORS.green)
                end
            end
        end)
        end
        task.wait()
    end

    disconnectAll()
end)

appendLog("Dashboard ready (pathfinding collector).")
setStatus("IDLE", "Ready. Press START to begin.", COLORS.amber)
refreshInvisButton()

if env.GB17_Run then
    setStartButton(true)
end

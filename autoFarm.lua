-- ============================================================
-- Adopt Me Gingerbread Turbo Skater v4 (Wave Auto-Redeem)
-- Collect all -> Auto Redeem -> Wait for next spawn wave -> repeat
-- ============================================================

local Players = game:GetService("Players")
local LP = Players.LocalPlayer
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local env = (getgenv and getgenv()) or _G
env.GB_TurboRun   = env.GB_TurboRun ~= nil and env.GB_TurboRun or false
env.GB_TurboSpeed = env.GB_TurboSpeed or "Turbo" -- "Fast" or "Turbo"

-- Cleanup old UIs
pcall(function()
    local cg = game:GetService("CoreGui")
    for _, name in ipairs({"AM_AutoFarm", "GB_Skater", "GB_TurboSkater"}) do
        local old = cg:FindFirstChild(name)
        if old then old:Destroy() end
    end
end)

local parent
pcall(function() parent = game:GetService("CoreGui") end)
if not parent then parent = LP:WaitForChild("PlayerGui", 5) end

-- ===== UI =====
local gui = Instance.new("ScreenGui")
gui.Name = "GB_TurboSkater"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999
gui.Parent = parent

local frame = Instance.new("Frame")
frame.Size = UDim2.new(0, 350, 0, 345)
frame.Position = UDim2.new(0, 20, 0, 55)
frame.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, 28)
title.BackgroundColor3 = Color3.fromRGB(38, 38, 56)
title.BorderSizePixel = 0
title.Text = "  Gingerbread Wave Skater v4"
title.TextColor3 = Color3.new(1, 1, 1)
title.TextXAlignment = Enum.TextXAlignment.Left
title.Font = Enum.Font.GothamBold
title.TextSize = 14
title.Parent = frame
Instance.new("UICorner", title).CornerRadius = UDim.new(0, 8)

-- Dragging
local dragging, dragStart, startPos
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = frame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

local statusBox = Instance.new("TextLabel")
statusBox.Size = UDim2.new(1, -16, 0, 145)
statusBox.Position = UDim2.new(0, 8, 0, 32)
statusBox.BackgroundColor3 = Color3.fromRGB(13, 13, 20)
statusBox.BorderSizePixel = 0
statusBox.Text = "Initializing..."
statusBox.TextColor3 = Color3.fromRGB(170, 235, 170)
statusBox.Font = Enum.Font.Code
statusBox.TextSize = 10
statusBox.TextWrapped = true
statusBox.TextXAlignment = Enum.TextXAlignment.Left
statusBox.TextYAlignment = Enum.TextYAlignment.Top
statusBox.Parent = frame
Instance.new("UICorner", statusBox).CornerRadius = UDim.new(0, 6)

local function makeBtn(text, y, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -16, 0, 26)
    b.Position = UDim2.new(0, 8, 0, y)
    b.BackgroundColor3 = color
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.Parent = frame
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
    return b
end

local runBtn     = makeBtn("Auto Collect + Redeem Wave: OFF", 182, Color3.fromRGB(70, 160, 110))
local speedBtn   = makeBtn("Speed: " .. env.GB_TurboSpeed .. " (tap to switch)", 210, Color3.fromRGB(80, 120, 180))
local redeemBtn  = makeBtn("Manual Redeem Now", 238, Color3.fromRGB(130, 90, 170))
local rescanBtn  = makeBtn("Rescan Markers / Remotes", 266, Color3.fromRGB(190, 130, 50))
local clearBtn   = makeBtn("Destroy UI", 294, Color3.fromRGB(150, 60, 60))

local lastAction = "Ready"
local stats = { pickups = 0, redeems = 0, waves = 0 }

-- ===== Helpers =====
local function clearTable(t)
    for k in pairs(t) do t[k] = nil end
end

local function getHRP()
    local c = LP.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function getWaitTime()
    return env.GB_TurboSpeed == "Turbo" and 0.016 or 0.035
end

-- ===== Remote Cache =====
local allRemotes = {}
local remoteCache = {}

local function refreshRemotes()
    clearTable(allRemotes)
    clearTable(remoteCache)
    pcall(function()
        for _, d in ipairs(RS:GetDescendants()) do
            if d:IsA("RemoteEvent") or d:IsA("RemoteFunction") then
                table.insert(allRemotes, d)
            end
        end
    end)
end

local function findRemote(name)
    if remoteCache[name] and remoteCache[name].Parent then
        return remoteCache[name]
    end

    local ok, direct = pcall(function()
        local router = RS:FindFirstChild("ClientModules")
            and RS.ClientModules:FindFirstChild("Core")
            and RS.ClientModules.Core:FindFirstChild("RouterClient")
            and RS.ClientModules.Core.RouterClient:FindFirstChild("RouterClient")
        return router and router:FindFirstChild(name, true) or nil
    end)
    if ok and direct and (direct:IsA("RemoteEvent") or direct:IsA("RemoteFunction")) then
        remoteCache[name] = direct
        return direct
    end

    if #allRemotes == 0 then refreshRemotes() end

    local targetLower = name:lower()
    for _, r in ipairs(allRemotes) do
        if r.Parent and r.Name:lower() == targetLower then
            remoteCache[name] = r
            return r
        end
    end
    for _, r in ipairs(allRemotes) do
        if r.Parent and r.Name:lower():find(targetLower, 1, true) then
            remoteCache[name] = r
            return r
        end
    end
    return nil
end

local function fireRemote(remote, ...)
    if not remote or not remote.Parent then return false end
    local args = {...}
    local ok = pcall(function()
        if remote:IsA("RemoteFunction") then
            remote:InvokeServer(table.unpack(args))
        else
            remote:FireServer(table.unpack(args))
        end
    end)
    return ok
end

-- ===== Marker Tracking (no stale position cache) =====
local container = nil
local markers = {}
local markerSet = {}
local lastPick = {}

local function looksLikeDecoration(obj)
    local n = (obj.Name or ""):lower()
    local parentPath = obj:GetFullName():lower()
    for _, bad in ipairs({"house", "shop", "stand", "building", "npc", "decor", "background", "tree", "sign", "sleigh", "workshop"}) do
        if n:find(bad, 1, true) or parentPath:find(bad, 1, true) then
            return true
        end
    end
    if obj:IsA("Model") and obj:FindFirstChildOfClass("Humanoid") then
        return true
    end
    return false
end

local function getMarkerPos(m)
    if not m or not m.Parent then return nil end
    local pos = nil
    pcall(function()
        if m:IsA("BasePart") then
            pos = m.Position
        elseif m:IsA("Model") then
            if m.PrimaryPart then
                pos = m.PrimaryPart.Position
            else
                local part = m:FindFirstChildWhichIsA("BasePart", true)
                if part then pos = part.Position end
            end
        elseif m:IsA("Attachment") then
            pos = m.WorldPosition
        elseif m:IsA("ProximityPrompt") and m.Parent and m.Parent:IsA("BasePart") then
            pos = m.Parent.Position
        end
    end)
    return pos
end

local function markerSizeOK(m)
    local maxDim = 0
    pcall(function()
        if m:IsA("BasePart") then
            maxDim = math.max(m.Size.X, m.Size.Y, m.Size.Z)
        elseif m:IsA("Model") then
            local _, size = m:GetBoundingBox()
            maxDim = math.max(size.X, size.Y, size.Z)
        end
    end)
    return maxDim == 0 or maxDim <= 35
end

local function addMarker(m)
    if not m or not m.Parent or markerSet[m] then return end
    if looksLikeDecoration(m) then return end
    if not markerSizeOK(m) then return end
    if not getMarkerPos(m) then return end
    markerSet[m] = true
    table.insert(markers, m)
end

local function removeMarker(m)
    if not markerSet[m] then return end
    markerSet[m] = nil
    for i = #markers, 1, -1 do
        if markers[i] == m then
            table.remove(markers, i)
            break
        end
    end
end

local function rebuildMarkersFromContainer(c)
    clearTable(markers)
    clearTable(markerSet)
    if not c then return end
    if c == workspace then
        for _, d in ipairs(workspace:GetDescendants()) do
            local n = d.Name:lower()
            if n:find("gingerbread", 1, true) or n:find("gbmarker", 1, true) or n:find("cookie", 1, true) then
                if (d:IsA("BasePart") or d:IsA("Model")) and not looksLikeDecoration(d) and markerSizeOK(d) then
                    addMarker(d)
                end
            end
        end
    else
        for _, d in ipairs(c:GetDescendants()) do
            if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Attachment") or d:IsA("ProximityPrompt") then
                addMarker(d)
            end
        end
    end
end

local containerConns = {}

local function bindContainer(c)
    for _, conn in ipairs(containerConns) do
        pcall(function() conn:Disconnect() end)
    end
    clearTable(containerConns)
    if not c or c == workspace then return end

    local function onAdd(d)
        if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Attachment") or d:IsA("ProximityPrompt") then
            addMarker(d)
            if d:IsA("Model") then
                for _, ch in ipairs(d:GetDescendants()) do
                    if ch:IsA("BasePart") or ch:IsA("ProximityPrompt") then
                        addMarker(ch)
                    end
                end
            end
        end
    end
    local function onRemove(d)
        removeMarker(d)
    end

    pcall(function()
        table.insert(containerConns, c.DescendantAdded:Connect(onAdd))
        table.insert(containerConns, c.DescendantRemoved:Connect(onRemove))
    end)
end

local function locateContainer()
    local candidates = {}
    local function tryPath(root, pathParts)
        local cur = root
        for _, part in ipairs(pathParts) do
            cur = cur and cur:FindFirstChild(part)
        end
        return cur
    end
    local known = tryPath(RS, {"Resources", "Winter2020", "IceSkating", "GingerbreadMarkers"})
    if known then table.insert(candidates, known) end

    local function searchRoot(root)
        pcall(function()
            for _, d in ipairs(root:GetDescendants()) do
                local n = d.Name:lower()
                if n:find("gingerbreadmarker", 1, true)
                   or n:find("gingerbread_marker", 1, true)
                   or n:find("gingerbreadshape", 1, true)
                   or n:find("gingerbread_shape", 1, true)
                   or n:find("gingerbreadspawn", 1, true)
                   or (n:find("gingerbread", 1, true) and (n:find("marker", 1, true) or n:find("shape", 1, true) or n:find("collect", 1, true) or n:find("pickup", 1, true))) then
                    if d:IsA("Folder") or d:IsA("Model") then
                        table.insert(candidates, d)
                    end
                end
            end
        end)
    end
    searchRoot(RS)
    searchRoot(workspace)

    if #candidates == 0 then
        pcall(function()
            for _, d in ipairs(workspace:GetDescendants()) do
                if (d:IsA("Model") or d:IsA("Folder")) and d.Name:lower():find("iceskating", 1, true) then
                    for _, ch in ipairs(d:GetDescendants()) do
                        local n = ch.Name:lower()
                        if n:find("gingerbread", 1, true) and (ch:IsA("Folder") or ch:IsA("Model")) then
                            table.insert(candidates, ch)
                        end
                    end
                end
            end
        end)
    end

    if #candidates > 0 then
        return candidates[1]
    end

    -- fallback: check if workspace has gingerbread-like parts
    local hasFallback = false
    pcall(function()
        for _, d in ipairs(workspace:GetDescendants()) do
            local n = d.Name:lower()
            if n:find("gingerbread", 1, true) or n:find("gbmarker", 1, true) or n:find("cookie", 1, true) then
                if (d:IsA("BasePart") or d:IsA("Model")) and not looksLikeDecoration(d) and markerSizeOK(d) then
                    hasFallback = true
                    break
                end
            end
        end
    end)
    if hasFallback then return workspace end
    return nil
end

local function isMarkerActive(m)
    if not m or not m.Parent then return false end
    if container and container ~= workspace and not m:IsDescendantOf(container) then return false end

    local now = os.clock()
    if lastPick[m] and (now - lastPick[m] < 0.5) then return false end

    local pos = getMarkerPos(m)
    if not pos then return false end
    if pos.Y < -80 then return false end

    local active = false
    pcall(function()
        if m:IsA("BasePart") then
            active = m.Transparency < 0.95 and m.Size.Magnitude > 0.1
        elseif m:IsA("Model") then
            for _, d in ipairs(m:GetDescendants()) do
                if d:IsA("BasePart") and d.Transparency < 0.95 and d.Size.Magnitude > 0.1 and d.Position.Y > -80 then
                    active = true
                    break
                end
            end
        elseif m:IsA("ProximityPrompt") then
            active = m.Enabled
        elseif m:IsA("Attachment") then
            active = m.WorldPosition.Y > -80
        else
            -- if marker itself is a GuiObject? not expected
            active = m:IsA("BasePart")
        end
    end)

    -- Also if marker is a Model with PrimaryPart hidden but child visible? handled above
    return active
end

-- ===== Pickup =====
local function fireTouchOnPart(hrp, part)
    if not firetouchinterest or not hrp or not part then return end
    pcall(function()
        firetouchinterest(hrp, part, 0)
        firetouchinterest(hrp, part, 1)
    end)
end

local function tryPickupMarker(m)
    local hrp = getHRP()
    if not m or not m.Parent or not hrp then return false end

    if m:IsA("ProximityPrompt") then
        pcall(function()
            if fireproximityprompt then fireproximityprompt(m) else m:InputHoldBegin(); task.wait(m.HoldDuration or 0.05); m:InputHoldEnd() end
        end)
    elseif m:IsA("ClickDetector") then
        pcall(function()
            if fireclickdetector then fireclickdetector(m) end
        end)
    end

    pcall(function()
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                pcall(function()
                    if fireproximityprompt then fireproximityprompt(d) else d:InputHoldBegin(); d:InputHoldEnd() end
                end)
            elseif d:IsA("ClickDetector") then
                pcall(function()
                    if fireclickdetector then fireclickdetector(d) end
                end)
            end
        end
    end)

    if m:IsA("BasePart") then
        fireTouchOnPart(hrp, m)
    elseif m:IsA("Model") then
        local count = 0
        for _, d in ipairs(m:GetDescendants()) do
            if d:IsA("BasePart") then
                fireTouchOnPart(hrp, d)
                count = count + 1
                if count >= 8 then break end
            end
        end
    end

    local remote = findRemote("PickUpGingerbread")
    if remote then
        fireRemote(remote, m.Name)
    end
    return true
end

local lastRedeem = 0
local function tryRedeem(force)
    if not force and os.clock() - lastRedeem < 1.0 then return false end
    lastRedeem = os.clock()
    local remote = findRemote("RedeemPendingGingerbread")
    if remote then
        return fireRemote(remote)
    end
    return false
end

local function hopTo(hrp, pos)
    if not hrp or not pos then return end
    local old = hrp.CFrame
    local look = old.LookVector
    hrp.CFrame = CFrame.lookAt(pos + Vector3.new(0, 2, 0), pos + Vector3.new(0, 2, 0) + look)
    pcall(function()
        hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        hrp.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    end)
end

-- ===== State Machine =====
local waveState = "WAITING" -- "WAITING", "COLLECTING", "REDEEM_PENDING"
local waveNumber = 0
local currentWaveCollected = 0
local lastActiveTime = 0
local lastWorkspaceScan = 0

local function rescanAll()
    container = locateContainer()
    clearTable(markers)
    clearTable(markerSet)
    if container then
        rebuildMarkersFromContainer(container)
        if container ~= workspace then
            bindContainer(container)
        end
    end
    refreshRemotes()
    lastAction = "Rescanned: container=" .. (container and container.Name or "none")
    return container
end

-- ===== Main Loop =====
task.spawn(function()
    while gui.Parent do
        if env.GB_TurboRun then
            local hrp = getHRP()
            if hrp then
                if not container or (container ~= workspace and not container.Parent) then
                    container = locateContainer()
                    if container then
                        rebuildMarkersFromContainer(container)
                        if container ~= workspace then bindContainer(container) end
                    end
                end

                -- If fallback workspace and waiting, occasional light rescan for newly spawned markers
                if container == workspace and waveState == "WAITING" and os.clock() - lastWorkspaceScan > 4 then
                    lastWorkspaceScan = os.clock()
                    pcall(function()
                        for _, d in ipairs(workspace:GetDescendants()) do
                            local n = d.Name:lower()
                            if n:find("gingerbread", 1, true) or n:find("gbmarker", 1, true) or n:find("cookie", 1, true) then
                                if (d:IsA("BasePart") or d:IsA("Model")) and not looksLikeDecoration(d) and markerSizeOK(d) then
                                    addMarker(d)
                                end
                            end
                        end
                    end)
                end

                -- Build active uncollected markers
                local active = {}
                local hrpPos = hrp.Position
                for i = #markers, 1, -1 do
                    local m = markers[i]
                    if not m.Parent then
                        removeMarker(m)
                    elseif isMarkerActive(m) then
                        local pos = getMarkerPos(m)
                        if pos then
                            table.insert(active, {m = m, pos = pos, dist = (pos - hrpPos).Magnitude})
                        end
                    end
                end

                -- State transitions
                if waveState == "IDLE" or waveState == "WAITING" then
                    if #active > 0 then
                        waveState = "COLLECTING"
                        waveNumber = waveNumber + 1
                        stats.waves = stats.waves + 1
                        currentWaveCollected = 0
                        lastActiveTime = os.clock()
                        lastAction = "Wave #" .. waveNumber .. " started (" .. #active .. " active shapes)"
                    end
                end

                if waveState == "COLLECTING" then
                    if #active > 0 then
                        table.sort(active, function(a, b) return a.dist < b.dist end)
                        local target = active[1]
                        hopTo(hrp, target.pos)
                        task.wait(getWaitTime())
                        tryPickupMarker(target.m)
                        lastPick[target.m] = os.clock()
                        stats.pickups = stats.pickups + 1
                        currentWaveCollected = currentWaveCollected + 1
                        lastActiveTime = os.clock()
                        lastAction = "Collecting " .. target.m.Name .. (" (dist %.0f) | active: %d"):format(target.dist, #active)
                    else
                        if os.clock() - lastActiveTime >= 0.6 then
                            if currentWaveCollected > 0 then
                                waveState = "REDEEM_PENDING"
                                lastAction = "Wave #" .. waveNumber .. " collected (" .. currentWaveCollected .. ") -> Redeeming..."
                            else
                                waveState = "WAITING"
                                lastAction = "Waiting for next spawn wave..."
                            end
                        end
                        task.wait(0.05)
                    end
                elseif waveState == "REDEEM_PENDING" then
                    local ok = tryRedeem(true)
                    if ok then
                        stats.redeems = stats.redeems + 1
                        lastAction = "Redeemed wave #" .. waveNumber .. " (" .. currentWaveCollected .. " shapes) -> Waiting for next spawn"
                    else
                        lastAction = "Redeem remote not found for wave #" .. waveNumber
                    end
                    task.wait(0.4)
                    waveState = "WAITING"
                    lastActiveTime = os.clock()
                elseif waveState == "WAITING" then
                    if #active == 0 then
                        lastAction = "Waiting for next spawn wave..."
                    end
                    task.wait(0.12)
                end
            else
                task.wait(0.2)
            end
        else
            waveState = "IDLE"
            task.wait(0.2)
        end
    end
end)

-- ===== Live UI updater =====
task.spawn(function()
    while gui.Parent do
        local activeCount = 0
        for _, m in ipairs(markers) do
            if isMarkerActive(m) then activeCount = activeCount + 1 end
        end
        statusBox.Text = string.format(
            "State: %s | Running: %s | Speed: %s\nContainer: %s | Tracked markers: %d | Active now: %d\nWave #%d | Collected this wave: %d\nTotal Pickups: %d | Total Redeems: %d\nLast: %s",
            waveState,
            env.GB_TurboRun and "ON" or "OFF",
            env.GB_TurboSpeed,
            container and container.Name or "none",
            #markers,
            activeCount,
            waveNumber,
            currentWaveCollected,
            stats.pickups,
            stats.redeems,
            lastAction
        )
        task.wait(0.2)
    end
end)

-- ===== Buttons =====
runBtn.MouseButton1Click:Connect(function()
    env.GB_TurboRun = not env.GB_TurboRun
    runBtn.Text = "Auto Collect + Redeem Wave: " .. (env.GB_TurboRun and "ON" or "OFF")
    runBtn.BackgroundColor3 = env.GB_TurboRun and Color3.fromRGB(45, 195, 105) or Color3.fromRGB(70, 160, 110)
    if env.GB_TurboRun then
        waveState = "WAITING"
        currentWaveCollected = 0
        lastActiveTime = os.clock()
        refreshRemotes()
        lastAction = "Enabled — waiting for shapes..."
    else
        waveState = "IDLE"
        lastAction = "Stopped"
    end
end)

speedBtn.MouseButton1Click:Connect(function()
    env.GB_TurboSpeed = (env.GB_TurboSpeed == "Turbo") and "Fast" or "Turbo"
    speedBtn.Text = "Speed: " .. env.GB_TurboSpeed .. " (tap to switch)"
    lastAction = "Speed -> " .. env.GB_TurboSpeed
end)

redeemBtn.MouseButton1Click:Connect(function()
    local ok = tryRedeem(true)
    if ok then
        stats.redeems = stats.redeems + 1
        lastAction = "Manual redeem fired"
    else
        lastAction = "Manual redeem: remote not found"
    end
end)

rescanBtn.MouseButton1Click:Connect(function()
    rescanAll()
    lastWorkspaceScan = 0
    lastAction = "Rescanned. Container=" .. (container and container.Name or "none") .. ", markers=" .. #markers
end)

clearBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

-- Initial
rescanAll()
lastAction = "Ready — stand on ice rink, click Auto Collect + Redeem Wave"

-- ============================================================
-- Adopt Me Christmas 2026 Activity Automation Framework
-- Version: 1.0.0 | December 21, 2026
-- ============================================================

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")

local LP = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G
local now = os.clock

-- Clean up previous instance
if env.AdoptMeFramework and env.AdoptMeFramework.terminate then
    pcall(env.AdoptMeFramework.terminate)
end

-- ============================================================
-- 1. CONFIGURATION
-- ============================================================
local CONFIG = {
    -- Activity intervals (provisional, community-reported)
    MistletoeMimicsInterval = 1800,  -- 30 minutes
    HolidayPixInterval = 1800,       -- 30 minutes
    FrostingFrenzyInterval = 1800,   -- 30 minutes
    IceSkatingRefreshInterval = 86400, -- 24 hours (in-game day)
    SeasonalEncounterInterval = 86400, -- 24 hours
    
    -- Activity priorities (higher = more important)
    Priorities = {
        IceSkating = 10,
        MistletoeMimics = 8,
        HolidayPix = 7,
        FrostingFrenzy = 6,
        PetNeeds = 9,
        SeasonalEncounter = 5,
        PresentGiving = 4,
    },
    
    -- Retry configuration
    MaxRetries = 3,
    RetryCooldown = 30,
    
    -- Navigation
    NavigationTimeout = 60,
    StuckThreshold = 5,
    
    -- UI
    ShowUI = true,
    AutoStart = false,
}

-- ============================================================
-- 2. SHARED UTILITIES
-- ============================================================
local connections = {}
local function track(conn)
    if conn then table.insert(connections, conn) end
    return conn
end

local function disconnectAll()
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    connections = {}
end

local function formatTime(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    return string.format("%d:%02d:%02d", seconds // 3600, (seconds % 3600) // 60, seconds % 60)
end

local function logEvent(level, message)
    local timestamp = os.date("%H:%M:%S")
    local logMsg = string.format("[%s] [%s] %s", timestamp, level, message)
    print(logMsg)
    if env.AdoptMeFramework and env.AdoptMeFramework.logToUI then
        env.AdoptMeFramework.logToUI(logMsg)
    end
end

local function logInfo(msg) logEvent("INFO", msg) end
local function logWarning(msg) logEvent("WARN", msg) end
local function logError(msg) logEvent("ERROR", msg) end

-- ============================================================
-- 3. ENVIRONMENT ADAPTER
-- ============================================================
-- Abstracts game-specific interactions behind documented APIs
-- These are placeholder implementations - actual game integration required

local EnvironmentAdapter = {}
EnvironmentAdapter.__index = EnvironmentAdapter

function EnvironmentAdapter.new()
    local self = setmetatable({}, EnvironmentAdapter)
    self.initialized = false
    return self
end

function EnvironmentAdapter:Initialize()
    logInfo("Environment adapter initialized (synthetic mode)")
    self.initialized = true
    return true
end

-- Navigation
function EnvironmentAdapter:NavigateToPosition(position, timeout)
    logInfo(string.format("Navigating to %s", tostring(position)))
    -- Actual implementation would use PathfindingService or direct movement
    task.wait(2) -- Simulate navigation time
    return true
end

function EnvironmentAdapter:GetCurrentPosition()
    local char = LP.Character
    if char then
        local hrp = char:FindFirstChild("HumanoidRootPart")
        if hrp then return hrp.Position end
    end
    return Vector3.zero
end

-- Activity detection
function EnvironmentAdapter:IsActivityAvailable(activityName)
    -- Synthetic implementation - always available for testing
    return true
end

function EnvironmentAdapter:GetActivityLocation(activityName)
    local locations = {
        IceSkating = Vector3.new(-288, 28, -1626),
        MistletoeMimics = Vector3.new(100, 30, 200),
        HolidayPix = Vector3.new(150, 30, 250),
        FrostingFrenzy = Vector3.new(200, 30, 300),
    }
    return locations[activityName] or Vector3.zero
end

-- Collectibles
function EnvironmentAdapter:FindCollectibles(activityName)
    -- Synthetic implementation
    local collectibles = {}
    if activityName == "IceSkating" then
        for i = 1, 10 do
            collectibles[i] = {
                position = Vector3.new(-288 + i * 10, 28, -1626),
                collected = false,
            }
        end
    end
    return collectibles
end

function EnvironmentAdapter:CollectItem(item)
    logInfo("Collecting item at " .. tostring(item.position))
    task.wait(0.5)
    item.collected = true
    return true
end

-- Pet needs
function EnvironmentAdapter:GetActivePetNeeds()
    -- Synthetic implementation
    return {
        { need = "HUNGRY", pet = "Dog", priority = 1 },
        { need = "THIRSTY", pet = "Cat", priority = 2 },
    }
end

function EnvironmentAdapter:FulfillPetNeed(need)
    logInfo(string.format("Fulfilling %s need for %s", need.need, need.pet))
    task.wait(1)
    return true
end

-- Rewards
function EnvironmentAdapter:RecordReward(activityName, amount)
    logInfo(string.format("Recorded %d Gingerbread from %s", amount, activityName))
    return true
end

-- ============================================================
-- 4. BASE ACTIVITY CONTROLLER
-- ============================================================
local ActivityController = {}
ActivityController.__index = ActivityController

function ActivityController.new(name, adapter)
    local self = setmetatable({}, ActivityController)
    self.name = name
    self.adapter = adapter
    self.state = "IDLE" -- IDLE, RUNNING, PAUSED, COMPLETED, FAILED
    self.progress = 0
    self.result = nil
    self.retries = 0
    self.startTime = nil
    self.lastError = nil
    self.cancellationToken = { cancelled = false }
    return self
end

function ActivityController:IsAvailable()
    return self.adapter:IsActivityAvailable(self.name)
end

function ActivityController:Start()
    if self.state == "RUNNING" then
        logWarning(string.format("%s already running", self.name))
        return false
    end
    
    self.state = "RUNNING"
    self.startTime = now()
    self.progress = 0
    self.result = nil
    self.cancellationToken = { cancelled = false }
    self.retries = 0
    
    logInfo(string.format("%s started", self.name))
    return true
end

function ActivityController:Pause()
    if self.state == "RUNNING" then
        self.state = "PAUSED"
        logInfo(string.format("%s paused", self.name))
        return true
    end
    return false
end

function ActivityController:Resume()
    if self.state == "PAUSED" then
        self.state = "RUNNING"
        logInfo(string.format("%s resumed", self.name))
        return true
    end
    return false
end

function ActivityController:Stop()
    self.state = "IDLE"
    self.cancellationToken.cancelled = true
    logInfo(string.format("%s stopped", self.name))
    return true
end

function ActivityController:GetStatus()
    return self.state
end

function ActivityController:GetProgress()
    return self.progress
end

function ActivityController:GetResult()
    return self.result
end

function ActivityController:Cleanup()
    self:Stop()
    self.progress = 0
    self.result = nil
    self.lastError = nil
end

-- Override in subclasses
function ActivityController:Execute()
    error("Execute() must be implemented by subclass")
end

-- ============================================================
-- 5. ICE SKATING CONTROLLER
-- ============================================================
local IceSkatingController = setmetatable({}, { __index = ActivityController })
IceSkatingController.__index = IceSkatingController

function IceSkatingController.new(adapter)
    local self = ActivityController.new("IceSkating", adapter)
    setmetatable(self, IceSkatingController)
    self.collectibles = {}
    self.collectedCount = 0
    self.totalCount = 160
    self.reward = 0
    return self
end

function IceSkatingController:Execute()
    if not self:Start() then return false end
    
    -- Navigate to ice skating location
    local location = self.adapter:GetActivityLocation("IceSkating")
    if not self.adapter:NavigateToPosition(location, CONFIG.NavigationTimeout) then
        self.state = "FAILED"
        self.lastError = "Failed to navigate to ice skating"
        return false
    end
    
    -- Find collectibles
    self.collectibles = self.adapter:FindCollectibles("IceSkating")
    self.totalCount = #self.collectibles
    
    -- Collect each item
    for i, item in ipairs(self.collectibles) do
        if self.cancellationToken.cancelled then break end
        if self.state ~= "RUNNING" then break end
        
        if not item.collected then
            if self.adapter:NavigateToPosition(item.position, 10) then
                if self.adapter:CollectItem(item) then
                    self.collectedCount = self.collectedCount + 1
                    self.reward = self.collectedCount * 12 -- 12 Gingerbread per piece
                    self.progress = self.collectedCount / self.totalCount
                end
            end
        end
        
        task.wait(0.1) -- Prevent tight loop
    end
    
    -- Record reward
    if self.reward > 0 then
        self.adapter:RecordReward("IceSkating", self.reward)
    end
    
    self.result = {
        collected = self.collectedCount,
        total = self.totalCount,
        reward = self.reward,
    }
    
    self.state = self.collectedCount > 0 and "COMPLETED" or "FAILED"
    return self.state == "COMPLETED"
end

-- ============================================================
-- 6. MISTLETOE MIMICS CONTROLLER
-- ============================================================
local MistletoeMimicsController = setmetatable({}, { __index = ActivityController })
MistletoeMimicsController.__index = MistletoeMimicsController

function MistletoeMimicsController.new(adapter)
    local self = ActivityController.new("MistletoeMimics", adapter)
    setmetatable(self, MistletoeMimicsController)
    self.role = nil -- HIDER or SEEKER
    self.roundTime = 0
    self.reward = 0
    return self
end

function MistletoeMimicsController:Execute()
    if not self:Start() then return false end
    
    -- Navigate to Toy Store
    local location = self.adapter:GetActivityLocation("MistletoeMimics")
    if not self.adapter:NavigateToPosition(location, CONFIG.NavigationTimeout) then
        self.state = "FAILED"
        return false
    end
    
    -- Simulate round (synthetic)
    self.role = math.random() > 0.5 and "HIDER" or "SEEKER"
    logInfo(string.format("Assigned role: %s", self.role))
    
    -- Preparation phase (30 seconds)
    local prepTime = 30
    for i = 1, prepTime do
        if self.cancellationToken.cancelled then break end
        self.progress = i / 210 -- Total round ~210 seconds
        task.wait(1)
    end
    
    -- Main phase (150 seconds for seeker, variable for hider)
    local mainTime = self.role == "SEEKER" and 150 or 120
    for i = 1, mainTime do
        if self.cancellationToken.cancelled then break end
        self.progress = (prepTime + i) / 210
        task.wait(1)
    end
    
    -- Calculate reward (synthetic)
    self.reward = self.role == "HIDER" and 3000 or 2000
    self.adapter:RecordReward("MistletoeMimics", self.reward)
    
    self.result = {
        role = self.role,
        reward = self.reward,
    }
    
    self.state = "COMPLETED"
    return true
end

-- ============================================================
-- 7. HOLIDAY PIX CONTROLLER
-- ============================================================
local HolidayPixController = setmetatable({}, { __index = ActivityController })
HolidayPixController.__index = HolidayPixController

function HolidayPixController.new(adapter)
    local self = ActivityController.new("HolidayPix", adapter)
    setmetatable(self, HolidayPixController)
    self.photosTaken = 0
    self.uniqueSpecies = 0
    self.reward = 0
    return self
end

function HolidayPixController:Execute()
    if not self:Start() then return false end
    
    -- Navigate to Holiday Pix location
    local location = self.adapter:GetActivityLocation("HolidayPix")
    if not self.adapter:NavigateToPosition(location, CONFIG.NavigationTimeout) then
        self.state = "FAILED"
        return false
    end
    
    -- Simulate photography session (2-3 minutes)
    local sessionTime = 150 -- 2.5 minutes
    for i = 1, sessionTime do
        if self.cancellationToken.cancelled then break end
        
        -- Simulate taking photos
        if i % 10 == 0 then
            self.photosTaken = self.photosTaken + 1
            self.uniqueSpecies = math.min(self.photosTaken, 15)
        end
        
        self.progress = i / sessionTime
        task.wait(1)
    end
    
    -- Calculate reward based on unique species
    self.reward = self.uniqueSpecies * 400 -- 400 per species
    self.adapter:RecordReward("HolidayPix", self.reward)
    
    self.result = {
        photos = self.photosTaken,
        species = self.uniqueSpecies,
        reward = self.reward,
    }
    
    self.state = "COMPLETED"
    return true
end

-- ============================================================
-- 8. FROSTING FRENZY CONTROLLER
-- ============================================================
local FrostingFrenzyController = setmetatable({}, { __index = ActivityController })
FrostingFrenzyController.__index = FrostingFrenzyController

function FrostingFrenzyController.new(adapter)
    local self = ActivityController.new("FrostingFrenzy", adapter)
    setmetatable(self, FrostingFrenzyController)
    self.itemsDelivered = 0
    self.totalItems = 0
    self.reward = 0
    return self
end

function FrostingFrenzyController:Execute()
    if not self:Start() then return false end
    
    -- Navigate to Bakery
    local location = self.adapter:GetActivityLocation("FrostingFrenzy")
    if not self.adapter:NavigateToPosition(location, CONFIG.NavigationTimeout) then
        self.state = "FAILED"
        return false
    end
    
    -- Inspection phase (20 seconds)
    logInfo("Inspection phase - memorizing furniture")
    for i = 1, 20 do
        if self.cancellationToken.cancelled then break end
        self.progress = i / 115
        task.wait(1)
    end
    
    -- Execution phase (75 seconds)
    self.totalItems = math.random(10, 20)
    logInfo(string.format("Execution phase - delivering %d items", self.totalItems))
    
    for i = 1, self.totalItems do
        if self.cancellationToken.cancelled then break end
        
        -- Simulate delivery
        self.itemsDelivered = self.itemsDelivered + 1
        self.progress = (20 + i) / 115
        task.wait(3) -- ~3 seconds per delivery
    end
    
    -- Calculate reward
    local efficiency = self.itemsDelivered / self.totalItems
    self.reward = math.floor(5000 * efficiency)
    self.adapter:RecordReward("FrostingFrenzy", self.reward)
    
    self.result = {
        delivered = self.itemsDelivered,
        total = self.totalItems,
        reward = self.reward,
    }
    
    self.state = "COMPLETED"
    return true
end

-- ============================================================
-- 9. PET NEEDS CONTROLLER
-- ============================================================
local PetNeedsController = setmetatable({}, { __index = ActivityController })
PetNeedsController.__index = PetNeedsController

function PetNeedsController.new(adapter)
    local self = ActivityController.new("PetNeeds", adapter)
    setmetatable(self, PetNeedsController)
    self.needsFulfilled = 0
    self.totalNeeds = 0
    self.reward = 0
    return self
end

function PetNeedsController:Execute()
    if not self:Start() then return false end
    
    -- Get active pet needs
    local needs = self.adapter:GetActivePetNeeds()
    self.totalNeeds = #needs
    
    if self.totalNeeds == 0 then
        logInfo("No pet needs to fulfill")
        self.state = "COMPLETED"
        self.result = { fulfilled = 0, reward = 0 }
        return true
    end
    
    -- Fulfill each need
    for i, need in ipairs(needs) do
        if self.cancellationToken.cancelled then break end
        
        logInfo(string.format("Fulfilling %s need for %s", need.need, need.pet))
        
        if self.adapter:FulfillPetNeed(need) then
            self.needsFulfilled = self.needsFulfilled + 1
            self.reward = self.needsFulfilled * 250 -- 250 Gingerbread per need
            self.progress = self.needsFulfilled / self.totalNeeds
        end
        
        task.wait(0.5)
    end
    
    -- Record reward
    if self.reward > 0 then
        self.adapter:RecordReward("PetNeeds", self.reward)
    end
    
    self.result = {
        fulfilled = self.needsFulfilled,
        total = self.totalNeeds,
        reward = self.reward,
    }
    
    self.state = self.needsFulfilled > 0 and "COMPLETED" or "FAILED"
    return self.state == "COMPLETED"
end

-- ============================================================
-- 10. SEASONAL ENCOUNTER CONTROLLER
-- ============================================================
local SeasonalEncounterController = setmetatable({}, { __index = ActivityController })
SeasonalEncounterController.__index = SeasonalEncounterController

function SeasonalEncounterController.new(adapter)
    local self = ActivityController.new("SeasonalEncounter", adapter)
    setmetatable(self, SeasonalEncounterController)
    self.encounterType = nil
    self.reward = 0
    return self
end

function SeasonalEncounterController:Execute()
    if not self:Start() then return false end
    
    -- Select random encounter type
    local encounters = {
        "EzoFlyingSquirrel",
        "ClockworkMouse",
        "TeddyBearFriend",
        "StrawberryHatchlings",
        "SnowshoeHare",
    }
    
    self.encounterType = encounters[math.random(1, #encounters)]
    logInfo(string.format("Seasonal encounter: %s", self.encounterType))
    
    -- Simulate encounter (varies by type)
    local encounterTime = math.random(30, 90)
    for i = 1, encounterTime do
        if self.cancellationToken.cancelled then break end
        self.progress = i / encounterTime
        task.wait(1)
    end
    
    -- Award reward
    self.reward = 500
    self.adapter:RecordReward("SeasonalEncounter", self.reward)
    
    self.result = {
        encounter = self.encounterType,
        reward = self.reward,
    }
    
    self.state = "COMPLETED"
    return true
end

-- ============================================================
-- 11. CENTRAL ACTIVITY SCHEDULER
-- ============================================================
local ActivityScheduler = {}
ActivityScheduler.__index = ActivityScheduler

function ActivityScheduler.new(adapter)
    local self = setmetatable({}, ActivityScheduler)
    self.adapter = adapter
    self.activities = {}
    self.schedule = {}
    self.running = false
    self.currentActivity = nil
    self.cancellationToken = { cancelled = false }
    self.rewardTracker = {
        total = 0,
        byActivity = {},
        startTime = now(),
    }
    return self
end

function ActivityScheduler:RegisterActivity(controller)
    self.activities[controller.name] = controller
    logInfo(string.format("Registered activity: %s", controller.name))
end

function ActivityScheduler:BuildSchedule()
    self.schedule = {}
    
    for name, controller in pairs(self.activities) do
        if controller:IsAvailable() then
            local priority = CONFIG.Priorities[name] or 1
            table.insert(self.schedule, {
                name = name,
                controller = controller,
                priority = priority,
                lastCompleted = 0,
            })
        end
    end
    
    -- Sort by priority (descending)
    table.sort(self.schedule, function(a, b)
        return a.priority > b.priority
    end)
    
    logInfo(string.format("Built schedule with %d activities", #self.schedule))
end

function ActivityScheduler:GetNextActivity()
    local currentTime = now()
    
    for _, entry in ipairs(self.schedule) do
        local interval = self:GetActivityInterval(entry.name)
        local timeSinceLast = currentTime - entry.lastCompleted
        
        if timeSinceLast >= interval then
            return entry
        end
    end
    
    return nil
end

function ActivityScheduler:GetActivityInterval(activityName)
    local intervals = {
        IceSkating = CONFIG.IceSkatingRefreshInterval,
        MistletoeMimics = CONFIG.MistletoeMimicsInterval,
        HolidayPix = CONFIG.HolidayPixInterval,
        FrostingFrenzy = CONFIG.FrostingFrenzyInterval,
        PetNeeds = 300, -- Check every 5 minutes
        SeasonalEncounter = CONFIG.SeasonalEncounterInterval,
    }
    return intervals[activityName] or 3600
end

function ActivityScheduler:Start()
    if self.running then
        logWarning("Scheduler already running")
        return false
    end
    
    self.running = true
    self.cancellationToken = { cancelled = false }
    self:BuildSchedule()
    
    logInfo("Scheduler started")
    
    task.spawn(function()
        while self.running and not self.cancellationToken.cancelled do
            local nextActivity = self:GetNextActivity()
            
            if nextActivity then
                self.currentActivity = nextActivity
                logInfo(string.format("Starting activity: %s", nextActivity.name))
                
                local success = nextActivity.controller:Execute()
                
                if success then
                    nextActivity.lastCompleted = now()
                    local reward = nextActivity.controller:GetResult().reward or 0
                    self.rewardTracker.total = self.rewardTracker.total + reward
                    self.rewardTracker.byActivity[nextActivity.name] = 
                        (self.rewardTracker.byActivity[nextActivity.name] or 0) + reward
                else
                    logWarning(string.format("Activity %s failed", nextActivity.name))
                end
                
                self.currentActivity = nil
            else
                -- No activities ready, wait
                task.wait(10)
            end
            
            task.wait(1)
        end
    end)
    
    return true
end

function ActivityScheduler:Stop()
    self.running = false
    self.cancellationToken.cancelled = true
    
    if self.currentActivity then
        self.currentActivity.controller:Stop()
    end
    
    logInfo("Scheduler stopped")
end

function ActivityScheduler:GetStatus()
    return {
        running = self.running,
        currentActivity = self.currentActivity and self.currentActivity.name or nil,
        totalReward = self.rewardTracker.total,
        activitiesByPriority = self.schedule,
    }
end

function ActivityScheduler:GetRewardStats()
    local elapsed = now() - self.rewardTracker.startTime
    local hourlyRate = elapsed > 0 and (self.rewardTracker.total / elapsed * 3600) or 0
    
    return {
        total = self.rewardTracker.total,
        byActivity = self.rewardTracker.byActivity,
        hourlyRate = hourlyRate,
        elapsedTime = elapsed,
    }
end

-- ============================================================
-- 12. REWARD TRACKER
-- ============================================================
local RewardTracker = {}
RewardTracker.__index = RewardTracker

function RewardTracker.new()
    local self = setmetatable({}, RewardTracker)
    self.records = {}
    self.total = 0
    self.startTime = now()
    return self
end

function RewardTracker:Record(activityName, amount)
    table.insert(self.records, {
        activity = activityName,
        amount = amount,
        timestamp = now(),
    })
    self.total = self.total + amount
end

function RewardTracker:GetTotal()
    return self.total
end

function RewardTracker:GetByActivity()
    local byActivity = {}
    for _, record in ipairs(self.records) do
        byActivity[record.activity] = (byActivity[record.activity] or 0) + record.amount
    end
    return byActivity
end

function RewardTracker:GetHourlyRate()
    local elapsed = now() - self.startTime
    return elapsed > 0 and (self.total / elapsed * 3600) or 0
end

function RewardTracker:Reset()
    self.records = {}
    self.total = 0
    self.startTime = now()
end

-- ============================================================
-- 13. UI SYSTEM
-- ============================================================
local UI = {}

function UI.Create(adapter, scheduler)
    local parent = LP:FindFirstChild("PlayerGui") or game:GetService("CoreGui")
    if not parent then
        logError("No GUI parent found")
        return nil
    end
    
    -- Clean up existing UI
    pcall(function()
        local old = parent:FindFirstChild("AdoptMeFrameworkUI")
        if old then old:Destroy() end
    end)
    
    local COLORS = {
        background = Color3.fromRGB(15, 17, 26),
        panel = Color3.fromRGB(23, 26, 39),
        panel2 = Color3.fromRGB(31, 35, 51),
        stroke = Color3.fromRGB(55, 64, 88),
        text = Color3.fromRGB(238, 241, 250),
        muted = Color3.fromRGB(150, 160, 183),
        accent = Color3.fromRGB(111, 142, 255),
        green = Color3.fromRGB(67, 190, 133),
        red = Color3.fromRGB(230, 90, 102),
        amber = Color3.fromRGB(235, 177, 75),
    }
    
    local function make(className, properties, parent_)
        local inst = Instance.new(className)
        for k, v in pairs(properties or {}) do inst[k] = v end
        inst.Parent = parent_
        return inst
    end
    
    local function round(inst, radius)
        make("UICorner", { CornerRadius = UDim.new(0, radius or 10) }, inst)
    end
    
    local function outline(inst, color, thickness)
        make("UIStroke", { Color = color or COLORS.stroke, Thickness = thickness or 1 }, inst)
    end
    
    local gui = make("ScreenGui", {
        Name = "AdoptMeFrameworkUI",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 1000,
    }, parent)
    
    local main = make("Frame", {
        Position = UDim2.new(0.5, -200, 0, 60),
        Size = UDim2.new(0, 400, 0, 600),
        BackgroundColor3 = COLORS.background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, gui)
    round(main, 16)
    outline(main, COLORS.stroke, 1.2)
    
    -- Title bar
    local titleBar = make("Frame", {
        Size = UDim2.new(1, 0, 0, 50),
        BackgroundColor3 = COLORS.panel,
    }, main)
    
    make("TextLabel", {
        Position = UDim2.new(0, 16, 0, 8),
        Size = UDim2.new(1, -100, 0, 34),
        BackgroundTransparency = 1,
        Text = "Adopt Me Christmas 2026",
        TextColor3 = COLORS.text,
        TextSize = 16,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, titleBar)
    
    -- Close button
    local closeBtn = make("TextButton", {
        Position = UDim2.new(1, -44, 0, 10),
        Size = UDim2.new(0, 34, 0, 30),
        BackgroundColor3 = COLORS.red,
        Text = "×",
        TextColor3 = COLORS.text,
        TextSize = 20,
        Font = Enum.Font.GothamBold,
    }, titleBar)
    round(closeBtn, 8)
    
    -- Content area
    local content = make("ScrollingFrame", {
        Position = UDim2.new(0, 14, 0, 58),
        Size = UDim2.new(1, -28, 1, -72),
        BackgroundTransparency = 1,
        ScrollBarThickness = 4,
        CanvasSize = UDim2.new(0, 0, 0, 1200),
    }, main)
    
    -- Status card
    local statusCard = make("Frame", {
        Position = UDim2.new(0, 0, 0, 0),
        Size = UDim2.new(1, 0, 0, 70),
        BackgroundColor3 = COLORS.panel,
    }, content)
    round(statusCard, 12)
    outline(statusCard, COLORS.stroke, 1)
    
    local statusLabel = make("TextLabel", {
        Position = UDim2.new(0, 16, 0, 12),
        Size = UDim2.new(1, -32, 0, 22),
        BackgroundTransparency = 1,
        Text = "IDLE",
        TextColor3 = COLORS.text,
        TextSize = 14,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, statusCard)
    
    local currentActivityLabel = make("TextLabel", {
        Position = UDim2.new(0, 16, 0, 38),
        Size = UDim2.new(1, -32, 0, 20),
        BackgroundTransparency = 1,
        Text = "No activity running",
        TextColor3 = COLORS.muted,
        TextSize = 11,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, statusCard)
    
    -- Reward stats
    local rewardCard = make("Frame", {
        Position = UDim2.new(0, 0, 0, 80),
        Size = UDim2.new(1, 0, 0, 60),
        BackgroundColor3 = COLORS.panel,
    }, content)
    round(rewardCard, 12)
    outline(rewardCard, COLORS.stroke, 1)
    
    local totalRewardLabel = make("TextLabel", {
        Position = UDim2.new(0, 16, 0, 12),
        Size = UDim2.new(0.5, -20, 0, 18),
        BackgroundTransparency = 1,
        Text = "Total: 0",
        TextColor3 = COLORS.green,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, rewardCard)
    
    local hourlyRateLabel = make("TextLabel", {
        Position = UDim2.new(0.5, 4, 0, 12),
        Size = UDim2.new(0.5, -20, 0, 18),
        BackgroundTransparency = 1,
        Text = "Rate: 0/hr",
        TextColor3 = COLORS.accent,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, rewardCard)
    
    -- Control buttons
    local startBtn = make("TextButton", {
        Position = UDim2.new(0, 0, 0, 150),
        Size = UDim2.new(0.5, -4, 0, 44),
        BackgroundColor3 = COLORS.green,
        Text = "START ALL",
        TextColor3 = COLORS.text,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
    }, content)
    round(startBtn, 10)
    
    local stopBtn = make("TextButton", {
        Position = UDim2.new(0.5, 4, 0, 150),
        Size = UDim2.new(0.5, -4, 0, 44),
        BackgroundColor3 = COLORS.red,
        Text = "STOP ALL",
        TextColor3 = COLORS.text,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
    }, content)
    round(stopBtn, 10)
    
    -- Activity list
    local activityListLabel = make("TextLabel", {
        Position = UDim2.new(0, 0, 0, 204),
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = "ACTIVITIES",
        TextColor3 = COLORS.muted,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, content)
    
    local activityList = make("Frame", {
        Position = UDim2.new(0, 0, 0, 228),
        Size = UDim2.new(1, 0, 0, 400),
        BackgroundColor3 = COLORS.panel,
    }, content)
    round(activityList, 12)
    outline(activityList, COLORS.stroke, 1)
    
    -- Log console
    local logLabel = make("TextLabel", {
        Position = UDim2.new(0, 0, 0, 638),
        Size = UDim2.new(1, 0, 0, 20),
        BackgroundTransparency = 1,
        Text = "DEBUG LOG",
        TextColor3 = COLORS.muted,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, content)
    
    local logConsole = make("ScrollingFrame", {
        Position = UDim2.new(0, 0, 0, 662),
        Size = UDim2.new(1, 0, 0, 200),
        BackgroundColor3 = COLORS.panel,
        ScrollBarThickness = 4,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, content)
    round(logConsole, 12)
    outline(logConsole, COLORS.stroke, 1)
    
    local logText = make("TextLabel", {
        Position = UDim2.new(0, 12, 0, 12),
        Size = UDim2.new(1, -24, 1, -24),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = COLORS.text,
        TextSize = 10,
        Font = Enum.Font.Code,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true,
    }, logConsole)
    
    local logEntries = {}
    local MAX_LOG = 50
    
    local function appendLog(msg)
        table.insert(logEntries, 1, msg)
        while #logEntries > MAX_LOG do
            table.remove(logEntries)
        end
        logText.Text = table.concat(logEntries, "\n")
    end
    
    -- UI update function
    local function updateUI()
        local status = scheduler:GetStatus()
        local rewards = scheduler:GetRewardStats()
        
        statusLabel.Text = status.running and "RUNNING" or "IDLE"
        statusLabel.TextColor3 = status.running and COLORS.green or COLORS.amber
        
        currentActivityLabel.Text = status.currentActivity 
            and string.format("Current: %s", status.currentActivity)
            or "No activity running"
        
        totalRewardLabel.Text = string.format("Total: %d", rewards.total)
        hourlyRateLabel.Text = string.format("Rate: %d/hr", math.floor(rewards.hourlyRate))
    end
    
    -- Button connections
    startBtn.MouseButton1Click:Connect(function()
        scheduler:Start()
        appendLog("[UI] Started all activities")
    end)
    
    stopBtn.MouseButton1Click:Connect(function()
        scheduler:Stop()
        appendLog("[UI] Stopped all activities")
    end)
    
    closeBtn.MouseButton1Click:Connect(function()
        if env.AdoptMeFramework then
            env.AdoptMeFramework.terminate()
        end
    end)
    
    -- Periodic UI update
    track(RunService.Heartbeat:Connect(function()
        updateUI()
    end))
    
    return {
        gui = gui,
        appendLog = appendLog,
        updateUI = updateUI,
    }
end

-- ============================================================
-- 14. MAIN FRAMEWORK
-- ============================================================
local Framework = {}

function Framework.Initialize()
    logInfo("Initializing Adopt Me Christmas 2026 Framework")
    
    -- Create environment adapter
    local adapter = EnvironmentAdapter.new()
    adapter:Initialize()
    
    -- Create activity controllers
    local iceSkating = IceSkatingController.new(adapter)
    local mistletoeMimics = MistletoeMimicsController.new(adapter)
    local holidayPix = HolidayPixController.new(adapter)
    local frostingFrenzy = FrostingFrenzyController.new(adapter)
    local petNeeds = PetNeedsController.new(adapter)
    local seasonalEncounter = SeasonalEncounterController.new(adapter)
    
    -- Create scheduler
    local scheduler = ActivityScheduler.new(adapter)
    scheduler:RegisterActivity(iceSkating)
    scheduler:RegisterActivity(mistletoeMimics)
    scheduler:RegisterActivity(holidayPix)
    scheduler:RegisterActivity(frostingFrenzy)
    scheduler:RegisterActivity(petNeeds)
    scheduler:RegisterActivity(seasonalEncounter)
    
    -- Create UI
    local ui = UI.Create(adapter, scheduler)
    
    -- Expose log function
    env.AdoptMeFramework = {
        terminate = function()
            scheduler:Stop()
            disconnectAll()
            if ui and ui.gui then
                pcall(function() ui.gui:Destroy() end)
            end
            env.AdoptMeFramework = nil
            logInfo("Framework terminated")
        end,
        logToUI = ui and ui.appendLog or function() end,
        scheduler = scheduler,
        adapter = adapter,
    }
    
    if ui then
        ui.appendLog("[Framework] Initialized successfully")
    end
    
    logInfo("Framework initialized")
    
    -- Auto-start if configured
    if CONFIG.AutoStart then
        task.wait(2)
        scheduler:Start()
    end
    
    return env.AdoptMeFramework
end

-- Initialize framework
return Framework.Initialize()

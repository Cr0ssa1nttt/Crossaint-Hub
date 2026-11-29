-- CROSSAINT MM2 JOINER v2.1
-- Updated: redesigned GUI, Lucide icons, logo (rbxassetid://133732828241667), pill toggles, worker bar

local function geniter(f, s, c)
    if type(f) ~= "function" then
        local mt = getmetatable(f)
        if type(mt) == "table" and mt.__iter then
            f, s, c = mt.__iter(f)
        elseif type(f) == "table" then
            f, s, c = next, f, nil
        end
    end

    return function()
        local r = table.pack(f(s, c))
        if r[1] == nil then return false end
        c = r[1]
        return true, table.unpack(r, 1, r.n)
    end
end

if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Players           = game:GetService("Players")
local TeleportService   = game:GetService("TeleportService")
local HttpService       = game:GetService("HttpService")
local UserInputService  = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CoreGui           = game:GetService("CoreGui")
local ContentProvider   = game:GetService("ContentProvider")

-- ── API base ──────────────────────────────────────────────────────────────────
-- Project Velo — Cloudflare Worker URL
-- Replace YOUR_SUBDOMAIN with your actual workers.dev subdomain
-- or set getgenv().MM2_AJ_API_BASE before running to override
local CF_WORKER_URL = "https://crossaint-hub-25.velohubmm2.workers.dev"

if not getgenv().MM2_AJ_API_BASE then
    getgenv().MM2_AJ_API_BASE = CF_WORKER_URL
end

local API_BASE        = getgenv().MM2_AJ_API_BASE
local URL_STATUS      = API_BASE .. "/mm2-client2-status"
local URL_COMPLETE    = API_BASE .. "/complete-hit"
local URL_LEFT        = API_BASE .. "/player-left"
local URL_PATCH       = API_BASE .. "/patch-embed"
local JOINER_KEY      = "congrats-youre-a-fucking-nolife-weirdo-for-decoding-this-xd-get-a-life-please-go-outside"

local LocalPlayer = Players.LocalPlayer
local Name        = LocalPlayer.Name

-- ── JobId capture ─────────────────────────────────────────────────────────────
local function captureJobId()
    local ok, result = pcall(gethiddenproperty, game, "JobId")
    if ok and type(result) == "string" and result ~= "" and result ~= "00000000-0000-0000-0000-000000000000" then
        return result
    end

    local ok2, result2 = pcall(getproperties, game)
    if ok2 and result2 and type(result2.JobId) == "string" and result2.JobId ~= "" then
        return result2.JobId
    end

    return game.JobId
end

getgenv().JOBID = captureJobId()

print("[CROSSAINT] Waiting for JobID...")
while not getgenv().JOBID do task.wait() end

local JOBID = getgenv().JOBID
print("[CROSSAINT] JobId: " .. JOBID)
print("[CROSSAINT] game.JobId: " .. game.JobId)

-- ── UI button fire helper ─────────────────────────────────────────────────────
local BUTTON_EVENTS = { "MouseButton1Click", "MouseButton1Down", "Activated" }

local function fireButton(btn)
    if not btn then return end

    for _, evName in pairs(BUTTON_EVENTS) do
        local ev = btn[evName]
        if ev then
            local iter = geniter(pairs(getconnections(ev)))
            local ok, _, conn = iter()
            while ok do
                pcall(function() conn.Function() end)
                ok, _, conn = iter()
            end
        end
    end
end

-- ── preload remotes ───────────────────────────────────────────────────────────
task.spawn(function()
    local remotes = {}
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if d:IsA("RemoteFunction") or d:IsA("RemoteEvent") then
            table.insert(remotes, d)
        end
    end
    pcall(ContentProvider.PreloadAsync, ContentProvider, remotes)
end)

-- ── bypass mobile device select / lobby ───────────────────────────────────────
task.spawn(function()
    repeat
        task.wait(1)
        pcall(function()
            fireButton(LocalPlayer.PlayerGui.DeviceSelect.Container.Phone.Button)
        end)
        pcall(function()
            fireButton(LocalPlayer.PlayerGui.Join.Friends.Play)
        end)
    until LocalPlayer.PlayerGui:FindFirstChild("MainGUI")
end)

-- ── MM2 trade module hook ─────────────────────────────────────────────────────
-- hooks UpdateTrade to capture LastOffer value for AcceptTrade calls
local OriginalUpdateTrade = nil
_G.LastOffer = nil

local function hookTradeModule()
    local ok, TradeModule = pcall(function()
        return require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("TradeModule"))
    end)

    if not ok or not TradeModule then return false end
    if type(TradeModule.UpdateTrade) ~= "function" then return false end

    OriginalUpdateTrade = TradeModule.UpdateTrade
    TradeModule.UpdateTrade = function(data)
        pcall(function()
            if type(data) == "table" and data.LastOffer ~= nil then
                _G.LastOffer = data.LastOffer
                print("[CROSSAINT] UpdateTrade hook → LastOffer =", tostring(data.LastOffer))
            end
        end)
        return OriginalUpdateTrade(data)
    end

    return true
end

hookTradeModule()

local function getLastOffer()
    return _G.LastOffer
end

-- ── MM2 trade remote setup ────────────────────────────────────────────────────
local Trade = ReplicatedStorage:WaitForChild("Trade", 15)
if not Trade then
    warn("[CROSSAINT] Trade folder not found — wrong game?")
    return
end

local inTrade    = false  -- StartTrade fired
local tradeDone  = false  -- DeclineTrade or AcceptTrade(true) fired
local acceptDone = false  -- AcceptTrade response received

-- auto-accept incoming trade requests from sender
local SendRequest = Trade:FindFirstChild("SendRequest")
if SendRequest then
    SendRequest.OnClientInvoke = newcclosure(function()
        pcall(function() Trade.AcceptRequest:FireServer() end)
        return true
    end)
end

-- track trade state via RemoteEvents
local StartTrade   = Trade:FindFirstChild("StartTrade")
local DeclineTrade = Trade:FindFirstChild("DeclineTrade")
local AcceptTrade  = Trade:FindFirstChild("AcceptTrade")
local UpdateTrade2 = Trade:FindFirstChild("UpdateTrade")

if StartTrade then
    StartTrade.OnClientEvent:Connect(function()
        inTrade   = true
        tradeDone = false
        acceptDone = false
        print("[CROSSAINT] StartTrade received")
    end)
end

if DeclineTrade then
    DeclineTrade.OnClientEvent:Connect(function()
        inTrade   = false
        tradeDone = true
        print("[CROSSAINT] DeclineTrade received")
    end)
end

if AcceptTrade then
    AcceptTrade.OnClientEvent:Connect(function(completed)
        acceptDone = true
        if completed then
            inTrade   = false
            tradeDone = true
            print("[CROSSAINT] AcceptTrade: trade completed ✓")
        else
            print("[CROSSAINT] AcceptTrade: mid-accept")
        end
    end)
end

if UpdateTrade2 then
    UpdateTrade2.OnClientEvent:Connect(function(data)
        if type(data) == "table" and data.LastOffer ~= nil then
            _G.LastOffer = data.LastOffer
            print("[CROSSAINT] Remote UpdateTrade → LastOffer =", tostring(data.LastOffer))
        end
    end)
end

-- ── trade accept loop ─────────────────────────────────────────────────────────
-- runs independently — fires AcceptTrade when trade is open and offer is stable
task.spawn(function()
    while true do
        task.wait(0.2)

        if not inTrade then continue end

        local offerStart = nil
        local lastSeen   = nil
        local deadline   = tick() + 9  -- 9s max wait for offer

        while inTrade and tick() < deadline do
            if tradeDone then break end

            local offer = getLastOffer()
            if offer and offer ~= 0 then
                if offer ~= lastSeen then
                    lastSeen   = offer
                    offerStart = tick()
                elseif offerStart and tick() - offerStart >= 0.8 then
                    -- offer stable for 0.8s — accept
                    break
                end
            end

            task.wait(0.05)
        end

        if tradeDone then continue end
        if not inTrade then continue end

        local finalOffer = getLastOffer() or 0

        acceptDone = false
        tradeDone  = false

        pcall(function()
            Trade.AcceptTrade:FireServer(game.PlaceId * 3, finalOffer)
            print("[CROSSAINT] AcceptTrade fired — offer:", tostring(finalOffer))
        end)

        -- wait for server response (up to 10s)
        local deadline2 = tick() + 10
        while not acceptDone and not tradeDone and tick() < deadline2 do
            task.wait(0.05)
        end

        if acceptDone then
            print("[CROSSAINT] Accept registered ✓")
        end
    end
end)

-- ── trade status poll loop ────────────────────────────────────────────────────
-- handles auto-accept of incoming requests (GetTradeStatus)
task.spawn(function()
    while true do
        local status = Trade.GetTradeStatus:InvokeServer()

        if status == "StartTrade" then
            -- trade is open but we haven't accepted offer yet — wait or decline stale
            local wait = 0
            while true do
                wait += task.wait(0.1)
                if wait >= 7 then
                    Trade.DeclineTrade:FireServer()
                    print("[CROSSAINT] Stale trade declined")
                    break
                elseif Trade.GetTradeStatus:InvokeServer() ~= "StartTrade" then
                    break
                end
            end
        elseif status == "ReceivingRequest" then
            Trade.AcceptRequest:FireServer()
            print("[CROSSAINT] Auto-accepted incoming request")
        end

        task.wait(0.1)
    end
end)

-- ── http helpers ──────────────────────────────────────────────────────────────
local request_ = (syn and syn.request) or (fluxus and fluxus.request) or http_request or request

-- last error reason for the status label
local lastHttpErr = "none"

local function httpGet(url)
    if not request_ then
        lastHttpErr = "no http func"
        return nil
    end
    local ok, result = pcall(request_, {
        Url     = url,
        Method  = "GET",
        Headers = { ["X-Roblox-Key"] = JOINER_KEY },
    })
    if not ok then
        lastHttpErr = "req error: " .. tostring(result):sub(1, 40)
        return nil
    end
    if not result then
        lastHttpErr = "nil result"
        return nil
    end
    local sc = tonumber(result.StatusCode or result.status or 0) or 0
    if sc == 403 then
        lastHttpErr = "403 auth fail (key wrong?)"
        return nil
    end
    if sc == 0 and not result.Body then
        lastHttpErr = "no body / timeout"
        return nil
    end
    local ok2, data = pcall(HttpService.JSONDecode, HttpService, result.Body or "")
    if not ok2 then
        lastHttpErr = "bad JSON (HTTP " .. sc .. ")"
        return nil
    end
    lastHttpErr = "ok"
    return data
end

local function httpPost(url, body)
    if not request_ then return nil end
    local ok, result = pcall(request_, {
        Url     = url,
        Method  = "POST",
        Headers = {
            ["X-Roblox-Key"]  = JOINER_KEY,
            ["Content-Type"]  = "application/json",
        },
        Body = HttpService:JSONEncode(body),
    })
    if not ok or not result or not result.Body then return nil end
    local ok2, data = pcall(HttpService.JSONDecode, HttpService, result.Body)
    return ok2 and data or nil
end

local function isPlayerInServer(username)
    if not username or username == "" then return false end
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Name == username then return true end
    end
    return false
end

local function teleportTo(place_id, job_id)
    local pid = tonumber(place_id)
    if not pid then return "failed" end

    _voluntaryTeleport = true
    pcall(function() TeleportService:TeleportCancel() end)
    task.wait(0.2)

    for i = 1, 20 do
        local prevJob = game.JobId
        local ok = pcall(function()
            TeleportService:TeleportToPlaceInstance(pid, job_id, LocalPlayer)
        end)

        if not ok then
            _voluntaryTeleport = false
            return "unavailable"
        end

        task.wait(4)

        if game.JobId ~= prevJob then
            return "success"
        end

        if i < 20 then task.wait(1) end
    end

    _voluntaryTeleport = false
    return "failed"
end

-- ── hit state ─────────────────────────────────────────────────────────────────
local currentHitId   = nil
local watchStartedAt = nil
local senderSeen     = false

local function resetHitState()
    currentHitId   = nil
    watchStartedAt = nil
    senderSeen     = false
end

local function notifyLeft()
    httpPost(URL_LEFT, { username = Name })
end

local function completeHit(hit_id, silent)
    httpPost(URL_COMPLETE, {
        hit_id    = hit_id,
        username  = Name,
        game_type = "mm2",
    })
    resetHitState()
    if not silent then
        -- addHit() is called by the caller when it wants to count
    end
end

-- Tells the worker to PATCH the Discord embed with a joiner status label.
-- The worker looks up the stored webhook URLs + message IDs for this receiver
-- and fires a Discord PATCH on each one.
local function patchEmbed(joiner_status)
    task.spawn(function()
        pcall(httpPost, URL_PATCH, {
            username      = Name,
            joiner_status = joiner_status,
        })
    end)
end

-- ── feature toggles ──────────────────────────────────────────────────────────
local antiAfkEnabled       = true
local autoReconnectEnabled = true
local _voluntaryTeleport   = false   -- set true before intentional teleports

-- ── anti-idle ─────────────────────────────────────────────────────────────────
task.spawn(function()
    local VU = game:GetService("VirtualUser")
    LocalPlayer.Idled:Connect(function()
        if not antiAfkEnabled then return end
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end)
    pcall(function() VU:CaptureController() end)

    while true do
        task.wait(60)
        if antiAfkEnabled then
            pcall(function()
                VU:Button1Down(Vector2.new(), CFrame.new())
                task.wait(0.1)
                VU:Button1Up(Vector2.new(), CFrame.new())
            end)
        end
    end
end)

-- ── notify worker + auto-reconnect ───────────────────────────────────────────
local function onLocalPlayerLeft()
    pcall(notifyLeft)
    if autoReconnectEnabled and not _voluntaryTeleport then
        task.wait(2)
        pcall(function()
            TeleportService:Teleport(game.PlaceId, LocalPlayer)
        end)
    end
end

LocalPlayer.AncestryChanged:Connect(function()
    if not LocalPlayer:IsDescendantOf(game) then
        onLocalPlayerLeft()
    end
end)

game:GetService("Players").PlayerRemoving:Connect(function(p)
    if p == LocalPlayer then
        onLocalPlayerLeft()
    end
end)

-- ── GUI setup ─────────────────────────────────────────────────────────────────
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name           = "CrossaintMM2Joiner"
ScreenGui.ResetOnSpawn   = false
ScreenGui.DisplayOrder   = 99999
pcall(function() ScreenGui.Parent = CoreGui end)
if not ScreenGui.Parent then
    ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")
end

-- ── colour palette ────────────────────────────────────────────────────────────
local C = {
    bg       = Color3.fromRGB(12,  13,  26),
    header   = Color3.fromRGB(15,  17,  34),
    muted    = Color3.fromRGB(28,  31,  60),
    border   = Color3.fromRGB(30,  35,  64),
    accent   = Color3.fromRGB(75, 130, 250),
    dimText  = Color3.fromRGB(100,105,160),
    white    = Color3.fromRGB(212,216,245),
    green    = Color3.fromRGB(52, 211,153),
    yellow   = Color3.fromRGB(251,191, 36),
    red      = Color3.fromRGB(248,113,113),
    cyan     = Color3.fromRGB(103,232,249),
    purple   = Color3.fromRGB(167,139,250),
}

-- ── root frame ────────────────────────────────────────────────────────────────
local W, H = 290, 268
local Frame = Instance.new("Frame")
Frame.Size             = UDim2.new(0, W, 0, H)
Frame.Position         = UDim2.new(0, 10, 0, 10)
Frame.BackgroundColor3 = C.bg
Frame.BorderSizePixel  = 0
Frame.ClipsDescendants = true
Frame.Parent           = ScreenGui
Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 12)
local outerStroke = Instance.new("UIStroke", Frame)
outerStroke.Color     = C.border
outerStroke.Thickness = 1

-- top-edge accent glow
local accentLine = Instance.new("Frame", Frame)
accentLine.Size             = UDim2.new(0.6, 0, 0, 1)
accentLine.Position         = UDim2.new(0.2, 0, 0, 0)
accentLine.BackgroundColor3 = C.accent
accentLine.BorderSizePixel  = 0
accentLine.ZIndex           = 10

-- ── header ────────────────────────────────────────────────────────────────────
local Header = Instance.new("Frame")
Header.Size             = UDim2.new(1, 0, 0, 38)
Header.Position         = UDim2.new(0, 0, 0, 0)
Header.BackgroundColor3 = C.header
Header.BorderSizePixel  = 0
Header.Parent           = Frame
Instance.new("UICorner", Header).CornerRadius = UDim.new(0, 12)
local hFix = Instance.new("Frame", Header)
hFix.Size             = UDim2.new(1, 0, 0, 12)
hFix.Position         = UDim2.new(0, 0, 1, -12)
hFix.BackgroundColor3 = C.header
hFix.BorderSizePixel  = 0

-- ── logo image (replace LOGO_ASSET_ID with your uploaded rbxassetid) ──────────
local LOGO_ASSET_ID = "rbxassetid://133732828241667"

local Logo = Instance.new("ImageLabel", Header)
Logo.Size                  = UDim2.new(0, 32, 0, 32)
Logo.Position              = UDim2.new(0, 6, 0.5, -16)
Logo.BackgroundTransparency = 1
Logo.Image                 = LOGO_ASSET_ID
Logo.ScaleType             = Enum.ScaleType.Fit
Logo.ImageColor3           = Color3.new(1, 1, 1)
-- glow behind logo
local logoGlow = Instance.new("Frame", Header)
logoGlow.Size             = UDim2.new(0, 32, 0, 32)
logoGlow.Position         = UDim2.new(0, 6, 0.5, -16)
logoGlow.BackgroundColor3 = C.accent
logoGlow.BorderSizePixel  = 0
logoGlow.ZIndex           = Logo.ZIndex - 1
Instance.new("UICorner", logoGlow).CornerRadius = UDim.new(1, 0)
local glowStroke = Instance.new("UIStroke", logoGlow)
glowStroke.Color = C.accent; glowStroke.Thickness = 3
glowStroke.Transparency = 0.6

-- title + sub (shifted right to fit 32px logo)
local lblTitle = Instance.new("TextLabel", Header)
lblTitle.Size = UDim2.new(0,150,0,15); lblTitle.Position = UDim2.new(0,46,0,7)
lblTitle.BackgroundTransparency = 1; lblTitle.Text = "CROSSAINT JOINER"
lblTitle.Font = Enum.Font.GothamBold; lblTitle.TextSize = 11
lblTitle.TextColor3 = C.white; lblTitle.TextXAlignment = Enum.TextXAlignment.Left

local lblSub = Instance.new("TextLabel", Header)
lblSub.Size = UDim2.new(0,150,0,13); lblSub.Position = UDim2.new(0,46,0,21)
lblSub.BackgroundTransparency = 1; lblSub.Text = "MM2 Auto-Hit System"
lblSub.Font = Enum.Font.Gotham; lblSub.TextSize = 9
lblSub.TextColor3 = C.dimText; lblSub.TextXAlignment = Enum.TextXAlignment.Left

-- version badge
local badge = Instance.new("Frame", Header)
badge.Size = UDim2.new(0,24,0,16); badge.Position = UDim2.new(1,-34,0.5,-8)
badge.BackgroundColor3 = Color3.fromRGB(18,25,65); badge.BorderSizePixel = 0
Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 20)
local badgeStroke = Instance.new("UIStroke", badge)
badgeStroke.Color = Color3.fromRGB(50,80,160); badgeStroke.Thickness = 1
local badgeLbl = Instance.new("TextLabel", badge)
badgeLbl.Size = UDim2.new(1,0,1,0); badgeLbl.BackgroundTransparency = 1
badgeLbl.Text = "v2"; badgeLbl.Font = Enum.Font.GothamBold; badgeLbl.TextSize = 9
badgeLbl.TextColor3 = C.accent; badgeLbl.TextXAlignment = Enum.TextXAlignment.Center

-- ── helpers ───────────────────────────────────────────────────────────────────
local function newLabel(parent, text, x, y, w, h, font, size, color, alignX)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(0, w, 0, h); l.Position = UDim2.new(0, x, 0, y)
    l.BackgroundTransparency = 1; l.Text = text
    l.Font = font or Enum.Font.Gotham; l.TextSize = size or 11
    l.TextColor3 = color or C.white
    l.TextXAlignment = alignX or Enum.TextXAlignment.Left
    l.TextTruncate = Enum.TextTruncate.AtEnd; l.Parent = parent
    return l
end

local function sep(y)
    local d = Instance.new("Frame", Frame)
    d.Size = UDim2.new(1,-28,0,1); d.Position = UDim2.new(0,14,0,y)
    d.BackgroundColor3 = C.border; d.BorderSizePixel = 0
end

-- ── user row ──────────────────────────────────────────────────────────────────
local Y = 42
newLabel(Frame, "◉", 14, Y, 18, 22, Enum.Font.Gotham, 12, C.dimText)
newLabel(Frame, "USER", 32, Y, 50, 22, Enum.Font.GothamBold, 9, C.dimText)
newLabel(Frame, Name, 86, Y, W - 100, 22, Enum.Font.GothamBold, 11, C.white)

-- ── status pill ───────────────────────────────────────────────────────────────
sep(66)
local statusPill = Instance.new("Frame", Frame)
statusPill.Size = UDim2.new(1,-28,0,30); statusPill.Position = UDim2.new(0,14,0,70)
statusPill.BackgroundColor3 = Color3.fromRGB(14,36,26); statusPill.BorderSizePixel = 0
Instance.new("UICorner", statusPill).CornerRadius = UDim.new(0, 20)
local pillStroke = Instance.new("UIStroke", statusPill)
pillStroke.Color = Color3.fromRGB(30,80,55); pillStroke.Thickness = 1

local statusDot = Instance.new("Frame", statusPill)
statusDot.Size = UDim2.new(0,8,0,8); statusDot.Position = UDim2.new(0,10,0.5,-4)
statusDot.BackgroundColor3 = C.green; statusDot.BorderSizePixel = 0
Instance.new("UICorner", statusDot).CornerRadius = UDim.new(1,0)

local lblStatus = newLabel(statusPill, "Starting...", 26, 0, W - 60, 30,
    Enum.Font.GothamBold, 12, C.green)

-- ── sender + action rows ──────────────────────────────────────────────────────
sep(103)
newLabel(Frame, "◎", 14, 107, 18, 22, Enum.Font.Gotham, 12, C.dimText)
newLabel(Frame, "SENDER", 32, 107, 50, 22, Enum.Font.GothamBold, 9, C.dimText)
local lblSender = newLabel(Frame, "—", 86, 107, W - 100, 22, Enum.Font.Gotham, 11, C.dimText)

newLabel(Frame, "◈", 14, 129, 18, 22, Enum.Font.Gotham, 12, C.dimText)
newLabel(Frame, "ACTION", 32, 129, 50, 22, Enum.Font.GothamBold, 9, C.dimText)
local lblAction = newLabel(Frame, "—", 86, 129, W - 100, 22, Enum.Font.Gotham, 11, C.cyan)

-- ── stat chips ────────────────────────────────────────────────────────────────
sep(153)

local chipW = math.floor((W - 28 - 7) / 2)

local function makeChip(x, iconTxt, lbl)
    local chip = Instance.new("Frame", Frame)
    chip.Size = UDim2.new(0, chipW, 0, 42); chip.Position = UDim2.new(0, x, 0, 157)
    chip.BackgroundColor3 = C.muted; chip.BorderSizePixel = 0
    Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 8)
    newLabel(chip, iconTxt .. " " .. lbl, 8, 4, chipW - 10, 11,
        Enum.Font.GothamBold, 8, C.dimText)
    return newLabel(chip, "—", 8, 17, chipW - 10, 20, Enum.Font.GothamBold, 13, C.white)
end

local lblTimer = makeChip(14,            "◷", "UPTIME")
local lblHits  = makeChip(14 + chipW + 7, "✓", "HITS")

-- ── toggle switches ───────────────────────────────────────────────────────────
sep(201)

local function makeToggleSwitch(x, icon, label, getState, onToggle)
    local btn = Instance.new("TextButton", Frame)
    btn.Size = UDim2.new(0, chipW, 0, 36); btn.Position = UDim2.new(0, x, 0, 207)
    btn.BackgroundColor3 = C.muted; btn.BorderSizePixel = 0
    btn.Text = ""; btn.AutoButtonColor = false
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

    local iconL = newLabel(btn, icon, 10, 0, 18, 36, Enum.Font.GothamBold, 13, C.dimText)
    newLabel(btn, label, 28, 0, chipW - 70, 36, Enum.Font.GothamBold, 10, C.white)

    local pill = Instance.new("Frame", btn)
    pill.Size = UDim2.new(0,34,0,18); pill.Position = UDim2.new(1,-44,0.5,-9)
    pill.BackgroundColor3 = C.green; pill.BorderSizePixel = 0
    Instance.new("UICorner", pill).CornerRadius = UDim.new(1,0)

    local knob = Instance.new("Frame", pill)
    knob.Size = UDim2.new(0,14,0,14)
    knob.Position = UDim2.new(1,-16,0.5,-7)
    knob.BackgroundColor3 = Color3.new(1,1,1); knob.BorderSizePixel = 0
    Instance.new("UICorner", knob).CornerRadius = UDim.new(1,0)

    local function refresh()
        local on = getState()
        pill.BackgroundColor3  = on and C.green or Color3.fromRGB(55,58,100)
        knob.Position = on and UDim2.new(1,-16,0.5,-7) or UDim2.new(0,2,0.5,-7)
        btn.BackgroundColor3   = on and Color3.fromRGB(14,36,28) or C.muted
        iconL.TextColor3       = on and C.green or C.dimText
    end
    refresh()

    btn.MouseButton1Click:Connect(function() onToggle(); refresh() end)
end

makeToggleSwitch(14,           "⛉", "Anti-AFK",
    function() return antiAfkEnabled  end,
    function() antiAfkEnabled  = not antiAfkEnabled  end)
makeToggleSwitch(14 + chipW + 7, "↻", "Reconnect",
    function() return autoReconnectEnabled end,
    function() autoReconnectEnabled = not autoReconnectEnabled end)

-- ── worker bar ────────────────────────────────────────────────────────────────
local workerBar = Instance.new("Frame", Frame)
workerBar.Size = UDim2.new(1,0,0,26); workerBar.Position = UDim2.new(0,0,1,-26)
workerBar.BackgroundColor3 = C.header; workerBar.BorderSizePixel = 0

local workerDot = Instance.new("Frame", workerBar)
workerDot.Size = UDim2.new(0,6,0,6); workerDot.Position = UDim2.new(0,12,0.5,-3)
workerDot.BackgroundColor3 = C.dimText; workerDot.BorderSizePixel = 0
Instance.new("UICorner", workerDot).CornerRadius = UDim.new(1,0)

local lblWorkerUrl = newLabel(workerBar, "connecting...", 24, 0, W - 90, 26,
    Enum.Font.Gotham, 9, C.dimText)
local lblWorker = newLabel(workerBar, "—", W - 60, 0, 52, 26,
    Enum.Font.GothamBold, 9, C.dimText, Enum.TextXAlignment.Right)

-- ── hit counter (incremented by completeHit) ─────────────────────────────────
local hitsCompleted = 0

-- ── drag ─────────────────────────────────────────────────────────────────────
local dragging, dragStart, startPos
Frame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging  = true
        dragStart = input.Position
        startPos  = Frame.Position
    end
end)
Frame.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
    or input.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (
        input.UserInputType == Enum.UserInputType.MouseMovement
     or input.UserInputType == Enum.UserInputType.Touch
    ) then
        local delta = input.Position - dragStart
        Frame.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- ── uptime ticker ─────────────────────────────────────────────────────────────
local startTime = tick()
task.spawn(function()
    while true do
        task.wait(1)
        local e = tick() - startTime
        local d = math.floor(e / 86400)
        local h = math.floor(e / 3600 % 24)
        local m = math.floor(e / 60   % 60)
        local s = math.floor(e        % 60)
        if d > 0 then
            lblTimer.Text = string.format("%dd %dh %dm", d, h, m)
        elseif h > 0 then
            lblTimer.Text = string.format("%dh %dm %ds", h, m, s)
        elseif m > 0 then
            lblTimer.Text = string.format("%dm %ds", m, s)
        else
            lblTimer.Text = string.format("%ds", s)
        end
    end
end)

-- ── public setters ────────────────────────────────────────────────────────────
local function setStatus(text, color)
    local col = color or C.white
    lblStatus.Text       = text
    lblStatus.TextColor3 = col
    statusDot.BackgroundColor3 = col
    -- tint the pill bg to match status colour at low opacity
    local r, g, b = col.R, col.G, col.B
    statusPill.BackgroundColor3 = Color3.fromRGB(
        math.floor(r * 255 * 0.08 + 10),
        math.floor(g * 255 * 0.08 + 10),
        math.floor(b * 255 * 0.08 + 10)
    )
    pillStroke.Color = Color3.fromRGB(
        math.floor(r * 255 * 0.25 + 10),
        math.floor(g * 255 * 0.25 + 10),
        math.floor(b * 255 * 0.25 + 10)
    )
end

local function setAction(text)
    lblAction.Text = text or "—"
end

local function setSender(text)
    lblSender.Text = text or "—"
end

local function addHit()
    hitsCompleted = hitsCompleted + 1
    lblHits.Text  = tostring(hitsCompleted)
end

local function setWorker(ok)
    workerDot.BackgroundColor3 = ok and C.green or C.red
    lblWorkerUrl.Text          = API_BASE:gsub("https://", "")
    lblWorker.Text             = ok and "OK" or "DOWN"
    lblWorker.TextColor3       = ok and C.green or C.red
end

-- ── startup connectivity check ────────────────────────────────────────────────
task.spawn(function()
    task.wait(1)
    setStatus("🔌  Connecting...", C.yellow)
    local ping = httpGet(API_BASE .. "/health")
    if ping then
        print("[CROSSAINT] ✅ Worker reachable — hits in queue: " .. tostring(ping.hits or 0))
        setStatus("✅  Worker OK", C.green)
        setWorker(true)
    else
        warn("[CROSSAINT] ❌ Worker unreachable — " .. lastHttpErr)
        setStatus("❌  " .. lastHttpErr, C.red)
        setWorker(false)
    end
    task.wait(1.5)
end)

-- ── main poll loop ────────────────────────────────────────────────────────────
task.spawn(function()
    task.wait(3.5)   -- give the connectivity check a moment first
    setStatus("🔍 Polling...", Color3.fromRGB(180, 180, 220))

    while true do
        task.wait(1)

        local statusUrl = URL_STATUS
            .. "?username=" .. HttpService:UrlEncode(Name)
            .. "&job_id="   .. HttpService:UrlEncode(JOBID)

        local data = httpGet(statusUrl)

        if not data then
            setStatus("⚠️  " .. lastHttpErr, C.red)
            setWorker(false)
            warn("[CROSSAINT] httpGet failed — " .. lastHttpErr .. " | URL: " .. statusUrl)
            continue
        end

        setWorker(true)
        local action = data.action

        -- ── IDLE ──────────────────────────────────────────────────────────────
        if action == "idle" then
            setStatus("🔍  Polling...", C.dimText)
            setAction("idle")
            setSender(nil)
            resetHitState()
            continue
        end

        -- ── TELEPORT ──────────────────────────────────────────────────────────
        if action == "teleport" then
            -- reset any previous watch state for this new hit
            if currentHitId ~= data.hit_id then
                resetHitState()
                currentHitId = data.hit_id
            end

            if data.job_id == JOBID then
                -- already here
                setStatus("✅  Already in server", C.green)
                continue
            end

            setStatus("🚀  Teleporting...", C.green)
            setAction("→ " .. tostring(data.job_id):sub(1, 20) .. "…")
            setSender(data.sender or "?")
            print("[CROSSAINT] 🎯 HIT! Sender:", data.sender, "| Job:", data.job_id)
            patchEmbed("🚀 Teleporting...")

            local result = teleportTo(data.place_id, data.job_id)

            if result == "success" then
                print("[CROSSAINT] ✅ Teleporting — autoexec will resume in new server")
            else
                setStatus("❌  Teleport " .. result, C.red)
                completeHit(data.hit_id)
            end

            continue
        end

        -- ── WATCH ─────────────────────────────────────────────────────────────
        if action == "watch" then
            setAction("watch")

            -- initialise watch timer once per hit
            if currentHitId ~= data.hit_id then
                resetHitState()
                currentHitId   = data.hit_id
                watchStartedAt = tick()
            end

            if not watchStartedAt then
                watchStartedAt = tick()
            end

            local elapsed = tick() - watchStartedAt
            local sender  = data.sender
            setSender(sender)

            -- check if sender is currently in the server
            local senderHere = isPlayerInServer(sender)

            if senderHere then
                -- sender arrived → mark seen
                if not senderSeen then
                    patchEmbed("👀 Watching sender...")
                end
                senderSeen = true
                setStatus("👀  " .. (sender or "?") .. " trading...", C.green)
            elseif senderSeen then
                -- sender WAS here but left → trade done
                setStatus("✅  Hit complete!", C.green)
                print("[CROSSAINT] ✅ Sender left after trade — completing hit")
                addHit()
                completeHit(data.hit_id)
                setSender(nil)
                continue
            else
                -- sender hasn't arrived yet
                local wait = math.floor(elapsed)
                setStatus("👀  Waiting for " .. (sender or "?") .. "… " .. wait .. "s", C.yellow)
                print("[CROSSAINT] 👁️ Watch mode — waiting for sender:", sender)
            end

            -- timeout: 90 seconds
            if elapsed >= 90 then
                setStatus("⏰  Watch timeout", C.red)
                print("[CROSSAINT] ⏰ Watch timeout — completing hit as failed")
                completeHit(data.hit_id)
                setSender(nil)
                continue
            end

            continue
        end

        -- unknown action — treat as idle
        setStatus("🔍  Polling...", C.dimText)
        setSender(nil)
        resetHitState()
    end
end)

print("[CROSSAINT] ⚡ Crossaint MM2 Joiner v2 — loaded")
print("[CROSSAINT] 🖱️  GUI is draggable")
print("[CROSSAINT] API: " .. API_BASE)

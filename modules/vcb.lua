-- CHILLZ Voice Bypass — rejoins voice chat after disabling internal
-- state watchers so the client stops enforcing a voice-chat ban.
local ctx = ...
assert(type(ctx) == "table", "modules/vcb.lua expected context table")

local CG    = game:GetService("CoreGui")
local cref  = typeof(cloneref) == "function" and cloneref or function(x) return x end

----------------------------------------------------------------
-- Services
----------------------------------------------------------------
local function svc()
    local okA, a = pcall(function() return cref(game:GetService("VoiceChatService")) end)
    local okB, b = pcall(function() return cref(game:GetService("VoiceChatInternal")) end)
    return okA and a or nil, okB and b or nil
end

----------------------------------------------------------------
-- State (public — pages.lua reads these fields directly)
----------------------------------------------------------------
local S = {
    version  = 1,
    mode     = nil,
    status   = "Idle",
    executed = false,
    muted    = false,
}

-- private handles
local micGui, overlayGui, stateLink, applyOverlayMute

local function redrawPage()
    if ctx.ui and ctx.ui.currentPage and ctx.ui.currentPage() == "voice"
    and not ctx.ui.isSearching() then
        ctx.ui.refresh()
    end
end

local function broadcastPause()
    local _, int = svc()
    if int then pcall(function() int:PublishPause(S.muted) end) end
end

----------------------------------------------------------------
-- Cleanup
----------------------------------------------------------------
local function teardown()
    if stateLink then pcall(function() stateLink:Disconnect() end); stateLink = nil end
    if micGui     then pcall(function() micGui:Destroy() end);      micGui = nil end
    if overlayGui then pcall(function() overlayGui:Destroy() end);  overlayGui = nil end
    pcall(function()
        local root = cref(CG)
        local a = root:FindFirstChild("Chillz_MicToggleGUI")
        if a then a:Destroy() end
        local b = root:FindFirstChild("CustomVoiceController")
        if b then b:Destroy() end
    end)
    applyOverlayMute = nil
end

----------------------------------------------------------------
-- Shared: wait until the user physically unmutes the native mic
----------------------------------------------------------------
local MUTED_ICON = "rbxasset://textures/ui/VoiceChat/MicLight/Muted.png"

local function awaitUnmute()
    local bar  = CG:WaitForChild("TopBarApp", 5)
    bar = bar and bar:WaitForChild("TopBarApp", 5)
    local left = bar and bar:WaitForChild("UnibarLeftFrame", 5)
    local menu = left and left:WaitForChild("UnibarMenu", 5)
    local slot = menu and menu:WaitForChild("2", 5)
    slot = slot and slot:WaitForChild("3", 5)
    local btn  = slot and slot:FindFirstChild("toggle_mic_mute", true)
    if not btn then return end
    local function icon(b)
        local fr = b:WaitForChild("IntegrationIconFrame", 5)
        local ic = fr and fr:WaitForChild("IntegrationIcon", 5)
        return ic and ic:FindFirstChild("1")
    end
    repeat task.wait(1) until (function()
        local img = icon(btn)
        return not img or img.Image ~= MUTED_ICON
    end)()
end

----------------------------------------------------------------
-- Shared: sever internal state listeners
----------------------------------------------------------------
local function severWatchers(internal)
    if not (typeof(getconnections) == "function") then return end
    local list = getconnections(internal.StateChanged)
    for idx = 7, #list do
        if list[idx] and list[idx].Disable then list[idx]:Disable() end
    end
end

----------------------------------------------------------------
-- Method 1 — simple rejoin with a small mic HUD
----------------------------------------------------------------
local MIC_GREEN  = Color3.fromRGB(90, 220, 160)
local MIC_RED    = Color3.fromRGB(240, 90, 90)
local MIC_BG     = Color3.fromRGB(14, 15, 20)

local function updateMicVisuals(pill, dot, lbl, sk)
    local c = S.muted and MIC_RED or MIC_GREEN
    lbl.Text = S.muted and "MUTED" or "LIVE"
    lbl.TextColor3 = c
    dot.BackgroundColor3 = c
    if sk then sk.Color = c end
end

local function buildMicHud()
    teardown()
    local host = (typeof(gethui) == "function" and gethui())
              or cref(CG) or ctx.LP:WaitForChild("PlayerGui")
    local order = 49
    pcall(function()
        local top = cref(CG):FindFirstChild("TopBarApp")
        if top and top:IsA("ScreenGui") then order = top.DisplayOrder end
    end)
    local sg = ctx.ui.new("ScreenGui", {
        Name = "Chillz_MicToggleGUI", ResetOnSpawn = false,
        DisplayOrder = order + 1, IgnoreGuiInset = true, Parent = host,
    })
    micGui = sg

    -- blocker covers the native mic icon area so nothing bleeds through
    local blocker = ctx.ui.new("Frame", {
        Name = "Blocker",
        Position = UDim2.new(0, 328, 0, 0),
        Size = UDim2.fromOffset(60, 54),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0,
        BorderSizePixel = 0, ZIndex = 1,
        Parent = sg,
    })

    -- pill sits right after the top bar buttons, visually attached
    local pill = ctx.ui.new("Frame", {
        Name = "Pill",
        Position = UDim2.new(0, 330, 0, 10),
        Size = UDim2.fromOffset(78, 34), Active = true,
        BackgroundColor3 = Color3.fromRGB(28, 28, 28),
        BackgroundTransparency = 0,
        BorderSizePixel = 0, ZIndex = 2,
        Parent = sg,
    })
    -- left side has less rounding to look connected to the bar
    local pillCorner = Instance.new("UICorner")
    pillCorner.CornerRadius = UDim.new(0, 8)
    pillCorner.Parent = pill

    local sk = ctx.ui.new("UIStroke", {
        Color = S.muted and MIC_RED or MIC_GREEN,
        Thickness = 1, Transparency = 0.5, Parent = pill,
    })
    local dot = ctx.ui.new("Frame", {
        Name = "Dot", AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = S.muted and MIC_RED or MIC_GREEN,
        BorderSizePixel = 0, ZIndex = 3, Parent = pill,
    })
    ctx.ui.corner(dot, 4)
    local lbl = ctx.ui.new("TextLabel", {
        Name = "Label", BackgroundTransparency = 1,
        Position = UDim2.fromOffset(24, 0),
        Size = UDim2.new(1, -30, 1, 0),
        Font = Enum.Font.GothamBold, TextSize = 11,
        Text = S.muted and "MUTED" or "LIVE",
        TextColor3 = S.muted and MIC_RED or MIC_GREEN,
        ZIndex = 3, Parent = pill,
    })
    local hit = ctx.ui.new("TextButton", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
        Text = "", ZIndex = 4, Parent = pill,
    })
    hit.Activated:Connect(function()
        S.muted = not S.muted
        updateMicVisuals(pill, dot, lbl, sk)
        pcall(broadcastPause)
        redrawPage()
    end)
end

local function methodOne()
    local voice, internal = svc()
    if not voice or not internal then error("Voice services unavailable") end
    ctx.notify("VC Bypass", "Unmute your mic to continue...", 4)
    pcall(awaitUnmute)
    voice:leaveVoice()
    task.wait(3)
    severWatchers(internal)
    task.wait(3)
    voice:joinVoice()
    internal:PublishPause(S.muted)
    pcall(buildMicHud)
end

----------------------------------------------------------------
-- Method 2 — rejoin + custom overlay replacing the native icon
----------------------------------------------------------------
local function methodTwo()
    local voice, internal = svc()
    if not voice or not internal then error("Voice services unavailable") end

    local root = cref(CG)
    local TALK_ICON = "rbxasset://textures/ui/VoiceChat/MicLight/Talking0.png"
    local nativeBtn, nativeFrame, nativeIcon, redDot

    local function locate()
        for _, obj in root:GetDescendants() do
            if obj.Name == "toggle_mic_mute" then nativeBtn = obj
            elseif obj.Name == "RedVoiceDot" and obj:IsA("GuiObject") then redDot = obj end
        end
        if nativeBtn then
            nativeFrame = nativeBtn:FindFirstChild("IntegrationIconFrame", true)
            if nativeFrame then nativeIcon = nativeFrame:FindFirstChild("IntegrationIcon", true) end
        end
    end

    locate()
    if not nativeBtn then
        task.spawn(function() pcall(function() voice:joinVoice() end) end)
        task.wait(1.5)
        locate()
    end

    ctx.notify("VC Bypass", "Unmute your mic to continue...", 4)
    while true do
        local imgObj = nativeIcon and nativeIcon:FindFirstChild("1")
        local img = imgObj and imgObj.Image
        if img and img ~= MUTED_ICON and img ~= "" then
            TALK_ICON = img
            break
        end
        task.wait(0.5)
    end

    task.wait(1)
    task.spawn(function() pcall(function() voice:leaveVoice() end) end)
    task.wait(2)
    severWatchers(internal)
    task.wait(2)
    task.spawn(function() pcall(function() voice:joinVoice() end) end)
    task.wait(1)
    locate()

    -- hide native icons
    if nativeBtn then
        for _, obj in nativeBtn:GetDescendants() do
            if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
                obj.ImageTransparency = 1
            elseif obj:IsA("TextLabel") or obj:IsA("TextButton") then
                obj.TextTransparency = 1
            end
        end
    end

    -- build replacement overlay
    teardown()
    local host = (typeof(gethui) == "function" and gethui()) or root or ctx.LP:WaitForChild("PlayerGui")
    local prev = host:FindFirstChild("CustomVoiceController")
    if prev then prev:Destroy() end

    local sg = ctx.ui.new("ScreenGui", {
        Name = "CustomVoiceController", ResetOnSpawn = false,
        IgnoreGuiInset = true, DisplayOrder = 999999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = host,
    })
    overlayGui = sg

    -- anchor to native position
    local anchorPos = Vector2.new(328, 10)
    local anchor = (nativeIcon and nativeIcon.AbsolutePosition.X > 50 and nativeIcon.AbsolutePosition)
                or (nativeBtn and nativeBtn.AbsolutePosition.X > 50 and nativeBtn.AbsolutePosition)
    if anchor and anchor.X > 0 and anchor.Y >= 0 then
        anchorPos = Vector2.new(anchor.X - 10, anchor.Y - 2)
    end

    -- blocker covers native mic icon
    local blocker2 = ctx.ui.new("Frame", {
        Name = "Blocker",
        Position = UDim2.fromOffset(anchorPos.X - 2, 0),
        Size = UDim2.fromOffset(60, 54),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0,
        BorderSizePixel = 0, ZIndex = 9999, Parent = sg,
    })

    local pill = ctx.ui.new("Frame", {
        Name = "MicPill", Position = UDim2.fromOffset(anchorPos.X, anchorPos.Y),
        Size = UDim2.fromOffset(78, 34), Active = true,
        BackgroundColor3 = Color3.fromRGB(28, 28, 28),
        BackgroundTransparency = 0,
        BorderSizePixel = 0, ZIndex = 10000, Parent = sg,
    })
    local pc2 = Instance.new("UICorner")
    pc2.CornerRadius = UDim.new(0, 8)
    pc2.Parent = pill
    local sk = ctx.ui.new("UIStroke", {
        Color = MIC_RED, Thickness = 1,
        Transparency = 0.5, ZIndex = 10000, Parent = pill,
    })
    local dot = ctx.ui.new("Frame", {
        Name = "Dot", AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = MIC_RED,
        BorderSizePixel = 0, ZIndex = 10001, Parent = pill,
    })
    ctx.ui.corner(dot, 4)
    local lbl = ctx.ui.new("TextLabel", {
        Name = "Label", BackgroundTransparency = 1,
        Position = UDim2.fromOffset(24, 0),
        Size = UDim2.new(1, -30, 1, 0),
        Font = Enum.Font.GothamBold, TextSize = 11,
        Text = "MUTED", TextColor3 = MIC_RED,
        ZIndex = 10001, Parent = pill,
    })
    local hit = ctx.ui.new("TextButton", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1),
        Text = "", ZIndex = 10002, Parent = pill,
    })

    local function setMuted(m)
        S.muted = m and true or false
        updateMicVisuals(pill, dot, lbl, sk)
        if redDot and redDot.Parent then redDot.Visible = not S.muted end
        task.spawn(function() pcall(function() internal:PublishPause(S.muted) end) end)
        redrawPage()
    end

    applyOverlayMute = setMuted
    hit.Activated:Connect(function() setMuted(not S.muted) end)

    setMuted(true)
    stateLink = internal.StateChanged:Connect(function()
        local paused = false
        pcall(function() paused = internal:IsPublishPaused() end)
        S.muted = paused
        updateMicVisuals(pill, dot, lbl, sk)
        if redDot and redDot.Parent then redDot.Visible = not paused end
        redrawPage()
    end)
end

----------------------------------------------------------------
-- Public API (matches what pages.lua consumes)
----------------------------------------------------------------
local function setVersion(ver)
    local want = (ver == 2) and 2 or 1
    if S.version == want then return end
    if S.mode then
        ctx.notify("VC Bypass", "Already running " .. string.upper(S.mode) .. ". Rejoin to switch.", 3)
        redrawPage()
        return
    end
    S.version = want
    redrawPage()
end

local function execute(ver)
    local pick = ver or S.version
    local tag  = (pick == 2) and "v2" or "v1"
    if S.mode then
        ctx.notify("VC Bypass", S.executed and "Already bypassed." or "Already running.", 3)
        return
    end
    S.version = pick
    S.mode    = tag
    S.status  = "Bypassing..."
    redrawPage()
    task.spawn(function()
        local ok, err = pcall(tag == "v2" and methodTwo or methodOne)
        if ok then
            S.executed = true
            S.status   = "Bypassed (" .. string.upper(tag) .. ")"
            ctx.notify("VC Bypass", "Bypass active. Use the mic toggle to mute/unmute.", 4)
        else
            S.mode   = nil
            S.status = "Idle"
            teardown()
            ctx.notify("VC Bypass", "Failed: " .. tostring(err), 4)
        end
        redrawPage()
    end)
end

local function toggleMute()
    if not S.executed then
        ctx.notify("VC Bypass", "Execute bypass first.", 2)
        redrawPage()
        return S.muted
    end
    S.muted = not S.muted
    if S.mode == "v2" and applyOverlayMute then
        pcall(applyOverlayMute, S.muted)
    else
        broadcastPause()
        if micGui then
            local fr  = micGui:FindFirstChild("Pill")
            local lbl = fr and fr:FindFirstChild("Label")
            local dot = fr and fr:FindFirstChild("Dot")
            local sk  = fr and fr:FindFirstChildOfClass("UIStroke")
            if lbl and dot then
                updateMicVisuals(fr, dot, lbl, sk)
            end
        end
    end
    ctx.notify("Voice", S.muted and "Muted" or "Unmuted", 2)
    redrawPage()
    return S.muted
end

----------------------------------------------------------------
-- Export
----------------------------------------------------------------
local M = {
    state       = S,
    setVersion  = setVersion,
    execute     = execute,
    toggleMute  = toggleMute,
    cleanupGuis = teardown,
}

ctx.vcb = M
ctx.onCleanup(teardown)
return M

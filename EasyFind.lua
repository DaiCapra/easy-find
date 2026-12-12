-- EasyFind: shows which zone a player listed in Looking For Group is in.
--
-- The LFG list doesn't say where a player is, so the zone comes from what the game already knows:
-- your group, friends, guild, and any /who result seen this session. When none of those know the
-- player, Shift+click the entry: that runs a quiet /who for them (the game only allows /who on a
-- click or key press, not on hover) and the zone shows as soon as the answer arrives.

local ADDON, ns = ...

local LABEL = "|cff8ad4ffZone:|r "
local GREY = "|cff9d9d9d"
local WHO_TIMEOUT = 5       -- seconds to wait for a /who answer
local TICK = 0.1            -- how often the hovered entry is checked

local zones = {}            -- short lowercase name -> { zone, t, src } from /who results
local missing = {}          -- short lowercase name -> time a /who found nobody
local pending               -- { key, name, t } while our /who is out
local hooked = {}           -- frames whose clicks are already hooked
local tip, hoveredID, shownText

ns.zones, ns.missing = zones, missing

local function Now() return GetTime() end

-- "Name-Realm" -> "name"
local function Key(name)
    if type(name) ~= "string" or name == "" then return nil end
    return (name:match("^[^-]+") or name):lower()
end
ns.Key = Key

local function ShortName(name)
    return name and (name:match("^[^-]+") or name)
end

local function Ago(t)
    local s = Now() - t
    if s < 60 then return "just now" end
    if s < 3600 then return format("%d min ago", floor(s / 60)) end
    return format("%d h ago", floor(s / 3600))
end

-- who API, new (C_FriendList) or old (globals)
local function NumWho()
    if C_FriendList and C_FriendList.GetNumWhoResults then return C_FriendList.GetNumWhoResults() or 0 end
    return GetNumWhoResults and GetNumWhoResults() or 0
end

local function WhoAt(i)
    if C_FriendList and C_FriendList.GetWhoInfo then
        local info = C_FriendList.GetWhoInfo(i)
        if info then return info.fullName, info.area end
        return nil
    end
    if GetWhoInfo then
        local name, _, _, _, _, zone = GetWhoInfo(i)
        return name, zone
    end
end

local function Remember(name, zone, src)
    local key = Key(name)
    if not key or type(zone) ~= "string" or zone == "" then return end
    zones[key] = { zone = zone, t = Now(), src = src }
    missing[key] = nil
end
ns.Remember = Remember

-- zone of a group member, or nil
local function FromGroup(key)
    if Key(UnitName("player")) == key then return GetRealZoneText and GetRealZoneText() end
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do
            local name, _, _, _, _, _, zone = GetRaidRosterInfo(i)
            if Key(name) == key then return zone end
        end
        return nil
    end
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) and Key(UnitName(unit)) == key then
            local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit(unit)
            local info = map and C_Map.GetMapInfo(map)
            return info and info.name
        end
    end
end

local function FromFriends(key)
    if not (C_FriendList and C_FriendList.GetNumFriends) then return nil end
    for i = 1, (C_FriendList.GetNumFriends() or 0) do
        local f = C_FriendList.GetFriendInfoByIndex(i)
        if f and f.connected and Key(f.name) == key then return f.area end
    end
end

local function FromGuild(key)
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers) then return nil end
    for i = 1, (GetNumGuildMembers() or 0) do
        local name, _, _, _, _, zone, _, _, online = GetGuildRosterInfo(i)
        if online and Key(name) == key then return zone end
    end
end

-- what is known about `name`: zone, where it came from, and when (nil time = live)
function ns.Lookup(name)
    local key = Key(name)
    if not key then return nil end
    local zone = FromGroup(key)
    if zone and zone ~= "" then return zone, "group" end
    zone = FromFriends(key)
    if zone and zone ~= "" then return zone, "friend" end
    zone = FromGuild(key)
    if zone and zone ~= "" then return zone, "guild" end
    local e = zones[key]
    if e then return e.zone, e.src, e.t end
end

-- quiet /who for one player; only works inside a click or key press
function ns.SendLookup(name)
    local short = ShortName(name)
    if not short or not (C_FriendList and C_FriendList.SendWho) then return false end
    if pending and Now() - pending.t < WHO_TIMEOUT then return false end
    pending = { key = Key(short), name = short, t = Now() }
    missing[pending.key] = nil
    -- keep the Friends window from popping open with the result
    if FriendsFrame and FriendsFrame.UnregisterEvent then FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE") end
    if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
    C_FriendList.SendWho('n-"' .. short .. '"')
    return true
end

local function EndPending()
    if not pending then return end
    pending = nil
    if FriendsFrame and FriendsFrame.RegisterEvent then FriendsFrame:RegisterEvent("WHO_LIST_UPDATE") end
end

function ns.OnWhoList()
    for i = 1, NumWho() do
        local name, zone = WhoAt(i)
        Remember(name, zone, "who")
    end
    if pending then
        local e = zones[pending.key]
        if not e or e.t < pending.t then missing[pending.key] = Now() end
        EndPending()
    end
    shownText = nil   -- redraw
end

function ns.IsPending(name)
    return pending ~= nil and pending.key == Key(name)
end

-- leader name (and a zone, if this client's LFG data has one) for a search result
function ns.ResultPlayer(resultID)
    if not (C_LFGList and C_LFGList.GetSearchResultInfo) then return nil end
    local info = C_LFGList.GetSearchResultInfo(resultID)
    if type(info) ~= "table" then return nil end
    local name, zone = info.leaderName, nil
    if C_LFGList.GetSearchResultLeaderInfo then
        local ok, li = pcall(C_LFGList.GetSearchResultLeaderInfo, resultID)
        if ok and type(li) == "table" then
            name = name or li.name
            zone = li.areaName or li.area or li.zone
        end
    end
    if zone == "" then zone = nil end
    return name, zone
end

-- the tooltip line for a player
function ns.Text(name, listedZone)
    if listedZone then return LABEL .. listedZone end
    local zone, src, t = ns.Lookup(name)
    if zone then
        local note = t and (src .. ", " .. Ago(t)) or src
        return LABEL .. zone .. "  " .. GREY .. "(" .. note .. ")|r"
    end
    if ns.IsPending(name) then return LABEL .. GREY .. "looking up...|r" end
    local key = Key(name)
    if missing[key] then return LABEL .. GREY .. "not found (offline or other faction)|r" end
    return LABEL .. GREY .. "unknown - Shift+click to look up|r"
end

-- the LFG entry under the mouse: the frame that has the mouse, and its resultID
local function Focus()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        return foci and foci[1]
    end
    return GetMouseFocus and GetMouseFocus()
end

local function ResultIDOf(frame)
    for _ = 1, 4 do
        if not frame then return nil end
        local id = rawget(frame, "resultID") or frame.resultID
        if type(id) == "number" then return id end
        frame = frame.GetParent and frame:GetParent()
    end
end
ns.ResultIDOf = ResultIDOf

local function OnEntryMouseDown(self)
    if not IsShiftKeyDown() then return end
    local id = ResultIDOf(self)
    local name, listedZone = nil, nil
    if id then name, listedZone = ns.ResultPlayer(id) end
    if not name or listedZone or ns.Lookup(name) then return end
    if ns.SendLookup(name) then shownText = nil end
end
ns.OnEntryMouseDown = OnEntryMouseDown

-- the Blizzard tooltip showing for the entry, so ours can sit under it
local function BlizzardTip()
    for _, n in ipairs({ "LFGBrowseSearchEntryTooltip", "GameTooltip" }) do
        local t = _G[n]
        if t and t.IsShown and t:IsShown() and t ~= tip then return t end
    end
end

local function HideTip()
    hoveredID, shownText = nil, nil
    if tip then tip:Hide() end
end

local function ShowTip(entry, text)
    if not tip then
        tip = CreateFrame("GameTooltip", "EasyFindTooltip", UIParent, "GameTooltipTemplate")
    end
    tip:SetOwner(UIParent, "ANCHOR_NONE")
    tip:ClearAllPoints()
    local over = BlizzardTip()
    if over then
        tip:SetPoint("TOPLEFT", over, "BOTTOMLEFT", 0, 2)
    else
        tip:SetPoint("TOPLEFT", entry, "TOPRIGHT", 4, 0)
    end
    tip:SetText(text, 1, 1, 1)
    tip:Show()
end

local wasOpen = false

function ns.HoveredIDChanged()
    if not tip or not tip:IsShown() then return false end
    local focus = Focus()
    return (focus and ResultIDOf(focus)) ~= hoveredID
end

function ns.Tick()
    local browse = LFGBrowseFrame or LFGListFrame
    local open = browse and browse.IsVisible and browse:IsVisible()
    if open and not wasOpen and C_GuildInfo and C_GuildInfo.GuildRoster and IsInGuild and IsInGuild() then
        C_GuildInfo.GuildRoster()   -- fresh guild zones
    end
    wasOpen = open
    if pending and Now() - pending.t > WHO_TIMEOUT then
        missing[pending.key] = Now()
        EndPending()
    end
    if not open then return HideTip() end

    local focus = Focus()
    local id = focus and ResultIDOf(focus)
    if not id then return HideTip() end
    if not hooked[focus] and focus.HookScript then
        hooked[focus] = true
        focus:HookScript("OnMouseDown", OnEntryMouseDown)
        -- leaving an entry clears the line at once, entering one fills it at once
        focus:HookScript("OnLeave", HideTip)
        focus:HookScript("OnEnter", function() ns.Tick() end)
    end
    local name, listedZone = ns.ResultPlayer(id)
    if not name then return HideTip() end
    local text = ns.Text(name, listedZone)
    if id ~= hoveredID or text ~= shownText then
        hoveredID, shownText = id, text
        ShowTip(focus, text)
    end
end

local driver = CreateFrame("Frame", "EasyFindDriver")
local elapsed = 0
driver:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    -- moved to another entry: update now, so the old player's zone never shows on the new one
    if elapsed < TICK and ns.HoveredIDChanged() then elapsed = TICK end
    if elapsed < TICK then return end
    elapsed = 0
    ns.Tick()
end)
driver:RegisterEvent("WHO_LIST_UPDATE")
driver:SetScript("OnEvent", function(_, event)
    if event == "WHO_LIST_UPDATE" then ns.OnWhoList() end
end)

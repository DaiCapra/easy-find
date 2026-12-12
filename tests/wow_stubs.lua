-- Stub of the WoW client API, just enough to load EasyFind outside the game.
--
-- WOWTEST.time        what GetTime() returns
-- WOWTEST.results     [resultID] = { leaderName = ... }, the LFG search results
-- WOWTEST.who         { { fullName, area }, ... }, the current /who results
-- WOWTEST.sentWho     queries passed to SendWho
-- WOWTEST.friends     { { name, area, connected }, ... }
-- WOWTEST.guild       { { name, zone, online }, ... }
-- WOWTEST.focus       the frame under the mouse
-- WOWTEST.shift       whether Shift is held

unpack = unpack or table.unpack

WOWTEST = { time = 1000, results = {}, who = {}, sentWho = {}, friends = {}, guild = {},
    shift = false, frames = {}, listeners = {} }

local Mock = {}
Mock.__index = function(self, key)
    if Mock[key] then return Mock[key] end
    if type(key) == "string" and key:match("^%u") then
        return function() end
    end
end

local function New(kind, name)
    local o = setmetatable({ kind = kind, name = name, scripts = {}, hooks = {}, points = {},
        shown = true }, Mock)
    if name then
        _G[name] = o
        WOWTEST.frames[name] = o
    end
    return o
end
WOWTEST.New = New

function Mock:SetScript(event, fn) self.scripts[event] = fn end
function Mock:GetScript(event) return self.scripts[event] end
function Mock:HookScript(event, fn) self.hooks[event] = fn end
function Mock:SetPoint(...) table.insert(self.points, { ... }) end
function Mock:ClearAllPoints() self.points = {} end
function Mock:Show() self.shown = true end
function Mock:Hide() self.shown = false end
function Mock:IsShown() return self.shown end
function Mock:IsVisible() return self.shown end
function Mock:SetText(t) self.text = t end
function Mock:GetText() return self.text end
function Mock:GetParent() return self.parent end
function Mock:RegisterEvent(e) self.events = self.events or {}; self.events[e] = true end
function Mock:UnregisterEvent(e) if self.events then self.events[e] = nil end end

function CreateFrame(kind, name)
    local f = New(kind, name)
    table.insert(WOWTEST.listeners, f)
    return f
end

UIParent = New("Frame", "UIParent")
GameTooltip = New("GameTooltip", "GameTooltip")
GameTooltip.shown = false
FriendsFrame = New("Frame", "FriendsFrame")
FriendsFrame:RegisterEvent("WHO_LIST_UPDATE")
LFGBrowseFrame = New("Frame", "LFGBrowseFrame")
LFGBrowseFrame.shown = false

function GetTime() return WOWTEST.time end
function GetMouseFoci() return { WOWTEST.focus } end
function IsShiftKeyDown() return WOWTEST.shift end
function UnitName(unit) if unit == "player" then return "Me" end end
function UnitExists() return false end
function IsInRaid() return false end
function GetRealZoneText() return "Stormwind City" end

function IsInGuild() return #WOWTEST.guild > 0 end
function GetNumGuildMembers() return #WOWTEST.guild end
function GetGuildRosterInfo(i)
    local g = WOWTEST.guild[i]
    return g[1], nil, nil, nil, nil, g[2], nil, nil, g[3]
end
C_GuildInfo = { GuildRoster = function() WOWTEST.rosterAsked = true end }

C_FriendList = {
    GetNumFriends = function() return #WOWTEST.friends end,
    GetFriendInfoByIndex = function(i)
        local f = WOWTEST.friends[i]
        return { name = f[1], area = f[2], connected = f[3] }
    end,
    GetNumWhoResults = function() return #WOWTEST.who end,
    GetWhoInfo = function(i)
        local w = WOWTEST.who[i]
        return { fullName = w[1], area = w[2] }
    end,
    SetWhoToUi = function() end,
    SendWho = function(q) table.insert(WOWTEST.sentWho, q) end,
}

C_LFGList = {
    GetSearchResultInfo = function(id) return WOWTEST.results[id] end,
}

floor = math.floor
format = string.format

function WOWTEST.Fire(event, ...)
    for _, f in pairs(WOWTEST.listeners) do
        if f.events and f.events[event] and f.scripts.OnEvent then
            f.scripts.OnEvent(f, event, ...)
        end
    end
end

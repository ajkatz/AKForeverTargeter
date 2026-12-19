-- In a battleground: who is on each side. The other team gets a row each on the panel - a click targets
-- that player - and the two teams' classes stand side by side above the rows.
--
-- WHERE IT COMES FROM: the scoreboard. C_PvP.GetScoreInfo(index) is marked SecretInActivePvPMatch in the
-- client's docs, but the fields this file reads - name, faction, classToken, className - are each marked
-- NeverSecret (PvpInfoDocumentation.lua, forever branch, read 2026-12-18). Nothing else of a score line is
-- looked at: kills, damage, spec and role ARE secret while the match is on, which is why "can heal" is
-- told by the class alone - the game will not say who is specced to.
--
-- WHEN: the scoreboard only knows what the server last sent, and the server sends when asked
-- (RequestBattlefieldScoreData - Blizzard's own scoreboard asks on every frame it is open). We ask on the
-- moments of a match - a fight over, a death, a new target, a node changing hands - and never more than
-- once in REQUEST_EVERY seconds. No timer.
--
-- NOT TOUCHED: SetBattlefieldScoreFaction, the scoreboard's "All / Alliance / Horde" tabs. With one of
-- the faction tabs picked the client hands over that side only; the other side then keeps the players it
-- was last seen with.
--
-- Alterac Valley is left alone: forty rows are no list of targets.
local _, ns = ...

local Battleground = {}
ns.Battleground = Battleground

local SKIP = { [30] = true } -- instance map ids: Alterac Valley
local SKIP_NAME = { ["Alterac Valley"] = true }
local REQUEST_EVERY = 5 -- seconds between two asks, at the least
local READ_AT_MOST = 80

-- Those who can heal first - on the panel and in the columns - then the rest; the same order on both sides.
local CLASS_ORDER = { "PRIEST", "PALADIN", "SHAMAN", "DRUID", "WARRIOR", "ROGUE", "HUNTER", "MAGE", "WARLOCK" }
local CLASS_RANK = {}
for rank, class in ipairs(CLASS_ORDER) do
    CLASS_RANK[class] = rank
end
local CAN_HEAL = { PRIEST = true, PALADIN = true, SHAMAN = true, DRUID = true }
local SHORT = { PRIEST = "Pr", PALADIN = "Pa", SHAMAN = "Sh", DRUID = "Dr", WARRIOR = "Wa", ROGUE = "Ro",
    HUNTER = "Hu", MAGE = "Ma", WARLOCK = "Wl" }
-- the game's class colours, should the client not offer its own table
local COLOR = {
    PRIEST = { 1.00, 1.00, 1.00 }, PALADIN = { 0.96, 0.55, 0.73 }, SHAMAN = { 0.00, 0.44, 0.87 },
    DRUID = { 1.00, 0.49, 0.04 }, WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1.00, 0.96, 0.41 },
    HUNTER = { 0.67, 0.83, 0.45 }, MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 },
}

local current = nil     -- { key, name, mapID } while in a battleground that is not left alone
local evaluated = false
local leftAlone = nil   -- the name of a battleground we are in and leave alone
local place = nil       -- the name of the battleground you are in, left alone or not
local roster = { [0] = {}, [1] = {} } -- by team (0 Horde, 1 Alliance): { { name, class, className } ... }, sorted
local signature = ""
local ownTeam, ownHow = nil, "not asked"
local ownSure = false   -- your side was read off your own scoreboard line
local hidden = {}       -- [name] = true: rows hidden for this match
local lastRequest = nil
local work = { asks = 0, held = 0, reads = 0, changes = 0 }
local lastRead = nil    -- what the last look at the scoreboard found, for the report

Battleground.CanHeal = CAN_HEAL

-- r, g, b of a class: the client's own colour where it has one, else the table above; grey for a class
-- nobody has heard of
function Battleground.ClassColor(class)
    local theirs = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[class] or nil
    if type(theirs) == "table" and type(theirs.r) == "number" and type(theirs.g) == "number" and type(theirs.b) == "number" then
        return theirs.r, theirs.g, theirs.b
    end
    local ours = COLOR[class]
    if ours then
        return ours[1], ours[2], ours[3]
    end
    return 0.7, 0.7, 0.7
end

------------------------------------------------------------------------
-- Where you are
------------------------------------------------------------------------
local function forget()
    roster = { [0] = {}, [1] = {} }
    signature = ""
    hidden = {}
    ownTeam, ownHow, ownSure = nil, "not asked", false
    lastRequest, lastRead = nil, nil
end

-- true when the answer changed
local function evaluate()
    evaluated = true
    local was = current and current.key or nil
    current, leftAlone, place = nil, nil, nil
    if ns:GetOption("battleground") ~= false and ns.Dungeons then
        local facts = ns.Dungeons:Where()
        if (facts.inInstance == true and facts.kind == "pvp") or facts.infoKind == "pvp" then
            local mapID, name = facts.mapID, facts.name
            if type(mapID) ~= "number" or mapID == 0 then
                mapID = nil
            end
            if type(name) ~= "string" or name == "" then
                name = nil
            end
            place = name or "a battleground"
            if (mapID and SKIP[mapID]) or (name and SKIP_NAME[name]) then
                leftAlone = name or ("battleground " .. tostring(mapID))
            else
                current = { key = (mapID and tostring(mapID)) or name or "pvp", name = name or "Battleground", mapID = mapID }
            end
        end
    end
    return (current and current.key or nil) ~= was
end

-- YOUR SIDE IS THE SIDE YOUR OWN LINE IS ON. Seen in game 2026-12-18, Arathi Basin: the client's
-- GetBattlefieldArenaFaction said 0 while the player stood with the scoreboard's team 1 - and the panel
-- listed his own team as the targets. So the scoreboard itself is asked where you are: your own line, by
-- your GUID (C_PvP.GetScoreInfoByPlayerGuid), else by your name among the lines read. Only a scoreboard
-- without you on it falls back on what the client says of your side.
local function ownNames()
    local names = {}
    local full = ns.Readable(UnitFullName, "player")
    local first, second = full and full[1] or nil, full and full[2] or nil
    if type(first) ~= "string" or first == "" then
        local short = ns.Readable(UnitName, "player")
        first = short and short[1] or nil
    end
    if type(first) == "string" and first ~= "" then
        names[first] = true
        if type(second) == "string" and second ~= "" then
            names[first .. " " .. second] = true -- a Forever name: "First Last", the surname in the second slot
            names[first .. "-" .. second] = true
        end
    end
    return names
end

local function teamOfOwnLine()
    local getInfo = type(C_PvP) == "table" and C_PvP.GetScoreInfoByPlayerGuid or nil
    local guid = ns.Readable(UnitGUID, "player")
    guid = guid and guid[1] or nil
    if type(getInfo) ~= "function" or type(guid) ~= "string" then
        return nil
    end
    local ok, info = pcall(getInfo, guid)
    if not ok or ns.IsSecret(info) or type(info) ~= "table" then
        return nil
    end
    local team = info.faction
    if ns.IsSecret(team) or not (team == 0 or team == 1) then
        return nil
    end
    return team
end

-- 0 Horde, 1 Alliance: what the client says of the side you fight on - the last resort
local function whichTeam()
    local answer = ns.Readable(GetBattlefieldArenaFaction)
    if answer and (answer[1] == 0 or answer[1] == 1) then
        return answer[1], "GetBattlefieldArenaFaction"
    end
    answer = ns.Readable(UnitFactionGroup, "player")
    if answer and answer[1] == "Horde" then
        return 0, "UnitFactionGroup"
    elseif answer and answer[1] == "Alliance" then
        return 1, "UnitFactionGroup"
    end
    return nil, "the client would not say"
end

------------------------------------------------------------------------
-- The scoreboard
------------------------------------------------------------------------
local function byClassThenName(a, b)
    local rankA, rankB = CLASS_RANK[a.class] or 99, CLASS_RANK[b.class] or 99
    if rankA ~= rankB then
        return rankA < rankB
    end
    if a.class ~= b.class then
        return a.class < b.class
    end
    return a.name < b.name
end

-- Ask the server for the scoreboard; its answer comes as UPDATE_BATTLEFIELD_SCORE. True when asked.
function Battleground:Request(why)
    if not current or type(RequestBattlefieldScoreData) ~= "function" then
        return false
    end
    local now = GetTime()
    if lastRequest and now - lastRequest < REQUEST_EVERY then
        work.held = work.held + 1
        return false
    end
    lastRequest = now
    work.asks = work.asks + 1
    local ok, err = pcall(RequestBattlefieldScoreData)
    if not ok and not Battleground.requestError then
        Battleground.requestError = tostring(err)
        ns:Log("bg_request_failed", Battleground.requestError)
    end
    return ok
end

-- Read what the scoreboard holds now. True when a team changed.
function Battleground:Read()
    if not current then
        return false
    end
    local getInfo = type(C_PvP) == "table" and C_PvP.GetScoreInfo or nil
    local count = ns.Readable(GetNumBattlefieldScores)
    count = count and count[1] or nil
    local found = { lines = count or "unreadable", players = 0, unreadable = 0, noLine = 0, teams = { 0, 0 } }
    lastRead = found
    work.reads = work.reads + 1
    if type(count) ~= "number" or type(getInfo) ~= "function" then
        found.note = (type(getInfo) ~= "function") and "no C_PvP.GetScoreInfo on this client" or "the client would not say how many lines"
        return false
    end
    local seen = { [0] = {}, [1] = {} }
    local mine, lineTeam = ownNames(), nil
    for index = 1, math.min(count, READ_AT_MOST) do
        local ok, info = pcall(getInfo, index)
        if ok and not ns.IsSecret(info) and type(info) == "table" then
            local name, team, class, className = info.name, info.faction, info.classToken, info.className
            if ns.AnySecret(name, team, class) then
                found.unreadable = found.unreadable + 1
            elseif type(name) == "string" and name ~= "" and (team == 0 or team == 1) then
                if ns.IsSecret(className) or type(className) ~= "string" then
                    className = nil
                end
                local list = seen[team]
                list[#list + 1] = { name = name, class = type(class) == "string" and class or "UNKNOWN", className = className }
                found.players = found.players + 1
                found.teams[team + 1] = found.teams[team + 1] + 1
                if mine[name] then
                    lineTeam = team
                end
            else
                found.noLine = found.noLine + 1
            end
        else
            found.noLine = found.noLine + 1
        end
    end
    -- A side with nobody on this look keeps who it had: the scoreboard's faction tab hides the other
    -- side, and an empty answer is no news. (A side that truly emptied is told by the team's size.)
    for team = 0, 1 do
        if #seen[team] > 0 then
            table.sort(seen[team], byClassThenName)
            roster[team] = seen[team]
        elseif #roster[team] > 0 and type(C_PvP.GetTeamInfo) == "function" then
            local info = ns.Readable(C_PvP.GetTeamInfo, team)
            info = info and info[1] or nil
            local size = type(info) == "table" and info.size or nil
            if not ns.IsSecret(size) and size == 0 then
                roster[team] = {}
            end
        end
    end
    -- your side: your own line on the scoreboard decides; once it has, nothing weaker changes it
    local byGuid = teamOfOwnLine()
    if byGuid then
        ownTeam, ownHow, ownSure = byGuid, "your own line, by GUID", true
    elseif lineTeam then
        ownTeam, ownHow, ownSure = lineTeam, "your own line, by name", true
    elseif not ownSure then
        ownTeam, ownHow = whichTeam()
    end
    found.you, found.youHow = ownTeam, ownHow
    local parts = { tostring(ownTeam) }
    for team = 0, 1 do
        for _, player in ipairs(roster[team]) do
            parts[#parts + 1] = team .. player.class .. player.name
        end
    end
    local now = table.concat(parts, "|")
    if now == signature then
        return false
    end
    signature = now
    work.changes = work.changes + 1
    ns:Log("bg_teams", { horde = #roster[0], alliance = #roster[1], you = ownTeam, how = ownHow })
    return true
end

------------------------------------------------------------------------
-- For the panel
------------------------------------------------------------------------
-- rows, the battleground, the rows you hid: { { name, class, className, healer } ... } - the other team,
-- those who can heal first. nil out of a battleground (or in one that is left alone).
function Battleground:Rows()
    if not evaluated then
        evaluate()
    end
    if not current then
        return nil
    end
    local rows, hiddenRows = {}, {}
    for _, player in ipairs(ownTeam and roster[1 - ownTeam] or {}) do
        local entry = { name = player.name, class = player.class, className = player.className, healer = CAN_HEAL[player.class] or false }
        if hidden[player.name] then
            hiddenRows[#hiddenRows + 1] = entry
        else
            rows[#rows + 1] = entry
        end
    end
    return rows, current, hiddenRows
end

-- The name of the battleground you are in - Alterac Valley too, which has no player rows but is PvP all
-- the same: in any of them only the PvP quests keep their rows. nil anywhere else.
function Battleground:Place()
    if not evaluated then
        evaluate()
    end
    return place
end

-- The two teams by class: { columns = { { class, short } ... }, mine = { total, count = { [class] = n } },
-- theirs = the same } - a column for every class either side has, in the one order. nil out of a battleground.
function Battleground:Composition()
    if not current then
        return nil
    end
    local function tally(list)
        local side = { total = #list, count = {} }
        for _, player in ipairs(list) do
            side.count[player.class] = (side.count[player.class] or 0) + 1
        end
        return side
    end
    local mine = tally(ownTeam and roster[ownTeam] or {})
    local theirs = tally(ownTeam and roster[1 - ownTeam] or {})
    local present = {}
    for class in pairs(mine.count) do
        present[#present + 1] = class
    end
    for class in pairs(theirs.count) do
        if not mine.count[class] then
            present[#present + 1] = class
        end
    end
    table.sort(present, function(a, b)
        local rankA, rankB = CLASS_RANK[a] or 99, CLASS_RANK[b] or 99
        if rankA ~= rankB then
            return rankA < rankB
        end
        return a < b
    end)
    local columns = {}
    for index, class in ipairs(present) do
        columns[index] = { class = class, short = SHORT[class] or "??" }
    end
    -- nobody to show: say why
    local note = nil
    if #columns == 0 then
        if lastRead and lastRead.players == 0 and lastRead.unreadable > 0 then
            note = "the game keeps the teams to itself"
        elseif lastRead and lastRead.players > 0 and ownTeam == nil then
            note = "the game will not say your side"
        else
            note = "waiting for the scoreboard"
        end
    end
    return { columns = columns, mine = mine, theirs = theirs, note = note }
end

-- hidden for this match only: nothing of another player is written to the settings file
function Battleground:SetHidden(name, hide)
    hidden[name] = hide and true or nil
end

function Battleground:UnhideAll()
    hidden = {}
end

function Battleground:Describe()
    local sample = {}
    for _, player in ipairs(ownTeam and roster[1 - ownTeam] or {}) do
        if #sample < 5 then
            sample[#sample + 1] = player.name .. " (" .. player.class .. ")"
        end
    end
    local hiddenCount = 0
    for _ in pairs(hidden) do
        hiddenCount = hiddenCount + 1
    end
    return {
        on = ns:GetOption("battleground") ~= false,
        current = current and { key = current.key, name = current.name, mapID = current.mapID } or "not in a battleground",
        leftAlone = leftAlone or false,
        place = place or false,
        you = ownTeam == 0 and "Horde" or ownTeam == 1 and "Alliance" or "unknown",
        youHow = ownHow,
        horde = #roster[0], alliance = #roster[1],
        otherTeamSample = sample,
        hidden = hiddenCount,
        work = work,
        lastRead = lastRead or "none",
        requestError = Battleground.requestError or false,
    }
end

------------------------------------------------------------------------
-- Wiring
------------------------------------------------------------------------
local function changedPlace(event)
    local was = current and current.key or nil
    local wasPlace = place
    local changed = evaluate()
    if event == "PLAYER_ENTERING_WORLD" or changed then
        forget() -- a loading screen: whatever match this is, it is told afresh
    end
    if current and (changed or event == "PLAYER_ENTERING_WORLD") then
        ns:Log("bg_entered", { key = current.key, name = current.name })
    elseif leftAlone and was == nil and event == "PLAYER_ENTERING_WORLD" then
        ns:Log("bg_left_alone", leftAlone)
    end
    if current then
        Battleground:Request(event)
    end
    if changed or place ~= wasPlace then
        ns:Fire("TARGETS_CHANGED")
    end
end

ns:On("PLAYER_ENTERING_WORLD", changedPlace)
ns:On("ZONE_CHANGED_NEW_AREA", changedPlace)

ns:On("UPDATE_BATTLEFIELD_SCORE", function()
    if Battleground:Read() then
        ns:Fire("TARGETS_CHANGED")
    end
end)

-- The moments of a match worth a fresh scoreboard. (None of them carries a restriction in the client's
-- docs; outside a battleground the ask returns at its first line.)
for _, event in ipairs({ "PLAYER_JOINED_PVP_MATCH", "PVP_MATCH_ACTIVE", "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE",
    "BATTLEGROUND_POINTS_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED",
    "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do
    ns:On(event, function()
        Battleground:Request(event)
    end)
end

ns:Listen("COMBAT_END", function()
    Battleground:Request("COMBAT_END")
end)

ns:Listen("OPTION_CHANGED", function(_, key)
    if key == "battleground" then
        if evaluate() then
            forget()
        end
        if current then
            Battleground:Request("option")
        end
        ns:Fire("TARGETS_CHANGED")
    end
end)

ns:RegisterCommand("bg", "'/akt bg off': a battleground changes nothing on the panel; '/akt bg on' (default): the other team's players as rows, both teams' classes above them (not in Alterac Valley)", function(rest)
    local word = string.lower(string.match(rest or "", "^%s*(%a*)"))
    if word == "on" or word == "off" then
        ns:SetOption("battleground", word == "on")
    end
    local about = Battleground:Describe()
    local where = "you are not in one"
    if current then
        where = "in " .. current.name .. ": " .. about.horde .. " Horde, " .. about.alliance .. " Alliance on the scoreboard, you are " .. about.you
    elseif leftAlone then
        where = leftAlone .. " is left alone"
    end
    ns:Print("battleground rows are " .. (about.on and "on" or "off") .. " - " .. where .. ".")
end)

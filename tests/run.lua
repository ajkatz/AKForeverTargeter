-- Scenario tests for AKForeverTargeter:  lua tests/run.lua   (from the addon's folder)
-- Every scenario also fails when the addon raised a Lua error, wrote onto one of Blizzard's frames, or
-- touched a protected frame during combat.
package.path = "./tests/?.lua;" .. package.path
local Mock = require("wowmock")

local passed, failures = 0, {}

local function check(condition, message)
    if not condition then
        error((message or "check failed"), 2)
    end
end

local function equal(actual, expected, message)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", message or "values differ", tostring(expected), tostring(actual)), 2)
    end
end

local function scenario(name, fn)
    local ok, err = pcall(fn)
    local problems = {}
    if not ok then
        problems[#problems + 1] = tostring(err)
    end
    for _, text in ipairs(Mock.errors or {}) do
        problems[#problems + 1] = "Lua error in the addon: " .. text
    end
    for _, text in ipairs(Mock.taintViolations or {}) do
        problems[#problems + 1] = "taint: " .. text
    end
    for _, text in ipairs(Mock.forbiddenCalls or {}) do
        problems[#problems + 1] = "blocked in combat: " .. text
    end
    if #problems == 0 then
        passed = passed + 1
        Mock.realPrint("  ok    " .. name)
    else
        failures[#failures + 1] = name
        Mock.realPrint("  FAIL  " .. name)
        for _, text in ipairs(problems) do
            Mock.realPrint("          " .. text)
        end
    end
end

------------------------------------------------------------------------
-- Fixtures
------------------------------------------------------------------------
local KOBOLDS, DUST, BANDANAS, TURNIN = 7, 47, 214, 300
local QUEST_TITLE, QUEST_OBJECTIVE, QUEST_PLAYER = 17, 8, 18

local function quests()
    return {
        [KOBOLDS] = { title = "Kobold Camp Cleanup", objectives = {
            { text = "Kobold Vermin slain: 3/10", type = "monster", fulfilled = 3, required = 10 },
            { text = "Kobold Worker slain: 0/8", type = "monster", fulfilled = 0, required = 8 },
        } },
        [DUST] = { title = "Gold Dust Exchange", objectives = {
            { text = "Gold Dust: 2/10", type = "item", fulfilled = 2, required = 10 },
        } },
        [BANDANAS] = { title = "Red Linen Goods", objectives = {
            { text = "Red Linen Bandana: 0/6", type = "item", fulfilled = 0, required = 6 },
        } },
        [TURNIN] = { title = "The Hunter's Way", objectives = {
            { text = "Flatland Prowler Claw: 4/4", type = "item", finished = true, fulfilled = 4, required = 4 },
        }, complete = true, completionText = "Speak with Holt Thunderhorn on Hunter Rise in Thunder Bluff." },
    }
end

local function start(options, setup)
    options = options or {}
    local ns, state = Mock.install(options)
    state.quests = quests()
    state.watched = { KOBOLDS }
    if setup then
        setup(state)
    end
    Mock.login()
    Mock.nextFrame()
    return ns, state
end

local function rowFor(ns, key)
    for _, entry in ipairs(ns.Panel:Describe().inUse) do
        if entry.key == key then
            return entry
        end
    end
end

-- Hold a marker-menu combination. Nothing sets one by default any more - the key you bound is what
-- opens the menu - so a scenario that wants a modifier asks for one first.
local function wantModifier()
    SlashCmdList.AKFOREVERTARGETER("menu mod alt-shift")
end

local function holdMenu(down)
    Mock.setModifier("alt", down)
    Mock.setModifier("shift", down)
end

local function frameFor(key)
    for index = 1, 40 do
        local frame = _G["AKForeverTargeterRow" .. index]
        if not frame then
            return nil
        end
        if frame.key == key then
            return frame
        end
    end
end

local function rowCount(ns)
    return #ns.Panel:Describe().inUse
end

------------------------------------------------------------------------
Mock.realPrint("AKForeverTargeter scenarios")

scenario("the panel wears Blizzard's tooltip backdrop, and the title never leaves it", function()
    local ns = start()
    ns.Panel:Sync()
    local panel = AKForeverTargeterPanel
    equal(panel.__template, "BackdropTemplate", "made with Blizzard's template")
    equal(panel.__backdrop.edgeFile, "Interface\\Tooltips\\UI-Tooltip-Border", "the tooltip border")
    equal(panel.__backdrop.bgFile, "Interface\\Tooltips\\UI-Tooltip-Background", "and its fill")
    check(panel.__backdropColor and panel.__backdropBorderColor, "coloured like a tooltip")
    equal(ns.Panel.look, "Blizzard's tooltip backdrop")
    for _, child in ipairs(panel.__children) do
        check(child.__kind ~= "Texture" or child.__color == nil, "no flat fill of our own on top of it")
    end

    local title, note = ns.Panel.header.title, ns.Panel.header.note
    equal(title.__wordWrap, false, "the title truncates rather than wraps")
    local anchoredToNote = false
    for _, point in ipairs(title.__points or {}) do
        if point[2] == note then anchoredToNote = true end
    end
    check(anchoredToNote, "the title yields to the note: it can never run past it")
    equal(note.__justify, "RIGHT")
end)

scenario("a client without the backdrop template still gets a panel, with a plain dark fill", function()
    local ns = start({ noBackdropTemplate = true })
    ns.Panel:Sync()
    equal(AKForeverTargeterPanel.__template, nil)
    equal(ns.Panel.look, "flat fill (no BackdropTemplate on this client)")
    equal(#Mock.errors, 0)
end)
scenario("a kill objective names its mob - in the classic and in the modern wording, and in another language", function()
    local ns = start()
    local Quests = ns.Quests
    equal(Quests.MobFromText("Kobold Vermin slain: 3/10", "monster"), "Kobold Vermin")
    equal(Quests.MobFromText("3/10 Kobold Vermin slain", "monster"), "Kobold Vermin")
    equal(Quests.MobFromText("- Kobold Vermin slain: 3/10", "monster"), "Kobold Vermin", "a tooltip's list dash")
    equal(Quests.MobFromText("Prisoners rescued: 0/5", "monster"), nil, "a quest's own wording names no mob")
    equal(Quests.MobFromText("Gold Dust: 2/10", "item"), nil, "an item is no mob")
    equal(Quests.MobFromText(Mock.SECRET, "monster"), nil, "a secret text is not looked at")
    equal(Quests.CoreText("Gold Dust: 2/10"), "Gold Dust")
    equal(Quests.CoreText(" - 2/10 Gold Dust"), "Gold Dust")

    ns = start({ killFormat = "%s getötet: %d/%d" })
    equal(ns.Quests.MobFromText("Kobold Vermin getötet: 3/10", "monster"), "Kobold Vermin", "the client's own format string decides")
end)

scenario("a tracked kill quest: one row per objective in OUR panel - secure macro buttons, skull then cross, name and numbers", function()
    local ns = start()
    local panel = AKForeverTargeterPanel
    check(panel and panel:IsShown(), "the panel is there")
    local point, relativeTo, relativePoint, x, y = panel:GetPoint(1)
    equal(point, "RIGHT"); equal(relativeTo, UIParent); equal(relativePoint, "RIGHT"); equal(x, -30); equal(y, 0)
    equal(panel:GetHeight(), 22 + 2 * 20 + 8 + 26, "the title line, two rows and the type-in box")

    local vermin, worker = rowFor(ns, KOBOLDS .. ":1"), rowFor(ns, KOBOLDS .. ":2")
    check(vermin and worker, "one row per objective that names a mob")
    equal(vermin.slot, 1); equal(worker.slot, 2)
    equal(vermin.names[1], "Kobold Vermin")
    equal(vermin.text, "Kobold Vermin"); equal(vermin.progress, "3/10")
    equal(vermin.marker, 8, "the first gets the skull")
    equal(worker.marker, 7, "the second the cross")
    equal(vermin.macro, "/cleartarget\n/targetexact Kobold Vermin\n/cleartarget [dead]\n/tm [exists,nodead] !8\n/targetlasttarget [noexists]")

    local frame = frameFor(KOBOLDS .. ":1")
    equal(frame:GetParent(), panel, "a child of OUR panel")
    equal(select(2, frame:GetPoint(1)), panel, "anchored inside it - to nothing of Blizzard's")
    check(frame:IsShown() and frame:GetAlpha() == 1)
    equal(frame:GetAttribute("type"), "macro")
    equal(frame.icon.__texture, "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
    equal(ns.Panel.state, "2 target(s) of interest")
    for _, any in ipairs(Mock.frames) do
        check(any.__attributes._onclick == nil and any.__attributes._onstate == nil, "no snippet anywhere: this beta compiles none")
    end
end)

scenario("a click targets the mob and marks it; with no such mob around nothing changes", function()
    local ns, state = start()
    local vermin = { name = "Kobold Vermin" }
    local boar = { name = "Stonetusk Boar" }
    state.mobs = { vermin, boar }
    state.target = boar

    Mock.click(frameFor(KOBOLDS .. ":1"))
    equal(state.target, vermin, "targeted")
    equal(vermin.marker, 8, "and marked with the row's skull")

    Mock.click(frameFor(KOBOLDS .. ":1"))
    equal(vermin.marker, 8, "a second click does not toggle the marker off")

    -- the Kobold Worker is not around: the target stays, and no marker moves
    Mock.click(frameFor(KOBOLDS .. ":2"))
    equal(state.target, vermin, "the target we had is back")
    equal(vermin.marker, 8, "its marker untouched")
    equal(boar.marker, nil)

    -- a corpse is no find: the row lets go of it ("/cleartarget [dead]") and it is never marked. (With
    -- nobody alive of that name, what was targeted last is taken back - in this mock that is the corpse.)
    local worker = { name = "Kobold Worker", dead = true }
    state.mobs[#state.mobs + 1] = worker
    Mock.click(frameFor(KOBOLDS .. ":2"))
    equal(state.target, worker)
    equal(worker.marker, nil, "no marker on a corpse")

    local clicks = 0
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "click" then
            clicks = clicks + 1
        end
    end
    equal(clicks, 4, "every click is in the log, once")
end)

scenario("either ActionButtonUseKeyDown setting works", function()
    for _, useKeyDown in ipairs({ true, false }) do
        local _, state = start({ useKeyDown = useKeyDown })
        local vermin = { name = "Kobold Vermin" }
        state.mobs = { vermin }
        Mock.click(frameFor(KOBOLDS .. ":1"))
        equal(state.target, vermin)

        -- the menu, held open by a modifier the player asked for, marks with either setting too
        wantModifier()
        holdMenu(true)
        Mock.click(AKForeverTargeterMenuCell1)
        equal(vermin.marker, 8, "the skull, top left, picked from the menu (key down: " .. tostring(useKeyDown) .. ")")
        holdMenu(false)
        check(not AKForeverTargeterMenu:IsShown())
    end
end)

scenario("a collect objective gets its row once a mob's tooltip has shown that objective", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    equal(rowFor(ns, DUST .. ":1"), nil, "nobody said who drops Gold Dust")

    state.units.mouseover = { name = "Kobold Miner", tooltip = {
        { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_OBJECTIVE, " - Gold Dust: 2/10" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    local dust = rowFor(ns, DUST .. ":1")
    check(dust, "learned from the tooltip")
    equal(dust.names[1], "Kobold Miner")
    equal(dust.text, "Kobold Miner"); equal(dust.progress, "2/10")
    equal(dust.marker, 6, "the next free marker")

    state.units.mouseover = { name = "Kobold Tunneler", tooltip = {
        { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_OBJECTIVE, "2/10 Gold Dust" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    dust = rowFor(ns, DUST .. ":1")
    equal(table.concat(dust.names, ","), "Kobold Miner,Kobold Tunneler", "every dropper is tried, in a stable order")
    check(dust.macro:find("/targetexact Kobold Miner\n/cleartarget [dead]\n/targetexact [noexists] Kobold Tunneler\n/cleartarget [dead]", 1, true), dust.macro)
    equal(dust.marker, 6, "and the marker stays the same")

    -- the living come first: a dead Miner at your feet does not stand in the way of a living Tunneler
    local deadMiner, tunneler = { name = "Kobold Miner", dead = true }, { name = "Kobold Tunneler" }
    state.mobs = { deadMiner, tunneler }
    Mock.click(frameFor(DUST .. ":1"))
    equal(state.target, tunneler, "the living one"); equal(tunneler.marker, 6); equal(deadMiner.marker, nil)
    -- and a living Miner is taken before a Tunneler is even asked for
    local miner = { name = "Kobold Miner" }
    state.mobs = { tunneler, miner }
    Mock.click(frameFor(DUST .. ":1"))
    equal(state.target, miner, "the first name that is alive")
    state.target, state.mobs = nil, {}

    -- a kill objective's mob seen under another name (the quest text said "Kobold Vermin")
    state.units.target = { name = "Kobold Vermin", tooltip = {
        { QUEST_TITLE, "Kobold Camp Cleanup" }, { QUEST_OBJECTIVE, "Kobold Vermin slain: 3/10" },
    } }
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(#rowFor(ns, KOBOLDS .. ":1").names, 1, "the same name is not added twice")
end)

scenario("what is NOT learned: untracked quests, another quest's line, a party member's progress, players", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    state.units.mouseover = { name = "Defias Pathstalker", tooltip = {
        { QUEST_TITLE, "Red Linen Goods" }, { QUEST_OBJECTIVE, "Red Linen Bandana: 0/6" }, -- not tracked
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    state.units.mouseover = { name = "Kobold Geomancer", tooltip = {
        { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_PLAYER, "Someoneelse" }, { QUEST_OBJECTIVE, "Gold Dust: 0/10" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    state.units.mouseover = { name = "Goldshire Rogue", isPlayer = true, tooltip = {
        { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_OBJECTIVE, "Gold Dust: 2/10" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    state.units.mouseover = { name = "Rabbit" } -- nothing to do with any quest
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, DUST .. ":1"), nil)
    equal(next(ns.db.learned or {}), nil, "nothing was learned")

    -- our own line under our own name counts
    state.units.mouseover = { name = "Kobold Miner", tooltip = {
        { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_PLAYER, "Purrdee" }, { QUEST_OBJECTIVE, "Gold Dust: 2/10" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    check(rowFor(ns, DUST .. ":1"), "our own progress line teaches")

    -- two tracked quests want the same thing: the tooltip's quest title says whose mob this is
    local MORE_DUST = 48
    state.quests[MORE_DUST] = { title = "More Gold Dust", objectives = { { text = "Gold Dust: 0/5", type = "item", fulfilled = 0, required = 5 } } }
    state.watched = { KOBOLDS, DUST, MORE_DUST }
    Mock.watchListChanged()
    state.units.mouseover = { name = "Kobold Digger", tooltip = {
        { QUEST_TITLE, "More Gold Dust" }, { QUEST_OBJECTIVE, "Gold Dust: 0/5" },
    } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(table.concat(rowFor(ns, MORE_DUST .. ":1").names, ","), "Kobold Digger")
    equal(table.concat(rowFor(ns, DUST .. ":1").names, ","), "Kobold Miner", "the other quest learned nothing from it")
end)

scenario("combat: the quest log changes mid-fight - numbers follow, a finished objective's row goes dim, new rows wait, nothing protected is touched", function()
    -- (the Miner was learned last session: markers go top to bottom from the start, and are then kept)
    local ns, state = start({ db = { learned = { [DUST] = { [1] = { ["Kobold Miner"] = true } } } } },
        function(s) s.watched = { DUST, KOBOLDS } end)
    local dustRow, verminRow, workerRow = frameFor(DUST .. ":1"), frameFor(KOBOLDS .. ":1"), frameFor(KOBOLDS .. ":2")
    check(dustRow and verminRow and workerRow)
    equal(rowFor(ns, DUST .. ":1").marker, 8); equal(rowFor(ns, KOBOLDS .. ":1").marker, 7); equal(rowFor(ns, KOBOLDS .. ":2").marker, 6)

    Mock.setCombat(true)
    state.quests[KOBOLDS].objectives[2].fulfilled = 3 -- three Kobold Workers down
    Mock.questLogChanged()
    equal(workerRow.progress:GetText(), "3/8", "the numbers follow: a text is not protected")
    equal(workerRow:GetAlpha(), 1)

    state.quests[KOBOLDS].objectives[1].fulfilled = 10 -- the last Kobold Vermin dies
    state.quests[KOBOLDS].objectives[1].finished = true
    Mock.questLogChanged()
    equal(verminRow:GetAlpha(), 0.35, "the finished objective's row goes dim at once")
    check(verminRow:IsShown(), "... but stays: a protected frame is not hidden in combat")
    equal(verminRow.progress:GetText(), "done")
    equal(select(5, workerRow:GetPoint(1)), -(22 + 2 * 20), "the row below does not move up: that is not allowed in a fight")

    state.watched = { DUST, KOBOLDS, BANDANAS } -- a quest tracked mid-fight
    ns.Quests:Learn(BANDANAS, 1, "Defias Pathstalker")
    Mock.watchListChanged()
    equal(rowFor(ns, BANDANAS .. ":1"), nil, "no new row during the fight")
    equal(ns.Panel.work.waitedForCombatEnd, 1)
    check(ns.Panel:Describe().pending)

    -- a click in combat still works: that is what secure buttons are for
    local miner = { name = "Kobold Miner" }
    state.mobs = { miner }
    Mock.click(dustRow)
    equal(state.target, miner)
    equal(miner.marker, 8)

    Mock.setCombat(false)
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "after the fight: the finished objective's row is gone")
    equal(rowFor(ns, KOBOLDS .. ":2").slot, 2, "the rows close up")
    equal(rowFor(ns, KOBOLDS .. ":2").marker, 6, "and keep their markers")
    local bandanas = rowFor(ns, BANDANAS .. ":1")
    check(bandanas, "the new quest has its row")
    equal(bandanas.slot, 3)
    equal(bandanas.marker, 7, "with the marker that became free")
    equal(frameFor(BANDANAS .. ":1"):GetAlpha(), 1)
end)

scenario("/akt off and on, /akt mark off, untracking a quest, turning one in", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    local slash = SlashCmdList.AKFOREVERTARGETER

    slash("mark off")
    local vermin = rowFor(ns, KOBOLDS .. ":1")
    equal(vermin.marker, nil)
    equal(vermin.macro, "/cleartarget\n/targetexact Kobold Vermin\n/cleartarget [dead]\n/targetlasttarget [noexists]", "targets only")
    equal(frameFor(KOBOLDS .. ":1").icon.__texture, "Interface\\Minimap\\Tracking\\Target")
    slash("mark on")
    equal(rowFor(ns, KOBOLDS .. ":1").marker, 8)

    slash("off")
    equal(rowCount(ns), 0)
    check(not AKForeverTargeterPanel:IsShown(), "no panel at all")
    slash("on")
    equal(rowCount(ns), 3)

    state.watched = { KOBOLDS } -- untracked
    Mock.watchListChanged()
    equal(rowFor(ns, DUST .. ":1"), nil)
    check(ns.db.learned[DUST], "untracking does not forget")

    Mock.fire("QUEST_REMOVED", DUST) -- turned in
    Mock.nextFrame()
    equal(ns.db.learned[DUST], nil, "a quest that left the log takes its learned mobs along")

    state.watched = {}
    Mock.watchListChanged()
    check(AKForeverTargeterPanel:IsShown(), "nothing to target: the panel stays up for the type-in box")
    equal(AKForeverTargeterPanel:GetHeight(), 22 + 8 + 26, "title and box, nothing else")
    equal(ns.Panel.state, "nothing to target")

    slash("forget")
    slash("status")
    slash("")
    check(#Mock.printed > 0)
end)

scenario("always smooth: quest log chatter with nothing new touches no protected frame; ten events in one frame are one update", function()
    local ns = start()
    local before, syncs = Mock.protectedWrites, ns.Panel.work.syncs
    for _ = 1, 10 do
        Mock.fire("QUEST_LOG_UPDATE")
    end
    equal(#Mock.timers, 1, "one update booked for the next frame, not ten")
    Mock.nextFrame()
    equal(ns.Panel.work.syncs, syncs + 1)
    equal(Mock.protectedWrites - before, 0, "no Show, no SetPoint, no SetAttribute: nothing")
    equal(#Mock.timers, 0, "and nothing keeps running: no timer, no polling")
    for _ = 1, 25 do
        Mock.questLogChanged()
    end
    equal(Mock.protectedWrites - before, 0)
    equal(ns.Panel:Describe().made, 2, "and no row is made twice")
end)

scenario("a client without the quest log API: quietly nothing", function()
    local ns = start({ noQuestLog = true })
    equal(ns.Panel.state, "nothing to target")
    check(AKForeverTargeterPanel:IsShown(), "the panel is up for the type-in box: a name typed in needs no quest log")
    SlashCmdList.AKFOREVERTARGETER("diag")
end)

scenario("secret values: an unreadable objective, turn-in state or unit means hands off - no error, no row", function()
    local ns, state = start({}, function(s)
        s.watched = { KOBOLDS, DUST, TURNIN }
        s.secretApis.objectiveText = true
        s.secretApis.readyForTurnIn = true
    end)
    equal(rowCount(ns), 0, "secret objective texts and a secret turn-in state")

    state.secretApis.objectiveText = nil
    state.secretApis.numbers = true
    Mock.questLogChanged()
    equal(rowCount(ns), 2, "the mobs are back")
    equal(rowFor(ns, KOBOLDS .. ":1").progress, "", "without numbers that cannot be read")
    equal(rowFor(ns, TURNIN .. ":turnin"), nil, "a quest whose turn-in state is unreadable gets no giver row")
    state.secretApis.readyForTurnIn = nil
    state.secretApis.numbers = nil
    Mock.questLogChanged()
    equal(rowCount(ns), 3)

    state.units.mouseover = { name = "Kobold Miner", tooltip = { { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_OBJECTIVE, "Gold Dust: 2/10" } } }
    state.secretApis.UnitName = true
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    state.secretApis.UnitName = nil
    state.secretApis.tooltipText = true
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, DUST .. ":1"), nil, "nothing learned from what could not be read")

    state.secretApis.GetRaidTargetIndex = true
    state.secretApis.tooltipText = nil
    state.mobs = { { name = "Kobold Vermin" } }
    Mock.click(frameFor(KOBOLDS .. ":1")) -- the click log copes with a secret marker
end)

scenario("nothing opens the marker menu but the key you bound to it", function()
    local ns, state = start({ bindingKey = "SHIFT-T" })
    local menu = AKForeverTargeterMenu
    equal(ns:GetOption("menuModifier"), "off", "no modifier unless you ask for one")
    equal(ns.MarkerMenu:Describe().driver, "none", "and so nothing is watching your keys")

    -- every modifier there is, held: the menu stays where it is
    for _, key in ipairs({ "alt", "ctrl", "shift" }) do
        Mock.setModifier(key, true)
        check(not menu:IsShown(), "a held " .. key .. " is yours, not ours")
    end
    for _, key in ipairs({ "alt", "ctrl", "shift" }) do
        Mock.setModifier(key, false)
    end

    -- the binding, though, opens it at the mouse
    Mock.cursor(640, 480)
    AKForeverTargeter_ToggleMenu()
    check(menu:IsShown(), "the key you bound")
    equal(select(4, menu:GetPoint(1)), 640)
    AKForeverTargeter_ToggleMenu()
    check(not menu:IsShown(), "and it toggles")
end)

scenario("a modifier can be asked for as well: held, it opens at the mouse and STAYS - a stray key-up cannot take it away", function()
    local ns, state = start({ bindingKey = "SHIFT-T" })
    wantModifier()
    local menu = AKForeverTargeterMenu
    check(menu and not menu:IsShown(), "built hidden")
    equal(ns.MarkerMenu:Describe().cells, 9)
    equal(ns.MarkerMenu:Describe().driver, "[combat,mod:alt,mod:shift] show; [combat] hide",
        "the driver only has a say in combat - out of combat it can never take the menu away")
    equal(ns.MarkerMenu:Describe().sticky, true)

    local boar = { name = "Stonetusk Boar" }
    -- the vermin already wears the marker we are about to put on the boar, so the "one at a time"
    -- rule has something to take away (cell 9 is the star, bottom right - see MarkerMenu.lua's grid)
    state.mobs = { boar, { name = "Kobold Vermin", marker = 1 } }
    state.target = boar

    Mock.cursor(300, 200)
    holdMenu(true)
    check(menu:IsShown(), "opened by us, at once")
    local point, relativeTo, relativePoint, x, y = menu:GetPoint(1)
    equal(point, "CENTER"); equal(relativeTo, nil); equal(relativePoint, "BOTTOMLEFT"); equal(x, 300); equal(y, 200)

    -- the game hands out a stray key-up for Ctrl / Shift while you hold them; the menu must not care
    holdMenu(false)
    check(menu:IsShown(), "still there: sticky")
    equal(ns.MarkerMenu.work.keptOpen, 2, "two keys released, two strays survived")
    equal(select(4, menu:GetPoint(1)), 300, "and it did not jump anywhere")
    holdMenu(true)
    check(menu:IsShown())

    Mock.click(AKForeverTargeterMenuCell9) -- bottom right: the star
    equal(boar.marker, 1)
    equal(state.mobs[2].marker, nil, "a marker is on one unit at a time")
    check(not menu:IsShown(), "a pick closes it")

    holdMenu(true)
    Mock.click(AKForeverTargeterMenuCell9)
    equal(boar.marker, 1, "picking the marker it already has leaves it on")
    holdMenu(true)
    Mock.click(AKForeverTargeterMenuCell5) -- the middle: clear
    equal(boar.marker, nil)
    holdMenu(true)
    Mock.click(AKForeverTargeterMenuCell2) -- top middle: the cross
    equal(boar.marker, 7)
    holdMenu(true)
    Mock.click(AKForeverTargeterMenuCell7, "RightButton") -- any cell, right button: clear
    equal(boar.marker, nil, "a right-click on any cell clears the target's marker")

    -- a click somewhere else closes it
    holdMenu(true)
    state.mouseOver = menu
    Mock.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(menu:IsShown(), "a click on the menu itself does not")
    state.mouseOver = nil
    Mock.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not menu:IsShown())
    holdMenu(false)
end)

scenario("one grid, three buttons: left = over the target's head, middle = Blizzard's placement circle for the ground marker of the same shape, right = clears both", function()
    local ns, state = start({ bindingKey = "SHIFT-T" })
    local menu = AKForeverTargeterMenu
    equal(ns.MarkerMenu:Describe().cells, 9, "one grid")
    -- Forever answered a "/wm 8" macro with "You can't do that right now" while the raid frame's own World
    -- Markers menu worked: the middle button is Blizzard's worldmarker action, the raid frame's very call
    equal(AKForeverTargeterMenuCell1:GetAttribute("type3"), "worldmarker", "middle = Blizzard's worldmarker action, not a /wm macro")
    equal(AKForeverTargeterMenuCell1:GetAttribute("action3"), "set")
    equal(AKForeverTargeterMenuCell5:GetAttribute("action3"), "clear", "the middle cell clears them all")
    equal(AKForeverTargeterMenuCell5:GetAttribute("marker3"), nil)
    equal(ns.MarkerMenu:Describe().groundMarkers, "unknown", "a client without IsRaidMarkerSystemEnabled")
    local boar = { name = "Stonetusk Boar", marker = 8 }
    state.mobs = { boar }
    state.target = boar

    -- each icon lands on the world marker of its own shape (1 square, 2 triangle, 3 diamond, 4 cross,
    -- 5 star, 6 circle, 7 moon, 8 skull)
    local expected = { [1] = 8, [2] = 4, [3] = 1, [4] = 7, [6] = 2, [7] = 3, [8] = 6, [9] = 5 }
    for position, world in pairs(expected) do
        AKForeverTargeter_ToggleMenu()
        Mock.click(_G["AKForeverTargeterMenuCell" .. position], "MiddleButton")
        equal(state.placingGround, world, "middle-click on cell " .. position)
        check(not menu:IsShown(), "the menu gets out of the way of the placement circle")
        Mock.placeGround()
    end
    for world = 1, 8 do
        check(state.ground[world], "world marker " .. world .. " is down")
    end
    equal(boar.marker, 8, "a middle-click never touches the target's marker")

    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuCell1, "RightButton") -- the skull, right button
    equal(boar.marker, nil, "a right-click takes the target's marker off")
    equal(state.ground[8], nil, "and that cell's ground marker")
    check(state.ground[4], "and no other ground marker")

    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuCell2) -- the cross, left button
    equal(boar.marker, 7, "a left-click marks the target")
    check(state.ground[4], "and leaves the ground alone")
    equal(state.placingGround, nil, "with no circle")

    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuCell5, "MiddleButton") -- the middle cell, middle button
    for world = 1, 8 do
        equal(state.ground[world], nil, "the middle cell clears world marker " .. world)
    end
    equal(boar.marker, 7, "but not the target's")
    AKForeverTargeter_ToggleMenu()
    state.ground[3] = true
    Mock.click(AKForeverTargeterMenuCell5, "RightButton")
    equal(boar.marker, nil, "right on the middle cell: the target's marker")
    equal(state.ground[3], nil, "and every ground marker")
end)

scenario("a row of four pings under the grid: at your target, or with none at the ground under the mouse; Blizzard's ping art; pings switched off in the options say so", function()
    local ns, state = start({ bindingKey = "SHIFT-T" })
    local menu = AKForeverTargeterMenu
    equal(ns.MarkerMenu:Describe().pings, 4)
    local words = { "attack", "warning", "onmyway", "assist" }
    for index, word in ipairs(words) do
        local button = _G["AKForeverTargeterMenuPing" .. index]
        check(button and button.__protected, "ping " .. word .. " is a secure button")
        equal(button.ping, word)
    end
    local cellBottom = select(5, AKForeverTargeterMenuCell7:GetPoint(1)) - 30
    check(select(5, AKForeverTargeterMenuPing1:GetPoint(1)) < cellBottom, "the row sits under the grid")

    local boar = { name = "Stonetusk Boar" }
    state.mobs = { boar }
    state.target = boar
    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuPing1)
    equal(state.pings[1].word, "attack"); equal(state.pings[1].at, "Stonetusk Boar", "at the target")
    check(not menu:IsShown(), "a ping closes the menu")
    equal(boar.marker, nil, "and marks nothing")

    state.target = nil
    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuPing3)
    equal(state.pings[2].word, "onmyway"); equal(state.pings[2].at, "cursor", "no target: the ground under the mouse")

    Mock.printed = {}
    state.cvars.enablePings = false
    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuPing2)
    check(table.concat(Mock.printed, "\n"):find("pings are switched off", 1, true), "switched off in the options: it says so")
    equal(ns.MarkerMenu:Describe().pingsOff, true)
end)

scenario("a middle-click that cannot place a ground marker says why: switched off, no group, a raid without the rank - and nothing when nothing stands in the way", function()
    local ns, state = start({ bindingKey = "SHIFT-T" })
    local menu = AKForeverTargeterMenu
    local function middle()
        Mock.printed = {}
        AKForeverTargeter_ToggleMenu()
        Mock.click(AKForeverTargeterMenuCell1, "MiddleButton")
        return table.concat(Mock.printed, "\n")
    end
    check(middle():find("need a group", 1, true), "solo: a group is needed")
    equal(ns.MarkerMenu.work.groundClicks, 1, "the middle-click is counted")

    _G.IsInGroup = function() return true end
    equal(middle(), "", "in a party with nothing known against it: no word")
    _G.IsInRaid = function() return true end
    _G.UnitIsGroupLeader = function() return false end
    _G.UnitIsGroupAssistant = function() return false end
    check(middle():find("leader or an assistant", 1, true), "a raid without the rank")
    _G.UnitIsGroupAssistant = function() return true end
    equal(middle(), "", "an assistant may")
    _G.IsRaidMarkerSystemEnabled = function() return false end
    check(middle():find("switched off", 1, true), "a client without ground markers says so first")
    equal(ns.MarkerMenu:Describe().groundMarkers, "off")

    Mock.printed = {}
    AKForeverTargeter_ToggleMenu()
    Mock.click(AKForeverTargeterMenuCell1) -- left
    equal(#Mock.printed, 0, "a left-click never talks about the ground")
    check(not menu:IsShown())
    -- (not mock globals: the next scenario's fresh client would keep them)
    _G.IsInRaid, _G.UnitIsGroupLeader, _G.UnitIsGroupAssistant, _G.IsRaidMarkerSystemEnabled = nil, nil, nil, nil
end)

scenario("the marker menu in combat: Blizzard's state driver shows it while the keys are held, at its spot", function()
    local ns, state = start()
    wantModifier() -- in a fight a modifier is the ONLY way: a binding cannot show a protected frame then
    local menu = AKForeverTargeterMenu
    local boar = { name = "Stonetusk Boar" }
    state.mobs = { boar }
    state.target = boar

    Mock.setCombat(true)
    Mock.cursor(900, 700)
    holdMenu(true)
    check(menu:IsShown(), "shown by the driver in combat")
    equal(select(3, menu:GetPoint(1)), "CENTER", "at its spot, not at the mouse: it cannot be moved in a fight")
    Mock.click(AKForeverTargeterMenuCell1)
    equal(boar.marker, 8, "the skull, in combat")
    check(menu:IsShown(), "a pick does not close it in a fight: hiding is not ours to do")
    Mock.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(menu:IsShown(), "and neither does a click elsewhere")
    holdMenu(false)
    check(not menu:IsShown(), "released: hidden by the driver")
    Mock.setCombat(false)

    -- what the driver left behind is cleared, so the menu opens again out of combat
    holdMenu(true)
    check(menu:IsShown())
    equal(AKForeverTargeterMenu.__attributes.statehidden, nil)
    holdMenu(false)
    Mock.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
end)

scenario("the marker menu: a pair of keys that belongs to nobody else, 'sticky off', and none at all", function()
    local ns = start()
    local menu = AKForeverTargeterMenu
    SlashCmdList.AKFOREVERTARGETER("menu mod alt-shift")
    equal(ns.MarkerMenu:Describe().driver, "[combat,mod:alt,mod:shift] show; [combat] hide")
    Mock.setModifier("alt", true)
    check(not menu:IsShown(), "half the combination is not the combination")
    Mock.setModifier("shift", true)
    check(menu:IsShown(), "both: there it is")
    Mock.setModifier("shift", false)
    check(menu:IsShown(), "sticky")
    Mock.setModifier("alt", false)
    Mock.fire("GLOBAL_MOUSE_DOWN", "LeftButton")
    check(not menu:IsShown())

    SlashCmdList.AKFOREVERTARGETER("menu sticky off")
    equal(ns.MarkerMenu:Describe().sticky, false)
    Mock.setModifier("alt", true); Mock.setModifier("shift", true)
    check(menu:IsShown())
    Mock.setModifier("shift", false)
    check(not menu:IsShown(), "'sticky off': it goes as the keys go")
    Mock.setModifier("alt", false)
    SlashCmdList.AKFOREVERTARGETER("menu sticky on")

    Mock.cursor(1200, 300)
    SlashCmdList.AKFOREVERTARGETER("menu spot")
    equal(ns.cdb.options.menuSpot.x, 1200)
    Mock.setCombat(true)
    Mock.cursor(50, 50)
    Mock.setModifier("alt", true); Mock.setModifier("shift", true)
    equal(select(4, menu:GetPoint(1)), 1200, "in combat it appears at the spot you chose")
    equal(select(5, menu:GetPoint(1)), 300)
    Mock.setModifier("alt", false); Mock.setModifier("shift", false)
    Mock.setCombat(false)
    SlashCmdList.AKFOREVERTARGETER("menu spot reset")
    equal(ns.cdb.options.menuSpot, nil)

    SlashCmdList.AKFOREVERTARGETER("menu mod nonsense")
    check(Mock.printed[#Mock.printed]:find("alt-shift", 1, true), "the usage lists the pairs")
    SlashCmdList.AKFOREVERTARGETER("menu mod off")
    equal(ns.MarkerMenu:Describe().driver, "none")
    equal(#Mock.stateDrivers, 0, "the driver is gone")
    Mock.setModifier("alt", true)
    check(not menu:IsShown())
    Mock.setModifier("alt", false)

    -- a modifier change during a fight waits for its end (registering a driver is protected)
    Mock.setCombat(true)
    SlashCmdList.AKFOREVERTARGETER("menu mod ctrl-shift")
    equal(#Mock.stateDrivers, 0)
    Mock.setCombat(false)
    equal(ns.MarkerMenu:Describe().driver, "[combat,mod:ctrl,mod:shift] show; [combat] hide")
end)

scenario("logged in during a fight: nothing protected is built until it is over", function()
    local ns, state = Mock.install({})
    state.quests, state.watched = quests(), { KOBOLDS }
    state.inCombat = true
    Mock.login()
    Mock.nextFrame()
    equal(AKForeverTargeterMenu, nil)
    equal(AKForeverTargeterPanel, nil)
    Mock.setCombat(false)
    check(AKForeverTargeterMenu, "the menu is built after the fight")
    check(rowFor(ns, KOBOLDS .. ":1"), "and so is the panel")
end)

scenario("the quest giver: the names in a sentence", function()
    local ns = start()
    local names = ns.Quests.NamesFromText
    equal(table.concat(names("Speak with Holt Thunderhorn on Hunter Rise in Thunder Bluff."), "|"), "Holt Thunderhorn|Hunter Rise|Thunder Bluff")
    equal(table.concat(names("Return to Chief Hawkwind in Camp Narache."), "|"), "Chief Hawkwind|Camp Narache")
    equal(table.concat(names("Bring the head to Marshal Dughan."), "|"), "Marshal Dughan")
    equal(table.concat(names("Take the supplies back to the camp."), "|"), "", "no name, no row")
    equal(table.concat(names("Report to Kadrak of the Warsong Outriders, at the lumber camp."), "|"), "Kadrak of the Warsong Outriders")
    equal(#names(Mock.SECRET), 0)
end)

scenario("a quest ready to turn in gets a row for its giver: the NPC remembered when it was accepted, or the names in its line", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, TURNIN } end)
    local giver = rowFor(ns, TURNIN .. ":turnin")
    check(giver, "a row for the quest that is ready")
    equal(giver.kind, "giver")
    equal(giver.slot, 3, "after the quest's objectives... which a finished quest no longer lists")
    equal(rowFor(ns, TURNIN .. ":1"), nil)
    equal(table.concat(giver.names, "|"), "Holt Thunderhorn|Hunter Rise|Thunder Bluff", "every name in the line: a place finds nobody")
    equal(giver.text, "Holt Thunderhorn"); equal(giver.progress, "turn in")
    equal(giver.marker, nil, "a quest giver is never marked")
    equal(giver.macro, "/cleartarget\n/targetexact Holt Thunderhorn\n/targetexact Hunter Rise\n/targetexact Thunder Bluff\n/targetlasttarget [noexists]")
    equal(frameFor(TURNIN .. ":turnin").icon.__atlas, "QuestTurnin", "the turn-in '?'")
    equal(rowFor(ns, KOBOLDS .. ":1").marker, 8, "the mobs keep their markers")

    local holt = { name = "Holt Thunderhorn" }
    state.mobs = { holt }
    Mock.click(frameFor(TURNIN .. ":turnin"))
    equal(state.target, holt)
    equal(holt.marker, nil)

    -- a quest accepted from an NPC remembers him - first in line
    local ANOTHER = 301
    state.quests[ANOTHER] = { title = "Wildmane Totem", objectives = {}, complete = true, completionText = "Return to the camp." }
    Mock.acceptQuest(ANOTHER, "Mull Thunderhorn")
    equal(ns.db.givers[ANOTHER], "Mull Thunderhorn")
    state.watched = { KOBOLDS, TURNIN, ANOTHER }
    Mock.watchListChanged()
    equal(table.concat(rowFor(ns, ANOTHER .. ":turnin").names, "|"), "Mull Thunderhorn", "the line names nobody, the giver is known anyway")
    Mock.acceptQuest(TURNIN, "Holt Thunderhorn")
    equal(table.concat(rowFor(ns, TURNIN .. ":turnin").names, "|"), "Holt Thunderhorn|Hunter Rise|Thunder Bluff", "known and named: once")

    Mock.fire("QUEST_REMOVED", ANOTHER)
    Mock.nextFrame()
    equal(ns.db.givers[ANOTHER], nil, "turned in: forgotten")
    SlashCmdList.AKFOREVERTARGETER("forget")
    equal(next(ns.db.givers), nil)
end)

scenario("one key for any of them: the first mob on the list that is around is targeted and marked with its own marker; a giver last, unmarked", function()
    local ns, state = start({ anyKey = "T" }, function(s) s.watched = { KOBOLDS, DUST, TURNIN } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    equal(_G["BINDING_NAME_CLICK AKForeverTargeterAnyButton:LeftButton"], "Target any of them (the first around)")
    local any = AKForeverTargeterAnyButton
    check(any and any:IsVisible() and any:GetAlpha() == 0, "an invisible secure button the key clicks")
    equal(ns.Panel:Describe().any.boundTo, "T")
    equal(any:GetAttribute("macrotext"), "/cleartarget\n/targetexact [noexists] Kobold Vermin\n/cleartarget [dead]\n/tm [exists,nodead] ~8\n"
        .. "/targetexact [noexists] Kobold Worker\n/cleartarget [dead]\n/tm [exists,nodead] ~7\n/targetexact [noexists] Kobold Miner\n/cleartarget [dead]\n/tm [exists,nodead] ~6\n"
        .. "/targetexact [noexists] Holt Thunderhorn\n/targetexact [noexists] Hunter Rise\n/targetexact [noexists] Thunder Bluff\n/targetlasttarget [noexists]",
        "a quest mob found dead is let go of; a quest giver is never dead")

    local boar, vermin, worker = { name = "Stonetusk Boar" }, { name = "Kobold Vermin" }, { name = "Kobold Worker" }
    local miner, holt = { name = "Kobold Miner" }, { name = "Holt Thunderhorn" }
    state.target = boar
    state.mobs = { boar }
    Mock.click(any)
    equal(state.target, boar, "nobody of interest around: the target stays")

    state.mobs = { boar, worker, vermin }
    Mock.click(any)
    equal(state.target, vermin, "the first on the list that is around")
    equal(vermin.marker, 8); equal(worker.marker, nil, "only the one targeted is marked")

    state.mobs = { worker, miner }
    Mock.click(any)
    equal(state.target, worker); equal(worker.marker, 7)
    state.mobs = { miner }
    Mock.click(any)
    equal(state.target, miner); equal(miner.marker, 6)

    state.mobs = { holt }
    Mock.click(any)
    equal(state.target, holt, "the quest giver, when no mob is around")
    equal(holt.marker, nil, "and never marked")

    -- the living come first: a dead Vermin at your feet does not keep the key from the living Worker
    local deadVermin = { name = "Kobold Vermin", dead = true }
    worker.marker = nil
    state.target, state.mobs = boar, { boar, deadVermin, worker }
    Mock.click(any)
    equal(state.target, worker, "the corpse is let go of, the next name gets its turn")
    equal(worker.marker, 7); equal(deadVermin.marker, nil, "no marker on a corpse")
    -- and with nothing but corpses around, nothing is marked
    state.target, state.mobs = boar, { boar, deadVermin }
    Mock.click(any)
    equal(deadVermin.marker, nil); equal(boar.marker, nil)

    vermin.marker = 1
    state.mobs = { vermin }
    Mock.click(any)
    equal(vermin.marker, 1, "a mob that already carries a marker keeps it")

    -- the key's macro follows the list - after a fight, not during
    Mock.setCombat(true)
    state.watched = { KOBOLDS, DUST, TURNIN, BANDANAS }
    ns.Quests:Learn(BANDANAS, 1, "Defias Pathstalker")
    Mock.watchListChanged()
    check(not any:GetAttribute("macrotext"):find("Pathstalker", 1, true), "waits for the fight to end")
    Mock.setCombat(false)
    check(any:GetAttribute("macrotext"):find("/targetexact [noexists] Defias Pathstalker", 1, true))
    SlashCmdList.AKFOREVERTARGETER("mark off")
    check(not any:GetAttribute("macrotext"):find("/tm", 1, true), "marking off: the key only targets")
    SlashCmdList.AKFOREVERTARGETER("status")
    check(Mock.printed[#Mock.printed]:find("T (Key Bindings", 1, true), "status tells the key")
end)

scenario("hide a row with a right-click, lower its priority with Shift + right-click; both wait for a fight to end", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    local boar = { name = "Stonetusk Boar" }
    state.mobs = { boar, { name = "Kobold Vermin" } }
    state.target = boar

    Mock.rightClick(frameFor(KOBOLDS .. ":1"))
    equal(state.target, boar, "a right-click runs no secure action")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "the row is hidden")
    equal(ns.db.hidden[KOBOLDS .. ":1"], true)
    equal(rowFor(ns, KOBOLDS .. ":2").slot, 1, "the rows close up")
    equal(rowFor(ns, KOBOLDS .. ":2").marker, 7, "and keep their markers")
    check(not AKForeverTargeterAnyButton:GetAttribute("macrotext"):find("Kobold Vermin", 1, true), "the any key skips it too")
    equal(ns.Panel.state, "2 target(s) of interest, 1 hidden")
    equal(ns.Panel.header.note.__text, "1 hidden", "the note beside the title counts it")
    SlashCmdList.AKFOREVERTARGETER("hidden")
    check(Mock.printed[#Mock.printed]:find("1|r  Kobold Vermin  (Kobold Camp Cleanup)", 1, true), "the list names it")
    SlashCmdList.AKFOREVERTARGETER("unhide 7")
    check(Mock.printed[#Mock.printed]:find("no hidden row number 7", 1, true))
    Mock.rightClick(frameFor(KOBOLDS .. ":2")) -- a second one hidden
    equal(ns.Panel.state, "1 target(s) of interest, 2 hidden")
    SlashCmdList.AKFOREVERTARGETER("unhide 2")
    equal(ns.Panel.state, "2 target(s) of interest, 1 hidden", "one back, the other still hidden")
    check(rowFor(ns, KOBOLDS .. ":2") and not rowFor(ns, KOBOLDS .. ":1"), "the second on the list, not the first")
    equal(rowFor(ns, KOBOLDS .. ":2").marker, 8, "(markers are given afresh to a row that comes back)")
    SlashCmdList.AKFOREVERTARGETER("unhide 1")
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 1, "back on top")
    equal(rowFor(ns, KOBOLDS .. ":1").marker, 7)
    equal(ns.Panel.header.note.__text, "", "nothing to note"); equal(ns.Panel.header.title.__text, "Targets of interest")

    -- a right-click on the panel itself brings everything back
    Mock.rightClick(frameFor(KOBOLDS .. ":1"))
    Mock.rightClick(frameFor(KOBOLDS .. ":2"))
    equal(ns.Panel.state, "1 target(s) of interest, 2 hidden")
    Mock.runScript(AKForeverTargeterPanel, "OnMouseUp", "LeftButton")
    equal(ns.Panel.state, "1 target(s) of interest, 2 hidden", "a left-click on the panel does nothing")
    Mock.runScript(AKForeverTargeterPanel, "OnMouseUp", "RightButton")
    equal(rowCount(ns), 3, "all back")
    SlashCmdList.AKFOREVERTARGETER("hidden")
    check(Mock.printed[#Mock.printed]:find("nothing is hidden", 1, true))
    SlashCmdList.AKFOREVERTARGETER("unhide")

    Mock.rightClick(frameFor(KOBOLDS .. ":1"), true) -- Shift: lower its priority
    equal(ns.db.deprio[KOBOLDS .. ":1"], true)
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 3, "last")
    equal(rowFor(ns, KOBOLDS .. ":2").slot, 1); equal(rowFor(ns, DUST .. ":1").slot, 2)
    local macro = AKForeverTargeterAnyButton:GetAttribute("macrotext")
    check(macro:find("Kobold Worker", 1, true) < macro:find("Kobold Vermin", 1, true), "the any key tries it last")
    Mock.rightClick(frameFor(KOBOLDS .. ":1"), true) -- and back
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 1)
    equal(ns.db.deprio[KOBOLDS .. ":1"], nil)

    -- in a fight nothing protected moves: the hidden row dims, the lowered one stays put - until it is over
    Mock.setCombat(true)
    Mock.rightClick(frameFor(KOBOLDS .. ":1"))
    check(frameFor(KOBOLDS .. ":1"):IsShown(), "still shown")
    equal(frameFor(KOBOLDS .. ":1"):GetAlpha(), 0.35, "but dim")
    equal(frameFor(KOBOLDS .. ":1").progress:GetText(), "hidden")
    equal(ns.Panel.header.note.__text, "1 hidden", "the note follows in a fight: a text is not protected")
    Mock.runScript(AKForeverTargeterPanel, "OnMouseUp", "RightButton")
    equal(frameFor(KOBOLDS .. ":1"):GetAlpha(), 1, "brought back: the row is bright again, and stays where it is")
    Mock.rightClick(frameFor(KOBOLDS .. ":1"))
    Mock.rightClick(frameFor(KOBOLDS .. ":2"), true)
    equal(rowFor(ns, KOBOLDS .. ":2").slot, 2, "not moved in a fight")
    Mock.setCombat(false)
    equal(rowFor(ns, KOBOLDS .. ":1"), nil)
    equal(rowFor(ns, DUST .. ":1").slot, 1)
    equal(rowFor(ns, KOBOLDS .. ":2").slot, 2, "lowered: after the Miner now")

    -- a quest that is turned in takes its flags along
    Mock.fire("QUEST_REMOVED", KOBOLDS)
    Mock.nextFrame()
    equal(ns.db.hidden[KOBOLDS .. ":1"], nil); equal(ns.db.deprio[KOBOLDS .. ":2"], nil)
end)

scenario("only what is here: a quest whose business is in another zone takes no row, and the title says so", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    equal(rowCount(ns), 3)
    equal(ns.Panel.header.note.__text, "", "nothing to note"); equal(ns.Panel.header.title.__text, "Targets of interest")

    -- the kobold camp is behind you now
    Mock.setElsewhere(KOBOLDS, true)
    equal(rowCount(ns), 1, "only the quest whose business is here")
    check(rowFor(ns, DUST .. ":1") and not rowFor(ns, KOBOLDS .. ":1"))
    equal(ns.Panel.header.note.__text, "1 elsewhere")
    equal(ns.Panel.state, "1 target(s) of interest, 1 quest(s) elsewhere")
    check(ns.Panel:Describe().zoneNote:find("map 1411", 1, true), "the report says which map decided it")
    check(not AKForeverTargeterAnyButton:GetAttribute("macrotext"):find("Kobold Vermin", 1, true),
        "and the any-target key does not reach for them either")

    -- walk back and they are there again
    Mock.setElsewhere(KOBOLDS, false)
    equal(rowCount(ns), 3)
    equal(rowFor(ns, KOBOLDS .. ":1").marker, 8, "with their markers")

    -- or walk to where they are: the panel follows the player, not the quest
    Mock.setElsewhere(KOBOLDS, true)
    Mock.setPlayerMap(1413)
    equal(rowCount(ns), 2, "the kobolds are here now, the gold dust is not")
    check(rowFor(ns, KOBOLDS .. ":1") and not rowFor(ns, DUST .. ":1"))

    -- a flight home: the zone events fire at the borders in the air, the landing fires none - the ride's
    -- end (PLAYER_CONTROL_GAINED) is when the map is read again
    Mock.state.playerMap = 1411
    equal(rowCount(ns), 2, "landed, and nothing has said so yet: the rows of the zone you left are still there")
    Mock.fire("PLAYER_CONTROL_GAINED")
    Mock.nextFrame()
    equal(rowCount(ns), 1, "the ride's end re-reads the map: the kobolds are elsewhere again")
    check(rowFor(ns, DUST .. ":1") and not rowFor(ns, KOBOLDS .. ":1"))

    Mock.setPlayerMap(1411)
    Mock.setElsewhere(KOBOLDS, false)

    -- switched off, everything tracked gets a row wherever it is
    Mock.setElsewhere(KOBOLDS, true)
    SlashCmdList.AKFOREVERTARGETER("zone off")
    equal(rowCount(ns), 3)
    equal(ns.Panel.header.note.__text, "", "nothing to note"); equal(ns.Panel.header.title.__text, "Targets of interest")
    SlashCmdList.AKFOREVERTARGETER("zone on")
    equal(rowCount(ns), 1)
    check(Mock.printed[#Mock.printed]:find("1 quest(s) left out", 1, true))
end)

scenario("a mob's tooltip is read once, not every time the cursor crosses it", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS } end)

    -- count the expensive call: in the game C_TooltipInfo.GetUnit builds a real tooltip
    local builds, real = 0, C_TooltipInfo.GetUnit
    C_TooltipInfo.GetUnit = function(...)
        builds = builds + 1
        return real(...)
    end

    local function hover(name)
        state.units.mouseover = { name = name, tooltip = {
            { QUEST_TITLE, "Kobold Camp Cleanup" },
            { QUEST_OBJECTIVE, "Kobold Miner slain: 3/8" },
        } }
        Mock.fire("UPDATE_MOUSEOVER_UNIT")
    end

    hover("Kobold Miner")
    equal(builds, 1, "the first look reads it")
    -- (what it LEARNS from a tooltip has scenarios of its own; this one is about how often it looks)

    for _ = 1, 20 do
        hover("Kobold Miner")
    end
    equal(builds, 1, "twenty more passes of the cursor cost nothing")

    hover("Kobold Tunneler")
    equal(builds, 2, "a different mob is still read")

    -- but anything that changes what a tooltip MEANS makes them all worth reading again
    Mock.fire("QUEST_ACCEPTED", 999)
    hover("Kobold Miner")
    equal(builds, 3, "a quest taken: read it again")

    Mock.fire("UNIT_QUEST_LOG_CHANGED", "player")
    hover("Kobold Miner")
    equal(builds, 4, "an objective moving on: again")

    C_TooltipInfo.GetUnit = real
end)

scenario("standing in a city: its own map carries no quests, so the zone it sits in decides", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    state.quests[KOBOLDS].map = 1411 -- Durotar
    state.quests[DUST].map = 1413    -- the Barrens
    Mock.setPlayerMap(1454)          -- Orgrimmar: nothing is placed on the city map at all

    equal(#(C_QuestLog.GetQuestsOnMap(1454)), 0, "the client really does place nothing here")
    check(ns.Panel:Describe().zoneNote:find("1454+1411", 1, true), "so Durotar was asked as well")
    check(rowFor(ns, KOBOLDS .. ":1"), "Durotar's business shows in Orgrimmar")
    equal(rowFor(ns, DUST .. ":1"), nil, "a Southsea Brigand from the Barrens does NOT")

    -- the walk stops at the continent: Kalimdor would hold every zone on it
    Mock.setPlayerMap(1411)
    check(rowFor(ns, KOBOLDS .. ":1")); equal(rowFor(ns, DUST .. ":1"), nil)
end)

scenario("an empty answer is an answer: nothing here means nothing on the panel", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    state.quests[KOBOLDS].map = 1413
    state.quests[DUST].map = 1413
    Mock.setPlayerMap(1454) -- a city with nothing of yours in it or around it

    equal(rowCount(ns), 0, "not one row: 'nothing here' is not the same as 'I could not tell'")
    equal(ns.Panel:Describe().elsewhere, 2, "and the title counts them as elsewhere, not as missing")

    -- a client that cannot answer at all is still given the benefit of the doubt
    state.noQuestsOnMap = true
    Mock.watchListChanged()
    check(rowCount(ns) > 0, "unreadable still shows everything")
end)

scenario("a client that will not say which map you are in leaves every row where it is", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST } end)
    ns.Quests:Learn(DUST, 1, "Kobold Miner")
    Mock.setElsewhere(KOBOLDS, true)
    equal(rowCount(ns), 1, "to begin with, the filter works")

    -- the client will not name the player's map
    state.secretApis.playerMap = true
    Mock.watchListChanged()
    equal(rowCount(ns), 3, "so nothing is hidden")
    check(ns.Panel:Describe().zoneNote:find("which map you are in", 1, true))
    state.secretApis.playerMap = nil

    -- it names the map but places nothing on it (an instance, a new map it has no data for)
    state.noQuestsOnMap = true
    Mock.watchListChanged()
    equal(rowCount(ns), 3)
    state.noQuestsOnMap = nil

    -- an older client without the call at all
    local saved = C_QuestLog.GetQuestsOnMap
    C_QuestLog.GetQuestsOnMap = nil
    Mock.watchListChanged()
    equal(rowCount(ns), 3)
    check(ns.Panel:Describe().zoneNote:find("has no C_Map", 1, true))
    C_QuestLog.GetQuestsOnMap = saved

    -- "on the map the client is showing" is NOT what decides it: that flag is true for the Barrens too
    Mock.watchListChanged()
    equal(rowCount(ns), 1, "the player's own map decides")
end)

scenario("a quest ready to turn in is never hidden by the zone: it is the row you most want when you walk in", function()
    local ns, state = start({}, function(s)
        s.quests[TURNIN] = { title = "The Hunter's Way", objectives = {}, complete = true,
            completionText = "Speak with Holt Thunderhorn on Hunter Rise in Thunder Bluff." }
        s.watched = { KOBOLDS, TURNIN }
    end)
    -- the client does not place the finished quest on the map you are in - as Thrall's did not
    Mock.setElsewhere(TURNIN, true)
    Mock.setElsewhere(KOBOLDS, true)
    equal(rowCount(ns), 1, "the kobolds go, the turn-in stays")
    check(rowFor(ns, TURNIN .. ":turnin"))
    equal(select(2, ns.Quests:IsHere(TURNIN)), "ready to turn in")
end)

scenario("the quest giver is learned from any dialog you open, not only from accepting", function()
    local ns, state = start({}, function(s)
        s.quests[TURNIN] = { title = "Hidden Enemies", objectives = {}, complete = true } -- no completion text at all
        s.watched = { TURNIN }
    end)
    equal(ns.Quests:GiverNames(TURNIN), nil, "nothing to go on: no row")
    equal(rowCount(ns), 0)

    -- you found him yourself and opened the turn-in
    Mock.questDialog("QUEST_COMPLETE", TURNIN, "Thrall")
    equal(ns.db.givers[TURNIN], "Thrall")
    equal(table.concat(ns.Quests:GiverNames(TURNIN), "|"), "Thrall")
    equal(rowCount(ns), 1, "and from now on the panel points you at him")
    equal(rowFor(ns, TURNIN .. ":turnin").text, "Thrall")

    -- the offer page and the progress page count too
    local OTHER = 777
    state.quests[OTHER] = { title = "Another", objectives = {}, complete = true }
    state.watched = { TURNIN, OTHER }
    Mock.questDialog("QUEST_PROGRESS", OTHER, "Gazlowe")
    equal(ns.db.givers[OTHER], "Gazlowe")
end)

scenario("mousing over somebody whose tooltip names a quest you have finished remembers them", function()
    local ns, state = start({}, function(s)
        s.quests[TURNIN] = { title = "Hidden Enemies", objectives = {}, complete = true }
        s.watched = { TURNIN }
    end)
    equal(rowCount(ns), 0)

    state.units.mouseover = { name = "Thrall", tooltip = { { QUEST_TITLE, "Hidden Enemies" } } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal((ns.db.givers or {})[TURNIN], "Thrall", "the one waiting for it")
    equal(rowCount(ns), 1)

    -- somebody whose tooltip names a quest that is NOT finished is not the one waiting for it
    state.quests[BANDANAS] = { title = "Red Linen Goods", objectives = { { text = "Red Linen Bandana: 0/6", type = "item" } } }
    state.watched = { TURNIN, BANDANAS }
    Mock.watchListChanged()
    state.units.mouseover = { name = "Defias Pathstalker", tooltip = { { QUEST_TITLE, "Red Linen Goods" } } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal((ns.db.givers or {})[BANDANAS], nil)
end)

scenario("the panel is dragged by its title: the place is saved and comes back next session; /akt reset", function()
    local ns = start()
    Mock.dragPanel(400, 300)
    local saved = ns.cdb.options.panel
    check(saved and saved.point == "TOPLEFT" and saved.x == 400 and saved.y == 300, "saved where it was dropped")
    equal(AKForeverTargeterPanel.__userPlaced, false, "the client's own layout cache is told to stay out of it")

    local again = start({ db = ns.db })
    local point, relativeTo, relativePoint, x, y = AKForeverTargeterPanel:GetPoint(1)
    equal(point, "TOPLEFT"); equal(relativeTo, UIParent); equal(relativePoint, "BOTTOMLEFT"); equal(x, 400); equal(y, 300)

    Mock.setCombat(true)
    Mock.dragPanel(10, 10)
    equal(select(4, AKForeverTargeterPanel:GetPoint(1)), 400, "not in a fight")
    SlashCmdList.AKFOREVERTARGETER("reset")
    equal(select(4, AKForeverTargeterPanel:GetPoint(1)), 400, "not in a fight either")
    Mock.setCombat(false)
    SlashCmdList.AKFOREVERTARGETER("reset")
    equal(select(1, AKForeverTargeterPanel:GetPoint(1)), "RIGHT")
    equal(again.cdb.options.panel, nil)
end)

local function printed(needle)
    for _, line in ipairs(Mock.printed or {}) do
        if line:find(needle, 1, true) then
            return true
        end
    end
    return false
end

scenario("in a dungeon the bosses and the rare spawns are rows, ON TOP: Wailing Caverns in order, the rare after the bosses, the quest mobs below - which keep the first markers", function()
    local ns = start()
    equal(rowFor(ns, "dg:43:Lady Anacondra"), nil, "out in the world: no dungeon rows")
    Mock.enterInstance(43, "Wailing Caverns", "party")
    local first = rowFor(ns, "dg:43:Lady Anacondra")
    check(first, "the first boss has a row")
    equal(first.slot, 1, "on top")
    equal(first.kind, "boss"); equal(first.text, "Lady Anacondra"); equal(first.progress, "boss")
    equal(first.names[1], "Lady Anacondra")
    check(first.macro:find("/targetexact Lady Anacondra", 1, true), "a secure /targetexact like a quest row")
    check(first.macro:find("/tm [exists,nodead] !", 1, true), "and it is marked")
    local vermin = rowFor(ns, KOBOLDS .. ":1")
    check(vermin.slot > rowFor(ns, "dg:43:Deviate Faerie Dragon").slot, "the dungeon first, the quest rows below it")
    equal(vermin.marker, 8, "the quest mob keeps the skull: markers go by kind, not by place")
    equal(rowFor(ns, "dg:43:Lady Anacondra").marker, 6); equal(rowFor(ns, "dg:43:Lord Cobrahn").marker, 5, "bosses take the markers after the quest mobs")
    local rare = rowFor(ns, "dg:43:Deviate Faerie Dragon")
    check(rare, "a rare spawn has a row too"); equal(rare.kind, "rare"); equal(rare.progress, "rare")
    check(rowFor(ns, "dg:43:Mutanus the Devourer").slot < rare.slot, "the rares come after the bosses")
    equal(#ns.Panel:Describe().inUse, 11, "eight bosses, the rare that lives inside, two quest mobs: inside, twenty rows fit")
    equal(rowFor(ns, "dg:43:Boahn"), nil, "Boahn and Trigore live before the portal, not behind it")
    local any = ns.Panel:Describe().any.macro
    check(any:find("/targetexact [noexists] Kobold Vermin", 1, true) and any:find("/targetexact [noexists] Lady Anacondra", 1, true), "the any key knows the bosses")
    check(any:find("Kobold Vermin", 1, true) < any:find("Lady Anacondra", 1, true), "after the quest mobs")

    Mock.enterInstance(nil)
    equal(rowFor(ns, "dg:43:Lady Anacondra"), nil, "back outside: the dungeon rows go")
    Mock.enterInstance(43, "Wailing Caverns", "party")
    SlashCmdList.AKFOREVERTARGETER("dungeon off")
    equal(rowFor(ns, "dg:43:Lady Anacondra"), nil, "/akt dungeon off: no dungeon rows")
    SlashCmdList.AKFOREVERTARGETER("dungeon on")
    check(rowFor(ns, "dg:43:Lady Anacondra"))
    SlashCmdList.AKFOREVERTARGETER("dungeon list")
    check(printed("Wailing Caverns"), "the list is printed")
end)

scenario("a boss seen dead goes dim and sorts last; a rare met in an unlisted instance is learned and is there next visit", function()
    local ns, state = start()
    state.watched = {} -- no quests tracked: the dungeon's rows and nothing else
    Mock.watchListChanged()
    Mock.enterInstance(43, "Wailing Caverns", "party")
    state.units.target = { name = "Lady Anacondra", dead = true, classification = "elite", level = 20 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    local first = rowFor(ns, "dg:43:Lady Anacondra")
    check(first, "still a row"); equal(first.done, true); equal(first.progress, "dead")
    check(math.abs(first.alpha - 0.35) < 0.01, "dim: alpha " .. tostring(first.alpha))
    check(first.slot > rowFor(ns, "dg:43:Mutanus the Devourer").slot, "sorted after the live bosses")
    check(not ns.Panel:Describe().any.macro:find("Lady Anacondra", 1, true), "the any key skips the dead")
    check(frameFor("dg:43:Lady Anacondra").strike:IsShown(), "and crossed off: a line through the name")
    check(not frameFor("dg:43:Lord Cobrahn").strike:IsShown(), "the living are not")
    equal(first.marker, nil, "the dead give their marker back")
    equal(rowFor(ns, "dg:43:Lord Cobrahn").marker, 7, "the living keep theirs: a marker never changes under your hands")
    -- a party member's target dying counts too
    state.units.party1target = { name = "Lord Cobrahn", dead = true }
    Mock.fire("UNIT_TARGET", "party1")
    equal(rowFor(ns, "dg:43:Lord Cobrahn").done, true, "seen dead on a party member's target")
    -- and the client's own word, whoever was targeting what
    Mock.fire("ENCOUNTER_END", 1, "Kresh", 1, 5, 0)
    equal(rowFor(ns, "dg:43:Kresh").done, false, "a wipe crosses nobody off")
    Mock.fire("ENCOUNTER_END", 1, "Kresh", 1, 5, 1)
    equal(rowFor(ns, "dg:43:Kresh").done, true, "ENCOUNTER_END with success")
    Mock.fire("BOSS_KILL", 2, "Lord Pythas")
    equal(rowFor(ns, "dg:43:Lord Pythas").done, true, "BOSS_KILL")
    check(frameFor("dg:43:Lord Pythas").strike:IsShown())
    -- a /reload keeps the marks; walking in afresh clears them
    Mock.fire("PLAYER_ENTERING_WORLD", false, true)
    equal(rowFor(ns, "dg:43:Lady Anacondra").done, true, "kept over a /reload")
    Mock.enterInstance(nil)
    Mock.enterInstance(43, "Wailing Caverns", "party")
    equal(rowFor(ns, "dg:43:Lady Anacondra").done, false, "a fresh visit: everyone alive again")

    -- somewhere the list does not know
    Mock.enterInstance(999, "The Sunken Vault", "party")
    equal(#ns.Panel:Describe().inUse, 0, "unknown instance, nothing tracked: nothing")
    state.units.mouseover = { name = "Gorewing the Lost", classification = "rareelite", level = 22 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    local learned = rowFor(ns, "dg:999:Gorewing the Lost")
    check(learned, "a rare met is a row from then on"); equal(learned.kind, "rare")
    state.units.mouseover = { name = "Vault Sentinel", classification = "elite", level = 23 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, "dg:999:Vault Sentinel"), nil, "an elite with an ordinary level is trash to an addon: not learned")
    state.units.mouseover = { name = "The Warden", classification = "worldboss", level = -1 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, "dg:999:The Warden").kind, "boss", "a skull-level or raid boss is learned as a boss")
    check(rowFor(ns, "dg:999:The Warden").slot < rowFor(ns, "dg:999:Gorewing the Lost").slot, "and sorts before the rares")
    Mock.enterInstance(nil)
    Mock.enterInstance(999, "The Sunken Vault", "party")
    check(rowFor(ns, "dg:999:Gorewing the Lost"), "remembered for the next visit")
    -- the name is the fallback key when the map id means nothing
    Mock.enterInstance(0, "Wailing Caverns", "party")
    check(rowFor(ns, "dg:Wailing Caverns:Lady Anacondra"), "known by its name")
end)

scenario("dying in a dungeon and coming back: a release takes you out to the graveyard, the run back walks in again - the same visit, its dead stay dead, over a /reload on the way too; walking out alive and back in is a fresh visit, and so is a return after half an hour or with another instance between", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    local function logged(kind)
        local count = 0
        for _, entry in ipairs(ns.sessionLog) do
            if entry.k == kind then count = count + 1 end
        end
        return count
    end
    Mock.enterInstance(36, "The Deadmines", "party")
    Mock.fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
    equal(rowFor(ns, "dg:36:Rhahk'Zor").done, true)
    -- dead, released: out at the graveyard as a ghost; a /reload there; the cave in front; through the portal
    state.playerDead = true
    Mock.enterInstance(nil)
    equal(ns.cdb.deathReturn.key, "36", "leaving dead is remembered"); equal(logged("dungeon_left_dead"), 1)
    Mock.fire("PLAYER_ENTERING_WORLD", false, true)
    Mock.setSubZone("The Deadmines")
    Mock.enterInstance(36, "The Deadmines", "party")
    state.playerDead = false -- resurrected at the entrance
    equal(rowFor(ns, "dg:36:Rhahk'Zor").done, true, "the same visit: Rhahk'Zor stays dead")
    equal(logged("dungeon_returned"), 1); equal(ns.cdb.deathReturn, nil, "settled")
    Mock.setSubZone("")
    -- walked out alive and back in: a fresh visit (a reset cannot be told apart)
    Mock.enterInstance(nil)
    Mock.enterInstance(36, "The Deadmines", "party")
    equal(rowFor(ns, "dg:36:Rhahk'Zor").done, false, "walked out alive: a fresh visit")
    -- dead and back after more than half an hour (the spirit healer, then a long way round): a fresh visit
    Mock.fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
    state.playerDead = true
    Mock.enterInstance(nil)
    state.playerDead = false
    Mock.now = Mock.now + 30 * 60 + 1
    Mock.enterInstance(36, "The Deadmines", "party")
    equal(rowFor(ns, "dg:36:Rhahk'Zor").done, false, "half an hour later: a fresh visit")
    -- dead, then another instance first: a fresh visit when you come back
    Mock.fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
    state.playerDead = true
    Mock.enterInstance(nil)
    state.playerDead = false
    Mock.enterInstance(43, "Wailing Caverns", "party")
    Mock.enterInstance(nil)
    Mock.enterInstance(36, "The Deadmines", "party")
    equal(rowFor(ns, "dg:36:Rhahk'Zor").done, false, "another instance between: a fresh visit")
end)

scenario("Forever's own dungeon: Excavation Site: Wetlands is known by its name whatever map id the client gives it", function()
    local ns = start()
    Mock.enterInstance(1234, "Excavation Site: Wetlands", "party") -- (an id this list does not know)
    local first = rowFor(ns, "dg:1234:Saltspine")
    check(first, "the first boss has a row"); equal(first.kind, "boss"); equal(first.slot, 1)
    equal(rowFor(ns, "dg:1234:Shadetooth").slot, 2); equal(rowFor(ns, "dg:1234:Highland Horror").slot, 3); equal(rowFor(ns, "dg:1234:Relic Guardian").slot, 4)
    equal(ns.Dungeons:Current().name, "Excavation Site: Wetlands"); equal(ns.Dungeons:Current().how, "IsInInstance")
    check(first.macro:find("/targetexact Saltspine", 1, true), "an exact name, like every boss")
    Mock.enterInstance(nil)
end)

scenario("Forever's own dungeon: Ruins of Lordaeron, by its map id or by its name - six bosses in order and the Captain", function()
    local ns = start()
    Mock.enterInstance(2999, "Ruins of Lordaeron", "party")
    local first = rowFor(ns, "dg:2999:The Baron")
    check(first, "the first boss has a row"); equal(first.kind, "boss"); equal(first.slot, 1)
    equal(rowFor(ns, "dg:2999:Witherfang").slot, 2); equal(rowFor(ns, "dg:2999:The Abandoned").slot, 3)
    equal(rowFor(ns, "dg:2999:Bjork").slot, 4); equal(rowFor(ns, "dg:2999:Rath'mael").slot, 5); equal(rowFor(ns, "dg:2999:Viktor the Vile").slot, 6)
    check(rowFor(ns, "dg:2999:Lordaeron Captain"), "the rare has a row too")
    equal(ns.Dungeons:Current().name, "Ruins of Lordaeron"); equal(ns.Dungeons:Current().how, "IsInInstance")
    Mock.enterInstance(nil)
    -- another map id for the same name: the name is the fallback
    Mock.enterInstance(4321, "Ruins of Lordaeron", "party")
    check(rowFor(ns, "dg:4321:The Baron"), "known by its name whatever the id")
    Mock.enterInstance(nil)
end)

scenario("the Alliance side: The Deadmines by its map id, Hall of Thanes and City of Dalaran by their names, whatever map ids the client gives them", function()
    local ns = start()
    Mock.enterInstance(36, "The Deadmines", "party")
    local first = rowFor(ns, "dg:36:Rhahk'Zor")
    check(first, "the first boss of the Deadmines has a row"); equal(first.slot, 1)
    check(rowFor(ns, "dg:36:Edwin VanCleef") and rowFor(ns, "dg:36:Miner Johnson"), "the last boss and the rare")
    equal(ns.Dungeons:Current().name, "The Deadmines")
    Mock.enterInstance(nil)
    Mock.enterInstance(5001, "Hall of Thanes", "party") -- (an id this list does not know)
    first = rowFor(ns, "dg:5001:Faldrim Anvilmar")
    check(first, "the first thane has a row"); equal(first.kind, "boss"); equal(first.slot, 1)
    equal(rowFor(ns, "dg:5001:Magmatus").slot, 2); equal(rowFor(ns, "dg:5001:Plunder").slot, 3); equal(rowFor(ns, "dg:5001:Durgen Dirgehammer").slot, 4)
    equal(ns.Dungeons:Current().name, "Hall of Thanes")
    Mock.enterInstance(nil)
    Mock.enterInstance(5002, "City of Dalaran", "party")
    check(rowFor(ns, "dg:5002:Atrexis the Grave Knight") and rowFor(ns, "dg:5002:Shade of the Archmage"), "the Dalaran bosses")
    check(rowFor(ns, "dg:5002:Lyn the Ignored"), "and its rare")
    Mock.enterInstance(nil)
end)

scenario("the five that opened at launch, by their names: The Drowned City, Krol'dok Stronghold, Alcaz Prison (or Alcaz Island Prison), Blackmaw Hold, Shaper's Terrace", function()
    local ns = start()
    Mock.enterInstance(6001, "The Drowned City", "party")
    equal(rowFor(ns, "dg:6001:Zul'Alai").slot, 1, "the first boss first")
    check(rowFor(ns, "dg:6001:Min'loth the Serpent") and rowFor(ns, "dg:6001:Umbra") and rowFor(ns, "dg:6001:Gill"), "the last boss and both rares")
    equal(rowFor(ns, "dg:6001:Umbra").kind, "rare")
    equal(rowFor(ns, 'dg:6001:"Pyromancer" Braxton').kind, "rare", "Braxton, quotes and all")
    Mock.enterInstance(nil)
    Mock.enterInstance(6002, "Krol'dok Stronghold", "party")
    equal(rowFor(ns, "dg:6002:Slavecrusher Grox").slot, 1)
    check(rowFor(ns, "dg:6002:Overlord Mugg"), "and its overlord")
    equal(rowFor(ns, "dg:6002:Kroog").kind, "rare", "and its rare")
    Mock.enterInstance(nil)
    Mock.enterInstance(6003, "Alcaz Prison", "party")
    check(rowFor(ns, "dg:6003:Overseer Wrex") and rowFor(ns, "dg:6003:Blazeroar"), "Alcaz Prison")
    Mock.enterInstance(nil)
    Mock.enterInstance(6004, "Alcaz Island Prison", "party")
    check(rowFor(ns, "dg:6004:Overseer Wrex"), "by its old name too")
    equal(ns.Dungeons:Current().name, "Alcaz Prison")
    Mock.enterInstance(nil)
    Mock.enterInstance(6005, "Blackmaw Hold", "party")
    check(rowFor(ns, "dg:6005:Withermaw") and rowFor(ns, "dg:6005:Unbound Spirit") and rowFor(ns, "dg:6005:Moontouched Wanderer"), "Blackmaw Hold")
    for _, rare in ipairs({ "Tunnelweb Matriarch", "Gortek the Apprentice", "Sabella No-Eyes", "Mopes" }) do
        local row = rowFor(ns, "dg:6005:" .. rare)
        check(row, "Blackmaw Hold's rare " .. rare); equal(row.kind, "rare")
        check(row.slot > rowFor(ns, "dg:6005:Unbound Spirit").slot, "after the bosses")
    end
    Mock.enterInstance(nil)
    Mock.enterInstance(6006, "Shaper's Terrace", "party")
    check(rowFor(ns, "dg:6006:Titanosaur") and rowFor(ns, "dg:6006:Nanaya"), "Shaper's Terrace")
    Mock.enterInstance(nil)
end)

scenario("The Shaper's Terrace, as the game itself names it (map 3001, with a 'The' the guides leave out): its bosses in the order met, King Op as its rare, and a boss the game reports dead is crossed off", function()
    local ns = start()
    Mock.enterInstance(3001, "The Shaper's Terrace", "party")
    equal(ns.Dungeons:Current().name, "The Shaper's Terrace")
    equal(rowFor(ns, "dg:3001:Titanosaur").slot, 1, "the first boss first")
    equal(rowFor(ns, "dg:3001:Venomridge").slot, 2)
    equal(rowFor(ns, "dg:3001:Thunderhoof").slot, 3)
    for _, boss in ipairs({ "Direhorn Matriarch", "Cinder", "Bolt", "Snowtalon", "Vitrix", "Izha'Rel", "Tor'Rel", "Nanaya" }) do
        local row = rowFor(ns, "dg:3001:" .. boss)
        check(row, "the boss " .. boss); equal(row.kind, "boss")
    end
    equal(rowFor(ns, "dg:3001:King Op").kind, "rare", "King Op is a rare")
    ns.Dungeons:EncounterEnded("Venomridge", 1)
    check(ns.db.dungeons["3001"].killed["Venomridge"], "Venomridge is crossed off")
    Mock.enterInstance(nil)
end)

scenario("an instance's name is matched loosely when its map id is not on the list: a 'The' more or less, capitals and stray spaces do not hide a dungeon", function()
    local ns = start()
    Mock.enterInstance(6101, "The Blackmaw Hold", "party")
    check(rowFor(ns, "dg:6101:Withermaw"), "a 'The' the list does not have")
    equal(ns.Dungeons:Current().name, "Blackmaw Hold", "under the list's own name")
    Mock.enterInstance(nil)
    Mock.enterInstance(6102, "Drowned City ", "party")
    check(rowFor(ns, "dg:6102:Zul'Alai"), "a 'The' missing and a space behind")
    Mock.enterInstance(nil)
    Mock.enterInstance(6103, "alcaz island prison", "party")
    check(rowFor(ns, "dg:6103:Overseer Wrex"), "an old name in small letters")
    Mock.enterInstance(nil)
    Mock.enterInstance(6104, "Shaper's Terrace", "party")
    check(rowFor(ns, "dg:6104:Titanosaur"), "the name the guides use, under another map id")
    Mock.enterInstance(nil)
    Mock.enterInstance(6105, "The", "party")
    check(not ns.Dungeons:Current().data, "a name that is nothing but 'The' is no dungeon on the list")
    Mock.enterInstance(nil)
end)

scenario("Blackrock Depths: the Shadowforge Flame Keeper has a row of its own on top of the dungeon's, and the circle is its marker - nobody else's, whoever held it before; there are many of them, so a dead one crosses nothing off", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    -- seven names typed in out in the world: the seventh holds the circle
    for _, name in ipairs({ "one", "two", "three", "four", "five", "six", "seven" }) do
        ns.Panel:AddCustom(name)
    end
    equal(rowFor(ns, "custom:seven").marker, 2, "out in the world the circle is anybody's")
    Mock.enterInstance(230, "Blackrock Depths", "party")
    local keeper = rowFor(ns, "dg:230:Shadowforge Flame Keeper")
    check(keeper, "a row of its own, by the name the game spells in three words")
    equal(keeper.kind, "special"); equal(keeper.progress, "torch"); equal(keeper.text, "Shadowforge Flame Keeper")
    equal(keeper.marker, 2, "the circle")
    equal(keeper.slot, 8, "on top of the dungeon's rows, under what you typed")
    check(rowFor(ns, "dg:230:Lord Roccor").slot > keeper.slot, "the bosses below it")
    check(keeper.macro:find("/targetexact Shadowforge Flame Keeper\n/cleartarget [dead]", 1, true), "an exact name, and a corpse is no find: " .. keeper.macro)
    check(keeper.macro:find("/tm [exists,nodead] !2", 1, true), "marked with the circle")
    equal(rowFor(ns, "custom:seven").marker, 1, "whoever held the circle takes the next free marker")
    local holders = 0
    for _, entry in ipairs(ns.Panel:Describe().inUse) do
        if entry.marker == 2 then
            holders = holders + 1
        end
    end
    equal(holders, 1, "the circle is the Flame Keeper's alone")
    local any = ns.Panel:Describe().any.macro
    check(any:find("/targetexact [noexists] Shadowforge Flame Keeper\n/cleartarget [dead]\n/tm [exists,nodead] ~2", 1, true), "the any key knows it, circle and all: " .. any)
    check(rowFor(ns, "dg:230:Panzor the Invincible") and rowFor(ns, "dg:230:Princess Moira Bronzebeard"), "and every row of the dungeon still fits")

    -- one of them dead at your feet: the next one carries a torch too
    state.units.target = { name = "Shadowforge Flame Keeper", dead = true, classification = "normal", level = 52 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    keeper = rowFor(ns, "dg:230:Shadowforge Flame Keeper")
    equal(keeper.done, false, "never crossed off"); equal(keeper.marker, 2); equal(keeper.slot, 8)
    state.units.target = nil

    -- markers switched off: no circle either
    SlashCmdList.AKFOREVERTARGETER("mark off")
    equal(rowFor(ns, "dg:230:Shadowforge Flame Keeper").marker, nil)
    SlashCmdList.AKFOREVERTARGETER("mark on")
    equal(rowFor(ns, "dg:230:Shadowforge Flame Keeper").marker, 2, "and back")

    -- out of the dungeon the circle is anybody's again; the typed rows keep what they have
    Mock.enterInstance(nil)
    equal(rowFor(ns, "dg:230:Shadowforge Flame Keeper"), nil)
    equal(rowFor(ns, "custom:seven").marker, 1, "a marker never changes under your hands without need")
end)

scenario("inside, the dungeon's own rows always fit: Blackrock Spire's sixteen bosses and eight rares are all there from the first step (Jed Runewatcher too), and the quest rows wait", function()
    local ns = start()
    Mock.enterInstance(229, "Blackrock Spire", "party")
    local dungeonRows = 0
    for _, entry in ipairs(ns.Panel:Describe().inUse) do
        if entry.key:find("^dg:229:") then
            dungeonRows = dungeonRows + 1
        end
    end
    equal(dungeonRows, 24, "sixteen bosses and eight rares")
    check(rowFor(ns, "dg:229:Jed Runewatcher") and rowFor(ns, "dg:229:Burning Felguard"), "the last rares on the list are not cut")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "the dungeon first: a quest row waits when the dungeon fills the panel")
    check(ns.Panel.state:find("2 more did not fit", 1, true), "and the panel says so: " .. ns.Panel.state)
    Mock.enterInstance(nil)
end)

local function spireRows(ns)
    local count = 0
    for _, entry in ipairs(ns.Panel:Describe().inUse) do
        if entry.key:find("^dg:229:") then
            count = count + 1
        end
    end
    return count
end

scenario("Blackrock Spire, the side you took: every row at the entrance and in the rooms both sides walk; step into an Upper room and Upper's seven bosses and Jed Runewatcher are all that is left, step into a Lower room and it is Lower's nine bosses and seven rares; the header names the side", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(229, "Blackrock Spire", "party")
    equal(spireRows(ns), 24, "at the entrance: both sides")
    equal(ns.Panel:Describe().side, nil, "no side yet, and the header says nothing")
    equal(ns.Dungeons:Describe().wing, "undecided")
    -- rooms both sides walk decide nothing
    Mock.setSubZone("Hordemar City")
    equal(spireRows(ns), 24, "Hordemar City starts at the entrance: nothing decided")
    Mock.setSubZone("Hall of Blackhand")
    equal(spireRows(ns), 24, "the entrance hall: nothing decided")
    -- through the door on the balcony
    Mock.setSubZone("Dragonspire Hall")
    equal(spireRows(ns), 8, "Upper: seven bosses and one rare")
    equal(rowFor(ns, "dg:229:Pyroguard Emberseer").slot, 1, "its first boss on top")
    check(rowFor(ns, "dg:229:General Drakkisath") and rowFor(ns, "dg:229:Jed Runewatcher"), "its last boss and its rare")
    equal(rowFor(ns, "dg:229:Highlord Omokk"), nil, "no boss of the other side")
    equal(rowFor(ns, "dg:229:Burning Felguard"), nil, "no rare of the other side")
    equal(ns.Panel:Describe().side, "Upper", "the header names the side")
    equal(ns.Dungeons:Describe().wing, "upper")
    equal(ns.Panel.header.note.__text, "Upper", "on the panel, beside the title")
    Mock.setSubZone("Hall of Blackhand")
    equal(spireRows(ns), 8, "a room of both sides changes nothing once you chose")
    Mock.setSubZone("Blackrock Stadium")
    equal(spireRows(ns), 8, "another Upper room: the same")
    -- down into the other side (the client spells the trolls' quarter both ways)
    Mock.setSubZone("Tazz'Alor")
    equal(spireRows(ns), 16, "Lower: nine bosses and seven rares")
    equal(rowFor(ns, "dg:229:Highlord Omokk").slot, 1)
    check(rowFor(ns, "dg:229:Overlord Wyrmthalak") and rowFor(ns, "dg:229:Burning Felguard") and rowFor(ns, "dg:229:Crystal Fang"))
    equal(rowFor(ns, "dg:229:Jed Runewatcher"), nil, "Jed lives upstairs")
    equal(rowFor(ns, "dg:229:General Drakkisath"), nil)
    equal(ns.Panel:Describe().side, "Lower")
    Mock.setSubZone("Tazz'Alaor")
    equal(spireRows(ns), 16, "spelled the other way: the same side")
    -- the log tells how each turn was decided
    local turns = {}
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "dungeon_wing" then
            turns[#turns + 1] = entry.d.wing .. " by " .. entry.d.how .. " " .. entry.d.what
        end
    end
    equal(table.concat(turns, "; "), "upper by room Dragonspire Hall; lower by room Tazz'Alor")
    -- out alive and in again: a fresh visit is undecided again
    Mock.setSubZone("")
    Mock.enterInstance(nil)
    equal(ns.Panel:Describe().side, nil, "out in the world: no side")
    Mock.enterInstance(229, "Blackrock Spire", "party")
    equal(spireRows(ns), 24, "a fresh visit: both sides until you chose")
    Mock.enterInstance(nil)
end)

scenario("Blackrock Spire: a boss of one side going down decides as well, the latest sign wins, a /reload and the way back after a death keep the side, a rare you met in there shows on either side, a turn taken in a fight is placed after it - and a dungeon with one way through is never held to a side", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(229, "Blackrock Spire", "party")
    Mock.fire("ENCOUNTER_END", 1, "Highlord Omokk", 1, 5, 0)
    equal(spireRows(ns), 24, "a wipe decides nothing")
    Mock.fire("ENCOUNTER_END", 1, "Highlord Omokk", 1, 5, 1)
    equal(spireRows(ns), 16, "Omokk is down: Lower")
    equal(rowFor(ns, "dg:229:Highlord Omokk").done, true, "and crossed off")
    equal(ns.db.dungeons["229"].wing, "lower")
    Mock.fire("ENCOUNTER_END", 1, "Pyroguard Emberseer", 1, 5, 1)
    equal(spireRows(ns), 8, "Emberseer is down: Upper - the latest sign wins")
    equal(rowFor(ns, "dg:229:Pyroguard Emberseer").done, true)
    equal(rowFor(ns, "dg:229:Highlord Omokk"), nil, "the other side's dead have no row either")
    -- a rare the list does not know has no side: it shows on both
    state.units.mouseover = { name = "Gorewing the Lost", classification = "rareelite", level = 60 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    check(rowFor(ns, "dg:229:Gorewing the Lost"), "met upstairs: a row")
    equal(spireRows(ns), 9)
    -- a /reload in a room of both sides
    Mock.fire("PLAYER_ENTERING_WORLD", false, true)
    equal(spireRows(ns), 9, "a /reload keeps the side")
    equal(ns.Panel:Describe().side, "Upper")
    -- dead, released, and back in
    state.playerDead = true
    Mock.enterInstance(nil)
    Mock.enterInstance(229, "Blackrock Spire", "party")
    state.playerDead = false
    equal(spireRows(ns), 9, "the way back after a death: the same visit, the same side")
    equal(rowFor(ns, "dg:229:Pyroguard Emberseer").done, true)
    SlashCmdList.AKFOREVERTARGETER("dungeon list")
    check(printed("Upper only"), "'/akt dungeon list' says which side")
    -- a turn taken in a fight: rows are placed after it
    Mock.setCombat(true)
    Mock.setSubZone("Skitterweb Tunnels")
    equal(ns.db.dungeons["229"].wing, "lower", "known at once")
    Mock.setCombat(false)
    Mock.nextFrame()
    equal(spireRows(ns), 17, "after the fight: Lower's sixteen and the rare you met")
    check(rowFor(ns, "dg:229:Gorewing the Lost") and rowFor(ns, "dg:229:Mother Smolderweb"))
    equal(rowFor(ns, "dg:229:Jed Runewatcher"), nil)
    Mock.setSubZone("")
    Mock.enterInstance(nil)
    -- one way through: no side, whatever dies and wherever you stand
    Mock.enterInstance(36, "The Deadmines", "party")
    Mock.setSubZone("Dragonspire Hall")
    Mock.fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
    equal(ns.db.dungeons["36"].wing, nil)
    equal(ns.Panel:Describe().side, nil)
    equal(ns.Dungeons:Describe().wing, nil)
    check(rowFor(ns, "dg:36:Edwin VanCleef"), "every boss of the Deadmines, as ever")
    Mock.setSubZone("")
    Mock.enterInstance(nil)
end)

local function rowsOf(ns, key)
    local count = 0
    for _, entry in ipairs(ns.Panel:Describe().inUse) do
        if entry.key:find("^dg:" .. key .. ":") then
            count = count + 1
        end
    end
    return count
end

scenario("Stratholme, the side you took: every row until the game names a room of one side; through the main gate into King's Square it is Live's six bosses and three rares, through the service entrance into Elders' Square it is Undead's six bosses and two rares; Festival Lane, which joins the two, decides nothing; a boss going down decides as well", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(329, "Stratholme", "party")
    equal(rowsOf(ns, "329"), 17, "no room named yet: twelve bosses and five rares")
    equal(ns.Panel:Describe().side, nil, "no side yet, and the header says nothing")
    equal(ns.Dungeons:Describe().wing, "undecided")
    Mock.setSubZone("Stratholme")
    equal(rowsOf(ns, "329"), 17, "the city's own name decides nothing")
    Mock.setSubZone("Festival Lane")
    equal(rowsOf(ns, "329"), 17, "the lane that joins the two sides: nothing decided")
    -- the main gate
    Mock.setSubZone("King's Square")
    equal(rowsOf(ns, "329"), 9, "Live: six bosses and three rares")
    equal(rowFor(ns, "dg:329:The Unforgiven").slot, 1, "its first boss on top")
    check(rowFor(ns, "dg:329:Balnazzar") and rowFor(ns, "dg:329:Skul") and rowFor(ns, "dg:329:Hearthsinger Forresten") and rowFor(ns, "dg:329:Postmaster Malown"),
        "its last boss and its rares")
    equal(rowFor(ns, "dg:329:Baron Rivendare"), nil, "no boss of the other side")
    equal(rowFor(ns, "dg:329:Stonespine"), nil, "no rare of the other side")
    equal(ns.Panel:Describe().side, "Live", "the header names the side")
    equal(ns.Panel.header.note.__text, "Live", "on the panel, beside the title")
    Mock.setSubZone("Festival Lane")
    equal(rowsOf(ns, "329"), 9, "the lane changes nothing once you chose")
    for _, room in ipairs({ "Market Row", "Crusaders' Square", "The Scarlet Bastion", "The Hall of Lights", "The Hoard", "The Crimson Throne" }) do
        Mock.setSubZone(room)
        equal(rowsOf(ns, "329"), 9, room .. ": Live still")
    end
    -- on through the gate at the lane's end
    Mock.setSubZone("Elders' Square")
    equal(rowsOf(ns, "329"), 8, "Undead: six bosses and two rares")
    equal(rowFor(ns, "dg:329:Baroness Anastari").slot, 1)
    check(rowFor(ns, "dg:329:Baron Rivendare") and rowFor(ns, "dg:329:Magistrate Barthilas") and rowFor(ns, "dg:329:Stonespine") and rowFor(ns, "dg:329:Black Guard Swordsmith"))
    equal(rowFor(ns, "dg:329:Balnazzar"), nil)
    equal(rowFor(ns, "dg:329:Postmaster Malown"), nil, "the postmaster answers on the Live side")
    equal(ns.Panel:Describe().side, "Undead")
    for _, room in ipairs({ "Alonsus Chapel", "The Gauntlet", "Slaughter Square", "The Slaughter House" }) do
        Mock.setSubZone(room)
        equal(rowsOf(ns, "329"), 8, room .. ": Undead still")
    end
    -- a boss going down decides as well, the latest sign wins
    Mock.fire("ENCOUNTER_END", 1, "Balnazzar", 1, 5, 1)
    equal(rowsOf(ns, "329"), 9, "Balnazzar is down: Live")
    equal(rowFor(ns, "dg:329:Balnazzar").done, true, "and crossed off")
    Mock.fire("ENCOUNTER_END", 1, "Baron Rivendare", 1, 5, 1)
    equal(rowsOf(ns, "329"), 8, "the Baron is down: Undead")
    local turns = {}
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "dungeon_wing" then
            turns[#turns + 1] = entry.d.wing .. " by " .. entry.d.how .. " " .. entry.d.what
        end
    end
    equal(table.concat(turns, "; "), "live by room King's Square; undead by room Elders' Square; live by kill Balnazzar; undead by kill Baron Rivendare")
    SlashCmdList.AKFOREVERTARGETER("dungeon list")
    check(printed("Undead only"), "'/akt dungeon list' says which side")
    -- a fresh visit through the service entrance: the room is named at the first step
    Mock.enterInstance(nil)
    state.subzone = "Elders' Square"
    Mock.enterInstance(329, "Stratholme", "party")
    equal(rowsOf(ns, "329"), 8, "Undead from the first step")
    equal(rowFor(ns, "dg:329:Baron Rivendare").done, false, "and alive again")
    Mock.setSubZone("")
    Mock.enterInstance(nil)
end)

scenario("the lists of a dungeon with two ways through hold together: a side's every name is a boss or rare of that dungeon spelled the same way, no name and no room belongs to two sides", function()
    local seen = 0
    for key, data in pairs(start().Dungeons.INSTANCES) do
        if data.wings then
            seen = seen + 1
            local listed, nameOf, roomOf = {}, {}, {}
            for _, name in ipairs(data.bosses) do listed[name] = true end
            for _, name in ipairs(data.rares) do listed[name] = true end
            for _, wing in ipairs(data.wings) do
                for _, name in ipairs(wing.names) do
                    check(listed[name], tostring(key) .. ", " .. wing.name .. ": '" .. name .. "' is on the dungeon's list")
                    equal(nameOf[name], nil, "'" .. name .. "' on one side only")
                    nameOf[name] = wing.key
                end
                for _, room in ipairs(wing.rooms) do
                    equal(roomOf[room], nil, "'" .. room .. "' on one side only")
                    roomOf[room] = wing.key
                end
            end
        end
    end
    equal(seen, 2, "Blackrock Spire and Stratholme")
end)

scenario("a rare met in a fight is learned when the fight is over: in combat the client will not name a unit, afterwards your target and the group's targets are looked at again; the report counts what could not be read", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(999, "The Sunken Vault", "party")
    Mock.setCombat(true)
    state.secretApis.UnitName = true
    state.units.target = { name = "Gorewing the Lost", classification = "rareelite", level = 22 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    state.units.party2target = { name = "Vault Lurker", classification = "rare", level = 21, dead = true }
    Mock.fire("UNIT_TARGET", "party2")
    equal((ns.db.dungeons["999"] or { learned = {} }).learned["Gorewing the Lost"], nil, "nothing to learn from a name the client keeps to itself")
    equal(ns.Dungeons:Describe().observed.unreadable, 2, "counted for the report")
    -- it dies, the fight ends, the corpse is still your target
    state.units.target.dead = true
    state.secretApis.UnitName = nil
    Mock.setCombat(false)
    local learned = rowFor(ns, "dg:999:Gorewing the Lost")
    check(learned, "learned after the fight from the target you still hold"); equal(learned.kind, "rare"); equal(learned.done, true, "and seen dead")
    check(rowFor(ns, "dg:999:Vault Lurker"), "a group member's target counts too")
    equal(ns.Dungeons:Describe().observed.rares, 2)
    Mock.enterInstance(nil)
    Mock.enterInstance(999, "The Sunken Vault", "party")
    equal(rowFor(ns, "dg:999:Gorewing the Lost").done, false, "there, and alive, next visit")
    Mock.enterInstance(nil)
end)

scenario("inside a dungeon the client names no mob, fight or no fight: the tooltip's name line is the second way - a rare is learned through it and a dead one crossed off, out of a fight only, for rares and skulls only, twice a second at most; the report says how each name came", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(999, "The Sunken Vault", "party")
    state.secretApis.UnitName = true -- as the game does in there, all the time
    local function seen()
        return ns.Dungeons:Describe().observed
    end
    -- a rare under the mouse, nobody fighting
    state.units.mouseover = { name = "Gorewing the Lost", classification = "rareelite", level = 22 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    local learned = rowFor(ns, "dg:999:Gorewing the Lost")
    check(learned, "named by its tooltip: a row"); equal(learned.kind, "rare")
    equal(seen().noName, 1, "UnitName would not say"); equal(seen().byTooltip, 1, "the tooltip did")
    equal(seen().namelessRare, 1, "what the client did say about it: a rare")
    equal(seen().units, 1); equal(seen().unreadable, 0)
    -- trash: nothing to learn from it, so no tooltip is built for it
    local asks = state.tooltipAsks
    Mock.now = Mock.now + 5
    state.units.mouseover = { name = "Vault Sentinel", classification = "elite", level = 23, dead = true }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(state.tooltipAsks, asks, "an ordinary elite: not asked")
    equal(seen().unreadable, 1, "counted as never named"); equal(seen().namelessDead, 1, "though seen dead")
    equal(rowFor(ns, "dg:999:Vault Sentinel"), nil)
    -- twice a second at most
    Mock.now = Mock.now + 5
    state.units.mouseover = { name = "Mire Queen", classification = "rare", level = 22 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    check(rowFor(ns, "dg:999:Mire Queen"), "the next rare, seconds later")
    Mock.now = Mock.now + 0.2
    state.units.mouseover = { name = "Old Greyfin", classification = "rare", level = 22 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, "dg:999:Old Greyfin"), nil, "a fifth of a second after the last ask: not asked")
    Mock.now = Mock.now + 0.5
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    check(rowFor(ns, "dg:999:Old Greyfin"), "half a second on: asked")
    -- in a fight no tooltip is built; the look after the fight gets the name
    asks = state.tooltipAsks
    Mock.now = Mock.now + 5
    Mock.setCombat(true)
    state.units.target = { name = "The Drowned King", classification = "worldboss", level = -1 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    Mock.fire("UNIT_HEALTH", "target")
    equal(state.tooltipAsks, asks, "in a fight: not asked")
    equal(seen().namelessBoss, 2, "a skull, twice looked at")
    state.units.target.dead = true
    state.units.mouseover = nil
    Mock.now = Mock.now + 5
    Mock.setCombat(false)
    local king = rowFor(ns, "dg:999:The Drowned King")
    check(king, "after the fight: named, a boss"); equal(king.kind, "boss"); equal(king.done, true, "and seen dead")
    Mock.enterInstance(nil)
    -- a listed rare, dead, its corpse titled as one: crossed off under its own name
    state.units.target = nil
    Mock.enterInstance(229, "Blackrock Spire", "party")
    _G.CORPSE_TOOLTIP = "Corpse of %s"
    Mock.now = Mock.now + 5
    state.units.mouseover = { name = "Jed Runewatcher", tooltipTitle = "Corpse of Jed Runewatcher", classification = "rare", level = 59, dead = true }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, "dg:229:Jed Runewatcher").done, true, "Jed's corpse crosses Jed off")
    equal(ns.db.dungeons["229"].learned["Corpse of Jed Runewatcher"], nil, "and no row for 'Corpse of ...'")
    equal(ns.db.dungeons["229"].wing, "upper", "a rare of one side seen dead decides the side as well")
    _G.CORPSE_TOOLTIP = nil
    state.units.mouseover = nil
    Mock.enterInstance(nil)
end)

scenario("a client that keeps the tooltip's name to itself as well: after twenty-five asks without one name the question is settled for the session - no more tooltips are built, and the report says which call said what", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    Mock.enterInstance(999, "The Sunken Vault", "party")
    state.secretApis.UnitName = true
    state.secretApis.tooltipName = true
    state.units.mouseover = { name = "Gorewing the Lost", classification = "rareelite", level = 22 }
    for _ = 1, 30 do
        Mock.now = Mock.now + 1
        Mock.fire("UPDATE_MOUSEOVER_UNIT")
    end
    local seen = ns.Dungeons:Describe().observed
    equal(state.tooltipAsks, 25, "twenty-five tooltips built, not thirty")
    equal(seen.tooltipAsked, 25); equal(seen.tooltipSecret, 25, "every one a secret"); equal(seen.byTooltip, 0)
    equal(seen.tooltipGaveUp, true, "settled")
    equal(seen.noName, 30); equal(seen.unreadable, 30); equal(seen.noUnit, 0, "the client did say there was a unit")
    equal(seen.namelessRare, 30, "and that it was a rare")
    equal(rowFor(ns, "dg:999:Gorewing the Lost"), nil, "nothing learned from nothing")
    local verdicts = 0
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "dungeon_tooltip_names" then
            verdicts = verdicts + 1
        end
    end
    equal(verdicts, 1, "the log says so, once")
    -- a client that will not even say whether there is a unit
    state.secretApis.UnitExists = true
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(ns.Dungeons:Describe().observed.noUnit, 1, "told apart from a unit without a name")
    state.secretApis.UnitExists = nil
    state.units.mouseover = nil
    Mock.enterInstance(nil)
end)

scenario("quest hints: the 99-Year-Old Port names Mad Magglish though no tooltip ever will - by the quest's title or by the objective; a hint taught by command works the same", function()
    local PORT, BOTTLE = 959, 1699
    local ns, state = start({}, function(s)
        -- the quest as the client has it (title and objective read from a saved report) ...
        s.quests[PORT] = { title = "Trouble at the Docks", objectives = { { text = "99-Year-Old Port: 0/1", type = "item", finished = false, fulfilled = 0, required = 1 } } }
        -- ... and one known by its objective alone
        s.quests[BOTTLE] = { title = "A Bottle for the Crane", objectives = { { text = "0/1 99-Year-Old Port", type = "item", finished = false, fulfilled = 0, required = 1 } } }
        s.watched = { KOBOLDS, PORT, BOTTLE }
    end)
    local port = rowFor(ns, PORT .. ":1")
    check(port, "a row although the objective is an item and nobody's tooltip was read")
    equal(#port.names, 1, "named once, though the title and the objective both say so")
    check(rowFor(ns, BOTTLE .. ":1"), "by the objective's own text, whatever the quest is called")
    equal(rowFor(ns, BOTTLE .. ":1").names[1], "Mad Magglish")
    equal(port.names[1], "Mad Magglish"); equal(port.text, "Mad Magglish"); equal(port.progress, "0/1")
    check(port.macro:find("/targetexact Mad Magglish", 1, true))

    local OTHER = 1700
    state.quests[OTHER] = { title = "A Fine Mess", objectives = { { text = "Mess Cleaned: 0/1", type = "item", finished = false, fulfilled = 0, required = 1 } } }
    state.watched = { KOBOLDS, PORT, BOTTLE, OTHER }
    Mock.watchListChanged()
    equal(rowFor(ns, OTHER .. ":1"), nil, "no hint, no tooltip yet: no row")
    SlashCmdList.AKFOREVERTARGETER("hint add A Fine Mess = Messy Gnoll")
    check(rowFor(ns, OTHER .. ":1"), "taught by command"); equal(rowFor(ns, OTHER .. ":1").names[1], "Messy Gnoll")
    SlashCmdList.AKFOREVERTARGETER("hint list")
    check(printed("A Fine Mess -> Messy Gnoll") and printed("99-Year-Old Port -> Mad Magglish") and printed("Trouble at the Docks -> Mad Magglish"))
    SlashCmdList.AKFOREVERTARGETER("hint remove A Fine Mess")
    equal(rowFor(ns, OTHER .. ":1"), nil)
    SlashCmdList.AKFOREVERTARGETER("hint add Mess Cleaned = Messy Gnoll")
    check(rowFor(ns, OTHER .. ":1"), "taught by the objective as the tracker shows it")
    SlashCmdList.AKFOREVERTARGETER("hint remove Mess Cleaned")
    equal(rowFor(ns, OTHER .. ":1"), nil)
    SlashCmdList.AKFOREVERTARGETER("hint add nonsense")
    check(printed("usage: /akt hint add"))
end)

scenario("in a dungeon the panel is about the dungeon: ten turn-ins and the quests of other zones wait outside; the dungeon's own quests are known by its map or by their tag", function()
    local SURNAMES = { "Ashfist", "Blackmane", "Coldeye", "Dunhoof", "Earthsong", "Farstride", "Grimtusk", "Highmane", "Ironhide", "Jadefang" }
    local ns, state = start({}, function(s)
        s.watched = { KOBOLDS }
        for index, surname in ipairs(SURNAMES) do
            local id = 400 + index
            s.quests[id] = { title = "Errand " .. index, complete = true, completionText = "Speak with Holt " .. surname .. ".",
                objectives = { { text = "Thing: 1/1", type = "item", finished = true, fulfilled = 1, required = 1 } } }
            s.watched[#s.watched + 1] = id
        end
    end)
    equal(rowCount(ns), 12, "out in the world: two quest mobs and ten turn-ins - the panel is full")

    -- the way it went wrong: the dungeon's rows sorted after all of these, and the cap cut every one of them
    Mock.enterInstance(43, "Wailing Caverns", "party", 279)
    equal(rowFor(ns, "dg:43:Lady Anacondra").slot, 1, "the first boss on top")
    check(rowFor(ns, "dg:43:Mutanus the Devourer") and rowFor(ns, "dg:43:Deviate Faerie Dragon"), "down to the last boss and the rare")
    equal(rowCount(ns), 9, "and nothing else: nobody to turn in to in here, no quest with business in here")
    equal(ns.Panel:Describe().elsewhere, 11, "the title says how many wait outside")

    -- a quest with business in the dungeon: below the bosses
    state.quests[KOBOLDS].map = 279
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 10); equal(rowFor(ns, KOBOLDS .. ":2").slot, 11)
    -- a turn-in the dungeon's own map carries: last
    state.quests[401].map = 279
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, "401:turnin").slot, 12, "somebody in here takes it")
    equal(rowFor(ns, "402:turnin"), nil)

    -- THIS client will not say which map you are on in there (measured): the dungeon's own quests are
    -- known by their tag, everything else waits outside
    state.noQuestsOnMap = true
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowCount(ns), 9, "no map, no tag: the bosses and the rare - nothing from Hillsbrad")
    equal(ns.Panel:Describe().elsewhere, 11)
    check(ns.Panel:Describe().zoneNote:find("the dungeon's own only", 1, true), "the note says why: " .. tostring(ns.Panel:Describe().zoneNote))
    state.quests[KOBOLDS].tag = { tagID = 81, tagName = "Dungeon" }
    state.quests[403].tag = { tagID = 1, tagName = "Group" }
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 10, "a dungeon quest's mobs, below the bosses")
    equal(rowCount(ns), 11, "a group quest is no dungeon quest")
    state.quests[402].tag = { tagID = 62, tagName = "Raid" }
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, "402:turnin"), nil, "a raid quest ready to turn in: its NPC is outside all the same")
    state.secretApis.questTag = true
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowCount(ns), 9, "a tag the client will not show is no tag")
    state.secretApis.questTag = nil

    -- '/akt zone off' shows everything, in here too: the bosses still on top, the turn-ins last
    SlashCmdList.AKFOREVERTARGETER("zone off")
    equal(rowFor(ns, "dg:43:Lady Anacondra").slot, 1)
    equal(rowFor(ns, KOBOLDS .. ":1").slot, 10, "quest mobs below the dungeon")
    equal(rowFor(ns, "401:turnin").slot, 12, "turn-ins below those")
    equal(rowCount(ns), 20, "twenty rows fit inside")
    equal(rowFor(ns, "410:turnin"), nil, "the last turn-in is the one that waits")
    SlashCmdList.AKFOREVERTARGETER("zone on")
    state.quests[KOBOLDS].tag = nil
    state.noQuestsOnMap = nil
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()

    -- a boss dies: below the quest mobs, above nothing but the turn-ins
    state.units.target = { name = "Lady Anacondra", dead = true, classification = "elite", level = 20 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(rowFor(ns, "dg:43:Lord Cobrahn").slot, 1, "the next boss moves up")
    check(rowFor(ns, "dg:43:Lady Anacondra").slot > rowFor(ns, KOBOLDS .. ":2").slot, "the dead below the quest mobs")
    check(rowFor(ns, "dg:43:Lady Anacondra").slot < rowFor(ns, "401:turnin").slot, "and above the turn-in")

    Mock.enterInstance(nil)
    equal(rowCount(ns), 10, "back outside: the ten turn-ins (the kobolds' business is in the dungeon now)")
    equal(rowFor(ns, "dg:43:Lord Cobrahn"), nil)
end)

scenario("a quest after a boss takes no second row: the boss has one already", function()
    local FANG = 914
    local ns, state = start({}, function(s)
        s.quests[FANG] = { title = "Leaders of the Fang", tag = { tagID = 81, tagName = "Dungeon" }, objectives = {
            { text = "Lady Anacondra slain: 0/1", type = "monster", fulfilled = 0, required = 1 },
            { text = "Druid of the Fang slain: 0/4", type = "monster", fulfilled = 0, required = 4 },
        } }
        s.watched = { FANG }
    end)
    check(rowFor(ns, FANG .. ":1"), "out in the world the quest's row is all there is")
    state.noQuestsOnMap = true -- (as this client: no map in there)
    Mock.enterInstance(43, "Wailing Caverns", "party", 279)
    equal(rowFor(ns, FANG .. ":1"), nil, "inside, Lady Anacondra has her row as a boss")
    equal(rowFor(ns, "dg:43:Lady Anacondra").slot, 1)
    local druids = rowFor(ns, FANG .. ":2")
    check(druids, "the quest's other mobs keep theirs"); equal(druids.slot, 10, "below the bosses and the rare")
    check(druids.marker, "marked like any quest mob")
    local any = ns.Panel:Describe().any.macro
    local _, anacondras = any:gsub("Lady Anacondra", "")
    equal(anacondras, 1, "and the any key names her once")
    Mock.enterInstance(nil)
    state.noQuestsOnMap = nil
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    check(rowFor(ns, FANG .. ":1"), "back outside the quest row is back")
end)

scenario("a client that will not call it an instance: the instance's own type decides, then a dungeon's map by a name on the list - and '/akt dungeon list' says what the client says", function()
    local ns, state = start()
    state.watched = {}
    Mock.watchListChanged()
    state.instanceQuiet = "IsInInstance"
    Mock.enterInstance(43, "Wailing Caverns", "party")
    check(rowFor(ns, "dg:43:Lady Anacondra"), "IsInInstance says no, GetInstanceInfo's own type says party: that is enough")
    equal(ns.Dungeons:Current().how, "GetInstanceInfo")
    Mock.enterInstance(nil)
    equal(rowCount(ns), 0)

    state.instanceQuiet = "both"
    Mock.enterInstance(43, "Wailing Caverns", "party", 279)
    check(rowFor(ns, "dg:Wailing Caverns:Lady Anacondra"), "neither says so, but the map under your feet is a dungeon's, by a name on the list")
    equal(ns.Dungeons:Current().how, "the map")
    SlashCmdList.AKFOREVERTARGETER("dungeon list")
    check(printed("Wailing Caverns - known by the map"), "the list says how it knows")
    Mock.enterInstance(nil)
    equal(rowCount(ns), 0, "a zone's map is no dungeon")

    SlashCmdList.AKFOREVERTARGETER("dungeon list")
    check(printed("not in a dungeon or raid. The client says: in an instance = false (none); instance 'Eastern Kingdoms' (none, map 0); zone 'Durotar' / ''; world map 1411 'Durotar' (type 3)."),
        "out in the world it says what the client says, to be read out in a bug report")

    -- what the client said is in the log, taken when it mattered
    local seen
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "dungeon_where" and type(entry.d) == "table" and entry.d.mapName == "Wailing Caverns" then
            seen = entry.d
        end
    end
    check(seen, "dungeon_where is logged on the way in")
    equal(seen.inInstance, false); equal(seen.mapType, 4); equal(seen.uiMap, 279)
end)

scenario("the cave in front of an instance has rare spawns of its own: out in the world, by the subzone's name, after the quest rows", function()
    local ns, state = start()
    equal(rowFor(ns, "dg:out:Wailing Caverns:Boahn"), nil)
    local syncs = ns.Panel.work.syncs
    Mock.setSubZone("Lushwater Oasis")
    Mock.setSubZone("Wailing Caverns")
    local boahn = rowFor(ns, "dg:out:Wailing Caverns:Boahn")
    check(boahn, "a row for the rare before the portal"); equal(boahn.kind, "rare"); equal(boahn.progress, "rare")
    check(rowFor(ns, "dg:out:Wailing Caverns:Trigore the Lasher"))
    check(rowFor(ns, KOBOLDS .. ":1").slot < boahn.slot, "after the quest rows: out here they are extras")
    equal(rowFor(ns, "dg:out:Wailing Caverns:Lady Anacondra"), nil, "no bosses out here")
    equal(rowCount(ns), 4)

    -- inside the instance: the bosses and the rare that lives inside - not the cave's
    Mock.enterInstance(43, "Wailing Caverns", "party")
    check(rowFor(ns, "dg:43:Lady Anacondra")); equal(rowFor(ns, "dg:43:Boahn"), nil); equal(rowFor(ns, "dg:out:Wailing Caverns:Boahn"), nil)
    Mock.enterInstance(nil)
    check(rowFor(ns, "dg:out:Wailing Caverns:Boahn"), "and out again")

    -- seen dead: crossed off; a skull level out in the world is no boss; a rare met here is remembered
    state.units.target = { name = "Boahn", dead = true, classification = "rareelite", level = 20 }
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(rowFor(ns, "dg:out:Wailing Caverns:Boahn").done, true)
    state.units.mouseover = { name = "Passing Giant", classification = "elite", level = -1 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    equal(rowFor(ns, "dg:out:Wailing Caverns:Passing Giant"), nil, "a skull level out in the world is just somebody bigger than you")
    state.units.mouseover = { name = "Deviate Stranger", classification = "rare", level = 19 }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    check(rowFor(ns, "dg:out:Wailing Caverns:Deviate Stranger"), "a rare met in the cave is a row from then on")

    Mock.setSubZone("Lushwater Oasis")
    equal(rowFor(ns, "dg:out:Wailing Caverns:Trigore the Lasher"), nil, "out of the cave, they go")
    equal(rowCount(ns), 2)
    check(syncs < ns.Panel.work.syncs, "the panel followed")
end)

scenario("a bounty names its mob in the title, a trophy names its owner: a row before you have met him - a guess, until his own tooltip tells", function()
    local BRUUZ, SPIDER, SERENA, SYNDICATE, RATIONS, TWINS = 92706, 6284, 876, 549, 1300, 1301
    local ns, state = start({}, function(s)
        s.quests[BRUUZ] = { title = "WANTED: Bruuz", objectives = { { text = "0/1 Bruuz's Head", type = "item", fulfilled = 0, required = 1 } } }
        s.quests[SPIDER] = { title = "Arachnophobia", objectives = { { text = "0/1 Besseleth's Fang", type = "item", fulfilled = 0, required = 1 } } }
        s.quests[SERENA] = { title = "Serena Bloodfeather", objectives = { { text = "Serena's Head: 0/1", type = "item", fulfilled = 0, required = 1 } } }
        s.quests[SYNDICATE] = { title = "WANTED: Syndicate Personnel", objectives = {
            { text = "0/10 Syndicate Rogue slain", type = "monster", fulfilled = 0, required = 10 },
            { text = "0/10 Syndicate Watchman slain", type = "monster", fulfilled = 0, required = 10 } } }
        s.quests[RATIONS] = { title = "Supplies", objectives = { { text = "0/5 Hunter's Ration", type = "item", fulfilled = 0, required = 5 } } }
        s.quests[TWINS] = { title = "Wanted: Gorm!", objectives = {
            { text = "0/1 Gorm's Head", type = "item", fulfilled = 0, required = 1 },
            { text = "0/1 Gorm's Seal", type = "item", fulfilled = 0, required = 1 } } }
        s.watched = { BRUUZ, SPIDER, SERENA, SYNDICATE, RATIONS, TWINS }
    end)
    local bruuz = rowFor(ns, BRUUZ .. ":1")
    check(bruuz, "a row for the bounty before anybody has seen him")
    equal(bruuz.names[1], "Bruuz"); equal(bruuz.text, "Bruuz"); equal(bruuz.progress, "0/1")
    equal(#bruuz.names, 1, "the title and the trophy agree: named once")
    check(bruuz.macro:find("/targetexact Bruuz", 1, true), "a secure /targetexact like any other row")
    check(frameFor(BRUUZ .. ":1").guessed, "the row knows it is a guess")
    equal(rowFor(ns, SPIDER .. ":1").names[1], "Besseleth", "a trophy names its owner")
    equal(rowFor(ns, SERENA .. ":1").names[1], "Serena Bloodfeather", "and the quest's title has the whole name")
    equal(rowFor(ns, SYNDICATE .. ":1").names[1], "Syndicate Rogue")
    equal(#rowFor(ns, SYNDICATE .. ":1").names, 1, "a kill objective names its mob itself: no guess on top")
    check(not frameFor(SYNDICATE .. ":1").guessed)
    equal(rowFor(ns, RATIONS .. ":1"), nil, "five of something are nobody's trophy")
    equal(rowFor(ns, TWINS .. ":1").names[1], "Gorm", "the exclamation mark is not his")
    equal(rowFor(ns, TWINS .. ":2"), nil, "one guess, one row - however many trophies he carries")
    equal(ns.Quests.Wanted("Wanted! Otto and Falconcrest"), "Otto and Falconcrest")
    equal(ns.Quests.Wanted("The Wanted Man"), nil, "a title that only mentions the word is no bounty")
    equal(ns.Quests.Owner("0/1 Mankrik\226\128\153s Letter"), "Mankrik", "the typographic apostrophe too")

    -- his own tooltip tells: the guess steps back
    state.units.mouseover = { name = "Bruuz the Butcher", tooltip = { { QUEST_TITLE, "WANTED: Bruuz" }, { QUEST_OBJECTIVE, "0/1 Bruuz's Head" } } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    Mock.nextFrame()
    equal(rowFor(ns, BRUUZ .. ":1").names[1], "Bruuz the Butcher", "what his tooltip says is what he is called")
    equal(#rowFor(ns, BRUUZ .. ":1").names, 1)
    check(not frameFor(BRUUZ .. ":1").guessed, "and the row is no guess any more")

    -- the report says what each objective names, guess or not
    local said
    for _, decision in ipairs(ns.Panel:Describe().decisions) do
        if decision.id == SPIDER then
            said = decision.objectives[1]
        end
    end
    equal(said, "0/1 Besseleth's Fang [item] -> Besseleth (a guess)")
end)

scenario("more rows than fit: turn-ins give way first, the nearest quests stay where the client gives distances, the quest you picked always stays - and the note says how many wait", function()
    local SURNAMES = { "Ashfist", "Blackmane", "Coldeye", "Dunhoof", "Earthsong" }
    local ns, state = start({}, function(s)
        s.watched = {}
        for index, surname in ipairs(SURNAMES) do -- five turn-ins, first in the tracker
            local id = 400 + index
            s.quests[id] = { title = "Errand " .. index, complete = true, completionText = "Speak with Holt " .. surname .. ".",
                objectives = { { text = "Thing: 1/1", type = "item", finished = true, fulfilled = 1, required = 1 } } }
            s.watched[#s.watched + 1] = id
        end
        for index = 1, 10 do -- ten kill quests after them
            local id = 500 + index
            s.quests[id] = { title = "Hunt " .. index, objectives = { { text = "Beast " .. index .. " slain: 0/5", type = "monster", fulfilled = 0, required = 5 } } }
            s.watched[#s.watched + 1] = id
        end
    end)
    local function note()
        return ns.Panel.header.note.__text
    end
    -- nobody knows any distance: every mob stays, the turn-ins at the far end of the tracker give way
    equal(rowCount(ns), 12)
    for index = 1, 10 do
        check(rowFor(ns, (500 + index) .. ":1"), "mob " .. index .. " has its row")
    end
    check(rowFor(ns, "401:turnin") and rowFor(ns, "402:turnin"), "two turn-ins still fit")
    equal(rowFor(ns, "403:turnin"), nil); equal(rowFor(ns, "405:turnin"), nil)
    check(rowFor(ns, "401:turnin").slot < rowFor(ns, "501:1").slot, "those that stay keep the tracker's order")
    equal(ns.Panel.state, "12 target(s) of interest, 3 more did not fit")
    equal(note(), "+3 more", "the note says how many wait")
    equal(#ns.Panel:Describe().cutRows, 3); equal(ns.Panel:Describe().cutRows[1], "403:turnin Holt Coldeye", "and the report names them")

    -- the client gives distances: somebody to turn in to thirty yards away stays, the far ones go
    state.quests[405].yards = 30
    for index = 1, 10 do
        state.quests[500 + index].yards = 2000 + index
    end
    state.quests[510].yards = 50
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    check(rowFor(ns, "405:turnin"), "thirty yards away: that one stays")
    check(rowFor(ns, "401:turnin") and not rowFor(ns, "402:turnin"), "the others by the tracker's order")
    equal(rowCount(ns), 12)

    -- three more hunts, far away: the farthest are the ones that wait
    for index = 11, 13 do
        local id = 500 + index
        state.quests[id] = { title = "Hunt " .. index, yards = 5000 + index, objectives = { { text = "Beast " .. index .. " slain: 0/5", type = "monster", fulfilled = 0, required = 5 } } }
        state.watched[#state.watched + 1] = id
    end
    Mock.watchListChanged()
    equal(rowCount(ns), 12)
    check(rowFor(ns, "405:turnin") and rowFor(ns, "510:1") and rowFor(ns, "501:1") and rowFor(ns, "511:1"), "the nearest twelve")
    equal(rowFor(ns, "512:1"), nil); equal(rowFor(ns, "513:1"), nil); equal(rowFor(ns, "401:turnin"), nil)
    equal(note(), "+6 more")

    -- the quest you picked in the tracker always stays - the farthest of them all
    Mock.superTrack(513)
    check(rowFor(ns, "513:1"), "picked: it has its row")
    equal(rowFor(ns, "511:1"), nil, "and the next farthest gave way")
    equal(rowCount(ns), 12)

    -- ... and is here wherever the map puts it
    state.quests[512].map = 1413
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, "512:1"), nil, "the Barrens are elsewhere")
    Mock.superTrack(512)
    check(rowFor(ns, "512:1"), "but the quest you picked is the one you are on")
    local why
    for _, decision in ipairs(ns.Panel:Describe().decisions) do
        if decision.id == 512 then
            why = decision
        end
    end
    equal(why.why, "the quest you picked in the tracker"); equal(why.picked, true); equal(why.yards, 5012); equal(why.rows, 1)
    Mock.superTrack(nil)
    equal(rowFor(ns, "512:1"), nil)

    -- what you lowered is the first to wait
    ns.Panel:SetDeprio("510:1", true)
    Mock.fire("QUEST_LOG_UPDATE"); Mock.nextFrame()
    equal(rowFor(ns, "510:1"), nil, "fifty yards away, but you said it matters less")
end)

scenario("a type-in box at the bottom of the panel: a name, Enter, and it has a row - on top, marked first, never cut, wherever you are; right-click takes it off", function()
    local ns, state = start()
    local box = AKForeverTargeterTypeIn
    check(box and box:IsShown(), "the box is there")
    check(box.hint:IsShown(), "and says what it is for")
    local before = AKForeverTargeterPanel:GetHeight()
    Mock.enter(box, "  Bruuz  ")
    local row = rowFor(ns, "custom:Bruuz")
    check(row, "a row"); equal(row.kind, "custom"); equal(row.slot, 1, "on top"); equal(row.names[1], "Bruuz", "tidied")
    check(row.macro:find("/target Bruuz\n", 1, true) and not row.macro:find("targetexact", 1, true), "a typed name is a /target: " .. row.macro)
    equal(row.marker, 6, "the next free marker: the ones the quest mobs hold stay where they are")
    equal(box:GetText(), "", "the box is empty again"); equal(box:HasFocus(), false, "and the keyboard is yours")
    equal(ns.cdb.custom[1], "Bruuz")
    equal(AKForeverTargeterPanel:GetHeight(), before + 20, "one row taller")
    Mock.enter(box, "bruuz")
    check(printed("'Bruuz' is on the panel already")); equal(#ns.cdb.custom, 1)
    Mock.enter(box, "   ")
    equal(#ns.cdb.custom, 1, "nothing typed, nothing added")
    check(frameFor("custom:Bruuz").typeIn == nil)

    -- wherever you are, whatever the map says; the any key names it first
    Mock.setPlayerMap(1413)
    check(rowFor(ns, "custom:Bruuz"), "the map does not decide for a typed name")
    check(ns.Panel:Describe().any.macro:find("^/cleartarget\n/target %[noexists%] Bruuz\n/cleartarget %[dead%]\n"), ns.Panel:Describe().any.macro)
    Mock.setPlayerMap(1411)

    -- the beginning of a name will do: "defias" finds the nearest Defias of any kind, alive before dead
    Mock.enter(box, "defias")
    local loose = rowFor(ns, "custom:defias")
    check(loose and loose.macro:find("/target defias\n", 1, true), "typed as it was typed")
    local corpse, bandit, boar = { name = "Defias Pathstalker", dead = true }, { name = "Defias Bandit" }, { name = "Stonetusk Boar" }
    state.target, state.mobs = boar, { boar, bandit }
    Mock.click(frameFor("custom:defias"))
    equal(state.target, bandit, "a name that begins with what you typed"); equal(bandit.marker, loose.marker)
    state.target, state.mobs = boar, { boar, corpse }
    Mock.click(frameFor("custom:defias"))
    equal(corpse.marker, nil, "a corpse is no find, typed name or not")
    -- a quest's own mob is still asked for by its exact name
    check(rowFor(ns, KOBOLDS .. ":1").macro:find("/targetexact Kobold Vermin", 1, true))
    SlashCmdList.AKFOREVERTARGETER("remove defias")
    equal(rowFor(ns, "custom:defias"), nil)
    state.target, state.mobs = nil, {}

    -- never cut: a full panel gives way elsewhere
    for index = 1, 12 do
        local id = 700 + index
        state.quests[id] = { title = "Hunt " .. index, objectives = { { text = "Beast " .. index .. " slain: 0/5", type = "monster", fulfilled = 0, required = 5 } } }
        state.watched[#state.watched + 1] = id
    end
    Mock.watchListChanged()
    equal(rowCount(ns), 12); equal(rowFor(ns, "custom:Bruuz").slot, 1, "still on top")

    -- right-click takes it off
    Mock.rightClick(frameFor("custom:Bruuz"))
    equal(rowFor(ns, "custom:Bruuz"), nil); equal(#ns.cdb.custom, 0)

    -- the commands do the same
    SlashCmdList.AKFOREVERTARGETER("add Mad Magglish")
    check(rowFor(ns, "custom:Mad Magglish"))
    SlashCmdList.AKFOREVERTARGETER("typed")
    check(printed("1. Mad Magglish") and printed("1 typed-in name(s)"))
    SlashCmdList.AKFOREVERTARGETER("remove mad magglish")
    equal(rowFor(ns, "custom:Mad Magglish"), nil)
    SlashCmdList.AKFOREVERTARGETER("remove nobody")
    check(printed("usage: /akt remove"))
    SlashCmdList.AKFOREVERTARGETER("add")
    check(printed("usage: /akt add"))

    -- in a fight the name is noted and the row comes after
    Mock.setCombat(true)
    Mock.enter(box, "Bruuz")
    check(printed("'Bruuz' noted - its row comes after the fight"))
    equal(rowFor(ns, "custom:Bruuz"), nil, "no protected frame in a fight")
    Mock.setCombat(false)
    check(rowFor(ns, "custom:Bruuz"), "and there it is")

    -- the box can be turned off; the panel then hides with nothing to target
    state.watched = {}
    Mock.watchListChanged()
    SlashCmdList.AKFOREVERTARGETER("remove Bruuz")
    check(AKForeverTargeterPanel:IsShown(), "nothing to target, but the box is there")
    SlashCmdList.AKFOREVERTARGETER("typein off")
    equal(box:IsShown(), false); equal(AKForeverTargeterPanel:IsShown(), false, "nothing to target and no box: no panel")
    SlashCmdList.AKFOREVERTARGETER("typein on")
    check(box:IsShown() and AKForeverTargeterPanel:IsShown())
    SlashCmdList.AKFOREVERTARGETER("off")
    equal(AKForeverTargeterPanel:IsShown(), false, "/akt off takes the box along")
    SlashCmdList.AKFOREVERTARGETER("on")

    -- typed names come back next session
    SlashCmdList.AKFOREVERTARGETER("add Bruuz")
    local db = AKForeverTargeterDB
    ns = start({ db = db })
    check(rowFor(ns, "custom:Bruuz"), "remembered")
    equal(ns.Panel:Describe().typed[1], "Bruuz")
end)

------------------------------------------------------------------------
-- A battleground: the other team as rows, the two teams by class
------------------------------------------------------------------------
local HORDE, ALLIANCE = 0, 1

-- You are Horde (state.team = 0): three of yours, five of theirs.
local function warsongScores()
    return {
        { name = "Purrdee", faction = HORDE, classToken = "SHAMAN", className = "Shaman", you = true },
        { name = "Grok", faction = HORDE, classToken = "WARRIOR", className = "Warrior" },
        { name = "Zug", faction = HORDE, classToken = "WARRIOR", className = "Warrior" },
        { name = "Zed", faction = ALLIANCE, classToken = "WARRIOR", className = "Warrior" },
        { name = "Cara", faction = ALLIANCE, classToken = "MAGE", className = "Mage" },
        { name = "Anna", faction = ALLIANCE, classToken = "PRIEST", className = "Priest" },
        { name = "Dru", faction = ALLIANCE, classToken = "DRUID", className = "Druid" },
        { name = "Bob", faction = ALLIANCE, classToken = "PALADIN", className = "Paladin" },
    }
end

local function enterWarsong()
    Mock.enterInstance(489, "Warsong Gulch", "pvp")
    Mock.nextFrame()
end

local function columnTexts(cells)
    local texts = {}
    for index, cell in ipairs(cells) do
        texts[index] = cell.__text or ""
    end
    return table.concat(texts, " "):gsub("%s+$", "")
end

scenario("in a battleground the other team's players are the rows: those who can heal first, each name in its class colour, a click targets the player - and no quest takes a row", function()
    local ns, state = start()
    check(rowFor(ns, KOBOLDS .. ":1"), "out in the world: the quest's rows")
    equal(state.scoreAsks, 0, "out of a battleground nobody asks for a scoreboard")
    enterWarsong()
    check(state.scoreAsks >= 1, "walking in asks the server for the scoreboard")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "in there no quest takes a row")
    equal(ns.Panel.comp.hint.__text, "waiting for the scoreboard", "until the server has answered, the panel says so")
    check(AKForeverTargeterPanel:IsShown(), "the panel is up")

    Mock.scoreboard(warsongScores())
    equal(ns.Panel.comp.hint.__text, "")
    equal(rowCount(ns), 5, "five of theirs, five rows")
    equal(rowFor(ns, "bg:Purrdee"), nil, "your own side has no rows"); equal(rowFor(ns, "bg:Grok"), nil)
    local anna, bob, dru, zed, cara = rowFor(ns, "bg:Anna"), rowFor(ns, "bg:Bob"), rowFor(ns, "bg:Dru"), rowFor(ns, "bg:Zed"), rowFor(ns, "bg:Cara")
    equal(anna.slot, 1, "the priest first"); equal(bob.slot, 2, "then the paladin"); equal(dru.slot, 3, "then the druid")
    equal(zed.slot, 4, "then those who cannot heal: the warrior"); equal(cara.slot, 5, "and the mage")
    equal(anna.kind, "enemy"); equal(anna.text, "Anna"); equal(anna.class, "PRIEST")
    equal(anna.progress, "|cff40ff40+|r Priest", "a class that can heal has the mark before its name")
    equal(zed.progress, "Warrior", "a class that cannot has none")
    equal(anna.marker, nil, "no raid marker for a player")
    check(anna.macro:find("/targetexact Anna", 1, true), "a secure /targetexact by the player's name")
    check(not anna.macro:find("/tm", 1, true), "and no marking line")

    -- the name in the class colour, the class's icon beside it
    local annaFrame, zedFrame, bobFrame = frameFor("bg:Anna"), frameFor("bg:Zed"), frameFor("bg:Bob")
    equal(bobFrame.name.__textColor[2], 0.55, "a paladin is pink")
    local white, tan = annaFrame.name.__textColor, zedFrame.name.__textColor
    equal(white[1], 1); equal(white[2], 1); equal(white[3], 1, "a priest is white")
    equal(tan[1], 0.78); equal(tan[2], 0.61); equal(tan[3], 0.43, "a warrior is tan")
    check(annaFrame.icon.__texture:find("Icons-Classes", 1, true), "the sheet of class icons")
    equal(annaFrame.icon.__texCoord[1], 0.49609375, "the priest's corner of it"); equal(annaFrame.icon.__texCoord[3], 0.25)
    equal(zedFrame.icon.__texCoord[1], 0, "the warrior's"); equal(zedFrame.icon.__texCoord[4], 0.25)

    -- a click targets that player; nobody of that name around changes nothing
    state.mobs = { { name = "Zed" }, { name = "Anna" } }
    Mock.click(annaFrame)
    equal(state.target.name, "Anna")
    Mock.click(frameFor("bg:Bob"))
    equal(state.target.name, "Anna", "Bob is not around: the target stays")

    -- the any key: those who can heal first, the dead passed over
    local any = ns.Panel:Describe().any.macro
    check(any:find("/targetexact [noexists] Anna", 1, true) < any:find("/targetexact [noexists] Zed", 1, true), "in the panel's order")
    state.mobs = { { name = "Anna", dead = true }, { name = "Zed" } }
    state.target = nil
    Mock.click(AKForeverTargeterAnyButton)
    equal(state.target.name, "Zed", "the priest is dead: the key lands on the first of them alive")

    -- the report
    SlashCmdList.AKFOREVERTARGETER("diag")
    local report = AKForeverTargeterDB.diag.battleground
    equal(report.current.name, "Warsong Gulch"); equal(report.current.key, "489")
    equal(report.you, "Horde"); equal(report.youHow, "your own line, by GUID")
    equal(report.horde, 3); equal(report.alliance, 5); equal(report.lastRead.players, 8)

    -- out again: the rows go, the quests are back, the rows' names are white again
    Mock.enterInstance(nil)
    Mock.nextFrame()
    equal(rowFor(ns, "bg:Anna"), nil, "back in the world: no player rows")
    local vermin = frameFor(KOBOLDS .. ":1")
    check(vermin, "the quest's rows are back")
    local worker = frameFor(KOBOLDS .. ":2")
    equal(worker, bobFrame, "the second quest row is the frame the paladin had")
    equal(worker.name.__textColor[1], 1); equal(worker.name.__textColor[2], 1); equal(worker.name.__textColor[3], 1, "a row that held a paladin is white again")
    equal(vermin.icon.__texCoord[2], 1, "and its icon is whole again"); equal(worker.icon.__texCoord[2], 1)
    equal(ns.Panel.comp.you.__text, "", "the team lines are gone")
end)

scenario("the two teams by class: a column for every class either side has, in its colour, your count and theirs under it - and the note says how many against how many", function()
    local ns, state = start()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    local comp = ns.Panel.comp
    equal(columnTexts(comp.header), "Pr Pa Sh Dr Wa Ma", "the classes present, those who can heal first")
    equal(comp.you.__text, "You"); equal(comp.them.__text, "Them")
    equal(columnTexts(comp.mine), "- - 1 - 2 -", "yours: a shaman and two warriors")
    equal(columnTexts(comp.theirs), "1 1 - 1 1 1", "theirs")
    equal(ns.Panel.header.note.__text, "3 v 5", "you against them")
    local shaman = comp.header[3].__textColor
    equal(shaman[1], 0); equal(shaman[2], 0.44); equal(shaman[3], 0.87, "a column wears its class's colour")
    equal(comp.mine[5].__textColor[1], 0.78, "and so does a count")
    equal(comp.mine[1].__textColor[1], 0.45, "a dash is dim")
    equal(ns.Panel:Describe().teams.shown, true); equal(ns.Panel:Describe().teams.sizes, "3 v 5")

    -- the rows sit below the team lines, and the panel is that much taller
    local first = frameFor("bg:Anna")
    local _, _, _, _, y = first:GetPoint(1)
    equal(y, -(22 + 42), "the first row starts under the three lines")
    equal(AKForeverTargeterPanel:GetHeight(), 22 + 42 + 5 * 20 + 8 + 26)

    -- a name you typed in before walking in keeps its row, on top - and moves down under the lines with the rest
    Mock.enterInstance(nil)
    Mock.nextFrame()
    SlashCmdList.AKFOREVERTARGETER("add Flag Carrier")
    local typed = frameFor("custom:Flag Carrier")
    local _, _, _, _, before = typed:GetPoint(1)
    equal(before, -22, "out in the world: under the title")
    enterWarsong()
    Mock.scoreboard()
    equal(frameFor("custom:Flag Carrier"), typed, "the same row")
    local _, _, _, _, after = typed:GetPoint(1)
    equal(after, -(22 + 42), "in the battleground: under the team lines")
    equal(rowFor(ns, "bg:Anna").slot, 2, "the players below what you typed")
    SlashCmdList.AKFOREVERTARGETER("remove Flag Carrier")

    -- somebody joins your side: the lines follow
    local scores = warsongScores()
    scores[#scores + 1] = { name = "Moo", faction = HORDE, classToken = "DRUID", className = "Druid" }
    Mock.scoreboard(scores)
    equal(columnTexts(comp.mine), "- - 1 1 2 -"); equal(ns.Panel.header.note.__text, "4 v 5")

    Mock.enterInstance(nil)
    Mock.nextFrame()
    equal(columnTexts(comp.header), "", "out of the battleground the lines are empty")
    equal(ns.Panel.header.note.__text, "")
    local _, _, _, _, back = frameFor(KOBOLDS .. ":1"):GetPoint(1)
    equal(back, -22, "and the rows are back under the title")
end)

scenario("in a fight the rows wait: a player who joins has a row after it, one who left goes dim - while the team lines follow at once", function()
    local ns, state = start()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    Mock.setCombat(true)
    local scores = warsongScores()
    table.remove(scores, 4) -- Zed left
    scores[#scores + 1] = { name = "Eve", faction = ALLIANCE, classToken = "PRIEST", className = "Priest" }
    Mock.scoreboard(scores)
    equal(rowFor(ns, "bg:Eve"), nil, "no new row in a fight: a row is protected")
    local zed = frameFor("bg:Zed")
    equal(zed.progress:GetText(), "gone", "the one who left says so")
    equal(zed:GetAlpha(), 0.35, "and is dim")
    equal(columnTexts(ns.Panel.comp.theirs), "2 1 - 1 - 1", "the lines know at once: two priests, no warrior")
    equal(ns.Panel.header.note.__text, "3 v 5")
    Mock.setCombat(false)
    check(rowFor(ns, "bg:Eve"), "after the fight she has her row")
    equal(rowFor(ns, "bg:Zed"), nil, "and his is gone")
    equal(rowFor(ns, "bg:Anna").slot, 1); equal(rowFor(ns, "bg:Eve").slot, 2, "priests by name")
end)

scenario("the scoreboard is asked for on the moments of a match, never twice within five seconds, and never out of a battleground", function()
    local ns, state = start()
    Mock.fire("PLAYER_TARGET_CHANGED")
    Mock.setCombat(true); Mock.setCombat(false)
    equal(state.scoreAsks, 0, "out in the world: never")
    enterWarsong()
    equal(state.scoreAsks, 1, "on the way in")
    Mock.fire("PLAYER_TARGET_CHANGED"); Mock.fire("GROUP_ROSTER_UPDATE"); Mock.fire("BATTLEGROUND_POINTS_UPDATE")
    equal(state.scoreAsks, 1, "not again within five seconds, whatever happens")
    Mock.now = Mock.now + 6
    Mock.fire("PLAYER_TARGET_CHANGED")
    equal(state.scoreAsks, 2, "a new target, six seconds on: asked")
    Mock.now = Mock.now + 6
    Mock.setCombat(true)
    equal(state.scoreAsks, 3, "a fight begins")
    Mock.now = Mock.now + 6
    Mock.setCombat(false)
    equal(state.scoreAsks, 4, "and ends")
    equal(ns.Battleground:Describe().work.asks, 4)
    check(ns.Battleground:Describe().work.held >= 2, "the asks held back are counted")
end)

scenario("in a battleground only the PvP quests keep their rows: a quest of the world outside and a turn-in for somebody in town have none - in Alterac Valley too, and whichever quest you picked", function()
    local DREK, ARMOR = 900, 901
    local ns, state = start({}, function(s)
        s.quests[DREK] = { title = "The Battle for Alterac", tag = { tagID = 41, tagName = "PvP" }, objectives = {
            { text = "Vanndar Stormpike slain: 0/1", type = "monster", fulfilled = 0, required = 1 },
        } }
        s.quests[ARMOR] = { title = "Enemy Booty", tag = { tagID = 41, tagName = "PvP" }, objectives = {
            { text = "Armor Scraps: 20/20", type = "item", finished = true, fulfilled = 20, required = 20 },
        }, complete = true, completionText = "Bring them to Smith Regzar." }
        s.watched = { KOBOLDS, TURNIN, DREK, ARMOR }
    end)
    check(rowFor(ns, KOBOLDS .. ":1") and rowFor(ns, TURNIN .. ":turnin") and rowFor(ns, DREK .. ":1") and rowFor(ns, ARMOR .. ":turnin"),
        "out in the world every one of them has its row")

    Mock.enterInstance(30, "Alterac Valley", "pvp")
    Mock.nextFrame()
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "a kill quest of the world outside: no row in there")
    equal(rowFor(ns, KOBOLDS .. ":2"), nil)
    equal(rowFor(ns, TURNIN .. ":turnin"), nil, "a turn-in for somebody in town: no row in there")
    check(rowFor(ns, DREK .. ":1"), "the PvP quest's mob keeps its row")
    equal(rowFor(ns, DREK .. ":1").text, "Vanndar Stormpike")
    check(rowFor(ns, ARMOR .. ":turnin"), "and so does a PvP quest's turn-in: its NPC stands in there")
    equal(rowCount(ns), 2)
    equal(ns.Panel.header.note.__text, "", "nothing is counted as elsewhere: it is left out on purpose")
    equal(ns.Panel.zoneNote, "in Alterac Valley: PvP quests only")
    Mock.superTrack(KOBOLDS)
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "the quest you picked in the tracker makes no difference in there")
    Mock.superTrack(nil)

    -- the report says why
    SlashCmdList.AKFOREVERTARGETER("diag")
    local decisions = AKForeverTargeterDB.diag.panel.decisions
    equal(decisions[1].here, false); equal(decisions[1].why, "not a PvP quest: no tag")
    equal(decisions[3].here, true); equal(decisions[3].why, "a PvP quest: PvP")
    equal(AKForeverTargeterDB.diag.quests[3].pvpQuest[1], true)
    equal(AKForeverTargeterDB.diag.battleground.place, "Alterac Valley")

    -- a client that keeps the tag to itself: no quest is taken for a PvP quest
    state.secretApis.questTag = true
    Mock.questLogChanged()
    equal(rowCount(ns), 0)
    state.secretApis.questTag = nil
    Mock.questLogChanged()
    equal(rowCount(ns), 2)

    -- a battleground with player rows: the PvP quests below the other team
    Mock.enterInstance(nil)
    Mock.nextFrame()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    equal(rowCount(ns), 7, "five players and the two PvP rows")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil); equal(rowFor(ns, TURNIN .. ":turnin"), nil)
    check(rowFor(ns, DREK .. ":1").slot > rowFor(ns, "bg:Cara").slot, "the quest rows below the players")
    equal(ns.Panel.header.note.__text, "3 v 5", "the note is the teams' sizes and nothing else")

    -- '/akt zone off' shows every quest in there; '/akt bg off' makes a battleground a place like any other
    SlashCmdList.AKFOREVERTARGETER("zone off")
    check(rowFor(ns, KOBOLDS .. ":1") and rowFor(ns, TURNIN .. ":turnin"), "/akt zone off: all of them")
    SlashCmdList.AKFOREVERTARGETER("zone on")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil)
    SlashCmdList.AKFOREVERTARGETER("bg off")
    check(rowFor(ns, KOBOLDS .. ":1") and rowFor(ns, TURNIN .. ":turnin"), "/akt bg off: the panel is what it is everywhere else")
    equal(rowFor(ns, "bg:Anna"), nil)
    SlashCmdList.AKFOREVERTARGETER("bg on")

    Mock.enterInstance(nil)
    Mock.nextFrame()
    check(rowFor(ns, KOBOLDS .. ":1") and rowFor(ns, TURNIN .. ":turnin") and rowFor(ns, DREK .. ":1"), "back in the world: every row is back")
end)

scenario("Alterac Valley has no player rows and no team lines, and '/akt bg off' leaves every battleground alone", function()
    local ns, state = start()
    Mock.enterInstance(30, "Alterac Valley", "pvp")
    Mock.nextFrame()
    Mock.scoreboard(warsongScores())
    equal(rowFor(ns, "bg:Anna"), nil, "forty a side: no rows")
    equal(state.scoreAsks, 0, "and no scoreboard asked for")
    equal(ns.Panel.comp.you.__text, "", "no team lines")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil, "but it is a battleground: a quest of the world outside has no row")
    equal(ns.Battleground:Describe().leftAlone, "Alterac Valley")
    Mock.enterInstance(30, "Alteractal", "pvp") -- under another name, by its number
    Mock.nextFrame()
    Mock.scoreboard()
    equal(rowFor(ns, "bg:Anna"), nil, "Alterac Valley by its number alone")
    Mock.enterInstance(nil)
    Mock.nextFrame()
    state.secretApis.GetInstanceInfo = true -- a client that names nothing in there: still a battleground
    Mock.enterInstance(30, "Alterac Valley", "pvp")
    Mock.nextFrame()
    Mock.scoreboard()
    check(rowFor(ns, "bg:Anna"), "a battleground the client will not name gets its rows")
    state.secretApis.GetInstanceInfo = nil

    Mock.enterInstance(nil)
    Mock.nextFrame()
    SlashCmdList.AKFOREVERTARGETER("bg off")
    check(printed("battleground rows are off"), "the command answers")
    enterWarsong()
    Mock.scoreboard(warsongScores())
    equal(rowFor(ns, "bg:Anna"), nil, "/akt bg off: Warsong changes nothing either")
    check(rowFor(ns, KOBOLDS .. ":1"))
    SlashCmdList.AKFOREVERTARGETER("bg on")
    Mock.scoreboard()
    check(rowFor(ns, "bg:Anna"), "/akt bg on, in there: the rows come with the next scoreboard")
    equal(rowFor(ns, KOBOLDS .. ":1"), nil)

    -- '/akt zone off' shows the quests in there too, below the players
    SlashCmdList.AKFOREVERTARGETER("zone off")
    check(rowFor(ns, KOBOLDS .. ":1").slot > rowFor(ns, "bg:Cara").slot, "the quests below the other team")
end)

scenario("a scoreboard that says less: one side's tab picked, a client keeping lines or names to itself, no word on your side - nothing breaks, and what was known stays", function()
    local ns, state = start()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    equal(rowCount(ns), 5)

    -- the scoreboard's Horde tab: the client hands over your side only
    state.scoreTab = HORDE
    local scores = warsongScores()
    scores[#scores + 1] = { name = "Moo", faction = HORDE, classToken = "DRUID", className = "Druid" }
    Mock.scoreboard(scores)
    equal(rowCount(ns), 5, "the other team keeps the players it was last seen with")
    equal(ns.Panel.header.note.__text, "4 v 5", "while your side is counted afresh")
    state.scoreTab = nil

    -- the whole line secret, then the names secret: nothing is touched, nothing changes
    state.secretApis.scoreInfo = true
    Mock.scoreboard()
    equal(rowCount(ns), 5)
    state.secretApis.scoreInfo = nil
    state.secretApis.scoreNames = true
    Mock.scoreboard()
    equal(rowCount(ns), 5)
    equal(ns.Battleground:Describe().lastRead.unreadable, 9, "the report counts the lines it could not read")
    Mock.enterInstance(nil); Mock.nextFrame(); enterWarsong()
    Mock.scoreboard()
    equal(rowCount(ns), 0, "a match of which no name was ever readable has no rows")
    equal(ns.Panel.comp.hint.__text, "the game keeps the teams to itself", "and the panel says why")
    state.secretApis.scoreNames = nil
    Mock.scoreboard()
    equal(rowCount(ns), 5, "readable again: the rows come")
    equal(ns.Panel.comp.hint.__text, "")
    state.secretApis.scoreNames = true
    state.secretApis.scoreNames = nil
    state.secretApis.scoreCount = true
    Mock.scoreboard()
    equal(rowCount(ns), 5)
    state.secretApis.scoreCount = nil

    -- a scoreboard without your own line: what the client says of your side decides - the match's side
    -- first, your faction when the client keeps that to itself
    Mock.enterInstance(nil)
    Mock.nextFrame()
    local withoutYou = warsongScores()
    table.remove(withoutYou, 1)
    state.team = ALLIANCE
    enterWarsong()
    Mock.scoreboard(withoutYou)
    equal(ns.Battleground:Describe().youHow, "GetBattlefieldArenaFaction")
    equal(rowCount(ns), 2, "you are Alliance now: the two Horde players are the rows")
    Mock.enterInstance(nil)
    Mock.nextFrame()
    state.secretApis.arenaFaction = true
    enterWarsong()
    Mock.scoreboard(withoutYou)
    equal(ns.Battleground:Describe().youHow, "UnitFactionGroup")
    equal(rowCount(ns), 2)
    check(rowFor(ns, "bg:Grok") and rowFor(ns, "bg:Zug"))
end)

scenario("your side is the side your own line is on, whatever the client says of your faction: your own team never gets rows", function()
    -- Seen in Arathi Basin, 2026-12-18: the client said team 0 while the player's line stood with team 1,
    -- and the panel listed his own team as the targets.
    local function mixed()
        local scores = warsongScores()
        scores[1].faction = ALLIANCE -- your own line: with Zed, Cara, Anna, Dru and Bob
        scores[4].faction = HORDE    -- Zed fights beside Grok and Zug
        return scores
    end
    local ns, state = start()
    state.team = HORDE -- what GetBattlefieldArenaFaction says
    enterWarsong()
    Mock.scoreboard(mixed())
    equal(ns.Battleground:Describe().you, "Alliance", "the side of your own line")
    equal(ns.Battleground:Describe().youHow, "your own line, by GUID")
    equal(rowCount(ns), 3, "the three on the other side are the rows")
    check(rowFor(ns, "bg:Grok") and rowFor(ns, "bg:Zug") and rowFor(ns, "bg:Zed"))
    equal(rowFor(ns, "bg:Anna"), nil, "nobody of your own side"); equal(rowFor(ns, "bg:Purrdee"), nil)
    equal(columnTexts(ns.Panel.comp.header), "Pr Pa Sh Dr Wa Ma")
    equal(columnTexts(ns.Panel.comp.mine), "1 1 1 1 - 1", "'You' is your side: five, with you")
    equal(columnTexts(ns.Panel.comp.theirs), "- - - - 3 -", "'Them' is the three warriors")
    equal(ns.Panel.header.note.__text, "5 v 3")

    -- a client without the lookup by GUID: your name among the lines says the same - a Forever name, the
    -- surname in the second slot
    Mock.enterInstance(nil)
    Mock.nextFrame()
    local named, namedState = start({ surname = "Bubson", build70170 = true })
    namedState.team = HORDE
    namedState.secretApis.scoreByGuid = true
    enterWarsong()
    local scores = mixed()
    scores[1].name = "Purrdee Bubson"
    Mock.scoreboard(scores)
    equal(named.Battleground:Describe().youHow, "your own line, by name")
    equal(rowCount(named), 3); check(rowFor(named, "bg:Grok")); equal(rowFor(named, "bg:Anna"), nil)

    -- a click that lands is logged as one: the target's name comes as first name and surname apart
    scores[2].name = "Grok Smash"
    Mock.scoreboard(scores)
    namedState.mobs = { { name = "Grok Smash", first = "Grok", surname = "Smash" } }
    Mock.click(frameFor("bg:Grok Smash"))
    equal(namedState.target.name, "Grok Smash")
    local last = named.sessionLog[#named.sessionLog]
    equal(last.k, "click"); equal(last.d.found, true, "found, by first name and surname together")
    equal(last.d.target, "Grok Smash")

    -- the Alliance tab picked on the scoreboard: your line is not among those handed over, and nothing
    -- weaker overrules what your line said
    namedState.scoreTab = HORDE
    Mock.scoreboard()
    equal(named.Battleground:Describe().you, "Alliance", "your side stays what your line said")
    equal(rowCount(named), 3)
end)


scenario("a right-click hides a player for this match - nothing about another player is saved - and a new match starts with everybody", function()
    local ns, state = start()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    Mock.rightClick(frameFor("bg:Cara"))
    equal(rowFor(ns, "bg:Cara"), nil, "hidden")
    equal(rowCount(ns), 4)
    equal(ns.Panel.header.note.__text, "3 v 5, 1 hidden", "counted beside the sizes")
    equal(next(AKForeverTargeterDB.hidden or {}), nil, "not in the settings file")
    Mock.rightClick(frameFor("bg:Zed"), true)
    equal(rowFor(ns, "bg:Zed"), nil, "Shift makes no difference for a player: hidden")
    equal(next(AKForeverTargeterDB.deprio or {}), nil)
    SlashCmdList.AKFOREVERTARGETER("unhide 1")
    check(rowFor(ns, "bg:Cara") or rowFor(ns, "bg:Zed"), "'/akt unhide 1' brings one back")
    Mock.runScript(AKForeverTargeterPanel, "OnMouseUp", "RightButton")
    equal(rowCount(ns), 5, "a right-click on the panel brings them all back")

    Mock.rightClick(frameFor("bg:Cara"))
    equal(rowCount(ns), 4)
    Mock.enterInstance(nil)
    Mock.nextFrame()
    enterWarsong()
    Mock.scoreboard(warsongScores())
    equal(rowCount(ns), 5, "the next match starts with everybody")
end)

scenario("more players than the panel holds: twenty rows, those who can heal kept, and the note says how many more", function()
    local ns, state = start()
    enterWarsong()
    local scores = { { name = "Purrdee", faction = HORDE, classToken = "SHAMAN", className = "Shaman" } }
    for index = 1, 22 do
        scores[#scores + 1] = { name = string.format("Mage%02d", index), faction = ALLIANCE, classToken = "MAGE", className = "Mage" }
    end
    for index = 1, 3 do
        scores[#scores + 1] = { name = "Priest" .. index, faction = ALLIANCE, classToken = "PRIEST", className = "Priest" }
    end
    Mock.scoreboard(scores)
    equal(rowCount(ns), 20, "twenty rows")
    equal(rowFor(ns, "bg:Priest3").slot, 3, "the priests are on top, so they stay")
    equal(rowFor(ns, "bg:Mage22"), nil, "the last mages wait")
    equal(ns.Panel.header.note.__text, "1 v 25, +5 more")
    check(#ns.Panel:Describe().any.macro <= 1000, "the any key's macro stays within the limit")
end)

scenario("diagnostics and logout run; the report is SavedVariables-safe and holds no frame", function()
    local ns, state = start({}, function(s) s.watched = { KOBOLDS, DUST, TURNIN } end)
    state.units.mouseover = { name = "Kobold Miner", tooltip = { { QUEST_TITLE, "Gold Dust Exchange" }, { QUEST_OBJECTIVE, "Gold Dust: 2/10" } } }
    Mock.fire("UPDATE_MOUSEOVER_UNIT")
    Mock.acceptQuest(TURNIN, "Holt Thunderhorn")
    Mock.fire("ADDON_ACTION_BLOCKED", "SomeOtherAddon", "ObjectiveTrackerFrame:SetPoint()")
    SlashCmdList.AKFOREVERTARGETER("diag")
    Mock.fire("PLAYER_LOGOUT")

    local report = AKForeverTargeterDB.diag
    equal(report.asked, true, "the report you asked for is the one that is kept")
    check(AKForeverTargeterDB.diagAtLogout, "the logout's goes beside it")
    equal(#report.panel.decisions, 3, "the panel's last pass, quest by quest")
    equal(report.panel.decisions[1].title, "Kobold Camp Cleanup"); equal(report.panel.decisions[1].here, true); equal(report.panel.decisions[1].rows, 2)
    equal(report.panel.decisions[1].objectives[1], "Kobold Vermin slain: 3/10 [monster] -> Kobold Vermin")
    check(report.panel.decisions[3].objectives[1]:find("turn in -> Holt Thunderhorn", 1, true), "who to turn in to: " .. tostring(report.panel.decisions[3].objectives[1]))
    equal(report.addonVersion, "0.1.0-test")
    equal(report.quests[1].objectives[1].mobFromText, "Kobold Vermin")
    equal(report.quests[1].objectives[1].numbers, "3/10")
    equal(report.quests[3].readyForTurnIn, true)
    equal(report.quests[3].giverNames[1], "Holt Thunderhorn")
    equal(report.givers[TURNIN], "Holt Thunderhorn")
    equal(report.tooltipSamples[1].mob, "Kobold Miner")
    equal(#report.panel.inUse, 4)
    equal(report.panel.inUse[4].kind, "giver")
    equal(report.markerMenu.modifier, "off", "the key you bound is the way in, not a modifier")
    equal(report.blockedActions[1].addon, "SomeOtherAddon", "blocked actions of OTHER addons are kept too")
    equal(report.blockedActions[1].ours, false)

    local function walk(value, path)
        local kind = type(value)
        check(kind == "table" or kind == "string" or kind == "number" or kind == "boolean", path .. " holds a " .. kind)
        if kind == "table" then
            check(rawget(value, "__kind") == nil, path .. " is a frame")
            for k, v in pairs(value) do
                walk(v, path .. "." .. tostring(k))
            end
        end
    end
    walk(AKForeverTargeterDB, "AKForeverTargeterDB")
end)

scenario("the version: the packager's stamp, a working copy, a release tag", function()
    equal(start().version, "0.1.0-test", "the version the packager stamped into the TOC")
    equal(start({ version = "@project-version@" }).version, "dev", "a working copy: the TOC still holds the packager's token")
    equal(start({ version = "v0.1.0" }).version, "0.1.0", "a release tag: printed as v0.1.0, not vv0.1.0")
end)

-- The character's profile ------------------------------------------------------------------------------------
-- Since client build 1.60.1.70170 (Oct 1 2026) the surname sits where the realm used to be: UnitFullName("player")
-- answers "Purrdee", "Bubson" instead of "Purrdee Bubson", "ClassicBetaPvE". The profile key must not care.
scenario("one profile per character: the full name and the realm, the same on the old client and on build 70170", function()
    equal(start({ surname = "Bubson" }).characterKey, "Purrdee Bubson - TestRealm", "the old client: the name slot full, the realm slot the realm")
    equal(start({ surname = "Bubson", freshLogin = true }).characterKey, "Purrdee Bubson - TestRealm", "a fresh login on the old client: no realm slot yet")
    local ns = start({ surname = "Bubson", build70170 = true })
    equal(ns.characterKey, "Purrdee Bubson - TestRealm", "build 70170: the surname in the realm slot")
    equal(ns.cdb, AKForeverTargeterDB.chars["Purrdee Bubson - TestRealm"], "the profile sits in the account-wide table")
    equal(start({ surname = "Bubson", build70170 = true, normalizedRealm = false }).characterKey, "Purrdee Bubson - TestRealm", "no GetNormalizedRealmName: GetRealmName() squeezed")
    equal(start().characterKey, "Purrdee - TestRealm", "no surname: name and realm")
end)

scenario("a cold login: no name when the addon loads; the profile is bound at PLAYER_LOGIN, never saved as Unknown, and an early write lands in it", function()
    local ns, state = Mock.install({ surname = "Bubson", build70170 = true, coldLogin = true })
    Mock.fire("ADDON_LOADED", "AKForeverTargeter")
    equal(ns.characterKey, nil, "nothing to bind to yet")
    ns.cdb.early = { note = "written before the name was known" } -- what a module might do between the two events
    state.coldLogin = false
    Mock.fire("PLAYER_LOGIN")
    equal(ns.characterKey, "Purrdee Bubson - TestRealm")
    local profile = AKForeverTargeterDB.chars["Purrdee Bubson - TestRealm"]
    equal(ns.cdb, profile, "bound to the saved table")
    equal(profile.early.note, "written before the name was known", "the stand-in's writes are folded in")
    local keys = {}
    for key in pairs(AKForeverTargeterDB.chars) do
        keys[#keys + 1] = key
    end
    equal(#keys, 1, "one profile and no 'Unknown - TestRealm': " .. table.concat(keys, ", "))
end)

scenario("the game names no realm: the character keeps the profile it has, a profile begun under the first name alone is folded into it, and the surname is never taken for a realm", function()
    -- the long-standing profile, the stray the days without a realm began, and another character
    local db = { chars = {
        ["Purrdee Bubson - TestRealm"] = { options = { fromOld = "old" }, place = { x = 1 } },
        ["Purrdee - Bubson"] = { options = { fromOld = "stray", fromStray = "stray" }, place = { x = 2, y = 2 } },
        ["Stabby Bubson - TestRealm"] = { options = { other = true } },
    } }
    local ns = start({ surname = "Bubson", build70170 = true, noRealm = true, db = db })
    equal(ns.characterKey, "Purrdee Bubson - TestRealm")
    equal(ns.cdb, db.chars["Purrdee Bubson - TestRealm"])
    equal(ns.cdb.options.fromOld, "old", "the long-standing profile wins")
    equal(ns.cdb.options.fromStray, "stray", "what was set in the days without a realm fills its gaps")
    equal(ns.cdb.place.x, 1); equal(ns.cdb.place.y, 2)
    equal(db.chars["Purrdee - Bubson"], nil, "the stray is gone")
    equal(db.chars["Stabby Bubson - TestRealm"].options.other, true, "another character's profile is left alone")
    local logged
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "profile" then
            logged = entry.d
        end
    end
    check(logged and logged.realm == false and logged.adopted[1] == "Purrdee - Bubson", "the report says there was no realm, and what was folded")

    -- a character begun in those days has only the stray: it becomes the profile, under first and last name
    db = { chars = { ["Purrdee - Bubson"] = { options = { fromStray = "stray" } } } }
    ns = start({ surname = "Bubson", build70170 = true, noRealm = true, db = db })
    equal(ns.characterKey, "Purrdee Bubson")
    equal(ns.cdb.options.fromStray, "stray"); equal(db.chars["Purrdee - Bubson"], nil)
    -- no realm again the next day: the same profile, nothing new beside it
    ns = start({ surname = "Bubson", build70170 = true, noRealm = true, db = db })
    equal(ns.characterKey, "Purrdee Bubson")
    equal(ns.cdb.options.fromStray, "stray")
    -- the realm is named again: the profile goes under the full key, and is still the only one
    ns = start({ surname = "Bubson", build70170 = true, db = db })
    equal(ns.characterKey, "Purrdee Bubson - TestRealm")
    equal(ns.cdb.options.fromStray, "stray"); equal(db.chars["Purrdee Bubson"], nil)
    local count = 0
    for _ in pairs(db.chars) do
        count = count + 1
    end
    equal(count, 1, "one name, one profile")
end)

scenario("profiles under older spellings are adopted once: this profile keeps its values, the others fill its gaps and go", function()
    local db = { chars = {
        ["Purrdee Bubson - TestRealm"] = { options = { fromOld = "old" }, place = { x = 1 } },
        ["Purrdee - Bubson"] = { options = { fromOld = "new", fromNew = "new" }, place = { x = 2, y = 2 } },
        ["Purrdee Bubson - Test Realm"] = { options = { fromOld = "spaced", fromNew = "spaced", fromSpaced = "spaced" }, place = { w = 4 } },
        ["Unknown - TestRealm"] = { options = { fromOld = "cold", fromNew = "cold", fromCold = "cold" }, place = { y = 3, z = 3 }, extra = { deep = true } },
    } }
    local ns = start({ surname = "Bubson", build70170 = true, db = db })
    equal(ns.characterKey, "Purrdee Bubson - TestRealm")
    local cdb = ns.cdb
    equal(cdb, db.chars["Purrdee Bubson - TestRealm"])
    equal(cdb.options.fromOld, "old", "the long-standing profile wins")
    equal(cdb.options.fromNew, "new", "the build-70170 profile fills gaps before the others")
    equal(cdb.options.fromSpaced, "spaced"); equal(cdb.options.fromCold, "cold")
    equal(cdb.place.x, 1); equal(cdb.place.y, 2); equal(cdb.place.w, 4); equal(cdb.place.z, 3, "filled down into nested tables")
    equal(cdb.extra.deep, true)
    equal(db.chars["Purrdee - Bubson"], nil, "the older spellings are gone")
    equal(db.chars["Purrdee Bubson - Test Realm"], nil); equal(db.chars["Unknown - TestRealm"], nil)
    local logged
    for _, entry in ipairs(ns.sessionLog) do
        if entry.k == "profile" then
            logged = entry.d
        end
    end
    check(logged and logged.key == "Purrdee Bubson - TestRealm", "the adoption is in the session log")
    equal(logged.adopted[1], "Purrdee - Bubson"); equal(logged.adopted[2], "Purrdee Bubson - Test Realm"); equal(logged.adopted[3], "Unknown - TestRealm")

    -- a character first seen on build 70170 keeps that profile, under the full key
    local alt = start({ playerName = "Stabby", surname = "Bubson", build70170 = true,
        db = { chars = { ["Stabby - Bubson"] = { options = { fromNew = "new" } } } } })
    equal(alt.characterKey, "Stabby Bubson - TestRealm")
    equal(alt.cdb.options.fromNew, "new"); equal(AKForeverTargeterDB.chars["Stabby - Bubson"], nil)

    -- an alt logging in afterwards finds nothing to adopt and leaves the first character's profile alone
    local other = start({ playerName = "Stabby", surname = "Bubson", build70170 = true, db = db })
    equal(other.characterKey, "Stabby Bubson - TestRealm")
    equal(next(other.cdb.options), nil, "an empty profile of its own")
    equal(db.chars["Purrdee Bubson - TestRealm"].options.fromOld, "old")
end)

Mock.realPrint(string.format("\n%d passed, %d failed", passed, #failures))
os.exit(#failures == 0 and 0 or 1)

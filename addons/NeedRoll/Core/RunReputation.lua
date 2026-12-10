-- Run reputation: the reputation a dungeon or raid run gained or lost the player, a part of the run
-- tracker (Core/Runs.lua). Mike asked for it with the run's value (2026-12-04): the run tracker shows
-- it at its bottom, one line per faction, and its tooltip the whole list (UI/RunTracker.lua); This run
-- and All runs show it on a line under the run's value, as many factions as fit, its tooltip the whole
-- list (RunPage.ShowReputationLine in UI/RunPage.lua).
--
-- Saved on each run as run.rep = { [factionID] = net change in reputation points } (the data shape
-- is in Core/Runs.lua's header). Faction names are the game's, read when shown, never saved.
--   Standings are read from the game (C_Reputation.GetFactionDataByID's currentStanding, through
--   ns.Plain in case the game keeps them secret), never from its chat line about a change
--   (CHAT_MSG_COMBAT_FACTION_CHANGE), whose words differ from client to client. NeedRoll keeps each
--   known faction's standing at the last look (the baseline). Reputation changes come in bursts (a
--   kill can move several factions, a turn-in more), so CHECK_DELAY after the burst's first
--   UPDATE_FACTION every known faction is read again: inside a run, with Run reputation on, each
--   difference from the baseline goes on the run; then the baseline takes the new standings. Outside
--   a run they only refresh the baseline. A loading screen takes a fresh one.
--   Known factions: every faction in the character's reputation list (UI/Reputation.lua's
--   ns.UI.MetFactions; the factions under collapsed headers too when entering a run, as its header
--   scan opens them), every faction NeedRoll's own data lists (the Factions tab's, which the game
--   reads as Neutral 0 until they're met, so a first gain there counts), and every faction already
--   on one of the character's saved runs. A faction met for the first time mid-run gets its baseline
--   when it is first seen in the list: the gain that put it there is missed, and so is any while a
--   collapsed header hides it.
--   Right after logging in the game may not have sent every standing yet, so the first burst after
--   a login only takes the baseline: a gain in it isn't counted.
-- Settings: Run reputation (NeedRollDB.runReputation, on unless false) records and shows it.
-- Nothing here is a protected call (the header scan's Expand/CollapseFactionHeader included), so it
-- all works in combat.
local _, ns = ...

local Runs = ns.Runs
local Plain = ns.Plain

local RunReputation = {}
ns.RunReputation = RunReputation

local CHECK_DELAY = 0.2 -- seconds after a burst's first UPDATE_FACTION before the standings are read

-- Whether Settings' Run reputation is on (NeedRollDB.runReputation, on unless the player turned it
-- off). Off, nothing new is recorded and the reputation lines hide. Recording needs Run tracking
-- too: with it off no run is going on (Runs:RunHere is nil).
function RunReputation.IsOn()  -- called as RunReputation:IsOn()
    return ns.db ~= nil and ns.db.runReputation ~= false
end

-- The baseline ------------------------------------------------------------------------
local baseline = {}             -- { [factionID] = standing at the last look }
local isBaselineSettled = true  -- false from a login until the first burst after it

-- The player's standing with `factionID` (reputation points), or nil when the game has no data
-- for it or keeps it secret.
local function ReadStanding(factionID)
    local faction = C_Reputation.GetFactionDataByID(factionID)
    return faction and tonumber(Plain(faction.currentStanding)) or nil
end

-- Adds each faction ID of `set` ({ [factionID] = true }) to `known`.
local function AddIDs(known, set)
    for factionID in pairs(set) do known[factionID] = true end
end

-- The factions whose standing is followed (see the header): the reputation list's, the factions
-- under collapsed headers too with `openHeaders`, NeedRoll's own data's, the saved runs' and the
-- baseline's.
local function KnownFactions(openHeaders)
    local known = {}
    AddIDs(known, ns.UI.MetFactions(openHeaders))
    AddIDs(known, baseline)
    for _, faction in ipairs(ns.Data.byCategory.FACTION or {}) do
        if faction.factionID then known[faction.factionID] = true end
    end
    for _, run in ipairs(Runs:List()) do
        if run.rep then AddIDs(known, run.rep) end
    end
    return known
end

-- Reads every known faction again into the baseline, forgetting what it held.
local function TakeBaseline(openHeaders)
    wipe(baseline)
    for factionID in pairs(KnownFactions(openHeaders)) do baseline[factionID] = ReadStanding(factionID) end
end

-- Recording ---------------------------------------------------------------------------
local function IsRecording()
    return isBaselineSettled and RunReputation:IsOn() and Runs:RunHere() ~= nil
end

-- Adds `change` points with `factionID` to `run`'s reputation, dropping a faction that nets to 0.
local function AddChange(run, factionID, change)
    run.rep = run.rep or {}
    local total = (run.rep[factionID] or 0) + change
    run.rep[factionID] = total ~= 0 and total or nil
    if next(run.rep) == nil then run.rep = nil end
end

-- Reads every known faction: inside a run (IsRecording) each change since the baseline goes on the
-- run; either way the baseline takes the new standings. A faction new to the baseline only gets one.
local function CheckStandings()
    local run = IsRecording() and Runs:RunHere() or nil
    local hasChanged = false
    for factionID in pairs(KnownFactions(false)) do
        local standing, before = ReadStanding(factionID), baseline[factionID]
        if run and standing and before and standing ~= before then
            AddChange(run, factionID, standing - before)
            hasChanged = true
        end
        baseline[factionID] = standing or before
    end
    isBaselineSettled = true
    if hasChanged then Runs:NoteChange() end
end

local isCheckQueued = false
ns:On("UPDATE_FACTION", function()
    if isCheckQueued or not ns.db then return end
    isCheckQueued = true
    C_Timer.After(CHECK_DELAY, function()
        isCheckQueued = false
        CheckStandings()
    end)
end)

-- Leaving through a loading screen while a burst's check is still waiting: what it would find is
-- read now, while the run is still the one the player is in.
ns:On("PLAYER_LEAVING_WORLD", function()
    if isCheckQueued and ns.db then CheckStandings() end
end)

-- A loading screen (Core/Runs.lua's own handler, registered first, has started or continued the
-- run by then): a fresh baseline, with the factions under collapsed headers when entering a run.
ns:On("PLAYER_ENTERING_WORLD", function(isInitialLogin)
    if not ns.db then return end
    if isInitialLogin then isBaselineSettled = false end
    TakeBaseline(RunReputation:IsOn() and Runs:RunHere() ~= nil)
end)

-- Splits and joins (Core/Runs.lua) --------------------------------------------------------
-- What `run`'s reputation holds now, so a later split can tell what came after: a copy of run.rep.
-- Core/Runs.lua keeps one with each stay's marks (its stayStart).
function RunReputation.Mark(_, run)  -- called as RunReputation:Mark(run)
    local mark = {}
    for factionID, change in pairs(run.rep or {}) do mark[factionID] = change end
    return mark
end

-- Moves what `from` gained or lost since `mark` (RunReputation.Mark; nil: everything) to the new
-- run `to`, as Core/Runs.lua moves a stay's kills and drops when the stay turned out to be another run.
function RunReputation.MoveSince(_, from, to, mark)  -- called as RunReputation:MoveSince(from, to, mark)
    if not from.rep then return end
    mark = mark or {}
    for factionID, change in pairs(RunReputation:Mark(from)) do
        local since = change - (mark[factionID] or 0)
        if since ~= 0 then
            AddChange(to, factionID, since)
            AddChange(from, factionID, -since)
        end
    end
end

-- Adds `from`'s reputation to `into`'s, as Core/Runs.lua joins two runs a raid lockout showed are one.
function RunReputation.Merge(_, into, from)  -- called as RunReputation:Merge(into, from)
    for factionID, change in pairs(from.rep or {}) do AddChange(into, factionID, change) end
end

Runs:AddPart(RunReputation)

-- Showing it -------------------------------------------------------------------------------
-- The game's name for `factionID` in the client's language; its ID when the game has none to give.
local function FactionName(factionID)
    local faction = C_Reputation.GetFactionDataByID(factionID)
    return faction and Plain(faction.name) or tostring(factionID)
end

-- `run`'s reputation changes, biggest gain first (losses last), each { factionID, change, name }.
-- Nil while Run reputation is off or the run changed none.
function RunReputation.Changes(_, run)  -- called as RunReputation:Changes(run)
    if not (run.rep and RunReputation:IsOn()) then return nil end
    local changes = {}
    for factionID, change in pairs(run.rep) do
        table.insert(changes, { factionID = factionID, change = change, name = FactionName(factionID) })
    end
    table.sort(changes, function(a, b)
        if a.change ~= b.change then return a.change > b.change end
        return a.name < b.name
    end)
    return changes[1] and changes or nil
end

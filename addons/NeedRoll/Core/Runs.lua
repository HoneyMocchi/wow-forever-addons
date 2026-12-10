-- Run tracker: one record for each run through a dungeon or raid, with the bosses killed, the
-- items that dropped and what everyone in the group rolled on them. Players asked for it, and it
-- ships from v2.2.0 (Mike, 2026-12-02). A dungeon's or raid's page shows its run (UI/RunPage.lua:
-- "This run" and its roll grid), its All runs pill the history of every run (UI/RunHistory.lua),
-- and a line beside the minimap or a dock on the Objectives pane and a card at each kill show its
-- progress (UI/RunTracker.lua). In local checkouts /nr runs also prints what is recorded, with
-- the GUID probe's counts for the stay inside (the debug block at the end of this file); the
-- CurseForge packager leaves that out, and in a release /nr runs acts as plain /nr.
--
-- Saved per character in NeedRollDB.runs[ns.CharacterKey()]: a list, newest run last, at most
-- RUNS_KEPT, the older ones thinned (ThinRun: thinned = true, each drop's choices = how many
-- picked each, with only the winner's roll left in rolls). It keeps the names of everyone in the
-- group as this client saw them. They stay in the player's own SavedVariables: nothing here is
-- ever sent to other players (Core/Drops.lua shares drops on its own), and the scraper's ingest
-- never reads this table. A run:
--   mapID, name, type ("party" or "raid"), difficulty, difficultyName: GetInstanceInfo's (the
--       name and difficulty name in the client's language, for show only);
--   instance: NeedRoll's ID for the place ("STOCKADE"), nil when NeedRoll doesn't list it; at a
--       place found by name, from its first boss seen when the name didn't match (PlaceByBosses).
--       Where one map holds several wings NeedRoll lists (Scarlet Monastery's four, Blackrock
--       Spire's Lower and Upper, Dire Maul's three, Stratholme's Live and Undead: RunPlaces), the
--       wing the group is in now: the first listed at the start, then the wing of the latest boss
--       kill or wing sign, or until there is one the wing of the latest telltale creature killed
--       (see "Wings that share one map");
--   wingSign = { instance = NeedRoll's instance ID of a wing, at = time() it was first noticed }:
--       a sign other than a boss kill that tells the wing as surely as one (WING_SIGN_AURAS: The
--       Baron's Ultimatum on the player, Stratholme's Undead side; WING_SIGN_CREATURES: Pusillin
--       seen, Dire Maul East); nil until one was noticed. Kept so a /reload settles the wing the
--       same way. Older saved runs may still have wingSightings (telltale creatures seen, counted
--       by wing), which nothing reads now and ThinRun drops;
--   serverID, zoneUID: the copy of the dungeon, read from a creature's GUID (nil until one was
--       readable); identityFrom: which GUID source showed them first; lockoutID: a raid's
--       lockout ID (GetSavedInstanceInfo), once the player is saved to it; lockoutEndsAt: time()
--       when that lockout ends, from the seconds left the game gives with it (rule 6);
--   why: why NeedRoll took it for a new run (WHY_NEW_TEXT); startedAt, lastSeenAt: time() of
--       its start and of the last time the player was seen inside;
--   closed: "reset" once the game, or the group leader's addons (Core/RunResets.lua), said the
--       place was reset, "manual" after New run; a closed run takes no one back. cleared: true
--       once every boss NeedRoll lists there (rare spawns aside) has died, in each wing the run
--       has to clear (WingsToClear);
--   visits = { { entered, left, leftAs = "walked" | "ghost" (released after dying) | "logout"
--       | "split" (a new run took over inside) | "off" (Run tracking turned off inside), back =
--       why coming back continued this run ("window", "lockout"), confirmedBy = the GUID source
--       that showed the same copy } };
--   roster = { [name] = class token, or false when the class couldn't be read }: everyone
--       seen in the group during the run, by their whole name as loot lines write it (UnitNameOf);
--   kills = { { at, encounter = ENCOUNTER_END's encounter ID, name = its encounter name (for
--       show), npcs = { boss NPC IDs }, boss = NeedRoll's encounter ID ("TARGORR_THE_DREAD"),
--       instance = NeedRoll's instance ID of the wing of the run's map the boss belongs to (nil
--       when NeedRoll can't tell: the run's instance stands in, KillWing), from = "encounter" |
--       "corpse" (a boss's corpse in the loot window, no ENCOUNTER_END) | "deaths" (every NPC of
--       a boss fought as several, its encounter's killAll, seen dead: no ENCOUNTER_END, no corpse
--       looted) } }: one kill per boss. An ENCOUNTER_END whose boss NeedRoll can't tell and a
--       corpse or deaths kill within KILL_PAIR_WINDOW of it are one kill, the encounter's with the
--       other's boss and NPCs, and a saved run's pairs are joined at the first read in a session.
--       NeedRollDB.runEncounterBosses, account-wide, keeps each game encounter ID paired that way
--       or read with its boss: [encounter ID] = { instance, boss = NeedRoll's IDs };
--   deaths = { [NeedRoll's encounter ID] = { NPC IDs } }: the NPCs of a boss fought as several
--       (killAll) seen dead in this run while that boss isn't killed yet, so a /reload mid-fight
--       keeps them (NoteDeath); nil when there are none;
--   drops = { { at, item, link, quality, count, kill = its boss's index in kills (nil: Other
--       drops), corpse = the spawn key of the corpse or chest it was looted from, lootMethod
--       (Enum.LootMethod), rollID (START_LOOT_ROLL's), historyID (the number in the loot lines'
--       [Loot] link), offered = true when the game offered the player a roll, rolls = { [name] =
--       { choice = "need" | "greed" | "disenchant" | "pass" | "notOffered", roll = the number
--       rolled, auto = true when the game passed for them } }, winner = name, how = "roll" |
--       "master" (handed out by the master looter) | "noRoll" (looted without a roll) |
--       "allPassed", received = who the "receives loot" line named } };
--   value = { coin = copper looted inside, items = { { item, link, count, sell = its sell price
--       in copper (each), quality, bop = true when it binds on pickup } } (one entry per link) }:
--       what the player looted, every quality, for the run's worth (Core/RunValue.lua, which
--       records it and works out the totals); nil until something is looted with Run value on;
--   rep = { [factionID] = net change in reputation points during the run }: the reputation it
--       gained or lost the player (Core/RunReputation.lua, which records it; the faction names are
--       the game's, read when shown); nil until a standing changed with Run reputation on.
--
-- One run or two: WoW: Forever has no combat log, so the copy of a dungeon is read from the
-- GUIDs of its creatures ("Creature-0-<server>-<map>-<zoneUID>-..."). Up to game build 70959 the
-- zoneUID was a small number other runs of the same dungeon got again later, so it could only
-- tell runs apart, never prove two visits are one run. Since build 71037 (2026-11-21) each
-- creature's GUID has a server and zoneUID of its own, so they name no copy at all. A copy counts
-- as read only once two different creatures agree on it (CopyAgreed), which they no longer do:
-- the GUIDs then decide nothing, and rules 2 to 6 tell the runs apart. In this order:
--   1. Two creatures that agree on another server or zoneUID than the run's start a new run.
--   2. The game's reset line for the place (CHAT_MSG_SYSTEM, read with its own strings; a failed
--      reset counts too), or New run (Runs:StartNew), closes the run: the next visit starts a new one.
--      WoW: Forever writes that line for the group leader alone, so the other members hear the reset
--      from the leader's addons (Core/RunResets.lua): Nova Instance Tracker's message, far more
--      common than NeedRoll, or NeedRoll's own. Neither is needed: rule 5's boss dying again tells
--      a reset no one heard of.
--   3. A run lasts until AWAY_WINDOW (2 hours) after the player left it (Mike, 2026-11-27): until
--      then its page shows it and coming back continues it; after that it is only in the history
--      (All runs), and coming back starts a new run. Coming back to a run whose bosses are all
--      dead starts a new run too, though its page shows it for those 2 hours like any other.
--   4. Otherwise coming back to the same map and difficulty continues the run: a corpse run or a
--      repair trip. Each exit and return is kept in visits.
--   5. Until the copy is read after coming back, kills and loot go on the continued run; if the
--      GUIDs then show another copy, what was recorded since the return moves to a new run. So it
--      does when a boss the run has a kill of from an earlier visit dies again (its ENCOUNTER_END):
--      each boss dies once in a copy, so it was reset (IsBossDyingAgain).
--   6. In a raid, the lockout ID (GetSavedInstanceInfo, after RequestRaidInfo) wins over all of
--      the above: the same lockout is the same run, another lockout another run. A raid run saved
--      to a lockout lasts until the lockout ends, however long the player stays away and cleared
--      or not; one not saved yet (no boss dead) lasts as rule 3 says.
-- IsLive alone decides whether a run lasts (rules 2, 3 and 6): Runs:Current, the pages
-- (UI/RunPage.lua's RunOf) and coming back (WhyNewRun) all ask it.
local _, ns = ...

local L = ns.L

local Runs = {}
ns.Runs = Runs

-- Whether runs are recorded now: Settings' Run tracking is on (NeedRollDB.runTracking, on unless
-- the player turned it off). Off, nothing new is recorded: entering a dungeon or raid starts or
-- continues no run, and kills, drops and rolls go unnoticed. The game's reset line still closes
-- the runs it names (rule 2), so a run reset while tracking was off is never continued later.
function Runs.IsOn()  -- called as Runs:IsOn()
    return ns.db ~= nil and ns.db.runTracking ~= false
end

-- Unit names and GUIDs, chat lines and instance facts can be secret in some instances (see ns.Plain).
local Plain = ns.Plain

local RUNS_KEPT = 100              -- runs saved per character; the oldest goes first
local FULL_RUNS_KEPT = 20          -- the newest of them saved with everyone's rolls (ThinRun)
local AWAY_WINDOW = 2 * 60 * 60    -- seconds outside a run (a raid's: not saved yet) after which it is over
-- The same in hours, for the run page (UI/RunPage.lua) and /nr runs. Their texts say "%d hours", so
-- AWAY_WINDOW stays a whole number of hours, 2 or more.
Runs.AWAY_HOURS = AWAY_WINDOW / (60 * 60)
local BOSS_LOOT_WINDOW = 3 * 60    -- seconds after a kill that an item on its loot list is taken for its drop
local DROP_MATCH_WINDOW = 10 * 60  -- seconds a roll or loot line can still be about a drop recorded earlier
local PROBE_SAMPLES = 25           -- GUIDs the frequent sources count per run before they stop

-- GUID types made in the dungeon's own copy. Up to game build 70959 their server and zoneUID
-- named that copy; since build 71037 each creature's are its own (CopyAgreed then never agrees).
-- Players and their pets come from elsewhere.
local COPY_TYPES = { Creature = true, Vehicle = true, GameObject = true }

-- The type, server, map and zoneUID a creature, object or spell cast GUID carries. Creature,
-- Vehicle and GameObject GUIDs ("Creature-0-<server>-<map>-<zoneUID>-<ID>-<spawnUID>") and cast
-- GUIDs ("Cast-<kind>-<server>-<map>-<zoneUID>-<spell>-<castUID>") give their type, then the
-- server, map and zoneUID as numbers; nil for anything else. Since build 71037 they no longer
-- tell copies apart (COPY_TYPES); this file keeps them only to watch for that changing. Pass the
-- GUID through Plain first.
local function GUIDCopy(guid)
    if type(guid) ~= "string" then return nil end
    local unitType, serverID, mapID, zoneUID = guid:match("^(%a+)%-%d+%-(%d+)%-(%d+)%-(%d+)%-%d+%-")
    if not unitType then return nil end
    return unitType, tonumber(serverID), tonumber(mapID), tonumber(zoneUID)
end

-- While the player is inside a dungeon or raid: the run, the place (CurrentPlace's facts), and
-- what this stay inside has learned. stayStart: where this stay's records begin in the run's
-- lists ({ visit, kill, drop }, the index of the first of each, and marks: what each run part held
-- then, MarkParts; nil for nothing), so a split can take them along.
-- isConfirmed: creature GUIDs showed the run's copy since entering. isPending: the stay
-- continues an earlier visit's run and no GUID has confirmed the copy yet (rule 5).
-- lastCopy: the last creature GUID read and the copy it named, for CopyAgreed; copyMisses: how
-- often two creatures named different copies during this stay. fight: the encounter in progress,
-- with the NPC IDs of its boss units. isWingOpen: telltale creatures killed can still move the run
-- to another wing (NoteTelltaleKill); killedTelltales: the GUIDs of the telltale creatures seen
-- dead during this stay, so each counts once. watchesSignCreatures: a creature seen here can
-- still tell the wing (WING_SIGN_CREATURES); signAuraWings: the wings an aura on the player can
-- still tell (WING_SIGN_AURAS), nil when none can. deathWatch: the NPCs of bosses fought as
-- several whose deaths are read (WatchedDeaths). probe = { [source] = { readable, secret, ... } }:
-- how often each GUID source could be read during this stay (boss units, loot window corpses,
-- target, mouseover, nameplates, PARTY_KILL's target, other units' and the player's own spell
-- cast GUIDs), for /nr runs, so Mike can confirm what WoW: Forever hides, and so a frequent
-- source stops being read (IsSampled); copyPairs = { agree, differ }: how often two creatures
-- read one after the other named the same copy (CopyAgreed); historyID = { rollID, other }:
-- whether the loot lines' number was the roll's ID. Kept in memory only, never saved. Empty
-- outside.
local here = {}

-- The pages that show runs (UI/RunPage.lua) redraw when what is recorded changes. A burst of
-- changes (a loot window's slots, every roll line of one item) is told to them once, CHANGE_DELAY
-- after the first of it, so an open page redraws a few times a minute at most, never each frame.
local CHANGE_DELAY = 0.25 -- seconds
local changeListeners = {}
local isChangeQueued = false

-- The run tracker's kill card (UI/RunTracker.lua) shows as a boss dies: `listener(run, kill)`
-- runs at once for each kill added to a run, never for one folded into the same boss's kill.
local killListeners = {}

-- The run's value (Core/RunValue.lua) counts what the player looted: `listener(run, itemID, link,
-- count)` runs for each of the player's own "You receive loot" lines in a run (OnLootLine).
local ownLootListeners = {}

-- What other files record on a run (Runs:AddPart): Core/RunValue.lua's run.value and
-- Core/RunReputation.lua's run.rep. Each part has Mark(run), MoveSince(from, to, mark) and
-- Merge(into, from), so a split takes their records along and a join adds them up, as this file
-- does with its own kills and drops.
local runParts = {}

local function TellListeners()
    isChangeQueued = false
    for _, listener in ipairs(changeListeners) do listener() end
end

local function Changed()
    if isChangeQueued then return end
    isChangeQueued = true
    C_Timer.After(CHANGE_DELAY, TellListeners)
end

-- The dungeon or raid the player is in, from GetInstanceInfo, or nil anywhere else.
local function CurrentPlace()
    local name, instanceType, difficulty, difficultyName, _, _, _, mapID = GetInstanceInfo()
    instanceType, mapID = Plain(instanceType), Plain(mapID)
    if (instanceType ~= "party" and instanceType ~= "raid") or not mapID then return nil end
    return { name = Plain(name), type = instanceType, difficulty = Plain(difficulty) or 0,
        difficultyName = Plain(difficultyName), mapID = mapID }
end

-- A unit's whole name as loot lines write it, or nil when it can't be read. WoW: Forever's
-- UnitName gives a character's first name and, in its second value (a realm's place elsewhere),
-- the rest of it: "Flow", "State" for the "Flow State" of the loot lines (Mike's runs, 2026-11-22).
local function UnitNameOf(unit)
    local name, rest = UnitName(unit)
    name, rest = Plain(name), Plain(rest)
    if not name or name == "" or name == UNKNOWNOBJECT then return nil end
    if rest and rest ~= "" then name = name .. " " .. rest end
    return name
end

-- Boss NPCs NeedRoll lists ------------------------------------------------------
-- byNpc: NPC ID -> { instance = NeedRoll's instance ID, encounter = its encounter ID }; every
-- NPC of a boss fought as several (killAll) is in it, so any one of them names the boss.
-- inSeveralPlaces: NPC ID -> true for a boss NeedRoll lists in more than one place (byNpc keeps
-- the first). placeOfNpc: NPC ID -> NeedRoll's instance ID, for each boss that can tell a run's
-- place (PlaceOfBoss): one listed in one place alone, a place with no map ID. byName: a boss's
-- name -> its NPC ID, for an encounter whose boss units couldn't be read. Built at the
-- first ask. The names are the ones NeedRoll shows, which Core/Names.lua writes in the client's
-- language a moment after login, as the game's encounter names are; a saved run read at login can
-- build the index before that, so Core/Names.lua forgets it when new names land
-- (Runs.ForgetBossIndex) and the next ask builds it with them.
local bossIndex

-- The dungeons a run can be in where NeedRoll lists `instance`: for an instance shown as one
-- (Data/Data.lua's MergeWings: Stratholme) each of its parts, Live and Undead, else itself. Runs
-- and kills go by these IDs, so a Stratholme run counts one side's bosses.
local function RunPlaces(instance)
    if not instance.wingIDs then return { instance } end
    local parts = {}
    for i, wingID in ipairs(instance.wingIDs) do parts[i] = ns.Data:Wing(wingID) end
    return parts
end

-- Whether `instanceID` is the ID of an instance shown as one ("STRATHOLME"), not a run place's.
local function IsJoinedID(instanceID)
    local instance = ns.Data:Wing(instanceID)
    return instance ~= nil and instance.wingIDs ~= nil
end

local function AddBoss(instanceID, encounterID, npcID, name)
    if not npcID then return end
    local listed = bossIndex.byNpc[npcID]
    if listed then
        if listed.instance ~= instanceID then bossIndex.inSeveralPlaces[npcID] = true end
        return
    end
    bossIndex.byNpc[npcID] = { instance = instanceID, encounter = encounterID }
    if name then bossIndex.byName[name] = npcID end
end

local function BossIndex()
    if bossIndex then return bossIndex end
    bossIndex = { byNpc = {}, byName = {}, inSeveralPlaces = {}, placeOfNpc = {} }
    -- Data/Bosses.lua: instance = { encounter = { { name, display, level, rank, NPC ID }, ... } }
    for instanceID, encounters in pairs(ns.Data.bosses) do
        if not IsJoinedID(instanceID) then
            for encounterID, bosses in pairs(encounters) do
                for _, boss in ipairs(bosses) do AddBoss(instanceID, encounterID, boss[5], boss[1]) end
            end
        end
    end
    for _, category in ipairs({ "DUNGEON", "RAID" }) do
        for _, listed in ipairs(ns.Data:List(category)) do
            for _, instance in ipairs(RunPlaces(listed)) do
                for _, encounter in ipairs(instance.encounters) do
                    AddBoss(instance.id, encounter.id, encounter.npc, encounter.name)
                    for _, npcID in ipairs(encounter.killAll or {}) do AddBoss(instance.id, encounter.id, npcID) end
                end
            end
        end
    end
    for npcID, boss in pairs(bossIndex.byNpc) do
        local isPlaceless = not ns.Data.instanceMapIDs[boss.instance]
        if isPlaceless and not bossIndex.inSeveralPlaces[npcID] then bossIndex.placeOfNpc[npcID] = boss.instance end
    end
    return bossIndex
end

-- A place (CurrentPlace's facts, or a run's own name and mapID) as ns.Data:IsPlayerInside reads it.
local function WhereaboutsOf(place)
    return { name = (place.name or ""):lower(), mapID = place.mapID }
end

-- NeedRoll's ID for the dungeon or raid at `place` (by map ID, or by name for the places new in
-- WoW: Forever): the first NeedRoll lists there, so the first wing of a map that holds several
-- (SettleWing); nil when NeedRoll doesn't list it.
local function ListedInstanceID(place)
    local where = WhereaboutsOf(place)
    for _, category in ipairs({ "DUNGEON", "RAID" }) do
        for _, instance in ipairs(ns.Data:List(category)) do
            if ns.Data:IsPlayerInside(instance, where) then return RunPlaces(instance)[1].id end
        end
    end
end

local function EncounterOf(instanceID, encounterID)
    local instance = instanceID and ns.Data:Wing(instanceID)
    if not (instance and encounterID) then return nil end
    for _, encounter in ipairs(instance.encounters) do
        if encounter.id == encounterID then return encounter end
    end
end

-- The wing of the run's map that `kill`'s boss belongs to (kill.instance), so a kill shows as
-- its own wing's boss whichever wing the run is on now; the run's own instance for a boss
-- NeedRoll can't tell.
local function KillWing(run, kill)
    return kill.instance or run.instance
end

-- Whether the item is on NeedRoll's loot list for the boss of `kill`.
local function IsOnBossLoot(run, kill, itemID)
    local encounter = EncounterOf(KillWing(run, kill), kill.boss)
    for _, entry in ipairs(encounter and encounter.loot or {}) do
        if entry.itemID == itemID then return true end
    end
    return false
end

-- The encounters of NeedRoll's instance that must die for the place to count as cleared
-- (ns.Data:CountsForClear: every boss but the rare spawns and the optional ones), added to
-- `required` (a new table when nil) as [encounter ID] = true.
-- Empty when NeedRoll doesn't list the place.
local function RequiredBosses(instanceID, required)
    required = required or {}
    local instance = instanceID and ns.Data:Wing(instanceID)
    if not instance then return required end
    for _, encounter in ipairs(instance.encounters) do
        if ns.Data:CountsForClear(instance, encounter) then
            required[encounter.id] = true
        end
    end
    return required
end

-- The wings `run` has to clear to count as cleared. At a place shown as one (Stratholme) every
-- part of it: a group doing both sides walks out of Live and back in at the service entrance, and
-- that goes on with the same run. Elsewhere the wing the run is on and each wing it has a kill in.
local function WingsToClear(run)
    local place = run.instance and ns.Data:Get(run.instance)
    if place and place.wingIDs then return place.wingIDs end
    local wings = { run.instance }
    for _, kill in ipairs(run.kills) do
        local wing = KillWing(run, kill)
        if wing and not tContains(wings, wing) then table.insert(wings, wing) end
    end
    return wings
end

local function UpdateCleared(run)
    local required = {}
    for _, wingID in ipairs(WingsToClear(run)) do RequiredBosses(wingID, required) end
    if not next(required) then return end
    for _, kill in ipairs(run.kills) do
        if kill.boss then required[kill.boss] = nil end
    end
    run.cleared = next(required) == nil or nil
end

-- NeedRoll's encounter ID for `kill` and the ID of the instance NeedRoll lists it in: by a boss
-- unit's NPC ID, else by the game's encounter ID once a kill has paired it with a boss
-- (LearnEncounter), else by the encounter's name. Nil when NeedRoll doesn't list the boss.
-- Boss units come first: where they are readable they name the boss for sure, and a kill that
-- reads them puts right an encounter ID paired with the wrong boss.
local function NeedRollBoss(kill)
    local index = BossIndex()
    for _, npcID in ipairs(kill.npcs) do
        local boss = index.byNpc[npcID]
        if boss then return boss.encounter, boss.instance end
    end
    local learned = kill.encounter and ns.db.runEncounterBosses[kill.encounter]
    if learned and EncounterOf(learned.instance, learned.boss) then return learned.boss, learned.instance end
    local npcID = kill.name and index.byName[kill.name]
    if not npcID then return nil end
    return index.byNpc[npcID].encounter, index.byNpc[npcID].instance
end

-- Places told by their bosses ----------------------------------------------------
-- A run knows its place by the map ID (ListedInstanceID). A place NeedRoll has no map ID for
-- (Data/Maps.lua) is found by its name, the game's against NeedRoll's in the client's language,
-- and a translation can differ from the game's name. Then the place's bosses tell it, by NPC ID,
-- the same in every language: the first one seen or killed there (any GUID source, a kill's
-- boss units or corpse) gives the run its place, and the next run at that map takes it from this
-- one (PlaceOfEarlierRun).

-- NeedRoll's instance ID of the place the boss `npcID` belongs to, when that is one place, and one
-- with no map ID; else nil. A run at a place with a map ID would have been found by it, so seeing
-- that place's boss means another version of it, which NeedRoll doesn't list. The fallback for a
-- listed place without a map ID: today only Hyjal Summit, once its bosses' NPC IDs are known
-- (Data/Raids/HyjalSummit.lua has none yet), so until then it places nothing.
local function PlaceOfBoss(npcID)
    return npcID and BossIndex().placeOfNpc[npcID]
end

-- Whether any boss can tell a run's place (PlaceOfBoss): while none can, the creatures seen in a
-- place NeedRoll doesn't list aren't read for it at all.
local function CanPlaceByBosses()
    return next(BossIndex().placeOfNpc) ~= nil
end

-- Gives `run`, still without a place, the place of the first of `npcIDs` that tells one
-- (PlaceOfBoss). Whether it did.
local function PlaceByBosses(run, npcIDs)
    if run.instance then return false end
    for _, npcID in ipairs(npcIDs) do
        local instanceID = PlaceOfBoss(npcID)
        if instanceID then
            run.instance = instanceID
            return true
        end
    end
    return false
end

-- One boss's kill, told twice ---------------------------------------------------
-- On WoW: Forever ENCOUNTER_END's boss units are often unreadable, and the game's encounter name
-- often isn't NeedRoll's boss name ("Ras Frostwhisperer" for Ras Frostwhisper), so its kill
-- can't be told apart from another boss's. Looting the corpse then names the boss (its NPC ID),
-- and the two halves become one kill: the encounter's, with the corpse's boss and NPCs. The
-- pairing teaches NeedRoll the game's encounter ID for that boss, so the next kill of it maps at
-- once, in every client language. A boss fought as several NPCs, all of them seen dead
-- ("deaths" kills), pairs the same way as its corpse.
local KILL_PAIR_WINDOW = 3 * 60 -- seconds between a boss's ENCOUNTER_END and its corpse's loot window

-- The kinds of kill that know their boss from its NPCs alone, heard without an ENCOUNTER_END.
local KILLS_WITHOUT_ENCOUNTER = { corpse = true, deaths = true }

local function AddNpcs(kill, npcIDs)
    for _, npcID in ipairs(npcIDs) do
        if not tContains(kill.npcs, npcID) then table.insert(kill.npcs, npcID) end
    end
end

-- Keeps the game's encounter ID of `kill` and the boss it names, account-wide
-- (NeedRollDB.runEncounterBosses[encounter ID] = { instance, boss }), for NeedRollBoss.
local function LearnEncounter(kill)
    if not kill.encounter then return end
    local boss, instanceID = NeedRollBoss(kill)
    if boss then ns.db.runEncounterBosses[kill.encounter] = { instance = instanceID, boss = boss } end
end

-- Whether `unnamed`, an ENCOUNTER_END kill whose boss NeedRoll couldn't tell, and `named`, a
-- boss's kill from its corpse or its NPCs' deaths alone, died close enough together to be one kill.
local function IsPair(unnamed, named)
    return unnamed.from == "encounter" and unnamed.boss == nil and KILLS_WITHOUT_ENCOUNTER[named.from]
        and named.boss ~= nil and named.encounter == nil and math.abs(unnamed.at - named.at) <= KILL_PAIR_WINDOW
end

-- The kill among kills[1..last] that `kill` is the other half of, in either order (the corpse is
-- looted after the kill, but its loot window can open before ENCOUNTER_END is heard): the one
-- nearest in time, the likelier as groups loot a boss soon after it dies. With other bosses
-- dying close by, which encounter was which boss can be a guess: two unnamed kills shortly
-- before two corpses can pair the wrong way round (each boss still shows once, killed). isSure:
-- no kill but the other half died within KILL_PAIR_WINDOW of `kill`, so the pairing may teach
-- the encounter ID (FoldKill).
local function OtherHalfOf(kills, last, kill)
    local nearest, nearbyKills = nil, 0
    for i = 1, last do
        local other = kills[i]
        local distance = math.abs(other.at - kill.at)
        if distance <= KILL_PAIR_WINDOW then nearbyKills = nearbyKills + 1 end
        local isNearer = not nearest or distance <= math.abs(kills[nearest].at - kill.at)
        if (IsPair(other, kill) or IsPair(kill, other)) and isNearer then nearest = i end
    end
    return nearest, nearbyKills == 1
end

-- The index among kills[1..last] of the kill that `kill` is part of: the same encounter's or the
-- same boss's (each boss dies once in a copy), else its other half (OtherHalfOf). Nil when it is
-- a kill of its own. isSure: false when the other half was a guess.
local function KillToFoldInto(kills, last, kill)
    for i = 1, last do
        local earlier = kills[i]
        local isSameEncounter = kill.encounter ~= nil and earlier.encounter == kill.encounter
        if isSameEncounter or (kill.boss ~= nil and earlier.boss == kill.boss) then return i, true end
    end
    return OtherHalfOf(kills, last, kill)
end

-- `kept` takes what `kill`, another record of the same boss's kill, knows that it doesn't. A
-- sure pairing (KillToFoldInto's isSure) teaches the game's encounter ID for the boss.
local function FoldKill(kept, kill, isSure)
    AddNpcs(kept, kill.npcs)
    kept.encounter, kept.name = kept.encounter or kill.encounter, kept.name or kill.name
    kept.boss, kept.instance = kept.boss or kill.boss, kept.instance or kill.instance
    kept.at = math.min(kept.at, kill.at)
    if kill.from == "encounter" then kept.from = "encounter" end
    if isSure then LearnEncounter(kept) end
end

-- Wings that share one map ------------------------------------------------------
-- NeedRoll lists some places as two or more dungeons that are one map to the game, so
-- GetInstanceInfo's map ID can't tell which one the group is doing: Blackrock Spire (Lower and
-- Upper), Scarlet Monastery (Graveyard, Library, Armory, Cathedral), Dire Maul (East, West,
-- North) and Stratholme (Live and Undead sides; one page in NeedRoll, but two run places, see
-- RunPlaces). A run starts on the first wing NeedRoll lists there (ListedInstanceID), then
-- follows the group from wing to wing as one run (Mike, 2026-12-08): a full Stratholme run, or
-- Lower then Upper Blackrock Spire, stays one run. run.instance is the wing the group is in now,
-- which the run tracker draws; each kill keeps its own boss's wing (kill.instance), so it counts
-- on that wing's page, and the run shows on the page of every wing it has a kill in (Runs:IsIn).
-- What tells the wing (Mike, 2026-12-08: "Boss always trumps enemy killed"):
--   1. A strong sign: a kill of one of the wing's bosses (WingDecidedBy; a boss in
--      EITHER_WING_BOSSES never decides), or a wing sign (run.wingSign: an aura on the player in
--      WING_SIGN_AURAS, a creature in WING_SIGN_CREATURES seen). The latest of them wins
--      (StrongWing), so a group that doubles back and kills another wing's boss takes the run
--      there.
--   2. Until the run has a strong sign, a telltale creature killed: a creature only one wing has
--      (TELLTALE_CREATURES) puts the run on its wing as it dies, the latest one killed winning. One
--      only seen tells nothing, as it can have wandered in from another wing. A Scarlet Monastery
--      wing's boss waits at its end, so without them an Armory run showed Graveyard's bosses until
--      then (Mike, 2026-11-27). Whatever tells a creature died shows them: PARTY_KILL's target, a
--      dead target, mouseover or nameplate, a corpse in the loot window. Once the run has a strong
--      sign they no longer count.
-- A /reload keeps the wing: the kills and the wing sign are saved with the run and settle it again
-- (SettleWing), and the wing a telltale kill set is the run's saved instance.

-- Bosses that never decide a wing, by NeedRoll's instance and encounter ID: groups kill them on
-- either wing's run. The Unforgiven stands between Stratholme's Live and Undead sides, so Undead
-- runs often kill him too (Mike, 2026-11-24). Groups on either side can open the postboxes that
-- call Postmaster Malown (2026-12-08).
local EITHER_WING_BOSSES = {
    STRAT_LIVE = { THE_UNFORGIVEN = true, POSTMASTER_MALOWN = true },
}

-- Creatures only one wing of a shared map has, by NeedRoll's instance ID and the creatures' NPC
-- IDs, never their names (those are in the client's language): Mike's list (2026-12-08). The
-- English names are for the reader.
local TELLTALE_CREATURES = {
    UBRS = { 9096 },                           -- Rage Talon Dragonspawn
    SM_GRAVEYARD = { 4293 },                   -- Scarlet Scryer
    SM_LIBRARY = { 4299, 4291 },               -- Scarlet Chaplain, Scarlet Diviner
    SM_ARMORY = { 4286, 4290, 4297 },          -- Scarlet Soldier, Scarlet Guardsman, Scarlet Conjuror
    SM_CATHEDRAL = { 4300, 4301 },             -- Scarlet Wizard, Scarlet Centurion
    -- Shrieking Banshee, Rockwing Gargoyle, Rockwing Screecher, Wailing Banshee, Ghoul Ravener,
    -- Fleshflayer Ghoul
    STRAT_UNDEAD = { 10463, 10408, 10409, 10464, 10406, 10407 },
    STRAT_LIVE = { 10418, 10419 },             -- Crimson Guardsman, Crimson Conjuror
    DM_NORTH = { 11441, 11444 },               -- Gordok Brute, Gordok Mage-Lord
    DM_WEST = { 11459, 11483, 11480 },         -- Ironbark Protector, Mana Remnant, Arcane Aberration
    DM_EAST = { 11462, 11464, 13021, 13196 },  -- Warpwood Treant, Warpwood Tangler, Warpwood Crusher, Phase Lasher
}

-- NPC ID -> the wing TELLTALE_CREATURES lists the creature under.
local telltaleWings = {}
for wingID, npcIDs in pairs(TELLTALE_CREATURES) do
    for _, npcID in ipairs(npcIDs) do telltaleWings[npcID] = wingID end
end

-- Wing signs: auras on the player that tell the wing as surely as a boss kill, by NeedRoll's
-- instance ID and the auras' spell IDs (Mike, 2026-12-08).
local WING_SIGN_AURAS = {
    STRAT_UNDEAD = { 27861, 27863, 27864, 27865 },  -- The Baron's Ultimatum, Baron Rivendare's timer
}

-- Wing signs: creatures that tell the wing as surely as a boss kill once seen, by NPC ID ->
-- NeedRoll's instance ID (Mike, 2026-12-08).
local WING_SIGN_CREATURES = {
    [14354] = "DM_EAST",  -- Pusillin, who is only in Dire Maul East
}

-- Whether NeedRoll's instance `instanceID` is at `run`'s place: the run's own one or another
-- wing of its map.
local function IsWingOf(run, instanceID)
    local instance = instanceID and ns.Data:Get(instanceID)
    return instance ~= nil and ns.Data:IsPlayerInside(instance, WhereaboutsOf(run))
end

-- The wing of `run`'s map that `kill` puts the run on: the wing its boss belongs to, unless that
-- boss dies on either wing's run. Nil when the kill doesn't decide the wing.
local function WingDecidedBy(run, kill)
    if not kill.boss then return nil end
    local encounterID, bossInstance = NeedRollBoss(kill)
    if not IsWingOf(run, bossInstance) then return nil end
    local eitherWing = EITHER_WING_BOSSES[bossInstance]
    if eitherWing and eitherWing[encounterID] then return nil end
    return bossInstance
end

-- The wing of `run`'s latest strong sign: its latest kill that decides a wing, or its wing sign
-- when that came later. Nil while it has neither.
local function StrongWing(run)
    local wing, at = nil, nil
    for _, kill in ipairs(run.kills) do
        local killWing = WingDecidedBy(run, kill)
        if killWing and (at == nil or kill.at >= at) then wing, at = killWing, kill.at end
    end
    local sign = run.wingSign
    if sign and IsWingOf(run, sign.instance) and (at == nil or sign.at >= at) then wing = sign.instance end
    return wing
end

-- Puts `run` on `wing` (nil: where it is). Whether that moved it.
local function MoveToWing(run, wing)
    if not wing or wing == run.instance then return false end
    run.instance = wing
    UpdateCleared(run)
    return true
end

-- Puts `run` on the wing of its latest strong sign, when it has one. Whether that moved it.
local function SettleWing(run)
    return MoveToWing(run, StrongWing(run))
end

-- Keeps on `kill` the wing of `run`'s map its boss belongs to (kill.instance), once NeedRoll can
-- tell the boss.
local function NoteKillWing(run, kill)
    if kill.instance or not kill.boss then return end
    local _, bossInstance = NeedRollBoss(kill)
    if IsWingOf(run, bossInstance) then kill.instance = bossInstance end
end

-- Whether any wing with telltale creatures is at `run`'s place.
local function HasTelltales(run)
    for wingID in pairs(TELLTALE_CREATURES) do
        if IsWingOf(run, wingID) then return true end
    end
    return false
end

-- Whether a wing sign for `wing` can still tell `run` anything: the wing is at its place, and
-- the run's sign doesn't name it already. A sign noticed again keeps the time it was first
-- noticed, so a /reload under The Baron's Ultimatum doesn't undo a later Live boss's kill.
local function CanSignWing(run, wing)
    local sign = run.wingSign
    return IsWingOf(run, wing) and not (sign and sign.instance == wing)
end

-- Works out which wing signs can still tell the current run anything during this stay, so
-- nothing is read for the others.
local function WatchWingSigns()
    local run = here.run
    here.watchesSignCreatures = false
    for _, wing in pairs(WING_SIGN_CREATURES) do
        if CanSignWing(run, wing) then here.watchesSignCreatures = true end
    end
    local auraWings = {}
    for wing in pairs(WING_SIGN_AURAS) do
        if CanSignWing(run, wing) then table.insert(auraWings, wing) end
    end
    here.signAuraWings = auraWings[1] and auraWings or nil
end

-- A wing sign for `wing` noticed during this stay: kept on the run with the time (run.wingSign),
-- and the run moves there. Telltale creatures no longer count.
local function NoteWingSign(wing)
    local run = here.run
    if not CanSignWing(run, wing) then return end
    run.wingSign = { instance = wing, at = time() }
    here.isWingOpen = false
    WatchWingSigns()
    SettleWing(run)
    Changed()
end

-- Whether the player has one of the auras `spellIDs`. An answer the game keeps secret (as it may
-- in combat) counts as no: PLAYER_REGEN_ENABLED asks again.
local function HasAnyAura(spellIDs)
    for _, spellID in ipairs(spellIDs) do
        if Plain(C_UnitAuras.GetPlayerAuraBySpellID(spellID)) then return true end
    end
    return false
end

-- Looks for the wing sign auras on the player, for the wings they can still tell.
local function CheckWingAuras()
    local wings = here.signAuraWings
    for _, wing in ipairs(wings or {}) do
        if HasAnyAura(WING_SIGN_AURAS[wing]) then NoteWingSign(wing) end
    end
end

-- The player's auras changed, or a fight ended (an aura read as secret in it is read again).
-- Elsewhere than at a place with a wing sign aura nothing is read.
ns:On("UNIT_AURA", function(unit)
    if unit == "player" and here.signAuraWings then CheckWingAuras() end
end)
ns:On("PLAYER_REGEN_ENABLED", function()
    if here.signAuraWings then CheckWingAuras() end
end)

-- Starts watching what can tell the current run's wing, from no creature counted yet: as the
-- player enters (after a /reload too; the GUIDs counted aren't saved) and as a new run starts.
-- Telltale creatures are read only at a place that has them, until the run has a strong sign;
-- the wing sign auras are read once now, then as they change.
local function WatchWing()
    local run = here.run
    here.isWingOpen = HasTelltales(run) and not StrongWing(run)
    here.killedTelltales = {}
    WatchWingSigns()
    CheckWingAuras()
end

-- A creature seen dead (its GUID) while telltale creatures can still move the run: a telltale
-- creature not counted before puts the run on its wing at once. The first one after the run got
-- a strong sign closes the wing for the rest of the stay.
local function NoteTelltaleKill(guid)
    if not here.isWingOpen then return end
    guid = Plain(guid)
    local unitType, npcID = ns.ParseGUID(guid)
    local wing = unitType == "Creature" and telltaleWings[npcID]
    if not wing or here.killedTelltales[guid] then return end
    here.killedTelltales[guid] = true
    local run = here.run
    if StrongWing(run) then
        here.isWingOpen = false
        return
    end
    if IsWingOf(run, wing) and MoveToWing(run, wing) then Changed() end
end

-- A creature GUID from any source while a wing sign creature can still tell the wing: seeing
-- one notes its sign.
local function NoteSignCreature(guid)
    if not here.watchesSignCreatures then return end
    local unitType, npcID = ns.ParseGUID(Plain(guid))
    local wing = unitType == "Creature" and WING_SIGN_CREATURES[npcID]
    if wing then NoteWingSign(wing) end
end

-- A creature GUID seen inside, from any source: it can tell a run without a place where it is
-- (PlaceByBosses), and the wing of a shared map (NoteSignCreature).
local function NoteCreature(guid)
    local run = here.run
    if run and not run.instance and CanPlaceByBosses() then
        local unitType, npcID = ns.ParseGUID(Plain(guid))
        local isCreature = unitType == "Creature" or unitType == "Vehicle"
        if isCreature and PlaceByBosses(run, { npcID }) then
            UpdateCleared(run)
            Changed()
        end
    end
    NoteSignCreature(guid)
end

-- NoteCreature for the creature `unit` is, read only while it can tell something.
local function NoteCreatureUnit(unit)
    local run = here.run
    local canTellPlace = run and not run.instance and CanPlaceByBosses()
    if here.watchesSignCreatures or canTellPlace then NoteCreature(UnitGUID(unit)) end
end

-- Takes kill `removed` off `run`, folded into the earlier kill `kept`: its drops go to `kept`,
-- and the drops of the kills after it follow them down the list.
local function RemoveFoldedKill(run, removed, kept)
    table.remove(run.kills, removed)
    for _, drop in ipairs(run.drops) do
        if drop.kill == removed then
            drop.kill = kept
        elseif drop.kill and drop.kill > removed then
            drop.kill = drop.kill - 1
        end
    end
end

-- Folds the kills of a saved run that are one boss's (KillToFoldInto) into the first of them,
-- as AddKill does as they happen.
local function FoldSavedKills(run)
    local index = 2
    while index <= #run.kills do
        local kill = run.kills[index]
        local kept, isSure = KillToFoldInto(run.kills, index - 1, kill)
        if kept then
            FoldKill(run.kills[kept], kill, isSure)
            RemoveFoldedKill(run, index, kept)
        else
            index = index + 1
        end
    end
end

-- The saved list RepairSavedRuns last went through: each saved run is put right once, the first
-- time the list is read in a session; the list table stays the same until the next /reload. A
-- run's halves of one boss's kill become one kill (FoldSavedKills), each kill keeps its boss's
-- wing (kills saved before they did get it here), a run on a map of several wings takes the wing
-- of its latest strong sign (SettleWing), and whether it is cleared is worked out again.
local repairedList

local function RepairSavedRuns(list)
    if list == repairedList then return end
    repairedList = list
    for _, run in ipairs(list) do
        FoldSavedKills(run)
        for _, kill in ipairs(run.kills) do NoteKillWing(run, kill) end
        SettleWing(run)
        UpdateCleared(run)
    end
end

-- This character's runs, oldest first.
local function RunList()
    local key = ns.CharacterKey()
    ns.db.runs[key] = ns.db.runs[key] or {}
    RepairSavedRuns(ns.db.runs[key])
    return ns.db.runs[key]
end

-- /nr runs demo (UI/RunDemo.lua, local checkouts only): made-up runs the pages show in place of
-- the saved ones until /nr runs demo off or a /reload. Kept in memory only; recording still goes
-- to RunList. Only Runs:ShowDemo sets it, which a release leaves out, so there it stays nil.
local demoRuns

-- The runs the pages show, oldest first: the demo's while it is on, else the saved ones.
local function ShownRuns()
    return demoRuns or RunList()
end

-- The group ---------------------------------------------------------------------
local function NoteMember(run, unit)
    if not Plain(UnitExists(unit)) then return end
    local name = UnitNameOf(unit)
    if not name then return end
    local class = Plain((select(2, UnitClass(unit)))) or run.roster[name] or false
    if run.roster[name] == class then return end
    run.roster[name] = class
    Changed()
end

-- Everyone in the player's group goes into the run's roster; those who leave stay in it.
local function NoteRoster()
    local run = here.run
    if not run then return end
    local prefix, count = "party", 4
    if IsInRaid() then prefix, count = "raid", 40 end
    NoteMember(run, "player")
    for i = 1, count do NoteMember(run, prefix .. i) end
end

ns:On("GROUP_ROSTER_UPDATE", NoteRoster)

-- Starting, continuing and splitting runs -----------------------------------------
-- What each run part (runParts) holds in `run` now, in runParts' order, so a split takes the rest.
local function MarkParts(run)
    local marks = {}
    for i, part in ipairs(runParts) do marks[i] = part:Mark(run) end
    return marks
end

-- Where the next visit, kill and drop of `run` will go in its lists: a stay's records begin there.
local function NextMarks(run)
    return { visit = #run.visits + 1, kill = #run.kills + 1, drop = #run.drops + 1, marks = MarkParts(run) }
end

-- Removes the entries of `list` from index `first` on and returns them in order.
local function CutTail(list, first)
    local tail = {}
    for i = first, #list do table.insert(tail, list[i]) end
    for i = #list, first, -1 do list[i] = nil end
    return tail
end

-- The wing sign `from` noticed during the visits that moved to `to` goes along with them.
local function MoveWingSign(from, to)
    local sign, firstMoved = from.wingSign, to.visits[1]
    if not (sign and firstMoved) or sign.at < firstMoved.entered then return end
    to.wingSign, from.wingSign = sign, nil
end

-- Moves what `from` recorded from the marks `start` on (visits, kills, drops, the run parts') to
-- the new run `to`: a return that turned out to be another copy of the dungeon takes its records along.
local function MoveTail(from, to, start)
    to.kills, to.drops, to.visits =
        CutTail(from.kills, start.kill), CutTail(from.drops, start.drop), CutTail(from.visits, start.visit)
    for i, part in ipairs(runParts) do part:MoveSince(from, to, start.marks and start.marks[i]) end
    for _, drop in ipairs(to.drops) do
        drop.kill = drop.kill and drop.kill >= start.kill and drop.kill - start.kill + 1 or nil
    end
    for _, drop in ipairs(from.drops) do
        if drop.kill and drop.kill >= start.kill then drop.kill = nil end
    end
    if to.visits[1] then to.visits[1].back, to.visits[1].confirmedBy = nil, nil end
    MoveWingSign(from, to)
    SettleWing(from)
    SettleWing(to)
    UpdateCleared(from)
    UpdateCleared(to)
end

-- Ends the run's visit still open (if any): how the player left, or "logout" at the last time
-- NeedRoll saw them inside when they logged out or the game closed there.
local function EndVisit(run, leftAs, at)
    local visit = run.visits[#run.visits]
    if visit and not visit.left then visit.left, visit.leftAs = at or run.lastSeenAt, leftAs end
end

-- The place an earlier run at map `mapID` was told by its bosses (PlaceByBosses), for a place
-- ListedInstanceID can't find; nil when none was.
local function PlaceOfEarlierRun(mapID)
    local list = RunList()
    for i = #list, 1, -1 do
        if list[i].mapID == mapID and list[i].instance then return list[i].instance end
    end
end

-- Starts a new run at the player's place and makes it the current one. With `start` (the
-- current stay's marks), what the current run recorded during this stay moves to the new one.
local function StartRun(why, start)
    local now = time()
    local previous = here.run
    local run = { mapID = here.place.mapID, name = here.place.name, type = here.place.type,
        difficulty = here.place.difficulty, difficultyName = here.place.difficultyName,
        instance = ListedInstanceID(here.place) or PlaceOfEarlierRun(here.place.mapID), why = why, lastSeenAt = now,
        visits = {}, roster = {}, kills = {}, drops = {} }
    if previous then
        if start then MoveTail(previous, run, start) end
        EndVisit(previous, "split", now)
    end
    if #run.visits == 0 then run.visits = { { entered = now } } end
    run.startedAt = run.visits[1].entered
    local list = RunList()
    table.insert(list, run)
    while #list > RUNS_KEPT do table.remove(list, 1) end
    -- Whatever the new run holds was recorded during this stay.
    here.run, here.stayStart = run, { visit = 1, kill = 1, drop = 1 }
    here.isConfirmed, here.isPending = false, false
    WatchWing()
    NoteRoster()
    Changed()
    return run
end

-- Adds everything `from` recorded to the earlier run `into` and takes `from` off the list: a
-- raid lockout showed they are one run.
local function MergeRun(into, from)
    local killOffset = #into.kills
    for _, kill in ipairs(from.kills) do table.insert(into.kills, kill) end
    for _, drop in ipairs(from.drops) do
        drop.kill = drop.kill and drop.kill + killOffset
        table.insert(into.drops, drop)
    end
    for _, visit in ipairs(from.visits) do table.insert(into.visits, visit) end
    for name, class in pairs(from.roster) do into.roster[name] = into.roster[name] or class end
    for _, part in ipairs(runParts) do part:Merge(into, from) end
    into.lastSeenAt = math.max(into.lastSeenAt, from.lastSeenAt)
    UpdateCleared(into)
    local list = RunList()
    for i = #list, 1, -1 do
        if list[i] == from then table.remove(list, i) end
    end
    Changed()
end

-- How long the player has been outside `run`: since its last visit ended, or since NeedRoll
-- last saw them inside (a logout inside leaves the visit open).
local function SecondsOutside(run, now)
    local visit = run.visits[#run.visits]
    return now - (visit and visit.left or run.lastSeenAt)
end

-- Whether `run` still lasts at `now` (rules 2, 3 and 6): the run its place's page shows, and the
-- one coming back continues. A closed run never does; the run the player is in always does; a
-- raid run saved to a lockout until that lockout ends; any other until AWAY_WINDOW after the
-- player left it.
local function IsLive(run, now)
    if run.closed then return false end
    if run == here.run then return true end
    if run.lockoutEndsAt then return now < run.lockoutEndsAt end
    return SecondsOutside(run, now) <= AWAY_WINDOW
end

-- Why coming back to `run`'s place starts a new run (rules 2, 3 and 6), or nil when it continues.
local function WhyNewRun(run, now)
    if not run then return "first" end
    if run.closed then return run.closed end
    if not IsLive(run, now) then return run.lockoutEndsAt and "lockoutEnded" or "away" end
    -- A group comes back to a cleared dungeon only to run it again, after a reset this client
    -- may not have heard (another player reset it). A raid's lockout says for sure (rule 6).
    if run.cleared and not run.lockoutEndsAt then return "cleared" end
end

-- The latest run at this place and difficulty: the one coming back might continue.
local function LatestRunAt(place)
    local list = RunList()
    for i = #list, 1, -1 do
        local run = list[i]
        if run.mapID == place.mapID and run.difficulty == place.difficulty then return run end
    end
end

-- Older runs ---------------------------------------------------------------------
-- A raid run keeps every player's roll on every drop, so a raider's runs could grow the
-- SavedVariables file by megabytes, which the game reads at every login and /reload. Only the
-- newest FULL_RUNS_KEPT runs, and any older one that still lasts (IsLive), keep everything. An
-- older one keeps what the run history (UI/RunHistory.lua) shows for it: each drop's item, boss,
-- winner and how it was won, the winner's roll and how many picked each choice, but not anyone
-- else's roll or what matched the loot lines to the drop; nor the deaths that only matter inside
-- (nor the wing sightings older runs saved). The wing sign stays: it settles the run's wing.

-- What matched a drop's loot window and loot lines to it, done with once the run is over.
local DROP_BOOKKEEPING = { "corpse", "lootMethod", "rollID", "historyID", "received", "offered" }

-- How many picked each choice in a drop's `rolls`:
-- { need = n, greed = n, disenchant = n, pass = n }.
local function CountChoices(rolls)
    local counts = { need = 0, greed = 0, disenchant = 0, pass = 0 }
    for _, entry in pairs(rolls) do
        if counts[entry.choice] then counts[entry.choice] = counts[entry.choice] + 1 end
    end
    return counts
end

local function ThinDrop(drop)
    if drop.choices then return end  -- thinned already: its rolls are only the winner's
    for _, field in ipairs(DROP_BOOKKEEPING) do drop[field] = nil end
    if next(drop.rolls) == nil then return end
    drop.choices = CountChoices(drop.rolls)
    local winning = drop.winner and drop.rolls[drop.winner]
    drop.rolls = {}
    if winning then drop.rolls[drop.winner] = winning end
end

local function ThinRun(run)
    run.deaths, run.wingSightings = nil, nil
    for _, drop in ipairs(run.drops) do ThinDrop(drop) end
    run.thinned = true
end

-- Thins every run of `list` (oldest first) but the newest FULL_RUNS_KEPT and those that still last.
local function ThinOlderRuns(list)
    local now = time()
    for i = 1, #list - FULL_RUNS_KEPT do
        local run = list[i]
        if not run.thinned and not IsLive(run, now) then ThinRun(run) end
    end
end

-- Raid lockouts (rule 6) --------------------------------------------------------
-- The player's lockout ID for the raid at `place` and the seconds until it ends (the third
-- value), from the saved instances the game last sent (RequestRaidInfo asks again), or nil.
-- The fourteenth value, the map ID, is matched when the game gives it, else the raid's name.
-- Each raid has one difficulty on WoW: Forever, and GetSavedInstanceInfo may number
-- difficulties another way than GetInstanceInfo, so it isn't compared.
local function LockoutOf(place)
    for i = 1, GetNumSavedInstances() do
        local name, lockoutID, secondsLeft, _, isLocked, _, _, _, _, _, _, _, _, mapID = GetSavedInstanceInfo(i)
        name, mapID = Plain(name), Plain(mapID)
        local isThisRaid = mapID == place.mapID or (place.name ~= nil and name == place.name)
        if Plain(isLocked) and isThisRaid then return Plain(lockoutID), tonumber(Plain(secondsLeft)) end
    end
end

-- Keeps the lockout on `run`: its ID, and when it ends while the game says how long it has left.
local function KeepLockout(run, lockoutID, secondsLeft)
    run.lockoutID = lockoutID
    if secondsLeft then run.lockoutEndsAt = time() + secondsLeft end
end

local function EarlierRunWithLockout(lockoutID)
    local list = RunList()
    for i = #list, 1, -1 do
        local run = list[i]
        -- A thinned run is over for good (ThinRun), whatever its lockout says.
        local isOpen = run ~= here.run and not run.closed and not run.thinned
        if isOpen and run.mapID == here.place.mapID and run.lockoutID == lockoutID then return run end
    end
end

-- Checks the current raid run against the player's lockout: kept on the run the first time (its
-- end read again each time), joined to an earlier run with the same lockout, or split off when
-- the lockout is another.
local function CheckLockout()
    local run = here.run
    if not run or run.type ~= "raid" then return end
    local lockoutID, secondsLeft = LockoutOf(here.place)
    if not lockoutID then return end
    if lockoutID == run.lockoutID then
        KeepLockout(run, lockoutID, secondsLeft)
        return
    end
    if run.lockoutID then
        KeepLockout(StartRun("lockout", here.stayStart), lockoutID, secondsLeft)
        return
    end
    local earlier = EarlierRunWithLockout(lockoutID)
    if not earlier then
        KeepLockout(run, lockoutID, secondsLeft)
        Changed()
        return
    end
    KeepLockout(earlier, lockoutID, secondsLeft)
    local stayStart = NextMarks(earlier)
    MergeRun(earlier, run)
    earlier.visits[stayStart.visit].back = "lockout"
    here.run, here.stayStart = earlier, stayStart
end

ns:On("UPDATE_INSTANCE_INFO", CheckLockout)

-- Entering and leaving ----------------------------------------------------------
local function Enter(place, isReload)
    local now = time()
    here.place, here.probe = place, {}
    local run = LatestRunAt(place)
    local visit = run and run.visits[#run.visits]
    if isReload and visit and not visit.left then
        -- A /reload inside: the same visit goes on, and the copy can't have changed. What was
        -- recorded before the reload stays put in any split.
        here.run, here.isConfirmed = run, run.zoneUID ~= nil
        here.stayStart = { visit = #run.visits, kill = #run.kills + 1, drop = #run.drops + 1,
            marks = MarkParts(run) }
    else
        local why = WhyNewRun(run, now)
        if run then EndVisit(run, "logout") end
        if why then
            StartRun(why)
        else
            here.run, here.stayStart, here.isConfirmed, here.isPending = run, NextMarks(run), false, true
            table.insert(run.visits, { entered = now, back = run.lockoutEndsAt and "lockout" or "window" })
        end
    end
    here.run.lastSeenAt = now
    -- StartRun did these three already for a new run. Again they change nothing (the telltales
    -- start from none counted once more, the same roster is noted, one redraw stays queued), so
    -- the reload and continue branches share them rather than each keeping a copy.
    WatchWing()
    NoteRoster()
    ThinOlderRuns(RunList())
    Changed()
    if place.type ~= "raid" then return end
    CheckLockout()
    RequestRaidInfo()
end

-- The stay inside ends: the player left (a player who released after dying arrives outside as a
-- ghost), or `leftAs` says how else it ended ("off": Run tracking was turned off inside).
local function Leave(leftAs)
    local run = here.run
    run.lastSeenAt = time()
    EndVisit(run, leftAs or (Plain(UnitIsGhost("player")) and "ghost" or "walked"), run.lastSeenAt)
    wipe(here)
    Changed()
end

-- A loading screen: into a dungeon or raid, out of one, or a /reload. A loading screen that
-- stays in the same place changes nothing, and with Run tracking off no run starts.
ns:On("PLAYER_ENTERING_WORLD", function(_, isReloadingUi)
    if not ns.db then return end
    local place = CurrentPlace()
    local isSamePlace = here.run and place and place.mapID == here.place.mapID
        and place.difficulty == here.place.difficulty
    if isSamePlace then return end
    if here.run then Leave() end
    if place and Runs:IsOn() then Enter(place, isReloadingUi) end
end)

-- Logging out or reloading inside: when NeedRoll last saw the player there.
ns:On("PLAYER_LEAVING_WORLD", function()
    if here.run then here.run.lastSeenAt = time() end
end)

-- The run's copy, from GUIDs (rules 1, 4 and 5) ----------------------------------
-- The probe of this stay (here.probe); a loot line just after leaving finds none and starts one
-- that the next stay replaces.
local function Probe()
    here.probe = here.probe or {}
    return here.probe
end

local function ProbeCounts(source)
    local probe = Probe()
    probe[source] = probe[source] or { readable = 0, secret = 0 }
    return probe[source]
end

-- Whether a frequent GUID source has nothing left to tell during this stay: the probe has its
-- samples, and the copy is confirmed or the creatures disagreed on it PROBE_SAMPLES times.
-- Nameplates, target and mouseover then cost nothing, in combat or out.
local function IsSampled(source)
    local counts = Probe()[source]
    local isCopySettled = here.isConfirmed or (here.copyMisses or 0) >= PROBE_SAMPLES
    return isCopySettled and counts ~= nil and counts.readable + counts.secret >= PROBE_SAMPLES
end

-- Whether the creature `guid`, of the copy `serverID`/`zoneUID`, agrees with the last other
-- creature read during this stay; counted in the probe's copyPairs. The same creature
-- read again (a target that is also under the mouse) tells nothing. One loading screen can't
-- change the copy, so creatures that disagree show GUIDs that name none (build 71037 on).
local function CopyAgreed(guid, serverID, zoneUID)
    local last = here.lastCopy
    if last and last.guid == guid then return false end
    here.lastCopy = { guid = guid, serverID = serverID, zoneUID = zoneUID }
    if not last then return false end
    local agrees = last.serverID == serverID and last.zoneUID == zoneUID
    local probe = Probe()
    local copyPairs = probe.copyPairs or { agree = 0, differ = 0 }
    probe.copyPairs = copyPairs
    if agrees then
        copyPairs.agree = copyPairs.agree + 1
    else
        copyPairs.differ = copyPairs.differ + 1
        here.copyMisses = (here.copyMisses or 0) + 1
    end
    return agrees
end

-- Two creatures or objects agreed on this place's copy `serverID`/`zoneUID`, the second read from
-- `source`. The first copy read names the run's; another copy starts a new run that takes along
-- what was recorded since coming back; a raid's lockout outranks the GUIDs.
local function CheckCopy(serverID, zoneUID, source)
    local run = here.run
    local isSameCopy = run.serverID == serverID and run.zoneUID == zoneUID
    if here.isConfirmed and isSameCopy then return end
    if run.zoneUID == nil then
        run.serverID, run.zoneUID, run.identityFrom = serverID, zoneUID, source
    elseif isSameCopy then
        if here.isPending then run.visits[#run.visits].confirmedBy = source end
    elseif run.lockoutID then
        run.serverID, run.zoneUID = serverID, zoneUID
    else
        local newRun = StartRun("zone", here.isPending and here.stayStart or nil)
        newRun.serverID, newRun.zoneUID, newRun.identityFrom = serverID, zoneUID, source
    end
    here.isConfirmed, here.isPending = true, false
    Changed()
end

-- A GUID from one of the sources: counted for the probe, and checked against the run's copy
-- when it is a creature's or object's here that agrees with the one before. Players and pets
-- aren't counted.
local function NoteGUID(source, guid)
    if not here.run then return end
    if issecretvalue(guid) then
        local counts = ProbeCounts(source)
        counts.secret = counts.secret + 1
        return
    end
    local unitType, serverID, mapID, zoneUID = GUIDCopy(guid)
    if not COPY_TYPES[unitType] then return end
    local counts = ProbeCounts(source)
    counts.readable = counts.readable + 1
    if mapID ~= here.place.mapID then
        -- Kept to see whether the GUID's map is ever another than GetInstanceInfo's.
        counts.otherMap = (counts.otherMap or 0) + 1
        return
    end
    if CopyAgreed(guid, serverID, zoneUID) then CheckCopy(serverID, zoneUID, source) end
end

local function NoteUnit(source, unit)
    if not here.run then return end
    NoteCreatureUnit(unit)
    if IsSampled(source) then return end
    NoteGUID(source, UnitGUID(unit))
end

ns:On("PLAYER_TARGET_CHANGED", function() NoteUnit("target", "target") end)
ns:On("UPDATE_MOUSEOVER_UNIT", function() NoteUnit("mouseover", "mouseover") end)
ns:On("NAME_PLATE_UNIT_ADDED", function(unit) NoteUnit("nameplate", unit) end)
ns:On("PARTY_KILL", function(_, targetGUID)
    NoteGUID("partyKill", targetGUID)
    NoteCreature(targetGUID)
end)

-- A spell cast GUID ("Cast-<kind>-<server>-<map>-<zoneUID>-<spell>-<castUID>"): only counted for
-- the probe, with whether its server and zoneUID agree with the run's copy and the last one
-- read (sample). Whether WoW: Forever writes the copy into cast GUIDs the same way isn't known
-- yet, so they don't decide runs. Casts come many a second in a fight: each source stops after
-- PROBE_SAMPLES. The creature casting can tell the place or the wing (NoteCreatureUnit).
local function NoteCast(unit, castGUID)
    local run = here.run
    if not run then return end
    NoteCreatureUnit(unit)
    local counts = ProbeCounts(unit == "player" and "ownCast" or "cast")
    if counts.readable + counts.secret >= PROBE_SAMPLES then return end
    if issecretvalue(castGUID) then
        counts.secret = counts.secret + 1
        return
    end
    local unitType, serverID, mapID, zoneUID = GUIDCopy(castGUID)
    if unitType ~= "Cast" then return end
    counts.readable = counts.readable + 1
    counts.sample = ("%d-%d-%d"):format(serverID, mapID, zoneUID)
    if not run.zoneUID then return end
    local agrees = serverID == run.serverID and zoneUID == run.zoneUID
    local field = agrees and "agrees" or "differs"
    counts[field] = (counts[field] or 0) + 1
end

ns:On("UNIT_SPELLCAST_START", NoteCast)
ns:On("UNIT_SPELLCAST_SUCCEEDED", NoteCast)

-- The game's reset line (rule 2) ------------------------------------------------
-- The lines the game writes when the group leader resets the group's instances. On WoW: Forever
-- a reset that fails because a player is still inside, or one is zoning in, still resets the
-- instance for everyone outside (Mike, 2026-11-29).
local RESET_FORMATS = { INSTANCE_RESET_SUCCESS, INSTANCE_RESET_FAILED, INSTANCE_RESET_FAILED_ZONING }

-- `listener(instanceName, mapID)` runs for each reset line heard (Runs:OnResetLine).
local resetLineListeners = {}

-- A place was reset: its open runs (but the one the player is in) close. The place is map `mapID`
-- when it is known, else the place named `instanceName` (in the client's language).
local function CloseResetRuns(instanceName, mapID)
    for _, run in ipairs(RunList()) do
        local isThere = run.name == instanceName
        if mapID then isThere = run.mapID == mapID end
        if isThere and run ~= here.run and not run.closed then run.closed = "reset" end
    end
    Changed()
end

-- The map ID of the latest run named `instanceName`, or nil when no run has that name.
local function MapIDNamed(instanceName)
    local list = RunList()
    for i = #list, 1, -1 do
        if list[i].name == instanceName then return list[i].mapID end
    end
end

ns:On("CHAT_MSG_SYSTEM", function(text)
    text = Plain(text)
    if not ns.db or type(text) ~= "string" then return end
    for _, format in ipairs(RESET_FORMATS) do
        local values = ns.ReadGameText(text, format)
        if values then
            local instanceName = values[1]
            CloseResetRuns(instanceName)
            for _, listener in ipairs(resetLineListeners) do listener(instanceName, MapIDNamed(instanceName)) end
            return
        end
    end
end)

-- Boss kills --------------------------------------------------------------------
-- Once `boss` (NeedRoll's encounter ID) has a kill in `run`, the deaths noted for it are done
-- with, and the NPCs to watch (WatchedDeaths) are read again.
local function ForgetDeaths(run, boss)
    here.deathWatch = nil
    if not (boss and run.deaths) then return end
    run.deaths[boss] = nil
    if not next(run.deaths) then run.deaths = nil end
end

-- `kill` folded into the kill at `index` of the run the player is in (KillToFoldInto); returns
-- that index. A boss the kill named for the first time can tell the place, the kill's wing, the
-- run's wing and the clear.
local function FoldIntoKill(run, index, kill, isSure)
    local kept = run.kills[index]
    FoldKill(kept, kill, isSure)
    PlaceByBosses(run, kept.npcs)
    NoteKillWing(run, kept)
    ForgetDeaths(run, kept.boss)
    SettleWing(run)
    UpdateCleared(run)
    Changed()
    return index
end

-- A boss dying again (rule 5) ---------------------------------------------------
-- Only the group leader sees the game's reset line on WoW: Forever, and creature GUIDs no longer
-- name a copy (build 71037), so a member who walks back in after a reset continues the old run
-- (rule 4). Its boss kills would then fold into the old run's kills of the same bosses. But each
-- boss dies once in a copy: a boss the run has a kill of dying again proves a new copy, and what
-- was recorded since the player came back moves to a new run, as when the GUIDs show another copy.
-- Proof needs all of these:
--   - the new kill is an ENCOUNTER_END, which the game sends once, as the boss dies. A corpse can
--     be looted, and a boss's NPCs seen dead, long after the boss died, so those fold as before;
--   - NeedRoll can tell both are the same boss: its encounter ID for them (NeedRollBoss), or an NPC
--     ID they share. The game's encounter ID alone, for a boss NeedRoll can't tell, never splits;
--   - the earlier kill is from before the player's latest entry. The copy can't change while the
--     player stays inside (a reset needs everyone out), and a /reload keeps the stay going, so
--     two kills of one stay are one boss's kill told twice;
--   - the run isn't a raid run saved to a lockout: the lockout decides those (rule 6), and a boss
--     dies once in a lockout. A raid run not saved yet can split, and its lockout is then read.

-- Whether `kill` and `other` are kills of one boss, by NeedRoll's encounter ID or a shared NPC ID.
local function IsSameBoss(kill, other)
    if kill.boss ~= nil and other.boss == kill.boss then return true end
    for _, npcID in ipairs(kill.npcs) do
        if tContains(other.npcs, npcID) then return true end
    end
    return false
end

-- Whether `kill`, heard now, is its boss dying again after `earlier`, the same boss's kill already
-- in `run`: proof of a new copy (see above).
local function IsBossDyingAgain(run, earlier, kill)
    if run.lockoutID or kill.from ~= "encounter" or not IsSameBoss(kill, earlier) then return false end
    local stayVisit = run.visits[here.stayStart.visit]
    return stayVisit ~= nil and earlier.at < stayVisit.entered
end

-- Adds a kill to the current run, or folds it into the same boss's kill already there (each
-- boss dies once in a copy); returns its index in run.kills. A boss dying again after the
-- player came back starts a new run first (IsBossDyingAgain).
local function AddKill(kill)
    local run = here.run
    kill.at = time()
    kill.boss = NeedRollBoss(kill)
    PlaceByBosses(run, kill.npcs)
    local foldIndex, isSure = KillToFoldInto(run.kills, #run.kills, kill)
    if foldIndex and IsBossDyingAgain(run, run.kills[foldIndex], kill) then
        run = StartRun("killedAgain", here.stayStart)
        foldIndex, isSure = KillToFoldInto(run.kills, #run.kills, kill)
    end
    if foldIndex then return FoldIntoKill(run, foldIndex, kill, isSure) end
    LearnEncounter(kill)
    NoteKillWing(run, kill)
    table.insert(run.kills, kill)
    run.lastSeenAt = kill.at
    ForgetDeaths(run, kill.boss)
    -- Before UpdateCleared and the kill listeners: a boss of a shared map's wing moves the run
    -- there, which decides which wing's bosses the run tracker draws.
    SettleWing(run)
    UpdateCleared(run)
    Changed()
    for _, listener in ipairs(killListeners) do listener(run, kill) end
    return #run.kills
end

-- The fight's boss units, read when it starts and as each boss joins.
local function NoteBossUnits()
    if not here.fight then return end
    for i = 1, 5 do
        local guid = UnitGUID("boss" .. i)
        NoteGUID("boss", guid)
        local unitType, npcID = ns.ParseGUID(Plain(guid))
        if unitType == "Creature" or unitType == "Vehicle" then here.fight.npcs[npcID] = true end
    end
end

ns:On("ENCOUNTER_START", function()
    if not here.run then return end
    here.fight = { npcs = {} }
    NoteBossUnits()
end)
ns:On("INSTANCE_ENCOUNTER_ENGAGE_UNIT", NoteBossUnits)

ns:On("ENCOUNTER_END", function(encounterID, encounterName, _, _, success)
    if not here.run then return end
    NoteBossUnits()
    local fightNpcs = here.fight and here.fight.npcs or {}
    here.fight = nil
    if Plain(success) ~= 1 then return end
    local npcIDs = {}
    for npcID in pairs(fightNpcs) do table.insert(npcIDs, npcID) end
    table.sort(npcIDs)
    AddKill({ encounter = Plain(encounterID), name = Plain(encounterName), npcs = npcIDs, from = "encounter" })
    -- A raid saves the player at the first kill: ask for the lockout.
    if here.place.type == "raid" then RequestRaidInfo() end
end)

-- The kill a corpse in the loot window belongs to (its index in run.kills): one whose boss units
-- included it, else a boss NeedRoll lists, added from the corpse when no ENCOUNTER_END came.
-- Nil for any other creature.
local function KillOfCorpse(npcID)
    for i, kill in ipairs(here.run.kills) do
        if tContains(kill.npcs, npcID) then return i end
    end
    if not BossIndex().byNpc[npcID] then return nil end
    return AddKill({ npcs = { npcID }, from = "corpse" })
end

-- Bosses fought as several NPCs -------------------------------------------------
-- Some bosses are two or more NPCs fought as one (Shaper's Terrace's Izha'Rel and Tor'Rel,
-- Stratholme's Jarien and Sothos): their encounter lists every one in killAll (Data/Data.lua),
-- and the loot shows only once all are dead.
-- The new WoW: Forever dungeons may send no ENCOUNTER_END for such a fight, and a group may loot
-- neither corpse, so each NPC's death is noted in the run (run.deaths) from whatever can be read:
-- PARTY_KILL's target, and dead creatures seen as target, mouseover or nameplate. Once every one
-- of them has been seen dead in the run, the boss is killed (a "deaths" kill). Only these NPCs
-- are watched, and only while the run's place has such a boss not killed yet, so the frequent
-- events (UNIT_HEALTH, nameplates) cost a table lookup and nothing more. The same deaths tell
-- telltale creatures killed (NoteTelltaleKill), read only while one can still move the run.

-- NPC ID -> NeedRoll's encounter, for the killAll NPCs of the current run's bosses not killed
-- yet; nil when there are none. Kept in here.deathWatch with the run and place it was read for,
-- and read again when either changes or a boss dies (ForgetDeaths).
local function WatchedDeaths()
    local run = here.run
    if not run then return nil end
    local watch = here.deathWatch
    if watch and watch.run == run and watch.instance == run.instance then return watch.byNpc end
    local killed = {}
    for _, kill in ipairs(run.kills) do
        if kill.boss then killed[kill.boss] = true end
    end
    local byNpc = {}
    local instance = run.instance and ns.Data:Wing(run.instance)
    for _, encounter in ipairs(instance and instance.encounters or {}) do
        if encounter.killAll and not killed[encounter.id] then
            for _, npcID in ipairs(encounter.killAll) do byNpc[npcID] = encounter end
        end
    end
    here.deathWatch = { run = run, instance = run.instance, byNpc = next(byNpc) and byNpc or nil }
    return here.deathWatch.byNpc
end

-- Whether every NPC of `encounter`'s killAll is among `deadNpcs`.
local function AreAllDead(encounter, deadNpcs)
    for _, npcID in ipairs(encounter.killAll) do
        if not tContains(deadNpcs, npcID) then return false end
    end
    return true
end

-- The creature `guid` died: noted when it is one of the watched NPCs, and the last of its boss's
-- to die kills the boss. Each NPC counts once a run, however many signals tell of its death.
local function NoteDeath(guid)
    local watched = WatchedDeaths()
    if not watched then return end
    local unitType, npcID = ns.ParseGUID(Plain(guid))
    local isCreature = unitType == "Creature" or unitType == "Vehicle"
    local encounter = isCreature and watched[npcID]
    if not encounter then return end
    local run = here.run
    run.deaths = run.deaths or {}
    local deadNpcs = run.deaths[encounter.id] or {}
    run.deaths[encounter.id] = deadNpcs
    if tContains(deadNpcs, npcID) then return end
    table.insert(deadNpcs, npcID)
    Changed()
    if AreAllDead(encounter, deadNpcs) then AddKill({ npcs = deadNpcs, from = "deaths" }) end
end

-- The creature `guid` died: it can be a telltale creature (NoteTelltaleKill) or one of the NPCs
-- of a boss fought as several (NoteDeath).
local function NoteCreatureDeath(guid)
    NoteTelltaleKill(guid)
    NoteDeath(guid)
end

-- NoteCreatureDeath for the creature `unit` is, when it is dead; nothing is read while no NPC is
-- watched and no telltale creature can move the run.
local function NoteDeadUnit(unit)
    if not (here.isWingOpen or WatchedDeaths()) then return end
    if Plain(UnitIsDead(unit)) then NoteCreatureDeath(UnitGUID(unit)) end
end

ns:On("PARTY_KILL", function(_, targetGUID) NoteCreatureDeath(targetGUID) end)
ns:On("PLAYER_TARGET_CHANGED", function() NoteDeadUnit("target") end)
ns:On("UPDATE_MOUSEOVER_UNIT", function() NoteDeadUnit("mouseover") end)
-- A unit dying as the player watches it: its health reaching nothing, or its dead flag. Which of
-- the two WoW: Forever sends first isn't known, so both are read; a death counts once.
ns:On("UNIT_HEALTH", NoteDeadUnit)
ns:On("UNIT_FLAGS", NoteDeadUnit)
-- A creature's nameplate goes as it dies.
ns:On("NAME_PLATE_UNIT_REMOVED", NoteDeadUnit)

-- The kill an item with no corpse to tell comes from: the latest kill of the last few minutes
-- whose NeedRoll loot list has the item; nil (Other drops) when none.
local function KillForItem(run, itemID)
    local now = time()
    for i = #run.kills, 1, -1 do
        local kill = run.kills[i]
        if now - kill.at > BOSS_LOOT_WINDOW then return nil end
        if IsOnBossLoot(run, kill, itemID) then return i end
    end
end

-- Drops -------------------------------------------------------------------------
local function NewDrop(run, itemID, link, quality)
    if not quality and C_Item.IsItemDataCachedByID(itemID) then quality = ns.Items:Quality(itemID) end
    local drop = { at = time(), item = itemID, link = link, quality = quality, rolls = {},
        lootMethod = Plain((C_PartyInfo.GetLootMethod())) }
    table.insert(run.drops, drop)
    run.lastSeenAt = drop.at
    Changed()
    return drop
end

local function IsSettled(drop)
    return drop.winner ~= nil or drop.how ~= nil
end

-- A drop seen in the loot window, recorded when Uncommon or better or on its boss's loot list.
-- One corpse's item is recorded once however often its window opens, and it joins the drop a
-- roll already started for it (START_LOOT_ROLL can come before the window is read).
local function AddLootedItem(item, kill, corpse)
    local run = here.run
    local isWanted = (item.quality or 0) >= Enum.ItemQuality.Uncommon
        or (kill ~= nil and IsOnBossLoot(run, run.kills[kill], item.id))
    if not isWanted then return end
    local now, unclaimed = time(), nil
    for _, drop in ipairs(run.drops) do
        if drop.item == item.id and now - drop.at <= DROP_MATCH_WINDOW then
            if drop.corpse ~= nil and drop.corpse == corpse then return end
            if not unclaimed and drop.corpse == nil and not IsSettled(drop) then unclaimed = drop end
        end
    end
    if unclaimed then
        -- A readable corpse settles which creature dropped it, boss or not.
        if corpse ~= nil then unclaimed.corpse, unclaimed.kill = corpse, kill end
        Changed()
        return
    end
    local drop = NewDrop(run, item.id, item.link, item.quality)
    drop.kill, drop.corpse, drop.count = kill, corpse, item.count
end

local scannedSlots = {} -- "<slot>:<item ID>" read in the loot window open now (LOOT_READY and LOOT_OPENED both come)

-- One loot window slot: each corpse or chest it pools (area loot gives guid1, count1, guid2, ...)
-- is noted for the probe and the run's copy, and the item recorded under its boss.
local function ScanLootSlot(slot)
    local link = GetLootSlotType(slot) == Enum.LootSlotType.Item and Plain(GetLootSlotLink(slot))
    local itemID = link and ns.Items:IDFromLink(link)
    if not itemID or scannedSlots[slot .. ":" .. itemID] then return end
    scannedSlots[slot .. ":" .. itemID] = true
    local _, _, slotCount, _, quality = GetLootSlotInfo(slot)
    local item = { id = itemID, link = link, quality = Plain(quality), count = Plain(slotCount) or 1 }
    local sources, isSourceKnown = { GetLootSourceInfo(slot) }, false
    for i = 1, #sources, 2 do
        NoteGUID("loot", sources[i])
        NoteTelltaleKill(sources[i])
        local unitType, npcID, spawnKey = ns.ParseGUID(Plain(sources[i]))
        if unitType then
            isSourceKnown = true
            local isCreature = unitType == "Creature" or unitType == "Vehicle"
            item.count = tonumber(Plain(sources[i + 1])) or item.count
            AddLootedItem(item, isCreature and KillOfCorpse(npcID) or nil, spawnKey)
        end
    end
    if not isSourceKnown then AddLootedItem(item, KillForItem(here.run, itemID), nil) end
end

local function ScanLootWindow()
    if not here.run then return end
    for slot = 1, GetNumLootItems() do ScanLootSlot(slot) end
end

ns:On("LOOT_READY", ScanLootWindow)
ns:On("LOOT_OPENED", ScanLootWindow)
ns:On("LOOT_CLOSED", function() wipe(scannedSlots) end)

-- A roll the game offers the player: it joins the item's drop from the loot window, if the
-- player looted the corpse, else starts the drop.
ns:On("START_LOOT_ROLL", function(rollID)
    local run = here.run
    rollID = Plain(rollID)
    if not (run and rollID) then return end
    local link = Plain(GetLootRollItemLink(rollID))
    local itemID = link and ns.Items:IDFromLink(link)
    if not itemID then return end
    local _, _, count, quality = GetLootRollItemInfo(rollID)
    local now, drop = time(), nil
    for _, earlier in ipairs(run.drops) do
        local isOpenForRoll = earlier.item == itemID and not earlier.rollID and not IsSettled(earlier)
            and now - earlier.at <= DROP_MATCH_WINDOW
        if earlier.rollID == rollID or (not drop and isOpenForRoll) then drop = earlier end
    end
    if not drop then
        drop = NewDrop(run, itemID, link, Plain(quality))
        drop.kill = KillForItem(run, itemID)
    end
    drop.rollID, drop.offered, drop.count = rollID, true, Plain(count) or drop.count
    Changed()
end)

-- Loot lines (CHAT_MSG_LOOT) ----------------------------------------------------
-- What the game writes about rolls and loot, read with the client's own strings, tried in this
-- order: a line can also fit a later, looser format ("x receives loot: [item]x2." fits LOOT_ITEM
-- as well as LOOT_ITEM_MULTIPLE), so the narrower ones come first. `fields` names the format's
-- values in its argument order: history (the number in the line's [Loot] link), player, item,
-- roll, count. kind: "choice" (Need, Greed, Disenchant, Pass), "roll" (the number rolled),
-- "won", "allPassed" or "received". isOwn: the line is about the player ("You ..."). A format
-- this client lacks is left out.
local LOOT_LINES = {}
local function AddLootLine(format, kind, fields, choice, isOwn, isAuto, isIneligible)
    if not format then return end
    table.insert(LOOT_LINES, { format = format, kind = kind, fields = fields, choice = choice, isOwn = isOwn,
        isAuto = isAuto, isIneligible = isIneligible })
end
local OWN_WON_FIELDS, WON_FIELDS = { "history", "roll", "item" }, { "history", "player", "roll", "item" }
AddLootLine(LOOT_ROLL_YOU_WON_NO_SPAM_NEED, "won", OWN_WON_FIELDS, "need", true)
AddLootLine(LOOT_ROLL_YOU_WON_NO_SPAM_GREED, "won", OWN_WON_FIELDS, "greed", true)
AddLootLine(LOOT_ROLL_YOU_WON_NO_SPAM_DE, "won", OWN_WON_FIELDS, "disenchant", true)
AddLootLine(LOOT_ROLL_WON_NO_SPAM_NEED, "won", WON_FIELDS, "need")
AddLootLine(LOOT_ROLL_WON_NO_SPAM_GREED, "won", WON_FIELDS, "greed")
AddLootLine(LOOT_ROLL_WON_NO_SPAM_DE, "won", WON_FIELDS, "disenchant")
AddLootLine(LOOT_ROLL_YOU_WON, "won", { "history", "item" }, nil, true)
AddLootLine(LOOT_ROLL_WON, "won", { "history", "player", "item" })
AddLootLine(LOOT_ROLL_ALL_PASSED, "allPassed", { "history", "item" })
AddLootLine(LOOT_ROLL_ROLLED_NEED, "roll", { "history", "roll", "item", "player" }, "need")
AddLootLine(LOOT_ROLL_ROLLED_GREED, "roll", { "history", "roll", "item", "player" }, "greed")
AddLootLine(LOOT_ROLL_ROLLED_DE, "roll", { "roll", "item", "player" }, "disenchant")
AddLootLine(LOOT_ROLL_PASSED_SELF_AUTO, "choice", { "history", "item" }, "pass", true, true)
AddLootLine(LOOT_ROLL_PASSED_AUTO, "choice", { "player", "item" }, "pass", false, true)
AddLootLine(LOOT_ROLL_PASSED_AUTO_FEMALE, "choice", { "player", "item" }, "pass", false, true)
AddLootLine(LOOT_ROLL_NEED_SELF, "choice", { "history", "item" }, "need", true)
AddLootLine(LOOT_ROLL_GREED_SELF, "choice", { "history", "item" }, "greed", true)
AddLootLine(LOOT_ROLL_DISENCHANT_SELF, "choice", { "history", "item" }, "disenchant", true)
AddLootLine(LOOT_ROLL_PASSED_SELF, "choice", { "history", "item" }, "pass", true)
AddLootLine(LOOT_ROLL_NEED, "choice", { "history", "player", "item" }, "need")
AddLootLine(LOOT_ROLL_GREED, "choice", { "history", "player", "item" }, "greed")
AddLootLine(LOOT_ROLL_DISENCHANT, "choice", { "player", "item" }, "disenchant")
AddLootLine(LOOT_ROLL_PASSED, "choice", { "history", "player", "item" }, "pass")
-- Shown when the player can't loot the item (an item only some can, as a Corrupted Scourgestone
-- without the Argent Dawn trinket): the item comes after the game's no-loot icon.
AddLootLine(LOOT_ITEM_WHILE_PLAYER_INELIGIBLE, "received", { "player", "item" }, nil, false, false, true)
AddLootLine(LOOT_ITEM_SELF_MULTIPLE, "received", { "item", "count" }, nil, true)
AddLootLine(LOOT_ITEM_SELF, "received", { "item" }, nil, true)
AddLootLine(LOOT_ITEM_MULTIPLE, "received", { "player", "item", "count" })
AddLootLine(LOOT_ITEM, "received", { "player", "item" })

-- An item link's place while a loot line is read: an item's name can hold any of the line's own
-- words (" by " in English), so the line is read with this mark where the link was.
local LINK_MARK = "\002"

-- The values of a matched loot line by field name, checked: the item where the link was, a
-- player name with no link or code in it, numbers that are numbers. Nil when they don't fit.
local function ReadFields(line, values)
    local read = {}
    for argument, field in ipairs(line.fields) do
        local value = values[argument]
        if not value then return nil end
        if field == "item" then
            if not value:find(LINK_MARK, 1, true) then return nil end
        elseif field == "player" then
            if value:find(LINK_MARK, 1, true) or value:find("|", 1, true) then return nil end
            read.player = value
        else
            read[field] = tonumber(value)
            if not read[field] then return nil end
        end
    end
    return read
end

-- The loot line `text`: its LOOT_LINES entry and its values (read.link: the item link it
-- names); nil when it isn't one of them or doesn't name exactly one item.
local function ReadLootLine(text)
    local links = {}
    local marked = text:gsub("|c[^|]*(|Hitem:[^|]*|h.-|h)|r", "%1"):gsub("|Hitem:[^|]*|h.-|h", function(link)
        table.insert(links, link)
        return LINK_MARK
    end)
    if #links ~= 1 then return nil end
    for _, line in ipairs(LOOT_LINES) do
        local values = ns.ReadGameText(marked, line.format)
        local read = values and ReadFields(line, values)
        if read then
            read.link = text:match("|c[^|]*|Hitem:[^|]*|h.-|h|r") or links[1]
            return line, read
        end
    end
end

-- Whether a loot line with no history number of its own drop can be about `drop`: not a drop of
-- another roll's, and not settled yet. A "receives loot" line also fits the drop its player won.
local function CanTakeLine(drop, history, kind, player)
    if history and drop.historyID then return false end
    if kind == "received" then return not drop.received and (drop.winner == nil or drop.winner == player) end
    return not IsSettled(drop)
end

-- The drop a loot line is about: the one with the line's history number (or whose roll ID it
-- is), else the oldest recent drop of the item the line can still be about; nil when none.
local function DropOfLine(run, itemID, history, kind, player)
    local now, open = time(), nil
    for _, drop in ipairs(run.drops) do
        if drop.item == itemID and now - drop.at <= DROP_MATCH_WINDOW then
            local isSameRoll = history ~= nil and (drop.historyID == history
                or (drop.historyID == nil and drop.rollID == history))
            if isSameRoll then return drop end
            if not open and CanTakeLine(drop, history, kind, player) then open = drop end
        end
    end
    return open
end

-- The player's own entry on an item the game rolled for without offering it to them.
local function MarkNotOffered(drop, isIneligible)
    local name = UnitNameOf("player")
    if not name or drop.rolls[name] or (drop.offered and not isIneligible) then return end
    drop.rolls[name] = { choice = "notOffered" }
end

local function NoteHistoryNumber(drop, history)
    drop.historyID = history
    if not drop.rollID then return end
    local probe = Probe()
    local counts = probe.historyID or {}
    probe.historyID = counts
    local field = history == drop.rollID and "rollID" or "other"
    counts[field] = (counts[field] or 0) + 1
end

-- `player` received the drop: its winner too when there was none, handed out by the master
-- looter or looted without a roll when nobody rolled.
local function NoteReceived(drop, player, isIneligible)
    local hasRolls = next(drop.rolls) ~= nil
    drop.received = player
    if not drop.winner then
        drop.winner = player
        local isMasterLoot = drop.lootMethod == Enum.LootMethod.Masterlooter
        drop.how = drop.how or (hasRolls and "roll") or (isMasterLoot and "master") or "noRoll"
    end
    if isIneligible or hasRolls then MarkNotOffered(drop, isIneligible) end
end

local function ApplyLootLine(run, drop, line, read, player)
    if read.history and not drop.historyID then NoteHistoryNumber(drop, read.history) end
    drop.count = read.count or drop.count
    if line.choice and player then
        local entry = drop.rolls[player] or {}
        drop.rolls[player] = entry
        entry.choice, entry.roll, entry.auto = line.choice, read.roll or entry.roll, line.isAuto or entry.auto
    end
    if line.kind == "won" then
        drop.winner, drop.how = player, "roll"
        MarkNotOffered(drop)
    elseif line.kind == "allPassed" then
        drop.how = "allPassed"
        MarkNotOffered(drop)
    elseif line.kind == "received" then
        NoteReceived(drop, player, line.isIneligible)
    end
    Changed()
end

-- A loot line inside a run, or just after leaving one (a roll can end outside): it joins the drop
-- it is about, or starts one inside. Every item rolled on is recorded; one only received, when
-- Uncommon or better.
local function OnLootLine(text)
    text = Plain(text)
    if not Runs:IsOn() or type(text) ~= "string" or not text:find("|Hitem:", 1, true) then return end
    local run = here.run or Runs:Current()
    if not run then return end
    local line, read = ReadLootLine(text)
    if not line then return end
    local itemID = ns.Items:IDFromLink(read.link)
    local player = line.isOwn and UnitNameOf("player") or read.player
    local drop = DropOfLine(run, itemID, read.history, line.kind, player)
    -- Inside, or a roll of the run that ended just outside.
    if line.kind == "received" and line.isOwn and (drop or run == here.run) then
        for _, listener in ipairs(ownLootListeners) do listener(run, itemID, read.link, read.count or 1) end
    end
    if drop then return ApplyLootLine(run, drop, line, read, player) end
    if run ~= here.run then return end
    if line.kind ~= "received" then
        drop = NewDrop(run, itemID, read.link)
        drop.kill = KillForItem(run, itemID)
        return ApplyLootLine(run, drop, line, read, player)
    end
    ns.Items:Load(itemID, function()
        local quality = ns.Items:Quality(itemID)
        if here.run ~= run or quality < Enum.ItemQuality.Uncommon then return end
        local newDrop = NewDrop(run, itemID, read.link, quality)
        newDrop.kill = KillForItem(run, itemID)
        ApplyLootLine(run, newDrop, line, read, player)
    end)
end

ns:On("CHAT_MSG_LOOT", OnLootLine)

-- For the run pages (UI/RunPage.lua, UI/RunHistory.lua) ------------------------------
-- The run the player is in, or the latest one while it lasts (IsLive); nil when there is none.
function Runs.Current()  -- called as Runs:Current()
    if here.run and not demoRuns then return here.run end
    if not ns.db then return nil end
    local list = ShownRuns()
    local latest = list[#list]
    if latest and IsLive(latest, time()) then return latest end
end

-- Core/Names.lua wrote the bosses' names in the client's language: the boss index is built
-- again, with them, at the next ask.
function Runs.ForgetBossIndex()
    bossIndex = nil
end

-- Whether `run` still lasts (IsLive: rules 2, 3 and 6), so its place's page shows it.
function Runs.IsLive(_, run)  -- called as Runs:IsLive(run)
    return IsLive(run, time())
end

-- The player's whole name, as the roster and the rolls keep it ("Flow State").
function Runs.PlayerName()  -- called as Runs:PlayerName()
    return UnitNameOf("player")
end

-- The whole name of `unit` ("party1"), as addon messages' senders and loot lines write it; nil
-- when it can't be read.
function Runs.UnitWholeName(_, unit)  -- called as Runs:UnitWholeName(unit)
    return UnitNameOf(unit)
end

-- The group leader reset a place (Core/RunResets.lua heard it from the leader's addons): its
-- open runs but the one the player is in close, as the reset line closes them (rule 2). The place
-- is map `mapID` when given, else the place named `instanceName`.
function Runs.CloseReset(_, instanceName, mapID)  -- called as Runs:CloseReset(instanceName, mapID)
    CloseResetRuns(instanceName, mapID)
end

-- `listener(instanceName, mapID)` runs for each reset line the game writes (only the group
-- leader gets them on WoW: Forever), after it closed the runs: mapID is the latest run's of that
-- name, nil when there is none.
function Runs.OnResetLine(_, listener)  -- called as Runs:OnResetLine(listener)
    table.insert(resetLineListeners, listener)
end

-- This character's runs, oldest first (the saved list itself, or the demo's while it is on).
function Runs.List()  -- called as Runs:List()
    return ShownRuns()
end

--[==[@debug@
-- Shows the made-up `runs` (oldest first) in place of the saved ones; nil puts the saved back.
-- For /nr runs demo (UI/RunDemo.lua), local checkouts only.
function Runs.ShowDemo(_, runs)  -- called as Runs:ShowDemo(runs)
    demoRuns = runs
    Changed()
end
--@end-debug@]==]

-- Whether /nr runs demo's made-up runs show (never in a release).
function Runs.IsDemo()  -- called as Runs:IsDemo()
    return demoRuns ~= nil
end

-- The GUID probe of the stay inside (here.probe), for /nr runs and the smoke tests; nil outside.
function Runs.Probe()  -- called as Runs:Probe()
    return here.run and here.probe
end

-- Whether the player is inside `run` now.
function Runs.IsInside(_, run)  -- called as Runs:IsInside(run)
    return run ~= nil and here.run == run
end

-- The run the player is inside now, nil outside or with Run tracking off.
function Runs.RunHere()  -- called as Runs:RunHere()
    return here.run
end

-- Something recorded in a run, or how it shows, changed outside this file (Core/RunValue.lua,
-- Core/RunReputation.lua, the Run value and Run reputation settings in UI/Settings.lua): the pages
-- redraw, as for this file's own changes.
function Runs.NoteChange()  -- called as Runs:NoteChange()
    Changed()
end

-- Adds a run part (see runParts): `part` keeps its own records on each run, and Mark, MoveSince and
-- Merge carry them through splits and joins.
function Runs.AddPart(_, part)  -- called as Runs:AddPart(part)
    table.insert(runParts, part)
end

-- `listener(run, itemID, link, count)` runs for each item the player receives in a run (an own
-- "You receive loot" line, not a "You won" one: the game writes both for a won roll).
function Runs.OnOwnLoot(_, listener)  -- called as Runs:OnOwnLoot(listener)
    table.insert(ownLootListeners, listener)
end

-- `listener()` runs (once per burst, CHANGE_DELAY late) whenever a run is started, joined,
-- closed or recorded into.
function Runs.OnChange(_, listener)  -- called as Runs:OnChange(listener)
    table.insert(changeListeners, listener)
end

-- `listener(run, kill)` runs as soon as a boss kill is added to the run the player is in: a new
-- kill only, not a second look at a boss already in the run's kills.
function Runs.OnKill(_, listener)  -- called as Runs:OnKill(listener)
    table.insert(killListeners, listener)
end

-- Whether NeedRoll's run place `wingID` shows on the page of its dungeon or raid `instanceID`:
-- Stratholme's parts (RunPlaces) both show as "STRATHOLME".
local function IsShownOn(wingID, instanceID)
    local instance = wingID and ns.Data:Get(wingID)
    return instance ~= nil and instance.id == instanceID
end

-- Whether `run` shows on the page of NeedRoll's dungeon or raid `instanceID`: the page of the
-- wing it is on, and of each wing of its map it has a kill in (see "Wings that share one map").
function Runs.IsIn(_, run, instanceID)  -- called as Runs:IsIn(run, instanceID)
    if IsShownOn(run.instance, instanceID) then return true end
    for _, kill in ipairs(run.kills) do
        if IsShownOn(kill.instance, instanceID) then return true end
    end
    return false
end

-- The latest run in NeedRoll's dungeon or raid `instanceID`, or nil when there is none.
function Runs.LatestIn(_, instanceID)  -- called as Runs:LatestIn(instanceID)
    local list = ShownRuns()
    for i = #list, 1, -1 do
        if Runs:IsIn(list[i], instanceID) then return list[i] end
    end
end

-- How many of the character's runs (Runs:List) are in NeedRoll's dungeon or raid `instanceID`, as
-- Runs:IsIn counts them: a dungeon's or raid's Overview shows it in its Runs box (UI/Overview.lua).
function Runs.CountIn(_, instanceID)  -- called as Runs:CountIn(instanceID)
    local count = 0
    for _, run in ipairs(ShownRuns()) do
        if Runs:IsIn(run, instanceID) then count = count + 1 end
    end
    return count
end

-- How many picked each choice on `drop`: { need = n, greed = n, disenchant = n, pass = n }; an
-- older run's drop kept only these counts (ThinRun).
function Runs.ChoiceCounts(_, drop)  -- called as Runs:ChoiceCounts(drop)
    if not drop.choices then return CountChoices(drop.rolls) end
    local counts = {}
    for choice, count in pairs(drop.choices) do counts[choice] = count end
    return counts
end

-- NeedRoll's encounter for `kill` of `run` (its boss's loot list and name), in the wing of the
-- run's map the boss belongs to (KillWing); nil for a boss NeedRoll doesn't list there.
function Runs.EncounterOf(_, run, kill)  -- called as Runs:EncounterOf(run, kill)
    return EncounterOf(KillWing(run, kill), kill.boss)
end

-- How many of the bosses that must die for a clear (RequiredBosses: rare spawns and optional
-- bosses aside) died in `run`, and how many there are: 0 of 0 where NeedRoll doesn't list the
-- place. They are the bosses of the wing the run is on, or of the page `instanceID`'s wing when
-- given (a run shows on each wing's page it has a kill in); a page that shows several run places
-- as one (Stratholme) counts the side the run is on.
function Runs.BossesDown(_, run, instanceID)  -- called as Runs:BossesDown(run, instanceID)
    local wingID = run.instance
    if instanceID and not IsJoinedID(instanceID) then wingID = instanceID end
    local required, total, down = RequiredBosses(wingID), 0, 0
    for _ in pairs(required) do total = total + 1 end
    for _, kill in ipairs(run.kills) do
        if kill.boss and required[kill.boss] then
            required[kill.boss] = nil
            down = down + 1
        end
    end
    return down, total
end

-- Settings' Run tracking switch changed (NeedRollDB.runTracking; UI/RunTracker.lua's
-- ApplySettings calls this). Turned off inside a dungeon or raid, the stay there ends as a walk
-- out would ("off"), so the run lasts as rule 3 says; turned on again inside, it is a coming back:
-- within the window the same run goes on, its visit noting the gap.
function Runs.FollowTrackingSwitch()  -- called as Runs:FollowTrackingSwitch()
    if not Runs:IsOn() then
        if here.run then Leave("off") end
        return
    end
    local place = CurrentPlace()
    if place and not here.run then Enter(place, false) end
end

-- The run page's New run (UI/RunPage.lua) and /nr runs new: the run the player is in closes and
-- a new one starts; outside, the latest run closes, so the next dungeon or raid entered starts a
-- new one. Says which in chat. The place's name is the game's (GetInstanceInfo's).
function Runs.StartNew()  -- called as Runs:StartNew()
    if here.run and not demoRuns then
        here.run.closed = "manual"
        StartRun("manual")
        ns:Print(L["New run started in %s."]:format(here.run.name or "?"))
        return
    end
    local list = ShownRuns()
    if list[#list] then list[#list].closed = "manual" end
    Changed()
    ns:Print(L["The next dungeon or raid you enter starts a new run."])
end

--[==[@debug@
-- /nr runs ------------------------------------------------------------------------
-- Local checkouts only, so in English like the other dev commands' output.
local RUNS_LISTED = 10             -- runs /nr runs list prints

local WHY_NEW_TEXT = {
    first = "first run here", zone = "its creatures agree on another copy (server or zoneUID)",
    reset = "the game said it was reset", away = ("back after more than %d hours outside"):format(Runs.AWAY_HOURS),
    cleared = "back after every boss was dead", manual = "started with /nr runs new",
    lockout = "another raid lockout", lockoutEnded = "back after its raid lockout ended",
    killedAgain = "a boss already killed in this run died again",
}
local BACK_TEXT = { window = ("back within %d hours"):format(Runs.AWAY_HOURS), lockout = "same raid lockout" }
local LEFT_TEXT = { walked = "walked out", ghost = "released as a ghost", logout = "logged out",
    split = "a new run took over", off = "Run tracking turned off" }
local CHOICE_TEXT = { need = "Need", greed = "Greed", disenchant = "Disenchant", pass = "Pass",
    notOffered = "not offered" }
local HOW_TEXT = { roll = "won the roll", master = "given by the master looter", noRoll = "looted, no roll",
    allPassed = "everyone passed" }
local PROBE_ORDER = { "boss", "loot", "target", "mouseover", "nameplate", "partyKill", "cast", "ownCast" }

local function Clock(at)
    return date("%H:%M", at)
end

local function CopyText(run)
    local copy = run.zoneUID and ("server %d, zoneUID %d (from %s)"):format(run.serverID, run.zoneUID,
        run.identityFrom or "?") or "copy not known (no two creature GUIDs agreed on one)"
    if run.lockoutID then copy = copy .. (", lockout %s"):format(tostring(run.lockoutID)) end
    return copy
end

local function PrintVisits(run)
    for _, visit in ipairs(run.visits) do
        local parts = { "in " .. Clock(visit.entered) }
        if visit.back then table.insert(parts, "same run: " .. BACK_TEXT[visit.back]) end
        if visit.confirmedBy then table.insert(parts, "same copy seen on " .. visit.confirmedBy) end
        if visit.left then table.insert(parts, ("out %s (%s)"):format(Clock(visit.left), LEFT_TEXT[visit.leftAs])) end
        print("    " .. table.concat(parts, ", "))
    end
end

local function PrintRoster(run)
    local members = {}
    for name, class in pairs(run.roster) do table.insert(members, name .. (class and (" " .. class) or "")) end
    table.sort(members)
    print("  Group: " .. (#members > 0 and table.concat(members, ", ") or "nobody seen"))
end

local function BossName(run, kill)
    local encounter = EncounterOf(KillWing(run, kill), kill.boss)
    return kill.name or (encounter and encounter.name) or ("NPC " .. tostring(kill.npcs[1]))
end

local function RollsText(drop)
    local rolls = {}
    for name, entry in pairs(drop.rolls) do
        local text = name .. " " .. CHOICE_TEXT[entry.choice]
        if entry.roll then text = text .. " " .. entry.roll end
        if entry.auto then text = text .. " (auto)" end
        table.insert(rolls, text)
    end
    table.sort(rolls)
    return table.concat(rolls, ", ")
end

local function PrintDrop(drop)
    local outcome = drop.winner and (drop.winner .. ": " .. HOW_TEXT[drop.how or "roll"])
        or (drop.how and HOW_TEXT[drop.how]) or "not settled yet"
    local count = (drop.count or 1) > 1 and ("x" .. drop.count) or ""
    print(("      %s%s  %s"):format(drop.link or ("item " .. drop.item), count, outcome))
    if next(drop.rolls) then print("          " .. RollsText(drop)) end
end

local function PrintKillsAndDrops(run)
    print(("  Bosses: %d down%s"):format(#run.kills, run.cleared and ", cleared" or ""))
    for i, kill in ipairs(run.kills) do
        local npcs = #kill.npcs > 0 and table.concat(kill.npcs, " ") or "none read"
        print(("    %s %s (encounter %s, NPC %s, from %s)"):format(Clock(kill.at), BossName(run, kill),
            tostring(kill.encounter or "?"), npcs, kill.from))
        for _, drop in ipairs(run.drops) do
            if drop.kill == i then PrintDrop(drop) end
        end
    end
    print("    Other drops:")
    for _, drop in ipairs(run.drops) do
        if not drop.kill then PrintDrop(drop) end
    end
end

local function PrintProbe(probe)
    local parts = {}
    for _, source in ipairs(PROBE_ORDER) do
        local counts = probe[source]
        if counts then
            local text = ("%s %d/%d"):format(source, counts.readable, counts.secret)
            if counts.agrees or counts.differs then
                text = text .. (" (agrees %d, differs %d)"):format(counts.agrees or 0, counts.differs or 0)
            end
            if counts.otherMap then text = text .. (" (other map %d)"):format(counts.otherMap) end
            if counts.sample then text = text .. (" (last %s)"):format(counts.sample) end
            table.insert(parts, text)
        end
    end
    print("  GUIDs readable/secret this stay: " .. (#parts > 0 and table.concat(parts, ", ") or "none seen"))
    local copyPairs = probe.copyPairs
    if copyPairs then
        print(("  Creatures one after another: same copy %d, another copy %d"):format(copyPairs.agree,
            copyPairs.differ))
    end
    local history = probe.historyID
    if history then
        print(("  Loot line numbers: roll ID %d, other %d"):format(history.rollID or 0, history.other or 0))
    end
end

local function PrintValue(run)
    local totals = ns.RunValue:Totals(run)
    if not totals then return end
    local auction = totals.hasAuctionator and (", auction %s (%d of %d priced)"):format(ns.Money(totals.auction, true),
        totals.priced, totals.items) or ""
    print(("  Value %s: coin %s, vendor %s%s, counting %s"):format(ns.Money(totals.total), ns.Money(totals.coin, true),
        ns.Money(totals.vendor, true), auction, ns.RunValue:Scope()))
end

function Runs.PrintCurrent()  -- called as Runs:PrintCurrent()
    local run = Runs:Current()
    if not run then
        ns:Print("No current run: one starts when you enter a dungeon or raid. /nr runs list shows past runs.")
        return
    end
    ns:Print(("Run: %s (%s, %s), map %d, %s"):format(run.name or "?", run.type,
        run.difficultyName or tostring(run.difficulty), run.mapID, CopyText(run)))
    local closed = run.closed and (", closed: " .. run.closed) or ""
    print(("  New run at %s: %s%s"):format(Clock(run.startedAt), WHY_NEW_TEXT[run.why], closed))
    PrintVisits(run)
    PrintRoster(run)
    PrintKillsAndDrops(run)
    PrintValue(run)
    if Runs:IsInside(run) then PrintProbe(Runs:Probe()) end
end

function Runs.PrintList()  -- called as Runs:PrintList()
    local list = RunList()
    if #list == 0 then
        ns:Print("No runs recorded yet.")
        return
    end
    ns:Print(("The last %d of %d runs, newest first:"):format(math.min(#list, RUNS_LISTED), #list))
    for i = #list, math.max(1, #list - RUNS_LISTED + 1), -1 do
        local run = list[i]
        print(("  %s %s (%s): %d bosses, %d drops, %s%s"):format(date("%m-%d %H:%M", run.startedAt),
            run.name or "?", run.difficultyName or tostring(run.difficulty), #run.kills, #run.drops,
            WHY_NEW_TEXT[run.why], run.closed and (", closed: " .. run.closed) or ""))
    end
end
--@end-debug@]==]

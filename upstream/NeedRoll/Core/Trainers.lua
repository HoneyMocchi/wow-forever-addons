-- Class trainers: what WoW: Forever's class trainers really teach. NeedRoll's
-- class spells (Data/ClassSpells.lua) come from Classic's trainers and the
-- changes Blizzard's notes list (scraper/classes/changes.json), but Forever
-- repriced every class's training and added spells whose IDs no source has.
-- So when the player opens their own class trainer, every spell it teaches
-- is read: spell ID, level and cost, and for a spell NeedRoll doesn't list
-- its name and rank. What differs from NeedRoll's data is saved, shown on
-- the Classes tab's Abilities page in place of the shipped level and cost
-- (ns.Data:ClassSpells), so the player sees Forever's numbers before a data
-- update, and sent to other copies through drop sharing (an A1 message, see
-- Trainer ranks in Core/Drops.lua). A copy hearing one saves its ranks
-- marked heard, but doesn't show them: anyone can send a trainer message, so
-- one player's made-up numbers mustn't change every player's page. Heard ranks
-- and spells NeedRoll doesn't list wait for the data update: the scraper's
-- `ingest` folds what was saved into scraper/classes/seen.json, and
-- `trainers` builds the reads from Mike's own accounts into the data, and a
-- heard change to a listed rank once two players' copies agree on it (see
-- Senders); the rest it lists for Mike to check. Once the data says the
-- same, a trainer read drops the saved rank again.
--
-- The game gives a service's level only while the player is below it: a
-- spell they have reached reads level 0 (LEVEL_NOT_GIVEN). Such a read
-- keeps the level already known for the rank (see KnownLevel); 0 is saved
-- only for a spell no level is known for, and never shown.
--
-- The game gives a service's price after the player's reputation discount
-- with the trainer's faction (see Reputation discounts), so the player's
-- standing with the trainer is saved and sent with each rank.
--
-- WoW: Forever gives each race some spells of its own (the priest's racial
-- spells, Data/ClassSpells.lua's race), so the player's race is saved and
-- sent with each rank too: a spell NeedRoll doesn't list could be one race's
-- or every race's, and only the races that report it can tell (see Races).
-- An unchanged rank isn't saved.
--
-- A read also tells which of NeedRoll's ranks the trainer should teach the
-- player but doesn't show, which may be a spell Forever took out (see
-- Missing spells): those are saved per trainer and sent as M1 messages
-- (see Missing class spells in Core/Drops.lua), heard ones saved marked
-- heard, none of it shown in game. Forever's starter-zone trainers teach
-- only the first few levels' spells, so their windows report nothing.
--
-- Saved in NeedRollDB.trainerSpells, with no player names (heard ranks too):
--     [classToken] = { [spellID] = { level = <the level it needs, 0 when not known>, cost = <copper>,
--         name = "Righteous Fury" (English clients only: the scraper files spells by their English
--             names), rank = 2 (nil for a spell without ranks), build = <the game build>,
--         at = <time()>, npc = <the trainer's NPC ID, 0 when not known>,
--         standing = <the reader's standing with the trainer, 1 hated to 8 exalted; nil when not known>,
--         race = <the reader's race, the game's race ID (3 Dwarf); nil when not known>,
--         shared = true (sent, or heard from another copy: not sent again but in a probe's answer),
--         heard = true (heard from another copy, not read here: not shown),
--         viaWhisper = true (heard by whisper, by a dev build's pull: kept out of probe answers),
--         senders = { [<sender key, Drops.SenderKey>] = { build, level, cost, standing, viaWhisper } } (heard
--             only: what each player heard reported, see Senders) } }
-- And the missing spells in NeedRollDB.trainerMissing, with no player names either:
--     [classToken] = { [<the trainer's NPC ID, 0 when not known>] = { build, at, race (as above),
--         top = <the highest level the trainer's window lists>, spells = { <spell ID>, ... } (in order),
--         shared, heard, viaWhisper (as above),
--         senders = { [<sender key>] = { build, race, top, spells, viaWhisper } } (heard only) } }
local _, ns = ...

local Trainers = {}
ns.Trainers = Trainers

local Plain = ns.Plain

-- The trainer window's filters ("Available", "Unavailable", "Used") hide
-- services from the list the game hands addons too, so a read turns them
-- all on and then puts them back as the player had them.
local SERVICE_FILTERS = { "available", "unavailable", "used" }
-- TRAINER_UPDATE retries a read that found nothing (the list still
-- arriving), but turning the filters on and off fires it too, so a visit
-- reads at most this many times.
local READS_PER_VISIT = 3
local NAME_MAX = 40       -- bytes of a spell's name saved
local SPELLS_MAX = 600    -- ranks saved per class (a class teaches about 250); heard ones past it are dropped
local LEVEL_NOT_GIVEN = 0 -- the level the game gives a service the player has reached
local STANDING_MAX = 8    -- exalted, the highest standing UnitReaction gives
local RACE_MAX = 100      -- the highest race ID taken from the game (its playable races are far below)
-- Forever's starter-zone class trainers teach only spells up to level 6 (Mike,
-- 2026-11-25), so a window listing nothing above this level is a starter
-- trainer's, which reports no missing spells. 10 leaves room for a starter
-- trainer teaching a level or two more.
local STARTER_TOP_LEVEL = 10
local MISSING_SPELLS_MAX = 100   -- missing spells saved per trainer (a whole class lists about 250 ranks)
local MISSING_TRAINERS_MAX = 200 -- trainers saved per class; heard ones past it are dropped

local clientBuild = tonumber((select(2, GetBuildInfo()))) -- the game build, saved with each rank read

-- Whether the open trainer trains a class: the game's general trainer type
-- and no profession trainer (weapon masters train as one), so neither a pet
-- trainer nor a riding trainer.
local function IsClassTrainer()
    if Plain(IsTradeskillTrainer()) then return false end
    return Plain(C_Trainer.GetTrainerType()) == Enum.TrainerType.General
end

-- The open trainer's NPC ID, or 0 when its GUID can't be read.
local function TrainerNpcID()
    return ns.NpcIDOf("npc")
end

-- The player's standing with the open trainer's faction, as a number the
-- same in every client's language: 4 neutral, 5 friendly, 6 honored, 7
-- revered, 8 exalted (1 to 3 below neutral). Nil when the game doesn't say.
local function TrainerStanding()
    local standing = Plain(UnitReaction("npc", "player"))
    if type(standing) ~= "number" or standing < 1 or standing > STANDING_MAX then return nil end
    return standing
end

-- The player's race as the game's race ID (UnitRace's third return), the
-- same in every client's language; nil when the game doesn't say.
local function PlayerRaceID()
    local raceID = Plain(select(3, UnitRace("player")))
    if type(raceID) ~= "number" or raceID < 1 or raceID > RACE_MAX then return nil end
    return raceID
end

-- The player's side as Data/ClassSpells.lua names it, "Alliance" or
-- "Horde": UnitFactionGroup's first return is that English word in every
-- client's language. Nil when the game gives neither.
local function PlayerSide()
    local side = Plain((UnitFactionGroup("player")))
    if side ~= "Alliance" and side ~= "Horde" then return nil end
    return side
end

-- Who reads the open trainer, as a read saves it: { npc, standing, race,
-- side }, each nil (npc 0) when the game doesn't say.
local function CurrentReader()
    return { npc = TrainerNpcID(), standing = TrainerStanding(), race = PlayerRaceID(), side = PlayerSide() }
end

-- One trainer service as { spellID, level, cost, name, rank }; nil for a
-- header, or a service whose spell the game hasn't sent yet. The spell ID
-- is only in the service's tooltip data.
local function ReadService(index)
    local name, rankText, serviceType = GetTrainerServiceInfo(index)
    if Plain(serviceType) == "header" then return nil end
    local tooltip = C_TooltipInfo.GetTrainerService(index)
    local service = {
        spellID = tooltip and Plain(tooltip.id), level = Plain(GetTrainerServiceLevelReq(index)),
        cost = Plain((GetTrainerServiceCost(index))), name = Plain(name),
    }
    if not (type(service.spellID) == "number" and type(service.level) == "number"
        and type(service.cost) == "number") then
        return nil
    end
    rankText = Plain(rankText)
    -- "Rank 3" in English, "Rang 3" in German: only the number is kept.
    service.rank = type(rankText) == "string" and tonumber(rankText:match("%d+")) or nil
    -- The skill level the service needs, for Core/TrainerShare.lua: a
    -- profession trainer's recipes and the rogue's poisons need one, a class
    -- trainer's spells don't (nil). Its name is in the player's language.
    local skill = Plain((select(2, GetTrainerServiceSkillReq(index))))
    service.skill = type(skill) == "number" and skill or nil
    --[==[@debug@
    -- For Core/TrainerCheck.lua (local checkouts only): the game's rank text
    -- ("Rank 2", "Journeyman"; nil for none) and the needed skill's name.
    service.rankText = type(rankText) == "string" and rankText ~= "" and rankText or nil
    local skillName = Plain((GetTrainerServiceSkillReq(index)))
    service.skillName = type(skillName) == "string" and skillName or nil
    --@end-debug@]==]
    return service
end

-- Every service the window lists, as ReadService reads them, with
-- `unreadCount` the number of services (headers aside) it couldn't read
-- yet: Trainers.MissingSpells can't tell what a trainer doesn't teach
-- while some of what it teaches is unread.
local function ReadServices()
    local services = { unreadCount = 0 }
    for index = 1, Plain(GetNumTrainerServices()) or 0 do
        local service = ReadService(index)
        if service then
            services[#services + 1] = service
        elseif Plain(select(3, GetTrainerServiceInfo(index))) ~= "header" then
            services.unreadCount = services.unreadCount + 1
        end
    end
    return services
end

-- Runs `read` with every filter on, then puts the filters and the picked
-- service back as they were. It all happens before the game draws the
-- window again, so the player sees nothing change.
local function WithEveryServiceShown(read)
    local wasShown, picked = {}, Plain(GetTrainerSelectionIndex())
    for _, filter in ipairs(SERVICE_FILTERS) do
        wasShown[filter] = GetTrainerServiceTypeFilter(filter) and true or false
        if not wasShown[filter] then SetTrainerServiceTypeFilter(filter, true) end
    end
    local ok, result = pcall(read)
    for _, filter in ipairs(SERVICE_FILTERS) do
        if not wasShown[filter] then SetTrainerServiceTypeFilter(filter, false) end
    end
    if picked and picked > 0 and Plain(GetTrainerSelectionIndex()) ~= picked then SelectTrainerService(picked) end
    if not ok then error(result, 0) end
    return result
end

-- Each class's shipped ranks by spell ID: { level, cost, race, tab } (level
-- and cost nil for a rank 1 no trainer teaches, race nil but for a racial
-- spell, tab its spell's spellbook tab), worked out once per class token.
local shippedRanks = {}

local function ShippedRank(classToken, spellID)
    if not shippedRanks[classToken] then
        local bySpellID = {}
        local data = ns.Data:ShippedClassSpells(classToken)
        for _, spell in ipairs(data and data.spells or {}) do
            for _, rank in ipairs(spell.ranks) do
                bySpellID[rank[1]] = { level = rank[2], cost = rank[3], race = spell.race, tab = spell.tab }
            end
        end
        shippedRanks[classToken] = bySpellID
    end
    return shippedRanks[classToken][spellID]
end

-- Races ----------------------------------------------------------------------
-- A racial spell is one race's alone, so NeedRoll lists it only for a
-- reader of that race: for a reader of another race it counts as a spell
-- NeedRoll doesn't list (sent with its name, for the scraper to look at).
-- A reader whose race isn't known (a T1 message from a copy before races
-- were sent, a rank saved before then) is taken as any race.

-- The shipped rank of spell `spellID` as NeedRoll lists it for a reader of
-- race `race`; nil when it lists none for them.
local function ListedRank(classToken, spellID, race)
    local shipped = ShippedRank(classToken, spellID)
    if shipped and shipped.race and race and shipped.race ~= race then return nil end
    return shipped
end

-- Whether a report of spell `spellID` by a reader of race `race` tells
-- what a kept report with the same level and cost doesn't: for a spell
-- NeedRoll doesn't list for that race, that this race is taught it too.
-- Which races are taught such a spell tells one race's spell from every
-- race's, so it's saved and sent.
local function IsNewRace(classToken, spellID, kept, race)
    return race ~= nil and kept.race ~= race and not ListedRank(classToken, spellID, race)
end

-- Reputation discounts -------------------------------------------------------
-- A trainer asks less of a player in good standing with its faction, and
-- GetTrainerServiceCost gives the price after it. WoW: Forever keeps
-- Classic's rule: nothing off at neutral or friendly, 10% off from honored
-- up. Players' reads bear it out at neutral to revered (the same rank costs
-- the same at neutral and friendly, and 90% of that at honored and
-- revered); nobody has read a trainer at exalted yet, so its 10% is
-- Classic's rule, unconfirmed. NeedRoll ships the whole price, so an
-- honored player reads 90 copper for a spell NeedRoll ships at 1 silver,
-- which is the same price, not a change, and an honored player reading
-- 1 silver there has found a dearer one. The percent of the whole price
-- paid, by standing (UnitReaction's number); any other standing pays the
-- whole price. The scraper's trainerprices.py has the same table.
local PRICE_PERCENT_BY_STANDING = { [6] = 90, [7] = 90, [8] = 90 }
local WHOLE_PRICE_PERCENT = 100

-- The percent of a trainer's whole price a player at `standing` pays.
local function PricePercent(standing)
    return PRICE_PERCENT_BY_STANDING[standing] or WHOLE_PRICE_PERCENT
end

-- Whether `cost` is `shippedCost` with `percent` of it paid. Every
-- discounted price players have read so far came out whole (trainers'
-- prices are round), so whether the game rounds a part copper down or to
-- the nearest isn't known: either way counts.
local function IsDiscountedCost(shippedCost, cost, percent)
    local discounted = shippedCost * percent / 100
    return cost == math.floor(discounted) or cost == math.ceil(discounted)
end

-- Whether a player at `standing` pays `cost` for a rank NeedRoll ships at
-- `shippedCost` (nil for a rank shipped without a price): the shipped price
-- less their discount. With no standing known (a T1 message from a copy
-- before v1.8.0, a rank saved before standings were, or a game that didn't
-- say), the whole price and the discounted one both count.
local function PaysShippedCost(shippedCost, cost, standing)
    if not shippedCost then return false end
    if standing then return IsDiscountedCost(shippedCost, cost, PricePercent(standing)) end
    if cost == shippedCost then return true end
    for _, percent in pairs(PRICE_PERCENT_BY_STANDING) do
        if IsDiscountedCost(shippedCost, cost, percent) then return true end
    end
    return false
end

-- Whether NeedRoll's data gives a reader of race `race` spell `spellID`
-- at this level and cost, the cost as a player at `standing` pays it (see
-- Reputation discounts).
local function MatchesShipped(classToken, spellID, level, cost, standing, race)
    local listed = ListedRank(classToken, spellID, race)
    return listed ~= nil and listed.level == level and PaysShippedCost(listed.cost, cost, standing)
end

-- Whether NeedRoll's data gives a reader of race `race` spell `spellID` at
-- exactly this level and cost.
local function IsShippedExactly(classToken, spellID, level, cost, race)
    local listed = ListedRank(classToken, spellID, race)
    return listed ~= nil and listed.level == level and listed.cost == cost
end

-- Whether read `service` is exactly what NeedRoll's data says, and what
-- `reader` (as Trainers.CurrentReader gives it) should pay for it. The
-- shipped price read at honored or up is after a discount, so that rank is
-- dearer than NeedRoll says (see Reputation discounts).
local function IsReadAsShipped(classToken, service, reader)
    local spellID, level, cost = service.spellID, service.level, service.cost
    return IsShippedExactly(classToken, spellID, level, cost, reader.race)
        and MatchesShipped(classToken, spellID, level, cost, reader.standing, reader.race)
end

-- A saved rank the player read at their own trainer; nil for none, or for
-- one heard from another copy.
local function OwnRead(seen)
    if seen and not seen.heard then return seen end
    return nil
end

-- The level a trainer gave for spell `spellID`, or for a reached spell
-- (LEVEL_NOT_GIVEN) the one already known: the player's own earlier read,
-- else NeedRoll's data; LEVEL_NOT_GIVEN still when neither has one.
local function KnownLevel(classToken, spellID, level)
    if level ~= LEVEL_NOT_GIVEN then return level end
    local kept = OwnRead((ns.db.trainerSpells[classToken] or {})[spellID])
    if kept and kept.level ~= LEVEL_NOT_GIVEN then return kept.level end
    local shipped = ShippedRank(classToken, spellID)
    return shipped and shipped.level or LEVEL_NOT_GIVEN
end

-- Whether any of `services` is a spell NeedRoll lists for the class. Every
-- class trainer teaches some, so a trainer teaching none (a weapon master
-- or a pet trainer the trainer type didn't give away) isn't read.
local function TeachesListedSpell(classToken, services)
    for _, service in ipairs(services) do
        if ShippedRank(classToken, service.spellID) then return true end
    end
    return false
end

local function SavedRanks(classToken)
    local saved = ns.db.trainerSpells[classToken] or {}
    ns.db.trainerSpells[classToken] = saved
    return saved
end

-- A spell name as saved: English clients only, cut short.
local function SavedName(name)
    if type(name) ~= "string" or not GetLocale():match("^en") then return nil end
    return ns.CutToBytes(name, NAME_MAX)
end

-- Saves what a read service says that NeedRoll's data doesn't, and forgets
-- a saved rank the data has caught up with. True when a rank was saved that
-- other copies haven't heard yet. A rank whose price differs from NeedRoll's
-- only by the player's discount is saved too, so the Abilities page shows
-- what the player pays there, but it isn't a change: it isn't sent (see
-- UnsentGroups) and returns false.
-- The player's own read replaces a heard rank, whatever build it names.
-- `reader` is { npc, standing, race }, each as the read gave it.
local function SaveRead(classToken, service, reader)
    local saved = SavedRanks(classToken)
    if IsReadAsShipped(classToken, service, reader) then
        saved[service.spellID] = nil
        return false
    end
    local kept = saved[service.spellID]
    local isSameReport = kept and kept.level == service.level and kept.cost == service.cost
        and not IsNewRace(classToken, service.spellID, kept, reader.race)
    if isSameReport and not kept.heard then return false end
    -- A read agreeing with a heard rank keeps its shared mark: other copies have it already.
    saved[service.spellID] = { level = service.level, cost = service.cost, name = SavedName(service.name),
        rank = service.rank, build = clientBuild, at = time(), npc = reader.npc, standing = reader.standing,
        race = reader.race, shared = isSameReport and kept.shared or nil }
    if isSameReport then return false end
    return not MatchesShipped(classToken, service.spellID, service.level, service.cost, reader.standing, reader.race)
end

-- Missing spells ---------------------------------------------------------------
-- A rank NeedRoll lists that the player's class trainer should teach them
-- but doesn't show may be one WoW: Forever took out (as it took out the
-- druid's Tiger's Fury), so a read saves and shares those too. A rank is
-- expected at the open trainer when all of these hold:
--   * a trainer teaches it: it has a level (a rank 1 from a quest or
--     talent has none);
--   * its spell is for the player's race and side (racial spells, the
--     mage's city teleports);
--   * the window teaches another spell of its spellbook tab, so the mage's
--     city trainers aren't expected to teach portals, nor a portal trainer
--     the rest;
--   * its level is at most the highest the window lists (Forever's
--     starter-zone trainers stop at level 6: their windows report nothing,
--     see STARTER_TOP_LEVEL);
--   * the player knows neither it nor a later rank of its spell, in case
--     the window hides what they know whatever its "Used" filter says;
--   * for a spell whose rank 1 comes from a quest or talent, the player
--     knows a rank of it: a trainer may not list the later ranks of a
--     talent the player hasn't taken.
-- No list of NPCs comes into it, only what the window shows.

-- The highest rank of class spell `spell` (as Data/ClassSpells.lua lists
-- it) the player knows, 0 for none; with `spellBank`
-- Enum.SpellBookSpellBank.Pet, the rank the player's pet knows. A rank is
-- only trained after the one before it, so the ranks under it are known too.
function Trainers.KnownRank(spell, spellBank)
    for index = #spell.ranks, 1, -1 do
        if C_SpellBook.IsSpellKnown(spell.ranks[index][1], spellBank) then return index end
    end
    return 0
end

-- The highest level among the read `services`, a reached spell's through
-- KnownLevel; LEVEL_NOT_GIVEN when none gives one.
local function TopLevel(classToken, services)
    local topLevel = LEVEL_NOT_GIVEN
    for _, service in ipairs(services) do
        topLevel = math.max(topLevel, KnownLevel(classToken, service.spellID, service.level))
    end
    return topLevel
end

-- The spellbook tabs ([tab] = true) the class spells among `services` are in.
local function TaughtTabs(classToken, services)
    local tabs = {}
    for _, service in ipairs(services) do
        local shipped = ShippedRank(classToken, service.spellID)
        if shipped then tabs[shipped.tab] = true end
    end
    return tabs
end

-- Whether shipped spell `spell` is one for `reader` ({ race, side }) at a
-- trainer teaching the spellbook tabs `tabs`. A reader whose race or side
-- isn't known expects no spell of one race or side.
local function IsForReader(spell, reader, tabs)
    if spell.race and spell.race ~= reader.race then return false end
    if spell.side and spell.side ~= reader.side then return false end
    return tabs[spell.tab] == true
end

-- Adds to `missing` the ranks of shipped spell `spell` up to level
-- `topLevel` that the player hasn't trained and `offered` ([spellID] =
-- true) lacks (see Missing spells).
local function AddMissingRanks(missing, spell, topLevel, offered)
    local knownRank = Trainers.KnownRank(spell)
    if spell.first and knownRank == 0 then return end
    for index = knownRank + 1, #spell.ranks do
        local spellID, level = spell.ranks[index][1], spell.ranks[index][2]
        if level and level <= topLevel and not offered[spellID] then missing[#missing + 1] = spellID end
    end
end

-- The ranks of class `classToken` the trainer whose `services` were read
-- should teach `reader` ({ race, side }) but doesn't show (see Missing
-- spells), in spell ID order, and the highest level its window lists. Nil
-- for a starter-zone trainer's window, or a read with services the game
-- hadn't sent yet (see ReadServices): any of them could be the spell.
function Trainers.MissingSpells(classToken, services, reader)
    if (services.unreadCount or 0) > 0 then return nil end
    local topLevel = TopLevel(classToken, services)
    if topLevel <= STARTER_TOP_LEVEL then return nil end
    local offered, tabs, missing = {}, TaughtTabs(classToken, services), {}
    for _, service in ipairs(services) do offered[service.spellID] = true end
    local data = ns.Data:ShippedClassSpells(classToken)
    for _, spell in ipairs(data and data.spells or {}) do
        if IsForReader(spell, reader, tabs) then AddMissingRanks(missing, spell, topLevel, offered) end
    end
    table.sort(missing)
    while #missing > MISSING_SPELLS_MAX do table.remove(missing) end
    return missing, topLevel
end

local function SavedMissing(classToken)
    local saved = ns.db.trainerMissing[classToken] or {}
    ns.db.trainerMissing[classToken] = saved
    return saved
end

-- Whether two lists of spell IDs in order are the same.
local function IsSameSpellList(spells, otherSpells)
    if #spells ~= #otherSpells then return false end
    for index, spellID in ipairs(spells) do
        if otherSpells[index] ~= spellID then return false end
    end
    return true
end

-- Saves what the read trainer of class `classToken` is missing over
-- what was saved for it (heard or read); a read missing nothing forgets
-- it, a starter trainer's read changes nothing. A read missing what was
-- saved already keeps its shared mark. True when it saved a report
-- other copies haven't heard yet. `reader` as for SaveRead.
local function SaveMissingRead(classToken, services, reader)
    local missing, topLevel = Trainers.MissingSpells(classToken, services, reader)
    if not missing then return false end
    local saved = SavedMissing(classToken)
    local kept = saved[reader.npc]
    if #missing == 0 then
        saved[reader.npc] = nil
        return false
    end
    local isSameReport = kept and IsSameSpellList(kept.spells, missing)
    if isSameReport and not kept.heard then return false end
    saved[reader.npc] = { build = clientBuild, at = time(), race = reader.race, top = topLevel, spells = missing,
        shared = isSameReport and kept.shared or nil }
    return not isSameReport
end

-- Live copies ----------------------------------------------------------------
-- ns.Data:ClassSpells hands out a live copy of each class's spells: the
-- shipped ranks with the levels and costs the player read at their own
-- trainer over them (never heard ones). The copy is made once per class and
-- changed in place, so a page that keeps a spell sees a level or cost read
-- later.
local liveSpells = {}

local function CopySpells(shipped)
    local live = {}
    for key, value in pairs(shipped) do live[key] = value end
    live.spells = {}
    for spellIndex, spell in ipairs(shipped.spells) do
        local copy = {}
        for key, value in pairs(spell) do copy[key] = value end
        copy.ranks = {}
        for rankIndex, rank in ipairs(spell.ranks) do copy.ranks[rankIndex] = { rank[1], rank[2], rank[3] } end
        live.spells[spellIndex] = copy
    end
    return live
end

-- Sets each rank of a live copy to the level and cost the player read, or
-- the shipped ones (the shipped level for a read that gave none). A rank 1
-- shipped as coming from a quest or talent (`first`) that a trainer was
-- read teaching, at a level, is a trainer's after all, as the scraper makes
-- it (classspells.py).
local function ApplySaved(classToken, live, shipped)
    local saved = ns.db and ns.db.trainerSpells[classToken] or {}
    for spellIndex, spell in ipairs(live.spells) do
        local shippedSpell = shipped.spells[spellIndex]
        spell.first = shippedSpell.first
        for rankIndex, rank in ipairs(spell.ranks) do
            local shippedRank, read = shippedSpell.ranks[rankIndex], OwnRead(saved[rank[1]])
            local readLevel = read and read.level ~= LEVEL_NOT_GIVEN and read.level or nil
            rank[2] = readLevel or shippedRank[2]
            rank[3] = read and read.cost or shippedRank[3]
            if readLevel and rankIndex == 1 then spell.first = nil end
        end
    end
end

-- Class `classToken`'s live copy of `shipped` (see Live copies).
function Trainers.Live(classToken, shipped)
    if not liveSpells[classToken] then
        liveSpells[classToken] = CopySpells(shipped)
        ApplySaved(classToken, liveSpells[classToken], shipped)
    end
    return liveSpells[classToken]
end

-- Puts the levels and costs the player read for class `classToken` on its
-- live copy again, after a read changed them.
function Trainers.Refresh(classToken)
    local live, shipped = liveSpells[classToken], ns.Data:ShippedClassSpells(classToken)
    if live and shipped then ApplySaved(classToken, live, shipped) end
end

-- Sharing ------------------------------------------------------------------

-- Whether a saved rank differs from NeedRoll's data for the reader by
-- more than their discount.
local function IsChange(classToken, spellID, seen)
    return not MatchesShipped(classToken, spellID, seen.level, seen.cost, seen.standing, seen.race)
end

-- The key of the group a saved report goes in (see Trainers.GroupReports):
-- the fields `groupedBy` lists, joined, 0 for one the report lacks.
local function ReportGroupKey(seen, groupedBy)
    local fields = {}
    for index, field in ipairs(groupedBy) do fields[index] = seen[field] or 0 end
    return table.concat(fields, ":")
end

-- A new group for saved report `seen`: the fields `groupedBy` lists, 0 for
-- one the report lacks, and no ranks yet.
local function NewReportGroup(seen, groupedBy)
    local group = { ranks = {} }
    for _, field in ipairs(groupedBy) do group[field] = seen[field] or 0 end
    return group
end

-- The saved reports of `saved` ([spellID] = report) that `IsWanted(spellID,
-- seen)` picks, grouped by the report fields `groupedBy` lists (a message
-- names each of them once; 0 for one a report lacks), as { <those fields>,
-- ranks = { RankOf(spellID, seen), ... } }: the groups in the order of their
-- keys (ReportGroupKey), each group's ranks in spell ID order. A1 messages are
-- grouped by it here, and P1 messages in Core/TrainerShare.lua.
function Trainers.GroupReports(saved, IsWanted, groupedBy, RankOf)
    local groups, order = {}, {}
    for spellID, seen in pairs(saved) do
        if IsWanted(spellID, seen) then
            local key = ReportGroupKey(seen, groupedBy)
            if not groups[key] then
                groups[key] = NewReportGroup(seen, groupedBy)
                order[#order + 1] = key
            end
            table.insert(groups[key].ranks, RankOf(spellID, seen))
        end
    end
    table.sort(order)
    local sorted = {}
    for _, key in ipairs(order) do
        table.sort(groups[key].ranks, function(a, b) return a.spell < b.spell end)
        sorted[#sorted + 1] = groups[key]
    end
    return sorted
end

-- An A1 message names the build, trainer, standing and race its ranks were read at.
local RANK_GROUP_FIELDS = { "build", "npc", "standing", "race" }

-- The saved ranks of class `classToken` that `IsWanted(spellID, seen)`
-- picks, grouped as A1 messages carry them (Trainers.GroupReports).
local function RankGroups(classToken, saved, IsWanted)
    local function RankOf(spellID, seen)
        return { spell = spellID, level = seen.level, cost = seen.cost, rank = seen.rank, name = seen.name,
            isListed = ListedRank(classToken, spellID, seen.race) ~= nil, saved = seen }
    end
    return Trainers.GroupReports(saved, IsWanted, RANK_GROUP_FIELDS, RankOf)
end

-- Queues the ranks this copy read that no copy has sent yet, marking each
-- one queued shared; false when the trainer lane is full.
local function ShareRanks()
    for classToken, saved in pairs(ns.db.trainerSpells) do
        -- Still waiting to be sent: no copy has sent it, and it is a change.
        local function IsUnsentChange(spellID, seen)
            return not seen.shared and IsChange(classToken, spellID, seen)
        end
        for _, group in ipairs(RankGroups(classToken, saved, IsUnsentChange)) do
            for _, message in ipairs(ns.Drops.EncodeTrainerRanks(classToken, group)) do
                if not ns.Drops.QueueLaneMessage("trainer", message.text) then return false end
                for _, rank in ipairs(message.ranks) do rank.saved.shared = true end
            end
        end
    end
    return true
end

-- Queues the missing spells this copy read that no copy has sent yet, a
-- trainer's report marked shared once all its messages are queued; false
-- when the trainer lane is full. A report cut short by a full lane is sent
-- whole next time: hearing copies take a part twice as once.
local function ShareMissing()
    for classToken, saved in pairs(ns.db.trainerMissing) do
        for npcID, report in pairs(saved) do
            if not report.shared then
                for _, text in ipairs(ns.Drops.EncodeMissingSpells(classToken, npcID, report)) do
                    if not ns.Drops.QueueLaneMessage("trainer", text) then return false end
                end
                report.shared = true
            end
        end
    end
    return true
end

-- Queues what this copy read at class trainers that no copy has sent yet:
-- the ranks that differ, then the missing spells. What doesn't fit today's
-- trainer messages waits for the next read or login.
function Trainers.Share()
    if not ns.db then return end
    if ShareRanks() then ShareMissing() end
end

-- Adds trainer messages (each { text, ranks }, as Drops.PackTrainerRanks
-- makes them, each rank's saved report in rank.saved) to a probe's
-- `answers` as { at, isHeard, id, text }, each at the time of the newest
-- report it carries. Core/TrainerShare.lua adds its P1 messages with it too.
function Trainers.AddAnswers(answers, messages, isHeard)
    for _, message in ipairs(messages) do
        local newestAt = 0
        for _, rank in ipairs(message.ranks) do newestAt = math.max(newestAt, rank.saved.at or 0) end
        answers[#answers + 1] = { at = newestAt, isHeard = isHeard, id = message.text:match("^[^\t]*"),
            text = message.text }
    end
end

-- Adds the missing spells saved since time() `since` to a probe's
-- `answers`, as M1 messages, one trainer's report in each.
local function AddMissingAnswers(answers, since)
    for classToken, saved in pairs(ns.db.trainerMissing) do
        for npcID, report in pairs(saved) do
            if ns.Drops.IsProbeAnswerable(report, since) then
                for _, text in ipairs(ns.Drops.EncodeMissingSpells(classToken, npcID, report)) do
                    answers[#answers + 1] = { at = report.at, isHeard = report.heard == true,
                        id = text:match("^[^\t]*"), text = text }
                end
            end
        end
    end
end

-- The ranks saved since time() `since` that still differ from NeedRoll's
-- data, as A1 messages, and the missing spells saved since then, as M1
-- messages, for a catch-up probe's answer (see Catch-up probes in
-- Core/Drops.lua): the player's own reads, sent before or not (the prober
-- may not have them), and what was heard from other copies, never in the
-- same message. { { at, isHeard, id, text }, ... }.
function Trainers.Answers(since)
    local answers = {}
    if not ns.db then return answers end
    for classToken, saved in pairs(ns.db.trainerSpells) do
        for _, isHeard in ipairs({ false, true }) do
            local function IsAnswerable(spellID, seen)
                return (seen.heard == true) == isHeard and ns.Drops.IsProbeAnswerable(seen, since)
                    and IsChange(classToken, spellID, seen)
            end
            for _, group in ipairs(RankGroups(classToken, saved, IsAnswerable)) do
                Trainers.AddAnswers(answers, ns.Drops.EncodeTrainerRanks(classToken, group), isHeard)
            end
        end
    end
    AddMissingAnswers(answers, since)
    return answers
end

-- Senders ------------------------------------------------------------------
-- A heard rank or service keeps, for each player heard reporting it, their
-- build, numbers and standing (a service also the trainer they named), the
-- price as that player paid it (see Drops.NoteSender), so the scraper can
-- take the discount out of each (two players at different standings pay
-- different prices for the same rank).
-- The saved rank itself stays the one heard last. A heard report of
-- missing spells keeps each player's build, race, top level and spells.

-- Keeps what the player with key `senderKey` reported (`report`: build,
-- numbers, standing, viaWhisper) on saved heard rank or service `kept`
-- (Drops.NoteSender). Nothing for a report not saved as heard: the
-- player's own read wins.
function Trainers.NoteSender(kept, senderKey, report)
    if not (kept and kept.heard) then return end
    ns.Drops.NoteSender(kept, senderKey, report)
end

-- Saves one heard rank; true when it changed what was saved. A rank saved
-- with the same level and cost is only marked shared, unless the sender's
-- race is news for it (see IsNewRace). The player's own read keeps its
-- numbers and race whatever is heard, as does a rank heard on a newer build.
local function SaveHeardRank(saved, heard, rank)
    local kept = saved[rank.spell]
    if kept and kept.level == rank.level and kept.cost == rank.cost
        and not IsNewRace(heard.class, rank.spell, kept, heard.race) then
        local wasShared = kept.shared
        kept.shared = true
        return not wasShared
    end
    if OwnRead(kept) then return false end
    if kept and (kept.build or 0) > heard.build then return false end
    if not kept and ns.CountKeys(saved) >= SPELLS_MAX then return false end
    saved[rank.spell] = { level = rank.level, cost = rank.cost, name = rank.name or (kept and kept.name),
        rank = rank.rank or (kept and kept.rank), build = heard.build, at = time(), npc = heard.npc,
        standing = heard.standing, race = heard.race, shared = true, heard = true, viaWhisper = heard.viaWhisper,
        senders = kept and kept.senders }
    return true
end

-- Saves the ranks a trainer message from another copy carried (decoded by
-- Drops.DecodeTrainerRanks, viaWhisper set when a dev build's pull took it
-- by whisper), marked heard, so they wait for the data
-- update instead of showing (see the top of this file), and shared, so this
-- copy doesn't send them again. What came of it: "new" when it changed
-- anything saved, "listed" when NeedRoll's data says the same for every
-- rank (for the sender's race, as they pay it, see Races and Reputation
-- discounts), else "known".
function Trainers.SaveHeard(heard)
    local saved, status = SavedRanks(heard.class), "listed"
    for _, rank in ipairs(heard.ranks) do
        rank.level = KnownLevel(heard.class, rank.spell, rank.level)
        if not MatchesShipped(heard.class, rank.spell, rank.level, rank.cost, heard.standing, heard.race) then
            local isNew = SaveHeardRank(saved, heard, rank)
            Trainers.NoteSender(saved[rank.spell], heard.senderKey, { build = heard.build, level = rank.level,
                cost = rank.cost, standing = heard.standing, viaWhisper = heard.viaWhisper })
            status = (isNew or status == "new") and "new" or "known"
        end
    end
    return status
end

-- The spell IDs of two lists in order, each once, in spell ID order.
local function JoinedSpells(spells, otherSpells)
    local isListed, joined = {}, {}
    for _, list in ipairs({ spells, otherSpells }) do
        for _, spellID in ipairs(list) do
            if not isListed[spellID] then
                isListed[spellID] = true
                joined[#joined + 1] = spellID
            end
        end
    end
    table.sort(joined)
    while #joined > MISSING_SPELLS_MAX do table.remove(joined) end
    return joined
end

-- Whether heard report `heard` goes on with `kept`: the same build, top
-- level and race, so another part of a report too long for one message,
-- or another player at the same trainer saying the same.
local function ContinuesReport(kept, heard)
    return kept ~= nil and kept.build == heard.build and kept.top == heard.top and kept.race == heard.race
end

-- Keeps what the player with key `heard.senderKey` reported on saved heard
-- report `kept` (see Senders), joined with what they reported before when
-- it goes on with it.
local function NoteMissingSender(kept, heard)
    if not (kept and kept.heard and heard.senderKey) then return end
    local earlier = kept.senders and kept.senders[heard.senderKey]
    local spells = ContinuesReport(earlier, heard) and JoinedSpells(earlier.spells, heard.spells) or heard.spells
    Trainers.NoteSender(kept, heard.senderKey, { build = heard.build, race = heard.race, top = heard.top,
        spells = spells, viaWhisper = heard.viaWhisper })
end

-- Saves the missing spells an M1 message from another copy carried
-- (decoded by Drops.DecodeMissingSpells, viaWhisper set when a dev build's
-- pull took it by whisper), marked heard and shared, as heard ranks are
-- (see Trainers.SaveHeard): nothing of it is shown, and it is sent again
-- only in a probe's answer. Spells NeedRoll's data no longer lists are
-- left out. The player's own read of the trainer keeps its spells, as
-- does a report heard on a newer build; a report that goes on with the
-- saved one (ContinuesReport) adds its spells to it. What came of it:
-- "new" when it changed what was saved, "listed" when NeedRoll lists none
-- of its spells any more, else "known".
function Trainers.SaveHeardMissing(heard)
    local spells = {}
    for _, spellID in ipairs(heard.spells) do
        if ShippedRank(heard.class, spellID) then spells[#spells + 1] = spellID end
    end
    if #spells == 0 then return "listed" end
    heard.spells = spells
    local saved = SavedMissing(heard.class)
    local kept = saved[heard.npc]
    if OwnRead(kept) or (kept and (kept.build or 0) > heard.build) then return "known" end
    if not kept and ns.CountKeys(saved) >= MISSING_TRAINERS_MAX then return "known" end
    local joined = ContinuesReport(kept, heard) and JoinedSpells(kept.spells, spells) or spells
    local isNew = not (kept and IsSameSpellList(kept.spells, joined))
    if isNew then
        saved[heard.npc] = { build = heard.build, at = time(), race = heard.race, top = heard.top, spells = joined,
            shared = true, heard = true, viaWhisper = heard.viaWhisper, senders = kept and kept.senders }
    end
    NoteMissingSender(saved[heard.npc], heard)
    return isNew and "new" or "known"
end

-- Forgets saved ranks and missing spells that name a build newer than
-- this client's: made up, heard before Drops.DecodeTrainerRanks refused
-- such builds, and they would outrank every heard report after them.
local function ForgetMadeUpBuilds()
    if not clientBuild then return end
    for _, savedByClass in ipairs({ ns.db.trainerSpells, ns.db.trainerMissing }) do
        for _, saved in pairs(savedByClass) do
            for key, seen in pairs(saved) do
                if (seen.build or 0) > clientBuild then saved[key] = nil end
            end
        end
    end
end

-- Forgets the saved missing spells NeedRoll's data no longer lists (a data
-- update took them out, or it never listed them), and a trainer's report
-- left with none.
local function ForgetUnlistedMissing()
    for classToken, saved in pairs(ns.db.trainerMissing) do
        for npcID, report in pairs(saved) do
            local listed = {}
            for _, spellID in ipairs(report.spells or {}) do
                if ShippedRank(classToken, spellID) then listed[#listed + 1] = spellID end
            end
            report.spells = listed
            if #listed == 0 then saved[npcID] = nil end
        end
    end
end

-- Reading ------------------------------------------------------------------

local visit -- while a trainer is open: { reads = <tries>, done = true once read, reading = true during one }

-- Reads the open trainer once it's the player's class trainer, saves what
-- differs and what it is missing, and shares it.
local function ReadTrainer()
    if not (ns.db and visit) or visit.done or visit.reading or visit.reads >= READS_PER_VISIT then return end
    if not IsClassTrainer() then
        visit.done = true
        return
    end
    local classToken = Plain(select(2, UnitClass("player")))
    if not (classToken and ns.Data:ShippedClassSpells(classToken)) then return end
    visit.reads, visit.reading = visit.reads + 1, true
    local ok, services = pcall(WithEveryServiceShown, ReadServices)
    visit.reading = false
    if not ok then error(services, 0) end
    if not TeachesListedSpell(classToken, services) then return end
    visit.done = true
    local reader, savedAny = CurrentReader(), false
    for _, service in ipairs(services) do
        service.level = KnownLevel(classToken, service.spellID, service.level)
        savedAny = SaveRead(classToken, service, reader) or savedAny
    end
    savedAny = SaveMissingRead(classToken, services, reader) or savedAny
    Trainers.Refresh(classToken)
    if savedAny then Trainers.Share() end
end

-- For Core/TrainerShare.lua, which reads every other trainer kind with
-- this file's reading and compares prices the way it does.
Trainers.LEVEL_NOT_GIVEN = LEVEL_NOT_GIVEN
-- And for Core/Drops.lua, which refuses a heard starter trainer's M1, and
-- Core/TrainerCheck.lua, which works out a class trainer's missing spells.
Trainers.STARTER_TOP_LEVEL = STARTER_TOP_LEVEL
Trainers.CurrentReader = CurrentReader
Trainers.TrainerNpcID = TrainerNpcID
Trainers.TrainerStanding = TrainerStanding
Trainers.PaysShippedCost = PaysShippedCost
Trainers.SavedName = SavedName

-- The percent a trainer takes off its price for a player at `standing`, 0
-- for none (see Reputation discounts), for Core/TrainerCheck.lua's line.
function Trainers.DiscountPercent(standing)
    return WHOLE_PRICE_PERCENT - PricePercent(standing)
end

-- Every service the open trainer teaches, whatever its filters show.
function Trainers.ReadEveryService()
    return WithEveryServiceShown(ReadServices)
end

-- Whether spell `spellID` is one of class `classToken`'s spells in NeedRoll's data.
function Trainers.IsListedClassSpell(classToken, spellID)
    return ShippedRank(classToken, spellID) ~= nil
end

ns:On("TRAINER_SHOW", function()
    visit = { reads = 0 }
    ReadTrainer()
end)
ns:On("TRAINER_UPDATE", ReadTrainer)
ns:On("TRAINER_CLOSED", function() visit = nil end)

ns:On("PLAYER_LOGIN", function()
    ForgetMadeUpBuilds()
    ForgetUnlistedMissing()
    for classToken in pairs(liveSpells) do Trainers.Refresh(classToken) end
    -- A while after login, as the rest of drop sharing starts (Core/Drops.lua
    -- picks up what the last session left unsent 20 seconds in).
    C_Timer.After(30, Trainers.Share)
end)

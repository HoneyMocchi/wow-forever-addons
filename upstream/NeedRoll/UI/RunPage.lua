-- "This run" on a dungeon's or raid's page (Core/Runs.lua records the runs). The middle column
-- gets a section between Quests and Encounters: its row reads "7 of 8  ·  47 min" for the place's
-- run while it lasts (the one the player is in, or left less than 2 hours ago; a raid's until its
-- lockout ends: Runs:IsLive), and each boss killed in that run gets a green tick and its kill
-- time in Encounters. Picking the section fills the content pane with the run's report, in one
-- of two views:
--   By boss  each killed boss with its time and its drops: the item, who won it and how, then
--            everyone else's roll as small chips; Other drops after the bosses, and the bosses
--            that left nothing worth noting as one muted line each.
--   Rolls    a grid: a row per drop, a column per player, each cell what that player rolled,
--            the winner's cell outlined with a star, "—" where the game offered no roll.
-- Its pills switch the view, start a new run (Runs:StartNew, asked once more first) and open
-- every saved run (UI/RunHistory.lua). A line under the header says what the run was worth
-- (Core/RunValue.lua), its tooltip how that adds up; the line under it the reputation the run
-- gained or lost (Core/RunReputation.lua), as many factions as fit, its tooltip every one.
-- UI/RunHistory.lua shows both lines on a saved run's header too. Pages redraw when
-- Core/Runs.lua says a run changed, never each frame. Nothing here is a protected call or
-- opens the game's map, so it all works in combat. Its words are phrases (L) in TEXT; the
-- roll choices are the game's own words (NEED, GREED, ROLL_DISENCHANT, PASS), as its loot
-- roll frame writes them.
local _, ns = ...
local Theme = ns.Theme
local Size = Theme.size
local Runs = ns.Runs
local RunValue = ns.RunValue
local RunReputation = ns.RunReputation
local L = ns.L

local RunPage = {}
ns.RunPage = RunPage

local TEXT = {
    noRun = L["No run in progress"],
    thisRun = L["This run"],
    lastRun = L["Last run"],
    byBoss = L["By boss"],
    rolls = L["Rolls"],
    newRun = L["New run"],
    confirmNewRun = L["Click again to start"],
    allRuns = L["All runs"],
    started = L["Started %s"],
    players = L["%d players"],
    onePlayer = L["1 player"],
    bossesOf = L["%d of %d bosses"],
    bossesShort = L["%d of %d"], -- the section row's figure, before the time
    bosses = L["%d bosses"],
    oneBoss = L["1 boss"],
    drops = L["%d drops"],
    oneDrop = L["1 drop"],
    minutes = L["%d min"],
    hours = L["%d h %d min"],
    today = L["Today"],
    yesterday = L["Yesterday"],
    you = L["(you)"],
    killed = L["killed %s"],
    otherDrops = L["Other drops"],
    nothingKept = L["nothing Uncommon or better"],
    wonBy = L["Won by %s"],
    masterLooter = L["Master looter"],
    masterLooterShort = L["ML"], -- a grid cell: handed out by the master looter
    disenchantShort = L["DE"],   -- a grid cell: Disenchant
    noRoll = L["No roll"],
    tookIt = L["Took"], -- a grid cell: looted with no roll
    everyonePassed = L["Everyone passed"],
    notSettled = L["Not settled yet"],
    notOffered = L["Not offered"],
    noRunHere = L["No run of %s in progress. One starts when you enter it."],
    noDrops = L["No drops recorded in this run yet."],
    newRunInside = L["Ends this run and starts a new one here now."],
    newRunOutside = L["Ends this run: the next time you enter, a new one starts."],
    allRunsTip = L["Every run saved on this character, dungeons and raids."],
    playersShown = L["Players %d-%d of %d"],
    item = L["Item"],
    nextPlayers = L["Next"],
    -- The grid's legend: each mark or short word the cells use, then what it means.
    legendWinner = L["%s winner"],
    legendNotOffered = L["not offered a roll"],
    totals = L["Totals"],
    won = L["%s won %d"],
    -- Whether the run is one copy of the place, and why NeedRoll takes it for one.
    sameCopyAllAlong = L["Same copy all along"],
    sameCopy = L["Same copy"],
    sameLockout = L["Same raid lockout"],
    takenAsSame = L["Taken as the same copy (back within %d hours)"]:format(Runs.AWAY_HOURS),
    closedReset = L["Closed: the game said it was reset"],
    closedManual = L["Closed: a new run was started"],
    tripsOut = L["%d trips out"],
    unknownItem = L["item %d"], -- an item the client has no name for yet
    -- What the run was worth (Core/RunValue.lua): the value line and its tooltip.
    value = L["Value %s"],
    coin = L["Coin %s"],
    vendor = L["Vendor %s"],
    auction = L["Auction %s"],
    worth = L["Worth %s"],
    runValue = L["Run value"],
    lootedCoin = L["Looted coin"],
    atVendor = L["Items at vendor price"],
    atAuction = L["Items at auction price (Auctionator)"],
    priced = L["%d of %d items priced"],
    total = L["Total"],
    totalHow = L["The total takes each item at its auction price where Auctionator has one, else at its vendor price."],
    valueCounts = L["Value counts: %s"],
    noAuctionator = L["With Auctionator installed, items get their auction prices too."],
    -- What the run gained or lost in reputation (Core/RunReputation.lua): the reputation line, its
    -- tooltip and the run tracker's lines (UI/RunTracker.lua): "+350 Argent Dawn", "-25 Argent Dawn".
    reputation = L["Reputation %s"],
    reputationGain = L["+%d %s"],
    reputationLoss = L["-%d %s"],
    moreFactions = L["+%d more"],
    runReputation = L["Run reputation"],
    noReputation = L["No reputation changed"],
}
RunPage.TEXT = TEXT

-- How the player came back after the last trip out (the visit before it ended as leftAs).
local TRIP_TEXT = {
    ghost = L["you released at %s and ran back at %s"],
    walked = L["you left at %s and came back at %s"],
    logout = L["you logged out at %s and came back at %s"],
    split = L["you left at %s and came back at %s"],
    off = L["tracking was off from %s to %s"],
}

-- The roll choices in the game's own words, as its loot roll frame writes them.
local CHOICE_WORDS = { need = NEED, greed = GREED, disenchant = ROLL_DISENCHANT, pass = PASS }
local CHOICE_SHORT = { need = NEED, greed = GREED, disenchant = TEXT.disenchantShort, pass = PASS } -- grid cells
local CHOICE_ORDER = { need = 1, greed = 2, disenchant = 3, pass = 4, notOffered = 5 }
RunPage.CHOICE_WORDS, RunPage.CHOICE_ORDER = CHOICE_WORDS, CHOICE_ORDER

local ENTRY_ID = "THIS_RUN"           -- the section's encounter ID, so Back can find it again
local SECTION_ATLAS = "Clock-up-c60"  -- the section's icon on its disc, one of Forever's radial menu icons
local TICK = "|A:common-icon-checkmark:11:11|a"
RunPage.TICK = TICK
RunPage.RING_ATLAS = "Mode-Selection-Ring-c60" -- a boss not killed: the lists' section ring, hollow
local STAR = "|A:auctionhouse-icon-favorite:11:11|a" -- the winner's mark
RunPage.STAR = STAR
local NOT_OFFERED_MARK = "—"

-- The report's layout. The header's lines sit at fixed heights, so the pills and the report
-- under them never move when a line's text changes.
local REPORT = {
    LEFT = Size.pad + 4,   -- 18: the page's text in from its left edge, as a loot page's title
    RIGHT = Size.pad,      -- 14: the pills in from its right edge
    TITLE_Y = 18,          -- the title's top, as a loot page's
    FACTS_Y = 44,          -- the line of facts under it
    STATUS_Y = 62,         -- whether it is one copy, after a dot
    VALUE_Y = 80,          -- what the run was worth
    REP_Y = 98,            -- the reputation it gained or lost
    PILLS_Y = 118,         -- the pills' top
    BODY_Y = 148,          -- the scrolled report's top
    STATUS_DOT = 7,
    PILL_GAP = 6,
    SCROLL_ROOM = 8,       -- right of the rows, for the scroll bar
}
-- The report's rows.
local ROW = {
    BOSS = 28,        -- a boss's name and kill time, a line along its top
    QUIET = 22,       -- a boss with nothing kept, in one muted line
    ITEM = 22,        -- an item's line: its icon and name
    OUTCOME = 16,     -- under it, who won it and how
    DROP_GAP = 8,     -- under a drop's chips
    NOTE = 20,        -- a line of small text (the grid's legend, totals)
    GRID = 38,        -- a drop's row in the grid
}
local ITEM_ICON = 18
local ITEM_NAME_GAP = 6
-- A roll chip: its text in `small` on a rounded fill, lines of them wrapping under the item.
local CHIP = { HEIGHT = 18, PAD = 6, GAP = 4, LINE_GAP = 4 }
-- The roll grid.
local GRID = {
    HEAD = 36,          -- the players' names and classes over the columns, Next along its bottom
    ITEM_COLUMN = 140,  -- the item and its boss
    MIN_COLUMN = 48,    -- a player's column at its narrowest (five fit at 1280x800 with Large text)
    MAX_COLUMN = 84,
    CELL_HEIGHT = 30,
    CELL_INSET = 3,     -- a cell, in from its column's sides
    FILL_ALPHA = 0.14,  -- a cell's fill in its choice's color
    EDGE_ALPHA = 0.35,  -- a cell's outline, the winner's at full strength
}

-- Shared words and numbers ------------------------------------------------------
-- The time of day of `at` as the game's clock shows it ("8:09 PM", or "20:09" on its 24-hour clock).
function RunPage.Clock(at)
    return GameTime_GetFormattedTime(tonumber(date("%H", at)), tonumber(date("%M", at)), true)
end

-- "Today", "Yesterday" or the date of `at` as the game writes a short one in the client's
-- language (FormatShortDate: "11/18" in English), with the year's last two digits when it isn't
-- this year's ("12/20/25"): the history keeps up to 100 runs, which can span more than a year.
function RunPage.DayLabel(at)
    local day = date("%Y-%m-%d", at)
    if day == date("%Y-%m-%d") then return TEXT.today end
    if day == date("%Y-%m-%d", time() - 86400) then return TEXT.yesterday end
    local parts = date("*t", at)
    local year = parts.year ~= tonumber(date("%Y")) and parts.year % 100 or nil
    return FormatShortDate(parts.day, parts.month, year)
end

-- When the run last went on: now while the player is inside, else when they were last seen there.
local function EndOf(run)
    return Runs:IsInside(run) and time() or run.lastSeenAt
end
RunPage.EndOf = EndOf

-- "47 min", "1 h 38 min".
function RunPage.Duration(run)
    local minutes = math.max(0, math.floor((EndOf(run) - run.startedAt) / 60))
    if minutes < 60 then return TEXT.minutes:format(minutes) end
    return TEXT.hours:format(math.floor(minutes / 60), minutes % 60)
end

-- "7 of 8 bosses" where NeedRoll lists the place, else how many bosses died ("3 bosses"). On the
-- page of `instance` (nil: the wing the run is on) its bosses, as Runs:BossesDown counts them.
function RunPage.BossesText(run, instance)
    local down, total = Runs:BossesDown(run, instance and instance.id)
    if total > 0 then return TEXT.bossesOf:format(down, total) end
    return Theme:Plural(#run.kills, TEXT.oneBoss, TEXT.bosses)
end

function RunPage.DropsText(count)
    return Theme:Plural(count, TEXT.oneDrop, TEXT.drops)
end

function RunPage.PlayersText(run)
    local count = 0
    for _ in pairs(run.roster) do count = count + 1 end
    return Theme:Plural(count, TEXT.onePlayer, TEXT.players)
end

-- The place's name: NeedRoll's own where it lists the place, else the game's from the run.
function RunPage.PlaceName(run)
    local instance = run.instance and ns.Data:Get(run.instance)
    return instance and instance.name or run.name or "?"
end

-- `name` in its class's color as the run's group saw it, "(you)" after the player's own.
function RunPage.NameText(run, name)
    local shown = name == Runs:PlayerName() and (name .. " " .. TEXT.you) or name
    local token = run.roster[name]
    local color = token and C_ClassColor.GetClassColor(token)
    if not color then return shown end
    return Theme:ColorCode({ color.r, color.g, color.b }) .. shown .. "|r"
end

-- The color each choice is written in: Need green, Greed gold, Disenchant purple, Pass grey.
function RunPage.ChoiceColor(choice)
    local colors = Theme.color
    if choice == "need" then return colors.complete end
    if choice == "greed" then return colors.levelFair end
    if choice == "disenchant" then return colors.disenchant end
    if choice == "pass" then return colors.muted end
    return colors.faint
end

local function Colored(text, color)
    return Theme:ColorCode(color) .. text .. "|r"
end

-- "Need 87" with the word in its choice's color; "Pass", or "Not offered" in `faint`.
function RunPage.ChoiceText(entry)
    if entry.choice == "notOffered" then return Colored(TEXT.notOffered, Theme.color.faint) end
    local word = Colored(CHOICE_WORDS[entry.choice] or entry.choice, RunPage.ChoiceColor(entry.choice))
    return entry.roll and (word .. " " .. entry.roll) or word
end

-- The drop's rolls as { name, choice, roll, auto }: Need first, then Greed, Disenchant, Pass and
-- not offered, each the highest roll first, then by name.
function RunPage.SortedRolls(drop)
    local rolls = {}
    for name, entry in pairs(drop.rolls) do
        table.insert(rolls, { name = name, choice = entry.choice, roll = entry.roll, auto = entry.auto })
    end
    table.sort(rolls, function(a, b)
        local orderA, orderB = CHOICE_ORDER[a.choice] or 9, CHOICE_ORDER[b.choice] or 9
        if orderA ~= orderB then return orderA < orderB end
        if (a.roll or 0) ~= (b.roll or 0) then return (a.roll or 0) > (b.roll or 0) end
        return a.name < b.name
    end)
    return rolls
end

-- "Need 5  ·  Greed 0  ·  Pass 33" (Disenchant only when someone picked it).
function RunPage.ChoiceSummary(counts)
    local parts = {}
    for _, choice in ipairs({ "need", "greed", "disenchant", "pass" }) do
        if choice ~= "disenchant" or counts[choice] > 0 then
            table.insert(parts, ("%s %d"):format(CHOICE_WORDS[choice], counts[choice]))
        end
    end
    return Theme:JoinDots(unpack(parts))
end

-- How the drop was settled, without its winner: "Need 87", "Master looter", "No roll",
-- "Everyone passed", or nil while it isn't settled.
function RunPage.HowText(drop)
    if drop.how == "allPassed" then return TEXT.everyonePassed end
    if drop.how == "master" then return TEXT.masterLooter end
    if drop.how == "noRoll" then return TEXT.noRoll end
    local winning = drop.winner and drop.rolls[drop.winner]
    if winning and winning.choice ~= "notOffered" then return RunPage.ChoiceText(winning) end
    return nil
end

-- "Won by <name>  ·  Need 87", "Everyone passed", "Not settled yet".
function RunPage.OutcomeText(run, drop)
    if drop.winner then
        return Theme:JoinDots(TEXT.wonBy:format(RunPage.NameText(run, drop.winner)), RunPage.HowText(drop))
    end
    return RunPage.HowText(drop) or TEXT.notSettled
end

-- How many drops of the run `name` won.
function RunPage.WinsOf(run, name)
    local wins = 0
    for _, drop in ipairs(run.drops) do
        if drop.winner == name then wins = wins + 1 end
    end
    return wins
end

-- Whether the run is one copy of the place, and why NeedRoll takes it for one: the line's text
-- and its dot's color (green when sure, gold when only the time outside says so, grey when
-- closed). A run of one visit is one copy: the copy can't change without a loading screen.
function RunPage.CopyStatus(run)
    local colors = Theme.color
    if run.closed == "reset" then return TEXT.closedReset, colors.faint end
    if run.closed == "manual" then return TEXT.closedManual, colors.faint end
    local visits = run.visits
    if #visits <= 1 then return TEXT.sameCopyAllAlong, colors.complete end
    local before, last = visits[#visits - 1], visits[#visits]
    local tripFormat = TRIP_TEXT[before.leftAs] or TRIP_TEXT.walked
    local trip = tripFormat:format(RunPage.Clock(before.left or before.entered), RunPage.Clock(last.entered))
    local trips = #visits > 2 and TEXT.tripsOut:format(#visits - 1) or nil
    if last.back == "lockout" then return Theme:JoinDots(TEXT.sameLockout, trip, trips), colors.complete end
    if last.confirmedBy then return Theme:JoinDots(TEXT.sameCopy, trip, trips), colors.complete end
    return Theme:JoinDots(TEXT.takenAsSame, trip, trips), colors.levelFair
end

-- What the run was worth ------------------------------------------------------------
-- "Value 21g 4s  ·  Coin 1g 2s  ·  Vendor 3g  ·  Auction 18g" (Core/RunValue.lua's totals), each
-- part only when it isn't nothing; Auction only while Auctionator prices any of the items. Nil
-- when the run has no value or Run value is off. This run's header and the run history's share it.
function RunPage.ValueText(run)
    local totals = RunValue:Totals(run)
    if not totals then return nil end
    local function Part(phrase, copper)
        return copper > 0 and phrase:format(ns.Money(copper)) or nil
    end
    return Theme:JoinDots(TEXT.value:format(ns.Money(totals.total)), Part(TEXT.coin, totals.coin),
        Part(TEXT.vendor, totals.vendor), Part(TEXT.auction, totals.auction))
end

-- "Worth 21g 4s", the run's total alone (the run history's list, the run tracker's tooltip), or nil
-- as for ValueText.
function RunPage.WorthText(run)
    local totals = RunValue:Totals(run)
    return totals and TEXT.worth:format(ns.Money(totals.total)) or nil
end

local function AddTipText(text, color)
    GameTooltip:AddLine(text, color[1], color[2], color[3], true)
end

local function AddMoneyLine(label, copper)
    local color = Theme.tip.text
    GameTooltip:AddDoubleLine(label, ns.Money(copper, true), color[1], color[2], color[3], 1, 1, 1)
end

-- The value line's tooltip: how the value adds up, what Settings' Value counts takes in, and, with
-- no Auctionator, that it would add auction prices.
local function ShowValueTip(target)
    local totals = target.run and RunValue:Totals(target.run)
    if not totals then return end
    local tip = Theme.tip
    GameTooltip:SetOwner(target, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(TEXT.runValue)
    AddMoneyLine(TEXT.lootedCoin, totals.coin)
    AddMoneyLine(TEXT.atVendor, totals.vendor)
    if totals.priced > 0 then AddMoneyLine(TEXT.atAuction, totals.auction) end
    if totals.hasAuctionator and totals.items > 0 then
        AddTipText(TEXT.priced:format(totals.priced, totals.items), tip.quiet)
    end
    AddMoneyLine(TEXT.total, totals.total)
    if totals.priced > 0 then AddTipText(TEXT.totalHow, tip.quiet) end
    AddTipText(TEXT.valueCounts:format(RunValue.SCOPE_NAMES[RunValue:Scope()]), tip.quiet)
    if not totals.hasAuctionator then AddTipText(TEXT.noAuctionator, tip.hint) end
    GameTooltip:Show()
end

-- A line under a run's header in `small`, `text` (the caller places it), with a hover target over its
-- words that shows `showTip(target)`. A press on the target goes on to the page under it
-- (ns.UI.ClicksReachBeneath), so the window still drags and right-click still goes back.
local function NewTipLine(parent, showTip)
    local line = Theme:Text(parent, Theme.font.small)
    line:SetJustifyH("LEFT")
    local target = CreateFrame("Frame", nil, parent)
    target:SetPoint("TOPLEFT", line, "TOPLEFT")
    target:SetPoint("BOTTOMLEFT", line, "BOTTOMLEFT")
    target:EnableMouse(true)
    target:SetScript("OnEnter", showTip)
    target:SetScript("OnLeave", GameTooltip_Hide)
    ns.UI.ClicksReachBeneath(target)
    line.hoverTarget = target
    return line
end

-- Points the hover target of a line from NewTipLine at `run`: shown over the line's words when
-- `hasTip`, hidden otherwise.
local function AimTipTarget(line, run, hasTip)
    local target = line.hoverTarget
    target.run = run
    target:SetShown(hasTip)
    if hasTip then target:SetWidth(math.max(1, math.ceil(line:GetUnboundedStringWidth()))) end
end

-- The value line under a run's header (see NewTipLine); its tooltip says how the value adds up.
function RunPage.NewValueLine(parent)
    return NewTipLine(parent, ShowValueTip)
end

-- Shows `run`'s value on a line from RunPage.NewValueLine; empty, without a tooltip, when it has
-- none (or for no run).
function RunPage.ShowValueLine(line, run)
    local text = run and RunPage.ValueText(run)
    line:SetText(text or "")
    Theme:SetTextColor(line, Theme.color.text)
    AimTipTarget(line, run, text ~= nil)
end

-- "+350 Argent Dawn", or "-25 Argent Dawn" for a loss: one of RunReputation:Changes' entries. The
-- reputation line's words and the run tracker's (UI/RunTracker.lua).
function RunPage.ReputationText(entry)
    if entry.change < 0 then return TEXT.reputationLoss:format(-entry.change, entry.name) end
    return TEXT.reputationGain:format(entry.change, entry.name)
end

-- The reputation line's words with the first `shown` of `changes` named and the rest counted:
-- "Reputation +350 Argent Dawn · +25 Stormwind · +2 more".
local function ReputationLineText(changes, shown)
    local parts = {}
    for i = 1, shown do parts[i] = RunPage.ReputationText(changes[i]) end
    if #changes > shown then table.insert(parts, TEXT.moreFactions:format(#changes - shown)) end
    return TEXT.reputation:format(Theme:JoinDots(unpack(parts)))
end

-- Puts on `line` as many of `changes` as fit its width on one line, the rest as "+2 more"; at least
-- the first, and every one while the line has no width yet (the pages redraw once it has).
local function FitReputation(line, changes)
    local room = line:GetWidth()
    for shown = #changes, 1, -1 do
        line:SetText(ReputationLineText(changes, shown))
        if shown == 1 or room <= 0 or line:GetUnboundedStringWidth() <= room then return end
    end
end

-- The reputation line's tooltip: every faction whose standing the run changed, one a line.
local function ShowReputationTip(target)
    local changes = target.run and RunReputation:Changes(target.run)
    if not changes then return end
    GameTooltip:SetOwner(target, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(TEXT.runReputation)
    for _, entry in ipairs(changes) do AddTipText(RunPage.ReputationText(entry), Theme.tip.text) end
    GameTooltip:Show()
end

-- The reputation line under a run's value line (see NewTipLine); its tooltip lists every faction.
function RunPage.NewReputationLine(parent)
    return NewTipLine(parent, ShowReputationTip)
end

-- Shows `run`'s reputation changes on a line from RunPage.NewReputationLine, biggest gain first, as
-- many as fit. With Run reputation on and no standing changed, "No reputation changed", muted and
-- without a tooltip, so the player sees it is tracked; empty while it is off (or for no run).
function RunPage.ShowReputationLine(line, run)
    local changes = run and RunReputation:Changes(run)
    if changes then
        FitReputation(line, changes)
    else
        line:SetText(run and RunReputation:IsOn() and TEXT.noReputation or "")
    end
    Theme:SetTextColor(line, changes and Theme.color.text or Theme.color.muted)
    AimTipTarget(line, run, changes ~= nil)
end

-- The boss's name for `kill`: NeedRoll's where it lists the boss, else the game's.
function RunPage.BossName(run, kill)
    local encounter = Runs:EncounterOf(run, kill)
    return encounter and encounter.name or kill.name or "?"
end

-- The run's bosses for a boss track (the run history's, the run tracker's faces): NeedRoll's
-- for the wing the run is on, in its order (rare spawns and optional bosses only when they
-- died, ns.Data:CountsForClear), then any other kill: another wing's boss, or one NeedRoll
-- doesn't list there. Each { name, at = when it died or nil, kill = its kill in run.kills (nil:
-- not killed), display = the boss's creature display ID for its face (a council's first boss),
-- encounter = NeedRoll's encounter ID for its loot; both nil for the other kills; isRare = true
-- for a rare spawn }.
function RunPage.TrackBosses(run)
    local killOf, placed, bosses = {}, {}, {}
    for _, kill in ipairs(run.kills) do
        if kill.boss and not killOf[kill.boss] then killOf[kill.boss] = kill end
    end
    -- Only the run's own wing's bosses where one page shows several (Stratholme's Live and Undead).
    local instance = run.instance and ns.Data:Wing(run.instance)
    for _, encounter in ipairs(instance and instance.encounters or {}) do
        local kill = killOf[encounter.id]
        if kill or ns.Data:CountsForClear(instance, encounter) then
            local firstBoss = (ns.Data:Bosses(instance, encounter) or {})[1]
            local display = firstBoss and firstBoss[2]
            table.insert(bosses, { name = encounter.name, at = kill and kill.at, kill = kill,
                encounter = encounter.id, display = display and display > 0 and display or nil,
                isRare = ns.Data:IsRareSpawn(instance, encounter) })
            if kill then placed[kill] = true end
        end
    end
    for _, kill in ipairs(run.kills) do
        if not placed[kill] then
            table.insert(bosses, { name = RunPage.BossName(run, kill), at = kill.at, kill = kill })
        end
    end
    return bosses
end

-- An item's name as its link shows it (the game's own, with any "of the Bear"), else the
-- game's name for the item ID.
function RunPage.ItemName(drop)
    local name = drop.link and drop.link:match("|h%[(.-)%]|h") or C_Item.GetItemNameByID(drop.item)
    name = name or TEXT.unknownItem:format(drop.item)
    if (drop.count or 1) > 1 then name = ("%s x%d"):format(name, drop.count) end
    return name
end

local function DropQuality(drop)
    if drop.quality then return drop.quality end
    if C_Item.IsItemDataCachedByID(drop.item) then return ns.Items:Quality(drop.item) end
    return Enum.ItemQuality.Common
end

-- "[Lavishly Jeweled Ring]" in its quality's color, for a line of text.
function RunPage.ItemText(drop)
    return Theme:ColorCode({ Theme:QualityColor(DropQuality(drop)) }) .. "[" .. RunPage.ItemName(drop) .. "]|r"
end

-- Item buttons ------------------------------------------------------------------
-- An item's icon and name in its quality's color: its tooltip on hover, Shift-click links it in
-- chat and Ctrl-click tries it on, as on NeedRoll's loot pages.
local function ShowItemTip(button)
    local drop = button.drop
    if not drop then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT", 4, 0)
    if drop.link then GameTooltip:SetHyperlink(drop.link) else GameTooltip:SetItemByID(drop.item) end
    GameTooltip:Show()
end

function RunPage.NewItemButton(parent, font, iconSize)
    local button = CreateFrame("Button", nil, parent)
    button:SetHeight(iconSize or ITEM_ICON)
    Theme:QualityIcon(button)
    button.iconBorder:SetSize(iconSize or ITEM_ICON, iconSize or ITEM_ICON)
    button.iconBorder:SetPoint("LEFT")
    button.name = Theme:Text(button, font or Theme.font.body)
    button.name:SetPoint("LEFT", button.iconBorder, "RIGHT", ITEM_NAME_GAP, 0)
    button.name:SetPoint("RIGHT")
    button.name:SetJustifyH("LEFT")
    button:SetScript("OnEnter", ShowItemTip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnClick", function(self)
        if self.drop then ns.Items:HandleModifiedClick(self.drop.item, self.drop.link) end
    end)
    return button
end

function RunPage.ShowItem(button, drop)
    button.drop = drop
    button.icon:SetTexture(C_Item.GetItemIconByID(drop.item) or Theme.QUESTION_ICON)
    local r, g, b = Theme:QualityColor(DropQuality(drop))
    button.name:SetText(RunPage.ItemName(drop))
    button.name:SetTextColor(r, g, b, 1)
    button:SetBorderColor(r, g, b, 0.9)
end

-- The run on a dungeon's or raid's page -------------------------------------------
-- The run "This run" shows on `instance`'s page: the one the player is in (or may still go
-- back to, Runs:Current) when it is there, else the latest there while it lasts (Runs:IsLive);
-- nil when none does. A run that is over shows only in the history (All runs).
function RunPage.RunOf(instance)
    local current = Runs:Current()
    if current and Runs:IsIn(current, instance.id) then return current end
    local latest = Runs:LatestIn(instance.id)
    if latest and Runs:IsLive(latest) then return latest end
end

-- The section's entry in `instance`'s list, made once per instance; nil for a list that isn't a
-- dungeon's or raid's. The list draws it like the Overview row (UI/Lists.lua).
local sectionEntries = setmetatable({}, { __mode = "k" })

function RunPage.ListEntry(instance)
    if not (instance and (instance.category == "DUNGEON" or instance.category == "RAID")) then return nil end
    sectionEntries[instance] = sectionEntries[instance]
        or { runPage = true, id = ENTRY_ID, name = TEXT.thisRun, atlas = SECTION_ATLAS }
    return sectionEntries[instance]
end

-- Opens NeedRoll's window on `instance`'s This run, on the dungeon's or raid's own tab, from the
-- run tracker (UI/RunTracker.lua) and /nr runs demo. It works in combat as /nr does:
-- nothing it calls is blocked then. Returns false, doing nothing, for a place with no This run
-- or while its tab is off in Settings.
function RunPage.OpenThisRun(instance)
    local UI = ns.UI
    local entry = RunPage.ListEntry(instance)
    if not (entry and ns.Modules:IsOn(instance.category)) then return false end
    if not (UI.frame and UI.frame:IsShown()) then UI:Show() end
    -- The run history and the Settings page lie over the tab: This run shows under neither.
    UI.runsOpen = false
    if UI.settingsOpen then UI:CloseSettings() end
    UI:SwitchTab(instance.category)
    UI:SelectInstance(instance)
    UI:SelectEncounter(entry)
    return true
end

-- The section row's figure: "7 of 8  ·  47 min", gold while it is the run the player is in, or
-- "No run in progress" in `faint`.
function RunPage.ShowHeaderFigure(row, instance)
    local run = RunPage.RunOf(instance)
    if not run then
        row.right:SetText(TEXT.noRun)
        Theme:SetTextColor(row.right, Theme.color.faint)
        return
    end
    local down, total = Runs:BossesDown(run, instance.id)
    local bosses = total > 0 and TEXT.bossesShort:format(down, total) or tostring(#run.kills)
    row.right:SetText(Theme:JoinDots(bosses, RunPage.Duration(run)))
    Theme:SetTextColor(row.right, Runs:Current() == run and Theme.color.heading or Theme.color.muted)
end

-- Instance ID -> { run, killCount, times = { NeedRoll encounter ID -> when its boss died } }
-- for the run its page shows. Every Encounters row asks on each redraw, so the times are worked
-- out again only when that run, or how many kills it has, changed.
local killTimes = {}

local function KillTimes(instance)
    local run = RunPage.RunOf(instance)
    local killCount = run and #run.kills or 0
    local kept = killTimes[instance.id]
    if kept and kept.run == run and kept.killCount == killCount then return kept.times end
    local times = {}
    for _, kill in ipairs(run and run.kills or {}) do
        if kill.boss then times[kill.boss] = times[kill.boss] or kill.at end
    end
    killTimes[instance.id] = { run = run, killCount = killCount, times = times }
    return times
end

-- An Encounters row's figure, for a boss that died in the run: a green tick and the time.
function RunPage.ShowKillTime(row, instance, encounter)
    if not RunPage.ListEntry(instance) then return end
    local at = KillTimes(instance)[encounter.id]
    if not at then return end
    row.right:SetText(TICK .. " " .. RunPage.Clock(at))
    Theme:SetTextColor(row.right, Theme.color.complete)
end

-- Report rows -----------------------------------------------------------------------
-- A report row takes any kind of entry; it makes the parts a kind needs the first time and
-- hides the rest.
local function NewChip(parent)
    local chip = CreateFrame("Frame", nil, parent)
    chip:SetHeight(CHIP.HEIGHT)
    chip.fill, chip.edge = Theme:RoundedOn(chip, Theme.color.shutFill, Theme.color.shutEdge)
    chip.text = Theme:Text(chip, Theme.font.small)
    chip.text:SetPoint("LEFT", CHIP.PAD, 0)
    return chip
end

-- Lays chips `widths` wide out in lines `room` wide: where each one goes ({ line, x }, from 0)
-- and how many lines they take.
local function PackChips(widths, room)
    local places, line, x = {}, 0, 0
    for i, width in ipairs(widths) do
        if x > 0 and x + width > room then line, x = line + 1, 0 end
        places[i] = { line = line, x = x }
        x = x + width + CHIP.GAP
    end
    return places, #widths > 0 and line + 1 or 0
end

local function ChipsHeight(lineCount)
    if lineCount == 0 then return 0 end
    return lineCount * CHIP.HEIGHT + (lineCount - 1) * CHIP.LINE_GAP
end

-- Shows `entry.chips` (texts) at `entry.places` on `row`, `top` under its top.
local function ShowChips(row, entry, top, left)
    row.chips = row.chips or {}
    for i, text in ipairs(entry.chips) do
        local chip = row.chips[i] or NewChip(row)
        row.chips[i] = chip
        local place = entry.places[i]
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", left + place.x, -(top + place.line * (CHIP.HEIGHT + CHIP.LINE_GAP)))
        chip:SetWidth(entry.chipWidths[i])
        chip.text:SetText(text)
        chip:Show()
    end
    for i = #entry.chips + 1, #row.chips do row.chips[i]:Hide() end
end

local function HideChips(row)
    for _, chip in ipairs(row.chips or {}) do chip:Hide() end
end

-- A cell of the roll grid: a rounded fill and outline, the choice over the number rolled.
local function NewCell(parent)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetHeight(GRID.CELL_HEIGHT)
    cell.fill, cell.edge = Theme:RoundedOn(cell, Theme.color.shutFill, Theme.color.shutEdge)
    cell.word = Theme:Text(cell, Theme.font.small)
    cell.word:SetPoint("TOP", 0, -3)
    cell.number = Theme:Text(cell, Theme.font.small)
    cell.number:SetPoint("BOTTOM", 0, 3)
    return cell
end

-- What a player's cell says for `drop`: { word, number, color, isWinner, isFilled }, or nil
-- for a player the game says nothing about on it.
local function CellFace(drop, name)
    local entry = drop.rolls[name]
    local isWinner = drop.winner == name
    if not entry then
        if not isWinner then return nil end
        local word = drop.how == "master" and TEXT.masterLooterShort or TEXT.tookIt
        return { word = word, number = "", color = Theme.color.text, isWinner = true }
    end
    if entry.choice == "notOffered" then
        return { word = NOT_OFFERED_MARK, number = "", color = Theme.color.faint, isWinner = isWinner }
    end
    return { word = CHOICE_SHORT[entry.choice] or entry.choice, number = entry.roll and tostring(entry.roll) or "",
        color = RunPage.ChoiceColor(entry.choice), isWinner = isWinner, isFilled = entry.choice ~= "pass" }
end

local function ShowCell(cell, face)
    if not face then
        cell:Hide()
        return
    end
    local color = face.color
    cell.word:SetText(face.isWinner and (STAR .. " " .. face.word) or face.word)
    Theme:SetTextColor(cell.word, color)
    cell.number:SetText(face.number)
    Theme:SetTextColor(cell.number, Theme.color.text)
    cell.fill:SetShown(face.isFilled or face.isWinner)
    cell.fill:SetVertexColor(color[1], color[2], color[3], GRID.FILL_ALPHA)
    local edge = face.isWinner and Theme.color.discRing or color
    cell.edge:SetShown(face.isFilled or face.isWinner)
    cell.edge:SetVertexColor(edge[1], edge[2], edge[3], face.isWinner and 1 or GRID.EDGE_ALPHA)
    cell:Show()
end

local function NewReportRow(view)
    local row = CreateFrame("Frame", nil, view)
    row.text = Theme:Text(row, Theme.font.body)
    row.text:SetJustifyH("LEFT")
    row.right = Theme:Text(row, Theme.font.small)
    row.right:SetJustifyH("RIGHT")
    row.sub = Theme:Text(row, Theme.font.small)
    row.sub:SetJustifyH("LEFT")
    row.divider = Theme:Divider(row)
    row.divider:SetPoint("TOPLEFT")
    row.divider:SetPoint("TOPRIGHT")
    row.item = RunPage.NewItemButton(row)
    return row
end

-- Clears what the last entry drew.
local function ResetRow(row)
    for _, part in ipairs({ row.text, row.right, row.sub, row.divider, row.item }) do part:Hide() end
    row.text:ClearAllPoints()
    row.right:ClearAllPoints()
    row.sub:ClearAllPoints()
    row.item:ClearAllPoints()
    row.text:SetFontObject(Theme.font.body)
    HideChips(row)
    for _, cell in ipairs(row.cells or {}) do cell:Hide() end
end

-- A boss's heading (or Other drops'): its name, and at the right when it died.
local function SetupBossRow(row, entry)
    row.divider:SetShown(not entry.isFirst)
    row.right:SetPoint("RIGHT", 0, -2)
    row.right:SetText(entry.right or "")
    Theme:SetTextColor(row.right, Theme.color.complete)
    row.right:Show()
    row.text:SetFontObject(Theme.font.section)
    row.text:SetPoint("LEFT", 0, -2)
    row.text:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
    row.text:SetText(entry.text)
    row.text:Show()
end

-- A line of small text: a boss with nothing kept, the grid's legend, the totals.
local function SetupNoteRow(row, entry)
    row.sub:SetPoint("LEFT")
    row.sub:SetPoint("RIGHT")
    row.sub:SetText(entry.text)
    Theme:SetTextColor(row.sub, entry.color or Theme.color.muted)
    row.sub:Show()
end

-- A drop under its boss: the item, who won it and how, then the others' rolls as chips.
local function SetupDropRow(row, entry)
    row.item:SetPoint("TOPLEFT", 0, -2)
    row.item:SetPoint("RIGHT")
    RunPage.ShowItem(row.item, entry.drop)
    row.item:Show()
    row.sub:SetPoint("TOPLEFT", ITEM_ICON + ITEM_NAME_GAP, -ROW.ITEM)
    row.sub:SetPoint("RIGHT")
    row.sub:SetText(entry.outcome)
    Theme:SetTextColor(row.sub, Theme.color.text)
    row.sub:Show()
    ShowChips(row, entry, ROW.ITEM + ROW.OUTCOME, ITEM_ICON + ITEM_NAME_GAP)
end

-- Chips alone, under a line of text (the grid's wins per player).
local function SetupChipsRow(row, entry)
    ShowChips(row, entry, 0, 0)
end

-- A drop's row in the grid: the item over its boss, then a cell per player shown.
local function SetupGridRow(row, entry)
    local grid = entry.grid
    row.item:SetPoint("TOPLEFT", 0, -3)
    row.item:SetWidth(GRID.ITEM_COLUMN - 6)
    RunPage.ShowItem(row.item, entry.drop)
    row.item:Show()
    row.sub:SetPoint("TOPLEFT", ITEM_ICON + ITEM_NAME_GAP, -(ITEM_ICON + 5))
    row.sub:SetWidth(GRID.ITEM_COLUMN - ITEM_ICON - ITEM_NAME_GAP - 6)
    row.sub:SetText(entry.bossName)
    Theme:SetTextColor(row.sub, Theme.color.muted)
    row.sub:Show()
    row.divider:SetShown(not entry.isFirst)
    row.cells = row.cells or {}
    for i, name in ipairs(grid.players) do
        local cell = row.cells[i] or NewCell(row)
        row.cells[i] = cell
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", GRID.ITEM_COLUMN + (i - 1) * grid.columnWidth + GRID.CELL_INSET, 0)
        cell:SetWidth(grid.columnWidth - GRID.CELL_INSET * 2)
        ShowCell(cell, CellFace(entry.drop, name))
    end
end

local SETUP_BY_KIND = {
    boss = SetupBossRow, note = SetupNoteRow, drop = SetupDropRow, chips = SetupChipsRow, grid = SetupGridRow,
}

local function SetupReportRow(row, entry)
    ResetRow(row)
    SETUP_BY_KIND[entry.kind](row, entry)
end

-- Report entries ------------------------------------------------------------------
-- The width of each chip for `texts` (measured in `measure`, a hidden font string in the
-- chips' font), and where they go in `room`.
local function LayChips(entry, texts, measure, room)
    local widths = {}
    for i, text in ipairs(texts) do
        measure:SetText(text)
        widths[i] = math.ceil(measure:GetUnboundedStringWidth()) + CHIP.PAD * 2
    end
    entry.chips, entry.chipWidths = texts, widths
    local places, lineCount = PackChips(widths, room)
    entry.places = places
    return ChipsHeight(lineCount)
end

-- A drop's entry for By boss: everyone's roll but the winner's (named in the outcome) as chips.
local function DropEntry(run, drop, measure, room)
    local texts = {}
    for _, roll in ipairs(RunPage.SortedRolls(drop)) do
        if roll.name ~= drop.winner or roll.choice == "notOffered" then
            table.insert(texts, RunPage.ChoiceText(roll) .. " " .. RunPage.NameText(run, roll.name))
        end
    end
    local entry = { kind = "drop", drop = drop, outcome = RunPage.OutcomeText(run, drop) }
    local chipsHeight = LayChips(entry, texts, measure, room - ITEM_ICON - ITEM_NAME_GAP)
    entry.height = ROW.ITEM + ROW.OUTCOME + chipsHeight + ROW.DROP_GAP
    return entry
end

-- The run's drops under each kill (by its index) and the Other drops, in the order they fell.
local function DropsByKill(run)
    local byKill, other = {}, {}
    for _, drop in ipairs(run.drops) do
        if drop.kill and run.kills[drop.kill] then
            byKill[drop.kill] = byKill[drop.kill] or {}
            table.insert(byKill[drop.kill], drop)
        else
            table.insert(other, drop)
        end
    end
    return byKill, other
end

-- By boss: each boss with drops, its drops under it; Other drops; then a muted line for each
-- boss that left nothing kept.
local function ByBossEntries(run, measure, room)
    local entries, quiet = {}, {}
    local byKill, other = DropsByKill(run)
    local function AddGroup(name, right, drops)
        table.insert(entries, { kind = "boss", text = name, right = right, isFirst = #entries == 0,
            height = ROW.BOSS })
        for _, drop in ipairs(drops) do table.insert(entries, DropEntry(run, drop, measure, room)) end
    end
    for index, kill in ipairs(run.kills) do
        local killed = TICK .. " " .. TEXT.killed:format(RunPage.Clock(kill.at))
        if byKill[index] then
            AddGroup(RunPage.BossName(run, kill), killed, byKill[index])
        else
            local text = Theme:JoinDots(RunPage.BossName(run, kill), killed, TEXT.nothingKept)
            table.insert(quiet, { kind = "note", text = text, height = ROW.QUIET })
        end
    end
    if #other > 0 then AddGroup(TEXT.otherDrops, nil, other) end
    for _, entry in ipairs(quiet) do table.insert(entries, entry) end
    return entries
end

-- The players the grid has columns for: the player first, then those who rolled on or won
-- anything (by name), then the rest of the group.
local function GridPlayers(run)
    local me = Runs:PlayerName()
    local tookPart, names = {}, {}
    for _, drop in ipairs(run.drops) do
        for name, entry in pairs(drop.rolls) do
            if entry.choice ~= "notOffered" then tookPart[name] = true end
        end
        if drop.winner then tookPart[drop.winner] = true end
    end
    for name in pairs(run.roster) do table.insert(names, name) end
    for name in pairs(tookPart) do
        if run.roster[name] == nil then table.insert(names, name) end
    end
    local function Rank(name)
        if name == me then return 0 end
        return tookPart[name] and 1 or 2
    end
    table.sort(names, function(a, b)
        if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
        return a < b
    end)
    return names
end

-- The grid's columns for a list `width` wide: the players shown (a page of them, from
-- `firstPlayer`, when they don't all fit) and each column's width.
local function GridColumns(run, width, firstPlayer)
    local everyone = GridPlayers(run)
    local room = width - GRID.ITEM_COLUMN - REPORT.SCROLL_ROOM
    local fit = math.max(1, math.floor(room / GRID.MIN_COLUMN))
    if firstPlayer > #everyone then firstPlayer = 1 end
    local shown = {}
    for i = firstPlayer, math.min(#everyone, firstPlayer + fit - 1) do table.insert(shown, everyone[i]) end
    -- Before the page has its width the columns take their narrowest; it is laid out again then.
    local columnWidth = math.max(GRID.MIN_COLUMN, math.min(GRID.MAX_COLUMN, math.floor(room / math.max(1, #shown))))
    return { players = shown, everyone = everyone, first = firstPlayer, columnWidth = columnWidth,
        isPaged = #everyone > fit }
end

-- The grid's legend, from the marks and words its cells use: the winner's star, "—" for no roll
-- offered, and the short words for Disenchant and the master looter with the game's or the page's
-- full ones.
local function GridLegend()
    return Theme:JoinDots(TEXT.legendWinner:format(STAR), NOT_OFFERED_MARK .. " " .. TEXT.legendNotOffered,
        CHOICE_SHORT.disenchant .. " " .. ROLL_DISENCHANT, TEXT.masterLooterShort .. " " .. TEXT.masterLooter)
end

-- Rolls: a grid row per drop (by boss, then Other drops), its legend, and the run's totals:
-- each winner's count as chips, then every choice counted.
local function RollsEntries(run, grid, measure, room)
    local entries = {}
    local byKill, other = DropsByKill(run)
    local function AddRows(drops, bossName)
        for _, drop in ipairs(drops) do
            table.insert(entries, { kind = "grid", drop = drop, bossName = bossName, grid = grid,
                isFirst = #entries == 0, height = ROW.GRID })
        end
    end
    for index, kill in ipairs(run.kills) do
        if byKill[index] then AddRows(byKill[index], RunPage.BossName(run, kill)) end
    end
    AddRows(other, TEXT.otherDrops)
    if #entries == 0 then return entries end
    table.insert(entries, { kind = "note", height = ROW.NOTE,
        text = GridLegend() })
    local winners, counts = {}, { need = 0, greed = 0, disenchant = 0, pass = 0 }
    for _, name in ipairs(grid.everyone) do
        local wins = RunPage.WinsOf(run, name)
        if wins > 0 then table.insert(winners, TEXT.won:format(RunPage.NameText(run, name), wins)) end
    end
    for _, drop in ipairs(run.drops) do
        for choice, count in pairs(Runs:ChoiceCounts(drop)) do counts[choice] = counts[choice] + count end
    end
    table.insert(entries, { kind = "note", height = ROW.NOTE, color = Theme.color.heading,
        text = Theme:JoinDots(TEXT.totals, RunPage.ChoiceSummary(counts)) })
    if #winners > 0 then
        local chipsEntry = { kind = "chips" }
        chipsEntry.height = LayChips(chipsEntry, winners, measure, room) + CHIP.LINE_GAP
        table.insert(entries, chipsEntry)
    end
    return entries
end

-- The grid's heading row ------------------------------------------------------------------
-- Over the grid: "Item" (or which players show, and Next, when they don't all fit), then each
-- player's name in their class's color over their class, "(you)" under the player's own.
local function NewGridHead(page)
    local head = CreateFrame("Frame", nil, page)
    head:SetHeight(GRID.HEAD)
    head.label = Theme:Text(head, Theme.font.small)
    head.label:SetPoint("TOPLEFT", 0, -2)
    head.next = Theme:Pill(head)
    head.next:SetLabel(TEXT.nextPlayers)
    head.next:SetPoint("BOTTOMLEFT")
    head.next:SetScript("OnClick", function() page:NextPlayers() end)
    head.names, head.classes = {}, {}
    return head
end

-- The heading's `index`th name or class line, made the first time; `top`: its offset from the
-- heading's top.
local function HeadText(head, list, index, top)
    local text = list[index]
    if text then return text end
    text = Theme:Text(head, Theme.font.small)
    text.top = top
    list[index] = text
    return text
end

local function ShowGridHead(head, run, grid)
    local shown = grid.players
    if grid.isPaged then
        head.label:SetText(TEXT.playersShown:format(grid.first, grid.first + #shown - 1, #grid.everyone))
    else
        head.label:SetText(TEXT.item)
    end
    head.next:SetShown(grid.isPaged)
    local me = Runs:PlayerName()
    for i, name in ipairs(shown) do
        local x = GRID.ITEM_COLUMN + (i - 1) * grid.columnWidth + grid.columnWidth / 2
        local nameText, classText = HeadText(head, head.names, i, -4), HeadText(head, head.classes, i, -17)
        for _, text in ipairs({ nameText, classText }) do
            text:ClearAllPoints()
            text:SetPoint("TOP", head, "TOPLEFT", x, text.top)
            text:SetWidth(grid.columnWidth - 2)
            text:Show()
        end
        nameText:SetText(name)
        Theme:SetTextColor(nameText, Theme.color.text)
        ns.UI.SetClassColor(nameText, run.roster[name] or nil)
        local token = run.roster[name]
        classText:SetText(name == me and TEXT.you or (token and ns.UI.ClassName(token)) or "")
        Theme:SetTextColor(classText, Theme.color.muted)
    end
    for i = #shown + 1, #head.names do
        head.names[i]:Hide()
        head.classes[i]:Hide()
    end
end

-- The report page ---------------------------------------------------------------------------
local function NewViewPill(page, label, view)
    local pill = Theme:Pill(page)
    pill:SetLabel(label)
    pill:SetScript("OnClick", function() page:SetView(view) end)
    return pill
end

local function ShowTip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(title)
    local r, g, b = unpack(Theme.tip.text)
    GameTooltip:AddLine(text, r, g, b, true)
    GameTooltip:Show()
end

local function CreatePills(page)
    page.byBoss = NewViewPill(page, TEXT.byBoss, "boss")
    page.byBoss:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.PILLS_Y)
    page.rolls = NewViewPill(page, TEXT.rolls, "rolls")
    page.rolls:SetPoint("LEFT", page.byBoss, "RIGHT", REPORT.PILL_GAP, 0)
    page.allRuns = Theme:Pill(page)
    page.allRuns:SetLabel(TEXT.allRuns)
    page.allRuns:SetPoint("TOPRIGHT", -REPORT.RIGHT, -REPORT.PILLS_Y)
    -- RunPage.OpenHistory is UI/RunHistory.lua's, loaded after this file.
    page.allRuns:SetScript("OnClick", function() RunPage.OpenHistory(page.run) end)
    page.allRuns:HookScript("OnEnter", function(self) ShowTip(self, TEXT.allRuns, TEXT.allRunsTip) end)
    page.allRuns:HookScript("OnLeave", GameTooltip_Hide)
    page.newRun = Theme:ConfirmPill(page, nil, TEXT.newRun, TEXT.confirmNewRun, function() Runs:StartNew() end)
    page.newRun:SetPoint("RIGHT", page.allRuns, "LEFT", -REPORT.PILL_GAP, 0)
    page.newRun:HookScript("OnEnter", function(self)
        ShowTip(self, TEXT.newRun, Runs:IsInside(page.run) and TEXT.newRunInside or TEXT.newRunOutside)
    end)
    page.newRun:HookScript("OnLeave", GameTooltip_Hide)
end

local function CreateHeader(page)
    page.title = Theme:Text(page, Theme.font.heading)
    page.title:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.TITLE_Y)
    page.title:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.title:SetJustifyH("LEFT")
    page.facts = Theme:Text(page, Theme.font.small)
    page.facts:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.FACTS_Y)
    page.facts:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.facts:SetJustifyH("LEFT")
    page.statusDot = page:CreateTexture(nil, "ARTWORK")
    page.statusDot:SetColorTexture(1, 1, 1, 1)
    page.statusDot:SetSize(REPORT.STATUS_DOT, REPORT.STATUS_DOT)
    Theme:MaskRound(page, page.statusDot)
    page.status = Theme:Text(page, Theme.font.small)
    page.status:SetPoint("TOPLEFT", REPORT.LEFT + REPORT.STATUS_DOT + 6, -REPORT.STATUS_Y)
    page.status:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.status:SetJustifyH("LEFT")
    page.statusDot:SetPoint("RIGHT", page.status, "LEFT", -6, 0)
    page.value = RunPage.NewValueLine(page)
    page.value:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.VALUE_Y)
    page.value:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.reputation = RunPage.NewReputationLine(page)
    page.reputation:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.REP_Y)
    page.reputation:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.empty = Theme:Text(page, Theme.font.body)
    page.empty:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.BODY_Y)
    page.empty:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.empty:SetJustifyH("LEFT")
    page.empty:SetWordWrap(true)
    Theme:SetTextColor(page.empty, Theme.color.muted)
end

-- The header for `run` (nil: no run in progress at `instance`).
local function ShowHeader(page, instance, run)
    local isCurrent = run ~= nil and Runs:Current() == run
    -- A run that still lasts but isn't the latest (the player has been in another place since)
    -- is the place's last run.
    local which = (run == nil or isCurrent) and TEXT.thisRun or TEXT.lastRun
    page.title:SetText(Theme:JoinDots(which, instance.name))
    page.byBoss:SetShown(run ~= nil)
    page.rolls:SetShown(run ~= nil)
    page.newRun:SetShown(isCurrent)
    page.allRuns:SetShown(#Runs:List() > 0)
    page.statusDot:SetShown(run ~= nil)
    RunPage.ShowValueLine(page.value, run)
    RunPage.ShowReputationLine(page.reputation, run)
    if not run then
        page.facts:SetText("")
        page.status:SetText("")
        return
    end
    local started, day = RunPage.Clock(run.startedAt), RunPage.DayLabel(run.startedAt)
    if day ~= TEXT.today then started = day .. " " .. started end
    page.facts:SetText(Theme:JoinDots(TEXT.started:format(started), RunPage.Duration(run), RunPage.PlayersText(run),
        RunPage.BossesText(run, instance), RunPage.DropsText(#run.drops)))
    Theme:SetTextColor(page.facts, Theme.color.muted)
    local status, dotColor = RunPage.CopyStatus(run)
    page.status:SetText(status)
    Theme:SetTextColor(page.status, Theme.color.text)
    page.statusDot:SetVertexColor(dotColor[1], dotColor[2], dotColor[3], 1)
    page.byBoss:SetTone(page.view == "boss" and Theme.color.heading or nil)
    page.rolls:SetTone(page.view == "rolls" and Theme.color.heading or nil)
end

-- The report under the header: the view's entries, from the top unless `keep`.
local function ShowBody(page, instance, run, keep)
    local isRolls = page.view == "rolls"
    local width = page:GetWidth() - REPORT.LEFT - REPORT.RIGHT
    local room = width - REPORT.SCROLL_ROOM
    local entries, grid = {}, nil
    if run and isRolls then
        grid = GridColumns(run, width, page.firstPlayer)
        page.firstPlayer = grid.first
        entries = RollsEntries(run, grid, page.measure, room)
    elseif run then
        entries = ByBossEntries(run, page.measure, room)
    end
    local hasRows = #entries > 0
    page.gridHead:SetShown(hasRows and isRolls)
    if hasRows and isRolls then ShowGridHead(page.gridHead, run, grid) end
    local top = REPORT.BODY_Y + (isRolls and hasRows and GRID.HEAD or 0)
    page.column:SetPoint("TOPLEFT", REPORT.LEFT, -top)
    page.column:SetShown(hasRows)
    if hasRows then page.column:SetData(entries, keep) end
    page.empty:SetShown(not hasRows)
    page.empty:SetText(run and TEXT.noDrops or TEXT.noRunHere:format(instance.name))
end

function RunPage.CreateReport(parent)
    local page = CreateFrame("Frame", nil, parent)
    page.view = "boss"
    page.firstPlayer = 1
    page.measure = Theme:Text(page, Theme.font.small)
    page.measure:Hide()
    CreateHeader(page)
    CreatePills(page)
    page.gridHead = NewGridHead(page)
    page.gridHead:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.BODY_Y)
    page.gridHead:SetPoint("RIGHT", -REPORT.RIGHT, 0)
    page.column = Theme:ScrollColumn(page, NewReportRow, SetupReportRow)
    page.column:SetPoint("TOPLEFT", REPORT.LEFT, -REPORT.BODY_Y)
    page.column:SetPoint("BOTTOMRIGHT", -REPORT.RIGHT + REPORT.SCROLL_ROOM, 0)

    -- Shows the run on `instance`'s page (RunPage.RunOf).
    function page:ShowRun(instance)
        local run = RunPage.RunOf(instance)
        local isSame = self.instance == instance and self.run == run
        self.instance, self.run = instance, run
        if not isSame then self.firstPlayer = 1 end
        ShowHeader(self, instance, run)
        ShowBody(self, instance, run, isSame)
    end

    -- Draws the run shown again, where it was scrolled to (a run changed, the page was resized).
    function page:Refresh()
        if self.instance and self:IsVisible() then self:ShowRun(self.instance) end
    end

    function page:SetView(view)
        if self.view == view then return end
        self.view = view
        ShowHeader(self, self.instance, self.run)
        ShowBody(self, self.instance, self.run)
    end

    -- The grid's next page of players, after the last back to the first.
    function page:NextPlayers()
        local grid = GridColumns(self.run, self:GetWidth() - REPORT.LEFT - REPORT.RIGHT, self.firstPlayer)
        self.firstPlayer = grid.first + #grid.players
        ShowBody(self, self.instance, self.run, true)
    end

    page:SetScript("OnSizeChanged", function(self) self:Refresh() end)
    return page
end

-- Redraws -------------------------------------------------------------------------------
-- What is recorded changed: whatever shows a run redraws.
Runs:OnChange(function()
    local UI = ns.UI
    if UI.encounters and UI.encounters:IsVisible() then UI.encounters:Refresh() end
    if UI.runPage then UI.runPage:Refresh() end
    if UI.runsPage and UI.runsPage:IsVisible() then UI.runsPage:Refresh(true) end
end)
